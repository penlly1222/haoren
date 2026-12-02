function [ref, edgeInputs, costSpec, trustStateOut] = BuildCLGAReferences( ...
    vehicleCtx, rxRecords, obsRecords, trustedRefs, c_latched, trustStateIn, clgaOpts, preEvalDPF)
% BuildCLGAReferences Module A: edge observation/DPF adapter, dual-channel
% Running cost builder, and observability-aware Terminal candidate fusion.
%
% Implements CLGA V2.5 Eqs. (2), (4)-(14) and Stage 1 Interface Contracts 1 & 2.
% Optional 8th argument preEvalDPF (struct with fields edgeDPF, trustStateOut
% from EvaluateCLGAEdgeDPF) allows the simulation core to evaluate DPF once
% per step before window-boundary checks without double-advancing T_hist.
%
% Inputs:
%   vehicleCtx : struct with fields:
%       receiver, step, time, Np, Ts, X0 (1x3), Vehicle_Type (1x7),
%       Xa ((Np+1)x2), Q (2x2), R (scalar), F (2x2), G (2x2),
%       Xdes ((Np+1)x2, optional), xdesSource (string, optional)
%   rxRecords  : 1xM struct array of communication reception records per edge:
%       edgeKey ([i,j]), timestamp, packetReceived, packetAge,
%       Xmsg_abs ((Np+1)x2 or NaN), Xmsg_prev_abs ((Np+1)x2 or []),
%       prevPacketStepGap (integer >=1), offset ((i-j)*d),
%       senderTrustParams (struct bound to sender vehicle)
%   obsRecords : 1xM struct array of independent sensor observations per edge:
%       edgeKey ([i,j]), obsAvailable (logical), pos_obs, vel_obs,
%       timestamp, source (string), uncertainty ([ep, ev]), rhoSens (optional)
%   trustedRefs: struct array (0 or more) of independent trusted external sources:
%       sourceId (string), available (logical), Xref ((Np+1)x2), yRef_T (1x2)
%   c_latched  : 1xM latched window authorization vector in [0, chiCap]
%   trustStateIn : struct with per-edge states:
%       T_hist (1xM), gatePrev (1xM logical, optional)
%   clgaOpts   : struct from CLGADefaultOptions()
%
% Outputs:
%   ref           : struct holding dual-channel weights, terminal numerator/
%                   denominator/candidate, anchor status, explicit partials
%                   (Eq. 14), and cost evaluation handle
%   edgeInputs    : 1xM struct array satisfying Stage 1 Edge Adapter contract
%   costSpec      : self-contained struct passed to CLGA running cost/KKT
%   trustStateOut : updated per-edge trust/gate state (T_hist, gateState)

Np = vehicleCtx.Np;
Ts = vehicleCtx.Ts;
X0 = reshape(double(vehicleCtx.X0), 1, 3);
Xa = vehicleCtx.Xa;
Q  = vehicleCtx.Q;
R  = vehicleCtx.R;
F  = vehicleCtx.F;
G  = vehicleCtx.G;
Qfb = clgaOpts.Qfb;

nIn = numel(rxRecords);
if isempty(c_latched)
    c_latched = zeros(1, nIn);
else
    c_latched = reshape(double(c_latched), 1, nIn);
end

if isempty(trustStateIn) || ~isfield(trustStateIn, 'T_hist') || numel(trustStateIn.T_hist) ~= nIn
    T_hist_in = ones(1, nIn);
else
    T_hist_in = reshape(double(trustStateIn.T_hist), 1, nIn);
end
if isempty(trustStateIn) || ~isfield(trustStateIn, 'gateState') || numel(trustStateIn.gateState) ~= nIn
    gate_prev_in = true(1, nIn);
else
    gate_prev_in = reshape(logical(trustStateIn.gateState), 1, nIn);
end

% -------------------------------------------------------------------------
% 1. Edge Input & Observation Adaptation + Single-Pass Split DPF (Eqs. 2,4,5)
% -------------------------------------------------------------------------
usePreEval = (nargin >= 8) && isstruct(preEvalDPF) && isfield(preEvalDPF, 'edgeDPF') && ...
             isfield(preEvalDPF, 'trustStateOut') && (numel(preEvalDPF.edgeDPF) == nIn);
if usePreEval
    edgeDPF = preEvalDPF.edgeDPF;
    trustStateOut = preEvalDPF.trustStateOut;
else
    [edgeDPF, trustStateOut] = EvaluateCLGAEdgeDPF(rxRecords, obsRecords, Np, Ts, trustStateIn, clgaOpts);
end

h_fb_cfg = 0.0;
v_nom_fb = 20.0;
cthActMode = "always";
rampTime = 0.0;
if isfield(clgaOpts, 'fallbackTimeHeadway') && ~isempty(clgaOpts.fallbackTimeHeadway)
    h_fb_cfg = double(clgaOpts.fallbackTimeHeadway);
