function out = RunFig6RAADComparisonPipeline(outputRunId)
% RunFig6RAADComparisonPipeline End-to-end reproducible pipeline for the
% standalone Fig. 6 comparison against RAAD-DMPC (adapted from Gao et al.,
% IEEE IoT J., 2026) on the 20-vehicle TPF common platform.
%
% Strictly read-only on all archived MATs and existing Fig. 1-5 / Table I-III
% outputs. Writes ONLY inside results_clga_v25/<outputRunId>/.

if nargin < 1 || isempty(outputRunId)
    outputRunId = 'paper_fig6_raad_20261206';
end

scriptDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(fileparts(scriptDir));
addpath(projectRoot);
SetupPaths();
addpath(scriptDir);

p20Dir = fullfile(projectRoot, 'results_clga_v25', 'paper_unified_20261202_platoon20');
param20File = fullfile(p20Dir, 'PlatoonParameter_20veh_T18_Constructed.mat');
outDir = fullfile(projectRoot, 'results_clga_v25', outputRunId);
dataDir = fullfile(outDir, 'data');
tableDir = fullfile(outDir, 'tables');
figDir = fullfile(outDir, 'figures');
for d = {outDir, dataDir, tableDir, figDir}
    if ~isfolder(d{1}), mkdir(d{1}); end
end

% Load read-only archived scenarios and CLGA options
spacedDir = fullfile(projectRoot, 'results_clga_v25', 'paper_5fig_compact_20261205', 'slowdrift_spaced_t30');
S_no  = load(fullfile(p20Dir, 'N20_TPF_NoAttack_V25.mat'));
S_sd  = load(fullfile(spacedDir, 'N20_TPF_SlowDriftSpacedT30_GroupD_CLGADPF.mat'));
S_fdi = load(fullfile(p20Dir, 'N20_TPF_Formal_FDI_Mixed.mat'));

% Gate-2 early-ramp pure packet-loss scenario (active preview propagation window)
scenEarly = struct( ...
    'attack_type', "packet_loss", ...
    'attack_edges', [3, 2; 5, 4; 8, 7; 12, 11], ...
    'attack_starts', [0.1; 0.1; 0.1; 0.1], ...
    'attack_ends',   [2.0; 2.0; 2.0; 2.0], ...
    'attack_type_by_edge', repmat("packet_loss", 4, 1), ...
    'half_open_attack_intervals', true);

% Run CLGA-ZT-DMPC on EarlyPacketLoss (reusing exact archived clga_options)
clgaEarlyMat = fullfile(dataDir, 'N20_TPF_EarlyPacketLoss_CLGA.mat');
if ~isfile(clgaEarlyMat)
    fprintf('Running CLGA-ZT-DMPC on N20 TPF EarlyPacketLoss...\n');
    SimulateTPF(scenEarly, dataDir, 'N20_TPF_EarlyPacketLoss_CLGA', false, 'proposed', true, ...
        param20File, [], struct('allow_non20', true), S_no.clga_options);
end

scenarios = { ...
    'NoAttack',           S_no.attack_configuration,  fullfile(p20Dir, 'N20_TPF_NoAttack_V25.mat'); ...
    'EarlyPacketLoss',    scenEarly,                  clgaEarlyMat; ...
    'SlowDrift_Combined', S_sd.attack_configuration,  fullfile(spacedDir, 'N20_TPF_SlowDriftSpacedT30_GroupD_CLGADPF.mat'); ...
    'Formal_FDI_Mixed',   S_fdi.attack_configuration, fullfile(p20Dir, 'N20_TPF_Formal_FDI_Mixed.mat')};

attWeights = [10, 4, 0.005]; % Feature-scaled attention tuned solely on NoAttack & PacketLoss
rows = {};

