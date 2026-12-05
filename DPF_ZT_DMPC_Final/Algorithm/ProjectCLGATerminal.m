function proj = ProjectCLGATerminal(X0, yBar_T, Vehicle_Type, Np, Ts, lb, ub, u0_hint, clgaOpts)
% ProjectCLGATerminal Module B: Two-layer exact 2D [p, v] terminal reachability
% check, output projection, equilibrium-constrained witness selection, and
% derivative branch classification.
%
% Implements CLGA V2.5 Eqs. (16)-(21) and Stage 1 Interface Contract 3:
%   1) Feasibility check for yBar_T with exact equilibrium e_T = T_N - h(v_N) = 0
%      and input box lb <= U <= ub (Eqs. 17a, 17b).
%   2) Layer-1 exact 2D [p, v] output projection minimizing 0.5*||Y_T - yBar_T||^2_{W_T}
%      subject to e_T = 0 and lb <= U <= ub (Eq. 17, NO witness penalty in Layer 1).
%   3) Layer-2 witness selection minimizing 0.5*||U - U_ref||^2_{R_U} at FIXED yStar_T
%      and e_T = 0 (Eq. 18), with independent rollout verification.
%   4) Branch classification distinguishing Eq. (21) locally robust interior
%      reachability from reachable boundary / projected active branches.

tStart = tic;
X0 = reshape(double(X0), 1, 3);
yBar_T = reshape(double(yBar_T), 1, 2);
Vehicle_Type = reshape(double(Vehicle_Type), 1, 7);
lb = double(lb(:));
ub = double(ub(:));

if nargin < 8 || isempty(u0_hint)
    u0_hint = zeros(Np, 1);
else
    u0_hint = double(u0_hint(:));
end
if nargin < 9 || isempty(clgaOpts)
    clgaOpts = CLGADefaultOptions();
end

