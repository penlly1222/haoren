function audit = VerifyPackages123()
% VerifyPackages123 Independent read-only audit of Packages 1, 2, and 3
% directly against source code, raw .mat files, and saved .fig objects.

projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(projectRoot, '-begin');
SetupPaths();

outDir = fileparts(mfilename('fullpath'));
resRoot = fullfile(projectRoot, 'results_clga_v25');
paperDir = fullfile(resRoot, 'paper_unified_20261202');
ablDir = fullfile(resRoot, 'paper_unified_20261202_ablation15');
p20Dir = fullfile(resRoot, 'paper_unified_20261202_platoon20');
figDir = fullfile(paperDir, 'figures');
pkg2Dir = fullfile(resRoot, 'package2_20261204');
pkg3Dir = fullfile(resRoot, 'package3_20261204');
diagDir = fullfile(resRoot, 'round3_20261130', 's1_s2_branch_diag');
r10CrashMat = fullfile(resRoot, 'round10_final_20261202', 'r10_fallback_checks', 'N20_TPF_R10_H0_FINAL.mat');

audit = struct();
fprintf('=================================================================\n');
fprintf('  INDEPENDENT RAW-MAT / FIG / SOURCE AUDIT (Packages 1 -> 2 -> 3)\n');
fprintf('=================================================================\n');

%% =========================================================================
%  PACKAGE 1.1: Formal Preset Normalization
% =========================================================================
fprintf('\n--- [1.1] Formal Preset Normalization ---\n');
[oChar, ovChar] = CLGADefaultOptions('paper_formal', [], 'TPF', 15);
[oStr,  ovStr]  = CLGADefaultOptions("paper_formal", [], "TPF", 15);
sameCharStr = isequaln(oChar, oStr) && isequaln(ovChar, ovStr);
hasReqFields = isfield(oStr, 'Qfb') && isfield(oStr, 'W_T') && ...
    isfield(oStr, 'enableUpdate') && oStr.enableUpdate && ...
    isfield(oStr, 'authorizationUpdateRule') && oStr.authorizationUpdateRule == "kkt_gradient" && ...
    isfield(oStr, 'provenance') && isfield(oStr.provenance, 'preset') && oStr.provenance.preset == "paper_formal";
ovNoTopoLeak = ~isfield(ovStr, 'trustedLeaderVehicles') && ~isfield(ovStr, 'Qfb');

typoErrIds = strings(1, 2);
typos = {'paper_fromal', "paper_formal_bad"};
for ti = 1:2
    try
        CLGADefaultOptions(typos{ti});
        typoErrIds(ti) = "NO_ERROR";
    catch ME
        typoErrIds(ti) = string(ME.identifier);
    end
end
typoOk = all(typoErrIds == "CLGA:UnknownPreset");

[~, baseV25] = CLGADefaultOptions("paper_formal");
oTpf15  = CLGADefaultOptions(baseV25, [], "TPF", 15);
oTplf15 = CLGADefaultOptions(baseV25, [], "TPLF", 15);
oTpf20  = CLGADefaultOptions(baseV25, [], "TPF", 20);
oTplf20 = CLGADefaultOptions(baseV25, [], "TPLF", 20);
topoNormOk = isequal(oTpf15.trustedLeaderVehicles, [1, 2]) && ...
    isequal(oTplf15.trustedLeaderVehicles, 1:15) && ...
    isequal(oTpf20.trustedLeaderVehicles, [1, 2]) && ...
    isequal(oTplf20.trustedLeaderVehicles, 1:20);

fprintf('sameCharStr=%d, hasReqFields=%d, ovNoTopoLeak=%d, typoOk=%d (%s), topoNormOk=%d\n', ...
    sameCharStr, hasReqFields, ovNoTopoLeak, typoOk, strjoin(typoErrIds, ', '), topoNormOk);
audit.p1_1 = struct('pass', sameCharStr && hasReqFields && ovNoTopoLeak && typoOk && topoNormOk, ...
    'sameCharStr', sameCharStr, 'hasReqFields', hasReqFields, 'ovNoTopoLeak', ovNoTopoLeak, ...
    'typoOk', typoOk, 'topoNormOk', topoNormOk, 'numNormFields', numel(fieldnames(oStr)), ...
    'numOverrideFields', numel(fieldnames(ovStr)));

%% =========================================================================
%  PACKAGE 1.2: Fig 5 and Fig 7 openfig Raw Data Check
% =========================================================================
fprintf('\n--- [1.2] Fig 5 and Fig 7 Raw .fig Extraction ---\n');
SCrash = load(r10CrashMat);
PCrash = get_pos(SCrash);
gapsCrash = [SCrash.x0(:) - PCrash(:, 1), PCrash(:, 1:end-1) - PCrash(:, 2:end)];
rawCrashSeries = min(gapsCrash, [], 2);

fig5Path = fullfile(figDir, 'Fig5_SafetyFilter_And_Envelope.fig');
f5 = openfig(fig5Path, 'invisible');
cObj5 = onCleanup(@() close_if_valid(f5));
lines5 = findall(f5, 'Type', 'line');
crashLineDiffs = [];
crashLineCount = 0;
crashLineMin = NaN;
for li = 1:numel(lines5)
    yd = double(lines5(li).YData(:));
    if numel(yd) == numel(rawCrashSeries) && min(yd) < -10
        crashLineCount = crashLineCount + 1;
        crashLineDiffs(end+1) = max(abs(yd - rawCrashSeries)); %#ok<AGROW>
        crashLineMin = min(yd);
    end
end
close_if_valid(f5);
clear cObj5;
fig5CrashMaxDiff = max(crashLineDiffs);
fprintf('Fig5(b) crash lines matched=%d, len=%d, rawMin=%.6f, figMin=%.6f, MaxAbsDiff=%.3e\n', ...
    crashLineCount, numel(rawCrashSeries), min(rawCrashSeries), crashLineMin, fig5CrashMaxDiff);

% Fig 7(a)(b)(d): bars (2x18) + text labels in frame + 6 measured P95 points
tblAblCsv = readtable(fullfile(ablDir, 'Ablation_Metrics_ALL.csv'), 'TextType', 'string');
tblP20Csv = readtable(fullfile(p20Dir, 'Platoon20_Metrics_ALL.csv'), 'TextType', 'string');

ablKeys = ["Original_DMPC", "Zhang_2025", "Legacy_DPF", "Fallback_Only", ...
    "DualChannel_Fixed", "RunningOnly_Update", "DualChannel_NoTermGrad", ...
    "DualChannel_NoDirGrad", "DualChannel_Update"];