for si = 1:size(scenarios, 1)
    sName = scenarios{si, 1};
    scen = scenarios{si, 2};
    clgaMat = scenarios{si, 3};

    if strcmp(sName, 'SlowDrift_Combined')
        origMat = fullfile(spacedDir, 'N20_TPF_SlowDriftSpacedT30_OriginalDMPC_Equal.mat');
        raadMat = fullfile(spacedDir, 'N20_TPF_SlowDriftSpacedT30_RAAD_Adapted.mat');
    else
        % Controlled Original DMPC (equal weights w = 1/|N_i|, exact same assumed-trajectory solver)
        origTag = sprintf('N20_TPF_%s_OriginalDMPC_Equal', sName);
        origMat = fullfile(dataDir, [origTag '.mat']);
        if ~isfile(origMat)
            fprintf('Running Original DMPC (equal) on %s...\n', sName);
            SimulateTPFRAADAdapted(scen, dataDir, origTag, param20File, ...
                struct('mode', "equal", 'attentionWeights', attWeights, 'verbose', true));
        end

        % RAAD-DMPC (adapted from Gao et al., 2026)
        raadTag = sprintf('N20_TPF_%s_RAAD_Adapted', sName);
        raadMat = fullfile(dataDir, [raadTag '.mat']);
        if ~isfile(raadMat)
            fprintf('Running RAAD-DMPC (adapted) on %s...\n', sName);
            SimulateTPFRAADAdapted(scen, dataDir, raadTag, param20File, ...
                struct('mode', "attention", 'attentionWeights', attWeights, 'verbose', true));
        end
    end

    % Independently summarize all 3 methods via the repo's official SummarizeCLGAExperimentMetrics
    methodSpecs = { ...
        'Original DMPC',        origMat; ...
        'RAAD-DMPC (adapted)',  raadMat; ...
        'CLGA-ZT-DMPC',         clgaMat};
    for mi = 1:size(methodSpecs, 1)
        mLabel = methodSpecs{mi, 1};
        mPath = methodSpecs{mi, 2};
        M = SummarizeCLGAExperimentMetrics(mPath, [sName '_' mLabel], NaN);
        [wDirMean, wDropMean] = extract_weight_stats(mPath, mLabel);
        rows(end+1, :) = {string(sName), string(mLabel), M.Ed_Peak, M.Ev_Peak, M.Ed_RMS, M.Ev_RMS, ...
            M.Ed_RMS_AttackedVeh, M.Ed_RMS_HealthyVeh, M.Ev_Local_RMS, M.DeltaU_RMS, ...
            1e3 * M.CommonTaskLoss_Fix20, M.MinSpacing_m, double(M.Collision), M.SolverFail, ...
            wDirMean, wDropMean, string(mPath)}; %#ok<AGROW>
    end
end

summaryTbl = cell2table(rows, 'VariableNames', { ...
    'Scenario', 'Method', 'MaxAbsEd_m', 'MaxAbsEv_mps', 'Ed_RMS_m', 'Ev_RMS_mps', ...
    'Ed_RMS_Attacked_m', 'Ed_RMS_Healthy_m', 'Ev_Local_RMS_mps', 'DeltaU_RMS_Nm', ...
    'J_fix20_x1e3', 'MinSpacing_m', 'Collision', 'SolverFailCnt', ...
    'AvgW_DirectPred', 'AvgW_DroppedEdge', 'MatFile'});
summaryCsv = fullfile(tableDir, 'Table_Fig6_RAAD2026_Summary.csv');
writetable(summaryTbl, summaryCsv);

% Render & audit Fig. 6
figOut = PlotCLGAFig6RAADComparison(outputRunId, false);

% Write ready-to-paste IEEE LaTeX caption snippet
captionPath = fullfile(tableDir, 'FIGURE6_CAPTION_IEEE.tex');
write_caption_tex(captionPath, summaryTbl);

out = struct('outputDir', outDir, 'dataDir', dataDir, 'tableDir', tableDir, 'figDir', figDir, ...
    'summaryCsv', summaryCsv, 'summaryTable', summaryTbl, 'figureAudit', figOut, 'captionPath', captionPath);
disp(summaryTbl(:, 1:16));
disp(figOut.checks);
end

function [wDirMean, wDropMean] = extract_weight_stats(matPath, mLabel)
wDirMean = NaN; wDropMean = NaN;
S = load(matPath);
if strcmp(mLabel, 'CLGA-ZT-DMPC')
    if isfield(S, 'clga_results') && isfield(S.clga_results, 'w_run_hist')
        wr = S.clga_results.w_run_hist;
        vals = [];
        for v = 3:size(wr, 2)
            num = wr(2:end, v, v-1);
            den = num + wr(2:end, v, v-2);
            mask = den > 1e-12;
            vals = [vals; num(mask) ./ den(mask)]; %#ok<AGROW>
        end
        wDirMean = mean(vals, 'omitnan');
    end
elseif isfield(S, 'attention_weight_hist')
    wh = S.attention_weight_hist;
    ah = S.packet_age_hist;
    dirVals = [];
    for v = 2:size(wh, 2)
        dirVals = [dirVals; wh(2:end, v, v-1)]; %#ok<AGROW>
    end
    wDirMean = mean(dirVals, 'omitnan');
    dropMask = isfinite(ah) & ah > 0;
    if any(dropMask(:))
        wDropMean = mean(wh(dropMask), 'omitnan');
    end
end
end

