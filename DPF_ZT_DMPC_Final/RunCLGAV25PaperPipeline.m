function summary = RunCLGAV25PaperPipeline(run_id, skipExistingSims, outputDir)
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
% Pass outputDir to write figures and summary separately from the source run.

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
if nargin < 3 || isempty(outputDir)
    outputDir = fullfile(projectRoot, 'results_clga_v25', run_id);
end
figDir = fullfile(outputDir, 'figures');

fprintf('\n==============================================================\n');
fprintf('  CLGA V2.5 Unified Paper Pipeline (run_id = %s)\n', run_id);
fprintf('==============================================================\n');

% Rebuild a missing or incomplete suite. Archived file paths may refer to another machine.
ablSumMat = fullfile(ablDir, 'Ablation_Summary_ALL.mat');
tblAblation = table();
if skipExistingSims
    tblAblation = load_complete_suite(ablDir, ablSumMat, 'Ablation_Metrics_ALL.csv', 18);
end
if isempty(tblAblation)
    tblAblation = RunCLGAV25Ablation('ALL', ablId, skipExistingSims);
end

p20SumMat = fullfile(p20Dir, 'Platoon20_Summary_ALL.mat');
tblPlatoon20 = table();
if skipExistingSims
    tblPlatoon20 = load_complete_suite(p20Dir, p20SumMat, 'Platoon20_Metrics_ALL.csv', 14);
end
if isempty(tblPlatoon20)
    tblPlatoon20 = RunCLGAV25Platoon20Experiments('ALL', p20Id, skipExistingSims);
end

diagDir = fullfile(projectRoot, 'results_clga_v25', 'round3_20261130', 's1_s2_branch_diag');
diagFiles = {'S1_S2_Branch_Verification.csv', 'S1_TPF.mat', 'S2_TPF.mat'};
if ~all(isfile(fullfile(diagDir, diagFiles)))
    diagId = [run_id, '_paper_diagnostics'];
    diagDir = fullfile(projectRoot, 'results_clga_v25', diagId, 's1_s2_branch_diag');
    if ~all(isfile(fullfile(diagDir, diagFiles)))
        RunCLGAV25Round2Experiments(diagId, 'PAPER_DIAG');
    end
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
save(fullfile(outputDir, 'PaperPipeline_Summary.mat'), 'summary');
fprintf('\n[PaperPipeline] Completed cleanly! Figures & summaries saved in:\n  %s\n', figDir);
end


function tbl = load_complete_suite(runDir, summaryFile, csvName, expectedCount)
tbl = table();
if ~isfile(summaryFile) || ~isfile(fullfile(runDir, csvName))
    return
end
S = load(summaryFile, 'tbl');
if ~isfield(S, 'tbl') || ~ismember('Label', S.tbl.Properties.VariableNames) || height(S.tbl) ~= expectedCount
    return
end
labels = string(S.tbl.Label);
files = fullfile(runDir, labels + ".mat");
if numel(unique(labels)) == expectedCount && all(isfile(files))
    metrics = readtable(fullfile(runDir, csvName), 'TextType', 'string');
    if ismember('Label', metrics.Properties.VariableNames) && isequal(string(metrics.Label), labels)
        tbl = metrics;
        tbl.MatFile = files;
    end
end
end