rawAblEd = zeros(2, numel(ablKeys));
rawAblDu = zeros(2, numel(ablKeys));
ablMaxDiffEdVsCsv = 0;
ablMaxDiffDuVsCsv = 0;
ablMaxDiffLossVsCsv = 0;
ablFirstMismatch = "";
for r = 1:height(tblAblCsv)
    lbl = tblAblCsv.Label(r);
    matPath = fullfile(ablDir, lbl + ".mat");
    S = load(matPath);
    M = SummarizeCLGAExperimentMetrics(matPath, lbl, NaN);
    P = get_pos(S); U = S.U;
    cIdx = 2:size(P, 1);
    gaps = [S.x0(:) - P(:, 1), P(:, 1:end-1) - P(:, 2:end)];
    se = gaps - S.d;
    edRaw = sqrt(mean(se(cIdx, :).^2, 'all', 'omitnan'));
    duRaw = sqrt(mean(diff(U(cIdx, :), 1, 1).^2, 'all', 'omitnan'));
    dEd = max(abs(edRaw - tblAblCsv.Ed_RMS(r)), abs(M.Ed_RMS - tblAblCsv.Ed_RMS(r)));
    dDu = max(abs(duRaw - tblAblCsv.DeltaU_RMS(r)), abs(M.DeltaU_RMS - tblAblCsv.DeltaU_RMS(r)));
    dLoss = abs(M.CommonTaskLoss_Fix20 - tblAblCsv.CommonTaskLoss_Fix20(r));
    if dEd > ablMaxDiffEdVsCsv, ablMaxDiffEdVsCsv = dEd; end
    if dDu > ablMaxDiffDuVsCsv, ablMaxDiffDuVsCsv = dDu; end
    if dLoss > ablMaxDiffLossVsCsv, ablMaxDiffLossVsCsv = dLoss; end
    if max([dEd, dDu, dLoss]) > 1e-11 && ablFirstMismatch == ""
        ablFirstMismatch = sprintf('Ablation row %d (%s): dEd=%.3e, dDu=%.3e, dLoss=%.3e', r, lbl, dEd, dDu, dLoss);
    end
    topoIdx = 1 + double(tblAblCsv.Topology(r) == "TPLF");
    for ki = 1:numel(ablKeys)
        if endsWith(lbl, "_" + ablKeys(ki))
            rawAblEd(topoIdx, ki) = edRaw;
            rawAblDu(topoIdx, ki) = duRaw;
        end
    end
end

fig7Path = fullfile(figDir, 'Fig7_Ablation15_Platoon20_Timing.fig');
f7 = openfig(fig7Path, 'invisible');
cObj7 = onCleanup(@() close_if_valid(f7));
axes7 = findall(f7, 'Type', 'axes');

axEd = []; axDu = []; axTim = [];
for ai = 1:numel(axes7)
    tStr = string(axes7(ai).Title.String);
    if contains(tStr, "(a)")
        axEd = axes7(ai);
    elseif contains(tStr, "(b)")
        axDu = axes7(ai);
    elseif contains(tStr, "(d)")
        axTim = axes7(ai);
    end
end

[edBarDiff, edBarCount, edTxtInFrame, edTxtCount] = check_bar_axis(axEd, rawAblEd);
[duBarDiff, duBarCount, duTxtInFrame, duTxtCount] = check_bar_axis(axDu, rawAblDu);

p95Labels = ["N20_TPF_NoAttack_V25", "N20_TPF_Formal_FDI_Mixed", ...
    "N20_TPF_SlowDrift_Combined", "N20_TPLF_SlowDrift_Combined", ...
    "N20_TPLF_Occlusion_Brake_Disturb", "N20_TPF_Occlusion_Brake_Disturb"];
rawP95 = zeros(1, numel(p95Labels));
for pi = 1:numel(p95Labels)
    S = load(fullfile(p20Dir, p95Labels(pi) + ".mat"));
    cIdx = 2:size(get_pos(S), 1);
    tMat = S.clga_results.per_veh_step_time_hist(cIdx, :) * 1000.0;
    vSorted = sort(tMat(isfinite(tMat)));
    idx95 = max(1, min(numel(vSorted), ceil(0.95 * numel(vSorted))));
    M_p95 = SummarizeCLGAExperimentMetrics(fullfile(p20Dir, p95Labels(pi) + ".mat"), p95Labels(pi), NaN);
    rawP95(pi) = M_p95.VehStep_P95_ms;
end

lines7d = findall(axTim, 'Type', 'line');
figP95 = [];
for li = 1:numel(lines7d)
    if (string(lines7d(li).DisplayName) == "Measured step P95" || string(lines7d(li).Marker) == "diamond") && numel(lines7d(li).YData) == 6
        figP95 = double(lines7d(li).YData(:))';
        break;
    end
end
close_if_valid(f7);
clear cObj7;
p95MaxDiff = max(abs(figP95 - rawP95));
fprintf('Fig7(a) bars=%d, MaxAbsDiff=%.3e, labelsInFrame=%d/%d\n', edBarCount, edBarDiff, edTxtInFrame, edTxtCount);
fprintf('Fig7(b) bars=%d, MaxAbsDiff=%.3e, labelsInFrame=%d/%d\n', duBarCount, duBarDiff, duTxtInFrame, duTxtCount);
fprintf('Fig7(d) P95 pts=%d, MaxAbsDiff=%.3e (raw=[%s])\n', numel(figP95), p95MaxDiff, ...
    strjoin(compose('%.4f', rawP95), ', '));

audit.p1_2 = struct('fig5CrashCount', numel(rawCrashSeries), 'fig5CrashLines', crashLineCount, ...
    'fig5CrashMaxDiff', fig5CrashMaxDiff, 'fig5RawMin', min(rawCrashSeries), ...
    'fig7aBarCount', edBarCount, 'fig7aMaxDiff', edBarDiff, 'fig7aTxtInFrame', edTxtInFrame, 'fig7aTxtCount', edTxtCount, ...
    'fig7bBarCount', duBarCount, 'fig7bMaxDiff', duBarDiff, 'fig7bTxtInFrame', duTxtInFrame, 'fig7bTxtCount', duTxtCount, ...
    'fig7dP95Count', numel(figP95), 'fig7dP95MaxDiff', p95MaxDiff);

%% =========================================================================
%  PACKAGE 1.3: Master Directory Sync (18 Ablation, 14 Platoon20, 18 TauQ, 8x3 Figs)
% =========================================================================
fprintf('\n--- [1.3] Master Directory Sync & Raw-MAT Recomputation ---\n');
p20MaxDiff = 0;
p20FirstMismatch = "";
p20CheckCols = ["Ed_RMS", "Ev_RMS", "DeltaU_RMS", "MinSpacing_m", "CommonTaskLoss_Fix20", ...
    "VehStep_P95_ms", "Collision", "SolverFail", "FallbackCnt", ...
    "Ed_RMS_AttackedVeh", "Ed_RMS_HealthyVeh", "Ev_Local_RMS"];
for r = 1:height(tblP20Csv)
    lbl = tblP20Csv.Label(r);
    M = SummarizeCLGAExperimentMetrics(fullfile(p20Dir, lbl + ".mat"), lbl, NaN);
    for ci = 1:numel(p20CheckCols)
        cn = p20CheckCols(ci);
        vCsv = tblP20Csv.(cn)(r);
        vRaw = M.(cn);
        if isnan(vCsv) && isnan(vRaw)
            continue;
        end
        d = abs(vCsv - vRaw);
        if d > p20MaxDiff
            p20MaxDiff = d;
        end
        if d > 1e-10 && p20FirstMismatch == ""
            p20FirstMismatch = sprintf('Platoon20 row %d (%s) col %s: csv=%.12g raw=%.12g diff=%.3e', r, lbl, cn, vCsv, vRaw, d);
        end
    end
end

