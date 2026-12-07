function tests = TestCLGAV25Round2Regressions
% TestCLGAV25Round2Regressions Targeted regression tests for Round 2 fixes:
%   1) CTH local fallback option (fallbackTimeHeadway=0.8): Running/Terminal/
%      gradient/KKT-vs-FD agreement + short revocation under c=0 and forceCloseCommGate=true
%   2) Disturbance-envelope certification alignment (Task 2):
%      assert error when plantDisturbAccel > egoDisturbAccelMax, pass when aligned,
%      and verify tighter FilterCLGAInput certification bound under larger egoDisturbAccelMax
%   3) Branch-aware terminal directional FD & Replay branch guard (Task 3A):
%      - S1 TPLF edge (3,1) multi-eps verification + projection statuses/residuals
%      - Synthetic P0<->P1 boundary crossing in DifferentiateCLGAStep -> onesided verified
%      - One-sided direction mismatch freeze vs c=0 right-sided soft recovery
%   4) Actual-gate hysteresis window truncation & reopen (Task 3B):
%      continuous packets (packetReceived=1), unchanged observability (obsAvail=1),
%      hysteresis gate 1->0->1 triggers "gate_transition_truncated" before new window,
%      exact startStep & new-window c propagation, single T_hist advance per step,
%      and exact ReplayCLGAWindow reproducibility.
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
testDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(fileparts(testDir));
addpath(projectRoot, '-begin');
SetupPaths();
testCase.TestData.projectRoot = projectRoot;
testCase.TestData.paramFile = fullfile(projectRoot, 'Parameters', 'PlatoonParameter_15veh_T18.mat');
testCase.TestData.regressionFixture = load(fullfile(testDir, 'fixtures', 'CLGAV25_RegressionWindows.mat'));
end

function testCTHFallbackCostGradKKTAndRevocation(testCase)
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>

% A) Short TPF run with h_fb=0.8 and interior c0=0.5 -> verify exact analytical gradient
%    AND closed-loop KKT vs multi-eps FD match with CTH fallback active
optsCth = struct( ...
    'enabled', true, 'enableUpdate', false, ...
    'initialAuthorization', 0.5, 'Qfb', diag([40, 4]), 'rhoSens', 0.8, ...
    'fallbackTimeHeadway', 0.8, 'fallbackNominalSpeed', 20.0, ...
    'windowLength', 6, 'minValidSamples', 3, 'Num_step_override', 9, ...
    'resetWindowOnModeChange', false, ...
    'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);
scenBias = struct( ...
    'attack_type', "data_bias", 'attack_edges', [3, 1], ...
    'attack_starts', 0.1, 'attack_ends', 1.5, 'attack_type_by_edge', "data_bias", ...
    'attack_pulses', struct('start_time', 0.1, 'end_time', 1.5, 'data_scale', 0.4, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
    'half_open_attack_intervals', true);
[~, fCth] = SimulateTPF(scenBias, tmpDir, 'cth_kkt', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsCth);
S = load(fCth);
wRec = S.clga_results.window_records{3}{1};
rep = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, S.clga_options, ...
    struct('computeFD', true, 'fdEpsList', [1e-3, 1e-4, 1e-5]));
verifyTrue(testCase, all(rep.edgeGradValid));
verifyEqual(testCase, rep.conditionalLoss, wRec.conditionalLoss, 'AbsTol', 1e-12);

% Check Running analytical gradient vs direct FD on step 3 costAndGradFun
st3 = rep.nominalBranch.stepRecs{3};
uTest = st3.Ustar(:);
[J0, gAna] = st3.ref.costAndGradFun(uTest);
verifyTrue(testCase, isfinite(J0));
gFd = zeros(size(uTest));
epsU = 1e-4;
for k = 1:numel(uTest)
    du = zeros(size(uTest)); du(k) = epsU;
    gFd(k) = (st3.ref.costAndGradFun(uTest + du) - st3.ref.costAndGradFun(uTest - du)) / (2 * epsU);
end
verifyLessThanOrEqual(testCase, norm(gAna - gFd, inf), 1e-4 * max(1, norm(gAna, inf)));

% Check KKT vs closed-loop FD under CTH fallback
for m = 1:2
    qK = rep.q_KKT(m);
    pe = rep.fdReport.perEdge(m);
    for ee = [1, 2]
        verifyEqual(testCase, pe.scheme(ee), "central");
        tol = 1e-4 + 2e-3 * max(abs(qK), abs(pe.qFD(ee)));
        verifyLessThanOrEqual(testCase, abs(qK - pe.qFD(ee)), tol);
    end
end

% B) Short revocation verification: c=0 AND forceCloseCommGate=true (with c=0.5)
for modeIdx = 1:2
    optsRev = struct( ...
        'enabled', true, 'enableUpdate', false, ...
        'fallbackTimeHeadway', 0.8, 'fallbackNominalSpeed', 20.0, ...
        'rhoSens', 1.0, 'dMin', 5.0, 'safetyHorizon', 5, 'leadWorstBrake', -6.0, ...
        'Num_step_override', 30);
    if modeIdx == 1
        optsRev.initialAuthorization = 0.0;
        optsRev.forceCloseCommGate = false;
        tag = 'cth_rev_c0';
    else
        optsRev.initialAuthorization = 0.5;
        optsRev.forceCloseCommGate = true;
        tag = 'cth_rev_gate0';
    end
    [~, fR] = SimulateTPF(struct('attack_type', "none"), tmpDir, tag, false, "proposed", true, ...
        testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsRev);
    SR = load(fR);
    rowR = SummarizeCLGAExperimentMetrics(fR, tag, 0);
    verifyFalse(testCase, rowR.Collision);
    verifyGreaterThanOrEqual(testCase, rowR.MinSpacing_m, optsRev.dMin);
    verifyEqual(testCase, rowR.SafeCnt_ProvenEmpty, 0);
    verifyTrue(testCase, all(isfinite(SR.Position), 'all') && all(isfinite(SR.Velocity), 'all'));
    % Strictly zero communication weights on both channels throughout
    wR = SR.clga_results.w_run_hist(2:end, :, :);
    wT = SR.clga_results.w_ter_hist(2:end, :, :);
    verifyEqual(testCase, max(abs(wR(isfinite(wR)))), 0, 'AbsTol', 1e-15);
    verifyEqual(testCase, max(abs(wT(isfinite(wT)))), 0, 'AbsTol', 1e-15);
    if modeIdx == 2
        gH = SR.clga_results.gate_hist(2:end, :, :);
        verifyEqual(testCase, max(abs(gH(isfinite(gH)))), 0, 'AbsTol', 1e-15);
    end
end
end

function testDisturbanceEnvelopeCertificationAlignment(testCase)
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>

distVec = zeros(15, 1);
distVec(5:10) = 0.05;

% 1) Uncertified disturbance (plantDisturbAccel > egoDisturbAccelMax) MUST throw error
optsBad = struct('enabled', true, 'enableUpdate', false, 'Num_step_override', 12, ...
    'plantDisturbAccel', distVec, 'egoDisturbAccelMax', 0.0, 'validateDisturbanceEnvelope', true);
threwExpected = false;
try
    SimulateTPF(struct('attack_type', "none"), tmpDir, 'dist_bad', false, "proposed", true, ...
        testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsBad);
catch ME
    threwExpected = strcmp(ME.identifier, 'CLGA:DisturbanceExceedsSafetyBound');
end
verifyTrue(testCase, threwExpected, 'Expected CLGA:DisturbanceExceedsSafetyBound when plantDisturbAccel > egoDisturbAccelMax.');

% 2) Certified disturbance (egoDisturbAccelMax = 0.06 >= 0.05) passes and stores declared bound
optsGood = optsBad;
optsGood.egoDisturbAccelMax = 0.06;
[~, fGood] = SimulateTPF(struct('attack_type', "none"), tmpDir, 'dist_good', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsGood);
SG = load(fGood);
verifyEqual(testCase, SG.clga_options.egoDisturbAccelMax, 0.06, 'AbsTol', 1e-12);
verifyEqual(testCase, SG.clga_options.provenance.declaredEgoDisturbAccelMax_mps2, 0.06, 'AbsTol', 1e-12);

% 3) Direct FilterCLGAInput check: larger egoDisturbAccelMax yields strictly tighter uSafeUpper & smaller certified gap
P = load(testCase.TestData.paramFile);
VT = [P.Mass(3), P.R(3), P.g, P.f, P.Eta, P.Ca(3), P.Tao(3)];
X0 = [0, 22.0, 200.0];
leadObs = struct('available', true, 'pos_obs', 7.68, 'vel_obs', 19.0, 'errorBound', [0, 0], 'leadType', "vehicle");
lb1 = P.Torquebound(3, 1); ub1 = P.Torquebound(3, 2);
o0 = CLGADefaultOptions(struct('dMin', 5.0, 'safetyHorizon', 6, 'leadWorstBrake', -6.0, 'egoDisturbAccelMax', 0.0));
o6 = CLGADefaultOptions(struct('dMin', 5.0, 'safetyHorizon', 6, 'leadWorstBrake', -6.0, 'egoDisturbAccelMax', 0.06));
s0 = FilterCLGAInput(ub1, X0, VT, 0.1, lb1, ub1, leadObs, o0);
s6 = FilterCLGAInput(ub1, X0, VT, 0.1, lb1, ub1, leadObs, o6);
verifyEqual(testCase, s0.safetyStatus, "proven_nonempty");
verifyEqual(testCase, s6.safetyStatus, "proven_nonempty");
verifyLessThan(testCase, s0.uSafeUpper, ub1);
verifyLessThan(testCase, s6.uSafeUpper, s0.uSafeUpper);

% 4) Model applicability domain check (out_of_model_domain) + V0 vs vehicle envelope coverage
%    including predecessor deceleration beyond -6.0 m/s^2 (aero drag + rolling) and negative velocity
leadOut = struct('available', true, 'pos_obs', 20.0, 'vel_obs', 65.0, 'errorBound', [0, 0], 'leadType', "vehicle");
sOut = FilterCLGAInput(0, X0, VT, 0.1, lb1, ub1, leadOut, o0);
verifyEqual(testCase, sOut.safetyStatus, "out_of_model_domain");
verifyEqual(testCase, sOut.uApplied, lb1, 'AbsTol', 1e-12);
verifyFalse(testCase, sOut.gradValid);

% Exact VehicleDynamics full-braking rollout from v=25 m/s AND from v=0.5 m/s (crosses v<0!)
oFleet = CLGADefaultOptions(struct('dMin', 5.0, 'safetyHorizon', 5, 'leadWorstBrake', -6.0, ...
    'leadRollDecel', P.g * P.f, 'leadDragCoeffMax', max(P.Ca(:) ./ P.Mass(:))));
VTLead = [P.Mass(2), P.R(2), P.g, P.f, P.Eta, P.Ca(2), P.Tao(2)];
lbLead = P.Torquebound(2, 1);
for vInitLead = [25.0, 0.5]
    pL = 50.0; vL = vInitLead; TL = lbLead;
    pAct = zeros(5, 1);
    for h = 1:5
        [pL, vL, TL] = VehicleDynamics(lbLead, 0.1, pL, vL, TL, ...
            VTLead(1), VTLead(2), VTLead(3), VTLead(4), VTLead(5), VTLead(6), VTLead(7));
        pAct(h) = pL;
    end
    loVeh = struct('available', true, 'pos_obs', 50.0, 'vel_obs', vInitLead, 'errorBound', [0, 0], 'leadType', "vehicle");
    sVeh = FilterCLGAInput(0, [0, 10, 0], VT, 0.1, lb1, ub1, loVeh, oFleet);
    verifyEqual(testCase, sVeh.safetyStatus, "proven_nonempty");
    verifyLessThanOrEqual(testCase, max(sVeh.pLeadLowerBound - pAct), 1e-12, ...
        sprintf('Vehicle lead lower bound violated actual trajectory from v0=%.1f', vInitLead));
end

% Short hard_braking closed-loop run: verify 0 V0 and 0 ordinary envelope coverage violations
optsHB = struct('enabled', true, 'enableUpdate', false, 'Num_step_override', 55, ...
    'leaderProfileOverride', "hard_braking", 'dMin', 5.0, 'safetyHorizon', 5);
[~, fHB] = SimulateTPF(struct('attack_type', "none"), tmpDir, 'hb_cov_short', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsHB);
rowHB = SummarizeCLGAExperimentMetrics(fHB, 'hb_cov_short', 0);
verifyGreaterThan(testCase, rowHB.EnvCov_CheckedV0, 0);
verifyEqual(testCase, rowHB.EnvCov_ViolV0, 0);
verifyGreaterThan(testCase, rowHB.EnvCov_CheckedOrd, 0);
verifyEqual(testCase, rowHB.EnvCov_ViolOrd, 0);

% 5) Round 4 & Round 5 Task 1: Custom leaderProfileOverride one-step position lower-bound validation
%    Sample A (counterexample): legal -4.5 m/s^2 braking speed profile, but semi-implicit
%    position x0(k+1) = x0(k) + Ts*v0(k+1) drops 0.045 m below Ts*v0(k) -> MUST throw BEFORE loop
%    under BOTH validateDisturbanceEnvelope=true AND validateDisturbanceEnvelope=false whenever
%    enableSafetyFilter=true.
Num_s = 25; Np_s = 20; Ts_s = 0.1; nTot = Num_s + Np_s;
a_cust = zeros(nTot, 1);
a_cust(6:15) = -4.5; % braking starts at k=6 (step transition 5->6)
v_cust = zeros(nTot, 1); v_cust(1) = 20.0;
x_semi = zeros(nTot, 1);
x_fwd  = zeros(nTot, 1);
for kk = 2:nTot
    v_cust(kk) = max(2.0, v_cust(kk - 1) + a_cust(kk) * Ts_s);
    x_semi(kk) = x_semi(kk - 1) + v_cust(kk) * Ts_s;     % violates Ts*v(k-1) by 0.045 m
    x_fwd(kk)  = x_fwd(kk - 1)  + v_cust(kk - 1) * Ts_s; % satisfies Forward Euler lower bound
end
profBad = struct('x0_ref', x_semi, 'v0_ref', v_cust, 'a0', a_cust(1:Num_s), ...
    'x0', x_semi(1:Num_s), 'v0', v_cust(1:Num_s));
profGood = struct('x0_ref', x_fwd, 'v0_ref', v_cust, 'a0', a_cust(1:Num_s), ...
    'x0', x_fwd(1:Num_s), 'v0', v_cust(1:Num_s));

for vdeFlag = [true, false]
    optsCustBad = struct('enabled', true, 'enableUpdate', false, 'Num_step_override', Num_s, ...
        'leaderProfileOverride', profBad, 'dMin', 5.0, 'safetyHorizon', 5, ...
        'enableSafetyFilter', true, 'v0WorstBrake', -6.0, 'validateDisturbanceEnvelope', vdeFlag);
    threwPos = false; posMsg = "";
    try
        SimulateTPF(struct('attack_type', "none"), tmpDir, sprintf('cust_v0_bad_%d', vdeFlag), false, "proposed", true, ...
            testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsCustBad);
    catch ME
        threwPos = strcmp(ME.identifier, 'CLGA:V0PositionUpdateBelowSafetyBound');
        posMsg = string(ME.message);
    end
    verifyTrue(testCase, threwPos, sprintf( ...
        'Expected CLGA:V0PositionUpdateBelowSafetyBound for semi-implicit braking x0 (validateDisturbanceEnvelope=%d).', vdeFlag));
    verifyTrue(testCase, contains(posMsg, "k=5") && contains(posMsg, "0.045000"), ...
        'Error message must report first abnormal step (k=5) and 0.045 m deficit.');

    % Sample B (compliant): IDENTICAL velocity sequence v_cust with Forward Euler x_fwd -> runs & preserves x0 verbatim
    optsCustGood = optsCustBad;
    optsCustGood.leaderProfileOverride = profGood;
    [~, fCG] = SimulateTPF(struct('attack_type', "none"), tmpDir, sprintf('cust_v0_good_%d', vdeFlag), false, "proposed", true, ...
        testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsCustGood);
    SCG = load(fCG);
    verifyEqual(testCase, SCG.x0(:), x_fwd(1:Num_s), 'AbsTol', 0, 'Caller-supplied x0 must be preserved verbatim.');
    rowCG = SummarizeCLGAExperimentMetrics(fCG, sprintf('cust_v0_good_%d', vdeFlag), 0);
    verifyGreaterThan(testCase, rowCG.EnvCov_CheckedV0, 0);
    verifyEqual(testCase, rowCG.EnvCov_ViolV0, 0);
    verifyGreaterThan(testCase, rowCG.EnvCov_CheckedOrd, 0);
    verifyEqual(testCase, rowCG.EnvCov_ViolOrd, 0);
end

% Verify V0 brake & min-speed bounds also remain enforced when enableSafetyFilter=true & validateDisturbanceEnvelope=false
optsBrakeBad = struct('enabled', true, 'enableUpdate', false, 'Num_step_override', Num_s, ...
    'leaderProfileOverride', profGood, 'dMin', 5.0, 'safetyHorizon', 5, ...
    'enableSafetyFilter', true, 'v0WorstBrake', -3.0, 'validateDisturbanceEnvelope', false);
threwBrake = false;
try
    SimulateTPF(struct('attack_type', "none"), tmpDir, 'cust_v0_brake_bad', false, "proposed", true, ...
        testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsBrakeBad);
