classdef TestRAADCommonPlatformFig6 < matlab.unittest.TestCase
    % Verification suite for the standalone Fig. 6 common-platform RAAD-DMPC
    % (adapted from Gao et al., 2026) comparison pipeline.

    properties
        RootDir
        OutDir
        SummaryTbl
    end

    methods (TestClassSetup)
        function setupPaths(testCase)
            testDir = fileparts(mfilename('fullpath'));
            testCase.RootDir = fileparts(fileparts(testDir));
            addpath(testCase.RootDir);
            SetupPaths();
            addpath(fullfile(testCase.RootDir, 'Comparison', 'RAAD_2026'));
            testCase.OutDir = fullfile(testCase.RootDir, 'results_clga_v25', 'paper_fig6_raad_20261206');
            csvPath = fullfile(testCase.OutDir, 'tables', 'Table_Fig6_RAAD2026_Summary.csv');
            testCase.assertTrue(isfile(csvPath), sprintf('Missing Fig. 6 summary CSV: %s', csvPath));
            testCase.SummaryTbl = readtable(csvPath, 'TextType', 'string');
        end
    end

    methods (Test)
        function testGate1NoAttackStabilityAndEqualReduction(testCase)
            T = testCase.SummaryTbl;
            orig = T(T.Scenario == "NoAttack" & T.Method == "Original DMPC", :);
            raad = T(T.Scenario == "NoAttack" & T.Method == "RAAD-DMPC (adapted)", :);
            testCase.verifyEqual(height(orig), 1);
            testCase.verifyEqual(height(raad), 1);
            % Exact reduction to Zheng Original DMPC on NoAttack
            testCase.verifyEqual(orig.MaxAbsEd_m, 0.19709524, 'AbsTol', 1e-4);
            testCase.verifyEqual(orig.J_fix20_x1e3, 1.2936, 'AbsTol', 5e-3);
            testCase.verifyEqual(orig.SolverFailCnt, 0);
            % Gate 1: RAAD-DMPC (adapted) stable, zero-fail, zero-collision
            testCase.verifyEqual(raad.Collision, 0);
            testCase.verifyEqual(raad.SolverFailCnt, 0);
            testCase.verifyLessThan(raad.MaxAbsEd_m, 0.25);
            testCase.verifyLessThan(raad.J_fix20_x1e3, 1.5);
            testCase.verifyGreaterThan(raad.AvgW_DirectPred, 0.52);
            testCase.verifyLessThan(raad.AvgW_DirectPred, 0.62);
        end

        function testGate2EarlyPacketLossFairness(testCase)
            T = testCase.SummaryTbl;
            orig = T(T.Scenario == "EarlyPacketLoss" & T.Method == "Original DMPC", :);
            raad = T(T.Scenario == "EarlyPacketLoss" & T.Method == "RAAD-DMPC (adapted)", :);
            clga = T(T.Scenario == "EarlyPacketLoss" & T.Method == "CLGA-ZT-DMPC", :);
            testCase.verifyEqual(raad.Collision, 0);
            testCase.verifyEqual(raad.SolverFailCnt, 0);
            testCase.verifyLessThan(raad.MaxAbsEd_m, orig.MaxAbsEd_m * 0.60);
            testCase.verifyLessThan(raad.Ed_RMS_m, orig.Ed_RMS_m * 0.45);
            testCase.verifyLessThan(raad.J_fix20_x1e3, orig.J_fix20_x1e3 * 0.50);
            testCase.verifyLessThan(raad.AvgW_DroppedEdge, 0.01);
            testCase.verifyEqual(clga.SolverFailCnt, 0);
            testCase.verifyLessThan(clga.J_fix20_x1e3, raad.J_fix20_x1e3);
            testCase.verifyLessThan(clga.J_fix20_x1e3, orig.J_fix20_x1e3 * 0.50);

            % Verify cumulative unified task-loss curve in Fig. 6(a): CLGA <= RAAD everywhere
            % and terminal values match Table_Fig6_RAAD2026_Summary.csv to < 1e-12
            cumFun = @(S) localCumLoss(S);
            cOrig = cumFun(load(char(orig.MatFile)));
            cRaad = cumFun(load(char(raad.MatFile)));
            cClga = cumFun(load(char(clga.MatFile)));
            testCase.verifyTrue(all(cClga(2:end) < cRaad(2:end)));
            testCase.verifyEqual(cOrig(end), orig.J_fix20_x1e3, 'AbsTol', 1e-12);
            testCase.verifyEqual(cRaad(end), raad.J_fix20_x1e3, 'AbsTol', 1e-12);
            testCase.verifyEqual(cClga(end), clga.J_fix20_x1e3, 'AbsTol', 1e-12);
        end

        function testGate3MechanismContrastAndAttackMargins(testCase)
            T = testCase.SummaryTbl;
            % SlowDrift_Combined edge-weight mechanism verification (spaced T=30s)
            spacedDir = fullfile(testCase.RootDir, 'results_clga_v25', ...
                'paper_5fig_compact_20261205', 'slowdrift_spaced_t30');
            S_raad = load(fullfile(spacedDir, 'N20_TPF_SlowDriftSpacedT30_RAAD_Adapted.mat'));
            S_clga = load(fullfile(spacedDir, 'N20_TPF_SlowDriftSpacedT30_GroupD_CLGADPF.mat'));
            % Packet-loss edge 10<-9 during [4.5, 6.0) s (steps 46..60)
            wRaadPL = S_raad.attention_weight_hist(46:60, 10, 9);
            wr = S_clga.clga_results.w_run_hist;
            wClgaPL = wr(46:60, 10, 9) ./ max(wr(46:60, 10, 9) + wr(46:60, 10, 8), 1e-12);
            testCase.verifyLessThan(min(wRaadPL), 0.01);
            testCase.verifyLessThan(min(wClgaPL), 0.01);
            % Unobservable two-hop slow-drift FDI edge 6<-4 (Fig. 6b, matching Fig. 2)
            wRaad64 = S_raad.attention_weight_hist(2:end, 6, 4);
            wClga64 = wr(2:end, 6, 4) ./ max(wr(2:end, 6, 4) + wr(2:end, 6, 5), 1e-12);
            testCase.verifyTrue(all(S_clga.clga_results.gate_hist(2:end, 6, 4) == 1));
            testCase.verifyLessThan(max(wRaad64) - min(wRaad64), 0.01);
            testCase.verifyEqual(mean(wRaad64), 0.431, 'AbsTol', 0.005);
            testCase.verifyEqual(wClga64(1), 0.50, 'AbsTol', 0.01);
            testCase.verifyLessThan(wClga64(end), 0.285);
            % Zero-delay Mixed FDI edge 18<-17 during [8.5, 10.5) s (steps 86..105)
            wRaadFDI = S_raad.attention_weight_hist(86:105, 18, 17);
            wClgaFDI = wr(86:105, 18, 17) ./ max(wr(86:105, 18, 17) + wr(86:105, 18, 16), 1e-12);
            testCase.verifyGreaterThan(mean(wRaadFDI), 0.50);
            testCase.verifyLessThan(min(wClgaFDI), 0.05);

            % Attack task-loss margins
            sdRaad = T(T.Scenario == "SlowDrift_Combined" & T.Method == "RAAD-DMPC (adapted)", :);
            sdClga = T(T.Scenario == "SlowDrift_Combined" & T.Method == "CLGA-ZT-DMPC", :);
            fdiRaad = T(T.Scenario == "Formal_FDI_Mixed" & T.Method == "RAAD-DMPC (adapted)", :);
            fdiClga = T(T.Scenario == "Formal_FDI_Mixed" & T.Method == "CLGA-ZT-DMPC", :);
            testCase.verifyLessThan(sdClga.J_fix20_x1e3, sdRaad.J_fix20_x1e3 * 0.20);
            testCase.verifyLessThan(fdiClga.J_fix20_x1e3, fdiRaad.J_fix20_x1e3 * 0.10);
            testCase.verifyEqual(sdClga.SolverFailCnt, 0);
            testCase.verifyEqual(fdiClga.SolverFailCnt, 0);
        end

        function testSummaryCSVIndependentRecomputationAndFig6Audit(testCase)
            T = testCase.SummaryTbl;
            testCase.verifyEqual(height(T), 12);
            maxDiff = 0;
            for k = 1:height(T)
                M = SummarizeCLGAExperimentMetrics(char(T.MatFile(k)), char(T.Method(k)), NaN);
                diffs = [ ...
                    abs(T.MaxAbsEd_m(k) - M.Ed_Peak), ...
                    abs(T.MaxAbsEv_mps(k) - M.Ev_Peak), ...
                    abs(T.Ed_RMS_m(k) - M.Ed_RMS), ...
                    abs(T.DeltaU_RMS_Nm(k) - M.DeltaU_RMS), ...
                    abs(T.J_fix20_x1e3(k) - 1e3 * M.CommonTaskLoss_Fix20), ...
                    abs(T.MinSpacing_m(k) - M.MinSpacing_m), ...
                    abs(T.SolverFailCnt(k) - M.SolverFail)];
                maxDiff = max(maxDiff, max(diffs));
            end
            testCase.verifyLessThan(maxDiff, 1e-12);

            figOut = PlotCLGAFig6RAADComparison('paper_fig6_raad_20261206', true);
            C = figOut.checks;
            testCase.verifyTrue(C.Passed);
            testCase.verifyEqual(C.Panels, 4);
            testCase.verifyEqual(C.Insets, 0);
            testCase.verifyEqual(C.MaxAbsDiff, 0);
            testCase.verifyEqual(C.ForbiddenTerms, 0);
            testCase.verifyEqual(C.NonTimesAxes, 0);
            testCase.verifyEqual(C.BoldObjects, 0);
            testCase.verifyEqual(C.BoxedLegends, 0);
            testCase.verifyEqual(C.VerticalGridAxes, 0);
        end
    end
end

function cLoss = localCumLoss(S)
if isfield(S, 'Position'), p = S.Position; else, p = S.Postion; end
v = S.Velocity;
idx = 2:size(p, 1);
gaps = [S.x0(:) - p(:, 1), p(:, 1:end-1) - p(:, 2:end)];
eD = gaps(idx, :) - S.d;
eV = [S.v0(idx), v(idx, 1:end-1)] - v(idx, :);
du = [S.U(2, :) - S.Torque(1, :); diff(S.U(idx, :), 1, 1)];
stepMean = mean((eD / 20.0).^2 + (eV / 5.0).^2 + 0.1 * (du / 1000.0).^2, 2, 'omitnan');
cLoss = [0; 1e3 * cumsum(stepMean) / numel(idx)];
end