end
if isfield(clgaOpts, 'fallbackNominalSpeed') && ~isempty(clgaOpts.fallbackNominalSpeed)
    v_nom_fb = double(clgaOpts.fallbackNominalSpeed);
end
if isfield(clgaOpts, 'fallbackCTHActivationMode') && ~isempty(clgaOpts.fallbackCTHActivationMode)
    cthActMode = lower(string(clgaOpts.fallbackCTHActivationMode));
end
if isfield(clgaOpts, 'fallbackCTHRampTime') && ~isempty(clgaOpts.fallbackCTHRampTime)
    rampTime = double(clgaOpts.fallbackCTHRampTime);
end

edgeInputs = repmat(empty_edge_input(), 1, nIn);
edgeKeys   = zeros(nIn, 2);

wRun = zeros(1, nIn);
wTer = zeros(1, nIn);
chiCtrl = zeros(1, nIn);
lambdaRun = zeros(1, nIn);
lambdaTer = zeros(1, nIn);
gateVec = zeros(1, nIn);
isObsEdge = false(1, nIn);
packetValidVec = false(1, nIn);
rhoSensVec = zeros(1, nIn);

for m = 1:nIn
    rx  = rxRecords(m);
    obs = obsRecords(m);
    ek  = edgeDPF(m).edgeKey;
    edgeKeys(m, :) = ek;
    pktValid = edgeDPF(m).pktValid;
    obsValid = edgeDPF(m).obsValid;
    dpf      = edgeDPF(m).dpf;

    if isfield(obs, 'rhoSens') && ~isempty(obs.rhoSens) && isfinite(obs.rhoSens)
        rho_m = double(obs.rhoSens);
    else
        rho_m = clgaOpts.rhoSens;
    end
    rhoSensVec(m) = rho_m;

    % Eq. (5) references: branch before weighting to prevent 0*NaN
    offset = double(rx.offset);
    if pktValid
        Xcomm = [rx.Xmsg_abs(:, 1) - offset, rx.Xmsg_abs(:, 2)];
        commSource = "v2v_packet";
    else
        Xcomm = NaN(Np + 1, 2);
        commSource = "unavailable";
    end

    % Eq. (6) dual-channel effective weights (or diagnostic per-edge split / running_only ablation)
    g_m = double(dpf.gate);
    c_m = c_latched(m);
    c_run_m = c_m;
    c_ter_m = c_m;
    if isfield(vehicleCtx, 'diagnosticChannelAuthOverride') && isstruct(vehicleCtx.diagnosticChannelAuthOverride)
        ov = vehicleCtx.diagnosticChannelAuthOverride;
        if isfield(ov, 'edgeKeys') && ~isempty(ov.edgeKeys)
            assert(isequal(size(ov.edgeKeys), [nIn, 2]) && isequal(double(ov.edgeKeys(m, :)), ek), ...
                'CLGA:DiagAuthEdgeKeyMismatch', ...
                'diagnosticChannelAuthOverride.edgeKeys mismatch at edge index %d.', m);
        end
        if isfield(ov, 'c_run') && ~isempty(ov.c_run)
            assert(numel(ov.c_run) == nIn, 'CLGA:InvalidDiagRunAuth', ...
                'diagnosticChannelAuthOverride.c_run length must match nIn.');
            c_run_m = double(ov.c_run(m));
        end
        if isfield(ov, 'c_ter') && ~isempty(ov.c_ter)
            assert(numel(ov.c_ter) == nIn, 'CLGA:InvalidDiagTerAuth', ...
                'diagnosticChannelAuthOverride.c_ter length must match nIn.');
            c_ter_m = double(ov.c_ter(m));
        end
    elseif isfield(clgaOpts, 'authorizationMode') && string(clgaOpts.authorizationMode) == "running_only"
        c_ter_m = double(clgaOpts.fixedTerminalAuth);
    end
    chi_m  = g_m * c_run_m;
    wRun_m = dpf.lambdaRun * g_m * c_run_m;
    wTer_m = dpf.lambdaTer * g_m * c_ter_m;

    wRun(m) = wRun_m;
    wTer(m) = wTer_m;
    chiCtrl(m) = chi_m;
    lambdaRun(m) = dpf.lambdaRun;
    lambdaTer(m) = dpf.lambdaTer;
    gateVec(m) = g_m;
    isObsEdge(m) = obsValid;
    packetValidVec(m) = pktValid;

    eRec = empty_edge_input();
    eRec.edgeKey = ek;
    eRec.receiver = ek(1);
    eRec.sender = ek(2);
    eRec.timestamp = rx.timestamp;
    eRec.packetReceived = logical(rx.packetReceived);
    eRec.packetValid = pktValid;
    eRec.packetAge = rx.packetAge;
    eRec.obsAvailable = obsValid;
    eRec.evidenceMask = dpf.evidenceMask;
    eRec.evidenceStatus = dpf.evidenceStatus;
    eRec.lambdaRun = dpf.lambdaRun;
    eRec.lambdaTer = dpf.lambdaTer;
    eRec.gate = g_m;
    eRec.c = c_m;
    eRec.chiCtrl = chi_m;
    eRec.wRun = wRun_m;
    eRec.wTer = wTer_m;
    eRec.rhoSens = rho_m;
    eRec.offset = offset;
    eRec.Xcomm = Xcomm;
    eRec.commSource = commSource;
    eRec.pos_obs = obs.pos_obs;
    eRec.vel_obs = obs.vel_obs;
    eRec.obsUncertainty = obs.uncertainty;
    eRec.dpf = dpf;
    edgeInputs(m) = eRec;
