function stepOut = StepCLGAVehicle( ...
    vehicleCtx, rxRecords, obsRecords, trustedRefs, c_latched, trustStateIn, ...
    u0_warm, lb, ub, leadSafetyObs, uApplied_prev, clgaOpts, preEvalDPF)
% StepCLGAVehicle Unified single-vehicle CLGA V2.5 control step (Modules A-C).
% Optional 13th argument preEvalDPF reuses single-pass DPF evaluation so
% T_hist advances strictly once per step.
%
% Executes the exact Stage 1 V2.5 control pipeline shared identically by
% SimulateTPF, SimulateTPLFProposed, and ReplayCLGAWindow:
%   A) BuildCLGAReferences -> edge DPF/gating, dual-channel weights, Running
%      cost, observability-aware Terminal candidate yBar_T.
%   B) ProjectCLGATerminal -> 2D [p, v] reachability & exact projection with
%      equilibrium constraint T_N - h(v_N) = 0, returning verified yStar_T & U_wit.
%   C) Main DMPC optimization on FIXED yStar_T via SolveValidatedDMPC (with
%      multiplier capture), short-horizon safety filtering via FilterCLGAInput,
%      plant propagation via VehicleDynamics, and shifted assumed rollout
%      using nominal vStar_T (Eq. 35).

Np = vehicleCtx.Np;
Ts = vehicleCtx.Ts;
X0 = reshape(double(vehicleCtx.X0), 1, 3);
Vehicle_Type = reshape(double(vehicleCtx.Vehicle_Type), 1, 7);
lb = double(lb(:));
ub = double(ub(:));
u0_warm = double(u0_warm(:));

% -------------------------------------------------------------------------
% Module A: Edge Input/DPF Adaptation, Running Cost, Terminal Candidate
% -------------------------------------------------------------------------
tRef = tic;
if nargin >= 13 && ~isempty(preEvalDPF)
    [ref, edgeInputs, costSpec, trustStateOut] = BuildCLGAReferences( ...
        vehicleCtx, rxRecords, obsRecords, trustedRefs, c_latched, trustStateIn, clgaOpts, preEvalDPF);
else
    [ref, edgeInputs, costSpec, trustStateOut] = BuildCLGAReferences( ...
        vehicleCtx, rxRecords, obsRecords, trustedRefs, c_latched, trustStateIn, clgaOpts);
end
refTime = toc(tRef);

% -------------------------------------------------------------------------
% Module B: Optional Shifted-Assumed Terminal Blending + Exact 2D Projection
%   y_raw   = ref.yBar_T (Eq. 13)
%   y_shift = vehicleCtx.Xa(end, 1:2) (ego shifted assumed trajectory endpoint)
%   y_in    = alpha * y_raw + (1 - alpha) * y_shift (when independent anchor, y_raw, and y_shift are all valid)
% -------------------------------------------------------------------------
y_raw = reshape(double(ref.yBar_T), 1, 2);
hasShift = isfield(vehicleCtx, 'Xa') && size(vehicleCtx.Xa, 1) == (Np + 1) && ...
           size(vehicleCtx.Xa, 2) >= 2 && all(isfinite(double(vehicleCtx.Xa(end, 1:2))));
if hasShift
    y_shift = reshape(double(vehicleCtx.Xa(end, 1:2)), 1, 2);
else
    y_shift = [NaN, NaN];
end
hasIndepAnchor = (ref.anchorCount >= 1) && (~logical(ref.anchorDegraded)) && (string(ref.anchorStatus) == "ok");
candValid = (numel(y_raw) == 2) && all(isfinite(y_raw));
alpha_cfg = 1.0;
if isfield(clgaOpts, 'terminalBlendAlpha') && ~isempty(clgaOpts.terminalBlendAlpha)
    alpha_cfg = double(clgaOpts.terminalBlendAlpha);
end
blendEligible = hasIndepAnchor && candValid && hasShift;
if blendEligible
    alpha_eff = alpha_cfg;
    if alpha_eff == 1.0
        y_in = y_raw;
        blendApplied = false;
    else
        y_in = alpha_eff * y_raw + (1.0 - alpha_eff) * y_shift;
        blendApplied = true;
    end
