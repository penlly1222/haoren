function tests = TestCLGAV25Section3Acceptance
% TestCLGAV25Section3Acceptance Section 3 A-F acceptance tests for CLGA V2.5:
%   1) Active terminal projection in BOTH TPF and TPLF + multi-eps KKT vs FD
%      + terminal-direction ablation (disableTerminalGrad=true)
%   2) Active state-dependent safety intervention (safety_upper_active,
%      uCmd ~= uApplied, nonzero DuApplied) in BOTH TPF and TPLF + multi-eps KKT vs FD
%   3) enableUpdate=true commissioning with interior c0=0.5 & documented tauQ,
%      verifying cAfter ~= cBefore and exact propagation into next window Running & Terminal
%   4) Freeze & recovery rules: gate closed full window, insufficient valid samples,
%      invalid gradient (plant perturbation), soft recovery from c=0, and
%      upstream broadcast-failure -> miss -> recovery -> window reopen.
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
testDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(fileparts(testDir));
addpath(projectRoot, '-begin');
SetupPaths();
testCase.TestData.projectRoot = projectRoot;
testCase.TestData.paramFile = fullfile(projectRoot, 'Parameters', 'PlatoonParameter_15veh_T18.mat');
end

function testS1ActiveProjectionMultiEpsBothTopologies(testCase)
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>

scenProj = struct( ...
    'attack_type', "data_bias", ...
    'attack_edges', [3, 1], ...
    'attack_starts', 0.4, ...
    'attack_ends', 1.2, ...
    'attack_type_by_edge', "data_bias", ...
    'attack_pulses', struct('start_time', 0.4, 'end_time', 1.2, 'data_scale', 12.0, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
    'half_open_attack_intervals', true);

opts = struct( ...
    'enabled', true, 'enableUpdate', false, ...
    'initialAuthorization', 0.5, 'Qfb', diag([18, 4]), 'rhoSens', 0.8, ...
    'windowLength', 6, 'minValidSamples', 3, 'Num_step_override', 9, ...
    'resetWindowOnModeChange', false, 'projFdEps', 1e-4, ...
    'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);

for topo = ["TPF", "TPLF"]
    if topo == "TPF"
        [sumP, fP] = SimulateTPF(scenProj, tmpDir, 's1_tpf', false, "proposed", true, ...
            testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), opts);
    else
        [sumP, fP] = SimulateTPLFProposed(scenProj, tmpDir, 's1_tplf', false, true, ...
            testCase.TestData.paramFile, [], struct(), opts);
    end
    S = load(fP);
    verifyGreaterThan(testCase, sumP.projection_count, 0);
    wRec = S.clga_results.window_records{3}{1};
    s0 = wRec.snapshot.startStep; s1 = s0 + wRec.windowLengthActual - 1;
    verifyGreaterThan(testCase, sum(S.terminal_projection_used_history(s0:s1, 3)), 0);
    verifyLessThan(testCase, max(S.clga_results.proj_res_eq_hist(s0:s1, 3)), opts.projFdEps);

    rep = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, S.clga_options, ...
        struct('computeFD', true, 'computeLayerBreakdown', true, 'fdEpsList', [1e-3, 1e-4, 1e-5]));
    verifyTrue(testCase, all(rep.edgeGradValid));
    verifyEqual(testCase, rep.conditionalLoss, wRec.conditionalLoss, 'AbsTol', 1e-12);

    % Verify KKT vs FD across multi-step epsilon grid (eps=1e-3 and 1e-4 stable plateau)
    for m = 1:2
        qK = rep.q_KKT(m);
        for ee = [1, 2]
            qF = rep.fdReport.perEdge(m).qFD(ee);
            tol = 1e-4 + 2e-3 * max(abs(qK), abs(qF));
            verifyLessThanOrEqual(testCase, abs(qK - qF), tol);
        end
    end

    % Verify terminal-direction ablation (disableTerminalGrad=true) causes measurable discrepancy
    optsNT = S.clga_options; optsNT.disableTerminalGrad = true;
    repNT = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, optsNT, struct('computeFD', false));
    verifyGreaterThan(testCase, max(abs(rep.q_KKT - repNT.q_KKT)), 1e-3);
end
end

function testS2ActiveSafetyInterventionMultiEpsBothTopologies(testCase)
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>

