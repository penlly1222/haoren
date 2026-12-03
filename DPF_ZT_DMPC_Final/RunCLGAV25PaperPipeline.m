function summary = RunCLGAV25PaperPipeline(run_id, skipExistingSims)
% RunCLGAV25PaperPipeline End-to-end experiment & figure pipeline for CLGA V2.5.
%
% Executes:
%   1) Unified 15-vehicle 9-method benchmark & ablation (TPF + TPLF):
%      Original DMPC, Zhang [32], Legacy DPF-ZT, Fallback-Only (c=0 + Auto-CTH),
%      DualChannel Fixed, Running-Only, No-Term-Grad, No-Dir-Grad, CLGA V2.5.
%   2) Unified 20-vehicle 7-scenario platoon evaluation (TPF + TPLF):
%      NoAttack, Fallback-Only (c=0 + Auto-CTH), Formal FDI Mixed (+ Eq. 29 V_ij),
%      PacketLoss, SlowDrift Combined, SlowDrift NoDirGrad, Occlusion+HardBrake+Disturb.
%   3) Publication figure generation (.fig + 300-DPI .png + vector .pdf) via
%      PlotCLGAV25Paper and PlotFigures("clga", ...).

projectRoot = fileparts(mfilename('fullpath'));
addpath(projectRoot, '-begin');
SetupPaths();

if nargin < 1 || isempty(run_id)
    run_id = 'paper_unified_20261202';
else
    run_id = char(run_id);
end
if nargin < 2 || isempty(skipExistingSims)
    skipExistingSims = true;
else
    skipExistingSims = logical(skipExistingSims);
end

ablId = [run_id, '_ablation15'];
p20Id = [run_id, '_platoon20'];
ablDir = fullfile(projectRoot, 'results_clga_v25', ablId);
p20Dir = fullfile(projectRoot, 'results_clga_v25', p20Id);
figDir = fullfile(projectRoot, 'results_clga_v25', run_id, 'figures');

fprintf('\n==============================================================\n');
fprintf('  CLGA V2.5 Unified Paper Pipeline (run_id = %s)\n', run_id);
fprintf('==============================================================\n');

% Step 1: 15-Vehicle 9-Method Benchmark & Ablation (TPF + TPLF)
ablSumMat = fullfile(ablDir, 'Ablation_Summary_ALL.mat');
if skipExistingSims && isfile(ablSumMat) && isfile(fullfile(ablDir, 'Ablation_Metrics_ALL.csv'))
    tmpA = load(ablSumMat, 'tbl');
    tblAblation = tmpA.tbl;
    fprintf('[PaperPipeline] Reusing summarized 15-veh table: %s\n', fullfile(ablDir, 'Ablation_Metrics_ALL.csv'));
else
    tblAblation = RunCLGAV25Ablation('ALL', ablId, skipExistingSims);
end

% Step 2: 20-Vehicle 7-Scenario Extended Platoon Suite (TPF + TPLF)
p20SumMat = fullfile(p20Dir, 'Platoon20_Summary_ALL.mat');
if skipExistingSims && isfile(p20SumMat) && isfile(fullfile(p20Dir, 'Platoon20_Metrics_ALL.csv'))
    tmpP = load(p20SumMat, 'tbl');
    tblPlatoon20 = tmpP.tbl;
    fprintf('[PaperPipeline] Reusing summarized 20-veh table: %s\n', fullfile(p20Dir, 'Platoon20_Metrics_ALL.csv'));
else
    tblPlatoon20 = RunCLGAV25Platoon20Experiments('ALL', p20Id, skipExistingSims);
end

% Step 3: Ensure S1/S2 diagnostic verification archive exists
diagDir = fullfile(projectRoot, 'results_clga_v25', 'round3_20261130', 's1_s2_branch_diag');
if ~isfile(fullfile(diagDir, 'S1_S2_Branch_Verification.csv'))
    RunCLGAV25Round2Experiments(run_id, 'DIAG');
    diagDir = fullfile(projectRoot, 'results_clga_v25', run_id, 's1_s2_branch_diag');
end

% Step 4: Generate all 7 publication-grade figures + verify PlotFigures("clga", ...)
figReport = PlotFigures("clga_paper", ablDir, p20Dir, figDir, diagDir);
overviewOut = PlotFigures("clga", { ...
    fullfile(p20Dir, 'N20_TPF_SlowDrift_NoDirGrad.mat'), ...
    fullfile(p20Dir, 'N20_TPF_SlowDrift_Combined.mat'), ...
    fullfile(p20Dir, 'N20_TPLF_SlowDrift_Combined.mat')}, ...
    figDir, 'Labels', ["TPF No-Grad Heuristic", "TPF CLGA V2.5", "TPLF CLGA V2.5"], 'Receiver', 6);

summary = struct( ...
    'run_id', string(run_id), ...
    'ablation_dir', string(ablDir), ...
    'platoon20_dir', string(p20Dir), ...
    'figure_dir', string(figDir), ...
    'ablation_table', tblAblation, ...
    'platoon20_table', tblPlatoon20, ...
    'figure_report', figReport, ...
    'clga_overview', overviewOut);
save(fullfile(projectRoot, 'results_clga_v25', run_id, 'PaperPipeline_Summary.mat'), 'summary');
fprintf('\n[PaperPipeline] Completed cleanly! Figures & summaries saved in:\n  %s\n', figDir);
end
