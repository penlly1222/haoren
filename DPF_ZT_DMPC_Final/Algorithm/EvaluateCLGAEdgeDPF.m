function [edgeDPF, trustStateOut] = EvaluateCLGAEdgeDPF(rxRecords, obsRecords, Np, Ts, trustStateIn, clgaOpts)
% EvaluateCLGAEdgeDPF Single-pass per-step split DPF risk, trust, and gate
% evaluation for all ordinary incoming edges of a vehicle.
%
% Separated from authorization-weighted Running/Terminal assembly so the
% simulation runner can inspect ACTUAL post-DPF gate transitions (including
% hysteresis gating with continuous packet delivery) to trigger window
% settlement/reopening BEFORE computing c-dependent weights, while advancing
% DPF historical trust T_hist EXACTLY ONCE per step.

nIn = numel(rxRecords);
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

T_hist_out = ones(1, nIn);
gate_out   = false(1, nIn);
edgeDPF    = repmat(empty_dpf_entry(), 1, nIn);

for m = 1:nIn
    rx  = rxRecords(m);
    obs = obsRecords(m);
    ek  = reshape(double(rx.edgeKey), 1, 2);

    pktValid = logical(rx.packetReceived) && ...
        isnumeric(rx.Xmsg_abs) && ismatrix(rx.Xmsg_abs) && ...
        size(rx.Xmsg_abs, 1) == (Np + 1) && size(rx.Xmsg_abs, 2) >= 2 && ...
        all(isfinite(rx.Xmsg_abs(:, 1:2)), 'all');
    obsValid = logical(obs.obsAvailable) && ...
        isscalar(obs.pos_obs) && isfinite(obs.pos_obs) && ...
        isscalar(obs.vel_obs) && isfinite(obs.vel_obs);

    if isfield(clgaOpts, 'admissionMode') && clgaOpts.admissionMode == "packet_gate_only"
        dpf = packet_gate_admission(pktValid, obsValid);
    else
        tp = fill_trust_defaults(rx.senderTrustParams);
        dpf = eval_single_edge(rx, obs, pktValid, obsValid, Ts, tp, ...
            T_hist_in(m), gate_prev_in(m), clgaOpts);
    end

    % Eq. (4) invariant check
    assert(dpf.lambdaRun >= 0 && dpf.lambdaTer >= 0 && ...
           dpf.lambdaTer <= dpf.lambdaRun + 1e-12 && dpf.lambdaRun <= 1 + 1e-12, ...
           'CLGA:InvalidDPFAdmission', ...
           'DPF admission violated 0 <= lambdaTer <= lambdaRun <= 1 on edge (%d,%d).', ek(1), ek(2));

    T_hist_out(m) = dpf.T_hist;
    gate_out(m)   = logical(dpf.gate);

    entry = empty_dpf_entry();
    entry.edgeKey  = ek;
    entry.pktValid = pktValid;
    entry.obsValid = obsValid;
    entry.dpf      = dpf;
    edgeDPF(m)     = entry;
end

trustStateOut = struct('T_hist', T_hist_out, 'gateState', gate_out);
end

function dpf = packet_gate_admission(pktValid, obsValid)
gate = double(pktValid);
mask = struct('packetValid', pktValid, 'obsValid', obsValid, ...
    'shiftValid', false, 'phyValid', false, 'firstPacketNoOverlap', false);
dpf = struct('R_obs', NaN, 'R_shift', NaN, 'R_data', NaN, 'R_phy', NaN, ...
    'R_dp', NaN, 'R_term', NaN, 'R_kin', NaN, 'R_acc', NaN, 'R_jerk', NaN, ...
    'T_inst', gate, 'T_inst_term', gate, 'T_hist', gate, 'T_term', gate, ...
    'lambdaRun', 1, 'lambdaTer', 1, 'gate', gate, ...
    'evidenceMask', mask, 'evidenceStatus', "packet_gate_only");
end

function dpf = eval_single_edge(rx, obs, pktValid, obsValid, Ts, tp, T_hist_prev, gate_prev, clgaOpts)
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

% 1) Head observation evidence (ONLY when independent observation available)
if obsValid
    r_obs_p = abs(pos_msg(1) - obs.pos_obs);
    r_obs_v = abs(vel_msg(1) - obs.vel_obs);
    R_obs_p = risk_map(r_obs_p, tp.tau_obs_p, tp.scale_obs_p, tp.risk_map_shape);
    R_obs_v = risk_map(r_obs_v, tp.tau_obs_v, tp.scale_obs_v, tp.risk_map_shape);
    R_obs = risk_union([R_obs_p, R_obs_v]);
else
    R_obs = NaN;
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
        Xprev_aligned = AlignPreviousPacket(Xprev, obs.pos_obs, obs.vel_obs, Ts);
        num_pairs = nRows - 1;
        N_data = min(num_pairs, max(tp.data_window_min_points, round(tp.data_window_time / Ts)));
        if N_data >= 1
            r_shift_p = mean(abs(pos_msg(1:N_data) - Xprev_aligned(2:N_data+1, 1)));
            r_shift_v = mean(abs(vel_msg(1:N_data) - Xprev_aligned(2:N_data+1, 2)));
            mask.shiftValid = true;
        end
    else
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
forceGateClosed = isfield(clgaOpts, 'forceCloseCommGate') && logical(clgaOpts.forceCloseCommGate);
if ~forceGateClosed && isfield(clgaOpts, 'forceCloseCommGateIntervals') && ~isempty(clgaOpts.forceCloseCommGateIntervals)
    ivs = double(clgaOpts.forceCloseCommGateIntervals);
    tNowEdge = double(rx.timestamp);
    for rIv = 1:size(ivs, 1)
        if tNowEdge >= ivs(rIv, 1) && tNowEdge < ivs(rIv, 2)
            forceGateClosed = true;
            break
        end
    end
end
if forceGateClosed
    gate = 0;
elseif ~obsValid && mask.firstPacketNoOverlap && ~clgaOpts.unobservableFirstPacketGate
    gate = 0;
elseif clgaOpts.enableHysteresisGate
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

function e = empty_dpf_entry()
e = struct('edgeKey', [NaN, NaN], 'pktValid', false, 'obsValid', false, 'dpf', struct());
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