for topo = ["TPF", "TPLF"]
    if topo == "TPF"
        % Use moderate bias (0.75) so early steps are interior (Sx~=0) before safety_upper_active triggers!
        % dMinVal aligned with physics-consistent predecessor rolling+aero-drag envelope (-0.14 m shift)
        dataScale = 0.75;
        dMinVal = 17.66;
    else
        dataScale = 1.50;
        dMinVal = 17.43;
    end
    scenSafe = struct( ...
        'attack_type', "data_bias", ...
        'attack_edges', [3, 1], ...
        'attack_starts', 0.1, ...
        'attack_ends', 1.5, ...
        'attack_type_by_edge', "data_bias", ...
        'attack_pulses', struct('start_time', 0.1, 'end_time', 1.5, 'data_scale', dataScale, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
        'half_open_attack_intervals', true);

    opts = struct( ...
        'enabled', true, 'enableUpdate', false, ...
        'initialAuthorization', 0.5, 'Qfb', diag([18, 4]), 'rhoSens', 0.8, ...
        'dMin', dMinVal, 'safetyHorizon', 8, 'leadWorstBrake', -6.0, ...
        'windowLength', 6, 'minValidSamples', 3, 'Num_step_override', 10, ...
        'resetWindowOnModeChange', false, ...
        'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);

    if topo == "TPF"
        [~, fS] = SimulateTPF(scenSafe, tmpDir, 's2_tpf', false, "proposed", true, ...
            testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), opts);
    else
        [~, fS] = SimulateTPLFProposed(scenSafe, tmpDir, 's2_tplf', false, true, ...
            testCase.TestData.paramFile, [], struct(), opts);
    end
    S = load(fS);
    wRec = S.clga_results.window_records{3}{1};
    s0 = wRec.snapshot.startStep; s1 = s0 + wRec.windowLengthActual - 1;
    modesV3 = S.clga_results.safety_mode_hist(s0:s1, 3);
    verifyTrue(testCase, any(modesV3 == "safety_upper_active"), ...
        sprintf('%s did not trigger safety_upper_active (modes=%s)', char(topo), strjoin(modesV3', ',')));

    idxAct = find(modesV3 == "safety_upper_active", 1, 'first');
    stepAct = s0 + idxAct - 1;
    verifyGreaterThan(testCase, abs(S.clga_results.uCmd_hist(stepAct, 3) - S.clga_results.uApplied_hist(stepAct, 3)), 50.0);
    % Verify plant state and MAT U used actual uApplied, not uCmd
    verifyEqual(testCase, S.U(stepAct, 3), S.clga_results.uApplied_hist(stepAct, 3), 'AbsTol', 1e-12);

    rep = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, S.clga_options, ...
        struct('computeFD', true, 'computeLayerBreakdown', true, 'fdEpsList', [1e-3, 1e-4, 1e-5]));
    verifyTrue(testCase, all(rep.edgeGradValid));
    verifyEqual(testCase, rep.conditionalLoss, wRec.conditionalLoss, 'AbsTol', 1e-12);
    % Confirm nonzero state-dependent safety boundary derivative DuApplied ~= 0 on active step!
    dAct = rep.nominalBranch.diffRecs{idxAct};
    verifyGreaterThan(testCase, max(abs(dAct.DuApplied)), 1e-2);

    for m = 1:2
        qK = rep.q_KKT(m);
        pe = rep.fdReport.perEdge(m);
        nCentralPass = 0;
        for ee = [1, 2, 3]
            qF = pe.qFD(ee);
            if pe.scheme(ee) == "central"
                tol = 1e-4 + 2e-3 * max(abs(qK), abs(qF));
                verifyLessThanOrEqual(testCase, abs(qK - qF), tol);
                nCentralPass = nCentralPass + 1;
            elseif pe.scheme(ee) == "onesided_right_branch_guard" || pe.scheme(ee) == "onesided_left_branch_guard"
                % One-sided branch-guarded FD carries O(eps) truncation error at larger eps
                tol1 = 1e-3 + 1e-2 * max(abs(qK), abs(qF));
                verifyLessThanOrEqual(testCase, abs(qK - qF), tol1);
            end
        end
        % Require at least the two smaller steps (eps=1e-4, 1e-5) to stay on the central branch
        verifyGreaterThanOrEqual(testCase, nCentralPass, 2);
    end
end
end

function testS3EnableUpdateAndNextWindowPropagation(testCase)
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>

scenUpd = struct( ...
    'attack_type', "data_bias", ...
    'attack_edges', [3, 1], ...
    'attack_starts', 0.1, ...
    'attack_ends', 2.5, ...
    'attack_type_by_edge', "data_bias", ...
    'attack_pulses', struct('start_time', 0.1, 'end_time', 2.5, 'data_scale', 0.5, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
    'half_open_attack_intervals', true);

% Commissioning parameters explicitly documented: interior c0=0.5, commissioning tauQ=1e-4
opts = struct( ...
    'enabled', true, 'enableUpdate', true, ...
    'initialAuthorization', 0.5, 'chiCap', 1.0, ...
    'windowLength', 6, 'minValidSamples', 4, ...
    'learningRate', 50.0, 'tauQ', 1e-4, 'deltaMax', 0.15, ...
    'Qfb', diag([18, 4]), 'rhoSens', 0.8, 'Num_step_override', 22);

for topo = ["TPF", "TPLF"]
    if topo == "TPF"
        [~, fU] = SimulateTPF(scenUpd, tmpDir, 's3_tpf', false, "proposed", true, ...
            testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), opts);
    else
        [~, fU] = SimulateTPLFProposed(scenUpd, tmpDir, 's3_tplf', false, true, ...
            testCase.TestData.paramFile, [], struct(), opts);
    end
    S = load(fU);
    wList = S.clga_results.window_records{3};
    anyUpdatedAndPropagated = false;
    for ww = 1:(numel(wList) - 1)
        w = wList{ww};
        if any(abs(w.cAfter - w.cBefore) > 1e-4)
            nextStep = wList{ww + 1}.snapshot.startStep;
            cNext = [S.clga_results.c_hist(nextStep, 3, 2), S.clga_results.c_hist(nextStep, 3, 1)];
            wRun  = [S.clga_results.w_run_hist(nextStep, 3, 2), S.clga_results.w_run_hist(nextStep, 3, 1)];
            wTer  = [S.clga_results.w_ter_hist(nextStep, 3, 2), S.clga_results.w_ter_hist(nextStep, 3, 1)];
            lamR  = [S.lambda_run_history(nextStep, 3, 2), S.lambda_run_history(nextStep, 3, 1)];
            lamT  = [S.lambda_term_history(nextStep, 3, 2), S.lambda_term_history(nextStep, 3, 1)];
            gateV = [S.clga_results.gate_hist(nextStep, 3, 2), S.clga_results.gate_hist(nextStep, 3, 1)];
            verifyEqual(testCase, cNext, w.cAfter, 'AbsTol', 1e-12);
            verifyEqual(testCase, wRun, lamR .* gateV .* w.cAfter, 'AbsTol', 1e-12);
            verifyEqual(testCase, wTer, lamT .* gateV .* w.cAfter, 'AbsTol', 1e-12);
            verifyEqual(testCase, wList{ww + 1}.cBefore, w.cAfter, 'AbsTol', 1e-12);
            anyUpdatedAndPropagated = true;
        end
    end
    verifyTrue(testCase, anyUpdatedAndPropagated, ...
        sprintf('%s did not produce a cAfter~=cBefore update propagated to next window.', char(topo)));
end
end

function testS4FreezeRecoveryAndBroadcastOutageReopen(testCase)
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>

baseOpts = struct( ...
    'enabled', true, 'enableUpdate', true, ...
    'initialAuthorization', 0.5, 'chiCap', 1.0, ...
    'windowLength', 6, 'minValidSamples', 4, ...
    'learningRate', 50.0, 'tauQ', 0.0, 'deltaMax', 0.15, ...
    'Qfb', diag([18, 4]), 'rhoSens', 0.8);

% 4a) Gate closed across entire window -> c preserved on closed edge
scenLoss = struct('attack_type', "packet_loss", 'attack_edges', [3, 1], ...
    'attack_starts', 0.0, 'attack_ends', 1.5, 'attack_type_by_edge', "packet_loss", ...
    'attack_pulses', struct('start_time', 0.0, 'end_time', 1.5, 'data_scale', 1.0, 'physics_scale', 1.0, 'attack_type', "packet_loss"), ...
    'half_open_attack_intervals', true);
optsA = baseOpts; optsA.Num_step_override = 10;
[~, fA] = SimulateTPF(scenLoss, tmpDir, 's4a', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsA);
SA = load(fA);
wA = SA.clga_results.window_records{3}{1};
verifyEqual(testCase, wA.gateOpenCount(2), 0);
verifyEqual(testCase, wA.cAfter(2), wA.cBefore(2), 'AbsTol', 1e-12);
verifyEqual(testCase, wA.frozenReason(2), "gate_closed_full_window");

% 4b) Insufficient valid samples -> all edges preserved
optsB = baseOpts; optsB.windowLength = 10; optsB.minValidSamples = 6; optsB.Num_step_override = 5;
[~, fB] = SimulateTPF(struct('attack_type', "none"), tmpDir, 's4b', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsB);
SB = load(fB);
wB = SB.clga_results.window_records{3}{1};
verifyLessThan(testCase, wB.validSampleCount, optsB.minValidSamples);
verifyEqual(testCase, wB.cAfter, wB.cBefore, 'AbsTol', 1e-12);
verifyTrue(testCase, all(wB.frozenReason == "insufficient_valid_samples"));

% 4c) Invalid gradient (model disturbance breaks r_pred <= tauPred) -> preserved while control/loss logged
% Align egoDisturbAccelMax with injected plantDisturbAccel so safety envelope check passes while r_pred > tauPred freezes learning
optsC = baseOpts; optsC.plantDisturbAccel = 0.5; optsC.egoDisturbAccelMax = 0.5; optsC.Num_step_override = 9;
[~, fC] = SimulateTPF(struct('attack_type', "none"), tmpDir, 's4c', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsC);
SC = load(fC);
wC = SC.clga_results.window_records{3}{1};
verifyFalse(testCase, any(wC.edgeGradValid));
verifyEqual(testCase, wC.cAfter, wC.cBefore, 'AbsTol', 1e-12);
verifyTrue(testCase, all(wC.frozenReason == "edge_gradient_invalid"));
verifyTrue(testCase, all(isfinite(SC.clga_results.task_loss_hist(2:end, 3))));