tblTauQ = readtable(fullfile(paperDir, 'TauQ_Sensitivity_Comparison.csv'), 'TextType', 'string');
tauQOrigCnt = sum(contains(tblTauQ.MatFile, 'paper_unified_20261202_ablation15'));
tauQNewCnt  = sum(contains(tblTauQ.MatFile, 'paper_plot_audit_20261204_tau'));
tauQMaxDiff = 0;
tauQFirstMismatch = "";
tauQNewMaxDriftZero = 0;
tauQNewZeroFail = true;
tauQCols = ["TauQ", "ValidGradWinEdgeCount", "DeadzoneWinEdgeCount", "DeadzoneWinEdgeRate", ...
    "Grad_MaxAbsQ", "Grad_P95AbsQ", "Grad_MaxAbsQSoft", "UpdatedWinCnt", ...
    "FreezeCnt_DisturbTauPred", "FreezeCnt_BranchSwitch", "Ed_RMS", "Ev_RMS", "DeltaU_RMS", ...
    "CommonTaskLoss_Fix20", "Collision", "SolverFail", "FallbackCnt"];
for r = 1:height(tblTauQ)
    matPath = tblTauQ.MatFile(r);
    S = load(matPath);
    M = SummarizeCLGAExperimentMetrics(matPath, tblTauQ.Label(r), NaN);
    cInit = S.clga_options.initialAuthorization;
    cIdx = 2:size(get_pos(S), 1);
    cVals = S.clga_results.c_hist(cIdx, :, :);
    driftRaw = max(abs(cVals(isfinite(cVals)) - cInit));
    dDrift = abs(driftRaw - tblTauQ.MaxAbsAuthDrift(r));
    if dDrift > tauQMaxDiff, tauQMaxDiff = dDrift; end
    if dDrift > 1e-10 && tauQFirstMismatch == ""
        tauQFirstMismatch = sprintf('TauQ row %d (%s) MaxAbsAuthDrift: csv=%.12g raw=%.12g', r, tblTauQ.Label(r), tblTauQ.MaxAbsAuthDrift(r), driftRaw);
    end
    for ci = 1:numel(tauQCols)
        cn = tauQCols(ci);
        vCsv = tblTauQ.(cn)(r);
        vRaw = M.(cn);
        d = abs(vCsv - vRaw);
        if d > tauQMaxDiff, tauQMaxDiff = d; end
        if d > 1e-10 && tauQFirstMismatch == ""
            tauQFirstMismatch = sprintf('TauQ row %d (%s) col %s: csv=%.12g raw=%.12g', r, tblTauQ.Label(r), cn, vCsv, vRaw);
        end
    end
    if contains(matPath, 'paper_plot_audit_20261204_tau')
        if M.Collision ~= 0 || M.SolverFail ~= 0 || M.FallbackCnt ~= 0
            tauQNewZeroFail = false;
        end
        if tblTauQ.TauQ(r) == 0 && ~contains(tblTauQ.Label(r), 'DualChannel_Update')
            tauQNewMaxDriftZero = max(tauQNewMaxDriftZero, driftRaw);
        end
    end
end
nFig = numel(dir(fullfile(figDir, '*.fig')));
nPdf = numel(dir(fullfile(figDir, '*.pdf')));
nPng = numel(dir(fullfile(figDir, '*.png')));
fprintf('Ablation=%d (maxDiff=%.3e), Platoon20=%d (maxDiff=%.3e), TauQ=%d (%d orig + %d new, maxDiff=%.3e, zeroFail=%d, tau0MaxDrift=%.3e), Figs=%d/%d/%d\n', ...
    height(tblAblCsv), max([ablMaxDiffEdVsCsv, ablMaxDiffDuVsCsv, ablMaxDiffLossVsCsv]), ...
    height(tblP20Csv), p20MaxDiff, height(tblTauQ), tauQOrigCnt, tauQNewCnt, tauQMaxDiff, ...
    tauQNewZeroFail, tauQNewMaxDriftZero, nFig, nPdf, nPng);
if ablFirstMismatch ~= "", fprintf('  Abl mismatch: %s\n', ablFirstMismatch); end
if p20FirstMismatch ~= "", fprintf('  P20 mismatch: %s\n', p20FirstMismatch); end
if tauQFirstMismatch ~= "", fprintf('  TauQ mismatch: %s\n', tauQFirstMismatch); end

audit.p1_3 = struct('ablRows', height(tblAblCsv), 'ablMaxDiff', max([ablMaxDiffEdVsCsv, ablMaxDiffDuVsCsv, ablMaxDiffLossVsCsv]), ...
    'p20Rows', height(tblP20Csv), 'p20MaxDiff', p20MaxDiff, ...
    'tauQRows', height(tblTauQ), 'tauQOrig', tauQOrigCnt, 'tauQNew', tauQNewCnt, 'tauQMaxDiff', tauQMaxDiff, ...
    'tauQNewZeroFail', tauQNewZeroFail, 'tauQNewMaxDriftZero', tauQNewMaxDriftZero, ...
    'nFig', nFig, 'nPdf', nPdf, 'nPng', nPng);

%% =========================================================================
%  PACKAGE 2.1: S1/S2 Analytical Layer-1 KKT & Closed-Loop FD Verification
% =========================================================================
fprintf('\n--- [2.1] S1/S2 Analytical Layer-1 KKT & Closed-Loop FD ---\n');
tblProjStepsCsv = readtable(fullfile(pkg2Dir, 'S1_S2_Analytical_ProjectionSteps.csv'), 'TextType', 'string');
tblClFdCsv      = readtable(fullfile(pkg2Dir, 'S1_S2_Analytical_ClosedLoopFD.csv'), 'TextType', 'string');
tblRefineCsv    = readtable(fullfile(pkg2Dir, 'S1_TPLF_Edge31_FD_Refinement.csv'), 'TextType', 'string');

diagSpecs = { ...
    'S1', 'TPF',  fullfile(diagDir, 'S1_TPF.mat'); ...
    'S1', 'TPLF', fullfile(diagDir, 'S1_TPLF.mat'); ...
    'S2', 'TPF',  fullfile(diagDir, 'S2_TPF.mat'); ...
    'S2', 'TPLF', fullfile(diagDir, 'S2_TPLF.mat')};

projRowsMeasured = 0;
clFdMaxDiff = 0;
clFdFirstMismatch = "";
clFdPass1e4Count = 0;
clFdTotal1e4Count = 0;
projStepMaxDiff = 0;
projStepFirstMismatch = "";
acceptedStepCount = 0;
fallbackStepCount = 0;
maxAcceptedDirRelErr = 0;

