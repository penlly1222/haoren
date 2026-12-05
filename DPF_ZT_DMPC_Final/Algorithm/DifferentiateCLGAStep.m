function diffOut = DifferentiateCLGAStep(stepRec, sensIn, evalObsNext, clgaOpts)
% DifferentiateCLGAStep Module E: Per-step directional KKT differentiation,
% terminal coupling, safety boundary propagation, state/assumed-trajectory
% recursion, and closed-loop loss sensitivity.
%
% Implements CLGA V2.5 Eqs. (11)-(12), (14), (20)-(21), (25a), (27)-(28),
% (31)-(37), and (40) for Stage 1 Interface Contract 5.
%
% Matrix layout conventions (Section 2):
%   nIn = size(stepRec.edgeKeys, 1)  (0 for V1 -> zero-column arrays)
%   DUstar    : Np x nIn
%   Sx_next   : 3 x nIn
%   Sa_p_next : (Np+1) x nIn, Sa_v_next : (Np+1) x nIn
%   Su_prev   : 1 x nIn (stored only for Eq. 28 control-change loss)

Np = stepRec.Np;
Ts = stepRec.Ts;
X0 = reshape(double(stepRec.X0), 1, 3);
X_next = reshape(double(stepRec.X_next), 1, 3);
Vehicle_Type = reshape(double(stepRec.Vehicle_Type), 1, 7);
nIn = size(stepRec.edgeKeys, 1);

if nargin < 2 || isempty(sensIn)
    sensIn = init_zero_sensitivity(Np, nIn);
end
if nargin < 4 || isempty(clgaOpts)
    clgaOpts = CLGADefaultOptions();
end

% -------------------------------------------------------------------------
% 1. Evaluate actual single-step closed-loop loss ell(k) (Eqs. 27-28)
% -------------------------------------------------------------------------
[ell_k, ellParts, lossEvalValid] = eval_step_loss(stepRec, evalObsNext, clgaOpts);

% Zero incoming edges (e.g. V1): trivial zero-column sensitivity output
if nIn == 0
    sensNext = init_zero_sensitivity(Np, 0);
    alpha0 = 1.0;
    blend0 = false;
    if isfield(stepRec, 'termBlend') && isstruct(stepRec.termBlend)
        alpha0 = double(stepRec.termBlend.alpha_eff);
        blend0 = logical(stepRec.termBlend.blendApplied);
    end
    diffOut = struct( ...
        'nIn', 0, ...
        'edgeKeys', zeros(0, 2), ...
        'ell', ell_k, ...
        'ellParts', ellParts, ...
        'lossEvalValid', lossEvalValid, ...
        'D_ell', zeros(1, 0), ...
        'D_ell_pos', zeros(1, 0), ...
        'D_ell_vel', zeros(1, 0), ...
        'D_ell_du', zeros(1, 0), ...
        'alpha_eff', alpha0, ...
        'termBlendApplied', blend0, ...
        'DyRaw', zeros(2, 0), ...
        'DyShift', zeros(2, 0), ...
        'DyBar', zeros(2, 0), ...
        'DyStar', zeros(2, 0), ...
        'DUstar', zeros(Np, 0), ...
        'DuCmd', zeros(1, 0), ...
        'DuApplied', zeros(1, 0), ...
        'sensNext', sensNext, ...
        'r_KKT', 0, ...
        'r_stat', 0, ...
        'r_prim', 0, ...
        'r_comp', 0, ...
        'r_pred', compute_pred_residual(X0, stepRec.uApplied, X_next, Vehicle_Type, Ts), ...
        'linRes', zeros(1, 0), ...
        'kktCond', 1, ...
        'kktCondRaw', 1, ...
        'kktFactorizations', 0, ...
        'extraTerminalSolves', 0, ...
        'activeLbIdx', zeros(0, 1), ...
        'activeUbIdx', zeros(0, 1), ...
        'termSensMode', "no_incoming_edges", ...
        'termDiffScheme', strings(1, 0), ...
        'termOneSidedSign', zeros(1, 0), ...
        'termBranchChanged', false(1, 0), ...
        'termFdTime_s', 0.0, ...
        'termProjDiag', struct([]), ...
        'DyStar_right', zeros(2, 0), ...
        'DyStar_left', zeros(2, 0), ...
        'stepGradValid', true, ...
        'edgeGradValid', true(1, 0), ...
        'invalidReason', strings(1, 0));
    return
end

Sx = sensIn.Sx;             % 3 x nIn
Sa_p = sensIn.Sa_p;         % (Np+1) x nIn
Sa_v = sensIn.Sa_v;         % (Np+1) x nIn
Su_prev = sensIn.Su_prev;   % 1 x nIn
chainValidIn = reshape(logical(sensIn.edgeChainValid), 1, nIn);

invalidReason = repmat("", 1, nIn);
edgeValid = chainValidIn;
r_pred = compute_pred_residual(X0, stepRec.uApplied, X_next, Vehicle_Type, Ts);
gradientBlockReason = "";
if ~any(chainValidIn)
    gradientBlockReason = "prior_chain_broken";
elseif ~isfinite(r_pred) || r_pred > clgaOpts.tauPred
    gradientBlockReason = "prediction_residual_above_tauPred";
elseif isfield(stepRec.ref, 'cthDirectionBoundary') && stepRec.ref.cthDirectionBoundary
    gradientBlockReason = "headway_switch_direction_unverified";
elseif stepRec.proj.valid && (~stepRec.solveOk || ~stepRec.planValid)
    % The main KKT solve below cannot run, so no terminal direction can
    % contribute to this sample's authorization update.
    gradientBlockReason = "main_dmpc_not_optimal";
end

% -------------------------------------------------------------------------
% 2. Terminal Candidate & Corrected Terminal Sensitivity DyStar (Eqs. 14,20,21,32)
%    With optional terminal blending y_in = alpha*y_raw + (1-alpha)*Xa(end,:):
%    Dy_in = alpha*Dy_raw + (1-alpha)*[Sa_p(end,:); Sa_v(end,:)]
% -------------------------------------------------------------------------
DyRaw = stepRec.ref.dyBar_dc; % 2 x nIn (Eq. 14 raw candidate sensitivity)
if isfield(stepRec.ref, 'anchorStatus') && stepRec.ref.anchorStatus == "zero_anchor_fallback_equilibrium_cruise"
    % The backup target [p + Np*Ts*v, v] is generated from the actual ego state.
    DyRaw = [Sx(1, :) + Np * Ts * Sx(2, :); Sx(2, :)];