else
    alpha_eff = 1.0;
    y_in = y_raw;
    blendApplied = false;
end
termBlend = struct( ...
    'alpha_cfg', alpha_cfg, ...
    'alpha_eff', alpha_eff, ...
    'eligible', blendEligible, ...
    'blendApplied', blendApplied, ...
    'y_raw', y_raw, ...
    'y_shift', y_shift, ...
    'y_in', y_in);

projOptsUsed = struct( ...
    'projectionMaxStarts', clgaOpts.projectionMaxStarts, ...
    'projectionLayer1EarlyStop', logical(clgaOpts.projectionLayer1EarlyStop), ...
    'runSecondaryWitnessOnFeasible', logical(clgaOpts.runSecondaryWitnessOnFeasible), ...
    'W_T', clgaOpts.W_T, ...
    'R_U', clgaOpts.R_U, ...
    'terminalTolPos', clgaOpts.terminalTolPos, ...
    'terminalTolVel', clgaOpts.terminalTolVel, ...
    'terminalTolEq', clgaOpts.terminalTolEq, ...
    'terminalTolBound', clgaOpts.terminalTolBound, ...
    'interiorBoxMargin', clgaOpts.interiorBoxMargin, ...
    'interiorRankTol', clgaOpts.interiorRankTol);
terminalProjectionU0 = u0_warm;
useProjectionWitness = isfield(clgaOpts, 'projectionWarmStartWitness') && ...
    clgaOpts.projectionWarmStartWitness;
if useProjectionWitness && isfield(vehicleCtx, 'terminalWitnessSeed') && ...
        numel(vehicleCtx.terminalWitnessSeed) == Np && all(isfinite(vehicleCtx.terminalWitnessSeed))
    terminalProjectionU0 = vehicleCtx.terminalWitnessSeed;
end
if ref.anchorStatus == "zero_anchor_no_backup" || any(~isfinite(y_in))
    proj = ProjectCLGATerminal(X0, [NaN, NaN], Vehicle_Type, Np, Ts, lb, ub, terminalProjectionU0, clgaOpts);
    proj.failureReason = "zero_independent_anchors_no_backup_target";
else
    proj = ProjectCLGATerminal(X0, y_in, Vehicle_Type, Np, Ts, lb, ub, terminalProjectionU0, clgaOpts);
end

nextTerminalWitnessSeed = [];
if useProjectionWitness && proj.valid
    nextTerminalWitnessSeed = [proj.U_wit(2:end); proj.TStar_eq];
end

% -------------------------------------------------------------------------
% Module C1: Main DMPC Solve on FIXED Validated Target yStar_T (Eq. 23)
% -------------------------------------------------------------------------
settings = DMPCSolverSettings();
if clgaOpts.useAnalyticalGradients
    mainOpts = optimoptions('fmincon', ...
        'Algorithm', 'sqp', ...
        'Display', 'off', ...
        'SpecifyObjectiveGradient', true, ...
        'SpecifyConstraintGradient', true, ...
        'MaxIterations', 1000, ...
        'MaxFunctionEvaluations', 30000, ...
        'OptimalityTolerance', clgaOpts.mainOptimalityTol, ...
        'ConstraintTolerance', clgaOpts.mainConstraintTol, ...
        'StepTolerance', clgaOpts.mainStepTol);
else
    mainOpts = settings.primary_options;
end

planValid = false;
moveSource = "";
solveOk = false;
Ustar = NaN(Np, 1);
fval = NaN;
exitflag = NaN;
solverRec = BuildSolverDiagnostic();
attemptRecs = solverRec;
lambdaOut = struct('lower', zeros(Np, 1), 'upper', zeros(Np, 1), ...
                   'eqnonlin', zeros(3, 1), 'ineqnonlin', []);
vStar_T = NaN;
uCmd = NaN;
cachedU = [];
cachedRollout = struct();