end

% The automatic branch checks the weights actually used by both channels.
cthBoundary = false;
cthTargetActive = h_fb_cfg > 0;
if cthActMode == "degraded_gate"
    cthTargetActive = cthTargetActive && any(gateVec == 0);
elseif cthActMode == "degraded_communication"
    cthTargetActive = false;
    if h_fb_cfg > 0 && nIn > 0
        previous = isfield(vehicleCtx, 'cth_degraded_prev') && logical(vehicleCtx.cth_degraded_prev);
        effectiveWeight = max([0, wRun(packetValidVec), wTer(packetValidVec)]);
        if previous
            threshold = clgaOpts.fallbackCTHRecoverWeight;
            cthTargetActive = effectiveWeight < threshold;
        else
            threshold = clgaOpts.fallbackCTHEnterWeight;
            cthTargetActive = effectiveWeight <= threshold;
        end
        % Authority derivatives may change the branch only on admitted edges.
        radius = max([clgaOpts.projFdEps, clgaOpts.fdEpsList(:)', 1e-12]);
        cthBoundary = any(packetValidVec & gateVec > 0) && abs(effectiveWeight - threshold) <= radius;
    end
end

h_fb_target = h_fb_cfg * double(cthTargetActive);
h_fb = h_fb_target;
if cthActMode ~= "always" && rampTime > 0 && h_fb_cfg > 0
    if isfield(vehicleCtx, 'h_fb_prev') && ~isempty(vehicleCtx.h_fb_prev) && isfinite(vehicleCtx.h_fb_prev)
        h_fb_prev = double(vehicleCtx.h_fb_prev);
    else
        h_fb_prev = h_fb_target;
    end
    dh_max = h_fb_cfg * (Ts / rampTime);
    dh = h_fb_target - h_fb_prev;
    if abs(dh) > dh_max + 1e-12
        h_fb = h_fb_prev + sign(dh) * dh_max;
    end
    h_fb = min(max(h_fb, 0.0), h_fb_cfg);
end
cthActive = h_fb > 1e-12;
E_cth_mat = [1, h_fb; 0, 1];
for m = 1:nIn
    edgeInputs(m).E_cth = E_cth_mat;
    if isObsEdge(m)
        obs = obsRecords(m);
        tau = (0:Np)' * Ts;
        pBase = obs.pos_obs + tau * obs.vel_obs - edgeInputs(m).offset;
        vObsVec = repmat(obs.vel_obs, Np + 1, 1);
        edgeInputs(m).Xfb = [pBase - h_fb * (obs.vel_obs - v_nom_fb), vObsVec];
        edgeInputs(m).Xfb_ref = [pBase + h_fb * v_nom_fb, vObsVec];
        edgeInputs(m).fbSource = string(obs.source);
    end
end

% -------------------------------------------------------------------------
% 2. Trusted External Sources P_i and Ego Reference Xdes
% -------------------------------------------------------------------------
trustedAvailMask = false(1, numel(trustedRefs));
trustedTerminalRefs = zeros(0, 2);
trustedSourceIds = strings(1, 0);
for l = 1:numel(trustedRefs)
    tr = trustedRefs(l);
    if isfield(tr, 'available') && logical(tr.available) && ...
       isfield(tr, 'yRef_T') && numel(tr.yRef_T) == 2 && all(isfinite(tr.yRef_T))
        trustedAvailMask(l) = true;
        trustedTerminalRefs(end+1, :) = reshape(double(tr.yRef_T), 1, 2); %#ok<AGROW>
        if isfield(tr, 'sourceId')
            trustedSourceIds(end+1) = string(tr.sourceId); %#ok<AGROW>
        else
            trustedSourceIds(end+1) = "trusted_ref_" + string(l); %#ok<AGROW>
        end
    end
end

Q_active = norm(Q, 'fro') > 0;
xdesDependency = "fixed";
if isfield(vehicleCtx, 'Xdes') && ~isempty(vehicleCtx.Xdes) && all(isfinite(vehicleCtx.Xdes), 'all')
    Xdes = double(vehicleCtx.Xdes);
    if isfield(vehicleCtx, 'xdesSource') && strlength(string(vehicleCtx.xdesSource)) > 0
        xdesSource = string(vehicleCtx.xdesSource);
    else
        xdesSource = "caller_supplied";
    end
elseif ~Q_active
    % Zheng TPF V3+: Q = 0 so global desired term is skipped cleanly
    Xdes = Xa;
    xdesSource = "skipped_Q_zero";
elseif any(trustedAvailMask)
    idxFirst = find(trustedAvailMask, 1, 'first');
    Xdes = double(trustedRefs(idxFirst).Xref);
    xdesSource = trustedSourceIds(1);
else
    % V0 unavailable while Q ~= 0: explicit local online fallback (no truth leak)
    if clgaOpts.v0LossFallbackPolicy == "constant_velocity_ego"
        tau = (0:Np)' * Ts;
        Xdes = [X0(1) + tau * X0(2), repmat(X0(2), Np + 1, 1)];
        xdesSource = "fallback_constant_velocity_ego";
        xdesDependency = "initial_state";
    else
        Xdes = Xa;
        xdesSource = "fallback_local_assumed";
        xdesDependency = "assumed_trajectory";
    end
end

% -------------------------------------------------------------------------
% 3. Observability-Aware Terminal Candidate Fusion (Eq. 13) & Partials (Eq. 14)
% -------------------------------------------------------------------------
nObsAnchors = sum(isObsEdge);
nTrustedAnchors = size(trustedTerminalRefs, 1);
anchorCount = nObsAnchors + nTrustedAnchors;

dyBar_dc = zeros(2, nIn);
if anchorCount >= 1
    % Eq. (13)
    D_T = double(anchorCount);
    N_T = [0, 0];
    for m = 1:nIn
        e = edgeInputs(m);
        if e.obsAvailable
            yFb_T = e.Xfb(end, 1:2);
            if e.gate > 0 && e.packetValid
                yComm_T = e.Xcomm(end, 1:2);
                N_T = N_T + (yFb_T + e.wTer * (yComm_T - yFb_T));
            else
                % gate == 0 => wTer == 0; avoid 0*NaN when packet missing
                N_T = N_T + yFb_T;
            end
        else
            if e.gate > 0 && e.packetValid
                yComm_T = e.Xcomm(end, 1:2);
                D_T = D_T + e.wTer;
                N_T = N_T + e.wTer * yComm_T;
            end
        end
    end
    for l = 1:nTrustedAnchors
        N_T = N_T + trustedTerminalRefs(l, :);
    end
    assert(D_T >= 1 - 1e-12, 'CLGA:InvalidTerminalDenominator', 'D_T must be >= 1 when anchors exist.');
    yBar_T = N_T / D_T;
    anchorStatus = "ok";
    anchorDegraded = false;

    % Eq. (14) reference-fixed explicit partial derivatives d(yBar_T)/d(c_ij)
    runningOnlyMode = isfield(clgaOpts, 'authorizationMode') && string(clgaOpts.authorizationMode) == "running_only";
    for m = 1:nIn
        e = edgeInputs(m);
        if ~runningOnlyMode && e.gate > 0 && e.packetValid
            yComm_T = e.Xcomm(end, 1:2);
            coeff = (e.gate * e.lambdaTer) / D_T;
            if e.obsAvailable
                yFb_T = e.Xfb(end, 1:2);
                dyBar_dc(:, m) = coeff * (yComm_T - yFb_T)';
            else
                dyBar_dc(:, m) = coeff * (yComm_T - yBar_T)';
            end
        else
            dyBar_dc(:, m) = [0; 0];
        end
    end
else
    % Zero independent anchors: NEVER divide by unobservable-only weight
    D_T = 0;
    N_T = [NaN, NaN];
    anchorDegraded = true;
    if clgaOpts.fallbackTerminalStrategy == "equilibrium_cruise"
        yBar_T = [X0(1) + Np * Ts * X0(2), X0(2)];
        anchorStatus = "zero_anchor_fallback_equilibrium_cruise";
    else
        yBar_T = [NaN, NaN];
        anchorStatus = "zero_anchor_no_backup";
    end
end

% -------------------------------------------------------------------------
% 4. Assemble Shared Running Cost Specification (Eqs. 7-12)
% -------------------------------------------------------------------------
costSpec = struct( ...
    'Np', Np, ...
    'Ts', Ts, ...
    'X0', X0, ...
    'Vehicle_Type', reshape(double(vehicleCtx.Vehicle_Type), 1, 7), ...
    'Q', Q, ...
    'Q_active', Q_active, ...
    'Xdes', Xdes, ...
    'xdesSource', xdesSource, ...
    'xdesDependency', xdesDependency, ...
    'R', R, ...
    'F', F, ...
    'Xa', Xa, ...
    'G', G, ...
    'Qfb', Qfb, ...
    'nIn', nIn, ...
    'edgeKeys', edgeKeys, ...
    'edgeInputs', edgeInputs);

costFun = @(u) eval_running_cost(u, costSpec);
costAndGradFun = @(u) eval_running_cost_and_grad(u, costSpec);
mixedPartialFun = @(rolloutJac) eval_running_mixed_partial(rolloutJac, costSpec);

ref = struct( ...
    'receiver', vehicleCtx.receiver, ...
    'step', vehicleCtx.step, ...
    'time', vehicleCtx.time, ...
    'edgeKeys', edgeKeys, ...
    'nIn', nIn, ...
    'c_latched', c_latched, ...
    'chiCtrl', chiCtrl, ...
    'lambdaRun', lambdaRun, ...
    'lambdaTer', lambdaTer, ...
    'gate', gateVec, ...
    'wRun', wRun, ...
    'wTer', wTer, ...
    'isObsEdge', isObsEdge, ...
    'packetValid', packetValidVec, ...
    'rhoSens', rhoSensVec, ...
    'Xdes', Xdes, ...
    'xdesSource', xdesSource, ...
    'Q_active', Q_active, ...
    'trustedSourceIds', trustedSourceIds, ...
    'nObsAnchors', nObsAnchors, ...
    'nTrustedAnchors', nTrustedAnchors, ...
    'anchorCount', anchorCount, ...
    'anchorStatus', anchorStatus, ...
    'anchorDegraded', anchorDegraded, ...
    'cthActive', cthActive, ...
    'cthTargetActive', cthTargetActive, ...
    'cthDirectionBoundary', cthBoundary, ...
    'h_fb_target', h_fb_target, ...
    'h_fb_eff', h_fb, ...
    'N_T', N_T, ...
    'D_T', D_T, ...
    'yBar_T', yBar_T, ...
    'dyBar_dc', dyBar_dc, ...
    'costFun', costFun, ...
    'costAndGradFun', costAndGradFun, ...
    'costFromRolloutFun', @(u, ro) eval_running_cost_and_grad(u, costSpec, ro), ...
    'mixedPartialFun', mixedPartialFun, ...
    'evalBreakdownFun', @(u) eval_running_breakdown(u, costSpec));
end

% =========================================================================
% Split DPF Risk & Gate Evaluation (respecting observability)
% =========================================================================
function dpf = evaluate_split_dpf(rx, obs, pktValid, obsValid, Ts, tp, T_hist_prev, gate_prev, clgaOpts)
tp = fill_trust_defaults(tp);
mask = struct( ...
    'packetValid', pktValid, ...
    'obsValid', obsValid, ...
    'shiftValid', false, ...
    'phyValid', false, ...
    'firstPacketNoOverlap', false);

if ~pktValid
    R_obs = NaN;
    R_shift = NaN;
    R_data = 1;
    R_phy = 1;
    R_dp = 1;
    R_term = 1;
    T_inst = 0;
    T_inst_term = 0;
    eta = tp.eta_down;
    T_hist = clamp((1 - eta) * T_hist_prev + eta * T_inst, 0, 1);
    T_term = min(T_inst_term, T_hist);
    lambdaRun = clamp(tp.lambda_min + (1 - tp.lambda_min) * T_hist, tp.lambda_min, 1);
    lambdaTer = clamp(tp.lambda_min + (1 - tp.lambda_min) * T_term, tp.lambda_min, 1);
    dpf = struct( ...
        'R_obs', R_obs, 'R_shift', R_shift, 'R_data', R_data, ...
        'R_phy', R_phy, 'R_dp', R_dp, 'R_term', R_term, ...
        'R_kin', 1, 'R_acc', 1, 'R_jerk', 1, ...
        'T_inst', T_inst, 'T_inst_term', T_inst_term, ...
        'T_hist', T_hist, 'T_term', T_term, ...
        'lambdaRun', lambdaRun, 'lambdaTer', lambdaTer, ...
        'gate', 0, ...
        'evidenceMask', mask, ...
        'evidenceStatus', "packet_invalid");
    return
end

Xmsg = double(rx.Xmsg_abs(:, 1:2));
pos_msg = Xmsg(:, 1);
vel_msg = Xmsg(:, 2);
nRows = size(Xmsg, 1);

% 1) Head observation evidence (ONLY when independent observation is available)
if obsValid
    r_obs_p = abs(pos_msg(1) - obs.pos_obs);
    r_obs_v = abs(vel_msg(1) - obs.vel_obs);
    R_obs_p = risk_map(r_obs_p, tp.tau_obs_p, tp.scale_obs_p, tp.risk_map_shape);
    R_obs_v = risk_map(r_obs_v, tp.tau_obs_v, tp.scale_obs_v, tp.risk_map_shape);
    R_obs = risk_union([R_obs_p, R_obs_v]);
else
    R_obs = NaN; % missing evidence is explicit, NOT falsely zero
end

% 2) Cross-packet temporal overlap evidence
Xprev = rx.Xmsg_prev_abs;
stepGap = 1;
if isfield(rx, 'prevPacketStepGap') && ~isempty(rx.prevPacketStepGap) && rx.prevPacketStepGap >= 1
    stepGap = round(rx.prevPacketStepGap);