for di = 1:size(diagSpecs, 1)
    cName = string(diagSpecs{di, 1});
    tName = string(diagSpecs{di, 2});
    mFile = diagSpecs{di, 3};
    S = load(mFile);
    winRec = S.clga_results.window_records{3}{1};
    optsStrict = S.clga_options;
    optsStrict.terminalDiffMode = "strict_forward_consistent";
    optsAnal = S.clga_options;
    optsAnal.terminalDiffMode = "analytical_layer1_kkt";

    epsGrid = [1e-3, 1e-4, 1e-5];
    repStrict = ReplayCLGAWindow(winRec.snapshot, winRec.exogTape, winRec.cBefore, optsStrict, ...
        struct('computeFD', true, 'fdEpsList', epsGrid, 'applyUpdate', false));
    repAnal = ReplayCLGAWindow(winRec.snapshot, winRec.exogTape, winRec.cBefore, optsAnal, ...
        struct('computeFD', false, 'applyUpdate', false));

    nH = numel(repAnal.nominalBranch.stepRecs);
    acceptedThisCase = 0;
    for h = 1:nH
        stA = repAnal.nominalBranch.stepRecs{h};
        dfA = repAnal.nominalBranch.diffRecs{h};
        dfS = repStrict.nominalBranch.diffRecs{h};
        stepIdx = winRec.exogTape(h).step;
        if stA.proj.projectionActive
            projRowsMeasured = projRowsMeasured + 1;
            stStatus = string(stA.proj.layer1KktStatus);
            if stStatus == "accepted"
                acceptedStepCount = acceptedStepCount + 1;
                acceptedThisCase = acceptedThisCase + 1;
            else
                fallbackStepCount = fallbackStepCount + 1;
            end
            % Directional rel err between analytical DyStar and strict DyStar (2 x nIn)
            nE = size(dfA.DyStar, 2);
            stepRel = 0;
            for ei = 1:nE
                vA = dfA.DyStar(:, ei);
                vS = dfS.DyStar(:, ei);
                if all(isfinite(vA)) && all(isfinite(vS))
                    stepRel = max(stepRel, norm(vA - vS) / max(norm(vS), 1e-12));
                end
            end
            if stStatus == "accepted"
                maxAcceptedDirRelErr = max(maxAcceptedDirRelErr, stepRel);
            end
            rowIdx = find(tblProjStepsCsv.Case == cName & tblProjStepsCsv.Topology == tName & ...
                tblProjStepsCsv.Step == stepIdx, 1);
            if isempty(rowIdx)
                if projStepFirstMismatch == ""
                    projStepFirstMismatch = sprintf('Missing proj step row: %s %s step %d', cName, tName, stepIdx);
                end
            else
                if tblProjStepsCsv.AnalyticalStatus(rowIdx) ~= stStatus && projStepFirstMismatch == ""
                    projStepFirstMismatch = sprintf('Status mismatch %s %s step %d: csv=%s raw=%s', ...
                        cName, tName, stepIdx, tblProjStepsCsv.AnalyticalStatus(rowIdx), stStatus);
                end
                dRel = abs(stepRel - tblProjStepsCsv.MaxDirectionalRelErr(rowIdx));
                if dRel > projStepMaxDiff, projStepMaxDiff = dRel; end
                if dRel > 1e-8 && projStepFirstMismatch == ""
                    projStepFirstMismatch = sprintf('RelErr mismatch %s %s step %d: csv=%.3e raw=%.3e', ...
                        cName, tName, stepIdx, tblProjStepsCsv.MaxDirectionalRelErr(rowIdx), stepRel);
                end
            end
        end
    end

    edgeKeys = winRec.snapshot.edgeKeys;
    for mi = 1:size(edgeKeys, 1)
        edgeStr = sprintf('[%d %d]', edgeKeys(mi, 1), edgeKeys(mi, 2));
        qStrict = repStrict.q_KKT(mi);
        qAnal   = repAnal.q_KKT(mi);
        pe = repStrict.fdReport.perEdge(mi);
        for ei = 1:numel(epsGrid)
            epsVal = epsGrid(ei);
            rowIdx = find(tblClFdCsv.Case == cName & tblClFdCsv.Topology == tName & ...
                tblClFdCsv.Edge == edgeStr & abs(tblClFdCsv.Eps - epsVal) < 1e-12, 1);
            fdVal = pe.qFD(ei);
            if isfinite(fdVal)
                relAnal = abs(qAnal - fdVal) / max(1e-12, max(abs(qAnal), abs(fdVal)));
            else
                relAnal = NaN;
            end
            if abs(epsVal - 1e-4) < 1e-12
                clFdTotal1e4Count = clFdTotal1e4Count + 1;
                if isfinite(relAnal) && relAnal <= 1e-4
                    clFdPass1e4Count = clFdPass1e4Count + 1;
                end
            end
            if isempty(rowIdx)
                if clFdFirstMismatch == ""
                    clFdFirstMismatch = sprintf('Missing CLFD row: %s %s %s eps=%.1e', cName, tName, edgeStr, epsVal);
                end
            else
                dQ1 = abs(qStrict - tblClFdCsv.StrictKKT(rowIdx));
                dQ2 = abs(qAnal - tblClFdCsv.AnalyticalKKT(rowIdx));
                dFD = 0; dRel = 0;
                if isfinite(fdVal) || isfinite(tblClFdCsv.ClosedLoopFD(rowIdx))
                    dFD = abs(fdVal - tblClFdCsv.ClosedLoopFD(rowIdx));
                end
                if isfinite(relAnal) || isfinite(tblClFdCsv.AnalyticalRelErrVsFD(rowIdx))
                    dRel = abs(relAnal - tblClFdCsv.AnalyticalRelErrVsFD(rowIdx));
                end
                dAll = max([dQ1, dQ2, dFD, dRel]);
                if dAll > clFdMaxDiff, clFdMaxDiff = dAll; end
                if dAll > 1e-8 && clFdFirstMismatch == ""
                    clFdFirstMismatch = sprintf('CLFD mismatch %s %s %s eps=%.1e: dQ1=%.2e dQ2=%.2e dFD=%.2e dRel=%.2e', ...
                        cName, tName, edgeStr, epsVal, dQ1, dQ2, dFD, dRel);
                end
                if tblClFdCsv.AcceptedProjectionSteps(rowIdx) ~= acceptedThisCase && clFdFirstMismatch == ""
                    clFdFirstMismatch = sprintf('AcceptedCount mismatch %s %s: csv=%d raw=%d', ...
                        cName, tName, tblClFdCsv.AcceptedProjectionSteps(rowIdx), acceptedThisCase);
                end
            end
        end
    end
end

% Check S1/TPLF (3,1) refinement scan
SS1Tplf = load(fullfile(diagDir, 'S1_TPLF.mat'));
winS1Tplf = SS1Tplf.clga_results.window_records{3}{1};
optsRef = SS1Tplf.clga_options;
optsRef.terminalDiffMode = "analytical_layer1_kkt";
refEpsList = tblRefineCsv.Eps(:)';
repRef = ReplayCLGAWindow(winS1Tplf.snapshot, winS1Tplf.exogTape, winS1Tplf.cBefore, optsRef, ...
    struct('computeFD', true, 'fdEpsList', refEpsList, 'applyUpdate', false));
mEdge31 = find(winS1Tplf.snapshot.edgeKeys(:, 2) == 1, 1);
peRef = repRef.fdReport.perEdge(mEdge31);
refineMaxDiff = 0;
refineFirstMismatch = "";
refine78125Err = NaN;
for ri = 1:numel(refEpsList)
    qKkt = repRef.q_KKT(mEdge31);
    qFd  = peRef.qFD(ri);
    relE = peRef.relErr(ri);
    if abs(refEpsList(ri) - 7.8125e-5) < 1e-12
        refine78125Err = relE;
    end
    dK = abs(qKkt - tblRefineCsv.KKT(ri));
    dF = 0; dR = 0;
    if isfinite(qFd) || isfinite(tblRefineCsv.ClosedLoopFD(ri))
        dF = abs(qFd - tblRefineCsv.ClosedLoopFD(ri));
        dR = abs(relE - tblRefineCsv.RelativeError(ri));
    end
    dRow = max([dK, dF, dR]);
    if dRow > refineMaxDiff, refineMaxDiff = dRow; end
    if dRow > 1e-8 && refineFirstMismatch == ""
        refineFirstMismatch = sprintf('Refine eps=%.6g mismatch: dK=%.2e dF=%.2e dR=%.2e', refEpsList(ri), dK, dF, dR);
    end
end

fprintf('ProjSteps: %d active (%d accepted, %d fallback), maxAcceptedRelErr=%.3e, MaxDiffVsCsv=%.3e\n', ...
    projRowsMeasured, acceptedStepCount, fallbackStepCount, maxAcceptedDirRelErr, projStepMaxDiff);
