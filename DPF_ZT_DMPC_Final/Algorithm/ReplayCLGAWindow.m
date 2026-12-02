function replay = ReplayCLGAWindow(windowSnapshot, exogTape, c_eval, clgaOpts, replayOpts)
% ReplayCLGAWindow Module D & Window Settlement: Closed-loop window replay,
% 1D radar counterfactual measurement regeneration, KKT vs multi-epsilon FD
% comparison, and Eq. (39) deterministic authorization update.
%
% Implements CLGA V2.5 Eqs. (27)-(28), (38), (38a), (39) and Stage 1
% Interface Contract 5.
%
% Key radar replay invariant (Method §2.4 & §12.3):
%   External predecessor absolute trajectory (p_true, v_true) and the SAME
%   noise realization (w_p, w_v) are frozen in exogTape. For each branch
%   (nominal and c +/- eps*e_j), relative radar measurements are regenerated
%   from the branch's OWN ego state X_branch:
%       Delta_p = p_true - p_ego_branch + w_p
%       Delta_v = v_true - v_ego_branch + w_v
%   and reconstructed independent absolute reference:
%       p_ind = p_ego_branch + Delta_p = p_true + w_p
%       v_ind = v_ego_branch + Delta_v = v_true + w_v
%   so p_ind, v_ind remain invariant across branches while relative tracking
%   error reflects the branch's ego state response.
%
% Inputs:
%   windowSnapshot : struct capturing window initial state:
%       receiver, Np, Ts, Vehicle_Type, Q, R, F, G, lb, ub,
%       X0 (1x3), Xa ((Np+1)x2), u0_warm (Npx1), uApplied_prev (scalar),
%       trustState (struct T_hist, gateState), edgeKeys (nIn x 2)
%   exogTape       : 1xH struct array of frozen per-step exogenous inputs:
%       step, time, rxRecords, obsMeta (true lead pos/vel + noise w_p, w_v,
%       obsAvailable, source, uncertainty, rhoSens), trustedRefs,
%       Xdes (optional), xdesSource (optional),
%       leadSafetyMeta (available, p_true, v_true, w_p, w_v, errorBound),
%       evalNextMeta (valid, p_true_next, v_true_next, w_p_next, w_v_next,
%                     d_ref, deltaUValid)
%   c_eval         : 1x nIn candidate authorization vector
%   clgaOpts       : struct from CLGADefaultOptions()
%   replayOpts     : optional struct:
%       computeFD (logical, default false)
%       fdEpsList (vector, default clgaOpts.fdEpsList)
%       validSampleMask (1xH logical, optional common scoring mask)
%       applyUpdate (logical, default false)

callerSuppliedDisturbCfg = (nargin >= 4) && isstruct(clgaOpts) && ...
    isfield(clgaOpts, 'plantDisturbAccel') && ~isempty(clgaOpts.plantDisturbAccel);
if callerSuppliedDisturbCfg && isfield(clgaOpts, 'plantDisturbAccelFromDefault')
    callerSuppliedDisturbCfg = ~(isequal(clgaOpts.plantDisturbAccelFromDefault, true) && ...
        isequal(clgaOpts.plantDisturbAccel, 0.0));
end
if nargin < 4 || isempty(clgaOpts)
    clgaOpts = CLGADefaultOptions();
elseif ~isfield(clgaOpts, 'windowLength') || ~isfield(clgaOpts, 'tauPred')
    clgaOpts = CLGADefaultOptions(clgaOpts);
end
if nargin < 5 || isempty(replayOpts)
    replayOpts = struct();
end
replayOpts.internalCallerSuppliedDisturbCfg = callerSuppliedDisturbCfg;