end
prevValid = isnumeric(Xprev) && ismatrix(Xprev) && size(Xprev, 1) == nRows && ...
    size(Xprev, 2) >= 2 && all(isfinite(Xprev(:, 1:2)), 'all') && (stepGap < nRows);

R_shift_raw = NaN;
R_shift_eff = 0;
if prevValid
    Xprev = double(Xprev(:, 1:2));
    if obsValid && stepGap == 1
        % Align previous packet using independent sensor observation (NOT simulation truth)
        Xprev_aligned = AlignPreviousPacket(Xprev, obs.pos_obs, obs.vel_obs, Ts);
        num_pairs = nRows - 1;
        N_data = min(num_pairs, max(tp.data_window_min_points, round(tp.data_window_time / Ts)));
        if N_data >= 1
            r_shift_p = mean(abs(pos_msg(1:N_data) - Xprev_aligned(2:N_data+1, 1)));
            r_shift_v = mean(abs(vel_msg(1:N_data) - Xprev_aligned(2:N_data+1, 2)));
            mask.shiftValid = true;
        end
    else
        % Unobservable edge (or multi-step gap): pure timestamp overlap without truth
        num_overlap = nRows - stepGap;
        N_data = min(num_overlap, max(tp.data_window_min_points, round(tp.data_window_time / Ts)));
        if N_data >= 1
            r_shift_p = mean(abs(pos_msg(1:N_data) - Xprev(1+stepGap:N_data+stepGap, 1)));
            r_shift_v = mean(abs(vel_msg(1:N_data) - Xprev(1+stepGap:N_data+stepGap, 2)));
            mask.shiftValid = true;
        end
    end