W_T = 0.5 * (clgaOpts.W_T + clgaOpts.W_T');
if isempty(clgaOpts.R_U)
    R_U = eye(Np);
else
    R_U = 0.5 * (clgaOpts.R_U + clgaOpts.R_U');
end

proj = empty_proj_result(yBar_T, Np);
if any(~isfinite(X0)) || any(~isfinite(yBar_T)) || any(~isfinite(lb)) || any(~isfinite(ub))
    proj.failureReason = "nonfinite_terminal_input";
    proj.solveTime = toc(tStart);
    return
end

% Reference torque sequence U_ref = h(vBar_T) * 1 for Layer-2 witness selection (Eq. 18)
Mass = Vehicle_Type(1); Radius = Vehicle_Type(2); g = Vehicle_Type(3);
f = Vehicle_Type(4); Eta = Vehicle_Type(5); Ca = Vehicle_Type(6);
h_vBar = (Radius / Eta) * (Ca * yBar_T(2)^2 + Mass * g * f);
h_v0   = (Radius / Eta) * (Ca * X0(2)^2 + Mass * g * f);
U_ref  = h_vBar * ones(Np, 1);

% Build deterministic, reproducible candidate start list
starts = build_deterministic_starts(u0_hint, lb, ub, h_vBar, h_v0, clgaOpts.projectionMaxStarts);
proj.reproStarts = starts;

% Analytical-gradient SQP options
sqpOpts = optimoptions('fmincon', ...
    'Algorithm', 'sqp', ...
    'Display', 'off', ...
    'SpecifyObjectiveGradient', true, ...
    'SpecifyConstraintGradient', true, ...
    'MaxIterations', 600, ...
    'MaxFunctionEvaluations', 15000, ...
    'OptimalityTolerance', 1e-10, ...
    'ConstraintTolerance', 1e-10, ...
    'StepTolerance', 1e-12, ...
    'FunctionTolerance', 1e-12);

% -------------------------------------------------------------------------
% Fast analytical shortcut for Np == 1 (Output independent of u(1); e_1=0 linear in u(1))
% -------------------------------------------------------------------------
if Np == 1
    proj = solve_single_step_horizon(proj, X0, yBar_T, Vehicle_Type, Ts, lb, ub, W_T, clgaOpts, tStart);
    return
end

% Fast-path flags for Eq. (20a) active-projection directional FD perturbations
skipStep1 = isfield(clgaOpts, 'projSkipStep1ForActiveFD') && logical(clgaOpts.projSkipStep1ForActiveFD);
skipLayer2 = isfield(clgaOpts, 'projSkipLayer2ForActiveFD') && logical(clgaOpts.projSkipLayer2ForActiveFD);

% -------------------------------------------------------------------------
% Step 1: Candidate Reachability Check (Eqs. 17a, 17b)
% -------------------------------------------------------------------------
tStep1 = tic;
% Quick zero-solver check on deterministic starts (e.g. steady-state equilibrium)
candidateFound = false;
bestU = [];
bestVer = struct();
if ~skipStep1
    for k = 1:size(starts, 2)
        uk = starts(:, k);
        ver = verify_witness(X0, uk, yBar_T, Vehicle_Type, Ts, lb, ub, clgaOpts);
        if ver.allOk
            candidateFound = true;
            bestU = uk;
            bestVer = ver;
            break
        end
    end
end

% If no start immediately passed, attempt Eq. (17b) feasibility with Layer-2
% smooth objective under HARD y_T == yBar_T and e_T == 0 constraints.
% Because y_T == yBar_T is enforced as a hard equality, R_U never alters yStar_T.
layer2AlreadySolved = false;
if ~candidateFound && ~skipStep1
    objWit = @(u) witness_objective(u, U_ref, R_U);
    conCand = @(u) fixed_target_constraints(X0, u, yBar_T, Vehicle_Type, Ts);
    nTry = min(3, size(starts, 2));
    bestWitObj = Inf;
    for k = 1:nTry
        try
            [uk, ~, ~] = fmincon(objWit, starts(:, k), [], [], [], [], lb, ub, conCand, sqpOpts);
        catch
            continue
        end
        uk = min(max(uk(:), lb), ub);
        ver = verify_witness(X0, uk, yBar_T, Vehicle_Type, Ts, lb, ub, clgaOpts);
        if ver.allOk
            wObj = 0.5 * (uk - U_ref)' * R_U * (uk - U_ref);
            if ~candidateFound || wObj < bestWitObj
                candidateFound = true;
                bestWitObj = wObj;
                bestU = uk;
                bestVer = ver;
                layer2AlreadySolved = true;
            end
        end
    end
end

if candidateFound
    proj.step1SolveTime = toc(tStep1);
    proj.candidateWitnessFound = true;
    proj.projectionActive = false;
    proj.yStar_T = yBar_T;
    proj.layer1Objective = 0.0;
    proj.layer1Status = "candidate_reachable";
    proj.layer1Exitflag = 1;
    proj.layer1SolverConverged = true;
    proj.layer1EquilibriumResidual = bestVer.residuals.eq;
    proj.layer1BoundResidual = bestVer.residuals.bound;
    proj.verificationScope = "witness_feasibility_verified_candidate_reachable";

    % Optional Layer-2 witness refinement at fixed yStar_T = yBar_T
    if ~layer2AlreadySolved && clgaOpts.runSecondaryWitnessOnFeasible
        [uWit, l2Status, l2Ver] = solve_layer2_witness( ...
            X0, yBar_T, Vehicle_Type, Ts, lb, ub, U_ref, R_U, bestU, sqpOpts, clgaOpts);
        if l2Ver.allOk
            bestU = uWit;
            bestVer = l2Ver;
            proj.layer2Status = l2Status;
        else
            proj.layer2Status = "kept_step1_witness";
        end
    else
        proj.layer2Status = ternary_str(layer2AlreadySolved, "solved_in_step1_fixed_target", "step1_direct_witness");
    end

    proj = finalize_projection(proj, X0, bestU, bestVer, Vehicle_Type, Ts, lb, ub, clgaOpts, tStart);
    return
end

% -------------------------------------------------------------------------
% Step 2: Layer-1 Exact 2D [p, v] Output Projection (Eq. 17)
% Minimizes ONLY 0.5*||Y_T(U) - yBar_T||^2_{W_T} s.t. e_T(U) = 0, lb <= U <= ub.
% -------------------------------------------------------------------------
proj.step1SolveTime = toc(tStep1);
tLayer1 = tic;
proj.candidateWitnessFound = false;
cachedU = [];
cachedRollout = struct();
objProj = @cached_projection_objective;
conEq = @cached_equilibrium_constraint;

nStarts = size(starts, 2);
earlyStopL1 = isfield(clgaOpts, 'projectionLayer1EarlyStop') && logical(clgaOpts.projectionLayer1EarlyStop);
l1StartExitflags = NaN(1, nStarts);
l1StartObjs      = NaN(1, nStarts);
l1StartOpt       = NaN(1, nStarts);
l1StartTargets   = NaN(nStarts, 2);
l1StartsEval     = 0;

bestL1Obj = Inf;
bestL1U = [];
bestL1Target = [NaN, NaN];
bestL1Ver = struct('eqAndBoundOk', false);
bestL1Exitflag = NaN;
bestL1FirstOrderOpt = NaN;
bestL1StartIdx = NaN;
bestL1Lambda = struct();
validCount = 0;

for k = 1:nStarts
    l1StartsEval = l1StartsEval + 1;
    try
        [uk, ~, exitK, outK, lamK] = fmincon(objProj, starts(:, k), [], [], [], [], lb, ub, conEq, sqpOpts);
    catch
        l1StartExitflags(k) = -99;
        continue
    end
    l1StartExitflags(k) = double(exitK);
    if isstruct(outK) && isfield(outK, 'firstorderopt') && ~isempty(outK.firstorderopt)
        l1StartOpt(k) = double(outK.firstorderopt);
    end
    if any(~isfinite(uk))
        continue
    end
    uk = min(max(uk(:), lb), ub);
    ro = RolloutCLGADynamics(X0, uk, Vehicle_Type, Ts, false);
    yCand = ro.Y_T;
    ver = verify_witness(X0, uk, yCand, Vehicle_Type, Ts, lb, ub, clgaOpts);
    if ver.allOk
        validCount = validCount + 1;
        dy = (yCand - yBar_T)';
        l1Obj = 0.5 * (dy' * W_T * dy);
        l1StartObjs(k) = l1Obj;
        l1StartTargets(k, :) = yCand;
        % Fixed deterministic selection rule: strictly smaller Layer-1 objective
        % (or tie-break in favor of SQP-converged exitflag > 0)
        isBetter = (l1Obj < bestL1Obj - 1e-14) || ...
                   (abs(l1Obj - bestL1Obj) <= 1e-14 && (exitK > 0) && ~(bestL1Exitflag > 0));
        if isBetter
            bestL1Obj = l1Obj;
            bestL1U = uk;
            bestL1Target = yCand;
            bestL1Ver = ver;
            bestL1Exitflag = double(exitK);
            bestL1FirstOrderOpt = l1StartOpt(k);
            bestL1StartIdx = k;
            bestL1Lambda = lamK;
        end
        if earlyStopL1 && exitK > 0
            break
        end
    end
end

proj.layer1StartExitflags = l1StartExitflags;
proj.layer1StartObjectives = l1StartObjs;
proj.layer1StartsEvaluated = l1StartsEval;

if validCount == 0
    proj.layer1SolveTime = toc(tLayer1);
    proj.valid = false;
    proj.candidateReachable = false;
    proj.witnessFeasible = false;
    proj.locallyConverged = false;
    proj.globalOptimalityBasis = "infeasible_or_failed";
    proj.layer1Status = "no_feasible_equilibrium_witness";
    proj.layer1Exitflag = -2;
    proj.layer1SolverConverged = false;
    proj.verificationScope = "unverified_infeasible_or_failed";
    proj.layer2Status = "skipped";
    proj.branch = "infeasible_or_failed";
    proj.failureReason = "layer1_projection_found_no_equilibrium_feasible_sequence";
    proj.solveTime = toc(tStart);
    return
end

proj.layer1SolveTime = toc(tLayer1);
proj.layer1Objective = bestL1Obj;
proj.layer1Exitflag = bestL1Exitflag;
proj.layer1FirstOrderOpt = bestL1FirstOrderOpt;
proj.layer1StartUsed = bestL1StartIdx;
proj.layer1EquilibriumResidual = bestL1Ver.residuals.eq;
proj.layer1BoundResidual = bestL1Ver.residuals.bound;
proj.layer1SolverConverged = isfinite(bestL1Exitflag) && (bestL1Exitflag > 0);
proj.yStar_T = bestL1Target;
proj.layer1U = bestL1U;
proj.layer1LambdaEq = bestL1Lambda.eqnonlin;
proj.layer1LambdaLower = bestL1Lambda.lower;
proj.layer1LambdaUpper = bestL1Lambda.upper;
% Check whether Layer-1 projection actually reached yBar_T within tolerance
verAgainstRaw = verify_witness(X0, bestL1U, yBar_T, Vehicle_Type, Ts, lb, ub, clgaOpts);
if verAgainstRaw.allOk
    proj.yStar_T = yBar_T;
    proj.projectionActive = false;
    proj.candidateWitnessFound = true;
    proj.layer1Status = "candidate_reached_via_layer1";
    proj.verificationScope = "witness_feasibility_verified_candidate_reachable";
else
    proj.projectionActive = true;
    proj.layer1Status = "projected_exact_2d";
    if proj.layer1SolverConverged
        proj.verificationScope = "witness_feasibility_and_local_sqp_convergence_verified_not_global";
    else
        proj.verificationScope = "witness_feasibility_verified_only_sqp_unconverged";
    end
end

% -------------------------------------------------------------------------
% Step 3: Layer-2 Witness Selection at FIXED yStar_T (Eq. 18)
% -------------------------------------------------------------------------
tLayer2 = tic;
if skipLayer2
    finalU = bestL1U;
    finalVer = bestL1Ver;
    proj.layer2Status = "skipped_for_active_fd";
    proj.layer2Residuals = bestL1Ver.residuals;
else
    [uWit, l2Status, l2Ver] = solve_layer2_witness( ...
        X0, proj.yStar_T, Vehicle_Type, Ts, lb, ub, U_ref, R_U, bestL1U, sqpOpts, clgaOpts);

    if l2Ver.allOk
        finalU = uWit;
        finalVer = l2Ver;
        proj.layer2Status = l2Status;
        proj.layer2Residuals = l2Ver.residuals;
    else
        % Never compromise Layer-1 verified feasibility if Layer-2 polish fails
        finalU = bestL1U;
        finalVer = verify_witness(X0, bestL1U, proj.yStar_T, Vehicle_Type, Ts, lb, ub, clgaOpts);
        proj.layer2Status = "fallback_to_layer1_witness";
        proj.layer2Residuals = l2Ver.residuals;
    end
end
proj.layer2SolveTime = toc(tLayer2);

proj = finalize_projection(proj, X0, finalU, finalVer, Vehicle_Type, Ts, lb, ub, clgaOpts, tStart);
if proj.valid && proj.projectionActive && isfield(clgaOpts, 'terminalDiffMode') && ...
        clgaOpts.terminalDiffMode == "analytical_layer1_kkt"
    tSensitivity = tic;
    comparable = abs(l1StartObjs - bestL1Obj) <= max(1e-12, 1e-9 * abs(bestL1Obj));
    otherTargets = abs(l1StartTargets(comparable, :) - bestL1Target);
    if any(otherTargets > [clgaOpts.terminalTolPos, clgaOpts.terminalTolVel], 'all')
        proj.layer1KktStatus = "competing_multistart_targets";
    else
        proj = layer1_projection_sensitivity(proj, X0, Vehicle_Type, Ts, lb, ub, W_T, clgaOpts);
    end
    proj.layer1SensitivityTime = toc(tSensitivity);
    proj.solveTime = toc(tStart);
end

    function ro = projection_rollout(u, needGrad)
        u = double(u(:));
        if ~isequal(cachedU, u) || (needGrad && ~isfield(cachedRollout, 'J_term_u'))
            cachedRollout = RolloutCLGADynamics(X0, u, Vehicle_Type, Ts, needGrad);
            cachedU = u;
        end
        ro = cachedRollout;
    end

    function [fval, grad] = cached_projection_objective(u)
        needGrad = nargout >= 2;
        ro = projection_rollout(u, needGrad);
        dy = (ro.Y_T - yBar_T)';
        fval = 0.5 * (dy' * W_T * dy);
        if needGrad
            wdy = W_T * dy;
            grad = ro.dp_du(end, :)' * wdy(1) + ro.dv_du(end, :)' * wdy(2);
        end
    end

    function [c, ceq, gc, gceq] = cached_equilibrium_constraint(u)
        needGrad = nargout >= 3;
        ro = projection_rollout(u, needGrad);
        c = [];
        ceq = ro.e_T;
        if needGrad
            gc = [];
            gceq = ro.J_term_u(3, :)';
        end
    end
end

function proj = layer1_projection_sensitivity(proj, X0, vehType, Ts, lb, ub, W, opts)
% Differentiate the selected Layer-1 optimizer. Layer 2 only selects a witness.
u = proj.layer1U;
lambda = proj.layer1LambdaEq;
muLo = proj.layer1LambdaLower(:);
muHi = proj.layer1LambdaUpper(:);
proj.layer1KktStatus = "solver_or_multiplier_unverified";
if ~proj.layer1SolverConverged || numel(lambda) ~= 1 || ...
        numel(muLo) ~= numel(u) || numel(muHi) ~= numel(u) || ...
        any(~isfinite([lambda; muLo; muHi]))
    return
end

atLo = abs(u - lb) <= opts.kktActiveTol;
atHi = abs(u - ub) <= opts.kktActiveTol;
free = ~(atLo | atHi);
proj.layer1KktStatus = "weak_box_or_no_free_directions";
if ~any(free) || any(atLo & atHi) || ...
        any(muLo(atLo) <= opts.kktMultiplierTol) || any(muHi(atHi) <= opts.kktMultiplierTol) || ...
        any(abs(muLo(~atLo)) > opts.kktMultiplierTol) || any(abs(muHi(~atHi)) > opts.kktMultiplierTol)
    return
end

ro = RolloutCLGADynamics(X0, u, vehType, Ts, true);
Ju = ro.J_term_u(1:2, free);
Jx = ro.J_term_x0(1:2, :);
g = ro.J_term_u(3, free)';
r = W * (ro.Y_T - proj.yBar_T)';
stationarity = ro.J_term_u(1:2,:)' * r + ro.J_term_u(3,:)' * lambda - muLo + muHi;
proj.layer1KktStationarity = norm(stationarity, inf);
proj.layer1KktStatus = "stationarity_or_equality_rank_failed";
if proj.layer1KktStationarity > opts.tauKKT || norm(g) <= opts.interiorRankTol
    return
end

vU = ro.dv_du(end, free);
vX = ro.dv_dx0(end, :);
H = Ju' * W * Ju - lambda * ro.d2h * (vU' * vU);
Hux = Ju' * W * Jx - lambda * ro.d2h * (vU' * vX);
psi = [r(1), r(2) - lambda * ro.dh_vec(end), lambda];
curvature = -2 * Ts * vehType(6) / vehType(1);
for k = numel(u):-1:1
    vU = ro.dv_du(k, free);
    weight = curvature * psi(2);
    H = H + weight * (vU' * vU);
    Hux = Hux + weight * (vU' * ro.dv_dx0(k, :));
    psi = psi * ro.A_steps(:, :, k);
end
H = (H + H') / 2;

Z = null(g');
[~, notPositive] = chol(Z' * H * Z);
proj.layer1KktStatus = "reduced_curvature_or_conditioning_failed";
if notPositive ~= 0
    return
end
K = [H, g; g', 0];
rhs = [Ju' * W, -Hux; zeros(1,2), -ro.J_term_x0(3,:)];
[Kscaled, scale] = EquilibrateCLGAKKT(K);
proj.layer1KktRcond = rcond(Kscaled);
if ~isfinite(proj.layer1KktRcond) || proj.layer1KktRcond < 1 / opts.kktCondTol
    return
end
sol = scale .* (Kscaled \ (scale .* rhs));
proj.layer1KktLinResidual = norm(K * sol - rhs, inf) / max(1, norm(rhs, inf));
proj.layer1KktStatus = "linear_residual_failed";
if any(~isfinite(sol), 'all') || proj.layer1KktLinResidual > opts.tauLinRes
    return
end
proj.C_ybar = Ju * sol(1:end-1, 1:2);
proj.C_x = Jx + Ju * sol(1:end-1, 3:5);
proj.layer1KktStatus = "accepted";
end

% =========================================================================
% Finalization & Step 4 Branch Classification (Eq. 21 vs Eq. 20a)
% =========================================================================
function proj = finalize_projection(proj, X0, uWit, ver, Vehicle_Type, Ts, lb, ub, clgaOpts, tStart)
ro = RolloutCLGADynamics(X0, uWit, Vehicle_Type, Ts, true);
J_term = ro.J_term_u; % 3 x Np
sv = svd(J_term);
if numel(sv) >= 3
    sigmaMin = sv(3);
else
    sigmaMin = 0;
end
jRank = sum(sv > clgaOpts.interiorRankTol);
boxMargin = min([min(uWit - lb), min(ub - uWit)]);

proj.valid = ver.allOk;
proj.candidateReachable = logical(ver.allOk && ~proj.projectionActive);
proj.witnessFeasible = logical(ver.allOk);
proj.locallyConverged = logical(proj.layer1SolverConverged);
if ~ver.allOk
    proj.globalOptimalityBasis = "infeasible_or_failed";
elseif numel(uWit) == 1
    proj.globalOptimalityBasis = "unique_single_step_analytical_global";
elseif ~proj.projectionActive
    proj.globalOptimalityBasis = "candidate_exact_zero_distance_global";
elseif proj.layer1SolverConverged
    proj.globalOptimalityBasis = "not_certified_nonconvex_multistart_local_sqp";
else
    proj.globalOptimalityBasis = "not_certified_feasible_witness_only_unconverged";
end
proj.U_wit = uWit;
proj.X_wit = ro.X;
proj.TStar_eq = ro.h_T;
proj.residuals = ver.residuals;
proj.boxMargin = boxMargin;
proj.jacobianSigmaMin = sigmaMin;
proj.jacobianRank = jRank;

% Sufficient condition for Eq. (21): candidate reached + strict box interior + full row rank 3
isInterior = (~proj.projectionActive) && ...
             (boxMargin > clgaOpts.interiorBoxMargin) && ...
             (jRank == 3) && ...
             (sigmaMin > clgaOpts.interiorRankTol);

proj.locallyRobustInterior = isInterior;
if isInterior
    proj.branch = "interior_identity";
    proj.C_ybar = eye(2);
    proj.C_x = zeros(2, 3);
elseif proj.projectionActive
    proj.branch = "projected_active";
    proj.C_ybar = NaN(2, 2);
    proj.C_x = NaN(2, 3);
else
    % Candidate feasible at current point, but on boundary or rank-deficient:
    % Eq. (21) does NOT justify setting C_x = 0!
    proj.branch = "reachable_boundary_or_rank_deficient";
    proj.C_ybar = NaN(2, 2);
    proj.C_x = NaN(2, 3);
end

% Deterministic geometric branch signature of the 2D projection map P_{Y_T}:
% Distinguishes reachable identity (P0), active boundary projection (P1),
% and failure. Avoids encoding non-unique Np-D witness U_wit touches; local
% smoothness on P1 faces is verified by directional slope consistency in
% DifferentiateCLGAStep.
if ~proj.valid
    proj.branchSignature = "infeasible_or_failed|P0";
elseif proj.projectionActive
    proj.branchSignature = "projected_active|P1";
else
    proj.branchSignature = "reachable_exact|P0";
end

proj.solveTime = toc(tStart);
end

% =========================================================================
% Np == 1 Exact Analytical Case (Test Case 5)
% =========================================================================
function proj = solve_single_step_horizon(proj, X0, yBar_T, Vehicle_Type, Ts, lb, ub, W_T, clgaOpts, tStart)
Mass = Vehicle_Type(1); Radius = Vehicle_Type(2); g = Vehicle_Type(3);
f = Vehicle_Type(4); Eta = Vehicle_Type(5); Ca = Vehicle_Type(6); Tao = Vehicle_Type(7);

p1 = X0(1) + Ts * X0(2);
v1 = X0(2) + (Ts / Mass) * (Eta * X0(3) / Radius - Ca * X0(2)^2 - Mass * g * f);
h1 = (Radius / Eta) * (Ca * v1^2 + Mass * g * f);
% T1 = (1 - Ts/Tao)*T0 + (Ts/Tao)*u1 == h1
u1 = (h1 - (1 - Ts / Tao) * X0(3)) * (Tao / Ts);
if ~isfinite(u1) || u1 < lb(1) - clgaOpts.terminalTolBound || u1 > ub(1) + clgaOpts.terminalTolBound
    proj.valid = false;
    proj.candidateReachable = false;
    proj.witnessFeasible = false;
    proj.locallyConverged = false;
    proj.globalOptimalityBasis = "infeasible_or_failed";
    proj.layer1Status = "infeasible_single_step_equilibrium";
    proj.branch = "infeasible_or_failed";
    proj.failureReason = "single_step_equilibrium_torque_outside_box";
    proj.solveTime = toc(tStart);
    return
end
u1 = min(max(u1, lb(1)), ub(1));
yStar = [p1, v1];
verRaw = verify_witness(X0, u1, yBar_T, Vehicle_Type, Ts, lb, ub, clgaOpts);
verStar = verify_witness(X0, u1, yStar, Vehicle_Type, Ts, lb, ub, clgaOpts);
dy = (yStar - yBar_T)';

proj.yStar_T = yStar;
proj.candidateWitnessFound = verRaw.allOk;
proj.projectionActive = ~verRaw.allOk;
proj.layer1Exitflag = 1;
proj.layer1SolverConverged = true;
proj.verificationScope = "single_step_analytical_exact";
proj.layer1Objective = 0.5 * (dy' * W_T * dy);
proj.layer1Status = ternary_str(verRaw.allOk, "single_step_candidate_reachable", "single_step_unique_projection");
proj.layer2Status = "single_step_unique_witness";
proj.layer2Residuals = verStar.residuals;
proj = finalize_projection(proj, X0, u1, verStar, Vehicle_Type, Ts, lb, ub, clgaOpts, tStart);
% For Np==1, exact analytical derivatives are known too: C_ybar = 0, C_x = d[p1;v1]/dX0
proj.C_ybar = zeros(2, 2);
proj.C_x = [1, Ts, 0;
            0, 1 - 2 * Ts * Ca * X0(2) / Mass, Ts * Eta / (Mass * Radius)];
end

% =========================================================================
% Objectives, Constraints, Layer-2 Witness, Verification, and Starts
% =========================================================================
function [c, ceq, gc, gceq] = fixed_target_constraints(X0, u, yTarget, Vehicle_Type, Ts)
needGrad = (nargout >= 3);
ro = RolloutCLGADynamics(X0, u, Vehicle_Type, Ts, needGrad);
c = [];
ceq = [ro.Y_T(1) - yTarget(1);
       ro.Y_T(2) - yTarget(2);
       ro.e_T];
if needGrad
    gc = [];
    gceq = ro.J_term_u'; % Np x 3 (columns = constraint gradients)
end
end

function [fval, grad] = witness_objective(u, U_ref, R_U)
du = u(:) - U_ref(:);
fval = 0.5 * (du' * R_U * du);
if nargout >= 2
    grad = R_U * du;
end
end

function [uWit, status, ver] = solve_layer2_witness(X0, yStar_T, Vehicle_Type, Ts, lb, ub, U_ref, R_U, uInit, sqpOpts, clgaOpts)
objWit = @(u) witness_objective(u, U_ref, R_U);
conFix = @(u) fixed_target_constraints(X0, u, yStar_T, Vehicle_Type, Ts);
try
    [uWit, ~, exitflag] = fmincon(objWit, uInit, [], [], [], [], lb, ub, conFix, sqpOpts);
    uWit = min(max(uWit(:), lb), ub);
    ver = verify_witness(X0, uWit, yStar_T, Vehicle_Type, Ts, lb, ub, clgaOpts);
    if ver.allOk && exitflag > 0
        status = "layer2_converged";
    elseif ver.allOk
        status = "layer2_verified_nonpositive_flag";
    else
        status = "layer2_verification_failed";
    end
catch
    uWit = uInit;
    ver = verify_witness(X0, uInit, yStar_T, Vehicle_Type, Ts, lb, ub, clgaOpts);
    ver.allOk = false;
    status = "layer2_exception";
end
end

function ver = verify_witness(X0, u, yTarget, Vehicle_Type, Ts, lb, ub, clgaOpts)
u = double(u(:));
finiteOk = all(isfinite(u));
if ~finiteOk
    res = struct('pos', Inf, 'vel', Inf, 'eq', Inf, 'bound', Inf, 'dyn', Inf);
    ver = struct('allOk', false, 'residuals', res);
    return
end
ro = RolloutCLGADynamics(X0, u, Vehicle_Type, Ts, false);
resPos   = abs(ro.Y_T(1) - yTarget(1));
resVel   = abs(ro.Y_T(2) - yTarget(2));
resEq    = abs(ro.e_T);
resBound = max([max(lb - u); max(u - ub); 0]);
resDyn   = 0.0; % Direct VehicleDynamics rollout satisfies plant dynamics exactly
res = struct('pos', resPos, 'vel', resVel, 'eq', resEq, 'bound', resBound, 'dyn', resDyn);
allOk = isfinite(resPos) && isfinite(resVel) && isfinite(resEq) && isfinite(resBound) && ...
        resPos   <= clgaOpts.terminalTolPos && ...
        resVel   <= clgaOpts.terminalTolVel && ...
        resEq    <= clgaOpts.terminalTolEq && ...
        resBound <= clgaOpts.terminalTolBound;
ver = struct('allOk', allOk, 'residuals', res, 'rollout', ro);
end

function starts = build_deterministic_starts(u0_hint, lb, ub, h_vBar, h_v0, maxStarts)
Np = numel(lb);
u0c = min(max(u0_hint(:), lb), ub);
if Np == 1
    uShift = min(max(h_vBar, lb), ub);
else
    uShift = min(max([u0c(2:Np); min(max(h_vBar, lb(end)), ub(end))], lb), ub);
end
uEqBar = min(max(h_vBar * ones(Np, 1), lb), ub);
uEq0   = min(max(h_v0   * ones(Np, 1), lb), ub);
uMid   = 0.5 * (lb + ub);
uLow   = lb + 0.25 * (ub - lb);
uHigh  = lb + 0.75 * (ub - lb);

rawStarts = [u0c, uShift, uEqBar, uEq0, uMid, uLow, uHigh];
starts = unique(rawStarts.', 'rows', 'stable').';
if size(starts, 2) > maxStarts
    starts = starts(:, 1:maxStarts);
end
end

function proj = empty_proj_result(yBar_T, Np)
proj = struct( ...
    'valid', false, ...
    'yBar_T', yBar_T, ...
    'yStar_T', [NaN, NaN], ...
    'TStar_eq', NaN, ...
    'U_wit', NaN(Np, 1), ...
    'X_wit', NaN(Np + 1, 3), ...
    'residuals', struct('pos', NaN, 'vel', NaN, 'eq', NaN, 'bound', NaN, 'dyn', NaN), ...
    'candidateWitnessFound', false, ...
    'candidateReachable', false, ...
    'witnessFeasible', false, ...
    'locallyConverged', false, ...
    'globalOptimalityBasis', "uninitialized", ...
    'projectionActive', false, ...
    'layer1Objective', NaN, ...
    'layer1U', NaN(Np, 1), ...
    'layer1LambdaEq', NaN, ...
    'layer1LambdaLower', NaN(Np, 1), ...
    'layer1LambdaUpper', NaN(Np, 1), ...
    'layer1KktStatus', "not_requested", ...
    'layer1KktStationarity', NaN, ...
    'layer1KktRcond', NaN, ...
    'layer1KktLinResidual', NaN, ...
    'layer1SensitivityTime', 0, ...
    'layer1Status', "", ...
    'layer1Exitflag', NaN, ...
    'layer1FirstOrderOpt', NaN, ...
    'layer1EquilibriumResidual', NaN, ...
    'layer1BoundResidual', NaN, ...
    'layer1SolverConverged', false, ...
    'layer1StartUsed', NaN, ...
    'layer1StartsEvaluated', 0, ...
    'layer1StartExitflags', [], ...
    'layer1StartObjectives', [], ...
    'verificationScope', "unverified", ...
    'layer2Status', "", ...
    'layer2Residuals', struct('pos', NaN, 'vel', NaN, 'eq', NaN, 'bound', NaN, 'dyn', NaN), ...
    'branch', "uninitialized", ...
    'branchSignature', "", ...
    'locallyRobustInterior', false, ...
    'boxMargin', NaN, ...
    'jacobianSigmaMin', NaN, ...
    'jacobianRank', 0, ...
    'C_ybar', NaN(2, 2), ...
    'C_x', NaN(2, 3), ...
    'solveTime', 0, ...
    'step1SolveTime', 0, ...
    'layer1SolveTime', 0, ...
    'layer2SolveTime', 0, ...
    'failureReason', "", ...
    'reproStarts', []);
end

function s = ternary_str(cond, a, b)
if cond
    s = string(a);
else
    s = string(b);
end
end