catch ME
    threwBrake = strcmp(ME.identifier, 'CLGA:V0BrakeExceedsSafetyBound');
end
verifyTrue(testCase, threwBrake, 'Expected CLGA:V0BrakeExceedsSafetyBound even with validateDisturbanceEnvelope=false.');

optsSpeedBad = struct('enabled', true, 'enableUpdate', false, 'Num_step_override', Num_s, ...
    'leaderProfileOverride', profGood, 'dMin', 5.0, 'safetyHorizon', 5, ...
    'enableSafetyFilter', true, 'v0WorstBrake', -6.0, 'v0MinVelocity', 19.0, 'validateDisturbanceEnvelope', false);
threwSpeed = false;
try
    SimulateTPF(struct('attack_type', "none"), tmpDir, 'cust_v0_speed_bad', false, "proposed", true, ...
        testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsSpeedBad);
catch ME
    threwSpeed = strcmp(ME.identifier, 'CLGA:V0SpeedBelowSafetyBound');
end
verifyTrue(testCase, threwSpeed, 'Expected CLGA:V0SpeedBelowSafetyBound even with validateDisturbanceEnvelope=false.');

% Also check invalid length and NaN rejection before closed loop
profShort = profBad; profShort.x0 = x_fwd(1:Num_s-2);
optsShort = optsCustBad; optsShort.leaderProfileOverride = profShort;
threwLen = false;
try
    SimulateTPF(struct('attack_type', "none"), tmpDir, 'cust_v0_short', false, "proposed", true, ...
        testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsShort);
catch ME
    threwLen = strcmp(ME.identifier, 'CLGA:InvalidLeaderProfileLength');
end
verifyTrue(testCase, threwLen, 'Expected CLGA:InvalidLeaderProfileLength for truncated x0.');

profNaN = profBad; profNaN.x0 = x_fwd(1:Num_s); profNaN.x0(4) = NaN;
optsNaN = optsCustBad; optsNaN.leaderProfileOverride = profNaN;
threwNaN = false;
try
    SimulateTPF(struct('attack_type', "none"), tmpDir, 'cust_v0_nan', false, "proposed", true, ...
        testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsNaN);
catch ME
    threwNaN = strcmp(ME.identifier, 'CLGA:InvalidLeaderProfileValues');
end
verifyTrue(testCase, threwNaN, 'Expected CLGA:InvalidLeaderProfileValues for NaN in x0.');
end

function testBranchAwareTerminalFDAndOneSidedUpdateRules(testCase)
% 1) Exact P0 <-> P1 boundary crossing check on ProjectCLGATerminal
P = load(testCase.TestData.paramFile);
VT = [P.Mass(3), P.R(3), P.g, P.f, P.Eta, P.Ca(3), P.Tao(3)];
Np = 5; Ts = 0.1;
hEq = (VT(2) / VT(5)) * (VT(6) * 20.0^2 + VT(1) * VT(3) * VT(4));
X0 = [0.0, 20.0, hEq];
lb = P.Torquebound(3, 1) * ones(Np, 1);
ub = P.Torquebound(3, 2) * ones(Np, 1);
uEq = hEq * ones(Np, 1);
roEq = RolloutCLGADynamics(X0, uEq, VT, Ts, false);
roMax = RolloutCLGADynamics(X0, ub, VT, Ts, false);
clgaOpts = CLGADefaultOptions(struct('enabled', true, 'projFdEps', 1e-3, 'branchSwitchMultiStepRatio', 0.5, ...
    'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9));
yIn0 = roEq.Y_T;
yFar = [roMax.Y_T(1) + 2.0, roMax.Y_T(2) + 1.0];
% Bisect along ray yIn0 -> yFar to bracket the exact P0 <-> P1 boundary
aLo = 0.0; aHi = 1.0;
for it = 1:18
    aMid = 0.5 * (aLo + aHi);
    pMid = ProjectCLGATerminal(X0, (1 - aMid) * yIn0 + aMid * yFar, VT, Np, Ts, lb, ub, uEq, clgaOpts);
    if pMid.valid && ~pMid.projectionActive
        aLo = aMid;
    else
        aHi = aMid;
    end
end
pIn  = ProjectCLGATerminal(X0, (1 - max(0, aLo - 0.02)) * yIn0 + max(0, aLo - 0.02) * yFar, VT, Np, Ts, lb, ub, uEq, clgaOpts);
pOut = ProjectCLGATerminal(X0, (1 - min(1, aHi + 0.02)) * yIn0 + min(1, aHi + 0.02) * yFar, VT, Np, Ts, lb, ub, uEq, clgaOpts);
verifyEqual(testCase, pIn.branchSignature, "reachable_exact|P0");
verifyEqual(testCase, pOut.branchSignature, "projected_active|P1");

% 2) ReplayCLGAWindow S1 TPLF edge (3,1) branch-aware guard + projection witness metadata
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>
scenProj = struct('attack_type', "data_bias", 'attack_edges', [3, 1], 'attack_starts', 0.4, 'attack_ends', 1.2, ...
    'attack_type_by_edge', "data_bias", ...
    'attack_pulses', struct('start_time', 0.4, 'end_time', 1.2, 'data_scale', 12.0, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
    'half_open_attack_intervals', true);
optsS1 = struct('enabled', true, 'enableUpdate', false, 'initialAuthorization', 0.5, ...
    'Qfb', diag([18, 4]), 'rhoSens', 0.8, 'windowLength', 6, 'minValidSamples', 3, ...
    'Num_step_override', 9, 'resetWindowOnModeChange', false, 'projFdEps', 1e-4, ...
    'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);
[~, fS1] = SimulateTPLFProposed(scenProj, tmpDir, 's1_tplf_r2', false, true, ...
    testCase.TestData.paramFile, [], struct(), optsS1);
S1 = load(fS1);
wRec = S1.clga_results.window_records{3}{1};
rep = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, S1.clga_options, ...
    struct('computeFD', true, 'fdEpsList', [1e-3, 1e-4, 1e-5]));
verifyTrue(testCase, all(rep.edgeGradValid));
% Check projection solve statuses & witness residuals on active steps
projSteps = cellfun(@(s) s.proj.projectionActive, rep.nominalBranch.stepRecs);
verifyGreaterThan(testCase, sum(projSteps), 0);
for hh = find(projSteps)
    pr = rep.nominalBranch.stepRecs{hh}.proj;
    verifyEqual(testCase, pr.layer1Status, "projected_exact_2d");
    verifyLessThan(testCase, pr.residuals.pos, S1.clga_options.terminalTolPos);
    verifyLessThan(testCase, pr.residuals.vel, S1.clga_options.terminalTolVel);
    verifyLessThan(testCase, pr.residuals.eq, S1.clga_options.terminalTolEq);
end
% Specifically check S1 TPLF edge (3,1) (m=2): branch guard handles eps=1e-3, 1e-4 cleanly
pe31 = rep.fdReport.perEdge(2);
verifyEqual(testCase, pe31.edgeKey, [3, 1]);
for ee = 1:3
    verifyTrue(testCase, isfinite(pe31.qFD(ee)));
    verifyLessThanOrEqual(testCase, pe31.absErr(ee), 1e-4);
end

% 3) Verify c=0 right-sided soft recovery on benign (NoAttack) scenario where V2V improves loss
optsRec0 = struct('enabled', true, 'enableUpdate', true, 'initialAuthorization', 0.0, ...
    'chiCap', 1.0, 'windowLength', 6, 'minValidSamples', 4, 'learningRate', 50.0, ...
    'tauQ', 1e-4, 'deltaMax', 0.15, 'Qfb', diag([18, 4]), 'rhoSens', 0.8, 'Num_step_override', 16);
[~, fRec0] = SimulateTPF(struct('attack_type', "none"), tmpDir, 'rec0_benign', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsRec0);
SRec0 = load(fRec0);
wRec0 = SRec0.clga_results.window_records{3}{2};
verifyTrue(testCase, any(wRec0.cAfter > 0.01), ...
    'Soft recovery from c=0 must remain active when valid negative right-derivative exists.');
% Also verify on S1 TPLF (c=0, active projection): right-sided check preserves c=0 when q >= 0
optsAtt0 = optsS1; optsAtt0.initialAuthorization = 0.0; optsAtt0.enableUpdate = true;
optsAtt0.learningRate = 50.0; optsAtt0.tauQ = 1e-4; optsAtt0.deltaMax = 0.15;
repAtt0 = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, [0.0, 0.0], ...
    CLGADefaultOptions(optsAtt0, TrustParameters(), "TPLF", 15), ...
    struct('computeFD', false, 'applyUpdate', true));
verifyTrue(testCase, all(repAtt0.cAfter >= 0.0) && all(isfinite(repAtt0.cAfter)));
% Verify on S1 TPLF at c=0.5 that all active projection steps have valid right/left directional derivatives
for hh = find(projSteps)
    dRec = rep.nominalBranch.diffRecs{hh};
    verifyTrue(testCase, all(isfinite(dRec.DyStar_right), 'all') && all(isfinite(dRec.DyStar_left), 'all'));
end
end

function testHysteresisGateTruncationReopenAndSingleTrustAdvance(testCase)
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>

% Strong transient data_bias on observable edge (3,2) while packets arrive continuously (packetReceived=1)
% and radar observability stays unchanged (obsAvail=1) throughout.
scenPulse = struct( ...
    'attack_type', "data_bias", ...
    'attack_edges', [3, 2], ...
    'attack_starts', 0.4, ...
    'attack_ends', 1.4, ...
    'attack_type_by_edge', "data_bias", ...
    'attack_pulses', struct('start_time', 0.4, 'end_time', 1.4, 'data_scale', 5.0, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
    'half_open_attack_intervals', true);

optsHyst = struct( ...
    'enabled', true, ...
    'enableUpdate', true, ...
    'initialAuthorization', 0.5, ...
    'chiCap', 1.0, ...
    'windowLength', 20, ...
    'minValidSamples', 2, ...
    'learningRate', 10.0, ...
    'tauQ', 1e-4, ...
    'deltaMax', 0.15, ...
    'Qfb', diag([18, 4]), ...
    'rhoSens', 0.8, ...
    'enableHysteresisGate', true, ...
    'gateOffTrustThreshold', 0.55, ...
    'gateOnTrustThreshold', 0.75, ...
    'resetWindowOnModeChange', true, ...
    'Num_step_override', 45);

[~, fH] = SimulateTPF(scenPulse, tmpDir, 'hyst_gate', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsHyst);
S = load(fH);
ctrlIdx = 2:S.Num_step;

% 1) Packets arrive continuously and observability never changes on edge (3,2)
verifyTrue(testCase, all(S.packet_received_history(ctrlIdx, 3, 2) == 1), ...
    'Packets must arrive continuously on edge (3,2).');
verifyTrue(testCase, all(S.clga_results.obs_available_hist(ctrlIdx, 3, 2)), ...
    'Radar observability must remain unchanged on edge (3,2).');

% 2) Hysteresis gate closes (1->0) during bias pulse and reopens (0->1) after clearance
g32 = S.clga_results.gate_hist(:, 3, 2);
kClose = find(g32(2:end) == 0, 1, 'first') + 1;
verifyTrue(testCase, ~isempty(kClose) && kClose > 2, 'Hysteresis gate must close on (3,2).');
kReopenRel = find(g32((kClose+1):end) == 1, 1, 'first');
verifyTrue(testCase, ~isempty(kReopenRel), 'Hysteresis gate must reopen on (3,2) after attack clears.');
kReopen = kClose + kReopenRel;

% 3) Check window boundary records: exact startStep, closeReason == "gate_transition_truncated",
%    and new window latched c applied immediately on boundary step
wList = S.clga_results.window_records{3};
startSteps = cellfun(@(w) w.snapshot.startStep, wList);
closeReasons = string(cellfun(@(w) char(w.closeReason), wList, 'UniformOutput', false));

idxCloseWin = find(startSteps == kClose, 1, 'first');
verifyTrue(testCase, ~isempty(idxCloseWin) && idxCloseWin >= 2, ...
    sprintf('Expected new window opened at gate-close step %d (starts=%s).', kClose, mat2str(startSteps)));
verifyEqual(testCase, closeReasons(idxCloseWin - 1), "gate_transition_truncated");
verifyEqual(testCase, wList{idxCloseWin}.cBefore, wList{idxCloseWin - 1}.cAfter, 'AbsTol', 1e-12);
verifyEqual(testCase, S.clga_results.w_run_hist(kClose, 3, 2), 0, 'AbsTol', 1e-15);
verifyEqual(testCase, S.clga_results.w_ter_hist(kClose, 3, 2), 0, 'AbsTol', 1e-15);

idxReopenWin = find(startSteps == kReopen, 1, 'first');
verifyTrue(testCase, ~isempty(idxReopenWin) && idxReopenWin > idxCloseWin, ...
    sprintf('Expected new window opened at gate-reopen step %d (starts=%s).', kReopen, mat2str(startSteps)));
verifyEqual(testCase, closeReasons(idxReopenWin - 1), "gate_transition_truncated");
verifyEqual(testCase, wList{idxReopenWin}.cBefore, wList{idxReopenWin - 1}.cAfter, 'AbsTol', 1e-12);
% Verify c_hist and w_run/w_ter at kReopen use the NEW window's cBefore (= prev.cAfter)
cReopen = [S.clga_results.c_hist(kReopen, 3, 2), S.clga_results.c_hist(kReopen, 3, 1)];
verifyEqual(testCase, cReopen, wList{idxReopenWin}.cBefore, 'AbsTol', 1e-12);
wRunReopen = S.clga_results.w_run_hist(kReopen, 3, 2);
verifyEqual(testCase, wRunReopen, S.lambda_run_history(kReopen, 3, 2) * 1.0 * cReopen(1), 'AbsTol', 1e-12);

% 4) Verify T_hist advances STRICTLY ONCE per step (compare against single-step DPF recurrence)
tp = S.trust_params;
T_manual = ones(S.Num_step, 1);
for k = 2:S.Num_step
    r_dp = S.R_dp_hist(k, 3, 2);
    T_inst = 1.0 - r_dp;
    if T_inst < T_manual(k - 1)
        T_manual(k) = (1 - tp.eta_down) * T_manual(k - 1) + tp.eta_down * T_inst;
    else
        T_manual(k) = (1 - tp.eta_up) * T_manual(k - 1) + tp.eta_up * T_inst;
    end
end
verifyEqual(testCase, S.T_hist_hist(ctrlIdx, 3, 2), T_manual(ctrlIdx), 'AbsTol', 1e-12, ...
    'T_hist must advance strictly once per step (no double DPF update).');

% 5) Verify ReplayCLGAWindow reproduces conditionalLoss on truncated and reopened windows
for ww = [idxCloseWin - 1, idxCloseWin, idxReopenWin]
    w = wList{ww};
    repW = ReplayCLGAWindow(w.snapshot, w.exogTape, w.cBefore, S.clga_options, struct('computeFD', false));
    verifyEqual(testCase, repW.conditionalLoss, w.conditionalLoss, 'AbsTol', 1e-12);
end
end

function testOneSidedConflictCompatibilityAndLayer1Diagnostics(testCase)
% Round 3 Task 3 regression:
%   1) Real closed-loop window settlement (SimulateTPF -> settle_window) AND
%      ReplayCLGAWindow(..., applyUpdate=true) on S1 TPF c0=1.0:
%      - Edge 1 (3,2): winOneSidedSign=-1, q_KKT < -tauQ (wants increase -> CONFLICT)
%        => cAfter(1) == cBefore(1), frozenReason == "onesided_left_inconsistent_with_increase"
%      - Edge 2 (3,1): winOneSidedSign=-1, q_KKT > +tauQ (wants decrease -> COMPATIBLE)
%        => cAfter(2) < cBefore(2), frozenReason == ""
%   2) c=0 soft recovery under valid negative right-derivative on BOTH settle_window & replay
%   3) Layer-1 SQP exitflag, objective, residuals, explicit verificationScope,
%      and Layer-1 early-stop (projectionLayer1EarlyStop=true) objective & gradient parity
%   4) S2 branch signature includes active safety prediction horizon (@H<h*>)
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>