fprintf('ClosedLoopFD @1e-4: %d/%d <= 1e-4, MaxDiffVsCsv=%.3e\n', clFdPass1e4Count, clFdTotal1e4Count, clFdMaxDiff);
fprintf('S1/TPLF (3<-1) Refine @7.8125e-5: relErr=%.3e, MaxDiffVsCsv=%.3e\n', refine78125Err, refineMaxDiff);
if projStepFirstMismatch ~= "", fprintf('  ProjStep mismatch: %s\n', projStepFirstMismatch); end
if clFdFirstMismatch ~= "", fprintf('  CLFD mismatch: %s\n', clFdFirstMismatch); end
if refineFirstMismatch ~= "", fprintf('  Refine mismatch: %s\n', refineFirstMismatch); end

audit.p2_1 = struct('activeProjSteps', projRowsMeasured, 'accepted', acceptedStepCount, ...
    'fallback', fallbackStepCount, 'maxAcceptedDirRelErr', maxAcceptedDirRelErr, ...
    'projStepMaxDiff', projStepMaxDiff, 'clFdPass1e4', clFdPass1e4Count, 'clFdTotal1e4', clFdTotal1e4Count, ...
    'clFdMaxDiff', clFdMaxDiff, 'refine78125Err', refine78125Err, 'refineMaxDiff', refineMaxDiff);

%% =========================================================================
%  PACKAGE 2.2: Four Hard-Braking Stress Variants & 12 Fixed-State Snapshots
% =========================================================================
fprintf('\n--- [2.2] Four Hard-Braking Stress Variants & 12 Snapshots ---\n');
tblStressCsv = readtable(fullfile(pkg2Dir, 'Stress_Variant_Comparison.csv'), 'TextType', 'string');
SBase = load(fullfile(p20Dir, 'N20_TPF_Occlusion_Brake_Disturb.mat'));
basePos = get_pos(SBase);
baseAppTarget = SBase.applied_terminal_target_hist;

stressMaxDiff = 0;
stressFirstMismatch = "";
stressCols = ["VehStep_P95_ms", "ProjectedStep_KKT_Mean_ms", "MinSpacing_m", ...
    "GradEdgeValidRate", "GradEdgeValidCount", "GradEdgeEvaluatedCount", ...
    "ProjCnt", "ProjLayer1KktAcceptedCount", "GradChainBreakWindows", ...
    "Collision", "SolverFail", "FallbackCnt"];
for r = 1:height(tblStressCsv)
    vName = tblStressCsv.Variant(r);
    mFile = tblStressCsv.MatFile(r);
    S = load(mFile);
    M = SummarizeCLGAExperimentMetrics(mFile, vName, NaN);
    P = get_pos(S);
    cIdx = 2:size(P, 1);
    tMat = S.clga_results.per_veh_step_time_hist(cIdx, :) * 1000.0;
    p95Raw = prctile(tMat(:), 95);
    gaps = [S.x0(:) - P(:, 1), P(:, 1:end-1) - P(:, 2:end)];
    minSpRaw = min(gaps, [], 'all');
    posTrajDelta = max(abs(P - basePos), [], 'all');
    targetPosDelta = max(abs(S.applied_terminal_target_hist(cIdx, :, 1) - baseAppTarget(cIdx, :, 1)), [], 'all', 'omitnan');
    targetVelDelta = max(abs(S.applied_terminal_target_hist(cIdx, :, 2) - baseAppTarget(cIdx, :, 2)), [], 'all', 'omitnan');

    distSteps = find(abs(S.clga_options.plantDisturbAccel) > 0);
    if isempty(distSteps), distSteps = 60:80; end
    edges = S.topology_edges;
    edgeMask = false(size(S.clga_results.edge_grad_valid_hist));
    for ei = 1:size(edges, 1)
        edgeMask(distSteps, edges(ei, 1), edges(ei, 2)) = true;
    end
    stressValidEdges = sum(S.clga_results.edge_grad_valid_hist(edgeMask));
    stressTotalEdges = sum(edgeMask, 'all');

    accMeanMs = NaN;
    if isfield(S.clga_results, 'proj_layer1_kkt_status_hist')
        accMask = S.clga_results.proj_layer1_kkt_status_hist(cIdx, :) == "accepted";
        if any(accMask, 'all')
            accTimes = S.clga_results.proj_layer1_sensitivity_time_hist(cIdx, :);
            accMeanMs = mean(accTimes(accMask)) * 1000.0;
        end
    end

    for ci = 1:numel(stressCols)
        cn = stressCols(ci);
        vCsv = tblStressCsv.(cn)(r);
        vRaw = M.(cn);
        if isnan(vCsv) && isnan(vRaw), continue; end
        d = abs(vCsv - vRaw);
        if d > stressMaxDiff, stressMaxDiff = d; end
        if d > 1e-8 && stressFirstMismatch == ""
            stressFirstMismatch = sprintf('Stress %s col %s: csv=%.12g raw=%.12g', vName, cn, vCsv, vRaw);
        end
    end
    dExtra = max([ ...
        abs(p95Raw - tblStressCsv.VehStep_P95_ms(r)), ...
        abs(minSpRaw - tblStressCsv.MinSpacing_m(r)), ...
        abs(posTrajDelta - tblStressCsv.MaxPositionTrajectoryDelta_m(r)), ...
        abs(targetPosDelta - tblStressCsv.MaxPositionTargetDelta_m(r)), ...
        abs(targetVelDelta - tblStressCsv.MaxVelocityTargetDelta_mps(r)), ...
        abs(stressValidEdges - tblStressCsv.StressGradientValidEdges(r)), ...
        abs(stressTotalEdges - tblStressCsv.StressGradientEdgeSamples(r))]);
    if isfinite(accMeanMs) && isfinite(tblStressCsv.AcceptedLayer1SensitivityMean_ms(r))
        dExtra = max(dExtra, abs(accMeanMs - tblStressCsv.AcceptedLayer1SensitivityMean_ms(r)));
    end
    if dExtra > stressMaxDiff, stressMaxDiff = dExtra; end
    if dExtra > 1e-8 && stressFirstMismatch == ""
        stressFirstMismatch = sprintf('Stress %s extra diff=%.3e (tPos=%.6f vs %.6f, tVel=%.6f vs %.6f, traj=%.6f vs %.6f)', ...
            vName, dExtra, targetPosDelta, tblStressCsv.MaxPositionTargetDelta_m(r), ...
            targetVelDelta, tblStressCsv.MaxVelocityTargetDelta_mps(r), ...
            posTrajDelta, tblStressCsv.MaxPositionTrajectoryDelta_m(r));
    end
    fprintf('  %-28s | Src=%-18s | P95=%.4f ms | MinGap=%.4f m | Grad=%d/%d (%.2f%%) | Acc=%g/%d (%.4f ms) | Dist=%d/%d | PosD=%.4f | TgtPosD=%.4f\n', ...
        vName, tblStressCsv.TimingSource(r), p95Raw, minSpRaw, M.GradEdgeValidCount, M.GradEdgeEvaluatedCount, ...
        100*M.GradEdgeValidRate, M.ProjLayer1KktAcceptedCount, M.ProjCnt, accMeanMs, ...
        stressValidEdges, stressTotalEdges, posTrajDelta, targetPosDelta);