end
DyShift = [Sa_p(end, :); Sa_v(end, :)]; % 2 x nIn (ego shifted trajectory endpoint sensitivity)
alpha_eff = 1.0;
termBlendApplied = false;
if isfield(stepRec, 'termBlend') && isstruct(stepRec.termBlend)
    alpha_eff = double(stepRec.termBlend.alpha_eff);
    termBlendApplied = logical(stepRec.termBlend.blendApplied);
end
if termBlendApplied && alpha_eff < 1.0
    DyBar = alpha_eff * DyRaw + (1.0 - alpha_eff) * DyShift;
else
    DyBar = DyRaw;
end
proj = stepRec.proj;
DyStar = zeros(2, nIn);
DyStar_right = NaN(2, nIn);
DyStar_left  = NaN(2, nIn);
termDiffScheme = repmat("identity", 1, nIn);
termOneSidedSign = zeros(1, nIn);
termBranchChanged = false(1, nIn);
termSensValid = true(1, nIn);
extraTerminalSolves = 0;
termFdTime_s = 0.0;
termProjDiag = repmat(struct( ...
    'edgeKey', [NaN, NaN], 'mode', "none", 'u0WarmSource', "none", ...
    'eps1', NaN, 'eps2', NaN, 'solveTime_s', 0.0, ...
    'plus1', struct(), 'minus1', struct(), 'plus2', struct(), 'minus2', struct()), 1, nIn);

if strlength(gradientBlockReason) > 0
    DyStar(:) = NaN;
    termSensValid(:) = false;
    termSensMode = "direction_ineligible";
    termDiffScheme(:) = "direction_ineligible";
    invalidReason(:) = gradientBlockReason;
elseif isfield(clgaOpts, 'disableTerminalGrad') && logical(clgaOpts.disableTerminalGrad)
    % Ablation mode: explicitly omit terminal sensitivity from KKT RHS
    DyStar = zeros(2, nIn);
    termSensMode = "ablated_zero_terminal_grad";
    termDiffScheme(:) = "ablated_zero";
elseif ~proj.valid
    termSensMode = "projection_invalid";
    termDiffScheme(:) = "projection_invalid";
    termSensValid(:) = false;
    invalidReason(:) = "terminal_projection_invalid";
elseif proj.locallyRobustInterior
    % Eq. (21): locally robust interior reachability -> identity map on y_in
    DyStar = DyBar;
    termSensMode = "interior_identity";
    termDiffScheme(:) = "interior_identity";
    for m = 1:nIn
        if chainValidIn(m) && any(~isfinite(DyStar(:, m)))
            termSensValid(m) = false;
            invalidReason(m) = "nonfinite_shifted_terminal_sensitivity";
        end
    end
elseif Np == 1 && all(isfinite(proj.C_ybar), 'all') && all(isfinite(proj.C_x), 'all')
    % Exact analytical single-step projection sensitivity (Test Case 5)
    DyStar = proj.C_ybar * DyBar + proj.C_x * Sx;
    termSensMode = "single_step_analytical";
    termDiffScheme(:) = "single_step_analytical";
    for m = 1:nIn
        if chainValidIn(m) && any(~isfinite(DyStar(:, m)))
            termSensValid(m) = false;
            invalidReason(m) = "nonfinite_shifted_terminal_sensitivity";
        end
    end
elseif isfield(clgaOpts, 'terminalDiffMode') && clgaOpts.terminalDiffMode == "analytical_layer1_kkt" && ...
        isfield(proj, 'layer1KktStatus') && proj.layer1KktStatus == "accepted"
    DyStar = proj.C_ybar * DyBar + proj.C_x * Sx;
    termSensMode = "analytical_layer1_kkt";
    termDiffScheme(:) = "analytical_layer1_kkt";
    termSensValid = chainValidIn & all(isfinite(DyStar), 1);
    invalidReason(chainValidIn & ~termSensValid) = "nonfinite_shifted_terminal_sensitivity";