scenS1 = struct('attack_type', "data_bias", 'attack_edges', [3, 1], 'attack_starts', 0.4, 'attack_ends', 1.2, ...
    'attack_type_by_edge', "data_bias", ...
    'attack_pulses', struct('start_time', 0.4, 'end_time', 1.2, 'data_scale', 12.0, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
    'half_open_attack_intervals', true);

% 1) One-sided conflict (edge 1) & compatible update (edge 2) in real settle_window and ReplayCLGAWindow
optsCap = struct('enabled', true, 'enableUpdate', true, 'initialAuthorization', 1.0, 'chiCap', 1.0, ...
    'Qfb', diag([18, 4]), 'rhoSens', 0.8, 'windowLength', 6, 'minValidSamples', 3, ...
    'learningRate', 50.0, 'tauQ', 1e-4, 'deltaMax', 0.15, ...
    'Num_step_override', 9, 'resetWindowOnModeChange', false, 'projFdEps', 1e-4, ...
    'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);
[~, fCap] = SimulateTPF(scenS1, tmpDir, 's1_cap_conflict', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsCap);
SCap = load(fCap);
wCap = SCap.clga_results.window_records{3}{1};
repCap = ReplayCLGAWindow(wCap.snapshot, wCap.exogTape, wCap.cBefore, SCap.clga_options, ...
    struct('computeFD', false, 'applyUpdate', true));

verifyEqual(testCase, wCap.winOneSidedSign, [-1, -1]);
verifyEqual(testCase, repCap.winOneSidedSign, [-1, -1]);
% Edge 1 conflicts (q < -tauQ => rawStep > 0 while sign == -1) -> MUST freeze!
verifyLessThan(testCase, wCap.q_KKT(1), -optsCap.tauQ);
verifyEqual(testCase, wCap.cAfter(1), wCap.cBefore(1), 'AbsTol', 1e-12);
verifyEqual(testCase, repCap.cAfter(1), wCap.cBefore(1), 'AbsTol', 1e-12);
verifyEqual(testCase, wCap.frozenReason(1), "onesided_left_inconsistent_with_increase");
verifyEqual(testCase, repCap.updateInfo.frozenReason(1), "onesided_left_inconsistent_with_increase");
% Edge 2 is compatible (q > +tauQ => rawStep < 0 while sign == -1) -> MUST update!
verifyGreaterThan(testCase, wCap.q_KKT(2), optsCap.tauQ);
verifyLessThan(testCase, wCap.cAfter(2), wCap.cBefore(2) - 1e-3);
verifyEqual(testCase, repCap.cAfter(2), wCap.cAfter(2), 'AbsTol', 1e-12);
verifyEqual(testCase, wCap.frozenReason(2), "");
verifyEqual(testCase, repCap.updateInfo.frozenReason(2), "");
verifyEqual(testCase, wCap.delta, wCap.cAfter - wCap.cBefore);
verifyEqual(testCase, repCap.updateInfo.delta, wCap.delta, 'AbsTol', 1e-12);
verifyEqual(testCase, wCap.updatedEdgeMask, [false, true]);
verifyEqual(testCase, repCap.updateInfo.updatedEdgeMask, wCap.updatedEdgeMask);
verifyEqual(testCase, repCap.updateInfo.updatedEdgeCount, wCap.updatedEdgeCount);

% 2) c=0 soft recovery verified through BOTH settle_window and ReplayCLGAWindow
optsZero = optsCap; optsZero.initialAuthorization = 0.0;
[~, fZero] = SimulateTPF(scenS1, tmpDir, 's1_zero_recover', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsZero);
SZero = load(fZero);
wZero = SZero.clga_results.window_records{3}{1};
repZero = ReplayCLGAWindow(wZero.snapshot, wZero.exogTape, wZero.cBefore, SZero.clga_options, ...
    struct('computeFD', false, 'applyUpdate', true));
verifyGreaterThan(testCase, max(wZero.cAfter), 0.05);
verifyEqual(testCase, repZero.cAfter, wZero.cAfter, 'AbsTol', 1e-12);

% 3) Layer-1 SQP exitflag, objective, residuals, verificationScope & early-stop parity
projMask = cellfun(@(s) s.proj.projectionActive, repCap.nominalBranch.stepRecs);
verifyGreaterThan(testCase, sum(projMask), 0);
optsES = SCap.clga_options;
optsES.projectionLayer1EarlyStop = true;
repES = ReplayCLGAWindow(wCap.snapshot, wCap.exogTape, wCap.cBefore, optsES, struct('computeFD', false));
for hh = find(projMask)
    pr6 = repCap.nominalBranch.stepRecs{hh}.proj;
    prE = repES.nominalBranch.stepRecs{hh}.proj;
    verifyGreaterThan(testCase, pr6.layer1Exitflag, 0);
    verifyTrue(testCase, pr6.layer1SolverConverged);
    verifyTrue(testCase, isfinite(pr6.layer1Objective) && pr6.layer1Objective > 0);
    verifyLessThan(testCase, pr6.layer1EquilibriumResidual, SCap.clga_options.terminalTolEq);
    verifyEqual(testCase, pr6.verificationScope, "witness_feasibility_and_local_sqp_convergence_verified_not_global");
    % Early-stop preserves feasibility, objective, and fewer starts evaluated
    verifyTrue(testCase, prE.valid && prE.layer1SolverConverged);
    verifyLessThanOrEqual(testCase, prE.layer1StartsEvaluated, pr6.layer1StartsEvaluated);
    verifyEqual(testCase, prE.layer1Objective, pr6.layer1Objective, 'RelTol', 1e-4, 'AbsTol', 1e-6);
end
verifyEqual(testCase, repES.q_KKT, repCap.q_KKT, 'RelTol', 1e-3, 'AbsTol', 1e-4);

% 4) S2 active safety horizon (@H8) explicitly captured in Replay branch signature
scenS2 = struct('attack_type', "data_bias", 'attack_edges', [3, 1], 'attack_starts', 0.1, 'attack_ends', 1.5, ...
    'attack_type_by_edge', "data_bias", ...
    'attack_pulses', struct('start_time', 0.1, 'end_time', 1.5, 'data_scale', 0.75, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
    'half_open_attack_intervals', true);
optsS2 = struct('enabled', true, 'enableUpdate', false, 'initialAuthorization', 0.5, 'Qfb', diag([18, 4]), 'rhoSens', 0.8, ...
    'dMin', 17.66, 'safetyHorizon', 8, 'leadWorstBrake', -6.0, 'windowLength', 6, 'minValidSamples', 3, ...
    'Num_step_override', 10, 'resetWindowOnModeChange', false, 'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);
[~, fS2] = SimulateTPF(scenS2, tmpDir, 's2_sig_h', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsS2);
SS2 = load(fS2); wS2 = SS2.clga_results.window_records{3}{1};
repS2 = ReplayCLGAWindow(wS2.snapshot, wS2.exogTape, wS2.cBefore, SS2.clga_options, ...
    struct('computeFD', true, 'fdEpsList', [1e-4]));
verifyTrue(testCase, contains(repS2.nominalBranch.branchSignature, "safety_upper_active@H8"), ...
    'S2 branchSignature must include active safety prediction horizon (@H8).');
verifyTrue(testCase, strlength(repS2.fdReport.perEdge(1).plusSignatures(1)) > 0);
verifyTrue(testCase, strlength(repS2.fdReport.perEdge(1).minusSignatures(1)) > 0);
end

function testTimedCommOutageRecoveryAndCTHUpdate(testCase)
% Round 3 Task 2 short regression: CTH h_fb=0.8 + enableUpdate=true across
% normal comm -> timed full comm outage -> recovery, checking zero weights during
% outage, exact gate-transition truncation, latched c weight calculation on recovery,
% and ReplayCLGAWindow reproducibility.
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>

opts = struct( ...
    'enabled', true, 'enableUpdate', true, ...
    'initialAuthorization', 0.5, 'chiCap', 1.0, ...
    'fallbackTimeHeadway', 0.8, 'fallbackNominalSpeed', 20.0, ...
    'forceCloseCommGateIntervals', [0.6, 1.2], ...
    'windowLength', 8, 'minValidSamples', 3, ...
    'learningRate', 10.0, 'tauQ', 1e-4, 'deltaMax', 0.15, ...
    'resetWindowOnModeChange', true, 'Num_step_override', 25);
[~, fL] = SimulateTPF(struct('attack_type', "none"), tmpDir, 'cth_outage_rec', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), opts);
S = load(fL);
tVec = (0:(S.Num_step - 1))' * S.Ts;
outMask = (tVec >= 0.6) & (tVec < 1.2);

% 1) During [0.6, 1.2)s outage: both wRun and wTer are strictly zero on all ordinary edges
wR_out = S.clga_results.w_run_hist(outMask, :, :);
wT_out = S.clga_results.w_ter_hist(outMask, :, :);
verifyEqual(testCase, max(abs(wR_out(isfinite(wR_out)))), 0, 'AbsTol', 1e-15);
verifyEqual(testCase, max(abs(wT_out(isfinite(wT_out)))), 0, 'AbsTol', 1e-15);

% 2) On Veh 3: exact truncation at step 7 (t=0.6s) and step 13 (t=1.2s)
wList = S.clga_results.window_records{3};
starts = cellfun(@(w) w.snapshot.startStep, wList);
reasons = string(cellfun(@(w) char(w.closeReason), wList, 'UniformOutput', false));
idxOut = find(starts == 7, 1, 'first');
idxRec = find(starts == 13, 1, 'first');
verifyTrue(testCase, ~isempty(idxOut) && idxOut >= 2);
verifyTrue(testCase, ~isempty(idxRec) && idxRec > idxOut);
verifyEqual(testCase, reasons(idxOut - 1), "gate_transition_truncated");
verifyEqual(testCase, reasons(idxRec - 1), "gate_transition_truncated");
% Outage window freezes c on closed edges
verifyEqual(testCase, wList{idxOut}.cAfter, wList{idxOut}.cBefore, 'AbsTol', 1e-12);
verifyTrue(testCase, all(wList{idxOut}.frozenReason == "gate_closed_full_window"));
% Post-recovery step 13 uses new window latched c immediately in Running & Terminal weights
cRec = [S.clga_results.c_hist(13, 3, 2), S.clga_results.c_hist(13, 3, 1)];
verifyEqual(testCase, cRec, wList{idxRec}.cBefore, 'AbsTol', 1e-12);
wRun13 = [S.clga_results.w_run_hist(13, 3, 2), S.clga_results.w_run_hist(13, 3, 1)];
wTer13 = [S.clga_results.w_ter_hist(13, 3, 2), S.clga_results.w_ter_hist(13, 3, 1)];
lamR13 = [S.lambda_run_history(13, 3, 2), S.lambda_run_history(13, 3, 1)];
lamT13 = [S.lambda_term_history(13, 3, 2), S.lambda_term_history(13, 3, 1)];
verifyEqual(testCase, wRun13, lamR13 .* cRec, 'AbsTol', 1e-12);
verifyEqual(testCase, wTer13, lamT13 .* cRec, 'AbsTol', 1e-12);
% Replay consistency on outage & recovery windows
for ww = [idxOut - 1, idxOut, idxRec]
    w = wList{ww};
    repW = ReplayCLGAWindow(w.snapshot, w.exogTape, w.cBefore, S.clga_options, struct('computeFD', false));
    verifyEqual(testCase, repW.conditionalLoss, w.conditionalLoss, 'AbsTol', 1e-12);
end
end

function testCTHAlignedLossGradientFDAndDegradedGateTrigger(testCase)
% Round 4 Task 2 & Task 3 regression:
%   1) lossUseCTHSpacing=true consistency across online enableGradient=true,
%      online enableGradient=false, and ReplayCLGAWindow multi-eps FD (verifying -h*Dv_ego_next)
%   2) fallbackCTHActivationMode="degraded_gate" activates CTH iff online gate==0
%   3) Real receiver-side packet_loss: zero delivered, strictly increasing age,
%      frozen last_delivery_step, old cache never fused, exact step-gap alignment on recovery.
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>

% 1) CTH-aligned loss & analytic gradient vs closed-loop FD (at least 2 eps steps)
optsG = struct('enabled', true, 'enableUpdate', false, 'enableGradient', true, ...
    'initialAuthorization', 0.5, 'fallbackTimeHeadway', 0.8, 'fallbackNominalSpeed', 20.0, ...
    'lossUseCTHSpacing', true, 'windowLength', 8, 'minValidSamples', 3, ...
    'Num_step_override', 18, 'resetWindowOnModeChange', false, ...
    'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);
optsNoG = optsG; optsNoG.enableGradient = false;
[~, fG]   = SimulateTPF(struct('attack_type', "none"), tmpDir, 'cth_loss_grad', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsG);
[~, fNoG] = SimulateTPF(struct('attack_type', "none"), tmpDir, 'cth_loss_nograd', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsNoG);
SG = load(fG); SNG = load(fNoG);
verifyEqual(testCase, SG.clga_results.task_loss_hist(2:end, :), SNG.clga_results.task_loss_hist(2:end, :), 'AbsTol', 1e-12);
verifyEqual(testCase, SG.clga_results.eval_e_d_hist(2:end, :), SNG.clga_results.eval_e_d_hist(2:end, :), 'AbsTol', 1e-12);

% Check window 2 of Veh 4 (accel/cruise transition where Dv_ego_next ~= 0)
w4 = SG.clga_results.window_records{4}{2};
rep4 = ReplayCLGAWindow(w4.snapshot, w4.exogTape, w4.cBefore, SG.clga_options, ...
    struct('computeFD', true, 'fdEpsList', [1e-3, 1e-4, 1e-5]));
verifyEqual(testCase, rep4.conditionalLoss, w4.conditionalLoss, 'AbsTol', 1e-12);
verifyEqual(testCase, rep4.q_KKT, w4.q_KKT, 'AbsTol', 1e-12);
for m = 1:2
    pe = rep4.fdReport.perEdge(m);
    verifyTrue(testCase, rep4.edgeGradValid(m));
    % Verify eps=1e-3 and eps=1e-4 both stay on branch & match analytic -h*Dv_ego_next
    verifyLessThan(testCase, pe.relErr(1), 5e-3);
    verifyLessThan(testCase, pe.relErr(2), 5e-4);
end
% Confirm CTH loss differs from fixed-20m loss on the same trajectory window
optsFix = SG.clga_options; optsFix.lossUseCTHSpacing = false;
repFix = ReplayCLGAWindow(w4.snapshot, w4.exogTape, w4.cBefore, optsFix, struct('computeFD', false));
verifyGreaterThan(testCase, norm(rep4.q_KKT - repFix.q_KKT), 1e-4);

% 2) Degraded-gate CTH trigger + real receiver-side packet_loss audit on [0.5, 1.0) s
edges3 = [3, 2; 3, 1];
scenPL = struct('attack_type', "packet_loss", ...
    'attack_edges', edges3, ...
    'attack_starts', [0.5; 0.5], 'attack_ends', [1.0; 1.0], ...
    'attack_type_by_edge', ["packet_loss"; "packet_loss"], ...
    'attack_pulses', [ ...
        struct('start_time', 0.5, 'end_time', 1.0, 'data_scale', 1.0, 'physics_scale', 1.0, 'attack_type', "packet_loss"); ...
        struct('start_time', 0.5, 'end_time', 1.0, 'data_scale', 1.0, 'physics_scale', 1.0, 'attack_type', "packet_loss")], ...
    'half_open_attack_intervals', true);
optsDeg = struct('enabled', true, 'enableUpdate', true, 'initialAuthorization', 0.5, ...
    'fallbackTimeHeadway', 0.8, 'fallbackNominalSpeed', 20.0, ...
    'fallbackCTHActivationMode', "degraded_gate", ...
    'windowLength', 6, 'minValidSamples', 3, 'learningRate', 5.0, 'tauQ', 1e-4, ...
    'Num_step_override', 20, 'resetWindowOnModeChange', true);
[~, fDeg] = SimulateTPF(scenPL, tmpDir, 'deg_pkt_loss', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsDeg);
SD = load(fDeg);
% Outage steps are t = [0.5, 0.6, 0.7, 0.8, 0.9] -> steps 6..10; recovery at step 11 (t=1.0s)
outIdx = 6:10;
recStep = 11;
for ee = 1:2
    snd = edges3(ee, 2);
    verifyEqual(testCase, SD.packet_received_history(outIdx, 3, snd), zeros(5, 1));
    verifyEqual(testCase, SD.packet_age_history(outIdx, 3, snd), (1:5)');
    verifyEqual(testCase, SD.clga_results.last_delivery_step_hist(outIdx, 3, snd), repmat(5, 5, 1));
    verifyTrue(testCase, all(SD.clga_results.comm_source_hist(outIdx, 3, snd) == "unavailable"));
    verifyEqual(testCase, SD.clga_results.w_run_hist(outIdx, 3, snd), zeros(5, 1), 'AbsTol', 1e-15);
    verifyEqual(testCase, SD.clga_results.w_ter_hist(outIdx, 3, snd), zeros(5, 1), 'AbsTol', 1e-15);
    % Recovery packet at step 11 has age=0 and exact step gap = 11 - 5 = 6
    verifyEqual(testCase, SD.packet_received_history(recStep, 3, snd), 1);
    verifyEqual(testCase, SD.packet_age_history(recStep, 3, snd), 0);
    verifyEqual(testCase, SD.clga_results.prev_packet_step_gap_hist(recStep, 3, snd), 6);
    verifyEqual(testCase, SD.clga_results.last_delivery_step_hist(recStep, 3, snd), 11);
end
% Step gap 6 < Np+1=21: unobservable edge (3,1) performs actual 6-step overlap alignment on recovery
verifyEqual(testCase, SD.clga_results.evidence_status_hist(recStep, 3, 1), "unobs_overlap_and_physics");
verifyEqual(testCase, SD.clga_results.evidence_status_hist(recStep, 3, 2), "evidence_sufficient");
% Degraded-gate CTH active ONLY on Veh 3 during outage steps 6..10 (and false on all other vehicles/steps)
verifyTrue(testCase, all(SD.clga_results.cth_active_hist(outIdx, 3)));
verifyFalse(testCase, any(SD.clga_results.cth_active_hist(2:5, 3)));
verifyFalse(testCase, any(SD.clga_results.cth_active_hist(recStep:end, 3)));
verifyFalse(testCase, any(SD.clga_results.cth_active_hist(2:end, 4:end), 'all'));
end

function testDualChannelOverrideAndDegradedGateCTHRamp(testCase)
% Round 5 Task 2 & Task 3 regression:
%   1) Per-edge diagnosticChannelAuthOverride cleanly separates Running vs Terminal weights
%      without affecting normal calls, and rejects mismatched edgeKeys.
%   2) fallbackCTHRampTime=0 reproduces hard switch verbatim; fallbackCTHRampTime=0.8 s
%      ramps at max +-0.1 s/step, reverses cleanly mid-ramp on gate change, immediately zeroes
%      dropped-edge comm weights, logs target/effective headway, and matches ReplayCLGAWindow
%      headway sequence, loss, KKT gradient, and multi-eps FD on an actively ramping window.
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>

