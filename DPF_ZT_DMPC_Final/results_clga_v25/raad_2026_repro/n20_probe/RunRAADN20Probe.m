function tbl = RunRAADN20Probe()
% 20-vehicle common-platform mechanism-faithful adaptation probe for RAAD-DMPC (Gao et al. 2026).
% Strictly read-only on all archived MATs; writes ONLY inside results_clga_v25/raad_2026_repro/n20_probe/.
probeDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(fileparts(fileparts(probeDir)));
addpath(projectRoot);
SetupPaths();
addpath(fullfile(projectRoot, 'Comparison', 'RAAD_2026'));

p20Dir = fullfile(projectRoot, 'results_clga_v25', 'paper_unified_20261202_platoon20');
origDir = fullfile(projectRoot, 'results_clga_v25', 'paper_5fig_compact_20261205', 'original_dmpc_n20');
param20File = fullfile(p20Dir, 'PlatoonParameter_20veh_T18_Constructed.mat');
P20 = load(param20File);
assert(P20.Num_veh == 20 && abs(P20.Tim_step - 0.1) < 1e-12 && abs(P20.Time_sim - 18) < 1e-12);
assert(max(abs(P20.Torquebound(:, 2) - 6 * P20.Mass(:) .* P20.R(:) / P20.Eta)) < 1e-10);

% Load archived scenarios & reference baselines (read-only)
S_no  = load(fullfile(p20Dir, 'N20_TPF_NoAttack_V25.mat'));
S_pl  = load(fullfile(p20Dir, 'N20_TPF_PacketLoss.mat'));
S_sd  = load(fullfile(p20Dir, 'N20_TPF_SlowDrift_Combined.mat'));
S_fdi = load(fullfile(p20Dir, 'N20_TPF_Formal_FDI_Mixed.mat'));

% Run Original DMPC on N20 TPF PacketLoss (only 1 lightweight run, saved inside probeDir)
origPlMat = fullfile(probeDir, 'N20_TPF_PacketLoss_OriginalDMPC.mat');
if ~isfile(origPlMat)
    fprintf('Running Original DMPC on N20 TPF PacketLoss for Gate 2 comparison...\n');
    SimulateTPF(S_pl.attack_configuration, probeDir, 'N20_TPF_PacketLoss_OriginalDMPC', ...
        false, 'original', false, param20File, [], struct('allow_non20', true));
end
origNoMat = fullfile(probeDir, 'N20_TPF_NoAttack_OriginalDMPC.mat');
if ~isfile(origNoMat)
    fprintf('Running Original DMPC on N20 TPF NoAttack for Gate 1 comparison...\n');
    SimulateTPF(struct('attack_type', "none"), probeDir, 'N20_TPF_NoAttack_OriginalDMPC', ...
        false, 'original', false, param20File, [], struct('allow_non20', true));
end

% Common 20-vehicle leader trajectory from repo's LeaderReference
[~, ~, a0, x0, v0] = LeaderReference(P20.Num_step, 20, P20.Tim_step);
leaderFun = @(t) deal_leader(x0, v0, a0);

% Base 20-vehicle RAAD config using exact archived vehicle parameters
baseCfg = RAADDefaultConfig();
baseCfg.Ts = P20.Tim_step;
baseCfg.Np = 20;
baseCfg.dDes = 20;
baseCfg.Tsim = P20.Time_sim;
baseCfg.nFollowers = 20;
baseCfg.mPF = 2; % Native TPF (2-PF)
baseCfg.maxDelay = 20;
baseCfg.initialPositionOffset = 0; % Exact zero initial error matching repo 20-veh benchmark
baseCfg.g = P20.g;
baseCfg.accelLimit = 6;
baseCfg.leaderProfile = leaderFun;
baseCfg.vehicle = struct( ...
    'mass', P20.Mass(:).', ...
    'tau', P20.Tao(:).', ...
    'drag', P20.Ca(:).', ...
    'radius', P20.R(:).', ...
    'etaDrive', P20.Eta, ...
    'rolling', P20.f);

% Two RAAD variants to test transparently:
% (1) RAAD_Literal: exact printed (250, 17, 2) + locked Q=diag(1e5, 1e8), R=1e-4, F=diag(10, 10)
% (2) RAAD_Adapted: mechanism-faithful scaled attention (50, 5, 0.05) keeping both TPF links active at tau=0
%                   while shifting smoothly on delay tau>=1, with same locked Q/R/F
variants = { ...
    'RAAD_Literal_250_17_2', [250, 17, 2],   struct('Q', diag([1e5 1e8]), 'R', 1e-4, 'F', diag([10 10])); ...
    'RAAD_Adapted_50_5_005', [50,  5,  0.05], struct('Q', diag([1e5 1e8]), 'R', 1e-4, 'F', diag([10 10])); ...
    'RAAD_Adapted_MidQ',     [50,  5,  0.05], struct('Q', diag([1e4 1e6]), 'R', 1e-4, 'F', diag([10 10]))};

scenarios = { ...
    'NoAttack',           S_no.attack_configuration,  fullfile(p20Dir, 'N20_TPF_NoAttack_V25.mat'), origNoMat; ...
    'PacketLoss',         S_pl.attack_configuration,  fullfile(p20Dir, 'N20_TPF_PacketLoss.mat'),   origPlMat; ...
    'SlowDrift_Combined', S_sd.attack_configuration,  fullfile(p20Dir, 'N20_TPF_SlowDrift_Combined.mat'), fullfile(origDir, 'N20_TPF_SlowDrift_OriginalDMPC.mat'); ...
    'Formal_FDI_Mixed',   S_fdi.attack_configuration, fullfile(p20Dir, 'N20_TPF_Formal_FDI_Mixed.mat'), ''};