else
    % Eq. (20a): branch-aware joint directional FD on actual ProjectCLGATerminal map
    tFdStart = tic;
    epsT = clgaOpts.projFdEps;
    ratio = clgaOpts.branchSwitchMultiStepRatio;
    aTolB = clgaOpts.branchSwitchAbsTol;
    rTolB = clgaOpts.branchSwitchRelTol;
    termDiffMode = "strict_forward_consistent";
    if isfield(clgaOpts, 'terminalDiffMode') && ~isempty(clgaOpts.terminalDiffMode)
        termDiffMode = lower(string(clgaOpts.terminalDiffMode));
        if termDiffMode == "analytical_layer1_kkt"
            termDiffMode = "strict_forward_consistent";
        end
    end

    fdProjOpts = clgaOpts;
    if isfield(stepRec, 'projOptsUsed') && isstruct(stepRec.projOptsUsed)
        pFields = fieldnames(stepRec.projOptsUsed);
        for pf = 1:numel(pFields)
            fdProjOpts.(pFields{pf}) = stepRec.projOptsUsed.(pFields{pf});
        end
    end

    fdProjOpts.terminalDiffMode = termDiffMode;

    if termDiffMode == "fast_single_start"
        termSensMode = "active_projection_directional_fd_fast_single_start";
        u0_fd_warm = proj.U_wit;
        u0WarmSource = "nominal_witness_U_wit";
        if proj.projectionActive
            fdProjOpts.projectionMaxStarts = 1;
            fdProjOpts.projSkipStep1ForActiveFD = true;
            fdProjOpts.projSkipLayer2ForActiveFD = true;
        end
    else
        % Strict forward-consistent path: identical warm start, reachability check,
        % multi-start rule, Layer-2 witness selection, and tie-break rule as forward step.
        termSensMode = "active_projection_directional_fd";
        if isfield(stepRec, 'terminalProjectionU0') && ~isempty(stepRec.terminalProjectionU0) && ...
                (~isfield(stepRec, 'u0_warm') || ~isequal(stepRec.terminalProjectionU0, stepRec.u0_warm))
            u0_fd_warm = stepRec.terminalProjectionU0;
            u0WarmSource = "nominal_terminal_projection_seed";
        elseif isfield(stepRec, 'u0_warm') && ~isempty(stepRec.u0_warm) && all(isfinite(stepRec.u0_warm))
            u0_fd_warm = double(stepRec.u0_warm(:));
            u0WarmSource = "nominal_step_u0_warm";
        else
            u0_fd_warm = proj.U_wit;
            u0WarmSource = "fallback_witness_U_wit";
        end
        fdProjOpts.projSkipStep1ForActiveFD = false;
        fdProjOpts.projSkipLayer2ForActiveFD = false;
    end

    for m = 1:nIn
        tEdgeFd = tic;
        termProjDiag(m).edgeKey = stepRec.edgeKeys(m, :);
        termProjDiag(m).mode = termSensMode;
        termProjDiag(m).u0WarmSource = u0WarmSource;
        termProjDiag(m).eps1 = epsT;
        if ~chainValidIn(m)
            termSensValid(m) = false;
            termDiffScheme(m) = "prior_chain_broken";
            continue
        end
        dY = DyBar(:, m)';
        dX = Sx(:, m)';
        if any(~isfinite(dY)) || any(~isfinite(dX))
            termSensValid(m) = false;
            termDiffScheme(m) = "nonfinite_direction";
            invalidReason(m) = "nonfinite_shifted_terminal_sensitivity";
            continue
        end
        if norm(dY) == 0 && norm(dX) == 0
            DyStar(:, m) = [0; 0];
            termDiffScheme(m) = "zero_direction";
            continue
        end
        c_m = stepRec.ref.c_latched(m);
        atZero = (c_m <= 1e-12);
        atCap  = (c_m >= clgaOpts.chiCap - 1e-12);

        pPlus = struct('valid', false, 'branchSignature', "", 'yStar_T', [NaN, NaN]);
        pMinus = struct('valid', false, 'branchSignature', "", 'yStar_T', [NaN, NaN]);
        if ~atCap
            pPlus = ProjectCLGATerminal(X0 + epsT * dX, proj.yBar_T + epsT * dY, ...
                Vehicle_Type, Np, Ts, stepRec.lb, stepRec.ub, u0_fd_warm, fdProjOpts);
            extraTerminalSolves = extraTerminalSolves + 1;
            termProjDiag(m).plus1 = pack_proj_pert_diag(pPlus);
            if pPlus.valid
                DyStar_right(:, m) = (pPlus.yStar_T - proj.yStar_T)' / epsT;
            end
        end
        if ~atZero
            pMinus = ProjectCLGATerminal(X0 - epsT * dX, proj.yBar_T - epsT * dY, ...
                Vehicle_Type, Np, Ts, stepRec.lb, stepRec.ub, u0_fd_warm, fdProjOpts);
            extraTerminalSolves = extraTerminalSolves + 1;
            termProjDiag(m).minus1 = pack_proj_pert_diag(pMinus);
            if pMinus.valid
                DyStar_left(:, m) = (proj.yStar_T - pMinus.yStar_T)' / epsT;
            end
        end

        samePlus  = (~atCap)  && pPlus.valid  && (pPlus.branchSignature  == proj.branchSignature);
        sameMinus = (~atZero) && pMinus.valid && (pMinus.branchSignature == proj.branchSignature);
        slopeConsistent = (~atZero) && (~atCap) && samePlus && sameMinus && ...
            all(isfinite(DyStar_right(:, m))) && all(isfinite(DyStar_left(:, m))) && ...
            (norm(DyStar_right(:, m) - DyStar_left(:, m)) <= aTolB + rTolB * max(norm(DyStar_right(:, m)), norm(DyStar_left(:, m))));

        if slopeConsistent
            DyStar(:, m) = (pPlus.yStar_T - pMinus.yStar_T)' / (2 * epsT);
            termDiffScheme(m) = "central";
            termOneSidedSign(m) = 0;
            termBranchChanged(m) = false;
        else
            % Branch switch, kink, or authorization boundary: verify at refined step eps2
            eps2 = ratio * epsT;
            termProjDiag(m).eps2 = eps2;
            pPlus2 = struct('valid', false, 'branchSignature', "", 'yStar_T', [NaN, NaN]);
            pMinus2 = struct('valid', false, 'branchSignature', "", 'yStar_T', [NaN, NaN]);
            dR2 = NaN(2, 1); dL2 = NaN(2, 1);
            if ~atCap
                pPlus2 = ProjectCLGATerminal(X0 + eps2 * dX, proj.yBar_T + eps2 * dY, ...
                    Vehicle_Type, Np, Ts, stepRec.lb, stepRec.ub, u0_fd_warm, fdProjOpts);
                extraTerminalSolves = extraTerminalSolves + 1;
                termProjDiag(m).plus2 = pack_proj_pert_diag(pPlus2);
                if pPlus2.valid, dR2 = (pPlus2.yStar_T - proj.yStar_T)' / eps2; end
            end
            if ~atZero
                pMinus2 = ProjectCLGATerminal(X0 - eps2 * dX, proj.yBar_T - eps2 * dY, ...
                    Vehicle_Type, Np, Ts, stepRec.lb, stepRec.ub, u0_fd_warm, fdProjOpts);
                extraTerminalSolves = extraTerminalSolves + 1;
                termProjDiag(m).minus2 = pack_proj_pert_diag(pMinus2);
                if pMinus2.valid, dL2 = (proj.yStar_T - pMinus2.yStar_T)' / eps2; end
            end

            samePlus2  = (~atCap)  && pPlus2.valid  && (pPlus2.branchSignature  == proj.branchSignature);
            sameMinus2 = (~atZero) && pMinus2.valid && (pMinus2.branchSignature == proj.branchSignature);
            rightSelfSame = (~atCap)  && pPlus.valid  && pPlus2.valid  && (pPlus.branchSignature  == pPlus2.branchSignature);
            leftSelfSame  = (~atZero) && pMinus.valid && pMinus2.valid && (pMinus.branchSignature == pMinus2.branchSignature);

            rightConv = rightSelfSame && all(isfinite(DyStar_right(:, m))) && all(isfinite(dR2)) && ...
                (norm(DyStar_right(:, m) - dR2) <= aTolB + rTolB * max(norm(DyStar_right(:, m)), norm(dR2)));
            leftConv  = leftSelfSame  && all(isfinite(DyStar_left(:, m)))  && all(isfinite(dL2)) && ...
                (norm(DyStar_left(:, m) - dL2)  <= aTolB + rTolB * max(norm(DyStar_left(:, m)), norm(dL2)));
            slopeConsistent2 = (~atZero) && (~atCap) && samePlus2 && sameMinus2 && ...
                all(isfinite(dR2)) && all(isfinite(dL2)) && ...
                (norm(dR2 - dL2) <= aTolB + rTolB * max(norm(dR2), norm(dL2)));

            if slopeConsistent2
                DyStar(:, m) = (pPlus2.yStar_T - pMinus2.yStar_T)' / (2 * eps2);
                termDiffScheme(m) = "central_refined";
                termOneSidedSign(m) = 0;
                termBranchChanged(m) = false;
            elseif ~atCap && samePlus && samePlus2 && rightConv && ~(sameMinus && sameMinus2 && leftConv)
                DyStar(:, m) = dR2;
                DyStar_right(:, m) = dR2;
                termDiffScheme(m) = "onesided_right_verified";
                termOneSidedSign(m) = +1;
                termBranchChanged(m) = ~sameMinus || ~slopeConsistent;
            elseif ~atZero && sameMinus && sameMinus2 && leftConv && ~(samePlus && samePlus2 && rightConv)
                DyStar(:, m) = dL2;
                DyStar_left(:, m) = dL2;
                termDiffScheme(m) = "onesided_left_verified";
                termOneSidedSign(m) = -1;
                termBranchChanged(m) = ~samePlus || ~slopeConsistent;
            elseif ~atCap && rightConv && ~leftConv
                DyStar(:, m) = dR2;
                DyStar_right(:, m) = dR2;
                termDiffScheme(m) = "onesided_right_verified";
                termOneSidedSign(m) = +1;
                termBranchChanged(m) = true;
            elseif ~atZero && leftConv && ~rightConv
                DyStar(:, m) = dL2;
                DyStar_left(:, m) = dL2;
                termDiffScheme(m) = "onesided_left_verified";
                termOneSidedSign(m) = -1;
                termBranchChanged(m) = true;
            elseif ~atZero && ~atCap && rightConv && leftConv
                % Genuine non-smooth kink: left and right converged to distinct slopes
                termSensValid(m) = false;
                termDiffScheme(m) = "kink_ambiguous_frozen";
                termBranchChanged(m) = true;
                invalidReason(m) = "terminal_kink_direction_ambiguous";
                DyStar(:, m) = [NaN; NaN];
            else
                termSensValid(m) = false;
                termDiffScheme(m) = "branch_switch_frozen";
                termBranchChanged(m) = true;
                invalidReason(m) = "terminal_branch_switch_unverified";
                DyStar(:, m) = [NaN; NaN];
            end
        end
        termProjDiag(m).solveTime_s = toc(tEdgeFd);
    end
    termFdTime_s = toc(tFdStart);
