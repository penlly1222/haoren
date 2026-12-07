function auditTbl = RunCLGA20VehSpacedSlowDriftT30()
% RunCLGA20VehSpacedSlowDriftT30 Run all 13 synchronized 20-vehicle T=30 s
% SlowDrift_Combined simulations under the spaced two-wave attack schedule:
%   Wave 1: [2.5, 10.5) s (identical to original Wave 1)
%   Middle synchronized cruise plateau: [10.5, 17.5) s (7.0 s attack-free)
%   Wave 2: [17.5, 22.5) s (identical durations to original Wave 2, shifted +6.5 s)
%   Final stabilization plateau: [22.5, 30.0] s (7.5 s attack-free)
%
% Saves all MATs inside results_clga_v25/paper_5fig_compact_20261205/slowdrift_spaced_t30/
% without overwriting any historical archive, and verifies exact [0, 10.9] s
% causal prefix identity against original archived runs.

expDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(expDir);
addpath(projectRoot);
SetupPaths();
addpath(fullfile(projectRoot, 'Comparison', 'RAAD_2026'));

p20Dir  = fullfile(projectRoot, 'results_clga_v25', 'paper_unified_20261202_platoon20');
auxDir  = fullfile(projectRoot, 'results_clga_v25', 'paper_5fig_20261205', 'aux_data');
origDir = fullfile(projectRoot, 'results_clga_v25', 'paper_5fig_compact_20261205', 'original_dmpc_n20');
extDir  = fullfile(projectRoot, 'results_clga_v25', 'paper_5fig_compact_20261205', 'fig1_extended_tail');
outDir  = fullfile(projectRoot, 'results_clga_v25', 'paper_5fig_compact_20261205', 'slowdrift_spaced_t30');
if ~isfolder(outDir), mkdir(outDir); end

% Build / reuse identical 20-vehicle T=30 s parameter file
param18File = fullfile(p20Dir, 'PlatoonParameter_20veh_T18_Constructed.mat');
P = load(param18File);
assert(P.Num_veh == 20 && abs(P.Tim_step - 0.1) < 1e-12 && abs(P.Time_sim - 18) < 1e-12);
P.Time_sim = 30.0;
P.Num_step = 301;
param30File = fullfile(outDir, 'PlatoonParameter_20veh_T30_Spaced.mat');
save(param30File, '-struct', 'P');

% Build spaced two-wave attack_configuration (exact Wave 1 + 7.0 s gap + exact-duration Wave 2)
Sref = load(fullfile(p20Dir, 'N20_TPF_SlowDrift_Combined.mat'), 'attack_configuration');
scen = Sref.attack_configuration;
shiftWave2 = 6.5; % [11.0, 16.0) -> [17.5, 22.5)
for e = 1:numel(scen.attack_pulses)
    scen.attack_pulses(e).start_time(2) = scen.attack_pulses(e).start_time(2) + shiftWave2;
    scen.attack_pulses(e).end_time(2)   = scen.attack_pulses(e).end_time(2)   + shiftWave2;
    scen.attack_ends(e) = scen.attack_pulses(e).end_time(2);
end
save(fullfile(outDir, 'SpacedSlowDriftScenario_T30.mat'), 'scen');

D = load(fullfile(auxDir, 'ab_cd_decision.mat'), 'decision');
fs = D.decision.files; % [TPF; TPLF] x 2 scenarios x 4 groups (A, B, C, D)
topologies = ["TPF", "TPLF"];
groupNames = ["GroupA_FixedPGO", "GroupB_CLGAPGO", "GroupC_FixedDPF", "GroupD_CLGADPF"];
diagOrig = struct('allow_non20', true, 'allow_custom_horizon', true, 'allow_custom_scenario', true);

rows = {};

% Order: run Fig. 1 & Fig. 2 primary TPF runs first, then TPLF primary, then Groups A/B & RAAD
jobs = {};
% Primary TPF & TPLF (D, C, Original)
for j = 1:2
    topo = topologies(j);
    jobs(end+1, :) = {topo, "GroupD_CLGADPF",  "clga",     char(fs(j, 1, 4))}; %#ok<AGROW>
    jobs(end+1, :) = {topo, "GroupC_FixedDPF", "clga",     char(fs(j, 1, 3))}; %#ok<AGROW>
    jobs(end+1, :) = {topo, "OriginalDMPC",    "original", fullfile(origDir, sprintf('N20_%s_SlowDrift_OriginalDMPC.mat', topo))}; %#ok<AGROW>
end
% Fig. 2 No-dir.-grad. (TPF only)
jobs(end+1, :) = {"TPF", "NoDirGrad", "clga", fullfile(p20Dir, 'N20_TPF_SlowDrift_NoDirGrad.mat')};
% Table II Groups A & B (TPF & TPLF)
for j = 1:2
    topo = topologies(j);
    jobs(end+1, :) = {topo, "GroupA_FixedPGO", "clga", char(fs(j, 1, 1))}; %#ok<AGROW>
    jobs(end+1, :) = {topo, "GroupB_CLGAPGO",  "clga", char(fs(j, 1, 2))}; %#ok<AGROW>