rows = {};
for si = 1:size(scenarios, 1)
    sName = scenarios{si, 1};
    scen = scenarios{si, 2};
    clgaPath = scenarios{si, 3};
    origPath = scenarios{si, 4};

    % Reference CLGA row
    rows(end+1, :) = eval_repo_mat(sName, 'CLGA-ZT-DMPC', clgaPath); %#ok<AGROW>
    if ~isempty(origPath) && isfile(origPath)
        rows(end+1, :) = eval_repo_mat(sName, 'Original_DMPC', origPath); %#ok<AGROW>
    end

    % Run RAAD variants
    for vi = 1:size(variants, 1)
        vName = variants{vi, 1};
        % Skip slow/FDI for MidQ if just probing Gate1/2? Run all 4 - each 20-veh 18s run takes ~6 s!
        cfg = baseCfg;
        cfg.attentionWeights = variants{vi, 2};
        cfg.weights = variants{vi, 3};
        [dHook, pHook] = build_attack_hooks(scen, P20.Tim_step);
        cfg.delayModel = dHook;
        cfg.packetHook = pHook;

        fprintf('Running %-18s | %-22s ...\n', sName, vName);
        res = SimulateRAADDMPC(cfg);
        save(fullfile(probeDir, sprintf('N20_TPF_%s_%s.mat', sName, vName)), 'res', 'scen');
        rows(end+1, :) = eval_raad_res(sName, vName, res, scen); %#ok<AGROW>
    end
end

tbl = cell2table(rows, 'VariableNames', {'Scenario', 'Method', 'MaxAbsEd_m', 'MaxAbsEv_mps', ...
    'Ed_RMS_m', 'Ev_RMS_mps', 'DeltaU_RMS_Nm', 'J_fix20_x1e3', 'MinGap_m', 'SolverFailCnt', 'AvgW_DirectPred'});
writetable(tbl, fullfile(probeDir, 'RAAD_N20_Probe_Summary.csv'));
disp(tbl);
end

function [p, v, a] = deal_leader(x0, v0, a0)
p = x0(:); v = v0(:); a = a0(:);
end

function [delayFun, packetFun] = build_attack_hooks(scenario, Ts)
% Exact step-aligned attack & packet-loss hook matching SimulateCLGAPlatoonCore & ApplyOriginalAttack.
ageState = [];
hasEdges = isstruct(scenario) && isfield(scenario, 'attack_edges') && ~isempty(scenario.attack_edges);
slowRate = [0.35, 0.25];
posBiasMixed = 5.0;
velBiasMixed = 3.0;

delayFun = @eval_delay;
packetFun = @eval_packets;

    function d = eval_delay(k, ~, edges, ~, ~)
        nE = size(edges, 1);
        if isempty(ageState) || numel(ageState) ~= nE
            ageState = zeros(nE, 1);
        end
        d = zeros(nE, 1);
        if ~hasEdges, return; end
        tNow = k * Ts; % matches step = k+1 -> (step-1)*Ts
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
ed = g - S.d;
ev = S.Velocity - S.v0(:);
fails = 0;
if isfield(S, 'Exitflg'), fails = nnz(S.Exitflg(2:end, :) <= 0);
elseif isfield(S, 'clga_results') && isfield(S.clga_results, 'main_exitflag_hist')
    fails = nnz(S.clga_results.main_exitflag_hist(2:end, :) <= 0);
end
row = {string(sName), string(mName), max(abs(ed(:))), max(abs(ev(:))), ...
    M.Ed_RMS, M.Ev_RMS, M.DeltaU_RMS, 1e3 * M.CommonTaskLoss_Fix20, min(g(:)), fails, NaN};
end

function row = eval_raad_res(sName, mName, res, ~)
p = res.Position(:, 2:end);
x0 = res.Position(:, 1);
v = res.Velocity(:, 2:end);
v0 = res.Velocity(:, 1);
d = res.config.dDes;
g = [x0 - p(:, 1), p(:, 1:end-1) - p(:, 2:end)];
ed = g - d;
ev = v - v0;
idx = 2:size(p, 1);
Ufull = [res.Torque(1, :); res.U]; % row 1 = initial torque, rows 2..181 = applied control
dc = diff(res.U, 1, 1);
first = res.U(1, :) - res.Torque(1, :);
localV = v(idx, :) - [v0(idx), v(idx, 1:end-1)];
fixedGap = g(idx, :) - d;
loss = mean((fixedGap / 20).^2 + (localV / 5).^2 + 0.1 * ([first; dc] / 1000).^2, 'all', 'omitnan');
rr = @(x) sqrt(mean(x(:).^2, 'omitnan'));
% Average attention weight on direct predecessor (receiver - sender == 1) for vehicles 2..20
isDirect = (res.topology_edges(:, 1) - res.topology_edges(:, 2)) == 1 & res.topology_edges(:, 1) >= 2;
avgW = mean(res.attention_weights_hist(:, isDirect), 'all');
row = {string(sName), string(mName), max(abs(ed(:))), max(abs(ev(:))), ...
    rr(ed(idx, :)), rr(ev(idx, :)), rr(dc), 1e3 * loss, min(g(:)), nnz(res.Exitflg <= 0), avgW};
end