end

if mask.shiftValid
    R_shift_p = risk_map(r_shift_p, tp.tau_shift_p, tp.scale_shift_p, tp.risk_map_shape);
    R_shift_v = risk_map(r_shift_v, tp.tau_shift_v, tp.scale_shift_v, tp.risk_map_shape);
    R_shift_raw = risk_union([R_shift_p, R_shift_v]);
    if tp.enable_shift_risk
        R_shift_eff = R_shift_raw;
    else
        R_shift_eff = 0;
    end
else
    mask.firstPacketNoOverlap = true;
end

% 3) In-packet physical consistency (sender vehicle envelope)
mask.phyValid = true;
kin = abs(diff(pos_msg) - 0.5 * Ts * (vel_msg(1:end-1) + vel_msg(2:end)));
a_msg = diff(vel_msg) / Ts;
acc_viol = max(a_msg - tp.a_max, 0) + max(tp.a_min - a_msg, 0);
r_kin = max(kin);
r_acc = max(acc_viol);
if numel(a_msg) >= 2
    jerk_msg = diff(a_msg) / Ts;
    r_jerk = max(max(abs(jerk_msg) - tp.jerk_max, 0));
else
    r_jerk = 0;
end
R_kin  = risk_map(r_kin,  tp.tau_kin,  tp.scale_kin,  tp.risk_map_shape);
R_acc  = risk_map(r_acc,  tp.tau_acc,  tp.scale_acc,  tp.risk_map_shape);
R_jerk = risk_map(r_jerk, tp.tau_jerk, tp.scale_jerk, tp.risk_map_shape);
R_phy  = risk_union([R_kin, R_acc, R_jerk]);

