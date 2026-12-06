function tbl = RunRAADStrategyCompare()
% Head-to-head probe of two mechanism-faithful adaptation strategies for Gao et al. (2026)
% on our 20-vehicle TPF common platform:
%   Strategy 1: Unmodified SimulateRAADDMPC (CV extrapolation) with feature-scaled attention [10, 4, 0.005]
%   Strategy 2: Common-platform assumed-trajectory DMPC (Zheng/CLGA Pa/Va + F=10I, G=5I, R=1)
%               with Gao Eq. (14)-(19) channel-reliability/delay/distance attention fusion.
% Strictly isolated inside results_clga_v25/raad_2026_repro/n20_probe/.

probeDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(fileparts(fileparts(probeDir)));
addpath(projectRoot);
SetupPaths();
addpath(fullfile(projectRoot, 'Comparison', 'RAAD_2026'));

p20Dir = fullfile(projectRoot, 'results_clga_v25', 'paper_unified_20261202_platoon20');
origDir = fullfile(projectRoot, 'results_clga_v25', 'paper_5fig_compact_20261205', 'original_dmpc_n20');
param20File = fullfile(p20Dir, 'PlatoonParameter_20veh_T18_Constructed.mat');
P20 = load(param20File);
[~, ~, a0, x0, v0] = LeaderReference(P20.Num_step, 20, P20.Tim_step);
[x0_ref, v0_ref] = LeaderReference(P20.Num_step, 20, P20.Tim_step);

S_no  = load(fullfile(p20Dir, 'N20_TPF_NoAttack_V25.mat'));
S_pl  = load(fullfile(p20Dir, 'N20_TPF_PacketLoss.mat'));
S_sd  = load(fullfile(p20Dir, 'N20_TPF_SlowDrift_Combined.mat'));
S_fdi = load(fullfile(p20Dir, 'N20_TPF_Formal_FDI_Mixed.mat'));

fprintf('PacketLoss attack edges:\n'); disp(S_pl.attack_configuration.attack_edges);
fprintf('SlowDrift attack edges:\n');  disp(S_sd.attack_configuration.attack_edges);
fprintf('FormalFDI attack edges:\n');  disp(S_fdi.attack_configuration.attack_edges);

% Additional Gate-2 stress test: transient packet loss during leader acceleration ramp t=[1.0, 2.5)s
% on direct predecessor edges (3<-2, 6<-5, 10<-9, 14<-13) so stale held packets actually lag!
scen_tpl = struct( ...
    'attack_type', "packet_loss", ...
    'attack_edges', [3, 2; 6, 5; 10, 9; 14, 13], ...
    'attack_starts', [1.0; 1.1; 1.2; 1.3], ...
    'attack_ends',   [2.5; 2.6; 2.7; 2.8], ...
    'attack_type_by_edge', repmat("packet_loss", 4, 1), ...
    'half_open_attack_intervals', true);

