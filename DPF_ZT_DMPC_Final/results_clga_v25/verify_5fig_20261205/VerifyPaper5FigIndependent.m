function report = VerifyPaper5FigIndependent()
% VerifyPaper5FigIndependent Zero-trust independent audit of paper_5fig_20261205
% directly against raw .mat files, RolloutCLGADynamics, ReplayCLGAWindow, and openfig(.fig).

projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(projectRoot, '-begin');
SetupPaths();

outAuditDir = fileparts(mfilename('fullpath'));
resRoot = fullfile(projectRoot, 'results_clga_v25');
runDir = fullfile(resRoot, 'paper_5fig_20261205');
figDir = fullfile(runDir, 'figures');
auxDir = fullfile(runDir, 'aux_data');
tblDir = fullfile(runDir, 'tables');
p20Dir = fullfile(resRoot, 'paper_unified_20261202_platoon20');
ablDir = fullfile(resRoot, 'paper_unified_20261202_ablation15');
pkg2Dir = fullfile(resRoot, 'package2_20261204');
pkg3PgoDir = fullfile(resRoot, 'package3_20261204', 'packet_gate_only');
diagDir = fullfile(resRoot, 'round3_20261130', 's1_s2_branch_diag');

report = struct();
fprintf('======================================================================\n');
fprintf('  INDEPENDENT ZERO-TRUST AUDIT OF paper_5fig_20261205 (GATES 1 -> 10)\n');
fprintf('======================================================================\n');

%% =========================================================================
%  GATE 1: Mandatory Files, PNG Dimensions & Vector PDF Header Check
% =========================================================================
fprintf('\n--- [Gate 1] Deliverables & Format Check ---\n');
figNames = ["Fig1_Platoon20_TrackingComparison", ...
            "Fig2_ClosedLoopGradientAuthorization", ...
            "Fig3_TerminalFeasibility_And_Safety", ...
            "Fig4_ClosedLoopGradientVerification", ...
            "Fig5_CoreMechanismAblation"];