end
if stressFirstMismatch ~= "", fprintf('  Stress mismatch: %s\n', stressFirstMismatch); end

% Independent re-evaluation of ALL 12 Fixed-State Projection Snapshots
tblSnapCsv = readtable(fullfile(pkg2Dir, 'Stress_Projection_Snapshots.csv'), 'TextType', 'string');
snapMaxDeltaDiff = 0;
snapStatusMatch = 0;
snapWitnessAllValid = true;
snapFirstMismatch = "";
optsSnapFull = SBase.clga_options;
optsSnapFull.terminalDiffMode = "analytical_layer1_kkt";
optsSnapFull.projectionLayer1EarlyStop = false;
optsSnapFull.projectionWarmStartWitness = false;
optsSnapEarly = optsSnapFull;
optsSnapEarly.projectionLayer1EarlyStop = true;

for si = 1:height(tblSnapCsv)
    stStep = tblSnapCsv.Step(si);
    stVeh  = tblSnapCsv.Vehicle(si);
    snapRef = SBase.clga_results.window_records{stVeh}{1}.snapshot;
    X0 = [basePos(stStep - 1, stVeh), SBase.Velocity(stStep - 1, stVeh), SBase.Torque(stStep - 1, stVeh)];
    yIn = squeeze(SBase.clga_results.term_y_in_hist(stStep, stVeh, :))';
    if stStep >= 3 && all(isfinite(SBase.clga_results.Ustar_hist(stStep - 1, stVeh, :)))
        uPrev = squeeze(SBase.clga_results.Ustar_hist(stStep - 1, stVeh, :));
        Uref = [uPrev(2:end); uPrev(end)];
    else
        Uref = repmat(SBase.Torque(stStep - 1, stVeh), SBase.Np, 1);
    end
    pFull  = ProjectCLGATerminal(X0, yIn, snapRef.Vehicle_Type, SBase.Np, SBase.Ts, snapRef.lb, snapRef.ub, Uref, optsSnapFull);
    pEarly = ProjectCLGATerminal(X0, yIn, snapRef.Vehicle_Type, SBase.Np, SBase.Ts, snapRef.lb, snapRef.ub, Uref, optsSnapEarly);
    compDelta = max(abs(pFull.yStar_T - pEarly.yStar_T));
    dDelta = abs(compDelta - tblSnapCsv.MaxTargetComponentDelta(si));
    if dDelta > snapMaxDeltaDiff, snapMaxDeltaDiff = dDelta; end
    wOk = pFull.witnessFeasible && pEarly.witnessFeasible;
    if ~wOk, snapWitnessAllValid = false; end
    stMatch = (string(pFull.layer1KktStatus) == tblSnapCsv.KKTStatusFull(si)) && ...
        (string(pEarly.layer1KktStatus) == tblSnapCsv.KKTStatusEarly(si)) && ...
        (pFull.layer1StartsEvaluated == tblSnapCsv.StartsFull(si)) && ...
        (pEarly.layer1StartsEvaluated == tblSnapCsv.StartsEarly(si));
    if stMatch
        snapStatusMatch = snapStatusMatch + 1;
    elseif snapFirstMismatch == ""
        snapFirstMismatch = sprintf('Snap row %d (step=%d, veh=%d): status=(%s,%s) vs (%s,%s), starts=(%d,%d), delta=%.6g vs %.6g', ...
            si, stStep, stVeh, string(pFull.layer1KktStatus), string(pEarly.layer1KktStatus), ...
            tblSnapCsv.KKTStatusFull(si), tblSnapCsv.KKTStatusEarly(si), ...
            pFull.layer1StartsEvaluated, pEarly.layer1StartsEvaluated, compDelta, tblSnapCsv.MaxTargetComponentDelta(si));
    end
end
fprintf('Snapshots: %d/%d exact status+starts match, allWitnessValid=%d, MaxTargetComponentDelta diff=%.3e\n', ...
    snapStatusMatch, height(tblSnapCsv), snapWitnessAllValid, snapMaxDeltaDiff);
if snapFirstMismatch ~= "", fprintf('  Snap mismatch: %s\n', snapFirstMismatch); end

audit.p2_2 = struct('stressMaxDiff', stressMaxDiff, 'snapMatch', snapStatusMatch, ...
    'snapTotal', height(tblSnapCsv), 'snapWitnessAllValid', snapWitnessAllValid, ...
    'snapMaxDeltaDiff', snapMaxDeltaDiff);

%% =========================================================================
%  PACKAGE 2.3: Chain-Break Truncation (684) + Next-Step Reopen + 0/777 + Replay
% =========================================================================
fprintf('\n--- [2.3] Chain-Break Truncation, 0/777 Disturbance, & Replay ---\n');
tblCbCsv = readtable(fullfile(pkg2Dir, 'Stress_ChainBreak_Windows.csv'), 'TextType', 'string');
SReset = load(fullfile(pkg2Dir, 'analytical_warm_early_reset', 'N20_TPF_Occlusion_Brake_Disturb.mat'));
numStepReset = size(get_pos(SReset), 1);

cbRows = [];
cbHasNextCount = 0;
cbReopenImmediateCount = 0;
cbSampleWinMeta = {};
for veh = 1:numel(SReset.clga_results.window_records)
    wList = SReset.clga_results.window_records{veh};
    for wi = 1:numel(wList)
        w = wList{wi};
        if string(w.closeReason) == "grad_chain_broken_truncated"
            nextStart = NaN;
            if wi < numel(wList)
                nextStart = wList{wi + 1}.startStep;
            end
            if w.endStep < numStepReset
                cbHasNextCount = cbHasNextCount + 1;
                if isfinite(nextStart) && nextStart == w.endStep + 1
                    cbReopenImmediateCount = cbReopenImmediateCount + 1;
                end
            end
            updEdges = sum(w.updatedEdgeMask);
            valEdges = sum(w.edgeGradValid);
            cbRows(end+1, :) = [veh, w.startStep, w.endStep, nextStart, updEdges, valEdges]; %#ok<AGROW>
            if numel(cbSampleWinMeta) < 6 && (w.endStep > w.startStep || numel(cbSampleWinMeta) < 3)
                cbSampleWinMeta{end+1} = struct('veh', veh, 'wi', wi, 'win', w); %#ok<AGROW>
            end
        end
    end
end

cbCsvMat = [tblCbCsv.Vehicle, tblCbCsv.StartStep, tblCbCsv.EndStep, tblCbCsv.NextStartStep, ...
    tblCbCsv.UpdatedEdges, tblCbCsv.ValidEdges];
cbCountMatch = isequal(size(cbRows), size(cbCsvMat));
cbMaxDiff = Inf;
cbFirstMismatch = "";
if cbCountMatch
    diffMat = abs(cbRows - cbCsvMat);
    diffMat(isnan(cbRows) & isnan(cbCsvMat)) = 0;
    cbMaxDiff = max(diffMat, [], 'all');
    if cbMaxDiff > 0
        [ri, ci] = find(diffMat > 0, 1);
        cbFirstMismatch = sprintf('ChainBreak row %d col %d: raw=%g csv=%g', ri, ci, cbRows(ri, ci), cbCsvMat(ri, ci));
    end
end