end
% Fig. 6 RAAD-DMPC (adapted) & controlled Original DMPC (equal sqp) on TPF
jobs(end+1, :) = {"TPF", "OriginalDMPC_Equal", "raad_equal", ''};
jobs(end+1, :) = {"TPF", "RAAD_Adapted",       "raad_att",   ''};

for ji = 1:size(jobs, 1)
    topo   = jobs{ji, 1};
    mTag   = jobs{ji, 2};
    runner = jobs{ji, 3};
    refMat = jobs{ji, 4};

    runTag = sprintf('N20_%s_SlowDriftSpacedT30_%s', topo, mTag);
    matPath = fullfile(outDir, [runTag '.mat']);

    if ~isfile(matPath)
        fprintf('[%2d/%2d] Running %s ...\n', ji, size(jobs, 1), runTag);
        switch runner
            case "clga"
                Sopt = load(refMat, 'clga_options');
                SimulateCLGAPlatoonCore(topo, scen, outDir, runTag, false, ...
                    param30File, [], struct('allow_non20', true), Sopt.clga_options);
            case "original"
                if topo == "TPF"
                    SimulateTPF(scen, outDir, runTag, false, 'original', false, ...
                        param30File, [], diagOrig);
                else
                    SimulateTPLFOriginal(scen, outDir, runTag, false, ...
                        param30File, diagOrig);
                end
            case "raad_equal"
                SimulateTPFRAADAdapted(scen, outDir, runTag, param30File, ...
                    struct('mode', "equal", 'attentionWeights', [10, 4, 0.005], 'verbose', true));
            case "raad_att"
                SimulateTPFRAADAdapted(scen, outDir, runTag, param30File, ...
                    struct('mode', "attention", 'attentionWeights', [10, 4, 0.005], 'verbose', true));
        end
    else
        fprintf('[%2d/%2d] Cached  %s\n', ji, size(jobs, 1), runTag);
    end

    % Verify exact [0, 10.9] s causal prefix identity against original archived MAT
    prefixDiff = NaN;
    Snew = load(matPath);
    if isfield(Snew, 'Position'), pN = Snew.Position; else, pN = Snew.Postion; end
    if ~isempty(refMat) && isfile(refMat)
        Sold = load(refMat);
        if isfield(Sold, 'Position'), pO = Sold.Position; else, pO = Sold.Postion; end
        % Wave 2 previously started at t=11.0 s (step 111), so steps 1..110 (t=0..10.9 s) MUST be identical
        dP = max(abs(pN(1:110, :) - pO(1:110, :)), [], 'all');
        dV = max(abs(Snew.Velocity(1:110, :) - Sold.Velocity(1:110, :)), [], 'all');
        prefixDiff = max(dP, dV);
        assert(prefixDiff < 1e-10, 'CLGA:SpacedPrefixMismatch', ...
            'Prefix [0,10.9]s mismatch on %s: %g', runTag, prefixDiff);
    end

    M = SummarizeCLGAExperimentMetrics(matPath, runTag, NaN);
    g = [Snew.x0(:) - pN(:, 1), pN(:, 1:end-1) - pN(:, 2:end)];
    ed = max(abs(g - Snew.d), [], 2);
    evLoc = max(abs([Snew.v0(:), Snew.Velocity(:, 1:end-1)] - Snew.Velocity), [], 2);
    % Check middle synchronized cruise plateau [15.5, 17.5] s (steps 156..176) and final [28.0, 30.0] s
    midEd = max(ed(156:176));
    midEv = max(evLoc(156:176));
    endEd = max(ed(281:301));
    endEv = max(evLoc(281:301));
    rows(end+1, :) = {topo, mTag, prefixDiff, M.Ed_Peak, max(evLoc), M.Ed_RMS_AttackedVeh, ...
        M.Ed_RMS_HealthyVeh, M.Ev_Local_RMS, M.DeltaU_RMS, 1e3 * M.CommonTaskLoss_Fix20, ...
        midEd, midEv, endEd, endEv, M.MinSpacing_m, M.SolverFail, string(matPath)}; %#ok<AGROW>
end

auditTbl = cell2table(rows, 'VariableNames', { ...
    'Topology', 'MethodTag', 'Prefix10p9sMaxDiff', 'PeakEd_m', 'PeakEvLoc_mps', ...
    'Ed_RMS_Att', 'Ed_RMS_Hlt', 'Ev_Local_RMS', 'DeltaU_RMS', 'J_fix20_x1e3', ...
    'MidSteadyEd_15p5_17p5', 'MidSteadyEvLoc_15p5_17p5', 'EndSteadyEd_28_30', 'EndSteadyEvLoc_28_30', ...
    'MinGap_m', 'SolverFailCnt', 'MatFile'});
writetable(auditTbl, fullfile(outDir, 'SpacedSlowDrift_T30_Audit.csv'));
disp(auditTbl(:, 1:16));
end