% 4) Fuse available evidence according to observability
if obsValid
    R_data = risk_union([R_obs, R_shift_eff]);
    R_dp   = risk_union([R_data, R_phy]);
    R_term = risk_union([R_obs, R_phy]);
    evidenceStatus = "evidence_sufficient";
else
    if mask.shiftValid
        R_data = R_shift_eff;
        R_dp   = risk_union([R_data, R_phy]);
        evidenceStatus = "unobs_overlap_and_physics";
    else
        R_data = NaN;
        R_dp   = R_phy;
        evidenceStatus = "first_packet_no_overlap";
    end
    R_term = R_phy;
end

T_inst = clamp(1 - R_dp, 0, 1);
if T_inst < T_hist_prev
    eta = tp.eta_down;
else
    eta = tp.eta_up;
end
T_hist = clamp((1 - eta) * T_hist_prev + eta * T_inst, 0, 1);
T_inst_term = clamp(1 - R_term, 0, 1);
T_term = min(T_inst_term, T_hist);

lambdaRun = clamp(tp.lambda_min + (1 - tp.lambda_min) * T_hist, tp.lambda_min, 1);
lambdaTer = clamp(tp.lambda_min + (1 - tp.lambda_min) * T_term, tp.lambda_min, 1);

% 5) Instantaneous protection gate g_ij(k) in {0, 1}
gate = 1;
if ~obsValid && mask.firstPacketNoOverlap && ~clgaOpts.unobservableFirstPacketGate
    gate = 0;