replayCbChecked = 0;
replayCbMaxDiff = 0;
replayCbFirstMismatch = "";
for si = 1:numel(cbSampleWinMeta)
    meta = cbSampleWinMeta{si};
    w = meta.win;
    rep = ReplayCLGAWindow(w.snapshot, w.exogTape, w.cBefore, SReset.clga_options, ...
        struct('computeFD', false, 'applyUpdate', true));
    dC = max(abs(rep.cAfter - w.cAfter));
    dV = max(abs(double(rep.edgeGradValid) - double(w.edgeGradValid)));
    dAll = max(dC, dV);
    replayCbChecked = replayCbChecked + 1;
    if dAll > replayCbMaxDiff, replayCbMaxDiff = dAll; end
    if dAll > 1e-12 && replayCbFirstMismatch == ""
        replayCbFirstMismatch = sprintf('Replay CB veh=%d [%d..%d]: dC=%.3e dV=%.3e', ...
            meta.veh, w.startStep, w.endStep, dC, dV);
    end
end

distSteps = find(abs(SReset.clga_options.plantDisturbAccel) > 0);
edgesR = SReset.topology_edges;
distMask = false(size(SReset.clga_results.edge_grad_valid_hist));
for ei = 1:size(edgesR, 1)
    distMask(distSteps, edgesR(ei, 1), edgesR(ei, 2)) = true;
end
distValidCount = sum(SReset.clga_results.edge_grad_valid_hist(distMask));
distTotalCount = sum(distMask, 'all');

fprintf('ChainBreak count=%d (csv=%d, MaxDiff=%g), ReopenImmediate=%d/%d, DisturbValid=%d/%d, ReplayChecked=%d (MaxDiff=%.3e)\n', ...
    size(cbRows, 1), height(tblCbCsv), cbMaxDiff, cbReopenImmediateCount, cbHasNextCount, ...
    distValidCount, distTotalCount, replayCbChecked, replayCbMaxDiff);
if cbFirstMismatch ~= "", fprintf('  CB mismatch: %s\n', cbFirstMismatch); end
if replayCbFirstMismatch ~= "", fprintf('  ReplayCB mismatch: %s\n', replayCbFirstMismatch); end

audit.p2_3 = struct('cbCount', size(cbRows, 1), 'cbCsvCount', height(tblCbCsv), 'cbMaxDiff', cbMaxDiff, ...
    'reopenImmediate', cbReopenImmediateCount, 'reopenEligible', cbHasNextCount, ...
    'distValid', distValidCount, 'distTotal', distTotalCount, ...
    'replayChecked', replayCbChecked, 'replayMaxDiff', replayCbMaxDiff);

%% =========================================================================
%  PACKAGE 3.1: Packet-Gate-Only 4 Raw MATs
% =========================================================================
fprintf('\n--- [3.1] Packet-Gate-Only 4 Raw MATs ---\n');
pgoFiles = [ ...
    "N20_TPF_Formal_FDI_Mixed.mat", ...
    "N20_TPF_SlowDrift_Combined.mat", ...
    "N20_TPLF_Formal_FDI_Mixed.mat", ...
    "N20_TPLF_SlowDrift_Combined.mat"];
pgoTotalEdgeSteps = 0;
pgoMaxLambdaRunDiff = 0;
pgoMaxLambdaTerDiff = 0;
pgoMaxGateDiff = 0;
pgoMaxThistDiff = 0;
pgoRphyAllNan = true;
pgoStatusAllPgo = true;
pgoModeAllPgo = true;
pgoZeroFail = true;
pgoFirstMismatch = "";

for fi = 1:numel(pgoFiles)
    fp = fullfile(pkg3Dir, 'packet_gate_only', pgoFiles(fi));
    S = load(fp);
    if string(S.clga_options.admissionMode) ~= "packet_gate_only"
        pgoModeAllPgo = false;
    end
    cIdx = 2:size(get_pos(S), 1);
    edges = S.topology_edges;
    edgeMask = false(size(S.clga_results.gate_hist));
    for ei = 1:size(edges, 1)
        edgeMask(cIdx, edges(ei, 1), edges(ei, 2)) = true;
    end
    nES = sum(edgeMask, 'all');
    pgoTotalEdgeSteps = pgoTotalEdgeSteps + nES;

    lamRun = S.lambda_run_history(edgeMask);
    lamTer = S.lambda_term_history(edgeMask);
    gateV  = S.clga_results.gate_hist(edgeMask);
    pktV   = double(S.clga_results.packet_valid_hist(edgeMask));
    tHistV = S.T_hist_hist(edgeMask);
    rPhyV  = S.R_phy_hist(edgeMask);
    evSt   = S.clga_results.evidence_status_hist(edgeMask);

    dLR = max(abs(lamRun - 1.0));
    dLT = max(abs(lamTer - 1.0));
    dGt = max(abs(gateV - pktV));
    dTh = max(abs(tHistV - gateV));
    pgoMaxLambdaRunDiff = max(pgoMaxLambdaRunDiff, dLR);
    pgoMaxLambdaTerDiff = max(pgoMaxLambdaTerDiff, dLT);
    pgoMaxGateDiff = max(pgoMaxGateDiff, dGt);
    pgoMaxThistDiff = max(pgoMaxThistDiff, dTh);
    if ~all(isnan(rPhyV)), pgoRphyAllNan = false; end
    if ~all(evSt == "packet_gate_only"), pgoStatusAllPgo = false; end

    M = SummarizeCLGAExperimentMetrics(fp, pgoFiles(fi), NaN);
    if M.Collision ~= 0 || M.SolverFail ~= 0 || M.FallbackCnt ~= 0
        pgoZeroFail = false;
    end
    fprintf('  %-32s | edgeSteps=%d | dLamR=%.2e dLamT=%.2e dGate=%.2e dThist=%.2e | Fix20=%.6f | Coll/Fail/Fb=%d/%d/%d\n', ...
        pgoFiles(fi), nES, dLR, dLT, dGt, dTh, M.CommonTaskLoss_Fix20, M.Collision, M.SolverFail, M.FallbackCnt);
    if max([dLR, dLT, dGt, dTh]) > 0 && pgoFirstMismatch == ""
        pgoFirstMismatch = sprintf('PGO %s: dLR=%.3e dLT=%.3e dGate=%.3e dTh=%.3e', pgoFiles(fi), dLR, dLT, dGt, dTh);
    end
end
audit.p3_1 = struct('filesChecked', numel(pgoFiles), 'totalEdgeSteps', pgoTotalEdgeSteps, ...
    'maxLambdaRunDiff', pgoMaxLambdaRunDiff, 'maxLambdaTerDiff', pgoMaxLambdaTerDiff, ...
    'maxGateDiff', pgoMaxGateDiff, 'maxThistDiff', pgoMaxThistDiff, ...
    'rPhyAllNan', pgoRphyAllNan, 'statusAllPgo', pgoStatusAllPgo, 'modeAllPgo', pgoModeAllPgo, ...
    'zeroFail', pgoZeroFail);

%% =========================================================================
%  PACKAGE 3.2 & 3.3: Grouped Metrics, c0_1, ds_5, Ablation_Comparison & Method Doc Numbers
% =========================================================================
fprintf('\n--- [3.2 & 3.3] Grouped Metrics, Sensitivity Runs & Method Doc Alignment ---\n');
tblPkg3Csv = readtable(fullfile(pkg3Dir, 'Ablation_Comparison.csv'), 'TextType', 'string');
pkg3MaxDiff = 0;
pkg3FirstMismatch = "";
pkg3Cols = ["AttackedVehCount", "HealthyVehCount", "Ed_RMS_AttackedVeh", "Ed_RMS_HealthyVeh", ...
    "Ev_Local_RMS", "Ed_RMS", "Ev_RMS", "DeltaU_RMS", "MinSpacing_m", ...
    "MeanTaskLoss", "CommonTaskLoss_Fix20", "Collision", "SolverFail", "FallbackCnt"];