computeFD = isfield(replayOpts, 'computeFD') && logical(replayOpts.computeFD);
computeLayerBreakdown = isfield(replayOpts, 'computeLayerBreakdown') && logical(replayOpts.computeLayerBreakdown);
computeCounterfactualV = isfield(replayOpts, 'computeCounterfactualV') && logical(replayOpts.computeCounterfactualV);
if isfield(replayOpts, 'fdEpsList') && ~isempty(replayOpts.fdEpsList)
    fdEpsList = double(replayOpts.fdEpsList(:)');
else
    fdEpsList = double(clgaOpts.fdEpsList(:)');
end
applyUpdate = isfield(replayOpts, 'applyUpdate') && logical(replayOpts.applyUpdate);

H = numel(exogTape);
nIn = size(windowSnapshot.edgeKeys, 1);
c_eval = reshape(double(c_eval), 1, nIn);

% 1. Nominal branch replay + per-step directional KKT propagation
nom = run_single_branch(windowSnapshot, exogTape, c_eval, clgaOpts, true, replayOpts);

% Determine common valid scoring sample mask
if isfield(replayOpts, 'validSampleMask') && numel(replayOpts.validSampleMask) == H
    validMask = reshape(logical(replayOpts.validSampleMask), 1, H);
else
    validMask = nom.lossValidMask;
end
validSampleCount = sum(validMask);

if validSampleCount > 0
    L_nom = mean(nom.ell_hist(validMask));
else
    L_nom = NaN;
end

% Aggregate KKT gradient across common valid sample set (Eq. 38)
% When disturbance verification is pending (unknown disturbance), diagnostic trajectory & loss
% are preserved in nominalBranch/conditionalLoss, while all incoming authorization edges are
% marked gradient-invalid externally and frozen before any authorization update.
q_KKT = NaN(1, nIn);
edgeValid = false(1, nIn);
invalidReason = repmat("", 1, nIn);
if ~nom.disturbanceVerified
    invalidReason(:) = "pending_verification_unknown_disturbance";
else
    for m = 1:nIn
        if validSampleCount == 0
            invalidReason(m) = "no_valid_loss_samples";
            continue
        end
        if all(nom.edgeGradValidMat(validMask, m))
            q_KKT(m) = mean(nom.D_ell_mat(validMask, m));
            edgeValid(m) = isfinite(q_KKT(m));
            if ~edgeValid(m)
                invalidReason(m) = "nonfinite_kkt_gradient";
            end
        else
            edgeValid(m) = false;
            idxBad = find(validMask & ~nom.edgeGradValidMat(:, m)', 1, 'first');
            invalidReason(m) = nom.invalidReasonMat(idxBad, m);
        end
    end
end

% 2. Optional multi-epsilon closed-loop finite difference verification (Eq. 38a)
fdReport = struct('computed', false, 'epsList', fdEpsList, 'perEdge', struct([]));
if computeFD && nIn > 0 && validSampleCount > 0
    fdReport.computed = true;
    perEdge = repmat(struct( ...
        'edgeKey', [NaN, NaN], ...
        'eps', fdEpsList, ...
        'scheme', strings(1, numel(fdEpsList)), ...
        'qFD', NaN(1, numel(fdEpsList)), ...
        'qFD_right', NaN(1, numel(fdEpsList)), ...
        'qFD_left', NaN(1, numel(fdEpsList)), ...
        'absErr', NaN(1, numel(fdEpsList)), ...
        'relErr', NaN(1, numel(fdEpsList)), ...
        'branchChanged', false(1, numel(fdEpsList)), ...
        'branchChangedPlus', false(1, numel(fdEpsList)), ...
        'branchChangedMinus', false(1, numel(fdEpsList)), ...
        'selectedSign', zeros(1, numel(fdEpsList)), ...
        'nomSignature', nom.branchSignature, ...
        'plusSignatures', strings(1, numel(fdEpsList)), ...
        'minusSignatures', strings(1, numel(fdEpsList)), ...
        'fdSolveTime_s', zeros(1, numel(fdEpsList)), ...
        'nomYStarLast', [NaN, NaN], ...
        'plusYStarLast', NaN(numel(fdEpsList), 2), ...
        'minusYStarLast', NaN(numel(fdEpsList), 2), ...
        'plusMaxEqRes', NaN(1, numel(fdEpsList)), ...
        'minusMaxEqRes', NaN(1, numel(fdEpsList)), ...
        'plusMaxPosRes', NaN(1, numel(fdEpsList)), ...
        'minusMaxPosRes', NaN(1, numel(fdEpsList)), ...
        'layerBreakdown', {cell(1, numel(fdEpsList))}), 1, nIn);

    for m = 1:nIn
        perEdge(m).edgeKey = windowSnapshot.edgeKeys(m, :);
        perEdge(m).nomYStarLast = nom.stepRecs{end}.proj.yStar_T;
        for ee = 1:numel(fdEpsList)
            tFdEps = tic;
            epsVal = fdEpsList(ee);
            canPlus  = (c_eval(m) + epsVal) <= clgaOpts.chiCap + 1e-15;
            canMinus = (c_eval(m) - epsVal) >= -1e-15;

            bPlus = []; bMinus = [];
            Lplus = NaN; Lminus = NaN;
            samePlus = false; sameMinus = false;
            if canPlus
                cP = c_eval; cP(m) = min(clgaOpts.chiCap, cP(m) + epsVal);
                bPlus = run_single_branch(windowSnapshot, exogTape, cP, clgaOpts, false, replayOpts);
                Lplus = mean(bPlus.ell_hist(validMask));
                perEdge(m).qFD_right(ee) = (Lplus - L_nom) / (cP(m) - c_eval(m));
                perEdge(m).plusSignatures(ee) = bPlus.branchSignature;
                perEdge(m).plusYStarLast(ee, :) = bPlus.stepRecs{end}.proj.yStar_T;
                perEdge(m).plusMaxEqRes(ee)  = max(cellfun(@(s) s.proj.residuals.eq,  bPlus.stepRecs));
                perEdge(m).plusMaxPosRes(ee) = max(cellfun(@(s) s.proj.residuals.pos, bPlus.stepRecs));
                samePlus = (bPlus.branchSignature == nom.branchSignature);
                perEdge(m).branchChangedPlus(ee) = ~samePlus;
            end
            if canMinus
                cM = c_eval; cM(m) = max(0.0, cM(m) - epsVal);
                bMinus = run_single_branch(windowSnapshot, exogTape, cM, clgaOpts, false, replayOpts);
                Lminus = mean(bMinus.ell_hist(validMask));
                perEdge(m).qFD_left(ee) = (L_nom - Lminus) / (c_eval(m) - cM(m));
                perEdge(m).minusSignatures(ee) = bMinus.branchSignature;
                perEdge(m).minusYStarLast(ee, :) = bMinus.stepRecs{end}.proj.yStar_T;
                perEdge(m).minusMaxEqRes(ee)  = max(cellfun(@(s) s.proj.residuals.eq,  bMinus.stepRecs));
                perEdge(m).minusMaxPosRes(ee) = max(cellfun(@(s) s.proj.residuals.pos, bMinus.stepRecs));
                sameMinus = (bMinus.branchSignature == nom.branchSignature);
                perEdge(m).branchChangedMinus(ee) = ~sameMinus;
            end
            perEdge(m).fdSolveTime_s(ee) = toc(tFdEps);

            if canPlus && canMinus
                perEdge(m).branchChanged(ee) = ~(samePlus && sameMinus);
                if samePlus && sameMinus
                    perEdge(m).scheme(ee) = "central";
                    perEdge(m).qFD(ee) = (Lplus - Lminus) / (2 * epsVal);
                    perEdge(m).selectedSign(ee) = 0;
                    if computeLayerBreakdown
                        perEdge(m).layerBreakdown{ee} = compute_layer_breakdown(nom, bPlus, bMinus, 2 * epsVal, m, "central");
                    end
                elseif samePlus && ~sameMinus
                    perEdge(m).scheme(ee) = "onesided_right_branch_guard";
                    perEdge(m).qFD(ee) = perEdge(m).qFD_right(ee);
                    perEdge(m).selectedSign(ee) = +1;
                    if computeLayerBreakdown
                        perEdge(m).layerBreakdown{ee} = compute_layer_breakdown(nom, bPlus, nom, cP(m) - c_eval(m), m, "onesided_right");
                    end
                elseif sameMinus && ~samePlus
                    perEdge(m).scheme(ee) = "onesided_left_branch_guard";
                    perEdge(m).qFD(ee) = perEdge(m).qFD_left(ee);
                    perEdge(m).selectedSign(ee) = -1;
                    if computeLayerBreakdown
                        perEdge(m).layerBreakdown{ee} = compute_layer_breakdown(nom, nom, bMinus, c_eval(m) - cM(m), m, "onesided_left");
                    end
                else
                    perEdge(m).scheme(ee) = "both_sides_branch_switched";
                    perEdge(m).qFD(ee) = NaN;
                    perEdge(m).selectedSign(ee) = NaN;
                    if computeLayerBreakdown
                        perEdge(m).layerBreakdown{ee} = compute_layer_breakdown(nom, bPlus, bMinus, 2 * epsVal, m, "both_switched");
                    end
                end
            elseif canPlus
                perEdge(m).scheme(ee) = "forward_boundary";
                perEdge(m).qFD(ee) = perEdge(m).qFD_right(ee);
                perEdge(m).branchChanged(ee) = ~samePlus;
                perEdge(m).selectedSign(ee) = +1;
                if computeLayerBreakdown
                    perEdge(m).layerBreakdown{ee} = compute_layer_breakdown(nom, bPlus, nom, cP(m) - c_eval(m), m, "forward");
                end
            elseif canMinus
                perEdge(m).scheme(ee) = "backward_boundary";
                perEdge(m).qFD(ee) = perEdge(m).qFD_left(ee);
                perEdge(m).branchChanged(ee) = ~sameMinus;
                perEdge(m).selectedSign(ee) = -1;
                if computeLayerBreakdown
                    perEdge(m).layerBreakdown{ee} = compute_layer_breakdown(nom, nom, bMinus, c_eval(m) - cM(m), m, "backward");
                end
            else
                perEdge(m).scheme(ee) = "none";
            end

            if isfinite(q_KKT(m)) && isfinite(perEdge(m).qFD(ee))
                ae = abs(q_KKT(m) - perEdge(m).qFD(ee));
                perEdge(m).absErr(ee) = ae;
                perEdge(m).relErr(ee) = ae / max(1e-12, max(abs(q_KKT(m)), abs(perEdge(m).qFD(ee))));
            end
        end
    end
    fdReport.perEdge = perEdge;
end

% 2b. Optional Eq. (29) offline counterfactual single-edge revocation diagnostic (NEVER enters update)
counterfactualV = NaN(1, nIn);
if computeCounterfactualV && nIn > 0 && validSampleCount > 0
    for m = 1:nIn
        cRev = c_eval;
        cRev(m) = 0.0;
        bRev = run_single_branch(windowSnapshot, exogTape, cRev, clgaOpts, false, replayOpts);
        L_rev = mean(bRev.ell_hist(validMask));
        counterfactualV(m) = L_rev - L_nom;
    end
end

% 3. Deterministic Authorization Update (Eq. 39, enforcing one-sided compatibility)
gateOpenCount = zeros(1, nIn);
winOneSidedSign = zeros(1, nIn);
trustSumVec = zeros(1, nIn);
trustCntVec = zeros(1, nIn);
for h = 1:H
    if validMask(h)
        gateOpenCount = gateOpenCount + (nom.stepRecs{h}.ref.gate > 0);
        if nIn > 0 && isfield(nom.stepRecs{h}, 'trustStateOut') && isfield(nom.stepRecs{h}.trustStateOut, 'T_hist')
            thRow = reshape(double(nom.stepRecs{h}.trustStateOut.T_hist), 1, nIn);
            finM = isfinite(thRow);
            trustSumVec(finM) = trustSumVec(finM) + thRow(finM);
            trustCntVec(finM) = trustCntVec(finM) + 1;
        end
        if ~isempty(nom.diffRecs{h}) && nIn > 0 && isfield(nom.diffRecs{h}, 'termOneSidedSign')
            sVec = nom.diffRecs{h}.termOneSidedSign;
            for m = 1:nIn
                if sVec(m) ~= 0
                    if winOneSidedSign(m) == 0
                        winOneSidedSign(m) = sVec(m);
                    elseif winOneSidedSign(m) ~= sVec(m)
                        winOneSidedSign(m) = NaN; % conflicting one-sided directions
                    end
                end
            end
        end
    end
end
if ~nom.disturbanceVerified
    % Freeze authorization strictly before update when disturbance record cannot be verified
    cNext = c_eval;
    updateInfo = struct( ...
        'applied', false, ...
        'qSoft', zeros(1, nIn), ...
        'delta', zeros(1, nIn), ...
        'updatedEdgeMask', false(1, nIn), ...
        'updatedEdgeCount', 0, ...
        'frozenReason', repmat("pending_verification_unknown_disturbance", 1, nIn));
elseif applyUpdate
    trustMeanVec = trustSumVec ./ max(1, trustCntVec);
    trustMeanVec(trustCntVec == 0) = NaN;
    [cNext, updateInfo] = compute_authorization_update( ...
        c_eval, q_KKT, edgeValid, validSampleCount, gateOpenCount, winOneSidedSign, clgaOpts, trustMeanVec);
else
    cNext = c_eval;
    updateInfo = struct( ...
        'applied', false, ...
        'qSoft', zeros(1, nIn), ...
        'delta', zeros(1, nIn), ...
        'updatedEdgeMask', false(1, nIn), ...
        'updatedEdgeCount', 0, ...
        'frozenReason', repmat("update_disabled", 1, nIn));
end

if nom.disturbanceVerified
    distVerStatus = "verified";
else
    distVerStatus = "pending_verification_unknown_disturbance";
end

replay = struct( ...
    'edgeKeys', windowSnapshot.edgeKeys, ...
    'nIn', nIn, ...
    'windowLengthActual', H, ...
    'validSampleMask', validMask, ...
    'validSampleCount', validSampleCount, ...
    'gateOpenCount', gateOpenCount, ...
    'cBefore', c_eval, ...
    'cAfter', cNext, ...
    'conditionalLoss', L_nom, ...
    'q_KKT', q_KKT, ...
    'edgeGradValid', edgeValid, ...
    'winOneSidedSign', winOneSidedSign, ...
    'invalidReason', invalidReason, ...
    'disturbanceVerified', nom.disturbanceVerified, ...
    'disturbanceVerificationStatus', distVerStatus, ...
    'disturbanceRecoverySources', unique(nom.plantDisturbSourceHist, 'stable'), ...
    'disturbanceSourceCategories', unique(nom.plantDisturbCategoryHist, 'stable'), ...
    'nominalBranch', nom, ...
    'fdReport', fdReport, ...
    'counterfactualV', counterfactualV, ...
    'updateInfo', updateInfo);
end

% =========================================================================
% Single Branch Replay with 1D Radar Measurement Regeneration Protocol
% =========================================================================
function br = run_single_branch(snap, exogTape, c_branch, clgaOpts, runDiff, replayOpts)
if nargin < 6 || isempty(replayOpts)
    replayOpts = struct();
end
H = numel(exogTape);
Np = snap.Np;
nIn = size(snap.edgeKeys, 1);

X_cur = reshape(double(snap.X0), 1, 3);
Xa_cur = double(snap.Xa);
u0_cur = double(snap.u0_warm(:));
uPrev_cur = double(snap.uApplied_prev);
trustCur = snap.trustState;
if isfield(snap, 'h_fb_prev') && ~isempty(snap.h_fb_prev) && isfinite(snap.h_fb_prev)
    hFbCur = double(snap.h_fb_prev);
elseif isfield(clgaOpts, 'fallbackCTHActivationMode') && lower(string(clgaOpts.fallbackCTHActivationMode)) ~= "always"
    hFbCur = 0.0;
elseif isfield(clgaOpts, 'fallbackTimeHeadway') && ~isempty(clgaOpts.fallbackTimeHeadway)
    hFbCur = double(clgaOpts.fallbackTimeHeadway);
else
    hFbCur = 0.0;
end

cthDegradedCur = isfield(snap, 'cth_degraded_prev') && logical(snap.cth_degraded_prev);
sensCur = struct( ...
    'Sx', zeros(3, nIn), ...
    'Sa_p', zeros(Np + 1, nIn), ...
    'Sa_v', zeros(Np + 1, nIn), ...
    'Su_prev', zeros(1, nIn), ...
    'edgeChainValid', true(1, nIn));

ell_hist = NaN(1, H);
lossValidMask = false(1, H);
D_ell_mat = NaN(H, nIn);
edgeGradValidMat = false(H, nIn);
invalidReasonMat = repmat("", H, nIn);
stepRecs = cell(1, H);
diffRecs = cell(1, H);
sigParts = strings(1, H);
evalPIndHist = NaN(1, H);
evalRelGapHist = NaN(1, H);
uCmd_hist = NaN(1, H);
uApplied_hist = NaN(1, H);
h_fb_target_hist = NaN(1, H);
h_fb_eff_hist = NaN(1, H);
term_alpha_eff_hist = NaN(1, H);
term_y_shift_hist = NaN(H, 2);
term_y_in_hist = NaN(H, 2);
plantDisturbHist = zeros(1, H);
plantDisturbSourceHist = repmat("", 1, H);
plantDisturbCategoryHist = repmat("", 1, H);
disturbVerifiedAll = true;
X_hist = NaN(H + 1, 3);
X_hist(1, :) = X_cur;

for h = 1:H
    ex = exogTape(h);

    % Regenerate relative 1D radar observations from branch's OWN ego state X_cur
    obsRecords = regenerate_edge_radar_obs(ex.obsMeta, X_cur);
    leadSafetyObs = regenerate_lead_safety_obs(ex.leadSafetyMeta, X_cur);

    vehicleCtx = struct( ...
        'receiver', snap.receiver, ...
        'step', ex.step, ...
        'time', ex.time, ...
        'Np', Np, ...
        'Ts', snap.Ts, ...
        'X0', X_cur, ...
        'Vehicle_Type', snap.Vehicle_Type, ...
        'Xa', Xa_cur, ...
        'Q', snap.Q, ...
        'R', snap.R, ...
        'F', snap.F, ...
        'G', snap.G, ...
        'h_fb_prev', hFbCur, ...
        'cth_degraded_prev', cthDegradedCur);
    [disturbVal, disturbSrc, disturbCat, distOk] = resolve_step_disturbance(ex, clgaOpts, replayOpts);
    vehicleCtx.plantDisturbAccel = disturbVal;
    plantDisturbHist(h) = disturbVal;
    plantDisturbSourceHist(h) = disturbSrc;
    plantDisturbCategoryHist(h) = disturbCat;
    disturbVerifiedAll = disturbVerifiedAll && distOk;
    if isfield(ex, 'Xdes') && ~isempty(ex.Xdes)
        vehicleCtx.Xdes = ex.Xdes;
    end
    if isfield(ex, 'xdesSource') && ~isempty(ex.xdesSource)
        vehicleCtx.xdesSource = ex.xdesSource;
    end

    % Run the EXACT same StepCLGAVehicle pipeline as online runners
    st = StepCLGAVehicle(vehicleCtx, ex.rxRecords, obsRecords, ex.trustedRefs, ...
        c_branch, trustCur, u0_cur, snap.lb, snap.ub, leadSafetyObs, uPrev_cur, clgaOpts);

    % Regenerate k+1 independent radar evaluation reference from X_next
    evalNext = regenerate_eval_obs(ex.evalNextMeta, st.X_next);
    if evalNext.valid
        evalPIndHist(h) = evalNext.p_ind;
        evalRelGapHist(h) = evalNext.delta_p_radar;
    end

    if runDiff
        dOut = DifferentiateCLGAStep(st, sensCur, evalNext, clgaOpts);
        ell_hist(h) = dOut.ell;
        lossValidMask(h) = dOut.lossEvalValid;
        if nIn > 0
            D_ell_mat(h, :) = dOut.D_ell;
            edgeGradValidMat(h, :) = dOut.edgeGradValid;
            invalidReasonMat(h, :) = dOut.invalidReason;
        end
        sensCur = dOut.sensNext;
        diffRecs{h} = dOut;
    else
        % Compute identical scalar loss without KKT differentiation
        if evalNext.valid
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
            d_eff = evalNext.d_ref + h_loss * (st.X_next(2) - v_nom_loss);
            e_d = evalNext.p_ind - st.X_next(1) - d_eff;
            e_v = evalNext.v_ind - st.X_next(2);
            ell_pos = clgaOpts.q_d * (e_d / clgaOpts.d_s)^2;
            ell_vel = clgaOpts.q_v * (e_v / clgaOpts.v_s)^2;
            dUVal = isfinite(st.uApplied) && isfinite(st.uApplied_prev) && evalNext.deltaUValid;
            if dUVal
                ell_du = clgaOpts.q_du * ((st.uApplied - st.uApplied_prev) / clgaOpts.u_s)^2;
            else
                ell_du = 0.0;
            end
            ell_hist(h) = ell_pos + ell_vel + ell_du;
            lossValidMask(h) = true;
        end
    end

    % Build discrete branch signature (projection branchSignature + safety mode & active horizon + main Ustar box active set)
    actLb = find((st.Ustar - snap.lb) <= clgaOpts.kktActiveTol);
    actUb = find((snap.ub - st.Ustar) <= clgaOpts.kktActiveTol);
    safeSig = string(st.safety.mode);
    if safeSig == "safety_upper_active" && isfinite(st.safety.activeHorizonStep)
        safeSig = safeSig + "@H" + string(st.safety.activeHorizonStep);
    end
    sigParts(h) = string(st.proj.branchSignature) + "|" + safeSig + ...
                  "|UL" + mat2str(actLb') + "|UU" + mat2str(actUb');
    if isfield(clgaOpts, 'fallbackCTHActivationMode') && clgaOpts.fallbackCTHActivationMode == "degraded_communication"
        sigParts(h) = sigParts(h) + "|CTH" + string(double(st.ref.cthTargetActive)) + ...
            "@" + string(st.ref.h_fb_eff);
    end

    stepRecs{h} = st;
    uCmd_hist(h) = st.uCmd;
    uApplied_hist(h) = st.uApplied;
    h_fb_target_hist(h) = st.ref.h_fb_target;
    h_fb_eff_hist(h) = st.ref.h_fb_eff;
    term_alpha_eff_hist(h) = st.termBlend.alpha_eff;
    term_y_shift_hist(h, :) = st.termBlend.y_shift;
    term_y_in_hist(h, :) = st.termBlend.y_in;
    X_hist(h + 1, :) = st.X_next;

    % Advance branch memory from actual executed state
    X_cur = st.X_next;
    Xa_cur = st.Xa_next;
    u0_cur = st.ua_next;
    uPrev_cur = st.uApplied;
    trustCur = st.trustStateOut;
    hFbCur = st.ref.h_fb_eff;
    cthDegradedCur = st.ref.cthTargetActive;
end

br = struct( ...
    'c', c_branch, ...
    'X_hist', X_hist, ...
    'uCmd_hist', uCmd_hist, ...
    'uApplied_hist', uApplied_hist, ...
    'h_fb_target_hist', h_fb_target_hist, ...
    'h_fb_eff_hist', h_fb_eff_hist, ...
    'term_alpha_eff_hist', term_alpha_eff_hist, ...
    'term_y_shift_hist', term_y_shift_hist, ...
    'term_y_in_hist', term_y_in_hist, ...
    'plantDisturbHist', plantDisturbHist, ...
    'plantDisturbSourceHist', plantDisturbSourceHist, ...
    'plantDisturbCategoryHist', plantDisturbCategoryHist, ...
    'disturbanceVerified', disturbVerifiedAll, ...
    'ell_hist', ell_hist, ...
    'lossValidMask', lossValidMask, ...
    'D_ell_mat', D_ell_mat, ...
    'edgeGradValidMat', edgeGradValidMat, ...
    'invalidReasonMat', invalidReasonMat, ...
    'evalPIndHist', evalPIndHist, ...
    'evalRelGapHist', evalRelGapHist, ...
    'branchSignature', strjoin(sigParts, ";"), ...
    'stepRecs', {stepRecs}, ...
    'diffRecs', {diffRecs});
end

function obsRecords = regenerate_edge_radar_obs(obsMeta, X_ego)
nIn = numel(obsMeta);
obsRecords = repmat(struct( ...
    'edgeKey', [NaN, NaN], 'obsAvailable', false, ...
    'pos_obs', NaN, 'vel_obs', NaN, ...
    'delta_p_radar', NaN, 'delta_v_radar', NaN, ...
    'timestamp', NaN, 'source', "none", ...
    'uncertainty', [0, 0], 'rhoSens', 1.0), 1, nIn);

for m = 1:nIn
    om = obsMeta(m);
    obsRecords(m).edgeKey = om.edgeKey;
    obsRecords(m).obsAvailable = logical(om.obsAvailable);
    obsRecords(m).timestamp = om.timestamp;
    obsRecords(m).source = om.source;
    obsRecords(m).uncertainty = om.uncertainty;
    if isfield(om, 'rhoSens') && ~isempty(om.rhoSens)
        obsRecords(m).rhoSens = om.rhoSens;
    end
    if obsRecords(m).obsAvailable
        % Standard 1D relative radar regeneration from branch ego state
        dp_rad = om.p_true - X_ego(1) + om.w_p;
        dv_rad = om.v_true - X_ego(2) + om.w_v;
        obsRecords(m).delta_p_radar = dp_rad;
        obsRecords(m).delta_v_radar = dv_rad;
        obsRecords(m).pos_obs = X_ego(1) + dp_rad;
        obsRecords(m).vel_obs = X_ego(2) + dv_rad;
    end
end
end

function leadObs = regenerate_lead_safety_obs(meta, X_ego)
leadType = "vehicle";
if isstruct(meta) && isfield(meta, 'leadType') && strlength(string(meta.leadType)) > 0
    leadType = string(meta.leadType);
end
if ~isstruct(meta) || ~isfield(meta, 'available') || ~logical(meta.available)
    leadObs = struct('available', false, 'pos_obs', NaN, 'vel_obs', NaN, ...
        'errorBound', [0, 0], 'leadType', leadType);
    return
end
dp_rad = meta.p_true - X_ego(1) + meta.w_p;
dv_rad = meta.v_true - X_ego(2) + meta.w_v;
ageSteps = 0;
if isfield(meta, 'ageSteps') && ~isempty(meta.ageSteps)
    ageSteps = meta.ageSteps;
end
leadObs = struct( ...
    'available', true, ...
    'pos_obs', X_ego(1) + dp_rad, ...
    'vel_obs', X_ego(2) + dv_rad, ...
    'delta_p_radar', dp_rad, ...
    'delta_v_radar', dv_rad, ...
    'errorBound', meta.errorBound, ...
    'leadType', leadType, ...
    'ageSteps', ageSteps);
end

function evalObs = regenerate_eval_obs(meta, X_next)
if ~isstruct(meta) || ~isfield(meta, 'valid') || ~logical(meta.valid)
    evalObs = struct('valid', false, 'p_ind', NaN, 'v_ind', NaN, ...
        'delta_p_radar', NaN, 'delta_v_radar', NaN, 'd_ref', NaN, 'deltaUValid', false);
    return
end
dp_rad = meta.p_true_next - X_next(1) + meta.w_p_next;
dv_rad = meta.v_true_next - X_next(2) + meta.w_v_next;
evalObs = struct( ...
    'valid', true, ...
    'delta_p_radar', dp_rad, ...
    'delta_v_radar', dv_rad, ...
    'p_ind', X_next(1) + dp_rad, ...
    'v_ind', X_next(2) + dv_rad, ...
    'd_ref', meta.d_ref, ...
    'deltaUValid', logical(meta.deltaUValid));
end

% =========================================================================
% Per-Layer KKT vs FD Breakdown (Section 3E: Terminal, Main, Safety, State, Broadcast, Loss)
% =========================================================================
function lb = compute_layer_breakdown(nom, bHi, bLo, denom, m, scheme)
H = numel(nom.stepRecs);
errTerm  = NaN(1, H);
errMain  = NaN(1, H);
errSafe  = NaN(1, H);
errState = NaN(1, H);
errBcast = NaN(1, H);
errLoss  = NaN(1, H);
for h = 1:H
    dRec = nom.diffRecs{h};
    sHi  = bHi.stepRecs{h};
    sLo  = bLo.stepRecs{h};
    dyStarFD = (sHi.proj.yStar_T - sLo.proj.yStar_T)' / denom;
    dUstarFD = (sHi.Ustar - sLo.Ustar) / denom;
    duAppFD  = (sHi.uApplied - sLo.uApplied) / denom;
    dXnextFD = (sHi.X_next - sLo.X_next)' / denom;
    dSaPFD   = (sHi.Pa_next - sLo.Pa_next) / denom;
    dEllFD   = (bHi.ell_hist(h) - bLo.ell_hist(h)) / denom;

    errTerm(h)  = norm(dRec.DyStar(:, m) - dyStarFD, inf);
    errMain(h)  = norm(dRec.DUstar(:, m) - dUstarFD, inf);
    errSafe(h)  = abs(dRec.DuApplied(m) - duAppFD);
    errState(h) = norm(dRec.sensNext.Sx(:, m) - dXnextFD, inf);
    errBcast(h) = norm(dRec.sensNext.Sa_p(:, m) - dSaPFD, inf);
    errLoss(h)  = abs(dRec.D_ell(m) - dEllFD);
end
lb = struct( ...
    'scheme', string(scheme), ...
    'maxErrTerminal', max(errTerm, [], 'omitnan'), ...
    'maxErrMainUstar', max(errMain, [], 'omitnan'), ...
    'maxErrSafetyUApplied', max(errSafe, [], 'omitnan'), ...
    'maxErrStateXNext', max(errState, [], 'omitnan'), ...
    'maxErrBroadcastPa', max(errBcast, [], 'omitnan'), ...
    'maxErrStepLoss', max(errLoss, [], 'omitnan'), ...
    'perStepTerminal', errTerm, ...
    'perStepMainUstar', errMain, ...
    'perStepSafetyUApplied', errSafe, ...
    'perStepStateXNext', errState, ...
    'perStepBroadcastPa', errBcast, ...
    'perStepLoss', errLoss);
end

% =========================================================================
% Eq. (39): Deterministic Deadzone Projected Authorization Update
% =========================================================================
function [cNext, info] = compute_authorization_update(cCurr, qGrad, edgeValid, validCount, gateOpenCount, winOneSidedSign, clgaOpts, trustMeanVec)
if nargin < 8
    trustMeanVec = NaN(size(cCurr));
end
nIn = numel(cCurr);
cNext = cCurr;
qSoft = zeros(1, nIn);
delta = zeros(1, nIn);
updatedMask = false(1, nIn);
frozenReason = repmat("", 1, nIn);

if validCount < clgaOpts.minValidSamples
    frozenReason(:) = "insufficient_valid_samples";
    info = struct('applied', false, 'qSoft', qSoft, 'delta', delta, ...
        'updatedEdgeMask', updatedMask, 'updatedEdgeCount', 0, 'frozenReason', frozenReason);
    return
end

if isfield(clgaOpts, 'authorizationUpdateRule') && string(clgaOpts.authorizationUpdateRule) == "trust_heuristic"
    for m = 1:nIn
        if gateOpenCount(m) == 0
            frozenReason(m) = "gate_closed_full_window";
            continue
        end
        if ~isfinite(trustMeanVec(m))
            frozenReason(m) = "trust_history_unavailable";
            continue
        end
        rawStep = min(max(clgaOpts.chiCap * trustMeanVec(m), 0.0), clgaOpts.chiCap) - cCurr(m);
        delta(m) = min(max(rawStep, -clgaOpts.deltaMax), clgaOpts.deltaMax);
        cNext(m) = min(max(cCurr(m) + delta(m), 0.0), clgaOpts.chiCap);
        updatedMask(m) = abs(cNext(m) - cCurr(m)) > 1e-12;
    end
    info = struct('applied', any(updatedMask), 'qSoft', qSoft, 'delta', delta, ...
        'updatedEdgeMask', updatedMask, 'updatedEdgeCount', sum(updatedMask), 'frozenReason', frozenReason);
    return
end

for m = 1:nIn
    if gateOpenCount(m) == 0
        frozenReason(m) = "gate_closed_full_window";
        continue
    end
    if ~edgeValid(m) || ~isfinite(qGrad(m))
        frozenReason(m) = "edge_gradient_invalid";
        continue
    end
    qm = qGrad(m);
    qSoft(m) = sign(qm) * max(abs(qm) - clgaOpts.tauQ, 0.0);
    rawStep = -clgaOpts.learningRate * qSoft(m);
    % Enforce one-sided direction compatibility when non-smooth branch switch occurred
    if isnan(winOneSidedSign(m))
        qSoft(m) = 0;
        frozenReason(m) = "conflicting_onesided_directions";
        continue
    elseif winOneSidedSign(m) > 0 && rawStep < 0
        qSoft(m) = 0;
        frozenReason(m) = "onesided_right_inconsistent_with_decrease";
        continue
    elseif winOneSidedSign(m) < 0 && rawStep > 0
        qSoft(m) = 0;
        frozenReason(m) = "onesided_left_inconsistent_with_increase";
        continue
    end
    delta(m) = min(max(rawStep, -clgaOpts.deltaMax), clgaOpts.deltaMax);
    cNext(m) = min(max(cCurr(m) + delta(m), 0.0), clgaOpts.chiCap);
    updatedMask(m) = true;
end

info = struct( ...
    'applied', any(updatedMask), ...
    'qSoft', qSoft, ...
    'delta', delta, ...
    'updatedEdgeMask', updatedMask, ...
    'updatedEdgeCount', sum(updatedMask), ...
    'frozenReason', frozenReason);
end

function [val, src, cat, ok] = resolve_step_disturbance(ex, clgaOpts, replayOpts)
% Resolve per-step plant acceleration disturbance scalar for nominal and FD branches.
% Strictly distinguishes 3 provenance categories:
%   1) "exog_tape"           : valid finite real scalar saved per-step in exogTape(h).plantDisturbAccel
%   2) "legacy_saved_config" : caller-supplied saved clgaOpts.plantDisturbAccel (scalar or vector by abs step)
%   3) "unknown"             : missing/unrecoverable/omitted -> diagnostic default 0.0, ok=false
if nargin >= 3 && isstruct(replayOpts) && isfield(replayOpts, 'forceUnknownDisturbance') && ...
   logical(replayOpts.forceUnknownDisturbance)
    val = 0.0;
    src = "unknown_forced_override";
    cat = "unknown";
    ok = false;
    return