% 1) Diagnostic per-edge Running vs Terminal override isolation
P = load(testCase.TestData.paramFile);
VT = [P.Mass(3), P.R(3), P.g, P.f, P.Eta, P.Ca(3), P.Tao(3)];
Np = 5; Ts = 0.1; tau = (0:Np)' * Ts;
tp = TrustParameters();
X0 = [0, 22.0, 200.0];
Xa = [tau * 22.0, repmat(22.0, Np + 1, 1)];
rx1 = struct('edgeKey', [3, 2], 'timestamp', 1.0, 'packetReceived', true, 'packetAge', 0, ...
    'Xmsg_abs', [20.5 + tau * 22.0, repmat(22.0, Np + 1, 1)], 'Xmsg_prev_abs', [], ...
    'prevPacketStepGap', 1, 'offset', 20.0, 'senderTrustParams', tp);
rx2 = struct('edgeKey', [3, 1], 'timestamp', 1.0, 'packetReceived', true, 'packetAge', 0, ...
    'Xmsg_abs', [41.2 + tau * 22.2, repmat(22.2, Np + 1, 1)], 'Xmsg_prev_abs', [], ...
    'prevPacketStepGap', 1, 'offset', 40.0, 'senderTrustParams', tp);
obs1 = struct('edgeKey', [3, 2], 'obsAvailable', true, 'pos_obs', 20.0, 'vel_obs', 22.0, ...
    'timestamp', 1.0, 'source', "radar_1d", 'uncertainty', [0, 0], 'rhoSens', 1.0);
obs2 = struct('edgeKey', [3, 1], 'obsAvailable', false, 'pos_obs', NaN, 'vel_obs', NaN, ...
    'timestamp', 1.0, 'source', "none", 'uncertainty', [0, 0], 'rhoSens', 1.0);
vCtx = struct('receiver', 3, 'step', 10, 'time', 1.0, 'Np', Np, 'Ts', Ts, ...
    'X0', X0, 'Vehicle_Type', VT, 'Xa', Xa, 'Q', zeros(2), 'R', 1.0, 'F', 10*eye(2), 'G', 5*eye(2));
opts = CLGADefaultOptions(struct('enabled', true, 'fallbackTimeHeadway', 0.8, 'fallbackNominalSpeed', 20.0), tp, "TPF", 15);
tRefs = struct('sourceId', {}, 'available', {}, 'Xref', {}, 'yRef_T', {});
tIn = struct('T_hist', [1, 1], 'gateState', [true, true]);
cOld = [0.51, 0.50]; cNew = [0.49, 0.48];
uProbe = 200.0 * ones(Np, 1);

vBase = vCtx; vBase.diagnosticChannelAuthOverride = struct('edgeKeys', [3,2;3,1], 'c_run', cOld, 'c_ter', cOld);
vRun  = vCtx; vRun.diagnosticChannelAuthOverride  = struct('edgeKeys', [3,2;3,1], 'c_run', cNew, 'c_ter', cOld);
vTer  = vCtx; vTer.diagnosticChannelAuthOverride  = struct('edgeKeys', [3,2;3,1], 'c_run', cOld, 'c_ter', cNew);
[rB, ~, ~] = BuildCLGAReferences(vBase, [rx1, rx2], [obs1, obs2], tRefs, cOld, tIn, opts);
[rR, ~, ~] = BuildCLGAReferences(vRun,  [rx1, rx2], [obs1, obs2], tRefs, cNew, tIn, opts);
[rT, ~, ~] = BuildCLGAReferences(vTer,  [rx1, rx2], [obs1, obs2], tRefs, cOld, tIn, opts);

verifyEqual(testCase, rR.wTer, rB.wTer, 'AbsTol', 1e-15);
verifyEqual(testCase, rR.yBar_T, rB.yBar_T, 'AbsTol', 1e-15);
verifyGreaterThan(testCase, norm(rR.wRun - rB.wRun), 1e-3);
verifyEqual(testCase, rT.wRun, rB.wRun, 'AbsTol', 1e-15);
verifyEqual(testCase, rT.costFun(uProbe), rB.costFun(uProbe), 'AbsTol', 1e-12);
verifyGreaterThan(testCase, norm(rT.yBar_T - rB.yBar_T), 1e-4);

% Verify edgeKey mismatch raises CLGA:DiagAuthEdgeKeyMismatch
vBadKey = vCtx; vBadKey.diagnosticChannelAuthOverride = struct('edgeKeys', [3,1;3,2], 'c_run', cNew, 'c_ter', cOld);
threwKey = false;
try
    BuildCLGAReferences(vBadKey, [rx1, rx2], [obs1, obs2], tRefs, cNew, tIn, opts);
catch ME
    threwKey = strcmp(ME.identifier, 'CLGA:DiagAuthEdgeKeyMismatch');
end
verifyTrue(testCase, threwKey, 'Expected CLGA:DiagAuthEdgeKeyMismatch when override edgeKeys differ.');

% 2) Degraded-gate CTH ramp: hard-switch parity (rampTime=0), mid-ramp reversal, and replay/FD consistency
%    Short packet_loss on edge (3,2) over [0.4, 0.7) s (3 steps: steps 5, 6, 7 -> ramp 0->0.1->0.2->0.3),
%    then gate reopens at step 8 (t=0.7 s) while mid-ramp -> ramps down 0.3->0.2->0.1->0.0->0.0!
scenMid = struct('attack_type', "packet_loss", ...
    'attack_edges', [3, 2], 'attack_starts', 0.4, 'attack_ends', 0.7, ...
    'attack_type_by_edge', "packet_loss", ...
    'attack_pulses', struct('start_time', 0.4, 'end_time', 0.7, 'data_scale', 1.0, 'physics_scale', 1.0, 'attack_type', "packet_loss"), ...
    'half_open_attack_intervals', true);