c0InitMeasured = NaN;
ds5ValMeasured = NaN;
ds5MeanLoss = NaN;
ds5Fix20Loss = NaN;

for r = 1:height(tblPkg3Csv)
    mFile = tblPkg3Csv.MatFile(r);
    vName = tblPkg3Csv.Variant(r);
    lbl = tblPkg3Csv.Label(r);
    S = load(mFile);
    M = SummarizeCLGAExperimentMetrics(mFile, vName, NaN);

    P = get_pos(S); V = S.Velocity; U = S.U;
    cIdx = 2:size(P, 1);
    gaps = [S.x0(:) - P(:, 1), P(:, 1:end-1) - P(:, 2:end)];
    eD_ext = gaps(cIdx, :) - S.d;
    eV_ext = [S.v0(cIdx), V(cIdx, 1:end-1)] - V(cIdx, :);
    du_ext = [U(2, :) - S.Torque(1, :); diff(U(cIdx, :), 1, 1)];
    fix20Raw = mean((eD_ext / 20.0).^2 + (eV_ext / 5.0).^2 + 0.1 * (du_ext / 1000.0).^2, 'all');

    attacked = false(1, size(P, 2));
    if isfield(S, 'attack_configuration') && ~isempty(S.attack_configuration.attack_edges)
        rcvs = S.attack_configuration.attack_edges(:, 1);
        act = any(S.attack_edge_history(cIdx, :), 1);
        attacked(rcvs(act)) = true;
    end
    edAttRaw = sqrt(mean(eD_ext(:, attacked).^2, 'all'));
    edHltRaw = sqrt(mean(eD_ext(:, ~attacked).^2, 'all'));
    evLocRaw = sqrt(mean(eV_ext.^2, 'all'));
    evLeadRaw = sqrt(mean((V(cIdx, :) - S.v0(cIdx)).^2, 'all'));
    meanLossRaw = mean(S.clga_results.task_loss_hist(cIdx, :), 'all', 'omitnan');

    if vName == "c0_1"
        c0InitMeasured = S.clga_options.initialAuthorization;
    elseif vName == "ds_5"
        ds5ValMeasured = S.clga_options.d_s;
        ds5MeanLoss = meanLossRaw;
        ds5Fix20Loss = fix20Raw;
    end

    dInd = max([ ...
        abs(edAttRaw - tblPkg3Csv.Ed_RMS_AttackedVeh(r)), ...
        abs(edHltRaw - tblPkg3Csv.Ed_RMS_HealthyVeh(r)), ...
        abs(evLocRaw - tblPkg3Csv.Ev_Local_RMS(r)), ...
        abs(evLeadRaw - tblPkg3Csv.Ev_RMS(r)), ...
        abs(fix20Raw - tblPkg3Csv.CommonTaskLoss_Fix20(r)), ...
        abs(meanLossRaw - tblPkg3Csv.MeanTaskLoss(r))]);
    if dInd > pkg3MaxDiff, pkg3MaxDiff = dInd; end
    if dInd > 1e-10 && pkg3FirstMismatch == ""
        pkg3FirstMismatch = sprintf('Pkg3 row %d (%s/%s) raw diff=%.3e', r, lbl, vName, dInd);
    end

    for ci = 1:numel(pkg3Cols)
        cn = pkg3Cols(ci);
        d = abs(M.(cn) - tblPkg3Csv.(cn)(r));
        if d > pkg3MaxDiff, pkg3MaxDiff = d; end
        if d > 1e-10 && pkg3FirstMismatch == ""
            pkg3FirstMismatch = sprintf('Pkg3 row %d (%s/%s) col %s: csv=%.12g raw=%.12g', r, lbl, vName, cn, tblPkg3Csv.(cn)(r), M.(cn));
        end
    end
    fprintf('  %-28s [%-16s] | Att(%d)=%.4f Hlt(%d)=%.4f EvLoc=%.4f EvLead=%.4f | Loss=%.6f Fix20=%.6f\n', ...
        lbl, vName, sum(attacked), edAttRaw, sum(~attacked), edHltRaw, evLocRaw, evLeadRaw, meanLossRaw, fix20Raw);
end

STplfFull = load(fullfile(p20Dir, 'N20_TPLF_SlowDrift_Combined.mat'));
STplfNoG  = load(fullfile(p20Dir, 'N20_TPLF_SlowDrift_NoDirGrad.mat'));
cIdx20 = 2:size(get_pos(STplfFull), 1);
evTplfFull = sqrt(mean((STplfFull.Velocity(cIdx20, :) - STplfFull.v0(cIdx20)).^2, 'all'));
evTplfNoG  = sqrt(mean((STplfNoG.Velocity(cIdx20, :)  - STplfNoG.v0(cIdx20)).^2, 'all'));
fprintf('Doc 3.3 Check: TPLF Ev_RMS Full=%.6f (doc 0.1168) vs NoDirGrad=%.6f (doc 0.1147), c0_1 init=%.2f, ds_5 d_s=%.2f (MeanLoss=%.6f vs Fix20=%.6f)\n', ...
    evTplfFull, evTplfNoG, c0InitMeasured, ds5ValMeasured, ds5MeanLoss, ds5Fix20Loss);
if pkg3FirstMismatch ~= "", fprintf('  Pkg3 mismatch: %s\n', pkg3FirstMismatch); end

audit.p3_2 = struct('rowsChecked', height(tblPkg3Csv), 'maxDiff', pkg3MaxDiff, ...
    'c0Init', c0InitMeasured, 'ds5PosScale', ds5ValMeasured, ...
    'ds5MeanLoss', ds5MeanLoss, 'ds5Fix20Loss', ds5Fix20Loss);
audit.p3_3 = struct('tplfEvFull', evTplfFull, 'tplfEvNoDirGrad', evTplfNoG);

save(fullfile(outDir, 'Audit_Packages123_Results.mat'), 'audit');
fprintf('\n=== ALL AUDIT CHECKS COMPLETED ===\n');
fprintf('Audit results saved to: %s\n', fullfile(outDir, 'Audit_Packages123_Results.mat'));
end

function P = get_pos(S)
if isfield(S, 'Position')
    P = S.Position;
else
    P = S.Postion;
end
end

function close_if_valid(h)
if ~isempty(h) && isvalid(h)
    close(h);
end
end

function [maxDiff, barCount, txtInFrame, txtCount] = check_bar_axis(ax, rawMat)
bars = findall(ax, 'Type', 'bar');
yRows = zeros(numel(bars), size(rawMat, 2));
for bi = 1:numel(bars)
    yRows(bi, :) = double(bars(bi).YData(:))';
end
barCount = numel(yRows);
dFwd = max(abs(yRows - rawMat), [], 'all');
dRev = max(abs(flipud(yRows) - rawMat), [], 'all');
maxDiff = min(dFwd, dRev);

txts = findall(ax, 'Type', 'text');
xl = ax.XLim;
yl = ax.YLim;
txtCount = numel(txts);
txtInFrame = 0;
for ti = 1:txtCount
    pos = txts(ti).Position;
    if pos(1) >= xl(1) && pos(1) <= xl(2) && pos(2) >= yl(1) && pos(2) <= yl(2)
        txtInFrame = txtInFrame + 1;
    end
end
end