end

% -------------------------------------------------------------------------
% 3. Condensed Main DMPC KKT System & Single-Factorization Solve (Eqs. 31,33)
% -------------------------------------------------------------------------
DUstar = NaN(Np, nIn);
DuCmd  = NaN(1, nIn);
linRes = Inf(1, nIn);
r_KKT = Inf; r_stat = Inf; r_prim = Inf; r_comp = Inf;
kktCond = Inf;
kktCondRaw = Inf;
kktFactorizations = 0;
activeLbIdx = zeros(0, 1);
activeUbIdx = zeros(0, 1);
kktOk = false;

if gradientBlockReason == "" && stepRec.solveOk && stepRec.planValid && proj.valid
    Ustar = stepRec.Ustar(:);
    lam = stepRec.lambda;
    nu = reshape(double(lam.eqnonlin), 3, 1);
    mu_lb = reshape(double(lam.lower), Np, 1);
    mu_ub = reshape(double(lam.upper), Np, 1);

    % Exact rollout, Jacobian, running gradient, exact Hessian, and exact Phi_x
    ro = RolloutCLGADynamics(X0, Ustar, Vehicle_Type, Ts, true);
    if isfield(stepRec.ref, 'costFromRolloutFun')
        [~, g_J] = stepRec.ref.costFromRolloutFun(Ustar, ro);
    else
        [~, g_J] = stepRec.ref.costAndGradFun(Ustar);
    end
    A_eq = ro.J_term_u; % 3 x Np
    ceq = [ro.Y_T(1) - proj.yStar_T(1);
           ro.Y_T(2) - proj.yStar_T(2);
           ro.e_T];

    % MATLAB fmincon Lagrangian: L = J + nu'*ceq + mu_lb'*(lb - u) + mu_ub'*(u - ub)
    gradL = g_J + A_eq' * nu - mu_lb + mu_ub;

    % Scaled KKT residuals (Eq. 40)
    gradScale = max(1.0, norm(g_J, inf));
    r_stat = norm(gradL, inf) / gradScale;
    r_prim = max([norm(ceq, inf), max([stepRec.lb - Ustar; 0]), max([Ustar - stepRec.ub; 0])]);
    r_comp = max([max(abs(mu_lb .* (Ustar - stepRec.lb))); ...
                  max(abs(mu_ub .* (stepRec.ub - Ustar))); 0]) / gradScale;
    r_KKT  = max([r_stat, r_prim, r_comp]);

    % Identify active box constraints (strict complementarity check)
    tolAct = clgaOpts.kktActiveTol;
    tolMul = clgaOpts.kktMultiplierTol;
    isActLb = (Ustar - stepRec.lb) <= tolAct;
    isActUb = (stepRec.ub - Ustar) <= tolAct;

    % Flag weakly active / degenerate box constraints where primal active but multiplier ~ 0
    weakBox = any(isActLb & (mu_lb <= tolMul)) || any(isActUb & (mu_ub <= tolMul));

    activeLbIdx = find(isActLb);
    activeUbIdx = find(isActUb);
    nActLb = numel(activeLbIdx);
    nActUb = numel(activeUbIdx);
    nAct = nActLb + nActUb;

    B_act = zeros(nAct, Np);
    for k = 1:nActLb
        B_act(k, activeLbIdx(k)) = -1; % lb - u <= 0
    end
    for k = 1:nActUb
        B_act(nActLb + k, activeUbIdx(k)) = +1; % u - ub <= 0
    end

    % Exact analytical Lagrangian Hessian H_L (Np x Np) and exact d(grad_U L)/dX0 (Np x 3)
    if clgaOpts.hessianMode == "fd_grad"
        [H_L, dGradL_dX0] = compute_lagrangian_second_derivs_fd( ...
            X0, Ustar, nu, stepRec.costSpec, stepRec.ref.costAndGradFun, proj.yStar_T);
    else
        [H_L, dGradL_dX0] = compute_lagrangian_second_derivs_exact( ...
            ro, Ustar, nu, stepRec.costSpec);
    end

    C_mat = [A_eq; B_act];
    nCon = size(C_mat, 1);

    % Assemble Eq. (33) RHS across all incoming edges at once
    Phi_c_top = stepRec.ref.mixedPartialFun(ro); % Np x nIn
    Phi_x_top = dGradL_dX0 * Sx;                 % Np x nIn
    Phi_x_eq  = ro.J_term_x0 * Sx;               % 3 x nIn

    Phi_ya_top = zeros(Np, nIn);
    spec = stepRec.costSpec;
    Fmat = spec.F;
    xdesFromState = false;
    if spec.Q_active && isfield(spec, 'xdesDependency')
        % The derivative of the reference enters stationarity in addition to
        % the derivative of the rolled-out state already in Phi_x_top.
        if spec.xdesDependency == "assumed_trajectory"
            Fmat = Fmat + spec.Q;
        end
        xdesFromState = spec.xdesDependency == "initial_state";
    end
    for idx = 2:Np
        Jy = [ro.dp_du(idx, :); ro.dv_du(idx, :)];
        Sa_s = [Sa_p(idx, :); Sa_v(idx, :)];
        FSa = -2 * (Fmat * Sa_s);
        Phi_ya_top = Phi_ya_top + Jy(1, :)' * FSa(1, :) + Jy(2, :)' * FSa(2, :);
        if xdesFromState
            tau = (idx - 1) * Ts;
            Ddes = [Sx(1, :) + tau * Sx(2, :); Sx(2, :)];
            Phi_x_top = Phi_x_top - 2 * Jy' * (spec.Q * Ddes);
        end
    end

    Phi_yStar_eq = [-DyStar; zeros(1, nIn)]; % 3 x nIn

    RHS_top = -(Phi_c_top + Phi_x_top + Phi_ya_top);
    RHS_eq  = -(Phi_x_eq + Phi_yStar_eq);
    RHS_box = zeros(nAct, nIn);
    RHS_con = [RHS_eq; RHS_box];

    % Verify constraint independence (LICQ) or reduced boundary-tangent KKT
    svC = svd(C_mat);
    licqOk = (nCon <= Np) && (numel(svC) == nCon) && (min(svC) > 1e-10);
    allowReduced = isfield(clgaOpts, 'enableBoundaryReducedKKT') && ...
                   logical(clgaOpts.enableBoundaryReducedKKT) && proj.projectionActive;

    if licqOk && ~weakBox
        K = [H_L, C_mat'; C_mat, zeros(nCon, nCon)];
        kktCondRaw = cond(K);
        [Kscaled, kktScale] = EquilibrateCLGAKKT(K);
        kktCond = cond(Kscaled);
        if isfinite(kktCond) && (kktCond <= clgaOpts.kktCondTol)
            RHS = [RHS_top; RHS_con];
            dK = decomposition(Kscaled, 'lu');
            kktFactorizations = 1;
            Dw = kktScale .* (dK \ (kktScale .* RHS));
            DUstar = Dw(1:Np, :);
            DuCmd  = DUstar(1, :);
            for m = 1:nIn
                if all(isfinite(Dw(:, m)))
                    linRes(m) = norm(K * Dw(:, m) - RHS(:, m)) / max(1.0, norm(RHS(:, m)));
                end
            end
            kktOk = true;
        else
            invalidReason(:) = "kkt_matrix_ill_conditioned";
        end
    elseif allowReduced && ~isempty(svC) && svC(1) > 1e-10
        % On active projection boundary, active box bounds + terminal equalities can have
        % redundant rows; extract rank-r independent basis via SVD and check full consistency.
        [U_c, S_c, ~] = svd(C_mat, 'econ');
        sDiag = diag(S_c);
        rRank = sum(sDiag > 1e-8 * sDiag(1));
        U_r = U_c(:, 1:rRank);
        C_red = U_r' * C_mat;
        RHS_red = U_r' * RHS_con;
        K_red = [H_L, C_red'; C_red, zeros(rRank, rRank)];
        kktCondRaw = cond(K_red);
        [Kscaled, kktScale] = EquilibrateCLGAKKT(K_red);
        kktCond = cond(Kscaled);
        if isfinite(kktCond) && (kktCond <= clgaOpts.kktCondTol)
            RHS_rfull = [RHS_top; RHS_red];
            dK = decomposition(Kscaled, 'lu');
            kktFactorizations = 1;
            Dw = kktScale .* (dK \ (kktScale .* RHS_rfull));
            DUstar = Dw(1:Np, :);
            DuCmd  = DUstar(1, :);
            for m = 1:nIn
                if all(isfinite(Dw(:, m)))
                    resRed = norm(K_red * Dw(:, m) - RHS_rfull(:, m)) / max(1.0, norm(RHS_rfull(:, m)));
                    resFullCon = norm(C_mat * DUstar(:, m) - RHS_con(:, m)) / max(1.0, norm(RHS_con(:, m)));
                    linRes(m) = max(resRed, resFullCon);
                end
            end
            kktOk = true;
        else
            invalidReason(:) = "reduced_boundary_kkt_ill_conditioned";
        end
    else
        if weakBox
            invalidReason(:) = "weak_box_complementarity";
        else
            invalidReason(:) = "kkt_licq_violation";
        end
    end
elseif gradientBlockReason == ""
    invalidReason(:) = "main_dmpc_not_optimal";
end

% -------------------------------------------------------------------------
% 4. Actual Execution Input Direction DuApplied (Eq. 25a)
% -------------------------------------------------------------------------
safety = stepRec.safety;
% Under standard 1D radar protocol, independent external lead ref has D_ij xi = 0
Dxi = zeros(2, nIn);
if safety.gradValid && kktOk
    DuApplied = safety.duApplied_duCmd * DuCmd + safety.duApplied_dX0 * Sx + safety.duApplied_dXi * Dxi;
else
    DuApplied = NaN(1, nIn);
end

% -------------------------------------------------------------------------
% 5. Physical State Sensitivity Propagation Sx_next (Eq. 34)
% -------------------------------------------------------------------------
[A_k, B_k] = linearize_single_step(X0, Vehicle_Type, Ts);
Sx_next = A_k * Sx + B_k * DuApplied;

% -------------------------------------------------------------------------
% 6. Shifted Assumed Trajectory Sensitivity Propagation Sa_next (Eqs. 35-36a)
% -------------------------------------------------------------------------
Sa_p_next = NaN(Np + 1, nIn);
Sa_v_next = NaN(Np + 1, nIn);
if kktOk && safety.gradValid && stepRec.broadcastValid
    dh_vStar = 2 * (Vehicle_Type(2) * Vehicle_Type(6) / Vehicle_Type(5)) * stepRec.vStar_T;
    Du_tilde = [DUstar(2:Np, :); dh_vStar * DyStar(2, :)]; % Np x nIn

    roShift = RolloutCLGADynamics(X_next, stepRec.ua_next, Vehicle_Type, Ts, true);
    S_cur = Sx_next; % 3 x nIn
    Sa_p_next(1, :) = S_cur(1, :);
    Sa_v_next(1, :) = S_cur(2, :);
    for s = 1:Np
        S_cur = roShift.A_steps(:, :, s) * S_cur + roShift.B_step * Du_tilde(s, :);
        Sa_p_next(s + 1, :) = S_cur(1, :);
        Sa_v_next(s + 1, :) = S_cur(2, :);
    end
end
Su_prev_next = DuApplied; % Eq. (36a)

% -------------------------------------------------------------------------
% 7. Single-Step Closed-Loop Loss Direction D_ell (Eq. 37)
% -------------------------------------------------------------------------
D_ell_pos = zeros(1, nIn);
D_ell_vel = zeros(1, nIn);
D_ell_du  = zeros(1, nIn);

P_next = Sx_next(1, :);
V_next = Sx_next(2, :);

if lossEvalValid
    % Standard 1D radar protocol: D_ij p_r^ind = 0, D_ij v_r^ind = 0 unless explicitly supplied
    Dp_ind = zeros(1, nIn);
    Dv_ind = zeros(1, nIn);
    if isfield(evalObsNext, 'D_p_ind') && numel(evalObsNext.D_p_ind) == nIn
        Dp_ind = reshape(double(evalObsNext.D_p_ind), 1, nIn);
    end
    if isfield(evalObsNext, 'D_v_ind') && numel(evalObsNext.D_v_ind) == nIn
        Dv_ind = reshape(double(evalObsNext.D_v_ind), 1, nIn);
    end
    h_loss = 0.0;
    if isfield(clgaOpts, 'lossUseCTHSpacing') && logical(clgaOpts.lossUseCTHSpacing) && ...
       isfield(clgaOpts, 'fallbackTimeHeadway') && ~isempty(clgaOpts.fallbackTimeHeadway)
        h_loss = double(clgaOpts.fallbackTimeHeadway);
    end
    D_ell_pos = (2 * clgaOpts.q_d / (clgaOpts.d_s^2)) * ellParts.e_d * (Dp_ind - P_next - h_loss * V_next);
    D_ell_vel = (2 * clgaOpts.q_v / (clgaOpts.v_s^2)) * ellParts.e_v * (Dv_ind - V_next);
    if ellParts.deltaUValid
        D_ell_du = (2 * clgaOpts.q_du / (clgaOpts.u_s^2)) * ...
            (stepRec.uApplied - stepRec.uApplied_prev) * (DuApplied - Su_prev);
    end
end
D_ell = D_ell_pos + D_ell_vel + D_ell_du;

% -------------------------------------------------------------------------
% 8. Eq. (40) Validity Screening & Chain Propagation
% -------------------------------------------------------------------------
stepBaseOk = kktOk && (r_KKT <= clgaOpts.tauKKT) && (r_pred <= clgaOpts.tauPred) && ...
             safety.gradValid && stepRec.broadcastValid && lossEvalValid;

for m = 1:nIn
    if ~chainValidIn(m)
        edgeValid(m) = false;
        if strlength(invalidReason(m)) == 0
            invalidReason(m) = "prior_chain_broken";
        end
        continue
    end
    if ~termSensValid(m)
        edgeValid(m) = false;
        if strlength(invalidReason(m)) == 0
            invalidReason(m) = "terminal_sensitivity_invalid";
        end
    elseif ~kktOk
        edgeValid(m) = false;
        if strlength(invalidReason(m)) == 0
            invalidReason(m) = "kkt_solve_unavailable";
        end
    elseif r_KKT > clgaOpts.tauKKT
        edgeValid(m) = false;
        invalidReason(m) = "kkt_residual_above_tauKKT";
    elseif r_pred > clgaOpts.tauPred
        edgeValid(m) = false;
        invalidReason(m) = "prediction_residual_above_tauPred";
    elseif ~safety.gradValid
        edgeValid(m) = false;
        invalidReason(m) = "safety_grad_invalid:" + string(safety.gradInvalidReason);
    elseif ~stepRec.broadcastValid
        edgeValid(m) = false;
        invalidReason(m) = "broadcast_invalid";
    elseif ~lossEvalValid
        edgeValid(m) = false;
        invalidReason(m) = "eval_obs_unavailable";
    elseif linRes(m) > clgaOpts.tauLinRes || any(~isfinite(D_ell(m)))
        edgeValid(m) = false;
        invalidReason(m) = "kkt_linear_residual_exceeded";
    else
        edgeValid(m) = true;
    end
end

sensNext = struct( ...
    'Sx', Sx_next, ...
    'Sa_p', Sa_p_next, ...
    'Sa_v', Sa_v_next, ...
    'Su_prev', Su_prev_next, ...
    'edgeChainValid', edgeValid);

diffOut = struct( ...
    'nIn', nIn, ...
    'edgeKeys', stepRec.edgeKeys, ...
    'ell', ell_k, ...
    'ellParts', ellParts, ...
    'lossEvalValid', lossEvalValid, ...
    'D_ell', D_ell, ...
    'D_ell_pos', D_ell_pos, ...
    'D_ell_vel', D_ell_vel, ...
    'D_ell_du', D_ell_du, ...
    'alpha_eff', alpha_eff, ...
    'termBlendApplied', termBlendApplied, ...
    'DyRaw', DyRaw, ...
    'DyShift', DyShift, ...
    'DyBar', DyBar, ...
    'DyStar', DyStar, ...
    'DUstar', DUstar, ...
    'DuCmd', DuCmd, ...
    'DuApplied', DuApplied, ...
    'sensNext', sensNext, ...
    'r_KKT', r_KKT, ...
    'r_stat', r_stat, ...
    'r_prim', r_prim, ...
    'r_comp', r_comp, ...
    'r_pred', r_pred, ...
    'linRes', linRes, ...
    'kktCond', kktCond, ...
    'kktCondRaw', kktCondRaw, ...
    'kktFactorizations', kktFactorizations, ...
    'extraTerminalSolves', extraTerminalSolves, ...
    'activeLbIdx', activeLbIdx, ...
    'activeUbIdx', activeUbIdx, ...
    'termSensMode', termSensMode, ...
    'termDiffScheme', termDiffScheme, ...
    'termOneSidedSign', termOneSidedSign, ...
    'termBranchChanged', termBranchChanged, ...
    'termFdTime_s', termFdTime_s, ...
    'termProjDiag', termProjDiag, ...
    'DyStar_right', DyStar_right, ...
    'DyStar_left', DyStar_left, ...
    'stepGradValid', stepBaseOk && all(edgeValid), ...
    'edgeGradValid', edgeValid, ...
    'invalidReason', invalidReason);
end

% =========================================================================
% Exact Analytical 2nd Derivatives of Lagrangian: H_L and d(grad_U L)/dX0
% =========================================================================
function [H_L, dGradL_dX0] = compute_lagrangian_second_derivs_exact(ro, U, nu, spec)
Np = spec.Np;
Ts = spec.Ts;
Mass = spec.Vehicle_Type(1);
Ca   = spec.Vehicle_Type(6);
Y    = ro.Y;
h_vec  = ro.h_vec;
dh_vec = ro.dh_vec;
d2h    = ro.d2h;

% Stage-wise output weight matrix M_y (constant across stages for given step weights)
M_y = spec.F;
if spec.Q_active
    M_y = M_y + spec.Q;
end
for m = 1:spec.nIn
    e = spec.edgeInputs(m);
    if e.wRun > 0 && e.packetValid
        M_y = M_y + e.wRun * spec.G;
    end
    if e.obsAvailable
        wFb = (1 - e.wRun) * e.rhoSens;
        if wFb > 0
            M_y = M_y + wFb * (e.E_cth' * spec.Qfb * e.E_cth);
        end
    end
end
M_y = 0.5 * (M_y + M_y');

% 1) First derivatives dJ_idx/dY_idx and backward adjoint psi (Np+1 x 3)
dJ_dY = zeros(Np, 2);
for idx = 1:Np
    y_s = Y(idx, :);
    if spec.Q_active
        dJ_dY(idx, :) = dJ_dY(idx, :) + 2 * ((y_s - spec.Xdes(idx, 1:2)) * spec.Q);
    end
    dJ_dY(idx, :) = dJ_dY(idx, :) + 2 * ((y_s - spec.Xa(idx, 1:2)) * spec.F);
    dJ_dY(idx, 2) = dJ_dY(idx, 2) - 2 * spec.R * (U(idx) - h_vec(idx)) * dh_vec(idx);

    for m = 1:spec.nIn
        e = spec.edgeInputs(m);
        if e.wRun > 0 && e.packetValid
            dJ_dY(idx, :) = dJ_dY(idx, :) + 2 * e.wRun * ((y_s - e.Xcomm(idx, 1:2)) * spec.G);
        end
        if e.obsAvailable
            wFb = (1 - e.wRun) * e.rhoSens;
            if wFb > 0
                e_fb = (e.E_cth * y_s')' - e.Xfb_ref(idx, 1:2);
                dJ_dY(idx, :) = dJ_dY(idx, :) + 2 * wFb * ((e_fb * spec.Qfb) * e.E_cth);
            end
        end
    end
end

psi = zeros(Np + 1, 3);
psi(Np + 1, :) = [nu(1), nu(2) - nu(3) * dh_vec(Np + 1), nu(3)];
for k = Np:-1:1
    psi(k, :) = [dJ_dY(k, 1), dJ_dY(k, 2), 0] + psi(k + 1, :) * ro.A_steps(:, :, k);
end

% 2) Exact H_L (Np x Np) and dGradL_dX0 (Np x 3)
H_L = diag(2 * spec.R * ones(Np, 1));
dGradL_dX0 = zeros(Np, 3);
dynCurv = -2 * Ts * Ca / Mass;

for idx = 1:Np
    e_u = U(idx) - h_vec(idx);
    dh_s = dh_vec(idx);

    % Cross U(idx) - v(idx) coupling: -2*R*h'(v_s)
    c_uv = -2 * spec.R * dh_s;
    dv_u_s  = ro.dv_du(idx, :);   % 1 x Np (zero for idx == 1)
    dv_x0_s = ro.dv_dx0(idx, :);  % 1 x 3  ([0 1 0] for idx == 1)

    H_L(idx, :) = H_L(idx, :) + c_uv * dv_u_s;
    H_L(:, idx) = H_L(:, idx) + c_uv * dv_u_s';
    dGradL_dX0(idx, :) = dGradL_dX0(idx, :) + c_uv * dv_x0_s;

    if idx >= 2
        % Output stage Hessian H_yy(idx) + dynamics 2nd-order curvature from step idx
        H_yy = 2 * M_y;
        H_yy(2, 2) = H_yy(2, 2) + 2 * spec.R * (dh_s^2) - 2 * spec.R * e_u * d2h ...
                     + psi(idx + 1, 2) * dynCurv;

        JY_u  = [ro.dp_du(idx, :);  ro.dv_du(idx, :)];  % 2 x Np
        JY_x0 = [ro.dp_dx0(idx, :); ro.dv_dx0(idx, :)]; % 2 x 3

        H_L = H_L + JY_u' * H_yy * JY_u;
        dGradL_dX0 = dGradL_dX0 + JY_u' * H_yy * JY_x0;
    end
end

% 3) Terminal equilibrium constraint curvature: -nu_3 * h''(v_N) * dv_N' * dv_N
termCurv = -nu(3) * d2h;
dv_u_T  = ro.dv_du(Np + 1, :);
dv_x0_T = ro.dv_dx0(Np + 1, :);
H_L = H_L + termCurv * (dv_u_T' * dv_u_T);
dGradL_dX0 = dGradL_dX0 + termCurv * (dv_u_T' * dv_x0_T);

H_L = 0.5 * (H_L + H_L');
end

function [H_L, dGradL_dX0] = compute_lagrangian_second_derivs_fd(X0, U, nu, spec, costAndGradFun, ~)
Np = spec.Np;
epsFD = 1e-6;
H_L = zeros(Np, Np);
dGradL_dX0 = zeros(Np, 3);

for j = 1:Np
    ej = zeros(Np, 1); ej(j) = epsFD;
    gPlus  = eval_gradL_at(X0, U + ej, nu, spec, costAndGradFun);
    gMinus = eval_gradL_at(X0, U - ej, nu, spec, costAndGradFun);
    H_L(:, j) = (gPlus - gMinus) / (2 * epsFD);
end
H_L = 0.5 * (H_L + H_L');

for j = 1:3
    ej = zeros(1, 3); ej(j) = epsFD;
    specP = spec; specP.X0 = X0 + ej;
    specM = spec; specM.X0 = X0 - ej;
    gPlus  = eval_gradL_direct(specP, U, nu);
    gMinus = eval_gradL_direct(specM, U, nu);
    dGradL_dX0(:, j) = (gPlus - gMinus) / (2 * epsFD);
end
end

function gL = eval_gradL_at(X0, U, nu, spec, costAndGradFun)
ro = RolloutCLGADynamics(X0, U, spec.Vehicle_Type, spec.Ts, true);
[~, gJ] = costAndGradFun(U);
gL = gJ + ro.J_term_u' * nu;
end

function gL = eval_gradL_direct(spec, U, nu)
ro = RolloutCLGADynamics(spec.X0, U, spec.Vehicle_Type, spec.Ts, true);
Np = spec.Np;
Y = ro.Y;
gradU = zeros(Np, 1);
dJ_dY = zeros(Np, 2);
for idx = 1:Np
    y_s = Y(idx, :);
    if spec.Q_active
        dJ_dY(idx, :) = dJ_dY(idx, :) + 2 * ((y_s - spec.Xdes(idx, 1:2)) * spec.Q);
    end
    e_u = U(idx) - ro.h_vec(idx);
    gradU(idx) = gradU(idx) + 2 * spec.R * e_u;
    dJ_dY(idx, 2) = dJ_dY(idx, 2) - 2 * spec.R * e_u * ro.dh_vec(idx);
    dJ_dY(idx, :) = dJ_dY(idx, :) + 2 * ((y_s - spec.Xa(idx, 1:2)) * spec.F);
    for m = 1:spec.nIn
        e = spec.edgeInputs(m);
        if e.wRun > 0 && e.packetValid
            dJ_dY(idx, :) = dJ_dY(idx, :) + 2 * e.wRun * ((y_s - e.Xcomm(idx, 1:2)) * spec.G);
        end
        if e.obsAvailable
            wFb = (1 - e.wRun) * e.rhoSens;
            if wFb > 0
                e_fb = (e.E_cth * y_s')' - e.Xfb_ref(idx, 1:2);
                dJ_dY(idx, :) = dJ_dY(idx, :) + 2 * wFb * ((e_fb * spec.Qfb) * e.E_cth);
            end
        end
    end
end
for idx = 2:Np
    gradU = gradU + ro.dp_du(idx, :)' * dJ_dY(idx, 1) + ro.dv_du(idx, :)' * dJ_dY(idx, 2);
end
gL = gradU + ro.J_term_u' * nu;
end

% =========================================================================
% Single-Step Loss & Plant Helpers
% =========================================================================
function [ell, parts, valid] = eval_step_loss(stepRec, evalObsNext, clgaOpts)
valid = isstruct(evalObsNext) && isfield(evalObsNext, 'valid') && logical(evalObsNext.valid) && ...
        isfield(evalObsNext, 'p_ind') && isfinite(evalObsNext.p_ind) && ...
        isfield(evalObsNext, 'v_ind') && isfinite(evalObsNext.v_ind) && ...
        isfield(evalObsNext, 'd_ref') && isfinite(evalObsNext.d_ref);

deltaUValid = isfinite(stepRec.uApplied) && isfinite(stepRec.uApplied_prev);
if isfield(evalObsNext, 'deltaUValid') && ~isempty(evalObsNext.deltaUValid)
    deltaUValid = deltaUValid && logical(evalObsNext.deltaUValid);
end

if ~valid
    ell = NaN;
    parts = struct('e_d', NaN, 'e_v', NaN, 'du', NaN, ...
        'ell_pos', NaN, 'ell_vel', NaN, 'ell_du', NaN, 'deltaUValid', deltaUValid);
    return
end

h_loss = 0.0;
v_nom_loss = 20.0;
if isfield(clgaOpts, 'lossUseCTHSpacing') && logical(clgaOpts.lossUseCTHSpacing)
    if isfield(clgaOpts, 'fallbackTimeHeadway') && ~isempty(clgaOpts.fallbackTimeHeadway)
        h_loss = double(clgaOpts.fallbackTimeHeadway);
    end
    if isfield(clgaOpts, 'fallbackNominalSpeed') && ~isempty(clgaOpts.fallbackNominalSpeed)
        v_nom_loss = double(clgaOpts.fallbackNominalSpeed);
    end
end
d_eff = evalObsNext.d_ref + h_loss * (stepRec.X_next(2) - v_nom_loss);
e_d = evalObsNext.p_ind - stepRec.X_next(1) - d_eff;
e_v = evalObsNext.v_ind - stepRec.X_next(2);
ell_pos = clgaOpts.q_d * (e_d / clgaOpts.d_s)^2;
ell_vel = clgaOpts.q_v * (e_v / clgaOpts.v_s)^2;
if deltaUValid
    du = stepRec.uApplied - stepRec.uApplied_prev;
    ell_du = clgaOpts.q_du * (du / clgaOpts.u_s)^2;
else
    du = NaN;
    ell_du = 0.0;
end
ell = ell_pos + ell_vel + ell_du;
parts = struct('e_d', e_d, 'e_v', e_v, 'du', du, ...
    'ell_pos', ell_pos, 'ell_vel', ell_vel, 'ell_du', ell_du, 'deltaUValid', deltaUValid);
end

function [Ak, Bk] = linearize_single_step(X0, Vehicle_Type, Ts)
Mass = Vehicle_Type(1); Radius = Vehicle_Type(2); Eta = Vehicle_Type(5);
Ca = Vehicle_Type(6); Tao = Vehicle_Type(7);
Ak = [1, Ts, 0;
      0, 1 - 2 * Ts * Ca * X0(2) / Mass, Ts * Eta / (Mass * Radius);
      0, 0, 1 - Ts / Tao];
Bk = [0; 0; Ts / Tao];
end

function r = compute_pred_residual(X0, uApplied, X_next, Vehicle_Type, Ts)
[pP, vP, TP] = VehicleDynamics(uApplied, Ts, X0(1), X0(2), X0(3), ...
    Vehicle_Type(1), Vehicle_Type(2), Vehicle_Type(3), Vehicle_Type(4), ...
    Vehicle_Type(5), Vehicle_Type(6), Vehicle_Type(7));
r = norm(X_next(:) - [pP; vP; TP]);
end

function s = init_zero_sensitivity(Np, nIn)
s = struct( ...
    'Sx', zeros(3, nIn), ...
    'Sa_p', zeros(Np + 1, nIn), ...
    'Sa_v', zeros(Np + 1, nIn), ...
    'Su_prev', zeros(1, nIn), ...
    'edgeChainValid', true(1, nIn));
end

function d = pack_proj_pert_diag(p)
d = struct( ...
    'valid', logical(p.valid), ...
    'yStar_T', p.yStar_T, ...
    'branchSignature', string(p.branchSignature), ...
    'candidateReachable', logical(p.candidateReachable), ...
    'witnessFeasible', logical(p.witnessFeasible), ...
    'locallyConverged', logical(p.locallyConverged), ...
    'globalOptimalityBasis', string(p.globalOptimalityBasis), ...
    'residuals', p.residuals, ...
    'solveTime_s', p.solveTime);
end