optsHard0 = struct('enabled', true, 'enableUpdate', false, 'initialAuthorization', 0.5, ...
    'fallbackTimeHeadway', 0.8, 'fallbackNominalSpeed', 20.0, ...
    'fallbackCTHActivationMode', "degraded_gate", 'fallbackCTHRampTime', 0.0, ...
    'windowLength', 8, 'minValidSamples', 3, 'Num_step_override', 16, ...
    'resetWindowOnModeChange', true, 'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);
optsHardDef = rmfield(optsHard0, 'fallbackCTHRampTime');
[~, fH0] = SimulateTPF(scenMid, tmpDir, 'ramp_hard0', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsHard0);
[~, fHD] = SimulateTPF(scenMid, tmpDir, 'ramp_harddef', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsHardDef);
SH0 = load(fH0); SHD = load(fHD);
verifyEqual(testCase, SH0.U, SHD.U, 'AbsTol', 1e-12);
verifyEqual(testCase, SH0.clga_results.h_fb_eff_hist(2:end, 3), SH0.clga_results.h_fb_target_hist(2:end, 3), 'AbsTol', 1e-15);

optsRamp = optsHard0;
optsRamp.fallbackCTHRampTime = 0.8; % dh_max = 0.8 * (0.1 / 0.8) = 0.1 s/step
[~, fR] = SimulateTPF(scenMid, tmpDir, 'ramp_08_mid', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsRamp);
SR = load(fR);

% Exact step-by-step target & effective headway trajectory on Veh 3 (steps 2..15)
hTgt = SR.clga_results.h_fb_target_hist(2:15, 3)';
hEff = SR.clga_results.h_fb_eff_hist(2:15, 3)';
% steps:       2    3    4    5    6    7    8    9   10   11   12   13   14   15
expTgt = [   0.0, 0.0, 0.0, 0.8, 0.8, 0.8, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
expEff = [   0.0, 0.0, 0.0, 0.1, 0.2, 0.3, 0.2, 0.1, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
verifyEqual(testCase, hTgt, expTgt, 'AbsTol', 1e-12);
verifyEqual(testCase, hEff, expEff, 'AbsTol', 1e-12);

% Dropped edge (3,2) communication weights immediately drop to 0 on steps 5..7
verifyEqual(testCase, SR.clga_results.w_run_hist(5:7, 3, 2), zeros(3, 1), 'AbsTol', 1e-15);
verifyEqual(testCase, SR.clga_results.w_ter_hist(5:7, 3, 2), zeros(3, 1), 'AbsTol', 1e-15);
verifyEqual(testCase, SR.clga_results.gate_hist(5:7, 3, 2), zeros(3, 1), 'AbsTol', 1e-15);

% Verify ReplayCLGAWindow on the actively ramping-down window (startStep=8, h_fb_prev=0.3 -> 0.2,0.1,0,...)
wList3 = SR.clga_results.window_records{3};
starts3 = cellfun(@(w) w.snapshot.startStep, wList3);
idxRampDown = find(starts3 == 8, 1, 'first');
verifyTrue(testCase, ~isempty(idxRampDown), 'Expected recovery window opening at step 8.');
wRD = wList3{idxRampDown};
verifyEqual(testCase, wRD.snapshot.h_fb_prev, 0.3, 'AbsTol', 1e-12);
repRD = ReplayCLGAWindow(wRD.snapshot, wRD.exogTape, wRD.cBefore, SR.clga_options, ...
    struct('computeFD', true, 'fdEpsList', [1e-3, 1e-4]));
sEnd = 8 + wRD.windowLengthActual - 1;
verifyEqual(testCase, repRD.nominalBranch.h_fb_eff_hist, SR.clga_results.h_fb_eff_hist(8:sEnd, 3)', 'AbsTol', 1e-15);
verifyEqual(testCase, repRD.nominalBranch.h_fb_target_hist, SR.clga_results.h_fb_target_hist(8:sEnd, 3)', 'AbsTol', 1e-15);
verifyEqual(testCase, repRD.conditionalLoss, wRD.conditionalLoss, 'AbsTol', 1e-12);
verifyEqual(testCase, repRD.q_KKT, wRD.q_KKT, 'AbsTol', 1e-12);
for m = 1:2
    verifyTrue(testCase, repRD.edgeGradValid(m));
    pe = repRD.fdReport.perEdge(m);
    verifyFalse(testCase, any(pe.branchChanged));
    verifyLessThan(testCase, pe.relErr(1), 5e-3);
    verifyLessThan(testCase, pe.relErr(2), 1e-3);
end
end

function testRound6RadarBoundDisturbReplayAndStrictTerminalFD(testCase)
% Round 6 Steps 1-3 regression:
%   1) Pre-loop radar noise vs declared radarErrorBound check when enableSafetyFilter=true
%      (counterexample rejected pre-loop; bounded nonzero noise runs with 0 safety-horizon violations;
%      zero-noise baseline preserves conservative errorBound lower-bound shift).
%   2) Disturbed window replay: online exogTape.plantDisturbAccel exact match, legacy archive
%      recovery by absolute step, and pending_verification_unknown_disturbance fallback.
%   3) Strict forward-consistent Eq. (20a) terminal projection directional FD (u0_warm, 6-start,
%      earlyStop=false, 4 scope flags) matching whole-window FD in TPF & TPLF.
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>

% --- Step 1a: Counterexample radarNoiseStd=[0.2, 0], radarErrorBound=[0, 0] rejected pre-loop ---
optsBadRad = struct('enabled', true, 'enableSafetyFilter', true, ...
    'radarSeed', 202601, 'radarNoiseStd', [0.2, 0.0], 'radarErrorBound', [0.0, 0.0], ...
    'Num_step_override', 12);
threwRad = false;
errMsgRad = '';
try
    SimulateTPF(struct('attack_type', "none"), tmpDir, 'r6_rad_bad', false, "proposed", true, ...
        testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsBadRad);
catch ME
    threwRad = strcmp(ME.identifier, 'CLGA:RadarNoiseExceedsSafetyBound');
    errMsgRad = ME.message;
end
verifyTrue(testCase, threwRad, 'Expected CLGA:RadarNoiseExceedsSafetyBound pre-loop interception.');
verifyTrue(testCase, contains(errMsgRad, 'veh=') && contains(errMsgRad, 'step=') && ...
    contains(errMsgRad, 'component=position') && contains(errMsgRad, 'declaredBound=0.000000 m'));

% --- Step 1b: Valid nonzero bounded radar noise -> 0 full-horizon safety lower-bound violations ---
optsBndRad = struct('enabled', true, 'enableSafetyFilter', true, 'enableUpdate', false, ...
    'radarSeed', 202601, 'radarNoiseMode', "clipped_gaussian", ...
    'radarNoiseStd', [0.05, 0.02], 'radarNoiseClip', [0.12, 0.05], 'radarErrorBound', [0.15, 0.06], ...
    'leaderProfileOverride', "hard_braking", 'Num_step_override', 22, ...
    'projectionMaxStarts', 6, 'projectionLayer1EarlyStop', false);
[~, fBnd] = SimulateTPF(struct('attack_type', "none"), tmpDir, 'r6_rad_bnd', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsBndRad);
SB = load(fBnd);
rna = SB.clga_results.radar_noise_audit;
verifyGreaterThan(testCase, rna.maxInjectedAbsPosErr_m, 0.01);
verifyLessThanOrEqual(testCase, rna.maxInjectedAbsPosErr_m, 0.12 + 1e-12);
verifyGreaterThan(testCase, rna.maxInjectedAbsVelErr_mps, 0.005);
verifyLessThanOrEqual(testCase, rna.maxInjectedAbsVelErr_mps, 0.05 + 1e-12);

Ns = SB.clga_options.safetyHorizon;
Nst = size(SB.Postion, 1);
Nv  = size(SB.Postion, 2);
v0Chk = 0; v0Viol = 0; ordChk = 0; ordViol = 0;
for k = 2:(Nst - Ns + 1)
    for v = 1:Nv
        lbVec = squeeze(SB.clga_results.safety_p_lead_lb_hist(k, v, :));
        if all(isfinite(lbVec))
            if v == 1
                pAct = SB.x0(k : k + Ns - 1);
                v0Chk = v0Chk + 1;
                if any(lbVec > pAct + 1e-9), v0Viol = v0Viol + 1; end
            else
                pAct = SB.Postion(k : k + Ns - 1, v - 1);
                ordChk = ordChk + 1;
                if any(lbVec > pAct + 1e-9), ordViol = ordViol + 1; end
            end
        end
    end
end
verifyGreaterThan(testCase, v0Chk, 0);
verifyGreaterThan(testCase, ordChk, 0);
verifyEqual(testCase, v0Viol, 0);
verifyEqual(testCase, ordViol, 0);

% --- Step 1c: Zero-noise baseline still applies declared radarErrorBound in FilterCLGAInput ---
optsZeroWithBnd = optsBndRad;
optsZeroWithBnd.radarNoiseMode = "unbounded_gaussian";
optsZeroWithBnd.radarNoiseStd = [0.0, 0.0];
optsZeroNoBnd = optsZeroWithBnd;
optsZeroNoBnd.radarErrorBound = [0.0, 0.0];
optsZeroWithBnd.Num_step_override = 10;
optsZeroNoBnd.Num_step_override = 10;
[~, fZ1] = SimulateTPF(struct('attack_type', "none"), tmpDir, 'r6_rad_z1', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsZeroWithBnd);
[~, fZ0] = SimulateTPF(struct('attack_type', "none"), tmpDir, 'r6_rad_z0', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsZeroNoBnd);
SZ1 = load(fZ1); SZ0 = load(fZ0);
verifyEqual(testCase, SZ1.clga_results.radar_noise_audit.maxInjectedAbsPosErr_m, 0.0, 'AbsTol', 1e-15);
lbWith = squeeze(SZ1.clga_results.safety_p_lead_lb_hist(2, 2, :));
lbNo   = squeeze(SZ0.clga_results.safety_p_lead_lb_hist(2, 2, :));
verifyTrue(testCase, all(lbWith < lbNo - 0.14), 'Declared radarErrorBound must conservatively lower pLeadLowerBound even at zero noise.');

% --- Step 2: Disturbed window replay (online exogTape + legacy recovery + unknown pending flag) ---
dVec = zeros(18, 1);
dVec(6:11) = 0.05; % enters in W1 (2..6), active & exits in W2 (7..11), zero in W3 (12..16)
optsDist = struct('enabled', true, 'enableSafetyFilter', true, 'enableUpdate', false, ...
    'plantDisturbAccel', dVec, 'egoDisturbAccelMax', 0.05, ...
    'windowLength', 5, 'minValidSamples', 3, 'Num_step_override', 18, ...
    'projectionMaxStarts', 6, 'projectionLayer1EarlyStop', false);
[~, fDist] = SimulateTPLFProposed(struct('attack_type', "none"), tmpDir, 'r6_dist_rep', false, true, ...
    testCase.TestData.paramFile, [], [], optsDist);
SDist = load(fDist);
for wIdx = 1:3
    wD = SDist.clga_results.window_records{2}{wIdx};
    sRange = wD.startStep : wD.endStep;
    repOn = ReplayCLGAWindow(wD.snapshot, wD.exogTape, wD.cBefore, SDist.clga_options, struct('computeFD', false));
    verifyTrue(testCase, repOn.disturbanceVerified);
    verifyEqual(testCase, repOn.disturbanceVerificationStatus, "verified");
    verifyEqual(testCase, repOn.nominalBranch.uApplied_hist, SDist.clga_results.uApplied_hist(sRange, 2)', 'AbsTol', 1e-12);
    verifyEqual(testCase, repOn.nominalBranch.X_hist(2:end, 1), SDist.Postion(sRange, 2), 'AbsTol', 1e-12);
    verifyEqual(testCase, repOn.nominalBranch.X_hist(2:end, 2), SDist.Velocity(sRange, 2), 'AbsTol', 1e-12);
    verifyEqual(testCase, repOn.conditionalLoss, wD.conditionalLoss, 'AbsTol', 1e-12);
    rPredRep = cellfun(@(d) d.r_pred, repOn.nominalBranch.diffRecs);
    verifyEqual(testCase, rPredRep, SDist.clga_results.r_pred_hist(sRange, 2)', 'AbsTol', 1e-12);
    verifyEqual(testCase, repOn.edgeGradValid, wD.edgeGradValid);
end
% Disturbed step 7 (h=1 of W2) must have r_pred = 0.05 * 0.1 = 0.005 m/s and invalid gradient
w2 = SDist.clga_results.window_records{2}{2};
repW2 = ReplayCLGAWindow(w2.snapshot, w2.exogTape, w2.cBefore, SDist.clga_options, struct('computeFD', false));
verifyEqual(testCase, repW2.nominalBranch.diffRecs{1}.r_pred, 0.005, 'AbsTol', 1e-12);
verifyFalse(testCase, any(repW2.nominalBranch.edgeGradValidMat(1, :)));

% Legacy archive recovery (strip exogTape.plantDisturbAccel)
exLegacy = rmfield(w2.exogTape, {'plantDisturbAccel', 'plantDisturbSource'});
repLeg = ReplayCLGAWindow(w2.snapshot, exLegacy, w2.cBefore, SDist.clga_options, struct('computeFD', false));
verifyTrue(testCase, repLeg.disturbanceVerified);
verifyEqual(testCase, repLeg.disturbanceRecoverySources, "recovered_from_clgaOpts_vector_by_abs_step");
verifyEqual(testCase, repLeg.nominalBranch.X_hist, repW2.nominalBranch.X_hist, 'AbsTol', 1e-14);

% Undetermined disturbance -> marked pending_verification_unknown_disturbance
optsUnk = rmfield(SDist.clga_options, 'plantDisturbAccel');
repUnk = ReplayCLGAWindow(w2.snapshot, exLegacy, w2.cBefore, optsUnk, struct('computeFD', false));
verifyFalse(testCase, repUnk.disturbanceVerified);
verifyEqual(testCase, repUnk.disturbanceVerificationStatus, "pending_verification_unknown_disturbance");

% --- Step 3: Strict forward-consistent Eq. (20a) terminal projection diff in TPF & TPLF ---
% S1 data_bias stresses active projection while keeping window mode fixed
scenAct = struct('attack_type', "data_bias", 'attack_edges', [3, 1], ...
    'attack_starts', 0.4, 'attack_ends', 1.2, 'attack_type_by_edge', "data_bias", ...
    'attack_pulses', struct('start_time', 0.4, 'end_time', 1.2, 'data_scale', 12.0, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
    'half_open_attack_intervals', true);
optsStrict = struct('enabled', true, 'enableUpdate', false, 'initialAuthorization', 0.5, ...
    'Qfb', diag([18, 4]), 'rhoSens', 0.8, 'windowLength', 6, 'minValidSamples', 3, ...
    'Num_step_override', 9, 'resetWindowOnModeChange', false, 'projFdEps', 1e-4, ...
    'projectionMaxStarts', 6, 'projectionLayer1EarlyStop', false, ...
    'terminalDiffMode', "strict_forward_consistent", ...
    'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);
for topo = ["TPF", "TPLF"]
    if topo == "TPF"
        [~, fSt] = SimulateTPF(scenAct, tmpDir, 'r6_strict_tpf', false, "proposed", true, ...
            testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsStrict);
    else
        [~, fSt] = SimulateTPLFProposed(scenAct, tmpDir, 'r6_strict_tplf', false, true, ...
            testCase.TestData.paramFile, [], [], optsStrict);
    end
    SSt = load(fSt);
    verifyTrue(testCase, any(SSt.terminal_projection_used_history(2:end, 3)), ...
        sprintf('Expected active terminal projection on %s Veh 3.', topo));
    verifyTrue(testCase, all(SSt.clga_results.proj_witness_feasible_hist(2:end, 3)));
    wAct = SSt.clga_results.window_records{3}{1}; % steps 2..7 (covers P0 interior + P1 active projection)
    repAct = ReplayCLGAWindow(wAct.snapshot, wAct.exogTape, wAct.cBefore, SSt.clga_options, ...
        struct('computeFD', true, 'fdEpsList', [1e-3, 1e-4, 1e-5]));
    verifyEqual(testCase, repAct.q_KKT, wAct.q_KKT, 'AbsTol', 1e-12);
    hasActiveStep = false;
    hasInteriorStep = false;
    for h = 1:numel(repAct.nominalBranch.stepRecs)
        stH = repAct.nominalBranch.stepRecs{h};
        dH  = repAct.nominalBranch.diffRecs{h};
        if stH.proj.projectionActive
            hasActiveStep = true;
            verifyFalse(testCase, stH.proj.candidateReachable);
            verifyTrue(testCase, stH.proj.witnessFeasible);
            verifyTrue(testCase, stH.proj.locallyConverged);
            verifyEqual(testCase, stH.proj.globalOptimalityBasis, "not_certified_nonconvex_multistart_local_sqp");
            verifyEqual(testCase, dH.termProjDiag(1).u0WarmSource, "nominal_step_u0_warm");
        else
            hasInteriorStep = true;
            verifyTrue(testCase, stH.proj.candidateReachable);
            verifyTrue(testCase, stH.proj.witnessFeasible);
            verifyTrue(testCase, stH.proj.locallyConverged);
            verifyEqual(testCase, stH.proj.globalOptimalityBasis, "candidate_exact_zero_distance_global");
        end
    end
    verifyTrue(testCase, hasActiveStep && hasInteriorStep);
    for m = 1:size(wAct.snapshot.edgeKeys, 1)
        pe = repAct.fdReport.perEdge(m);
        verifyTrue(testCase, repAct.edgeGradValid(m));
        verifyLessThanOrEqual(testCase, pe.absErr(2), 5e-4);
    end
end
end

function testRound6AbnormalCarFollowingWindowEvents(testCase)
% Round 6 Step 4 regression:
%   Covers normal full window, post-commit abnormal-entry truncation (retaining trigger step loss,
%   single settlement during sustained abnormality, new c applied on endStep+1), short-window
%   freeze (< minValidSamples -> cAfter == cBefore), and adjacent abnormal + gate transition events.
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>

% Construct a custom V0 profile (Num_step=24, Np=20, Ts=0.1):
%   t = [0, 0.9) s (steps 2..9): steady 20 m/s cruise -> W1 completes normally at step 7 (2..7, len=6)
%   t = [0.8, 1.5) s: strong V0 accel +2.5 m/s^2 builds independent spacing error on follower Veh 2/3:
%     - W2 opens at step 8; crosses abnormalSpacingThreshold early (len < minValidSamples=4) -> short-window freeze!
%     - Subsequent sustained abnormal state does NOT re-truncate every step!
%   Add packet_loss on (3,2) at t = [1.4, 1.8) s (step 15..18) adjacent to abnormal recovery/entry,
%   plus recovery & second abnormal entry to test both >= minValidSamples update and < minValidSamples freeze.
Nst = 26; Np = 20; Ts = 0.1; nTot = Nst + Np;
a_ref = zeros(nTot, 1);
a_ref(10:17) = 3.0;   % steps 10..17 accel -> builds gap error on followers
a_ref(18:24) = -3.0;  % steps 18..24 decel -> recovers gap error then reverses
v_ref = zeros(nTot, 1); x_ref = zeros(nTot, 1); v_ref(1) = 20.0;
for k = 2:nTot
    x_ref(k) = x_ref(k - 1) + v_ref(k - 1) * Ts;
    v_ref(k) = max(2.0, v_ref(k - 1) + a_ref(k) * Ts);
end
prof = struct('x0_ref', x_ref, 'v0_ref', v_ref, 'a0', a_ref(1:Nst), 'x0', x_ref(1:Nst), 'v0', v_ref(1:Nst));

% Packet loss on (3,2) starting at t=1.2 s (step 13) right adjacent to abnormal entry
scenAdj = struct('attack_type', "packet_loss", 'attack_edges', [3, 2], ...
    'attack_starts', 1.2, 'attack_ends', 1.6, 'attack_type_by_edge', "packet_loss", ...
    'attack_pulses', struct('start_time', 1.2, 'end_time', 1.6, 'data_scale', 1.0, 'physics_scale', 1.0, 'attack_type', "packet_loss"), ...
    'half_open_attack_intervals', true);

optsAbn = struct('enabled', true, 'enableSafetyFilter', true, 'enableUpdate', true, ...
    'initialAuthorization', 0.5, 'windowLength', 5, 'minValidSamples', 3, ...
    'learningRate', 10.0, 'tauQ', 1e-6, 'Num_step_override', Nst, ...
    'leaderProfileOverride', prof, 'resetWindowOnModeChange', true, ...
    'enableAbnormalTrackingEvent', true, ...
    'abnormalSpacingThreshold', 0.35, 'abnormalSpacingRecoverThreshold', 0.20, ...
    'abnormalRelVelThreshold', 0.80, 'abnormalRelVelRecoverThreshold', 0.50);
[~, fAbn] = SimulateTPF(scenAdj, tmpDir, 'r6_abn_events', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsAbn);
SA = load(fAbn);

% Collect all settled windows across vehicles 1..4 and verify structural invariants
allWins = [SA.clga_results.window_records{1}, SA.clga_results.window_records{2}, ...
           SA.clga_results.window_records{3}, SA.clga_results.window_records{4}];
reasonsAll = string(cellfun(@(w) char(w.closeReason), allWins, 'UniformOutput', false));
verifyTrue(testCase, any(reasonsAll == "window_complete"), 'Must cover normal full window.');
verifyTrue(testCase, any(reasonsAll == "abnormal_tracking_truncated"), 'Must cover abnormal entry truncation.');
verifyTrue(testCase, any(reasonsAll == "gate_transition_truncated"), 'Must cover gate transition event.');

hasShortFreeze = false;
for v = 1:4
    wList = SA.clga_results.window_records{v};
    % Windows on each vehicle must partition steps 2..Nst without overlap or double-settlement
    prevEnd = 1;
    for iw = 1:numel(wList)
        w = wList{iw};
        verifyEqual(testCase, w.startStep, prevEnd + 1, 'Contiguous non-overlapping window partition required.');
        verifyEqual(testCase, w.endStep, w.startStep + w.windowLengthActual - 1);
        prevEnd = w.endStep;
        if w.closeReason == "abnormal_tracking_truncated"
            verifyTrue(testCase, w.triggeredByAbnormalEntry);
            verifyTrue(testCase, SA.clga_results.abnormal_entered_hist(w.endStep, v));
            % Trigger step's actual loss must be retained in the settled window
            verifyTrue(testCase, isfinite(SA.clga_results.task_loss_hist(w.endStep, v)));
            if iw < numel(wList)
                verifyEqual(testCase, w.nextAuthApplyStep, wList{iw + 1}.startStep);
                % Next step immediately latches cAfter (unless another pre-step gate truncation immediately re-settles, in which case wList{iw+1}.cBefore == w.cAfter)
                verifyEqual(testCase, wList{iw + 1}.cBefore, w.cAfter, 'AbsTol', 1e-12);
                nbrs = w.snapshot.edgeKeys(:, 2)';
                cOnlineNext = arrayfun(@(s) SA.clga_results.c_hist(w.nextAuthApplyStep, v, s), nbrs);
                verifyEqual(testCase, cOnlineNext, w.cAfter, 'AbsTol', 1e-12);
            end
        end
        if w.validSampleCount < SA.clga_options.minValidSamples
            hasShortFreeze = true;
            verifyEqual(testCase, w.cAfter, w.cBefore, 'AbsTol', 1e-12);
            verifyTrue(testCase, all(w.frozenReason == "insufficient_valid_samples"));
        end
        % Exact ReplayCLGAWindow parity on every settled window
        repW = ReplayCLGAWindow(w.snapshot, w.exogTape, w.cBefore, SA.clga_options, ...
            struct('computeFD', false, 'applyUpdate', true, 'validSampleMask', w.validSampleMask));
        verifyEqual(testCase, repW.conditionalLoss, w.conditionalLoss, 'AbsTol', 1e-12);
        verifyEqual(testCase, repW.cAfter, w.cAfter, 'AbsTol', 1e-12);
    end
    verifyEqual(testCase, prevEnd, Nst);
end
verifyTrue(testCase, hasShortFreeze, 'Must cover short-window freeze (< minValidSamples).');
end

function testRound7RadarCertLoopholeAndPendingDisturbFreeze(testCase)
% Round 7 Steps 1 & 2 regression:
%   Step 1:
%     - Simulation entrypoint rejects [NaN,0], [Inf,0], [-0.1,0], and wrong-length radarErrorBound
%       even when validateDisturbanceEnvelope=false (with enableSafetyFilter=true).
%     - Standalone FilterCLGAInput rejects invalid explicit leadObs.errorBound ([NaN,0], [Inf,0], [-0.1,0])
%       and invalid clgaOpts.radarErrorBound, degrading to "unproven_within_budget" ("unproven_backup")
%       and NEVER returning "proven_nonempty".
%     - Valid zero bound [0,0] and valid nonzero bounded noise run with verifiable certified
%       windows and 0 full-horizon lower-bound violations.
%   Step 2:
%     - Missing disturbance data (R6 TPF Dynamic SlowDrift Veh 3 Win 1 stripped, plus old archive
%       with omitted/empty clgaOpts) preserves diagnostic trajectory & loss, marks all edges
%       edgeGradValid=false, and freezes cAfter == cBefore (updatedEdgeCount=0) even with applyUpdate=true.
%     - Explicit zero disturbance, R5 config vector recovery (including step 62), and R6 per-step
%       exogTape disturbance all verify cleanly with exact source classification.
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>

% --- 1A: Simulation entrypoint interception for [NaN,0], [Inf,0], [-0.1,0] (validateDisturbanceEnvelope=true/false) ---
badBounds = {[NaN, 0], [Inf, 0], [0, NaN], [-0.05, 0], 0.1};
for vde = [true, false]
    for b = 1:numel(badBounds)
        optsBad = struct('enabled', true, 'enableSafetyFilter', true, ...
            'validateDisturbanceEnvelope', vde, ...
            'radarNoiseStd', [0.2, 0.0], 'radarErrorBound', badBounds{b}, ...
            'Num_step_override', 8);
        threw = false;
        errId = "";
        try
            SimulateTPF(struct('attack_type', "none"), tmpDir, 'r7_bad_eb', false, "proposed", true, ...
                testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsBad);
        catch ME
            threw = true;
            errId = string(ME.identifier);
        end
        verifyTrue(testCase, threw);
        verifyEqual(testCase, errId, "CLGA:InvalidRadarErrorBound");
    end
end

% --- 1B: Standalone FilterCLGAInput calls with invalid vs valid bounds ---
P = load(testCase.TestData.paramFile);
VT = [P.Mass(2), P.R(2), P.g, P.f, P.Eta, P.Ca(2), P.Tao(2)];
lb1 = P.Torquebound(2, 1); ub1 = P.Torquebound(2, 2);
X0 = [0.0, 20.0, 200.0];
baseOpts = CLGADefaultOptions(struct('enabled', true, 'enableSafetyFilter', true, 'radarErrorBound', [0.1, 0.05]));

% An explicitly invalid bound, including an empty value, cannot use the global bound.
for eb = {[NaN, 0], [Inf, 0], []}
    ebVal = eb{1};
    leadBad = struct('available', true, 'pos_obs', 25.0, 'vel_obs', 20.0, 'errorBound', ebVal, 'leadType', "vehicle");
    sfBad = FilterCLGAInput(250.0, X0, VT, 0.1, lb1, ub1, leadBad, baseOpts);
    verifyNotEqual(testCase, sfBad.safetyStatus, "proven_nonempty");
    verifyEqual(testCase, sfBad.safetyStatus, "unproven_within_budget");
    verifyEqual(testCase, sfBad.mode, "unproven_backup");
    verifyFalse(testCase, sfBad.intervalCertified);
    verifyEqual(testCase, sfBad.uApplied, lb1, 'AbsTol', 1e-12);
    verifyEqual(testCase, sfBad.certificationFailureReason, "invalid_explicit_lead_error_bound");
end

% Omitted leadObs.errorBound with corrupted clgaOpts.radarErrorBound ([NaN,0], [Inf,0])
for b = 1:2
    optsCorrupt = baseOpts;
    optsCorrupt.radarErrorBound = badBounds{b};
    leadNoField = struct('available', true, 'pos_obs', 25.0, 'vel_obs', 20.0, 'leadType', "vehicle");
    sfCor = FilterCLGAInput(250.0, X0, VT, 0.1, lb1, ub1, leadNoField, optsCorrupt);
    verifyEqual(testCase, sfCor.safetyStatus, "unproven_within_budget");
    verifyEqual(testCase, sfCor.certificationFailureReason, "invalid_options_radar_error_bound");
end

sfMissing = FilterCLGAInput(250.0, X0, VT, 0.1, lb1, ub1, leadNoField, baseOpts);
verifyEqual(testCase, sfMissing.safetyStatus, "proven_nonempty");
verifyTrue(testCase, sfMissing.intervalCertified);

% Valid zero bound [0,0] and valid nonzero bound [0.15,0.06] in standalone FilterCLGAInput
leadZero = struct('available', true, 'pos_obs', 25.0, 'vel_obs', 20.0, 'errorBound', [0.0, 0.0], 'leadType', "vehicle");
sfZero = FilterCLGAInput(250.0, X0, VT, 0.1, lb1, ub1, leadZero, baseOpts);
verifyEqual(testCase, sfZero.safetyStatus, "proven_nonempty");
verifyTrue(testCase, all(isfinite(sfZero.pLeadLowerBound)) && isfinite(sfZero.minCertifiedGap));

leadPos = struct('available', true, 'pos_obs', 25.0, 'vel_obs', 20.0, 'errorBound', [0.15, 0.06], 'leadType', "vehicle");
sfPos = FilterCLGAInput(250.0, X0, VT, 0.1, lb1, ub1, leadPos, baseOpts);
verifyEqual(testCase, sfPos.safetyStatus, "proven_nonempty");
verifyTrue(testCase, all(isfinite(sfPos.pLeadLowerBound)) && isfinite(sfPos.minCertifiedGap));

% --- 1C: Valid zero-bound & valid nonzero bounded-noise closed-loop horizon coverage ---
for useNoise = [false, true]
    if useNoise
        optsRun = struct('enabled', true, 'enableSafetyFilter', true, 'enableUpdate', false, ...
            'enableGradient', false, 'radarSeed', 202601, 'radarNoiseMode', "clipped_gaussian", ...
            'radarNoiseStd', [0.05, 0.02], 'radarNoiseClip', [0.12, 0.05], 'radarErrorBound', [0.15, 0.06], ...
            'leaderProfileOverride', "hard_braking", 'Num_step_override', 16);
    else
        optsRun = struct('enabled', true, 'enableSafetyFilter', true, 'enableUpdate', false, ...
            'enableGradient', false, 'radarSeed', 202601, 'radarNoiseMode', "unbounded_gaussian", ...
            'radarNoiseStd', [0.0, 0.0], 'radarErrorBound', [0.0, 0.0], ...
            'leaderProfileOverride', "hard_braking", 'Num_step_override', 16);
    end
    [~, fOk] = SimulateTPF(struct('attack_type', "none"), tmpDir, sprintf('r7_ok_%d', useNoise), ...
        false, "proposed", true, testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsRun);
    rowOk = SummarizeCLGAExperimentMetrics(fOk, 'r7_ok', 0);
    verifyGreaterThan(testCase, rowOk.EnvCov_CheckedV0, 0);
    verifyGreaterThan(testCase, rowOk.EnvCov_CheckedOrd, 0);
    verifyEqual(testCase, rowOk.EnvCov_ViolV0, 0);
    verifyEqual(testCase, rowOk.EnvCov_ViolOrd, 0);
end

% --- Step 2: Freeze authorization when disturbance is missing / pending verification ---
fixture = testCase.TestData.regressionFixture;
w3_1 = fixture.r6Dynamic.window;
SR6 = struct('clga_options', fixture.r6Dynamic.options);

% Case 2a (Counterexample): Strip per-step exogTape disturbance AND saved clga_options disturbance
exStripped = rmfield(w3_1.exogTape, {'plantDisturbAccel', 'plantDisturbSource'});
optsStripped = rmfield(SR6.clga_options, 'plantDisturbAccel');
repCE = ReplayCLGAWindow(w3_1.snapshot, exStripped, w3_1.cBefore, optsStripped, struct('applyUpdate', true));
verifyEqual(testCase, repCE.disturbanceVerificationStatus, "pending_verification_unknown_disturbance");
verifyEqual(testCase, repCE.disturbanceRecoverySources, "unknown_default_zero");
verifyEqual(testCase, repCE.disturbanceSourceCategories, "unknown");
verifyTrue(testCase, isfinite(repCE.conditionalLoss)); % diagnostic trajectory & loss preserved
verifyEqual(testCase, repCE.edgeGradValid, [false, false]);
verifyEqual(testCase, repCE.cBefore, [0.5, 0.5], 'AbsTol', 1e-12);
verifyEqual(testCase, repCE.cAfter,  [0.5, 0.5], 'AbsTol', 1e-12);
verifyEqual(testCase, repCE.updateInfo.updatedEdgeCount, 0);
verifyTrue(testCase, all(repCE.updateInfo.frozenReason == "pending_verification_unknown_disturbance"));

% Case 2b: Old archive missing exogTape field AND caller omits real config ([] or partial struct)
repNoCfg1 = ReplayCLGAWindow(w3_1.snapshot, exStripped, w3_1.cBefore, [], struct('applyUpdate', true));
repNoCfg2 = ReplayCLGAWindow(w3_1.snapshot, exStripped, w3_1.cBefore, struct('enableUpdate', true), struct('applyUpdate', true));
normalizedMissing = CLGADefaultOptions(CLGADefaultOptions(optsStripped));
repNormalized = ReplayCLGAWindow(w3_1.snapshot, exStripped, w3_1.cBefore, normalizedMissing, struct('applyUpdate', true));
for rr = {repNoCfg1, repNoCfg2, repNormalized}
    rItem = rr{1};
    verifyEqual(testCase, rItem.disturbanceVerificationStatus, "pending_verification_unknown_disturbance");
    verifyEqual(testCase, rItem.disturbanceRecoverySources, "unknown_default_zero");
    verifyEqual(testCase, rItem.edgeGradValid, [false, false]);
    verifyEqual(testCase, rItem.cAfter, rItem.cBefore, 'AbsTol', 1e-12);
    verifyEqual(testCase, rItem.updateInfo.updatedEdgeCount, 0);
end

% Case 2c: Explicitly recorded zero disturbance (both per-step exogTape=0 and legacy scalar=0)
repR6Direct = ReplayCLGAWindow(w3_1.snapshot, w3_1.exogTape, w3_1.cBefore, optsStripped, struct('applyUpdate', true));
verifyEqual(testCase, repR6Direct.disturbanceVerificationStatus, "verified");
verifyEqual(testCase, repR6Direct.disturbanceSourceCategories, "exog_tape");
verifyEqual(testCase, repR6Direct.edgeGradValid, [true, true]);
verifyEqual(testCase, repR6Direct.cAfter, w3_1.cAfter, 'AbsTol', 1e-12);
verifyGreaterThan(testCase, repR6Direct.updateInfo.updatedEdgeCount, 0);

explicitZero = CLGADefaultOptions(CLGADefaultOptions(SR6.clga_options));
repLegZero = ReplayCLGAWindow(w3_1.snapshot, exStripped, w3_1.cBefore, explicitZero, struct('applyUpdate', true));
verifyEqual(testCase, repLegZero.disturbanceVerificationStatus, "verified");
verifyEqual(testCase, repLegZero.disturbanceSourceCategories, "legacy_saved_config");
verifyEqual(testCase, repLegZero.disturbanceRecoverySources, "recovered_from_clgaOpts_scalar");
verifyEqual(testCase, repLegZero.cAfter, w3_1.cAfter, 'AbsTol', 1e-12);

% Case 2d: Round 5 legacy archive recovery & TPLF Veh 2 Step 62 verification
w7 = fixture.r5Disturb.window; % starts at step 62
repR5 = ReplayCLGAWindow(w7.snapshot, w7.exogTape, w7.cBefore, fixture.r5Disturb.options, struct('applyUpdate', true));
verifyEqual(testCase, repR5.disturbanceVerificationStatus, "verified");
verifyEqual(testCase, repR5.disturbanceSourceCategories, "legacy_saved_config");
verifyEqual(testCase, repR5.disturbanceRecoverySources, "recovered_from_clgaOpts_vector_by_abs_step");
verifyEqual(testCase, repR5.nominalBranch.stepRecs{1}.uApplied, fixture.r5Disturb.expectedU, 'AbsTol', 1e-12);
verifyEqual(testCase, repR5.nominalBranch.stepRecs{1}.X_next(2), fixture.r5Disturb.expectedVelocity, 'AbsTol', 1e-12);
verifyEqual(testCase, repR5.nominalBranch.diffRecs{1}.r_pred, 0.005, 'AbsTol', 1e-12);
verifyFalse(testCase, any(repR5.nominalBranch.diffRecs{1}.edgeGradValid));
end

function testRound8LocalReferenceDirections(testCase)
% Use separate recorded trajectories, retaining their original plant, packets and radar.
fixture = testCase.TestData.regressionFixture;
samples = {fixture.r6Interior, fixture.r6Fixed};
for i = 1:numel(samples)
    w = samples{i}.window;
    snap = w.snapshot;
    snap.Q = 25 * snap.Q;  % Make omission of the reference direction measurable.
    tape = w.exogTape;
    for k = 1:numel(tape)
        tape(k).trustedRefs = struct([]);
        tape(k).Xdes = [];
    end
    opts = samples{i}.options;
    opts.mainOptimalityTol = 1e-10;
    opts.mainConstraintTol = 1e-10;
    opts.terminalBlendAlpha = 1.0;
    for policy = ["local_assumed", "constant_velocity_ego"]
        opts.v0LossFallbackPolicy = policy;
        r = ReplayCLGAWindow(snap, tape, w.cBefore, opts, struct('computeFD', true, ...
            'computeLayerBreakdown', true, 'fdEpsList', [1e-3, 1e-4, 1e-5]));
        verifyTrue(testCase, all(r.edgeGradValid));
        fixed = tape;
        for k = 1:numel(fixed)
            ref = r.nominalBranch.stepRecs{k}.ref;
            fixed(k).Xdes = ref.Xdes;
            fixed(k).xdesSource = ref.xdesSource; % A label does not make caller-supplied data endogenous.
        end
        rf = ReplayCLGAWindow(snap, fixed, w.cBefore, opts);
        verifyEqual(testCase, r.nominalBranch.uApplied_hist, rf.nominalBranch.uApplied_hist, 'AbsTol', 1e-12);
        verifyEqual(testCase, r.conditionalLoss, rf.conditionalLoss, 'AbsTol', 1e-12);
        shape = [r.nIn, numel(tape)];
        response = zeros(shape);
        for k = 1:numel(tape)
            response(:, k) = max(abs(r.nominalBranch.diffRecs{k}.DUstar - ...
                rf.nominalBranch.diffRecs{k}.DUstar), [], 1)';
        end
        [difference, idx] = max(response, [], 'all', 'linear');
        [edge, k] = ind2sub(shape, idx);
        verifyGreaterThan(testCase, difference, 0.01);
        verifyLessThan(testCase, r.fdReport.perEdge(edge).layerBreakdown{1}.perStepMainUstar(k), 0.02);
        for m = 1:r.nIn
            p = r.fdReport.perEdge(m);
            verifyTrue(testCase, all(p.scheme == "central"));
            verifyLessThan(testCase, max(p.absErr), 2e-5);
        end
        fprintf('R8 local reference window=%d policy=%s max DU contribution=%.6g max q error=%.6g\n', ...
            i, policy, difference, max([r.fdReport.perEdge.absErr]));
    end
end
end

function testRound9AutomaticHeadwayAndBranchReplay(testCase)
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>
diag = struct('tpf_reference_mode', "zheng");
scenario = struct('attack_type', "none");
opts = struct('enabled', true, 'enableUpdate', false, 'enableGradient', false, ...
    'fallbackTimeHeadway', 0.8, 'fallbackCTHActivationMode', "degraded_communication", ...
    'initialAuthorization', 0.0, 'Num_step_override', 5, 'minValidSamples', 2);
[~, matZero] = SimulateTPF(scenario,tmpDir,'auto_cth_c0',false,"proposed",true, ...
    testCase.TestData.paramFile,[],diag,opts);
Z = load(matZero);
v = 3;
r = Z.clga_results;
verifyEqual(testCase, reshape(r.gate_hist(2,v,[2 1]),1,[]), [1 1]);
verifyEqual(testCase, reshape(r.w_run_hist(2,v,[2 1]),1,[]), [0 0]);
verifyEqual(testCase, r.h_fb_eff_hist(2:end,v), 0.8 * ones(4,1), 'AbsTol', 1e-12);

w = r.window_records{v}{1};
ex = w.exogTape(1);
snap = w.snapshot;
replayOpts = Z.clga_options;
z = ReplayCLGAWindow(snap, ex, w.cBefore, replayOpts);
weightSlope = max(z.nominalBranch.stepRecs{1}.ref.lambdaRun);
needWeight = replayOpts.fallbackCTHEnterWeight;
q = ReplayCLGAWindow(snap, ex, (needWeight/weightSlope)*ones(1,2), replayOpts);
verifyTrue(testCase, q.nominalBranch.stepRecs{1}.ref.cthDirectionBoundary);
verifyFalse(testCase, any(q.edgeGradValid));
verifyEqual(testCase, q.nominalBranch.diffRecs{1}.extraTerminalSolves, 0);
verifyEqual(testCase, q.nominalBranch.diffRecs{1}.invalidReason, ...
    repmat("headway_switch_direction_unverified",1,2));

mid = 0.5 * (replayOpts.fallbackCTHEnterWeight + replayOpts.fallbackCTHRecoverWeight);
a = (mid/weightSlope)*ones(1,2);
idle = ReplayCLGAWindow(snap, ex, a, replayOpts);
verifyFalse(testCase, idle.nominalBranch.stepRecs{1}.ref.cthTargetActive);
snap.cth_degraded_prev = true; snap.h_fb_prev = 0.8;
holdMode = ReplayCLGAWindow(snap, ex, a, replayOpts);
verifyTrue(testCase, holdMode.nominalBranch.stepRecs{1}.ref.cthTargetActive);
restored = ReplayCLGAWindow(snap, ex, [0.6 0.6], replayOpts);
verifyFalse(testCase, restored.nominalBranch.stepRecs{1}.ref.cthTargetActive);
verifyNotEqual(testCase, holdMode.nominalBranch.branchSignature, restored.nominalBranch.branchSignature);

opts.initialAuthorization = 0.6;
opts.fallbackCTHRampTime = 0.2;
opts.forceCloseCommGateIntervals = [0.3 0.7];
opts.Num_step_override = 11;
[~, matGate] = SimulateTPF(scenario,tmpDir,'auto_cth_gate',false,"proposed",true, ...
    testCase.TestData.paramFile,[],diag,opts);
S = load(matGate); R = S.clga_results;
verifyEqual(testCase, R.h_fb_target_hist(4:7,v), 0.8 * ones(4,1), 'AbsTol', 1e-12);
verifyEqual(testCase, R.h_fb_eff_hist(2:end,v), ...
    [0;0;0.4;0.8;0.8;0.8;0.4;0;0;0], 'AbsTol', 1e-12);
for item = R.window_records{v}
    wi = item{1}; steps = [wi.exogTape.step];
    ri = ReplayCLGAWindow(wi.snapshot, wi.exogTape, wi.cBefore, S.clga_options);
    verifyEqual(testCase, ri.nominalBranch.h_fb_eff_hist, R.h_fb_eff_hist(steps,v)', 'AbsTol', 1e-12);
    verifyEqual(testCase, ri.nominalBranch.uApplied_hist, S.U(steps,v)', 'AbsTol', 1e-12);
end
end

function testRound7TerminalBlendGradientAndReplay(testCase)
% Round 7 Step 4 regression:
%   1) terminalBlendAlpha=1.0 reproduces default baseline terminal output & control trajectory verbatim.
%   2) When anchorCount==0 (zero_anchor_fallback_equilibrium_cruise), blending is skipped (alpha_eff=1.0).
%   3) Under terminalBlendAlpha=0.5 and h=0.8 s, on a window with non-zero shifted memory direction
%      [Sa_p(end,:); Sa_v(end,:)] for h>=2 AND active terminal projection (P1), online matches
%      ReplayCLGAWindow, FD branches read their own shifted endpoints, and q_KKT matches multi-eps q_FD.
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>

scenBias = struct('attack_type', "data_bias", 'attack_edges', [3, 1], ...
    'attack_starts', 0.1, 'attack_ends', 1.2, 'attack_type_by_edge', "data_bias", ...
    'attack_pulses', struct('start_time', [0.1, 0.4], 'end_time', [0.4, 1.2], ...
        'data_scale', [0.4, 16.0], 'physics_scale', [1.0, 1.0], 'attack_type', ["data_bias", "data_bias"]), ...
    'half_open_attack_intervals', true);

optsBase = struct('enabled', true, 'enableUpdate', false, 'initialAuthorization', 0.5, ...
    'fallbackTimeHeadway', 0.8, 'fallbackNominalSpeed', 20.0, ...
    'Qfb', diag([18, 4]), 'rhoSens', 0.8, 'windowLength', 6, 'minValidSamples', 3, ...
    'Num_step_override', 9, 'resetWindowOnModeChange', false, 'projFdEps', 1e-4, ...
    'projectionMaxStarts', 6, 'projectionLayer1EarlyStop', false, ...
    'terminalDiffMode', "strict_forward_consistent", ...
    'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);
optsA1 = optsBase; optsA1.terminalBlendAlpha = 1.0;

[~, fDef] = SimulateTPF(scenBias, tmpDir, 'r7_blend_def', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsBase);
[~, fA1]  = SimulateTPF(scenBias, tmpDir, 'r7_blend_a1', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsA1);
SDef = load(fDef); SA1 = load(fA1);
verifyEqual(testCase, SA1.U, SDef.U, 'AbsTol', 0);
verifyEqual(testCase, SA1.applied_terminal_target_hist, SDef.applied_terminal_target_hist, 'AbsTol', 0);
verifyFalse(testCase, any(SA1.clga_results.term_blend_applied_hist(2:end, :), 'all'));

% Zero independent anchors -> blending must NOT be applied (alpha_eff == 1.0)
P = load(testCase.TestData.paramFile);
VT = [P.Mass(3), P.R(3), P.g, P.f, P.Eta, P.Ca(3), P.Tao(3)];
Np = 5; Ts = 0.1; tau = (0:Np)' * Ts;
vCtx0 = struct('receiver', 3, 'step', 4, 'time', 0.3, 'Np', Np, 'Ts', Ts, ...
    'X0', [0, 20, 200], 'Vehicle_Type', VT, 'Xa', [tau*20, repmat(20, Np+1, 1)], ...
    'Q', zeros(2), 'R', 1.0, 'F', 10*eye(2), 'G', 5*eye(2));
rxEmpty = struct('edgeKey', [3, 2], 'timestamp', 0.3, 'packetReceived', false, 'packetAge', 2, ...
    'Xmsg_abs', NaN(Np+1, 2), 'Xmsg_prev_abs', [], 'prevPacketStepGap', 2, 'offset', 20, 'senderTrustParams', TrustParameters());
obsUnavail = struct('edgeKey', [3, 2], 'obsAvailable', false, 'pos_obs', NaN, 'vel_obs', NaN, ...
    'timestamp', 0.3, 'source', "none", 'uncertainty', [0, 0], 'rhoSens', 1.0);
leadNo = struct('available', false, 'pos_obs', NaN, 'vel_obs', NaN, 'errorBound', [0, 0], 'leadType', "vehicle");
optsZ = CLGADefaultOptions(struct('enabled', true, 'terminalBlendAlpha', 0.5), TrustParameters(), "TPF", 15);
stZ = StepCLGAVehicle(vCtx0, rxEmpty, obsUnavail, struct('sourceId', {}, 'available', {}, 'Xref', {}, 'yRef_T', {}), ...
    0.5, struct('T_hist', 1, 'gateState', true), 200*ones(Np,1), P.Torquebound(3,1)*ones(Np,1), ...
    P.Torquebound(3,2)*ones(Np,1), leadNo, 200, optsZ);
verifyFalse(testCase, stZ.termBlend.eligible);
verifyFalse(testCase, stZ.termBlend.blendApplied);
verifyEqual(testCase, stZ.termBlend.alpha_eff, 1.0, 'AbsTol', 1e-15);
sZ = struct('Sx', [0.3;0.2;0], 'Sa_p', zeros(Np+1,1), 'Sa_v', zeros(Np+1,1), ...
    'Su_prev', 0, 'edgeChainValid', true);
dZ = DifferentiateCLGAStep(stZ, sZ, struct('valid',false), optsZ);
verifyEqual(testCase, dZ.DyRaw, [0.3 + Np*Ts*0.2; 0.2], 'AbsTol', 1e-12);

% Alpha = 0.5 with h=0.8 s, non-zero shifted memory sensitivity on h>=2 AND active projection
optsA05 = optsBase; optsA05.terminalBlendAlpha = 0.5;
[~, fA05] = SimulateTPF(scenBias, tmpDir, 'r7_blend_a05', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsA05);
SA05 = load(fA05);
verifyTrue(testCase, all(SA05.clga_results.term_alpha_eff_hist(2:end, 3) == 0.5));
verifyTrue(testCase, all(SA05.clga_results.term_blend_applied_hist(2:end, 3)));
verifyTrue(testCase, any(SA05.terminal_projection_used_history(2:7, 3)), 'Must cover active projection on Veh 3.');

w3 = SA05.clga_results.window_records{3}{1}; % steps 2..7
rep05 = ReplayCLGAWindow(w3.snapshot, w3.exogTape, w3.cBefore, SA05.clga_options, ...
    struct('computeFD', true, 'fdEpsList', [1e-3, 1e-4, 1e-5]));
verifyEqual(testCase, rep05.nominalBranch.uApplied_hist, SA05.U(2:7, 3)', 'AbsTol', 1e-12);
verifyEqual(testCase, rep05.nominalBranch.term_alpha_eff_hist, 0.5 * ones(1, 6), 'AbsTol', 1e-15);
verifyEqual(testCase, rep05.conditionalLoss, w3.conditionalLoss, 'AbsTol', 1e-12);
verifyEqual(testCase, rep05.q_KKT, w3.q_KKT, 'AbsTol', 1e-12);

% Require a nonzero memory direction on the same step as active projection.
dyShiftNorms = arrayfun(@(h) norm(rep05.nominalBranch.diffRecs{h}.DyShift, 'fro'), 1:6);
activeSteps = cellfun(@(st) st.proj.projectionActive, rep05.nominalBranch.stepRecs);
verifyTrue(testCase, any(activeSteps & dyShiftNorms > 1e-6), ...
    'An active projection step must receive a nonzero shifted memory direction.');

% Verify multi-eps FD matches KKT gradient within tolerance
for m = 1:2
    pe = rep05.fdReport.perEdge(m);
    verifyTrue(testCase, rep05.edgeGradValid(m));
    verifyLessThanOrEqual(testCase, pe.absErr(2), 5e-4);
end
end

function testRound10TrustedReferenceWindowSegmentation(testCase)
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>
opts = struct('enabled', true, 'enableUpdate', true, 'windowLength', 10, ...
    'minValidSamples', 3, 'tauQ', 0, 'initialAuthorization', 0.5, ...
    'Num_step_override', 13, 'resetWindowOnModeChange', true, ...
    'v0AvailableSchedule', struct('vehicle', 3, 't_start', 0.4, 't_end', 0.8, 'available', false));
[~, matFile] = SimulateTPLFProposed(struct('attack_type', "none"), tmpDir, 'trusted_window', ...
    false, true, testCase.TestData.paramFile, [], struct('terminal_admission_mode', "direct_evidence"), opts);
S = load(matFile, 'U', 'clga_results', 'clga_options');
wins = S.clga_results.window_records{3};
verifyGreaterThanOrEqual(testCase, numel(wins), 3);
for k = 1:numel(wins)
    w = wins{k};
    hasTrusted = arrayfun(@(ex) ~isempty(ex.trustedRefs), w.exogTape);
    verifyTrue(testCase, all(hasTrusted) || ~any(hasTrusted));
    if k < 3
        verifyEqual(testCase, w.closeReason, "trusted_source_transition_truncated");
    end
    replay = ReplayCLGAWindow(w.snapshot, w.exogTape, w.cBefore, S.clga_options);
    steps = [w.exogTape.step];
    verifyEqual(testCase, replay.nominalBranch.uApplied_hist, S.U(steps, 3)', 'AbsTol', 1e-12);
    verifyEqual(testCase, replay.conditionalLoss, w.conditionalLoss, 'AbsTol', 1e-12);
end
end

function testRound10RetainedSafetyObservationAndHeadwayMetrics(testCase)
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>
% The known simulated plant must satisfy every claimed safety envelope,
% including when optional disturbance validation is switched off.
for validateEnvelope = [false, true]
    base = struct('enabled', true, 'enableSafetyFilter', true, ...
        'validateDisturbanceEnvelope', validateEnvelope, 'Num_step_override', 13);
    badDisturbance = base;
    badDisturbance.plantDisturbAccel = 0.1 * ones(13, 1);
    badDisturbance.egoDisturbAccelMax = 0;
    verifyError(testCase, @() SimulateTPF(struct('attack_type', "none"), tmpDir, ...
        'invalid_disturbance', false, "proposed", true, testCase.TestData.paramFile, [], ...
        struct('tpf_reference_mode', "zheng"), badDisturbance), 'CLGA:DisturbanceExceedsSafetyBound');
    badRoll = base; badRoll.leadRollDecel = 0;
    verifyError(testCase, @() SimulateTPF(struct('attack_type', "none"), tmpDir, ...
        'invalid_roll', false, "proposed", true, testCase.TestData.paramFile, [], ...
        struct('tpf_reference_mode', "zheng"), badRoll), 'CLGA:FleetRollExceedsSafetyBound');
    badDrag = base; badDrag.leadDragCoeffMax = 0;
    verifyError(testCase, @() SimulateTPF(struct('attack_type', "none"), tmpDir, ...
        'invalid_drag', false, "proposed", true, testCase.TestData.paramFile, [], ...
        struct('tpf_reference_mode', "zheng"), badDrag), 'CLGA:FleetDragExceedsSafetyBound');
    badFloor = base; badFloor.leadMinVelocity = 0;
    verifyError(testCase, @() SimulateTPF(struct('attack_type', "none"), tmpDir, ...
        'invalid_floor', false, "proposed", true, testCase.TestData.paramFile, [], ...
        struct('tpf_reference_mode', "zheng"), badFloor), 'CLGA:UnverifiedFleetVelocityFloor');
end
for field = {'leadRollDecel', 'leadDragCoeffMax'}
    badResistance = struct('enabled', true); badResistance.(field{1}) = NaN;
    verifyError(testCase, @() CLGADefaultOptions(badResistance), 'CLGA:InvalidLeadResistanceBound');
end
verifyError(testCase, @() CLGADefaultOptions(struct('safetyModelVelMin', -Inf)), ...
    'CLGA:InvalidModelVelDomain');
verifyError(testCase, @() CLGADefaultOptions(struct('leadWorstBrake', -Inf)), ...
    'CLGA:InvalidBrakeBound');
opts = struct('enabled', true, 'enableUpdate', false, 'Num_step_override', 13, ...
    'safetyStaleMaxSteps', 3, 'fallbackTimeHeadway', 0.8, ...
    'fallbackCTHActivationMode', "degraded_communication", ...
    'occlusionSchedule', struct('receiver', 8, 'sender', 7, 't_start', 0.3, 't_end', 0.9));
[~, matFile] = SimulateTPF(struct('attack_type', "none"), tmpDir, 'retained_safety', ...
    false, "proposed", true, testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), opts);
S = load(matFile);
cr = S.clga_results;
retained = find(cr.safety_observation_source_hist(:, 8) == "retained_independent_observation");
missing = find(cr.safety_status_hist(:, 8) == "unverified_no_lead_obs");
verifyEqual(testCase, cr.safety_observation_age_hist(retained, 8)', [1, 2, 3]);
verifyGreaterThanOrEqual(testCase, numel(missing), 2);
P = load(testCase.TestData.paramFile);
verifyEqual(testCase, S.U(missing, 8), repmat(P.Torquebound(8, 1), numel(missing), 1), 'AbsTol', 1e-12);
verifyFalse(testCase, any(cr.grad_valid_hist(missing, 8)));
vehicleType = [P.Mass(8), P.R(8), P.g, P.f, P.Eta, P.Ca(8), P.Tao(8)];
X0 = [S.Position(1, 8), S.Velocity(1, 8), S.Torque(1, 8)];
noLead = struct('available', false, 'pos_obs', NaN, 'vel_obs', NaN, 'errorBound', [0, 0]);
unverified = FilterCLGAInput(0, X0, vehicleType, S.Ts, P.Torquebound(8, 1), ...
    P.Torquebound(8, 2), noLead, S.clga_options);
verifyEqual(testCase, unverified.safetyStatus, "unverified_no_lead_obs");
verifyEqual(testCase, unverified.uApplied, P.Torquebound(8, 1));
verifyFalse(testCase, unverified.gradValid);
expiredLead = struct('available', true, 'pos_obs', X0(1) + 20, 'vel_obs', X0(2), ...
    'errorBound', [0, 0], 'ageSteps', 4);
expired = FilterCLGAInput(0, X0, vehicleType, S.Ts, P.Torquebound(8, 1), ...
    P.Torquebound(8, 2), expiredLead, S.clga_options);
verifyEqual(testCase, expired.safetyStatus, "unverified_no_lead_obs");
verifyEqual(testCase, expired.uApplied, P.Torquebound(8, 1));
verifyFalse(testCase, expired.gradValid);
% The full radar uncertainty interval must fit the declared model domain.
% Checking only the measured center would incorrectly certify both cases.
for vObs = [S.clga_options.safetyModelVelMax - 0.1, ...
            S.clga_options.safetyModelVelMin + 0.1]
    boundedLead = struct('available', true, 'pos_obs', X0(1) + 1000, ...
        'vel_obs', vObs, 'errorBound', [0, 1], 'leadType', "vehicle");
    outside = FilterCLGAInput(0, X0, vehicleType, S.Ts, P.Torquebound(8, 1), ...
        P.Torquebound(8, 2), boundedLead, S.clga_options);
    verifyEqual(testCase, outside.safetyStatus, "out_of_model_domain");
    verifyEqual(testCase, outside.uApplied, P.Torquebound(8, 1));
    verifyFalse(testCase, outside.gradValid);
end
boundedLead.vel_obs = X0(2);
inside = FilterCLGAInput(0, X0, vehicleType, S.Ts, P.Torquebound(8, 1), ...
    P.Torquebound(8, 2), boundedLead, S.clga_options);
verifyEqual(testCase, inside.safetyStatus, "proven_nonempty");
% A rollout that starts inside the domain but leaves it during the certified
% horizon must become uncertified for both the predecessor and ego plant.
nearBoundaryLead = struct('available', true, 'pos_obs', X0(1) + 1000, ...
    'vel_obs', S.clga_options.safetyModelVelMin + 0.1, ...
    'errorBound', [0, 0], 'leadType', "vehicle");
leadRolloutOut = FilterCLGAInput(0, X0, vehicleType, S.Ts, P.Torquebound(8, 1), ...
    P.Torquebound(8, 2), nearBoundaryLead, S.clga_options);
verifyEqual(testCase, leadRolloutOut.safetyStatus, "out_of_model_domain");
nearBoundaryEgo = X0; nearBoundaryEgo(2) = S.clga_options.safetyModelVelMin + 0.1;
leadWellInDomain = boundedLead; leadWellInDomain.pos_obs = nearBoundaryEgo(1) + 1000;
egoRolloutOut = FilterCLGAInput(P.Torquebound(8, 1), nearBoundaryEgo, vehicleType, ...
    S.Ts, P.Torquebound(8, 1), P.Torquebound(8, 2), leadWellInDomain, S.clga_options);
verifyEqual(testCase, egoRolloutOut.safetyStatus, "unproven_within_budget");
verifyFalse(testCase, egoRolloutOut.gradValid);
for field = {'leadRollDecel', 'leadDragCoeffMax'}
    badOptions = S.clga_options; badOptions.(field{1}) = NaN;
    invalidBound = FilterCLGAInput(0, X0, vehicleType, S.Ts, P.Torquebound(8, 1), ...
        P.Torquebound(8, 2), boundedLead, badOptions);
    verifyEqual(testCase, invalidBound.safetyStatus, "unproven_within_budget");
    verifyEqual(testCase, invalidBound.uApplied, P.Torquebound(8, 1));
    verifyFalse(testCase, invalidBound.gradValid);
end
boundedLead.leadType = "leader_v0";
boundedLead.vel_obs = 0.2;
leaderAtFloor = FilterCLGAInput(0, X0, vehicleType, S.Ts, P.Torquebound(8, 1), ...
    P.Torquebound(8, 2), boundedLead, S.clga_options);
verifyEqual(testCase, leaderAtFloor.safetyStatus, "proven_nonempty");
for step = retained'
    if cr.safety_status_hist(step, 8) == "proven_nonempty"
        pLower = reshape(cr.safety_p_lead_lb_hist(step, 8, :), [], 1);
        n = min(numel(pLower), size(S.Position, 1) - step + 1);
        verifyLessThanOrEqual(testCase, pLower(1:n) - S.Position(step:step+n-1, 7), 1e-10);
    end
end
for k = 1:numel(cr.window_records{8})
    w = cr.window_records{8}{k};
    replay = ReplayCLGAWindow(w.snapshot, w.exogTape, w.cBefore, S.clga_options);
    steps = [w.exogTape.step];
    verifyEqual(testCase, replay.nominalBranch.uApplied_hist, S.U(steps, 8)', 'AbsTol', 1e-10);
end
metrics = SummarizeCLGAExperimentMetrics(matFile, 'headway', NaN);
gaps = -diff([S.x0(:), S.Position], 1, 2);
h = cr.h_fb_eff_hist(2:end, :);
err = gaps(2:end, :) - S.d - h .* (S.Velocity(2:end, :) - S.clga_options.fallbackNominalSpeed);
verifyEqual(testCase, metrics.Ed_CTH_RMS, sqrt(mean(err.^2, 'all')), 'AbsTol', 1e-12);
verifyEqual(testCase, metrics.SafeCnt_RetainedLeadObs, numel(retained));
verifyEqual(testCase, metrics.GradientEnabled, 1);
verifyEqual(testCase, metrics.GradEdgeEvaluatedCount, (size(S.Position, 1) - 1) * size(S.topology_edges, 1));

noGradient = struct('enabled', true, 'enableGradient', false, 'Num_step_override', 3);
[~, noGradientFile] = SimulateTPF(struct('attack_type', "none"), tmpDir, 'no_gradient', ...
    false, "proposed", true, testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), noGradient);
noGradientMetrics = SummarizeCLGAExperimentMetrics(noGradientFile, 'no_gradient', NaN);
verifyEqual(testCase, noGradientMetrics.GradientEnabled, 0);
verifyTrue(testCase, isnan(noGradientMetrics.GradValidRate));
verifyTrue(testCase, isnan(noGradientMetrics.GradEdgeValidRate));
verifyEqual(testCase, noGradientMetrics.GradEdgeEvaluatedCount, 0);
end

function testRound10ScaledFixedTerminalRetries(testCase)
fixture = testCase.TestData.regressionFixture;
samples = [fixture.r9Cases, fixture.r10DynamicCases];
for i = 1:numel(samples)
    step = samples{i}.step;
    opts = samples{i}.options;
    opts.disableTerminalGrad = true;
    w = samples{i}.window;
    last = find([w.exogTape.step] == step, 1);
    replay = ReplayCLGAWindow(w.snapshot, w.exogTape(1:last), w.cBefore, opts);
    st = replay.nominalBranch.stepRecs{end};
    dr = replay.nominalBranch.diffRecs{end};
    verifyTrue(testCase, st.solverRec.scaled_retry_used);
    verifyTrue(testCase, st.solveOk);
    verifyLessThan(testCase, st.solverRec.ceq_violation, 1e-4);
    verifyLessThan(testCase, dr.r_stat, opts.tauKKT);
    verifyLessThan(testCase, dr.r_comp, opts.tauKKT);
end
end

function testRound10EquilibratedKKTWithLargeFallbackWeights(testCase)
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>
opts = struct('enabled', true, 'enableUpdate', false, 'initialAuthorization', 0.5, ...
    'Qfb', diag([1e5, 1e9]), 'windowLength', 6, 'minValidSamples', 3, ...
    'Num_step_override', 8);
[~, matFile] = SimulateTPF(struct('attack_type', "none"), tmpDir, 'scaled_kkt', ...
    false, "proposed", true, testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), opts);
S = load(matFile, 'clga_results', 'clga_options');
w = S.clga_results.window_records{3}{1};
r = ReplayCLGAWindow(w.snapshot, w.exogTape, w.cBefore, S.clga_options, ...
    struct('computeFD', true, 'fdEpsList', [1e-3, 1e-4, 1e-5]));
rawCond = cellfun(@(d) d.kktCondRaw, r.nominalBranch.diffRecs);
scaledCond = cellfun(@(d) d.kktCond, r.nominalBranch.diffRecs);
verifyTrue(testCase, any(rawCond > S.clga_options.kktCondTol));
verifyTrue(testCase, all(scaledCond < S.clga_options.kktCondTol));
verifyTrue(testCase, all(r.edgeGradValid));
for m = 1:r.nIn
    e = r.fdReport.perEdge(m);
    tolerance = 1e-4 + 5e-3 * max(abs(r.q_KKT(m)), abs(e.qFD(1)));
    verifyLessThanOrEqual(testCase, abs(r.q_KKT(m) - e.qFD(1)), tolerance);
    verifyFalse(testCase, e.branchChanged(1));
end
end

function testRound10SkipTerminalDirectionsAfterMainFailure(testCase)
sample = testCase.TestData.regressionFixture.r9Cases{1};
w = sample.window;
opts = sample.options;
opts.disableTerminalGrad = true;
idx = find([w.exogTape.step] == sample.step, 1);
r = ReplayCLGAWindow(w.snapshot, w.exogTape(1:idx), w.cBefore, opts);
st = r.nominalBranch.stepRecs{end};
verifyTrue(testCase, st.proj.projectionActive);
st.solveOk = false;
opts.disableTerminalGrad = false;
meta = w.exogTape(idx).evalNextMeta;
obs = struct('valid', true, 'p_ind', meta.p_true_next + meta.w_p_next, ...
    'v_ind', meta.v_true_next + meta.w_v_next, 'd_ref', meta.d_ref, 'deltaUValid', true);
d = DifferentiateCLGAStep(st, [], obs, opts);
verifyEqual(testCase, d.extraTerminalSolves, 0);
verifyFalse(testCase, any(d.edgeGradValid));
verifyTrue(testCase, all(d.invalidReason == "main_dmpc_not_optimal"));
verifyTrue(testCase, isfinite(d.ell));
end

function testNoDirGradHeuristicAndCLGAPlotEntry(testCase)
% Verifies Method §12.5 trust_heuristic no-directional-gradient update rule
% (online + ReplayCLGAWindow parity) and PlotFigures("clga", ...) export.
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>

optsH = struct('enabled', true, 'enableUpdate', true, 'enableGradient', false, ...
    'authorizationUpdateRule', "trust_heuristic", 'initialAuthorization', 0.5, ...
    'chiCap', 1.0, 'deltaMax', 0.15, 'windowLength', 5, 'minValidSamples', 3, ...
    'Num_step_override', 12);
[~, matH] = SimulateTPF(struct('attack_type', "none"), tmpDir, 'trust_heur', ...
    false, "proposed", true, testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), optsH);
SH = load(matH);
w1 = SH.clga_results.window_records{3}{1};
verifyGreaterThan(testCase, w1.cAfter(1), w1.cBefore(1) + 0.05);
repH = ReplayCLGAWindow(w1.snapshot, w1.exogTape, w1.cBefore, SH.clga_options, ...
    struct('computeFD', false, 'applyUpdate', true));
verifyEqual(testCase, repH.cAfter, w1.cAfter, 'AbsTol', 1e-12);
verifyEqual(testCase, w1.delta, w1.cAfter - w1.cBefore);
verifyEqual(testCase, repH.updateInfo.delta, w1.delta, 'AbsTol', 1e-12);
verifyEqual(testCase, repH.updateInfo.updatedEdgeMask, w1.updatedEdgeMask);
verifyEqual(testCase, repH.updateInfo.updatedEdgeCount, w1.updatedEdgeCount);


rowH = SummarizeCLGAExperimentMetrics(matH, 'trust_heur', 0);
verifyTrue(testCase, isfinite(rowH.CommonTaskLoss_Fix20));

figOut = PlotFigures("clga", matH, fullfile(tmpDir, 'figs'), 'Labels', "TrustHeuristic", 'Receiver', 3);
verifyTrue(testCase, isfile(figOut.fig_file));
verifyTrue(testCase, isfile(figOut.png_file));
verifyTrue(testCase, isfile(figOut.pdf_file));
end

function testAuthorizationReportsRealizedBoundedStep(testCase)
opts = CLGADefaultOptions(struct('enableUpdate', true, 'learningRate', 1, 'tauQ', 0.05));
c = [0.5, 1, 0.5, 0.98];
q = [0.04, -0.2, 0.145, -0.2];
[cAfter, info] = UpdateCLGAAuthorization(c, q, true(size(c)), 5, 5*ones(size(c)), zeros(size(c)), opts);
verifyEqual(testCase, cAfter, [0.5, 1, 0.405, 1], 'AbsTol', 1e-12);
verifyEqual(testCase, info.delta, cAfter - c);
verifyEqual(testCase, info.updatedEdgeMask, [false, false, true, true]);
verifyEqual(testCase, info.updatedEdgeCount, 2);
verifyEqual(testCase, info.frozenReason, ["within_deadzone", "clamped_at_bound", "", ""]);
opts.authorizationUpdateRule = "trust_heuristic";
[cAfter, info] = UpdateCLGAAuthorization(c, q, false(size(c)), 5, 5*ones(size(c)), zeros(size(c)), ...
    opts, [0.5, 1, 0.405, 1]);
verifyEqual(testCase, cAfter, [0.5, 1, 0.405, 1], 'AbsTol', 1e-12);
verifyEqual(testCase, info.delta, cAfter - c);
verifyEqual(testCase, info.updatedEdgeMask, [false, false, true, true]);
verifyEqual(testCase, info.updatedEdgeCount, 2);
end

function testPaperPresetNormalization(testCase)
[preset, overrides] = CLGADefaultOptions("paper_formal", [], "TPLF", 20);
verifyEqual(testCase, preset, CLGADefaultOptions('paper_formal', [], "TPLF", 20));
verifyTrue(testCase, all(isfield(preset, {'Qfb','W_T','authorizationUpdateRule','provenance'})));
verifyEqual(testCase, preset.provenance.preset, "paper_formal");
verifyEqual(testCase, preset.trustedLeaderVehicles, 1:20);
verifyFalse(testCase, isfield(overrides, 'trustedLeaderVehicles'));
verifyError(testCase, @() CLGADefaultOptions("paper_fromal"), 'CLGA:UnknownPreset');
verifyError(testCase, @() CLGADefaultOptions(["paper_formal", "paper_formal"]), 'CLGA:UnknownPreset');
end

function testAnalyticalLayer1MapMatchesForwardFD(testCase)
X = [12, 20, 150];
veh = [1500, 0.3, 9.81, 0.01, 0.9, 0.3, 0.25];
Np = 5; Ts = 0.1;
lb = -800 * ones(Np, 1); ub = 900 * ones(Np, 1);
u0 = 150 * ones(Np,1);
y = [32, 35];
opts = CLGADefaultOptions(struct('terminalDiffMode',"analytical_layer1_kkt"));
sol = ProjectCLGATerminal(X,y,veh,Np,Ts,lb,ub,u0,opts);
verifyTrue(testCase, sol.projectionActive && sol.valid);
verifyEqual(testCase, sol.layer1KktStatus, "accepted");
fdOpts = opts;
fdOpts.terminalDiffMode = "strict_forward_consistent";
dX = [0.3, -0.2, 0.4];
dY = [0.4, 0.5];
h = 1e-3;
plus = ProjectCLGATerminal(X+h*dX,y+h*dY,veh,Np,Ts,lb,ub,u0,fdOpts);
minus = ProjectCLGATerminal(X-h*dX,y-h*dY,veh,Np,Ts,lb,ub,u0,fdOpts);
verifyTrue(testCase, plus.projectionActive && minus.projectionActive && plus.valid && minus.valid);
fd = (plus.yStar_T-minus.yStar_T)' / (2*h);
analytical = sol.C_ybar*dY' + sol.C_x*dX';
verifyLessThan(testCase, norm(analytical-fd,inf), 1e-4 * max(1,norm(fd,inf)));
end

function testPacketGateOnlyReceivesDropsAndRecovers(testCase)
opt = CLGADefaultOptions(struct('admissionMode',"packet_gate_only"));
Np = 3; Ts = 0.1;
rx = struct('edgeKey',[3 2], 'packetReceived',true, ...
    'Xmsg_abs',[20+Ts*20*(0:Np)', 20*ones(Np+1,1)]);
obs = struct('obsAvailable',true,'pos_obs',0,'vel_obs',0);
[state, trust] = EvaluateCLGAEdgeDPF(rx, obs, Np, Ts, [], opt);
verifyEqual(testCase, [state.dpf.lambdaRun, state.dpf.lambdaTer, state.dpf.gate], [1 1 1]);
verifyTrue(testCase, isnan(state.dpf.R_phy));
rx.Xmsg_abs(2, 2) = NaN;
[state, trust] = EvaluateCLGAEdgeDPF(rx, obs, Np, Ts, trust, opt);
verifyEqual(testCase, [state.dpf.lambdaRun, state.dpf.lambdaTer, state.dpf.gate], [1 1 0]);
verifyEqual(testCase, trust.T_hist, 0);
rx.Xmsg_abs(2, 2) = 20;
[state, trust] = EvaluateCLGAEdgeDPF(rx, obs, Np, Ts, trust, opt);
verifyEqual(testCase, [state.dpf.lambdaRun, state.dpf.lambdaTer, state.dpf.gate], [1 1 1]);
verifyEqual(testCase, trust.T_hist, 1);
end

function testGradientChainBreakReopensAndReplays(testCase)
tmpDir = tempname; mkdir(tmpDir);
cleaner = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>
disturbance = zeros(12,1); disturbance(5:6) = 0.05;
opts = struct('Num_step_override',12, 'enableUpdate',true, 'initialAuthorization',0.5, ...
    'windowLength',6, 'minValidSamples',2, 'resetWindowOnGradChainBreak',true, ...
    'plantDisturbAccel',disturbance, 'egoDisturbAccelMax',0.05);
[~, pathname] = SimulateTPF(struct('attack_type',"none"), tmpDir, 'chain_reset', ...
    false, "proposed", true, testCase.TestData.paramFile, [], struct('tpf_reference_mode',"zheng"), opts);
S = load(pathname);
windows = S.clga_results.window_records{3};
verifyTrue(testCase, any(cellfun(@(w) w.closeReason == "grad_chain_broken_truncated", windows)));
assertTrue(testCase, any(cellfun(@(w) w.startStep == 7, windows)));
for k = 1:numel(windows)
    w = windows{k};
    if ismember(w.endStep, [5 6])
        verifyEqual(testCase, w.closeReason, "grad_chain_broken_truncated");
        verifyEqual(testCase, w.cAfter, w.cBefore);
        verifyFalse(testCase, any(w.edgeGradValid));
        verifyEqual(testCase, w.nextAuthApplyStep, w.endStep+1);
    end
    rep = ReplayCLGAWindow(w.snapshot,w.exogTape,w.cBefore,S.clga_options, ...
        struct('applyUpdate',true,'validSampleMask',w.validSampleMask));
    verifyEqual(testCase, rep.edgeGradValid, w.edgeGradValid);
    verifyEqual(testCase, rep.cAfter, w.cAfter,'AbsTol',1e-10);
end
end

function testPaper5FigPlotDispatchAndRealizedUpdateCount(testCase)
verifyError(testCase,@() PlotFigures("clga_paper_5fig","invalid"),'CLGA:UnsafePaperOutput');
w=struct('cBefore',[0.5,0.5,0.5],'cAfter',[0.5,0.6,0.5], ...
    'q_KKT',[0,0.02,NaN],'edgeGradValid',[true,true,false], ...
    'frozenReason',["","","edge_gradient_invalid"],'updatedEdgeMask',[true,true,true]);
classification=CLGA5FigWindowStats(w,1e-3);
verifyEqual(testCase,classification.updated,[false,true,false]);
verifyEqual(testCase,classification.deadzone,[true,false,false]);
verifyEqual(testCase,classification.frozen,[false,false,true]);
end

function testPaper5FigCompactDispatchAndStyleAudit(testCase)
source = 'paper_5fig_20261205';
output = 'paper_5fig_compact_20261205';
verifyError(testCase,@() PlotFigures("clga_paper_5fig_compact",source,"invalid"),'CLGA:UnsafeCompactOutput');
project = fileparts(which('SetupPaths'));
path = fullfile(project,'results_clga_v25',output,'figures');
result = PlotFigures("clga_paper_5fig_compact",source,output,numel(dir(fullfile(path,'*.fig')))==5);
c = result.checks;
verifyEqual(testCase,c.Panels,[4;3;3;2;2]);
verifyEqual(testCase,c.CheckedPoints(1),3692);
verifyEqual(testCase,c{:,{'Insets','ForbiddenTerms','NonTimesAxes','BoldObjects','BoxedLegends','VerticalGridAxes'}},zeros(5,6));
verifyLessThan(testCase,max(c.MaxAbsDiff),1e-12);
verifyTrue(testCase,all(c.Passed));
end
function testOriginalAttackSlowDriftParity(testCase)
Ts = 0.1;
message = [(100:107)', (21:28)'];
comm = message - [40, 0];
scenario = struct('attack_edges', [6 4], 'attack_starts', 2.5, ...
    'attack_pulses', struct('start_time', [2.5 11]));
cfg = struct('position_bias', 5, 'velocity_bias', 3, ...
    'physics_tail_length', 3, 'physics_acc_excess', 0.5);
sched = struct('active', true, 'effective_type', "slow_drift", ...
    'data_scale', 0.7, 'physics_scale', 0.6, 'pulse_index', 1);
for pulse = 1:2
    sched.pulse_index = pulse;
    startTime = scenario.attack_pulses.start_time(pulse);
    for tNow = startTime + [0 0.2 0.9]
        elapsed = max(0, tNow-startTime+Ts);
        pBias = 0.7*0.35*elapsed;
        vBias = 0.7*0.25*elapsed;
        tau = (0:7)'*Ts;
        [actualComm, actualMsg] = ApplyOriginalAttack( ...
            message, comm, 6, 4, sched, scenario, cfg, Ts, tNow);
        verifyEqual(testCase, actualMsg, [message(:,1)+pBias+tau*vBias, message(:,2)+vBias]);
        verifyEqual(testCase, actualComm, [comm(:,1)+pBias+tau*vBias, comm(:,2)+vBias]);
    end
end
verifyError(testCase, @() ApplyOriginalAttack(message, comm, 6, 4, sched, scenario, cfg, Ts), ...
    'CLGA:OriginalAttackTimeRequired');
for kind = ["mixed", "data_bias", "physics_envelope", "none"]
    sched.effective_type = kind;
    [c8, m8] = ApplyOriginalAttack(message, comm, 6, 4, sched, scenario, cfg, Ts);
    [c9, m9] = ApplyOriginalAttack(message, comm, 6, 4, sched, scenario, cfg, Ts, 12.2);
    verifyEqual(testCase, typecast(c8(:), 'uint64'), typecast(c9(:), 'uint64'));
    verifyEqual(testCase, typecast(m8(:), 'uint64'), typecast(m9(:), 'uint64'));
end
end