tDmpc = tic;
if proj.valid
    yStar = proj.yStar_T;
    vStar_T = yStar(2);

    % Projection is disabled inside SolveValidatedDMPC: target yStar is FIXED.
    % Deterministic witness U_wit is provided solely as a same-target retry start.
    fixedCtx = struct( ...
        'enabled', false, ...
        'fixed_target_mode', true, ...
        'raw_target', [ref.yBar_T, (Vehicle_Type(2)/Vehicle_Type(5))*(Vehicle_Type(6)*ref.yBar_T(2)^2 + Vehicle_Type(1)*Vehicle_Type(3)*Vehicle_Type(4))], ...
        'applied_target', [yStar, proj.TStar_eq], ...
        'witness_start', proj.U_wit, ...
        'scaled_retry', logical(clgaOpts.useAnalyticalGradients), ...
        'control_scale', clgaOpts.u_s, ...
        'terminal_scales', [clgaOpts.d_s; clgaOpts.v_s; clgaOpts.u_s], ...
        'retry_options', mainOpts);

    [uSol, fval, exitflag, ~, solverRec, attemptRecs, ~, lambdaOut] = SolveValidatedDMPC( ...
        @main_objective, u0_warm, lb, ub, @main_terminal_constraints, ...
        mainOpts, vehicleCtx.step, vehicleCtx.receiver, fixedCtx);

    % Record exact terminal target info onto solverRec
    solverRec.raw_terminal_target = fixedCtx.raw_target;
    solverRec.applied_terminal_target = fixedCtx.applied_target;
    solverRec.terminal_projection_used = proj.projectionActive;
    solverRec.terminal_projection_solve_time = proj.solveTime;

    if solverRec.solution_ok
        Ustar = uSol(:);
        uCmd = Ustar(1);
        solveOk = true;
        planValid = true;
        moveSource = "main_dmpc_optimal";
    else
        % Main DMPC failed on fixed target: fall back to verified feasible witness plan
        Ustar = proj.U_wit(:);
        uCmd = Ustar(1);
        fval = main_objective(Ustar);
        solveOk = false;
        planValid = true;
        moveSource = "verified_terminal_witness_backup";
        solverRec.fallback_used = true;
        solverRec.fallback_type = "clga_verified_witness_plan";
        solverRec.fallback_reason = "main_dmpc_failed_witness_plan_used";
    end
else
    % Terminal projection failed (e.g. zero anchors with no backup or infeasible state)
    solveOk = false;
    planValid = false;
    uCmd = lb(1); % conservative braking command
    moveSource = "emergency_backup_no_valid_plan";
    solverRec.fallback_used = true;
    solverRec.fallback_type = "clga_no_valid_plan";
    solverRec.fallback_reason = string(proj.failureReason);
end
dmpcTime = toc(tDmpc);

% -------------------------------------------------------------------------
% Module C2: Short-Horizon Verifiable Safety Filter (Eqs. 24, 25, 25a)
% -------------------------------------------------------------------------
tSafe = tic;
safety = FilterCLGAInput(uCmd, X0, Vehicle_Type, Ts, lb(1), ub(1), leadSafetyObs, clgaOpts);
safetyTime = toc(tSafe);
uApplied = safety.uApplied;

% -------------------------------------------------------------------------
% Module C3: Plant Propagation from ACTUAL Executed Input uApplied
% -------------------------------------------------------------------------
Mass = Vehicle_Type(1); Radius = Vehicle_Type(2); g = Vehicle_Type(3);
f = Vehicle_Type(4); Eta = Vehicle_Type(5); Ca = Vehicle_Type(6); Tao = Vehicle_Type(7);
[pNext, vNext, TNext] = VehicleDynamics( ...
    uApplied, Ts, X0(1), X0(2), X0(3), Mass, Radius, g, f, Eta, Ca, Tao);
if isfield(vehicleCtx, 'plantDisturbAccel') && ~isempty(vehicleCtx.plantDisturbAccel) && vehicleCtx.plantDisturbAccel ~= 0
    vNext = vNext + Ts * double(vehicleCtx.plantDisturbAccel);
end
X_next = [pNext, vNext, TNext];

% -------------------------------------------------------------------------
% Module C4: Shifted Assumed Trajectory Rollout from Actual X_next (Eq. 35)
% Explicitly uses nominal vStar_T for the tail equilibrium torque h(vStar_T).
% -------------------------------------------------------------------------
if planValid && isfinite(vStar_T)
    [Pa_next, Va_next, ua_next] = UpdateAssumedTrajectory( ...
        Ustar, pNext, vNext, TNext, Np, Ts, Mass, Radius, g, f, Eta, Ca, Tao, vStar_T);
    broadcastValid = all(isfinite(Pa_next)) && all(isfinite(Va_next));
    broadcastTailMode = "nominal_vStar_T";