pngSizes = zeros(5, 3);
pdfBytes = zeros(5, 1);
pdfHasVectorOps = true(5, 1);
all15Exist = true;
for k = 1:5
    for ext = [".pdf", ".fig", ".png"]
        fp = fullfile(figDir, figNames(k) + ext);
        if ~isfile(fp), all15Exist = false; end
    end
    img = imread(fullfile(figDir, figNames(k) + ".png"));
    pngSizes(k, :) = size(img);
    fid = fopen(fullfile(figDir, figNames(k) + ".pdf"), 'rb');
    rawPdf = fread(fid, Inf, '*uint8');
    fclose(fid);
    pdfBytes(k) = numel(rawPdf);
    % Check %PDF header
    hdr = char(rawPdf(1:min(8, end))');
    if ~startsWith(hdr, '%PDF'), pdfHasVectorOps(k) = false; end
end
% Also check if tauQ CSV in paper_plot_audit_20261204 is identical to paper_unified_20261202
tauAudit = readtable(fullfile(resRoot, 'paper_plot_audit_20261204', 'TauQ_Sensitivity_Comparison.csv'), 'TextType', 'string');
tauMaster = readtable(fullfile(resRoot, 'paper_unified_20261202', 'TauQ_Sensitivity_Comparison.csv'), 'TextType', 'string');
tauCsvIdentical = isequaln(tauAudit, tauMaster);
fprintf('15 figure files exist=%d, PNG sizes=%dx%d (all match=%d), PDF valid=%d (minBytes=%d), tauCsvIdentical=%d\n', ...
    all15Exist, pngSizes(1,2), pngSizes(1,1), isequal(pngSizes(:,1:2), repmat(pngSizes(1,1:2),5,1)), ...
    all(pdfHasVectorOps), min(pdfBytes), tauCsvIdentical);
report.gate1 = struct('all15Exist', all15Exist, 'pngWidth', pngSizes(1,2), 'pngHeight', pngSizes(1,1), ...
    'pdfValid', all(pdfHasVectorOps), 'tauCsvIdentical', tauCsvIdentical);

%% =========================================================================
%  GATE 2: Phase 0 2x2 Factorial Matrix (8 New MATs + 8 Archived MATs = 16)
% =========================================================================
fprintf('\n--- [Gate 2] Phase 0 2x2 Factorial Matrix & Raw MAT Recomputation ---\n');
T2 = readtable(fullfile(tblDir, 'Table2_20Veh_ABCD_2x2_Matrix.csv'), 'TextType', 'string');
assert(height(T2) == 16, 'Table2 must have 16 rows');
g2MaxDiff = 0;
g2FirstMismatch = "";
aEdgeSteps = 0; aPgoViol = 0; aMaxAuthDev = 0;
cEdgeSteps = 0; cMaxAuthDev = 0;
acZeroFaults = true;

for r = 1:16
    fp = T2.MatFile(r);
    grp = T2.Group(r);
    S = load(fp);
    P = get_pos(S); V = S.Velocity; U = S.U;
    cIdx = 2:size(P, 1);
    gaps = [S.x0(:) - P(:, 1), P(:, 1:end-1) - P(:, 2:end)];
    ed = gaps(cIdx, :) - S.d;
    ev = V(cIdx, :) - S.v0(cIdx);
    vLead = [S.v0(cIdx), V(cIdx, 1:end-1)];
    evLoc = vLead - V(cIdx, :);
    duExt = [U(2, :) - S.Torque(1, :); diff(U(cIdx, :), 1, 1)];
    fix20 = mean((ed / 20.0).^2 + (evLoc / 5.0).^2 + 0.1 * (duExt / 1000.0).^2, 'all');

    att = false(1, size(P, 2));
    rcvs = S.attack_configuration.attack_edges(:, 1);
    act = any(S.attack_edge_history(cIdx, :), 1);
    att(rcvs(act)) = true;

    edAtt = sqrt(mean(ed(:, att).^2, 'all'));
    edHlt = sqrt(mean(ed(:, ~att).^2, 'all'));
    evLocRms = sqrt(mean(evLoc.^2, 'all'));
    edRms = sqrt(mean(ed.^2, 'all'));
    evRms = sqrt(mean(ev.^2, 'all'));
    duRms = sqrt(mean(diff(U(cIdx, :), 1, 1).^2, 'all'));
    minSp = min(gaps, [], 'all');
    coll = any(gaps <= 0, 'all');
    sFail = sum(~S.solver_hist.solver_solution_ok(cIdx, :), 'all');
    fbCnt = sum(S.fallback_used(cIdx, :), 'all');

    % Realized updates via |cAfter - cBefore| > 1e-12
    updEdges = 0; updWins = 0;
    for v = 1:numel(S.clga_results.window_records)
        wList = S.clga_results.window_records{v};
        for wi = 1:numel(wList)
            chg = abs(wList{wi}.cAfter - wList{wi}.cBefore) > 1e-12;
            updEdges = updEdges + nnz(chg);
            updWins  = updWins  + double(any(chg));
        end
    end

    % Edge-step checks on A and C
    edges = S.topology_edges;
    for ei = 1:size(edges, 1)
        ii = edges(ei, 1); jj = edges(ei, 2);
        cVec = S.clga_results.c_hist(cIdx, ii, jj);
        if grp == "A"
            aEdgeSteps = aEdgeSteps + numel(cVec);
            aMaxAuthDev = max(aMaxAuthDev, max(abs(cVec - 0.5)));
            lr = S.lambda_run_history(cIdx, ii, jj);
            lt = S.lambda_term_history(cIdx, ii, jj);
            gt = S.clga_results.gate_hist(cIdx, ii, jj);
            pv = double(S.clga_results.packet_valid_hist(cIdx, ii, jj));
            th = S.T_hist_hist(cIdx, ii, jj);
            rp = S.R_phy_hist(cIdx, ii, jj);
            es = S.clga_results.evidence_status_hist(cIdx, ii, jj);
            aPgoViol = aPgoViol + nnz(lr ~= 1 | lt ~= 1 | gt ~= pv | th ~= gt | ~isnan(rp) | es ~= "packet_gate_only");
        elseif grp == "C"
            cEdgeSteps = cEdgeSteps + numel(cVec);
            cMaxAuthDev = max(cMaxAuthDev, max(abs(cVec - 0.5)));
        end
    end
    if (grp == "A" || grp == "C") && (coll || sFail ~= 0 || fbCnt ~= 0 || updEdges ~= 0)
        acZeroFaults = false;
    end

    obsVec = [fix20, edRms, evRms, edAtt, edHlt, evLocRms, duRms, minSp, updEdges, updWins, double(coll), sFail, fbCnt];
    csvVec = [T2.CommonTaskLoss_Fix20(r), T2.Ed_RMS(r), T2.Ev_RMS(r), T2.Ed_RMS_AttackedVeh(r), ...
              T2.Ed_RMS_HealthyVeh(r), T2.Ev_Local_RMS(r), T2.DeltaU_RMS(r), T2.MinSpacing_m(r), ...
              T2.RealizedUpdateEdges(r), T2.UpdatedWinCnt(r), double(T2.Collision(r)), T2.SolverFail(r), T2.FallbackCnt(r)];
    dRow = max(abs(obsVec - csvVec));
    if dRow > g2MaxDiff
        g2MaxDiff = dRow;
    end
    if dRow > 1e-11 && g2FirstMismatch == ""
        g2FirstMismatch = sprintf('Row %d (%s %s %s): maxDiff=%.3e', r, grp, T2.Topology(r), T2.Scenario(r), dRow);
    end
end
decS = load(fullfile(auxDir, 'ab_cd_decision.mat'));
bLoss = T2.CommonTaskLoss_Fix20(T2.Group == "B");
aLoss = T2.CommonTaskLoss_Fix20(T2.Group == "A");
dLoss = T2.CommonTaskLoss_Fix20(T2.Group == "D");
cLoss = T2.CommonTaskLoss_Fix20(T2.Group == "C");
fprintf('A edgeSteps=%d (pgoViol=%d, maxAuthDev=%.2e), C edgeSteps=%d (maxAuthDev=%.2e), acZeroFaults=%d\n', ...
    aEdgeSteps, aPgoViol, aMaxAuthDev, cEdgeSteps, cMaxAuthDev, acZeroFaults);
fprintf('Table2 16x13 MaxAbsDiff=%.3e | B-A=[%s] | D-C=[%s] | selected=%s\n', ...
    g2MaxDiff, strjoin(compose('%+.3e', bLoss - aLoss), ', '), strjoin(compose('%+.3e', dLoss - cLoss), ', '), ...
    strjoin(decS.decision.selectedGroups, '/'));
report.gate2 = struct('aEdgeSteps', aEdgeSteps, 'aPgoViol', aPgoViol, 'aMaxAuthDev', aMaxAuthDev, ...
    'cEdgeSteps', cEdgeSteps, 'cMaxAuthDev', cMaxAuthDev, 'acZeroFaults', acZeroFaults, ...
    'table2MaxDiff', g2MaxDiff, 'selected', strjoin(decS.decision.selectedGroups, '/'));

%% =========================================================================
%  GATE 3 & GATE 4: Independent openfig Check on Fig 1 and Fig 2
% =========================================================================
fprintf('\n--- [Gate 3 & 4] Independent openfig Audit of Fig 1 & Fig 2 ---\n');
STpfC  = load(fullfile(runDir, 'cd_fixed_dpf', 'N20_TPF_SlowDrift_Combined.mat'));
STpfD  = load(fullfile(p20Dir, 'N20_TPF_SlowDrift_Combined.mat'));
STplfC = load(fullfile(runDir, 'cd_fixed_dpf', 'N20_TPLF_SlowDrift_Combined.mat'));
STplfD = load(fullfile(p20Dir, 'N20_TPLF_SlowDrift_Combined.mat'));
STpfND = load(fullfile(p20Dir, 'N20_TPF_SlowDrift_NoDirGrad.mat'));

f1 = openfig(fullfile(figDir, 'Fig1_Platoon20_TrackingComparison.fig'), 'invisible');
ax1 = findall(f1, 'Type', 'axes');
fig1MaxDiff = 0;
fig1EnvMatched = 0;
rawPairs = { ...
    "(a)", max(abs(calc_ed(STpfD)), [], 2),  max(abs(calc_ed(STpfC)), [], 2); ...
    "(b)", max(abs(calc_ev(STpfD)), [], 2),  max(abs(calc_ev(STpfC)), [], 2); ...
    "(c)", max(abs(calc_ed(STplfD)), [], 2), max(abs(calc_ed(STplfC)), [], 2); ...
    "(d)", max(abs(calc_ev(STplfD)), [], 2), max(abs(calc_ev(STplfC)), [], 2)};
for ai = 1:numel(ax1)
    tStr = string(ax1(ai).Title.String);
    for pi = 1:4
        if startsWith(tStr, rawPairs{pi, 1})
            lns = findall(ax1(ai), 'Type', 'line');
            envFullRaw = rawPairs{pi, 2};
            envFixRaw  = rawPairs{pi, 3};
            dFull = Inf; dFix = Inf;
            for li = 1:numel(lns)
                yd = double(lns(li).YData(:));
                if numel(yd) == 181 && all(yd >= -1e-12)
                    if abs(lns(li).LineWidth - 2.0) < 0.05 && string(lns(li).LineStyle) == "-"
                        dFull = min(dFull, max(abs(yd - envFullRaw)));
                    elseif abs(lns(li).LineWidth - 1.6) < 0.05 && string(lns(li).LineStyle) == "--"
                        dFix = min(dFix, max(abs(yd - envFixRaw)));
                    end
                end
            end
            if isfinite(dFull) && isfinite(dFix)
                fig1EnvMatched = fig1EnvMatched + 1;
                fig1MaxDiff = max([fig1MaxDiff, dFull, dFix]);
            end
        end
    end
end
close(f1);

% Fig 2 independent check
f2 = openfig(fullfile(figDir, 'Fig2_ClosedLoopGradientAuthorization.fig'), 'invisible');
ax2 = findall(f2, 'Type', 'axes');
w6 = STpfD.clga_results.window_records{6};
qRaw = zeros(18, 1); updRaw = false(18, 1); deadRaw = false(18, 1); frzRaw = false(18, 1);
tauQ = STpfD.clga_options.tauQ;
for wi = 1:18
    jEdge = find(all(w6{wi}.snapshot.edgeKeys == [6, 4], 2), 1);
    qRaw(wi) = w6{wi}.q_KKT(jEdge);
    dc = abs(w6{wi}.cAfter(jEdge) - w6{wi}.cBefore(jEdge));
    updRaw(wi) = dc > 1e-12;
    deadRaw(wi) = w6{wi}.edgeGradValid(jEdge) && abs(qRaw(wi)) <= tauQ && ~updRaw(wi);
    frzRaw(wi) = ~w6{wi}.edgeGradValid(jEdge) || strlength(string(w6{wi}.frozenReason(jEdge))) > 0;
end
fig2MaxDiff = 0;
scatCounts2b = [];
for ai = 1:numel(ax2)
    tStr = string(ax2(ai).Title.String);
    if startsWith(tStr, "(b)")
        sc = findall(ax2(ai), 'Type', 'scatter');
        scatCounts2b = sort(arrayfun(@(s) numel(s.YData), sc));
        lns = findall(ax2(ai), 'Type', 'line');
        for li = 1:numel(lns)
            if numel(lns(li).YData) == 18
                qRecov = sinh(double(lns(li).YData(:))) * tauQ;
                fig2MaxDiff = max(fig2MaxDiff, max(abs(qRecov - qRaw)));
            end
        end
    elseif startsWith(tStr, "(c)")
        stObjs = findall(ax2(ai), 'Type', 'stair');
        cFullRaw = squeeze(STpfD.clga_results.c_hist(2:end, 6, 4));
        cFixRaw  = squeeze(STpfC.clga_results.c_hist(2:end, 6, 4));
        cNdRaw   = squeeze(STpfND.clga_results.c_hist(2:end, 6, 4));
        for si = 1:numel(stObjs)
            yd = double(stObjs(si).YData(:));
            dMin = min([max(abs(yd - cFullRaw)), max(abs(yd - cFixRaw)), max(abs(yd - cNdRaw))]);
            fig2MaxDiff = max(fig2MaxDiff, dMin);
        end
    elseif startsWith(tStr, "(d)")
        lns = findall(ax2(ai), 'Type', 'line');
        ed6Full = calc_ed(STpfD); ed6Full = ed6Full(:, 6);
        ed6Fix  = calc_ed(STpfC); ed6Fix  = ed6Fix(:, 6);
        ed6Nd   = calc_ed(STpfND); ed6Nd  = ed6Nd(:, 6);
        for li = 1:numel(lns)
            yd = double(lns(li).YData(:));
            if numel(yd) == 181
                dMin = min([max(abs(yd - ed6Full)), max(abs(yd - ed6Fix)), max(abs(yd - ed6Nd))]);
                fig2MaxDiff = max(fig2MaxDiff, dMin);
            end
        end
    end
end
close(f2);
fprintf('Fig1 panels matched=%d/4, MaxAbsDiff=%.3e | Fig2 MaxAbsDiff=%.3e, 2b scatter counts=[%s] (upd=%d, dead=%d, frz=%d)\n', ...
    fig1EnvMatched, fig1MaxDiff, fig2MaxDiff, num2str(scatCounts2b(:)'), nnz(updRaw), nnz(deadRaw), nnz(frzRaw));
report.gate3_4 = struct('fig1Panels', fig1EnvMatched, 'fig1MaxDiff', fig1MaxDiff, ...
    'fig2MaxDiff', fig2MaxDiff, 'v6Upd', nnz(updRaw), 'v6Dead', nnz(deadRaw), 'v6Frz', nnz(frzRaw));

%% =========================================================================
%  GATE 5 & GATE 6: Single-State 72-Ray Reachable Set, 3 Residuals, S2 Safe Interval, Min Gap
% =========================================================================
fprintf('\n--- [Gate 5 & 6] Independent Audit of Fig 3 (Reachable Set, Residuals, S2 Safe, Min Gap) ---\n');
R = load(fullfile(auxDir, 'ReachableSet_SingleState.mat'));
SOcc = load(fullfile(p20Dir, 'N20_TPF_Occlusion_Brake_Disturb.mat'));
% Verify R.X0 matches exact closed-loop step state of V14 at step 141
POcc = get_pos(SOcc);
x0ClosedLoop = [POcc(R.step - 1, R.vehicle), SOcc.Velocity(R.step - 1, R.vehicle), SOcc.Torque(R.step - 1, R.vehicle)];
x0Diff = max(abs(R.X0 - x0ClosedLoop));

% Independently rollout all 72 boundary sequences at identical R.X0
eqRes72 = zeros(72, 1); boxRes72 = zeros(72, 1); yBnd72 = zeros(72, 2);
for j = 1:72
    u = R.U_boundary(:, j);
    ro = RolloutCLGADynamics(R.X0, u, R.Vehicle_Type, R.Ts, false);
    eqRes72(j) = abs(ro.e_T);
    boxRes72(j) = max([0; R.lb(:) - u; u - R.ub(:)]);
    yBnd72(j, :) = ro.Y_T;
end
% Independently verify reachable & unreachable points via ProjectCLGATerminal
pReach = ProjectCLGATerminal(R.X0, R.yBar_reach, R.Vehicle_Type, R.Np, R.Ts, R.lb, R.ub, R.centerU, SOcc.clga_options);
pUnreach = ProjectCLGATerminal(R.X0, R.yBar_unreach, R.Vehicle_Type, R.Np, R.Ts, R.lb, R.ub, R.u0_warm, SOcc.clga_options);
reachIdentDiff = max(abs(pReach.yStar_T - R.yBar_reach));
unreachProjDiff = max(abs(pUnreach.yStar_T - R.yStar_proj));

% Independently replay S2_TPF for Gate 6
SS2 = load(fullfile(diagDir, 'S2_TPF.mat'));
wS2 = SS2.clga_results.window_records{3}{1};
repS2 = ReplayCLGAWindow(wS2.snapshot, wS2.exogTape, wS2.cBefore, SS2.clga_options, struct('computeFD', false));
uLoRaw = cellfun(@(s) s.safety.uSafeLower, repS2.nominalBranch.stepRecs)' / 1e3;
uHiRaw = cellfun(@(s) s.safety.uSafeUpper, repS2.nominalBranch.stepRecs)' / 1e3;
uCmdRaw = cellfun(@(s) s.safety.uCmd, repS2.nominalBranch.stepRecs)' / 1e3;
uAppRaw = cellfun(@(s) s.safety.uApplied, repS2.nominalBranch.stepRecs)' / 1e3;

f3 = openfig(fullfile(figDir, 'Fig3_TerminalFeasibility_And_Safety.fig'), 'invisible');
ax3 = findall(f3, 'Type', 'axes');
fig3aDiff = Inf; fig3bDiff = Inf; fig3bMaxNorm = NaN; fig3cDiff = Inf; fig3dDiff = Inf; fig3InsetMin = NaN;
resRaw3 = [ ...
    max(abs(SOcc.clga_results.proj_res_pos_hist(2:end, :)), [], 2, 'omitnan') / SOcc.clga_options.terminalTolPos, ...
    max(abs(SOcc.clga_results.proj_res_vel_hist(2:end, :)), [], 2, 'omitnan') / SOcc.clga_options.terminalTolVel, ...
    max(abs(SOcc.clga_results.proj_res_eq_hist(2:end, :)),  [], 2, 'omitnan') / SOcc.clga_options.terminalTolEq];
fig3bMaxNorm = max(resRaw3, [], 'all');

for ai = 1:numel(ax3)
    tStr = string(ax3(ai).Title.String);
    if string(ax3(ai).Tag) == "PaperInset"
        lnIn = findall(ax3(ai), 'Type', 'line');
        SCrash = load(fullfile(resRoot, 'round10_final_20261202', 'r10_fallback_checks', 'N20_TPF_R10_H0_FINAL.mat'));
        gCrash = min(platoon_gaps_local(SCrash), [], 2);
        for li = 1:numel(lnIn)
            if numel(lnIn(li).YData) == 181
                fig3InsetMin = min(lnIn(li).YData);
                fig3dDiff = min(fig3dDiff, max(abs(double(lnIn(li).YData(:)) - gCrash)));
            end
        end
    elseif startsWith(tStr, "(a)")
        lns = findall(ax3(ai), 'Type', 'line');
        bndRel = [yBnd72 - R.center; yBnd72(1, :) - R.center];
        for li = 1:numel(lns)
            if numel(lns(li).XData) == 73
                fig3aDiff = max(max(abs(double(lns(li).XData(:)) - bndRel(:, 1))), ...
                                max(abs(double(lns(li).YData(:)) - bndRel(:, 2))));
            end
        end
    elseif startsWith(tStr, "(b)")
        lns = findall(ax3(ai), 'Type', 'line');
        dAcc = 0; cntB = 0;
        for li = 1:numel(lns)
            yd = double(lns(li).YData(:));
            if numel(yd) == 180
                cntB = cntB + 1;
                dAcc = max(dAcc, min([max(abs(yd - resRaw3(:,1))), max(abs(yd - resRaw3(:,2))), max(abs(yd - resRaw3(:,3)))]));
            end
        end
        if cntB == 3, fig3bDiff = dAcc; end
    elseif startsWith(tStr, "(c)")
        lns = findall(ax3(ai), 'Type', 'line');
        dAcc = 0; cntC = 0;
        for li = 1:numel(lns)
            yd = double(lns(li).YData(:));
            if numel(yd) == 6
                cntC = cntC + 1;
                dAcc = max(dAcc, min([max(abs(yd - uLoRaw)), max(abs(yd - uHiRaw)), max(abs(yd - uCmdRaw)), max(abs(yd - uAppRaw))]));
            end
        end
        if cntC == 4, fig3cDiff = dAcc; end
    end
end
close(f3);
fprintf('Fig3(a): x0Diff=%.2e, 72-ray maxEq=%.3e, maxBox=%.3e, reachActive=%d (diff=%.2e), unreachProjDiff=%.2e, figBndDiff=%.3e\n', ...
    x0Diff, max(eqRes72), max(boxRes72), pReach.projectionActive, reachIdentDiff, unreachProjDiff, fig3aDiff);
fprintf('Fig3(b): maxNormRes=%.6f (<1), figDiff=%.3e | Fig3(c): S2 safe figDiff=%.3e | Fig3(d): insetMin=%.4f, insetDiff=%.3e\n', ...
    fig3bMaxNorm, fig3bDiff, fig3cDiff, fig3InsetMin, fig3dDiff);
report.gate5_6 = struct('x0Diff', x0Diff, 'maxEq72', max(eqRes72), 'maxBox72', max(boxRes72), ...
    'reachActive', pReach.projectionActive, 'fig3aDiff', fig3aDiff, 'fig3bMaxNorm', fig3bMaxNorm, ...
    'fig3bDiff', fig3bDiff, 'fig3cDiff', fig3cDiff, 'fig3InsetMin', fig3InsetMin, 'fig3dDiff', fig3dDiff);

%% =========================================================================
%  GATE 7: Independent Audit of Fig 4 (All 8 Edges, Scatter, 6 Modules, 100% Branches)
% =========================================================================
fprintf('\n--- [Gate 7] Independent Audit of Fig 4 (Gradient Verification) ---\n');
% Independently recompute 6-module normalized errors from S1_TPF & S2_TPF
SS1 = load(fullfile(diagDir, 'S1_TPF.mat'));
wS1 = SS1.clga_results.window_records{3}{1};
repS1fd = ReplayCLGAWindow(wS1.snapshot, wS1.exogTape, wS1.cBefore, SS1.clga_options, ...
    struct('computeFD', true, 'computeLayerBreakdown', true, 'fdEpsList', 1e-4));
repS2fd = ReplayCLGAWindow(wS2.snapshot, wS2.exogTape, wS2.cBefore, SS2.clga_options, ...
    struct('computeFD', true, 'computeLayerBreakdown', true, 'fdEpsList', 1e-4));
modFields = {'maxErrTerminal','maxErrMainUstar','maxErrSafetyUApplied','maxErrStateXNext','maxErrBroadcastPa','maxErrStepLoss'};
rel6Raw = zeros(6, 2);
reps = {repS1fd, repS2fd};
for cj = 1:2
    rp = reps{cj};
    eIdx = find(arrayfun(@(p) isequal(p.edgeKey, [3, 2]), rp.fdReport.perEdge), 1);
    lb = rp.fdReport.perEdge(eIdx).layerBreakdown{1};
    absE = cellfun(@(f) lb.(f), modFields)';
    nH = numel(rp.nominalBranch.diffRecs);
    mags = zeros(nH, 6);
    for h = 1:nH
        D = rp.nominalBranch.diffRecs{h};
        mags(h, :) = [norm(D.DyStar(:, eIdx), inf), norm(D.DUstar(:, eIdx), inf), abs(D.DuApplied(eIdx)), ...
                      norm(D.sensNext.Sx(:, eIdx), inf), norm(D.sensNext.Sa_p(:, eIdx), inf), abs(D.D_ell(eIdx))];
    end
    rel6Raw(:, cj) = absE ./ max(1e-12, max(mags, [], 1)');
end

f4 = openfig(fullfile(figDir, 'Fig4_ClosedLoopGradientVerification.fig'), 'invisible');
ax4 = findall(f4, 'Type', 'axes');
fig4aTitleOk = false; fig4aLines = 0; fig4aHasInvalidX = false;
fig4bEqualLim = false; fig4bPts = 0; fig4bInsetPts = 0;
fig4cDiff = Inf; fig4dSumDiff = Inf; fig4dAllTxtInFrame = true;
for ai = 1:numel(ax4)
    tStr = string(ax4(ai).Title.String);
    if string(ax4(ai).Tag) == "PaperInset"
        scIn = findall(ax4(ai), 'Type', 'scatter');
        if ~isempty(scIn), fig4bInsetPts = numel(scIn(1).XData); end
    elseif contains(tStr, "(a)")
        fig4aTitleOk = (tStr == "(a) KKT-FD Consistency Across Perturbation Scales");
        lns = findall(ax4(ai), 'Type', 'line');
        fig4aLines = sum(arrayfun(@(l) numel(l.XData) == 3, lns));
        sc = findall(ax4(ai), 'Type', 'scatter');
        fig4aHasInvalidX = any(arrayfun(@(s) string(s.Marker) == "x", sc));
    elseif startsWith(tStr, "(b)")
        fig4bEqualLim = isequal(ax4(ai).XLim, ax4(ai).YLim);
        sc = findall(ax4(ai), 'Type', 'scatter');
        if ~isempty(sc), fig4bPts = numel(sc(1).XData); end
    elseif startsWith(tStr, "(c)")
        bObjs = findall(ax4(ai), 'Type', 'bar');
        yB = [double(bObjs(2).YData(:)), double(bObjs(1).YData(:))];
        dFwd = max(abs(yB - rel6Raw), [], 'all');
        dRev = max(abs(fliplr(yB) - rel6Raw), [], 'all');
        fig4cDiff = min(dFwd, dRev);
    elseif startsWith(tStr, "(d)")
        bObjs = findall(ax4(ai), 'Type', 'bar');
        yStack = zeros(4, numel(bObjs));
        for bi = 1:numel(bObjs)
            yStack(:, bi) = double(bObjs(bi).YData(:));
        end
        fig4dSumDiff = max(abs(sum(yStack, 2) - 100));
        txts = findall(ax4(ai), 'Type', 'text');
        xl = ax4(ai).XLim; yl = ax4(ai).YLim;
        for ti = 1:numel(txts)
            if ~isempty(txts(ti).String) && contains(string(txts(ti).String), "%")
                p = txts(ti).Position;
                if p(1) < xl(1) || p(1) > xl(2) || p(2) < yl(1) || p(2) > yl(2)
                    fig4dAllTxtInFrame = false;
                end
            end
        end
    end
end
close(f4);
fprintf('Fig4(a): titleOk=%d, 8edges=%d, invalidX=%d | Fig4(b): eqLim=%d, pts=%d, insetPts=%d | Fig4(c): 6modDiff=%.3e | Fig4(d): sum100Diff=%.3e, txtInFrame=%d\n', ...
    fig4aTitleOk, fig4aLines, fig4aHasInvalidX, fig4bEqualLim, fig4bPts, fig4bInsetPts, fig4cDiff, fig4dSumDiff, fig4dAllTxtInFrame);
report.gate7 = struct('titleOk', fig4aTitleOk, 'edgesCount', fig4aLines, 'invalidX', fig4aHasInvalidX, ...
    'eqLim', fig4bEqualLim, 'pts4b', fig4bPts, 'insetPts4b', fig4bInsetPts, ...
    'mod6Diff', fig4cDiff, 'sum100Diff', fig4dSumDiff);

%% =========================================================================
%  GATE 8 & GATE 9: Fig 5 Independent Check + Terminology Scan (.fig & Tables) + Font & Bounds
% =========================================================================
fprintf('\n--- [Gate 8 & 9] Fig 5 Raw-MAT Check, Terminology, Font & Frame Bounds ---\n');
coreNames = ["DualChannel_Fixed", "RunningOnly_Update", "DualChannel_NoTermGrad", "DualChannel_Update"];
topos = ["TPF", "TPLF"];
rawLoss5 = zeros(4, 2); rawEd5 = zeros(4, 2); rawDu5 = zeros(4, 2); rawGrad5 = zeros(4, 2); rawUpd5 = zeros(4, 2);
for tj = 1:2
    for mi = 1:4
        fp = fullfile(ablDir, topos(tj) + "_" + coreNames(mi) + ".mat");
        M = SummarizeCLGAExperimentMetrics(fp, coreNames(mi), NaN);
        rawLoss5(mi, tj) = M.CommonTaskLoss_Fix20;
        rawEd5(mi, tj)   = M.Ed_RMS;
        rawDu5(mi, tj)   = M.DeltaU_RMS;
        rawGrad5(mi, tj) = M.Grad_MaxAbsQ;
        S = load(fp, 'clga_results');
        uWin = 0;
        for v = 1:numel(S.clga_results.window_records)
            wL = S.clga_results.window_records{v};
            for wi = 1:numel(wL)
                uWin = uWin + double(any(abs(wL{wi}.cAfter - wL{wi}.cBefore) > 1e-12));
            end
        end
        rawUpd5(mi, tj) = uWin;
    end
end

f5 = openfig(fullfile(figDir, 'Fig5_CoreMechanismAblation.fig'), 'invisible');
ax5 = findall(f5, 'Type', 'axes');
fig5MaxDiff = 0; fig5UpdDiff = 0; fig5TxtInFrame = 0; fig5TxtTotal = 0;
rawMats5 = {rawLoss5, rawEd5, rawDu5, rawGrad5};
pTags5 = ["(a)", "(b)", "(c)", "(d)"];
for ai = 1:numel(ax5)
    tStr = string(ax5(ai).Title.String);
    for pi = 1:4
        if startsWith(tStr, pTags5(pi))
            bObjs = findall(ax5(ai), 'Type', 'bar');
            yB = [double(bObjs(2).YData(:)), double(bObjs(1).YData(:))];
            dB = min(max(abs(yB - rawMats5{pi}), [], 'all'), max(abs(fliplr(yB) - rawMats5{pi}), [], 'all'));
            fig5MaxDiff = max(fig5MaxDiff, dB);
            if pi == 1 || pi == 4
                xl = ax5(ai).XLim; yl = ax5(ai).YLim;
                txts = findall(ax5(ai), 'Type', 'text');
                for ti = 1:numel(txts)
                    strV = string(txts(ti).String);
                    if any(strlength(strV) > 0) && txts(ti).Units == "data"
                        fig5TxtTotal = fig5TxtTotal + 1;
                        pos = txts(ti).Position;
                        if pos(1) >= xl(1) && pos(1) <= xl(2) && pos(2) >= yl(1) && pos(2) <= yl(2)
                            fig5TxtInFrame = fig5TxtInFrame + 1;
                        end
                    end
                end
            end
            if pi == 4
                dispUpd = zeros(4, 2);
                for tj = 1:2
                    for mi = 1:4
                        hT = findall(ax5(ai), 'Type', 'text', 'Tag', sprintf('UpdateCount_%d_%d', mi, tj));
                        dispUpd(mi, tj) = str2double(hT.String);
                    end
                end
                fig5UpdDiff = max(abs(dispUpd - rawUpd5), [], 'all');
            end
        end
    end
end
close(f5);

% Full terminology + font scan across all 5 .fig files (EXCLUDING hidden Tag/UserData, checking all visible strings)
figForbiddenTotal = 0;
nonTimesAxes = 0;
for k = 1:5
    fk = openfig(fullfile(figDir, figNames(k) + ".fig"), 'invisible');
    allH = reshape(findall(fk), 1, []);
    for h = allH
        if isa(h, 'matlab.graphics.axis.Axes') && ~strcmpi(h.FontName, 'Times New Roman')
            nonTimesAxes = nonTimesAxes + 1;
        end
        for prop = {'String', 'XTickLabel', 'YTickLabel', 'DisplayName'}
            if isprop(h, prop{1})
                val = h.(prop{1});
                if ischar(val) || isstring(val) || iscellstr(val)
                    sLow = lower(string(val));
                    figForbiddenTotal = figForbiddenTotal + nnz(contains(sLow, "v2.5") | contains(sLow, "legacy") | contains(sLow, "round10"));
                end
            end
        end
    end
    close(fk);
end

% Check Table III & Table text terminology
T3 = readtable(fullfile(tblDir, 'Table3_Stress_Timing_Comparison.csv'), 'TextType', 'string');
t3HasTimingSrc = ismember('TimingSource', T3.Properties.VariableNames) && all(T3.VehStep_P95_ms > 100) && all(T3.ExceedsSamplePeriod);
mdText = lower(string(fileread(fullfile(tblDir, 'PAPER_TABLES_1_TO_4.md'))));
texText = lower(string(fileread(fullfile(tblDir, 'PAPER_TABLES_1_TO_4.tex'))));
tblForbiddenMd = nnz(contains(splitlines(mdText), "v2.5") | contains(splitlines(mdText), "legacy") | contains(splitlines(mdText), "round10"));
tblForbiddenTex = nnz(contains(splitlines(texText), "v2.5") | contains(splitlines(texText), "legacy") | contains(splitlines(texText), "round10"));

fprintf('Fig5 barMaxDiff=%.3e, updDiff=%g (TPF=[%s], TPLF=[%s]), dataTxtInFrame=%d/%d\n', ...
    fig5MaxDiff, fig5UpdDiff, num2str(rawUpd5(:,1)'), num2str(rawUpd5(:,2)'), fig5TxtInFrame, fig5TxtTotal);
fprintf('All 5 .fig: forbiddenTerms=%d, nonTimesAxes=%d | Table3 honest=%d | Tables MD/TEX legacy lines=%d/%d\n', ...
    figForbiddenTotal, nonTimesAxes, t3HasTimingSrc, tblForbiddenMd, tblForbiddenTex);
report.gate8_9 = struct('fig5MaxDiff', fig5MaxDiff, 'fig5UpdDiff', fig5UpdDiff, ...
    'fig5TxtInFrame', fig5TxtInFrame, 'fig5TxtTotal', fig5TxtTotal, ...
    'figForbidden', figForbiddenTotal, 'nonTimesAxes', nonTimesAxes, ...
    't3Honest', t3HasTimingSrc, 'tblLegacyLinesMd', tblForbiddenMd, 'tblLegacyLinesTex', tblForbiddenTex);

save(fullfile(outAuditDir, 'Independent_5Fig_Audit.mat'), 'report');
fprintf('\n=== INDEPENDENT 5-FIG AUDIT COMPLETED ===\n');
end

function P = get_pos(S)
if isfield(S, 'Position'), P = S.Position; else, P = S.Postion; end
end

function gaps = platoon_gaps_local(S)
P = get_pos(S);
gaps = [S.x0(:) - P(:, 1), P(:, 1:end-1) - P(:, 2:end)];
end

function ed = calc_ed(S)
ed = platoon_gaps_local(S) - S.d;
end

function ev = calc_ev(S)
ev = S.Velocity - S.v0(:);
end