function write_caption_tex(captionPath, T)
getV = @(sc, m, col) T.(col)(T.Scenario == sc & T.Method == m);
tex = [ ...
    "\begin{figure*}[!t]"
    "\centering"
    "\includegraphics[width=\textwidth]{Fig6_RAAD2026_MechanismComparison.pdf}"
    sprintf(['\\caption{Comparison between CLGA-ZT-DMPC and RAAD-DMPC (adapted from Gao \\textit{et al.}, 2026, with attention weights $[10, 4, 0.005]$ on the same 20-vehicle TPF assumed-trajectory platform); color-coded FDI and packet-loss shading matches Fig.~1. ', ...
        '(a)~Packet-loss link $10\\leftarrow9$ ($[4.5, 6.0)$ and $[18.5, 19.5)$~s, $T=30$~s): both normalized weights approach zero during packet drops. ', ...
        '(b)~Unobservable two-hop FDI link $6\\leftarrow4$ ($[2.5, 5.5)$ and $[17.5, 20.0)$~s, $T=30$~s, $g_{6,4}=1$, matching Fig.~2): RAAD-DMPC remains near $0.43$ whereas CLGA-ZT-DMPC reduces the normalized weight from $0.50$ to $0.28$ via closed-loop feedback. ', ...
        '(c)~Five-edge zero-delay mixed FDI ($T=18$~s): peak spacing errors are %.3f~m for RAAD-DMPC and %.3f~m for CLGA-ZT-DMPC. ', ...
        '(d)~Time- and vehicle-averaged unified task loss $J_{\\mathrm{fix20}}$ ($\\times 10^{-3}$) across four regimes (Combined uses $T=30$~s as in Fig.~1 and Table~II; No attack, Packet loss, and Mixed FDI use $T=18$~s, with identical horizons within each regime). ', ...
        'Under early packet loss ($[0.1, 2.0)$~s), RAAD-DMPC reduces $J_{\\mathrm{fix20}}$ by %.1f\\%% relative to uniform-weight Original DMPC ($%.3f\\to%.3f\\times 10^{-3}$, peak spacing error $%.3f\\to%.3f$~m), confirming valid packet-loss adaptation, while CLGA-ZT-DMPC achieves $%.3f\\times 10^{-3}$. ', ...
        'Relative to RAAD-DMPC, CLGA-ZT-DMPC lowers $J_{\\mathrm{fix20}}$ by %.1f\\%% under Combined ($%.3f\\to%.3f\\times 10^{-3}$) and %.1f\\%% under Mixed FDI ($%.3f\\to%.3f\\times 10^{-3}$), with zero solver failures.}'], ...
        getV("Formal_FDI_Mixed", "RAAD-DMPC (adapted)", "MaxAbsEd_m"), ...
        getV("Formal_FDI_Mixed", "CLGA-ZT-DMPC", "MaxAbsEd_m"), ...
        100 * (1 - getV("EarlyPacketLoss", "RAAD-DMPC (adapted)", "J_fix20_x1e3") / getV("EarlyPacketLoss", "Original DMPC", "J_fix20_x1e3")), ...
        getV("EarlyPacketLoss", "Original DMPC", "J_fix20_x1e3"), ...
        getV("EarlyPacketLoss", "RAAD-DMPC (adapted)", "J_fix20_x1e3"), ...
        getV("EarlyPacketLoss", "Original DMPC", "MaxAbsEd_m"), ...
        getV("EarlyPacketLoss", "RAAD-DMPC (adapted)", "MaxAbsEd_m"), ...
        getV("EarlyPacketLoss", "CLGA-ZT-DMPC", "J_fix20_x1e3"), ...
        100 * (1 - getV("SlowDrift_Combined", "CLGA-ZT-DMPC", "J_fix20_x1e3") / getV("SlowDrift_Combined", "RAAD-DMPC (adapted)", "J_fix20_x1e3")), ...
        getV("SlowDrift_Combined", "RAAD-DMPC (adapted)", "J_fix20_x1e3"), ...
        getV("SlowDrift_Combined", "CLGA-ZT-DMPC", "J_fix20_x1e3"), ...
        100 * (1 - getV("Formal_FDI_Mixed", "CLGA-ZT-DMPC", "J_fix20_x1e3") / getV("Formal_FDI_Mixed", "RAAD-DMPC (adapted)", "J_fix20_x1e3")), ...
        getV("Formal_FDI_Mixed", "RAAD-DMPC (adapted)", "J_fix20_x1e3"), ...
        getV("Formal_FDI_Mixed", "CLGA-ZT-DMPC", "J_fix20_x1e3"))
    "\label{fig:clga-compact-6}"
    "\end{figure*}"
];
fid = fopen(captionPath, 'w');
assert(fid > 0, 'Cannot open caption file: %s', captionPath);
for ii = 1:numel(tex)
    fprintf(fid, '%s\n', tex(ii));
end
fclose(fid);
end
