function tbl = RunRAADGate2EarlyDrop()
% Gate 2 verification: pure packet loss during the active leader-acceleration
% preview & ramp window t = [0.1, 2.0) s on direct-predecessor edges (3<-2, 5<-4, 8<-7, 12<-11).
% Compares Equal (Original DMPC) vs Common-Platform Assumed-Trajectory RAAD attention
% ([250,17,2], [50,5,0.05], [10,4,0.005]) and Strategy-1 CV-Balanced RAAD ([10,4,0.005]).
% Strictly isolated inside results_clga_v25/raad_2026_repro/n20_probe/.

probeDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(fileparts(fileparts(probeDir)));
addpath(projectRoot);
SetupPaths();
addpath(fullfile(projectRoot, 'Comparison', 'RAAD_2026'));

p20Dir = fullfile(projectRoot, 'results_clga_v25', 'paper_unified_20261202_platoon20');
P20 = load(fullfile(p20Dir, 'PlatoonParameter_20veh_T18_Constructed.mat'));
[x0_ref, v0_ref, a0, x0, v0] = LeaderReference(P20.Num_step, 20, P20.Tim_step);
baseCfg = RAADDefaultConfig();

% Drop direct-predecessor links during t = [0.1, 2.0) s when the ramp preview is actively propagating!
scen_early = struct( ...
    'attack_type', "packet_loss", ...
    'attack_edges', [3, 2; 5, 4; 8, 7; 12, 11], ...
    'attack_starts', [0.1; 0.1; 0.1; 0.1], ...
    'attack_ends',   [2.0; 2.0; 2.0; 2.0], ...
    'attack_type_by_edge', repmat("packet_loss", 4, 1), ...
    'half_open_attack_intervals', true);

specs = { ...
    'Original_DMPC_Equal',   "equal",     [250, 17, 2]; ...
    'RAAD_AT_250_17_2',      "attention", [250, 17, 2]; ...
    'RAAD_AT_50_5_005',      "attention", [50,  5,  0.05]; ...
    'RAAD_AT_10_4_0005',     "attention", [10,  4,  0.005]};

rows = {};
for k = 1:size(specs, 1)
    mName = specs{k, 1};
    res = sim_at_raad(P20, x0_ref, v0_ref, x0, v0, scen_early, baseCfg.channel, specs{k, 2}, specs{k, 3});
    save(fullfile(probeDir, sprintf('Gate2EarlyDrop_%s.mat', mName)), 'res', 'scen_early');
    p = res.Position; v = res.Velocity; d = 20;
    g = [x0(:) - p(:, 1), p(:, 1:end-1) - p(:, 2:end)];
    ed = g - d; ev = v - v0(:); idx = 2:size(p, 1);
    dc = diff(res.U(idx, :), 1, 1); first = res.U(2, :) - res.Torque(1, :);
    localV = v(idx, :) - [v0(idx), v(idx, 1:end-1)];
    loss = mean((ed(idx, :) / 20).^2 + (localV / 5).^2 + 0.1 * ([first; dc] / 1000).^2, 'all');
    rr = @(x) sqrt(mean(x(:).^2));
    rows(end+1, :) = {string(mName), max(abs(ed(:))), max(abs(ev(:))), rr(ed(idx, :)), rr(ev(idx, :)), ...
        rr(dc), 1e3 * loss, min(g(:)), nnz(res.Exitflg(idx, :) <= 0), res.AvgW_DirectPred, res.AvgW_DroppedEdge}; %#ok<AGROW>
end