baseCfg = RAADDefaultConfig();
baseCfg.Ts = P20.Tim_step; baseCfg.Np = 20; baseCfg.dDes = 20; baseCfg.Tsim = P20.Time_sim;
baseCfg.nFollowers = 20; baseCfg.mPF = 2; baseCfg.maxDelay = 20;
baseCfg.initialPositionOffset = 0; baseCfg.g = P20.g; baseCfg.accelLimit = 6;
baseCfg.leaderProfile = @(t) deal_leader(x0, v0, a0);
baseCfg.vehicle = struct('mass', P20.Mass(:).', 'tau', P20.Tao(:).', 'drag', P20.Ca(:).', ...
    'radius', P20.R(:).', 'etaDrive', P20.Eta, 'rolling', P20.f);

scenarios = { ...
    'NoAttack',            S_no.attack_configuration,  fullfile(p20Dir, 'N20_TPF_NoAttack_V25.mat'), fullfile(probeDir, 'N20_TPF_NoAttack_OriginalDMPC.mat'); ...
    'PacketLoss',          S_pl.attack_configuration,  fullfile(p20Dir, 'N20_TPF_PacketLoss.mat'),   fullfile(probeDir, 'N20_TPF_PacketLoss_OriginalDMPC.mat'); ...
    'TransientPacketLoss', scen_tpl,                   '',                                           ''; ...
    'SlowDrift_Combined',  S_sd.attack_configuration,  fullfile(p20Dir, 'N20_TPF_SlowDrift_Combined.mat'), fullfile(origDir, 'N20_TPF_SlowDrift_OriginalDMPC.mat'); ...
    'Formal_FDI_Mixed',    S_fdi.attack_configuration, fullfile(p20Dir, 'N20_TPF_Formal_FDI_Mixed.mat'),   ''};

rows = {};
for si = 1:size(scenarios, 1)
    sName = scenarios{si, 1};
    scen = scenarios{si, 2};
    clgaPath = scenarios{si, 3};
    origPath = scenarios{si, 4};

    if ~isempty(clgaPath) && isfile(clgaPath)
        rows(end+1, :) = eval_repo_mat(sName, 'CLGA-ZT-DMPC', clgaPath); %#ok<AGROW>
    end
    if ~isempty(origPath) && isfile(origPath)
        rows(end+1, :) = eval_repo_mat(sName, 'Original_DMPC_Ref', origPath); %#ok<AGROW>
    end

    % Strategy 1: Unmodified Gao CV-extrapolation with feature-scaled attention [10, 4, 0.005]
    cfg1 = baseCfg;
    cfg1.attentionWeights = [10, 4, 0.005];
    [dHook, pHook] = build_attack_hooks(scen, P20.Tim_step);
    cfg1.delayModel = dHook;
    cfg1.packetHook = pHook;
    fprintf('Running %-19s | S1_CV_Bal_10_4_0005 ...\n', sName);
    res1 = SimulateRAADDMPC(cfg1);
    save(fullfile(probeDir, sprintf('S1_CV_%s.mat', sName)), 'res1', 'scen');
    rows(end+1, :) = eval_raad_res(sName, 'S1_CV_Bal_10_4_0005', res1); %#ok<AGROW>

    % Strategy 2: Common-platform Assumed-Trajectory DMPC (Zheng/CLGA backbone + Gao attention)
    s2Specs = { ...
        'S2_AT_Equal_OrigChk',  "equal",     [250, 17, 2]; ...
        'S2_AT_RAAD_250_17_2',  "attention", [250, 17, 2]; ...
        'S2_AT_RAAD_50_5_005',  "attention", [50,  5,  0.05]; ...
        'S2_AT_RAAD_10_4_0005', "attention", [10,  4,  0.005]};
    for vi = 1:size(s2Specs, 1)
        mName = s2Specs{vi, 1};
        modeStr = s2Specs{vi, 2};
        attW = s2Specs{vi, 3};
        fprintf('Running %-19s | %-20s ...\n', sName, mName);
        res2 = simulate_assumed_traj_raad(P20, x0_ref, v0_ref, x0, v0, scen, baseCfg.channel, modeStr, attW);
        save(fullfile(probeDir, sprintf('%s_%s.mat', mName, sName)), 'res2', 'scen');
        rows(end+1, :) = eval_s2_res(sName, mName, res2); %#ok<AGROW>
    end
end

tbl = cell2table(rows, 'VariableNames', {'Scenario', 'Method', 'MaxAbsEd_m', 'MaxAbsEv_mps', ...
    'Ed_RMS_m', 'Ev_RMS_mps', 'DeltaU_RMS_Nm', 'J_fix20_x1e3', 'MinGap_m', 'SolverFailCnt', ...
    'AvgW_DirectPred', 'AvgW_DroppedEdge'});
writetable(tbl, fullfile(probeDir, 'RAAD_StrategyCompare_Summary.csv'));
disp(tbl);
end

function res = simulate_assumed_traj_raad(P20, x0_ref, v0_ref, x0, v0, scenario, channelCfg, modeStr, attW)
% Mechanism-faithful common-platform adaptation of Gao et al. (2026) onto the exact 20-vehicle
% Zheng/CLGA assumed-trajectory TPF DMPC platform:
%   - Exact VehicleDynamics (analytic-gradient RAADVehicleRollout)
%   - Exact Zheng/CLGA assumed-trajectory broadcast (Pa, Va), ShiftHeldPacket on packet_loss,
%     ApplyOriginalAttack on slow_drift/mixed/data_bias
%   - Exact Zheng TPF weights: F=10I, G=5I, Q1=10I, Q2=10I (when equal) / weighted 2*w*G, R=1
%   - Neighbor fusion weights w_{ij} from Gao Eq. (14)-(19): p_succ(dist), age, dist
%     * modeStr=="equal" reduces identically to Zheng Original DMPC (w=[0.5, 0.5])
%     * modeStr=="attention" applies Gao softmax attention to running G and terminal average.

N = P20.Num_veh;
K = P20.Num_step; % 181 (steps 1..181, control steps 2..181)
Ts = P20.Tim_step;
Np = 20;
d = 20;
g = P20.g; f = P20.f; Eta = P20.Eta;
Mass = P20.Mass(:); Rw = P20.R(:); Ca = P20.Ca(:); Tao = P20.Tao(:);
Tbound = P20.Torquebound;

Position = zeros(K, N);
Velocity = zeros(K, N);
Torque   = zeros(K, N);
U        = zeros(K, N);
Exitflg  = NaN(K, N);

vehicles = cell(N, 1);
for veh = 1:N
    Position(1, veh) = x0(1) - veh * d;
    Velocity(1, veh) = 20;
    Torque(1, veh) = (Mass(veh)*g*f + Ca(veh)*Velocity(1, veh)^2) * Rw(veh) / Eta;
    vehicles{veh} = struct('mass', Mass(veh), 'tau', Tao(veh), 'drag', Ca(veh), ...
        'radius', Rw(veh), 'etaDrive', Eta, 'rolling', f, 'g', g);
end

Pa = zeros(Np+1, N); Va = zeros(Np+1, N); ua = zeros(Np, N);
Pa_next = zeros(Np+1, N); Va_next = zeros(Np+1, N);
for veh = 1:N
    ua(:, veh) = Torque(1, veh);
    Xinit = RAADVehicleRollout([Position(1, veh), Velocity(1, veh), Torque(1, veh)], ua(:, veh), vehicles{veh}, Ts);
    Pa(:, veh) = Xinit(:, 1);
    Va(:, veh) = Xinit(:, 2);
end

attack_cfg = struct('position_bias', 5.0, 'velocity_bias', 3.0, 'physics_tail_length', 3, ...
    'physics_acc_excess', 0.5, 'data_weight', 1.0, 'physics_weight', 1.0, 'slow_drift_rate', [0.35, 0.25]);
hasEdges = isstruct(scenario) && isfield(scenario, 'attack_edges') && ~isempty(scenario.attack_edges);

Xhold_state = cell(N, N);
packet_age_state = zeros(N, N);
for veh = 2:N
    nbrs = max(1, veh-2):(veh-1);
    for s = nbrs
        Xhold_state{veh, s} = [Pa(:, s), Va(:, s)];
    end
end

opts = optimoptions('fmincon', 'Algorithm', 'sqp', 'Display', 'off', ...
    'SpecifyObjectiveGradient', true, 'SpecifyConstraintGradient', true, ...
    'OptimalityTolerance', 1e-5, 'ConstraintTolerance', 1e-5, 'MaxIterations', 500);

Fmat = 10 * eye(2);
Gmat = 5 * eye(2);
Q1mat = 10 * eye(2);
Rcost = 1.0;

wDirectList = [];
wDroppedList = [];

for step = 2:K
    t_now = (step - 1) * Ts;
    sched = BuildAttackSchedule(t_now, scenario);
    for veh = 1:N
        vpar = vehicles{veh};
        X0 = [Position(step-1, veh), Velocity(step-1, veh), Torque(step-1, veh)];
        Xa = [Pa(:, veh), Va(:, veh)];
        Xdes = [x0_ref(step-1:step+Np-1) - veh*d, v0_ref(step-1:step+Np-1)];
        lb = Tbound(veh, 1) * ones(Np, 1);
        ub = Tbound(veh, 2) * ones(Np, 1);
        u0 = ua(:, veh);

        if veh == 1
            Q_eff = Q1mat;
            ref_cells = {};
            w_cells = [];
            Pnp = Xdes(end, 1); Vnp = Xdes(end, 2);
        elseif veh == 2
            % Veh 2 receives leader (0, always fresh) + pred 1 (subject to packet loss/attack)
            [Xcomm1, age1, pRx1, Xabs1] = receive_edge(veh, 1, d, Pa, Va, Xhold_state, packet_age_state, ...
                scenario, sched, attack_cfg, Ts, t_now, hasEdges);
            Xhold_state{veh, 1} = Xabs1;
            packet_age_state(veh, 1) = age1;
            pRx0 = x0_ref(step-1);
            distVec = [abs(pRx0 - X0(1)); abs(pRx1 - X0(1))];
            ageVec  = [0; age1];
            w2 = compute_attention(distVec, ageVec, channelCfg, modeStr, attW); % [w_leader; w_pred1]
            if modeStr == "equal"
                % Exact Zheng Veh 2: Q2=10I on Xdes, G2=5I on pred 1, terminal 0.5/0.5
                Q_eff = Q1mat;
                ref_cells = {Xcomm1};
                w_cells = 1.0; % 1 * Gmat
                Pnp = 0.5 * (Xdes(end, 1) + Xcomm1(end, 1));
                Vnp = 0.5 * (Xdes(end, 2) + Xcomm1(end, 2));
            else
                % Attention-weighted fusion of leader (0) and pred 1
                Q_eff = zeros(2);
                ref_cells = {Xdes, Xcomm1};
                w_cells = 2.0 * w2; % sum = 2 * Gmat = 10I (matches veh 3..20)
                Pnp = w2(1)*Xdes(end, 1) + w2(2)*Xcomm1(end, 1);
                Vnp = w2(1)*Xdes(end, 2) + w2(2)*Xcomm1(end, 2);
            end
            wDirectList(end+1) = w2(2); %#ok<AGROW>
            if age1 > 0, wDroppedList(end+1) = w2(2); end %#ok<AGROW>
        else
            % Veh 3..20: two predecessors [veh-1, veh-2]
            nbrs = [veh-1, veh-2];
            Xcomm_c = cell(1, 2);
            distVec = zeros(2, 1);
            ageVec  = zeros(2, 1);
            for mm = 1:2
                s = nbrs(mm);
                off = (veh - s) * d;
                [Xcomm_m, age_m, pRx_m, Xabs_m] = receive_edge(veh, s, off, Pa, Va, Xhold_state, packet_age_state, ...
                    scenario, sched, attack_cfg, Ts, t_now, hasEdges);
                Xhold_state{veh, s} = Xabs_m;
                packet_age_state(veh, s) = age_m;
                Xcomm_c{mm} = Xcomm_m;
                distVec(mm) = abs(pRx_m - X0(1));
                ageVec(mm)  = age_m;
            end
            w2 = compute_attention(distVec, ageVec, channelCfg, modeStr, attW); % [w_{i-1}; w_{i-2}]
            wDirectList(end+1) = w2(1); %#ok<AGROW>
            for mm = 1:2
                if ageVec(mm) > 0, wDroppedList(end+1) = w2(mm); end %#ok<AGROW>
            end
            Q_eff = zeros(2);
            ref_cells = Xcomm_c;
            w_cells = 2.0 * w2; % For equal [0.5;0.5], 2*0.5*G = G on each edge -> IDENTICAL to Zheng!
            Pnp = w2(1)*Xcomm_c{1}(end, 1) + w2(2)*Xcomm_c{2}(end, 1);
            Vnp = w2(1)*Xcomm_c{1}(end, 2) + w2(2)*Xcomm_c{2}(end, 2);
        end

        Tnp = (Ca(veh)*Vnp^2 + Mass(veh)*g*f) * Rw(veh) / Eta;
        [u, Xopt, flag] = solve_zheng_analytic(X0, u0, lb, ub, vpar, Ts, Np, ...
            Q_eff, Xdes, Rcost, Fmat, Xa, Gmat, ref_cells, w_cells, [Pnp, Vnp, Tnp], opts);

        U(step, veh) = u(1);
        Exitflg(step, veh) = flag;
        Position(step, veh) = Xopt(2, 1);
        Velocity(step, veh) = Xopt(2, 2);
        Torque(step, veh)   = Xopt(2, 3);

        % Shift assumed trajectory (exact Zheng/SimulateTPF protocol)
        u_shift = [u(2:end); (Ca(veh)*Xopt(end, 2)^2 + Mass(veh)*g*f)*Rw(veh)/Eta];
        ua(:, veh) = u_shift;
        Xass = RAADVehicleRollout(Xopt(2, :), u_shift, vpar, Ts);
        Pa_next(:, veh) = Xass(:, 1);
        Va_next(:, veh) = Xass(:, 2);
    end
    Pa = Pa_next;
    Va = Va_next;
end

res = struct('Position', Position, 'Velocity', Velocity, 'Torque', Torque, 'U', U, ...
    'Exitflg', Exitflg, 'x0', x0(:), 'v0', v0(:), 'd', d, ...
    'AvgW_DirectPred', mean(wDirectList, 'omitnan'), ...
    'AvgW_DroppedEdge', mean(wDroppedList, 'omitnan'));
end

function [Xcomm, ageOut, pRxHead, Xabs] = receive_edge(veh, sender, offset, Pa, Va, Xhold_state, packet_age_state, ...
    scenario, sched, attack_cfg, Ts, t_now, hasEdges)
Xmsg_nom = [Pa(:, sender), Va(:, sender)];
Xcomm = [Xmsg_nom(:, 1) - offset, Xmsg_nom(:, 2)];
edgeIdx = [];
if hasEdges
    edgeIdx = find(scenario.attack_edges(:, 1) == veh & scenario.attack_edges(:, 2) == sender, 1);
end
effectiveType = "none";
if ~isempty(edgeIdx) && sched.active(edgeIdx)
    effectiveType = string(sched.effective_type(edgeIdx));
end
if effectiveType == "packet_loss"
    Xabs = ShiftHeldPacket(Xhold_state{veh, sender}, Ts);
    ageOut = packet_age_state(veh, sender) + 1;
    Xcomm = [Xabs(:, 1) - offset, Xabs(:, 2)];
    pRxHead = Xabs(1, 1);
else
    if ~isempty(edgeIdx) && sched.active(edgeIdx)
        [Xcomm, Xmsg_eval] = ApplyOriginalAttack(Xmsg_nom, Xcomm, veh, sender, sched, scenario, attack_cfg, Ts, t_now);
    else
        Xmsg_eval = Xmsg_nom;
    end
    Xabs = Xmsg_eval;
    ageOut = 0;
    pRxHead = Xabs(1, 1);
end
end

function w = compute_attention(distVec, ageVec, channelCfg, modeStr, attW)
if modeStr == "equal"
    w = ones(numel(distVec), 1) / numel(distVec);
    return;
end
pSucc = RAADChannelSuccessProb(distVec, channelCfg);
features = [pSucc(:), ageVec(:), distVec(:)];
scores = features * (attW(:) .* [1; -1; -1]);
w = exp(scores - max(scores));
w = w / sum(w);
end

function [u, Xopt, flag] = solve_zheng_analytic(X0, u0, lb, ub, vpar, Ts, Np, ...
    Q, Xdes, R, F, Xa, G, ref_cells, w_cells, target, opts)
bound = max(abs([lb(1), ub(1)]));
uEqFactor = vpar.radius / vpar.etaDrive;
lastZ = []; optX = []; grad = []; termJac = []; val = [];
cScale = [1; 1; 100];
objScale = 1e3;

[z, ~, flag] = fmincon(@obj, max(-1, min(1, u0 / bound)), [], [], [], [], ...
    lb / bound, ub / bound, @nonl, opts);
u = z * bound;
eval_all(z);
Xopt = optX;

    function [y, gOut] = obj(zIn)
        eval_all(zIn);
        y = val / objScale;
        gOut = grad / objScale;
    end
    function [c, ceq, dc, dceq] = nonl(zIn)
        eval_all(zIn);
        c = []; dc = [];
        ceq = (optX(end, :) - target).' ./ cScale;
        dceq = termJac ./ cScale.';
    end
    function eval_all(zIn)
        if isequal(zIn, lastZ), return; end
        lastZ = zIn;
        uVec = zIn * bound;
        [optX, DP, DV, DT] = RAADVehicleRollout(X0, uVec, vpar, Ts);
        % Exact Zheng running cost sums stages k=1..Np (indices 1..Np in optX, matching TwoPredecessorRunningCost!)
        Xst = optX(1:Np, 1:2);
        vSt = optX(1:Np, 2);
        uEq = uEqFactor * (vpar.drag * vSt.^2 + vpar.mass * vpar.g * vpar.rolling);
        eff = uVec - uEq;
        dEq = 2 * uEqFactor * vpar.drag * vSt;

        val = R * dot(eff, eff);
        gState = zeros(Np, 2);
        if any(Q(:))
            dQ = Xst - Xdes(1:Np, :);
            qT = dQ * Q;
            val = val + sum(qT .* dQ, 'all');
            gState = gState + 2 * qT;
        end
        dF = Xst - Xa(1:Np, :);
        fT = dF * F;
        val = val + sum(fT .* dF, 'all');
        gState = gState + 2 * fT;
        for m = 1:numel(ref_cells)
            wm = w_cells(m);
            if wm <= 0, continue; end
            dG = Xst - ref_cells{m}(1:Np, :);
            gT = dG * (wm * G);
            val = val + sum(gT .* dG, 'all');
            gState = gState + 2 * gT;
        end
        grad = bound * (DP(1:Np, :).' * gState(:, 1) + ...
            DV(1:Np, :).' * (gState(:, 2) - 2 * R * eff .* dEq) + 2 * R * eff);
        termJac = bound * [DP(end, :).', DV(end, :).', DT(end, :).'];
    end
end

function [p, v, a] = deal_leader(x0, v0, a0)
p = x0(:); v = v0(:); a = a0(:);
end

function [delayFun, packetFun] = build_attack_hooks(scenario, Ts)
ageState = [];
hasEdges = isstruct(scenario) && isfield(scenario, 'attack_edges') && ~isempty(scenario.attack_edges);
slowRate = [0.35, 0.25]; posBiasMixed = 5.0; velBiasMixed = 3.0;
delayFun = @eval_delay; packetFun = @eval_packets;
    function d = eval_delay(k, ~, edges, ~, ~)
        nE = size(edges, 1);
        if isempty(ageState) || numel(ageState) ~= nE, ageState = zeros(nE, 1); end
        d = zeros(nE, 1);
        if ~hasEdges, return; end
        tNow = k * Ts;
        sched = BuildAttackSchedule(tNow, scenario);
        for e = 1:nE
            idx = find(scenario.attack_edges(:, 1) == edges(e, 1) & scenario.attack_edges(:, 2) == edges(e, 2), 1);
            if ~isempty(idx) && sched.active(idx) && string(sched.effective_type(idx)) == "packet_loss"
                ageState(e) = min(ageState(e) + 1, 20);
            else
                ageState(e) = 0;
            end
            d(e) = ageState(e);
        end
    end
    function pkts = eval_packets(k, ~, edges, pkts)
        if ~hasEdges, return; end
        tNow = k * Ts;
        sched = BuildAttackSchedule(tNow, scenario);
        for e = 1:size(edges, 1)
            idx = find(scenario.attack_edges(:, 1) == edges(e, 1) & scenario.attack_edges(:, 2) == edges(e, 2), 1);
            if isempty(idx) || ~sched.active(idx), continue; end
            aType = string(sched.effective_type(idx));
            scaleD = sched.data_scale(idx);
            if aType == "slow_drift"
                tStart = scenario.attack_starts(idx);
                if isfield(scenario, 'attack_pulses') && numel(scenario.attack_pulses) >= idx && sched.pulse_index(idx) > 0
                    tStart = scenario.attack_pulses(idx).start_time(sched.pulse_index(idx));
                end
                dtDrift = max(0.0, tNow - tStart + Ts);
                pkts(e, 1) = pkts(e, 1) + scaleD * slowRate(1) * dtDrift;
                pkts(e, 2) = pkts(e, 2) + scaleD * slowRate(2) * dtDrift;
            elseif aType == "mixed" || aType == "data_bias"
                pkts(e, 1) = pkts(e, 1) + scaleD * posBiasMixed;
                pkts(e, 2) = pkts(e, 2) + scaleD * velBiasMixed;
            end
        end
    end
end

function row = eval_repo_mat(sName, mName, matPath)
S = load(matPath);
M = SummarizeCLGAExperimentMetrics(matPath, mName, NaN);
if isfield(S, 'Position'), p = S.Position; else, p = S.Postion; end
g = [S.x0(:) - p(:, 1), p(:, 1:end-1) - p(:, 2:end)];
ed = g - S.d; ev = S.Velocity - S.v0(:);
fails = 0;
if isfield(S, 'Exitflg'), fails = nnz(S.Exitflg(2:end, :) <= 0);
elseif isfield(S, 'clga_results') && isfield(S.clga_results, 'main_exitflag_hist')
    fails = nnz(S.clga_results.main_exitflag_hist(2:end, :) <= 0);
end
row = {string(sName), string(mName), max(abs(ed(:))), max(abs(ev(:))), ...
    M.Ed_RMS, M.Ev_RMS, M.DeltaU_RMS, 1e3 * M.CommonTaskLoss_Fix20, min(g(:)), fails, NaN, NaN};
end

function row = eval_raad_res(sName, mName, res)
p = res.Position(:, 2:end); x0 = res.Position(:, 1);
v = res.Velocity(:, 2:end); v0 = res.Velocity(:, 1);
d = res.config.dDes;
g = [x0 - p(:, 1), p(:, 1:end-1) - p(:, 2:end)];
ed = g - d; ev = v - v0; idx = 2:size(p, 1);
dc = diff(res.U, 1, 1); first = res.U(1, :) - res.Torque(1, :);
localV = v(idx, :) - [v0(idx), v(idx, 1:end-1)];
loss = mean((ed(idx, :) / 20).^2 + (localV / 5).^2 + 0.1 * ([first; dc] / 1000).^2, 'all', 'omitnan');
rr = @(x) sqrt(mean(x(:).^2, 'omitnan'));
isDirect = (res.topology_edges(:, 1) - res.topology_edges(:, 2)) == 1 & res.topology_edges(:, 1) >= 2;
avgW = mean(res.attention_weights_hist(:, isDirect), 'all');
dropMask = res.received_age_hist > 0;
avgWDrop = NaN;
if any(dropMask(:)), avgWDrop = mean(res.attention_weights_hist(dropMask)); end
row = {string(sName), string(mName), max(abs(ed(:))), max(abs(ev(:))), ...
    rr(ed(idx, :)), rr(ev(idx, :)), rr(dc), 1e3 * loss, min(g(:)), nnz(res.Exitflg <= 0), avgW, avgWDrop};
end

function row = eval_s2_res(sName, mName, res)
p = res.Position; x0 = res.x0; v = res.Velocity; v0 = res.v0; d = res.d;
g = [x0 - p(:, 1), p(:, 1:end-1) - p(:, 2:end)];
ed = g - d; ev = v - v0; idx = 2:size(p, 1);
dc = diff(res.U(idx, :), 1, 1); first = res.U(2, :) - res.Torque(1, :);
localV = v(idx, :) - [v0(idx), v(idx, 1:end-1)];
loss = mean((ed(idx, :) / 20).^2 + (localV / 5).^2 + 0.1 * ([first; dc] / 1000).^2, 'all', 'omitnan');
rr = @(x) sqrt(mean(x(:).^2, 'omitnan'));
row = {string(sName), string(mName), max(abs(ed(:))), max(abs(ev(:))), ...
    rr(ed(idx, :)), rr(ev(idx, :)), rr(dc), 1e3 * loss, min(g(:)), nnz(res.Exitflg(idx, :) <= 0), ...
    res.AvgW_DirectPred, res.AvgW_DroppedEdge};
end