end
if clgaOpts.enableHysteresisGate
    if gate_prev
        if T_hist < clgaOpts.gateOffTrustThreshold
            gate = 0;
        end
    else
        if T_hist < clgaOpts.gateOnTrustThreshold
            gate = 0;
        end
    end
end

dpf = struct( ...
    'R_obs', R_obs, 'R_shift', R_shift_raw, 'R_data', R_data, ...
    'R_phy', R_phy, 'R_dp', R_dp, 'R_term', R_term, ...
    'R_kin', R_kin, 'R_acc', R_acc, 'R_jerk', R_jerk, ...
    'T_inst', T_inst, 'T_inst_term', T_inst_term, ...
    'T_hist', T_hist, 'T_term', T_term, ...
    'lambdaRun', lambdaRun, 'lambdaTer', lambdaTer, ...
    'gate', gate, ...
    'evidenceMask', mask, ...
    'evidenceStatus', evidenceStatus);
end

% =========================================================================
% Shared Running Cost, Analytical Gradient, Breakdown, and Mixed Partials
% =========================================================================
function J = eval_running_cost(u, spec)
J = eval_running_cost_and_grad(u, spec);
end

function [J, gradU] = eval_running_cost_and_grad(u, spec, ro)
needGrad = (nargout >= 2);
if nargin < 3
    ro = RolloutCLGADynamics(spec.X0, u, spec.Vehicle_Type, spec.Ts, needGrad);
end
Np = spec.Np;
Y = ro.Y;              % (Np+1)x2; stages s = 0..Np-1 correspond to rows 1..Np
h_vec = ro.h_vec;      % (Np+1)x1

J = 0;
if needGrad
    gradU = zeros(Np, 1);
    dJ_dY = zeros(Np, 2); % derivative of J wrt Y(1:Np, :)
end