end

if isfield(ex, 'plantDisturbAccel') && ~isempty(ex.plantDisturbAccel) && ...
   isnumeric(ex.plantDisturbAccel) && isreal(ex.plantDisturbAccel) && ...
   isscalar(ex.plantDisturbAccel) && isfinite(double(ex.plantDisturbAccel))
    val = double(ex.plantDisturbAccel);
    if isfield(ex, 'plantDisturbSource') && ~isempty(ex.plantDisturbSource) && ...
       strlength(string(ex.plantDisturbSource)) > 0
        src = string(ex.plantDisturbSource);
    else
        src = "exogTape_recorded_scalar";
    end
    cat = "exog_tape";
    ok = true;
    return
end

callerHasCfg = ~(nargin >= 3 && isstruct(replayOpts) && ...
    isfield(replayOpts, 'internalCallerSuppliedDisturbCfg') && ...
    ~logical(replayOpts.internalCallerSuppliedDisturbCfg));

if callerHasCfg && isstruct(clgaOpts) && isfield(clgaOpts, 'plantDisturbAccel') && ...
   ~isempty(clgaOpts.plantDisturbAccel) && isnumeric(clgaOpts.plantDisturbAccel) && ...
   isreal(clgaOpts.plantDisturbAccel)
    dCfg = clgaOpts.plantDisturbAccel;
    if isscalar(dCfg) && isfinite(double(dCfg))
        val = double(dCfg);
        src = "recovered_from_clgaOpts_scalar";
        cat = "legacy_saved_config";
        ok = true;
        return
    elseif isvector(dCfg) && isfield(ex, 'step') && ~isempty(ex.step) && ...
           isnumeric(ex.step) && isreal(ex.step) && isscalar(ex.step) && ...
           isfinite(double(ex.step)) && double(ex.step) >= 1 && ...
           double(ex.step) == round(double(ex.step))
        kAbs = round(double(ex.step));
        if numel(dCfg) >= kAbs && isfinite(double(dCfg(kAbs)))
            val = double(dCfg(kAbs));
            src = "recovered_from_clgaOpts_vector_by_abs_step";
            cat = "legacy_saved_config";
            ok = true;
            return
        end
    end
end

% Missing or unrecoverable disturbance: use 0.0 strictly for diagnostic trajectory rollout,
% mark source as unknown and ok=false ("pending_verification_unknown_disturbance").
val = 0.0;
src = "unknown_default_zero";
cat = "unknown";
ok = false;
end