% 4d) Soft recovery from c=0 when gate=1 and valid negative right-derivative exists
optsD = baseOpts; optsD.initialAuthorization = 0.0; optsD.tauQ = 1e-4; optsD.Num_step_override = 16;
[~, fD] = SimulateTPF(struct('attack_type', "none"), tmpDir, 's4d', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsD);
SD = load(fD);
wD2 = SD.clga_results.window_records{3}{2};
verifyGreaterThan(testCase, max(wD2.cAfter), 0.01);

% 4e) Section 3C outage -> neighbor misses broadcast -> recovery -> window reopen
% Trigger temporary zero-anchor loss on V2 at t in [0.4, 0.7) (occlude V2<-V1 radar & drop V0 for V2)
% with fallbackTerminalStrategy="none", so V2 broadcastValid=false -> V3 sees gate=0 -> then V2 recovers & V3 reopens window!
optsE = baseOpts;
optsE.fallbackTerminalStrategy = "none";
optsE.occlusionSchedule = struct('receiver', 2, 'sender', 1, 't_start', 0.4, 't_end', 0.7);
optsE.v0AvailableSchedule = struct('vehicle', 2, 't_start', 0.4, 't_end', 0.7, 'available', false);
optsE.Num_step_override = 18;
[~, fE] = SimulateTPF(struct('attack_type', "none"), tmpDir, 's4e', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsE);
SE = load(fE);
% V2 loses broadcast during t=[0.4, 0.7) (steps 5..7), so V3 misses V2's broadcast at steps 6..8, then recovers!
verifyTrue(testCase, any(~SE.clga_results.broadcast_valid_hist(5:8, 2)));
verifyTrue(testCase, any(SE.clga_results.gate_hist(6:9, 3, 2) == 0));
verifyTrue(testCase, all(SE.clga_results.broadcast_valid_hist(12:end, 2)));
verifyTrue(testCase, all(SE.clga_results.gate_hist(13:end, 3, 2) == 1));
verifyTrue(testCase, all(isfinite(SE.Position(:))) && all(isfinite(SE.Velocity(:))));
verifyGreaterThanOrEqual(testCase, numel(SE.clga_results.window_records{3}), 3); % Window reopened cleanly!
end