for idx = 1:Np
    y_s = Y(idx, :);
    u_s = u(idx);
    h_s = h_vec(idx);

    % Self costs (Eq. 7)
    if spec.Q_active
        e_des = y_s - spec.Xdes(idx, 1:2);
        J = J + e_des * spec.Q * e_des';
        if needGrad
            dJ_dY(idx, :) = dJ_dY(idx, :) + 2 * (e_des * spec.Q);
        end
    end

    e_u = u_s - h_s;
    J = J + spec.R * (e_u ^ 2);
    if needGrad
        gradU(idx) = gradU(idx) + 2 * spec.R * e_u;
        dJ_dY(idx, 2) = dJ_dY(idx, 2) - 2 * spec.R * e_u * ro.dh_vec(idx);
    end

    e_self = y_s - spec.Xa(idx, 1:2);
    J = J + e_self * spec.F * e_self';
    if needGrad
        dJ_dY(idx, :) = dJ_dY(idx, :) + 2 * (e_self * spec.F);
    end

    % Neighbor costs (Eqs. 8-9)
    for m = 1:spec.nIn
        e = spec.edgeInputs(m);
        if e.wRun > 0 && e.packetValid
            e_comm = y_s - e.Xcomm(idx, 1:2);
            J = J + e.wRun * (e_comm * spec.G * e_comm');
            if needGrad
                dJ_dY(idx, :) = dJ_dY(idx, :) + 2 * e.wRun * (e_comm * spec.G);
            end
        end
        if e.obsAvailable
            wFb = (1 - e.wRun) * e.rhoSens;
            if wFb > 0
                e_fb = (e.E_cth * y_s')' - e.Xfb_ref(idx, 1:2);
                J = J + wFb * (e_fb * spec.Qfb * e_fb');
                if needGrad
                    dJ_dY(idx, :) = dJ_dY(idx, :) + 2 * wFb * ((e_fb * spec.Qfb) * e.E_cth);
                end
            end
        end
    end
end

if needGrad
    % Chain rule from Y(2:Np, :) to u (note Y(1,:) = X0(1:2) has zero du Jacobian)
    for idx = 2:Np
        gradU = gradU + ro.dp_du(idx, :)' * dJ_dY(idx, 1) + ro.dv_du(idx, :)' * dJ_dY(idx, 2);
    end
end
end

function bd = eval_running_breakdown(u, spec)
ro = RolloutCLGADynamics(spec.X0, u, spec.Vehicle_Type, spec.Ts, false);
Np = spec.Np;
Y = ro.Y;
h_vec = ro.h_vec;

J_des = 0;
J_u = 0;
J_self = 0;
J_comm = zeros(1, spec.nIn);
J_fb = zeros(1, spec.nIn);

for idx = 1:Np
    y_s = Y(idx, :);
    if spec.Q_active
        e_des = y_s - spec.Xdes(idx, 1:2);
        J_des = J_des + e_des * spec.Q * e_des';
    end
    J_u = J_u + spec.R * (u(idx) - h_vec(idx))^2;
    e_self = y_s - spec.Xa(idx, 1:2);
    J_self = J_self + e_self * spec.F * e_self';

    for m = 1:spec.nIn
        e = spec.edgeInputs(m);
        if e.wRun > 0 && e.packetValid
            e_comm = y_s - e.Xcomm(idx, 1:2);
            J_comm(m) = J_comm(m) + e.wRun * (e_comm * spec.G * e_comm');
        end
        if e.obsAvailable
            wFb = (1 - e.wRun) * e.rhoSens;
            if wFb > 0
                e_fb = (e.E_cth * y_s')' - e.Xfb_ref(idx, 1:2);
                J_fb(m) = J_fb(m) + wFb * (e_fb * spec.Qfb * e_fb');
            end
        end
    end
end

bd = struct( ...
    'J_des', J_des, ...
    'J_u', J_u, ...
    'J_self', J_self, ...
    'J_comm_by_edge', J_comm, ...
    'J_fb_by_edge', J_fb, ...
    'J_total', J_des + J_u + J_self + sum(J_comm) + sum(J_fb));
end

function Phi_c = eval_running_mixed_partial(ro, spec)
% Eqs. (11)-(12): d(grad_u J_DMPC) / d(c_ij), size Np x nIn.
% Evaluates full terms with distinct G and rhoSens * Qfb (never dropping y_s).
Np = spec.Np;
nIn = spec.nIn;
Phi_c = zeros(Np, nIn);
if nIn == 0
    return
end

Y = ro.Y;
for m = 1:nIn
    e = spec.edgeInputs(m);
    if e.gate <= 0 || ~e.packetValid
        continue
    end
    scale = 2 * e.lambdaRun * e.gate;
    acc = zeros(Np, 1);
    % Stage s=0 has dY_0/du = 0; sum over s=1..Np-1 (row indices 2..Np)
    for idx = 2:Np
        y_s = Y(idx, :)';
        y_comm_s = e.Xcomm(idx, 1:2)';
        vec = spec.G * (y_s - y_comm_s);
        if e.obsAvailable
            e_fb = e.E_cth * y_s - e.Xfb_ref(idx, 1:2)';
            vec = vec - e.rhoSens * (e.E_cth' * (spec.Qfb * e_fb));
        end
        acc = acc + ro.dp_du(idx, :)' * vec(1) + ro.dv_du(idx, :)' * vec(2);
    end
    Phi_c(:, m) = scale * acc;
end
end

% =========================================================================
% Local Helpers
% =========================================================================
function e = empty_edge_input()
e = struct( ...
    'edgeKey', [NaN, NaN], 'receiver', NaN, 'sender', NaN, ...
    'timestamp', NaN, 'packetReceived', false, 'packetValid', false, ...
    'packetAge', Inf, 'obsAvailable', false, ...
    'evidenceMask', struct(), 'evidenceStatus', "", ...
    'lambdaRun', NaN, 'lambdaTer', NaN, 'gate', 0, ...
    'c', 0, 'chiCtrl', 0, 'wRun', 0, 'wTer', 0, ...
    'rhoSens', 1, 'offset', 0, ...
    'Xcomm', [], 'commSource', "", 'Xfb', [], 'Xfb_ref', [], 'E_cth', eye(2), 'fbSource', "", ...
    'pos_obs', NaN, 'vel_obs', NaN, 'obsUncertainty', [0, 0], ...
    'dpf', struct());
end

function y = risk_map(r, tau, scale, shape)
normalized = max(0, r - tau) / max(scale, eps);
q = log1p(normalized);
y = clamp(q / (max(shape, eps) + q), 0, 1);
end

function value = risk_union(parts)
value = clamp(1 - prod(1 - clamp(parts, 0, 1)), 0, 1);
end

function value = clamp(value, lo, hi)
value = min(max(value, lo), hi);
end

function p = fill_trust_defaults(p)
defaults = struct( ...
    'tau_obs_p',0.05,'scale_obs_p',0.25, ...
    'tau_obs_v',0.05,'scale_obs_v',0.25, ...
    'tau_shift_p',0.05,'scale_shift_p',0.20, ...
    'tau_shift_v',0.03,'scale_shift_v',0.15, ...
    'data_window_time',0.5,'data_window_min_points',3, ...
    'risk_map_shape',2.5, ...
    'tau_kin',1e-3,'scale_kin',0.02, ...
    'a_min',-3,'a_max',2,'tau_acc',0,'scale_acc',0.5, ...
    'jerk_max',4,'tau_jerk',0,'scale_jerk',1, ...
    'eta_down',0.35,'eta_up',0.08,'lambda_min',0.05, ...
    'enable_shift_risk',true);
names = fieldnames(defaults);
for k = 1:numel(names)
    if ~isfield(p, names{k}) || isempty(p.(names{k}))
        p.(names{k}) = defaults.(names{k});
    end
end
end