else
    % No valid plan: mark broadcast unavailable; keep safe bounded warm-start internally
    ua_next = min(max([u0_warm(2:end); lb(end)], lb), ub);
    roBk = RolloutCLGADynamics(X_next, ua_next, Vehicle_Type, Ts, false);
    Pa_next = roBk.Y(:, 1);
    Va_next = roBk.Y(:, 2);
    broadcastValid = false;
    broadcastTailMode = "broadcast_unavailable_no_plan";
end

% Optimal predicted state trajectory (when valid)
if planValid
    roPlan = main_rollout(Ustar, false);
    X_plan = roPlan.X;
else
    X_plan = NaN(Np + 1, 3);
end

stepOut = struct( ...
    'step', vehicleCtx.step, ...
    'receiver', vehicleCtx.receiver, ...
    'time', vehicleCtx.time, ...
    'X0', X0, ...
    'X_next', X_next, ...
    'Vehicle_Type', Vehicle_Type, ...
    'Np', Np, ...
    'Ts', Ts, ...
    'lb', lb, ...
    'ub', ub, ...
    'u0_warm', u0_warm, ...
    'terminalProjectionU0', terminalProjectionU0, ...
    'nextTerminalWitnessSeed', nextTerminalWitnessSeed, ...
    'projOptsUsed', projOptsUsed, ...
    'termBlend', termBlend, ...
    'edgeKeys', ref.edgeKeys, ...
    'ref', ref, ...
    'edgeInputs', edgeInputs, ...
    'costSpec', costSpec, ...
    'trustStateOut', trustStateOut, ...
    'proj', proj, ...
    'solveOk', solveOk, ...
    'planValid', planValid, ...
    'moveSource', moveSource, ...
    'Ustar', Ustar, ...
    'X_plan', X_plan, ...
    'Cost', fval, ...
    'Exitflg', exitflag, ...
    'lambda', lambdaOut, ...
    'solverRec', solverRec, ...
    'attemptRecs', attemptRecs, ...
    'uCmd', uCmd, ...
    'uApplied', uApplied, ...
    'uApplied_prev', uApplied_prev, ...
    'safety', safety, ...
    'vStar_T', vStar_T, ...
    'Pa_next', Pa_next, ...
    'Va_next', Va_next, ...
    'ua_next', ua_next, ...
    'Xa_next', [Pa_next, Va_next], ...
    'broadcastValid', broadcastValid, ...
    'broadcastTailMode', broadcastTailMode, ...
    'timing', struct('refTime', refTime, 'projTime', proj.solveTime, ...
                     'projStep1Time', proj.step1SolveTime, 'projLayer1Time', proj.layer1SolveTime, ...
                     'projLayer2Time', proj.layer2SolveTime, ...
                     'dmpcTime', dmpcTime, 'safetyTime', safetyTime));

    function [J, gradU] = main_objective(u)
        needGrad = nargout >= 2;
        ro = main_rollout(u, needGrad);
        if needGrad
            [J, gradU] = ref.costFromRolloutFun(u, ro);
        else
            J = ref.costFromRolloutFun(u, ro);
        end
    end

    function [c, ceq, gc, gceq] = main_terminal_constraints(u)
        needGrad = nargout >= 3;
        ro = main_rollout(u, needGrad);
        c = [];
        ceq = [ro.Y_T(1) - yStar(1);
               ro.Y_T(2) - yStar(2);
               ro.e_T];
        if needGrad
            gc = [];
            gceq = ro.J_term_u'; % Np x 3
        end
    end

    function ro = main_rollout(u, needGrad)
        % X0 and the model are fixed within this call. Reuse only an exact
        % control-vector match, including across solver retries.
        u = double(u(:));
        if ~isequal(cachedU, u) || (needGrad && ~isfield(cachedRollout, 'J_term_u'))
            cachedRollout = RolloutCLGADynamics(X0, u, Vehicle_Type, Ts, needGrad);
            cachedU = u;
        end
        ro = cachedRollout;
    end
end