% Also check Strategy 1 (CV-extrapolation) Equal vs Attention [10,4,0.005] on same early drop!
baseCfg.Ts = P20.Tim_step; baseCfg.Np = 20; baseCfg.dDes = 20; baseCfg.Tsim = P20.Time_sim;
baseCfg.nFollowers = 20; baseCfg.mPF = 2; baseCfg.maxDelay = 20; baseCfg.initialPositionOffset = 0;
baseCfg.g = P20.g; baseCfg.accelLimit = 6;
baseCfg.leaderProfile = @(t) deal(x0(:), v0(:), a0(:));
baseCfg.vehicle = struct('mass', P20.Mass(:).', 'tau', P20.Tao(:).', 'drag', P20.Ca(:).', ...
    'radius', P20.R(:).', 'etaDrive', P20.Eta, 'rolling', P20.f);
for modePair = {{'S1_CV_Equal', "equal", [10, 4, 0.005]}, {'S1_CV_RAAD_10_4_0005', "attention", [10, 4, 0.005]}}
    mp = modePair{1};
    c = baseCfg; c.mode = mp{2}; c.attentionWeights = mp{3};
    ageState = [];
    c.delayModel = @(k, ~, edges, ~, ~) eval_early_delay(k, edges, scen_early, P20.Tim_step);
    r1 = SimulateRAADDMPC(c);
    p = r1.Position(:, 2:end); v = r1.Velocity(:, 2:end);
    g = [r1.Position(:, 1) - p(:, 1), p(:, 1:end-1) - p(:, 2:end)];
    ed = g - 20; ev = v - r1.Velocity(:, 1); idx = 2:size(p, 1);
    dc = diff(r1.U, 1, 1); first = r1.U(1, :) - r1.Torque(1, :);
    localV = v(idx, :) - [r1.Velocity(idx, 1), v(idx, 1:end-1)];
    loss = mean((ed(idx, :) / 20).^2 + (localV / 5).^2 + 0.1 * ([first; dc] / 1000).^2, 'all');
    rr = @(x) sqrt(mean(x(:).^2));
    isD = (r1.topology_edges(:, 1) - r1.topology_edges(:, 2)) == 1 & r1.topology_edges(:, 1) >= 2;
    wDrop = mean(r1.attention_weights_hist(r1.received_age_hist > 0));
    rows(end+1, :) = {string(mp{1}), max(abs(ed(:))), max(abs(ev(:))), rr(ed(idx, :)), rr(ev(idx, :)), ...
        rr(dc), 1e3 * loss, min(g(:)), nnz(r1.Exitflg <= 0), mean(r1.attention_weights_hist(:, isD), 'all'), wDrop}; %#ok<AGROW>
end

tbl = cell2table(rows, 'VariableNames', {'Method', 'MaxAbsEd_m', 'MaxAbsEv_mps', ...
    'Ed_RMS_m', 'Ev_RMS_mps', 'DeltaU_RMS_Nm', 'J_fix20_x1e3', 'MinGap_m', 'SolverFailCnt', ...
    'AvgW_DirectPred', 'AvgW_DroppedEdge'});
writetable(tbl, fullfile(probeDir, 'RAAD_Gate2EarlyDrop_Summary.csv'));
disp(tbl);
end

function d = eval_early_delay(k, edges, scen, Ts)
tNow = k * Ts;
sched = BuildAttackSchedule(tNow, scen);
d = zeros(size(edges, 1), 1);
for e = 1:size(edges, 1)
    idx = find(scen.attack_edges(:, 1) == edges(e, 1) & scen.attack_edges(:, 2) == edges(e, 2), 1);
    if ~isempty(idx) && sched.active(idx)
        d(e) = min(round((tNow - scen.attack_starts(idx)) / Ts) + 1, 20);
    end
end
end

function res = sim_at_raad(P20, x0_ref, v0_ref, x0, v0, scenario, channelCfg, modeStr, attW)
N = P20.Num_veh; K = P20.Num_step; Ts = P20.Tim_step; Np = 20; d = 20;
g = P20.g; f = P20.f; Eta = P20.Eta;
Mass = P20.Mass(:); Rw = P20.R(:); Ca = P20.Ca(:); Tao = P20.Tao(:);
Tbound = P20.Torquebound;
Position = zeros(K, N); Velocity = zeros(K, N); Torque = zeros(K, N); U = zeros(K, N); Exitflg = NaN(K, N);
vehicles = cell(N, 1);
for veh = 1:N
    Position(1, veh) = x0(1) - veh * d; Velocity(1, veh) = 20;
    Torque(1, veh) = (Mass(veh)*g*f + Ca(veh)*Velocity(1, veh)^2) * Rw(veh) / Eta;
    vehicles{veh} = struct('mass', Mass(veh), 'tau', Tao(veh), 'drag', Ca(veh), ...
        'radius', Rw(veh), 'etaDrive', Eta, 'rolling', f, 'g', g);
end
Pa = zeros(Np+1, N); Va = zeros(Np+1, N); ua = zeros(Np, N);
Pa_next = zeros(Np+1, N); Va_next = zeros(Np+1, N);
for veh = 1:N
    ua(:, veh) = Torque(1, veh);
    Xinit = RAADVehicleRollout([Position(1, veh), Velocity(1, veh), Torque(1, veh)], ua(:, veh), vehicles{veh}, Ts);
    Pa(:, veh) = Xinit(:, 1); Va(:, veh) = Xinit(:, 2);
end
Xhold_state = cell(N, N); packet_age_state = zeros(N, N);
for veh = 2:N
    for s = max(1, veh-2):(veh-1)
        Xhold_state{veh, s} = [Pa(:, s), Va(:, s)];
    end
end
opts = optimoptions('fmincon', 'Algorithm', 'sqp', 'Display', 'off', ...
    'SpecifyObjectiveGradient', true, 'SpecifyConstraintGradient', true, ...
    'OptimalityTolerance', 1e-5, 'ConstraintTolerance', 1e-5, 'MaxIterations', 500);
Fmat = 10 * eye(2); Gmat = 5 * eye(2); Q1mat = 10 * eye(2); Rcost = 1.0;
wDirectList = []; wDroppedList = [];
for step = 2:K
    t_now = (step - 1) * Ts;
    sched = BuildAttackSchedule(t_now, scenario);
    for veh = 1:N
        vpar = vehicles{veh};
        X0 = [Position(step-1, veh), Velocity(step-1, veh), Torque(step-1, veh)];
        Xa = [Pa(:, veh), Va(:, veh)];
        Xdes = [x0_ref(step-1:step+Np-1) - veh*d, v0_ref(step-1:step+Np-1)];
        lb = Tbound(veh, 1) * ones(Np, 1); ub = Tbound(veh, 2) * ones(Np, 1); u0 = ua(:, veh);
        if veh == 1
            Q_eff = Q1mat; ref_cells = {}; w_cells = [];
            Pnp = Xdes(end, 1); Vnp = Xdes(end, 2);
        elseif veh == 2
            Xcomm1 = [Pa(:, 1) - d, Va(:, 1)];
            distVec = [abs(x0_ref(step-1) - X0(1)); abs(Pa(1, 1) - X0(1))];
            w2 = comp_att(distVec, [0; 0], channelCfg, modeStr, attW);
            if modeStr == "equal"
                Q_eff = Q1mat; ref_cells = {Xcomm1}; w_cells = 1.0;
                Pnp = 0.5 * (Xdes(end, 1) + Xcomm1(end, 1)); Vnp = 0.5 * (Xdes(end, 2) + Xcomm1(end, 2));
            else
                Q_eff = zeros(2); ref_cells = {Xdes, Xcomm1}; w_cells = 2.0 * w2;
                Pnp = w2(1)*Xdes(end, 1) + w2(2)*Xcomm1(end, 1); Vnp = w2(1)*Xdes(end, 2) + w2(2)*Xcomm1(end, 2);
            end
            wDirectList(end+1) = w2(2); %#ok<AGROW>
        else
            nbrs = [veh-1, veh-2];
            Xcomm_c = cell(1, 2); distVec = zeros(2, 1); ageVec = zeros(2, 1);
            for mm = 1:2
                s = nbrs(mm); off = (veh - s) * d;
                idx = find(scenario.attack_edges(:, 1) == veh & scenario.attack_edges(:, 2) == s, 1);
                if ~isempty(idx) && sched.active(idx)
                    Xabs = ShiftHeldPacket(Xhold_state{veh, s}, Ts);
                    ageM = packet_age_state(veh, s) + 1;
                else
                    Xabs = [Pa(:, s), Va(:, s)];
                    ageM = 0;
                end
                Xhold_state{veh, s} = Xabs; packet_age_state(veh, s) = ageM;
                Xcomm_c{mm} = [Xabs(:, 1) - off, Xabs(:, 2)];
                distVec(mm) = abs(Xabs(1, 1) - X0(1));
                ageVec(mm) = ageM;
            end
            w2 = comp_att(distVec, ageVec, channelCfg, modeStr, attW);
            wDirectList(end+1) = w2(1); %#ok<AGROW>
            for mm = 1:2, if ageVec(mm) > 0, wDroppedList(end+1) = w2(mm); end; end %#ok<AGROW>
            Q_eff = zeros(2); ref_cells = Xcomm_c; w_cells = 2.0 * w2;
            Pnp = w2(1)*Xcomm_c{1}(end, 1) + w2(2)*Xcomm_c{2}(end, 1);
            Vnp = w2(1)*Xcomm_c{1}(end, 2) + w2(2)*Xcomm_c{2}(end, 2);
        end
        Tnp = (Ca(veh)*Vnp^2 + Mass(veh)*g*f) * Rw(veh) / Eta;
        [u, Xopt, flag] = solve_z(X0, u0, lb, ub, vpar, Ts, Np, Q_eff, Xdes, Rcost, Fmat, Xa, Gmat, ref_cells, w_cells, [Pnp, Vnp, Tnp], opts);
        U(step, veh) = u(1); Exitflg(step, veh) = flag;
        Position(step, veh) = Xopt(2, 1); Velocity(step, veh) = Xopt(2, 2); Torque(step, veh) = Xopt(2, 3);
        u_shift = [u(2:end); (Ca(veh)*Xopt(end, 2)^2 + Mass(veh)*g*f)*Rw(veh)/Eta];
        ua(:, veh) = u_shift;
        Xass = RAADVehicleRollout(Xopt(2, :), u_shift, vpar, Ts);
        Pa_next(:, veh) = Xass(:, 1); Va_next(:, veh) = Xass(:, 2);
    end
    Pa = Pa_next; Va = Va_next;
end
res = struct('Position', Position, 'Velocity', Velocity, 'Torque', Torque, 'U', U, 'Exitflg', Exitflg, ...
    'AvgW_DirectPred', mean(wDirectList, 'omitnan'), 'AvgW_DroppedEdge', mean(wDroppedList, 'omitnan'));
end

function w = comp_att(distVec, ageVec, channelCfg, modeStr, attW)
if modeStr == "equal", w = ones(numel(distVec), 1) / numel(distVec); return; end
pSucc = RAADChannelSuccessProb(distVec, channelCfg);
scores = [pSucc(:), ageVec(:), distVec(:)] * (attW(:) .* [1; -1; -1]);
w = exp(scores - max(scores)); w = w / sum(w);
end

function [u, Xopt, flag] = solve_z(X0, u0, lb, ub, vpar, Ts, Np, Q, Xdes, R, F, Xa, G, ref_cells, w_cells, target, opts)
bound = max(abs([lb(1), ub(1)])); uEqFactor = vpar.radius / vpar.etaDrive;
lastZ = []; optX = []; grad = []; termJac = []; val = []; cScale = [1; 1; 100]; objScale = 1e3;
[z, ~, flag] = fmincon(@obj, max(-1, min(1, u0 / bound)), [], [], [], [], lb / bound, ub / bound, @nonl, opts);
u = z * bound; eval_all(z); Xopt = optX;
    function [y, gOut] = obj(zIn), eval_all(zIn); y = val / objScale; gOut = grad / objScale; end
    function [c, ceq, dc, dceq] = nonl(zIn), eval_all(zIn); c = []; dc = []; ceq = (optX(end, :) - target).' ./ cScale; dceq = termJac ./ cScale.'; end
    function eval_all(zIn)
        if isequal(zIn, lastZ), return; end; lastZ = zIn;
        uVec = zIn * bound; [optX, DP, DV, DT] = RAADVehicleRollout(X0, uVec, vpar, Ts);
        Xst = optX(1:Np, 1:2); vSt = optX(1:Np, 2);
        uEq = uEqFactor * (vpar.drag * vSt.^2 + vpar.mass * vpar.g * vpar.rolling);
        eff = uVec - uEq; dEq = 2 * uEqFactor * vpar.drag * vSt;
        val = R * dot(eff, eff); gState = zeros(Np, 2);
        if any(Q(:)), dQ = Xst - Xdes(1:Np, :); qT = dQ * Q; val = val + sum(qT .* dQ, 'all'); gState = gState + 2 * qT; end
        dF = Xst - Xa(1:Np, :); fT = dF * F; val = val + sum(fT .* dF, 'all'); gState = gState + 2 * fT;
        for m = 1:numel(ref_cells)
            wm = w_cells(m); if wm <= 0, continue; end
            dG = Xst - ref_cells{m}(1:Np, :); gT = dG * (wm * G); val = val + sum(gT .* dG, 'all'); gState = gState + 2 * gT;
        end
        grad = bound * (DP(1:Np, :).' * gState(:, 1) + DV(1:Np, :).' * (gState(:, 2) - 2 * R * eff .* dEq) + 2 * R * eff);
        termJac = bound * [DP(end, :).', DV(end, :).', DT(end, :).'];
    end
end
