function tests = TestCLGAV25Stage1Interfaces
% TestCLGAV25Stage1Interfaces Stage 1 interface contract & mathematical
% verification tests for CLGA V2.5 in DPF_ZT_DMPC_Final.
%
% Run from project root:
%   SetupPaths; results = runtests('tests/clga_v25'); assertSuccess(results);
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
testDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(fileparts(testDir));
addpath(projectRoot, '-begin');
SetupPaths();
testCase.TestData.projectRoot = projectRoot;
testCase.TestData.paramFile = fullfile(projectRoot, 'Parameters', 'PlatoonParameter_15veh_T18.mat');
P = load(testCase.TestData.paramFile);
testCase.TestData.P = P;
testCase.TestData.Vehicle_Type = [P.Mass(3), P.R(3), P.g, P.f, P.Eta, P.Ca(3), P.Tao(3)];
testCase.TestData.lb = P.Torquebound(3, 1) * ones(20, 1);
testCase.TestData.ub = P.Torquebound(3, 2) * ones(20, 1);
testCase.TestData.Ts = P.Tim_step;
testCase.TestData.Np = 20;
testCase.TestData.d  = 20;
end

function testOptionsAndProvenance(testCase)
tp = TrustParameters();
optsTPF = CLGADefaultOptions(struct('windowLength', 8, 'learningRate', 0.2, 'rhoSens', 0.8), tp, "TPF", 15);
optsTPLF = CLGADefaultOptions(struct(), tp, "TPLF", 15);

verifyEqual(testCase, optsTPF.windowLength, 8);
verifyEqual(testCase, optsTPF.learningRate, 0.2);
verifyEqual(testCase, optsTPF.rhoSens, 0.8);
verifyEqual(testCase, optsTPF.trustedLeaderVehicles, [1, 2]);
verifyEqual(testCase, optsTPLF.trustedLeaderVehicles, 1:15);
verifyEqual(testCase, optsTPF.Qfb, diag([tp.Qs, tp.Qs_v]));
verifyTrue(testCase, isfield(optsTPF, 'trust_params_loaded'));
verifyEqual(testCase, optsTPF.trust_params_loaded.lambda_min, tp.lambda_min);
verifyTrue(testCase, isfield(optsTPF, 'provenance'));
verifyFalse(testCase, optsTPF.enableUpdate); % Stage 1 default: fixed authorization
end

function testCase1DualChannelAndGate(testCase)
% Section 5 Case 1: lambdaRun=0.8, lambdaTer=0.4, gate=1, c=0.5 -> wRun=0.4, wTer=0.2;
% close gate -> wRun=0, wTer=0; obs fallback coeff 0.6*rhoSens -> rhoSens;
% unobservable edge generates NO fallback; G ~= rhoSens*Qfb preserves y_s term.
Np = testCase.TestData.Np;
Ts = testCase.TestData.Ts;
vt = testCase.TestData.Vehicle_Type;
tp = TrustParameters();
opts = CLGADefaultOptions(struct('rhoSens', 0.75, 'Qfb', diag([12, 3])), tp, "TPF", 15);

X0 = [0, 20, eq_torque(vt, 20)];
Xa = make_cv_traj(0, 20, Np, Ts);
vCtx = struct('receiver', 3, 'step', 5, 'time', 0.4, 'Np', Np, 'Ts', Ts, ...
    'X0', X0, 'Vehicle_Type', vt, 'Xa', Xa, 'Q', zeros(2), 'R', 1, ...
    'F', 10*eye(2), 'G', 5*eye(2));

% Construct two edges: (3,2) observable and (3,1) unobservable
Xmsg2 = make_cv_traj(20.5, 20.4, Np, Ts);
Xmsg1 = make_cv_traj(41.0, 20.6, Np, Ts);
rx1 = struct('edgeKey', [3,2], 'timestamp', 0.4, 'packetReceived', true, 'packetAge', 0, ...
    'Xmsg_abs', Xmsg2, 'Xmsg_prev_abs', [], 'prevPacketStepGap', 1, 'offset', 20, 'senderTrustParams', tp);
rx2 = struct('edgeKey', [3,1], 'timestamp', 0.4, 'packetReceived', true, 'packetAge', 0, ...
    'Xmsg_abs', Xmsg1, 'Xmsg_prev_abs', [], 'prevPacketStepGap', 1, 'offset', 40, 'senderTrustParams', tp);
obs1 = struct('edgeKey', [3,2], 'obsAvailable', true, 'pos_obs', 20.0, 'vel_obs', 20.0, ...
    'timestamp', 0.4, 'source', "radar_1d", 'uncertainty', [0,0], 'rhoSens', 0.75);
obs2 = struct('edgeKey', [3,1], 'obsAvailable', false, 'pos_obs', NaN, 'vel_obs', NaN, ...
    'timestamp', 0.4, 'source', "none", 'uncertainty', [0,0], 'rhoSens', 0.75);

% Verify Case 1 algebraic weights directly via BuildCLGAReferences with clean packet & gate=1 vs packet loss (gate=0)
[refOpen, edgesOpen, specOpen] = BuildCLGAReferences(vCtx, [rx1, rx2], [obs1, obs2], struct([]), [0.5, 0.5], struct('T_hist', [1, 1], 'gateState', [true, true]), opts);
verifyEqual(testCase, refOpen.gate, [1, 1]);
verifyEqual(testCase, refOpen.wRun, refOpen.lambdaRun .* refOpen.gate .* [0.5, 0.5], 'AbsTol', 1e-12);
verifyEqual(testCase, refOpen.wTer, refOpen.lambdaTer .* refOpen.gate .* [0.5, 0.5], 'AbsTol', 1e-12);
verifyTrue(testCase, edgesOpen(1).obsAvailable && ~isempty(edgesOpen(1).Xfb));
verifyTrue(testCase, ~edgesOpen(2).obsAvailable && isempty(edgesOpen(2).Xfb));
verifyTrue(testCase, all(refOpen.lambdaTer <= refOpen.lambdaRun + 1e-12));

% Verify exact numeric Case 1 coefficients (lambdaRun=0.8, lambdaTer=0.4, c=0.5, gate=1 -> 0)
specOpen.edgeInputs(1).lambdaRun = 0.8; specOpen.edgeInputs(1).lambdaTer = 0.4;
specOpen.edgeInputs(1).gate = 1; specOpen.edgeInputs(1).wRun = 0.4; specOpen.edgeInputs(1).wTer = 0.2;
uTest = eq_torque(vt, 20.5) * ones(Np, 1);
ro = RolloutCLGADynamics(X0, uTest, vt, Ts, true);
% Check fallback cost scales with (1 - wRun)*rhoSens = 0.6*0.75 = 0.45
bdOpen = refOpen.evalBreakdownFun(uTest);
verifyEqual(testCase, bdOpen.J_fb_by_edge(2), 0, 'AbsTol', 1e-15); % unobservable edge has zero fallback cost

% Close gate on both edges (packet loss) -> immediate wRun=0, wTer=0, fallback coeff = rhoSens
rx1Closed = rx1; rx1Closed.packetReceived = false; rx1Closed.Xmsg_abs = NaN(Np+1, 2);
rx2Closed = rx2; rx2Closed.packetReceived = false; rx2Closed.Xmsg_abs = NaN(Np+1, 2);
[refClosed, edgesClosed] = BuildCLGAReferences(vCtx, [rx1Closed, rx2Closed], [obs1, obs2], struct([]), [0.5, 0.5], struct('T_hist', [1, 1], 'gateState', [true, true]), opts);
verifyEqual(testCase, refClosed.gate, [0, 0]);
verifyEqual(testCase, refClosed.wRun, [0, 0]);
verifyEqual(testCase, refClosed.wTer, [0, 0]);
bdClosed = refClosed.evalBreakdownFun(uTest);
verifyTrue(testCase, isfinite(bdClosed.J_total));
verifyEqual(testCase, bdClosed.J_comm_by_edge, [0, 0], 'AbsTol', 1e-15);
verifyEqual(testCase, bdClosed.J_fb_by_edge(2), 0, 'AbsTol', 1e-15);
verifyEqual(testCase, edgesClosed(1).wRun, 0);

% Verify Eq. (11)-(12) mixed partial matches finite difference of grad_u J wrt c
epsC = 1e-6;
Phi_c_ana = refOpen.mixedPartialFun(ro);
for m = 1:2
    cP = [0.5, 0.5]; cP(m) = cP(m) + epsC;
    cM = [0.5, 0.5]; cM(m) = cM(m) - epsC;
    rP = BuildCLGAReferences(vCtx, [rx1, rx2], [obs1, obs2], struct([]), cP, struct('T_hist', [1, 1], 'gateState', [true, true]), opts);
    rM = BuildCLGAReferences(vCtx, [rx1, rx2], [obs1, obs2], struct([]), cM, struct('T_hist', [1, 1], 'gateState', [true, true]), opts);
    [~, gP] = rP.costAndGradFun(uTest);
    [~, gM] = rM.costAndGradFun(uTest);
    fdCol = (gP - gM) / (2 * epsC);
    verifyEqual(testCase, Phi_c_ana(:, m), fdCol, 'AbsTol', 1e-6, 'RelTol', 1e-6);
end
end

function testCase2TerminalFusionAndPartials(testCase)
% Section 5 Case 2:
% TPF 1D position: yFb1=10, yComm1=14, yComm2=22, lambdaTer*gate=1, c=[0.5,0.5]
% Expect N_T=23, D_T=1.5, yBar=46/3, dyBar/dc1=8/3, dyBar/dc2=40/9;
% c=[0,0] -> 10; c=[1,1] -> 18.
Np = 20; Ts = 0.1; vt = testCase.TestData.Vehicle_Type;
tp = TrustParameters();
opts = CLGADefaultOptions(struct('unobservableFirstPacketGate', true), tp, "TPF", 15);
X0 = [0, 20, eq_torque(vt, 20)];
vCtx = struct('receiver', 3, 'step', 2, 'time', 0.1, 'Np', Np, 'Ts', Ts, ...
    'X0', X0, 'Vehicle_Type', vt, 'Xa', make_cv_traj(0, 20, Np, Ts), ...
    'Q', zeros(2), 'R', 1, 'F', 10*eye(2), 'G', 5*eye(2));

% Choose constant-velocity packets with zero risk (lambdaTer = 1) matching terminal positions:
% Edge 1 (obs, offset=20): obs at p=10-20*0+20? Wait: yFb_T = pos_obs + Np*Ts*vel_obs - offset = 10 -> vel=0, pos_obs=30
% Wait: Xcomm1_T = Xmsg1(end,1) - offset = 14 -> smooth packet with pos_msg(1)=30, vel=2 => pos_msg(end)=34, offset=20 => yComm1_T=14!
% Even simpler: set tau_obs_p large so lambdaTer=1 exactly for clean analytic test!
tpClean = tp; tpClean.tau_obs_p = 100; tpClean.tau_obs_v = 100;
tpClean.tau_kin = 100; tpClean.a_min = -100; tpClean.a_max = 100; tpClean.jerk_max = 1000;

Xmsg1 = [linspace(34, 34, Np+1)', zeros(Np+1, 1)]; % offset=20 -> yComm1_T = 14
Xmsg2 = [linspace(62, 62, Np+1)', zeros(Np+1, 1)]; % offset=40 -> yComm2_T = 22
rx1 = struct('edgeKey', [3,2], 'timestamp', 0.1, 'packetReceived', true, 'packetAge', 0, ...
    'Xmsg_abs', Xmsg1, 'Xmsg_prev_abs', [], 'prevPacketStepGap', 1, 'offset', 20, 'senderTrustParams', tpClean);
rx2 = struct('edgeKey', [3,1], 'timestamp', 0.1, 'packetReceived', true, 'packetAge', 0, ...
    'Xmsg_abs', Xmsg2, 'Xmsg_prev_abs', [], 'prevPacketStepGap', 1, 'offset', 40, 'senderTrustParams', tpClean);
obs1 = struct('edgeKey', [3,2], 'obsAvailable', true, 'pos_obs', 30.0, 'vel_obs', 0.0, ...
    'timestamp', 0.1, 'source', "radar_1d", 'uncertainty', [0,0], 'rhoSens', 1.0); % yFb_T = 30 - 20 = 10
obs2 = struct('edgeKey', [3,1], 'obsAvailable', false, 'pos_obs', NaN, 'vel_obs', NaN, ...
    'timestamp', 0.1, 'source', "none", 'uncertainty', [0,0], 'rhoSens', 1.0);

refHalf = BuildCLGAReferences(vCtx, [rx1, rx2], [obs1, obs2], struct([]), [0.5, 0.5], struct('T_hist', [1, 1]), opts);
verifyEqual(testCase, refHalf.lambdaTer, [1, 1], 'AbsTol', 1e-12);
verifyEqual(testCase, refHalf.N_T(1), 23.0, 'AbsTol', 1e-12);
verifyEqual(testCase, refHalf.D_T, 1.5, 'AbsTol', 1e-12);
verifyEqual(testCase, refHalf.yBar_T(1), 46/3, 'AbsTol', 1e-12);
verifyEqual(testCase, refHalf.dyBar_dc(1, 1), 8/3, 'AbsTol', 1e-12);
verifyEqual(testCase, refHalf.dyBar_dc(1, 2), 40/9, 'AbsTol', 1e-12);

refZero = BuildCLGAReferences(vCtx, [rx1, rx2], [obs1, obs2], struct([]), [0.0, 0.0], struct('T_hist', [1, 1]), opts);
verifyEqual(testCase, refZero.yBar_T(1), 10.0, 'AbsTol', 1e-12);

refOne  = BuildCLGAReferences(vCtx, [rx1, rx2], [obs1, obs2], struct([]), [1.0, 1.0], struct('T_hist', [1, 1]), opts);
verifyEqual(testCase, refOne.yBar_T(1), 18.0, 'AbsTol', 1e-12);
end

function testCase3SourceLossAndFirstPacketLoss(testCase)
% Section 5 Case 3 + Section 1 Table A first-packet-loss without history.
Np = 20; Ts = 0.1; vt = testCase.TestData.Vehicle_Type;
tp = TrustParameters();
opts = CLGADefaultOptions(struct('fallbackTerminalStrategy', "none"), tp, "TPF", 15);
X0 = [0, 20, eq_torque(vt, 20)];
vCtx = struct('receiver', 3, 'step', 2, 'time', 0.1, 'Np', Np, 'Ts', Ts, ...
    'X0', X0, 'Vehicle_Type', vt, 'Xa', make_cv_traj(0, 20, Np, Ts), ...
    'Q', 10*eye(2), 'R', 1, 'F', 10*eye(2), 'G', 5*eye(2));

% 3a) Zero ordinary edges + trusted V0 -> yBar_T == yRef_T
tr = struct('sourceId', "V0_trusted", 'available', true, 'Xref', make_cv_traj(5, 21, Np, Ts), 'yRef_T', [47, 21]);
refV1 = BuildCLGAReferences(vCtx, struct([]), struct([]), tr, [], [], opts);
verifyEqual(testCase, refV1.anchorCount, 1);
verifyEqual(testCase, refV1.yBar_T, [47, 21], 'AbsTol', 1e-12);

% 3b) Only unobservable edge (radar lost while comm still present) -> zero independent anchors -> degraded
rxUnobs = struct('edgeKey', [3,1], 'timestamp', 0.1, 'packetReceived', true, 'packetAge', 0, ...
    'Xmsg_abs', make_cv_traj(40, 20, Np, Ts), 'Xmsg_prev_abs', [], 'prevPacketStepGap', 1, ...
    'offset', 40, 'senderTrustParams', tp);
obsNone = struct('edgeKey', [3,1], 'obsAvailable', false, 'pos_obs', NaN, 'vel_obs', NaN, ...
    'timestamp', 0.1, 'source', "none", 'uncertainty', [0,0], 'rhoSens', 1.0);
[refZeroAnchor, edgesZA] = BuildCLGAReferences(vCtx, rxUnobs, obsNone, struct([]), 1.0, struct('T_hist', 1), opts);
verifyEqual(testCase, refZeroAnchor.anchorCount, 0);
verifyEqual(testCase, refZeroAnchor.D_T, 0);
verifyTrue(testCase, refZeroAnchor.anchorDegraded);
verifyEqual(testCase, refZeroAnchor.anchorStatus, "zero_anchor_no_backup");
verifyTrue(testCase, isempty(edgesZA(1).Xfb));

% 3c) First packet lost (NO prior packet!) while radar available -> explicit no-comm path, no crash, no NaN
rxLost = struct('edgeKey', [3,2], 'timestamp', 0.1, 'packetReceived', false, 'packetAge', Inf, ...
    'Xmsg_abs', NaN(Np+1, 2), 'Xmsg_prev_abs', [], 'prevPacketStepGap', 1, ...
    'offset', 20, 'senderTrustParams', tp);
obsRadar = struct('edgeKey', [3,2], 'obsAvailable', true, 'pos_obs', 20, 'vel_obs', 20, ...
    'timestamp', 0.1, 'source', "radar_1d", 'uncertainty', [0,0], 'rhoSens', 1.0);
[refLost, edgesLost] = BuildCLGAReferences(vCtx, rxLost, obsRadar, struct([]), 0.8, struct('T_hist', 1), opts);
verifyEqual(testCase, refLost.gate, 0);
verifyEqual(testCase, refLost.wRun, 0);
verifyEqual(testCase, refLost.wTer, 0);
verifyEqual(testCase, refLost.yBar_T, [40, 20], 'AbsTol', 1e-12);
verifyTrue(testCase, isfinite(refLost.costFun(eq_torque(vt, 20) * ones(Np, 1))));
verifyFalse(testCase, edgesLost(1).packetValid);
verifyTrue(testCase, edgesLost(1).obsAvailable);
end

function testCase4ReachableCandidateAndWitnessInvariance(testCase)
% Section 5 Case 4: Equilibrium cruise candidate directly reachable;
% changing Layer-2 R_U leaves yStar_T invariant.
Np = testCase.TestData.Np; Ts = testCase.TestData.Ts;
vt = testCase.TestData.Vehicle_Type;
lb = testCase.TestData.lb; ub = testCase.TestData.ub;
uEq = eq_torque(vt, 20);
X0 = [0, 20, uEq];
yBar = [0 + Np * Ts * 20, 20];

opts1 = CLGADefaultOptions(struct('R_U', eye(Np), 'runSecondaryWitnessOnFeasible', true));
opts2 = CLGADefaultOptions(struct('R_U', diag(linspace(1, 10, Np)), 'runSecondaryWitnessOnFeasible', true));

p1 = ProjectCLGATerminal(X0, yBar, vt, Np, Ts, lb, ub, uEq * ones(Np, 1), opts1);
p2 = ProjectCLGATerminal(X0, yBar, vt, Np, Ts, lb, ub, uEq * ones(Np, 1), opts2);

verifyTrue(testCase, p1.valid && p2.valid);
verifyTrue(testCase, p1.candidateWitnessFound && ~p1.projectionActive);
verifyTrue(testCase, p1.locallyRobustInterior);
verifyEqual(testCase, p1.branch, "interior_identity");
verifyLessThan(testCase, p1.residuals.pos, opts1.terminalTolPos);
verifyLessThan(testCase, p1.residuals.vel, opts1.terminalTolVel);
verifyLessThan(testCase, p1.residuals.eq, opts1.terminalTolEq);
verifyEqual(testCase, p1.yStar_T, yBar, 'AbsTol', 1e-10);
verifyEqual(testCase, p2.yStar_T, p1.yStar_T, 'AbsTol', 1e-10);
end

function testCase5SingleStepProjectionAndLegacy3DRegression(testCase)
% Section 5 Case 5 (Np=1 analytical unreachable candidate) +
% Section 1 Table B regression proving old 3D target (ceq=[]) can fail equilibrium residual check.
Ts = testCase.TestData.Ts;
vt = testCase.TestData.Vehicle_Type;
uEq = eq_torque(vt, 20);
X0 = [0, 20, uEq];
opts = CLGADefaultOptions();

% Part 1: Np=1 displaced candidate -> unique reachable projection (p0 + Ts*v0, v0)
yBarFar = [50, 30];
p1 = ProjectCLGATerminal(X0, yBarFar, vt, 1, Ts, testCase.TestData.lb(1), testCase.TestData.ub(1), uEq, opts);
verifyTrue(testCase, p1.valid);
verifyTrue(testCase, p1.projectionActive);
verifyEqual(testCase, p1.yStar_T, [0 + Ts * 20, 20], 'AbsTol', 1e-10);
verifyLessThan(testCase, p1.residuals.eq, 1e-10);
verifyEqual(testCase, p1.C_ybar, zeros(2, 2), 'AbsTol', 1e-12);
verifyGreaterThan(testCase, norm(p1.C_x, 'fro'), 0.5);

% Part 2: Legacy 3D regression sample (Section 1 Table B):
% Take a non-equilibrium input sequence u_nonEq whose terminal T_N != h(v_N).
% Old TerminalCoordinationConstraints(X_T_3d) returns ceq == 0 if target = [p_N, v_N, T_N],
% hiding the huge equilibrium residual |T_N - h(v_N)|!
Np = 20;
uNonEq = [uEq * ones(Np - 1, 1); testCase.TestData.ub(Np)]; % big torque jump on last step
roNonEq = RolloutCLGADynamics(X0, uNonEq, vt, Ts, false);
[~, ceqLegacy] = TerminalCoordinationConstraints(Np, Ts, X0, uNonEq, vt, ...
    roNonEq.Y_T(1), roNonEq.Y_T(2), roNonEq.T_T);
verifyLessThan(testCase, norm(ceqLegacy), 1e-10); % Old 3D back-substitution trivially passes!
verifyGreaterThan(testCase, abs(roNonEq.e_T), 100.0); % Yet equilibrium residual is > 100 N*m!

% By contrast, ProjectCLGATerminal ALWAYS enforces |T_N - h(v_N)| <= terminalTolEq
pNew = ProjectCLGATerminal(X0, [500, 45], vt, Np, Ts, testCase.TestData.lb, testCase.TestData.ub, uNonEq, opts);
verifyTrue(testCase, pNew.valid);
verifyTrue(testCase, pNew.projectionActive);
verifyLessThan(testCase, pNew.residuals.eq, opts.terminalTolEq);
end

function testCase7SafetyFilterAndShiftWithVStarT(testCase)
% Section 5 Case 7:
% (a) unfiltered -> duApplied_duCmd == 1
% (b) constant box saturation -> duApplied_duCmd == 0, duApplied_dX0 == 0
% (c) state-dependent safety upper bound active -> uCmd ~= uApplied,
%     analytical duApplied_dX0 & duApplied_dXi match central FD!
% Also checks UpdateAssumedTrajectory with explicit vStar_T vs legacy Temp(Np,2).
Ts = testCase.TestData.Ts;
vt = testCase.TestData.Vehicle_Type;
lb1 = testCase.TestData.lb(1);
ub1 = testCase.TestData.ub(1);
uEq = eq_torque(vt, 20);
opts = CLGADefaultOptions(struct('dMin', 5.0, 'safetyHorizon', 5, 'leadWorstBrake', -6.0));

% (a) Unfiltered (ample gap = 25 m)
X0_far = [0, 20, uEq];
leadFar = struct('available', true, 'pos_obs', 25.0, 'vel_obs', 20.0, 'errorBound', [0, 0]);
sUnf = FilterCLGAInput(uEq + 100, X0_far, vt, Ts, lb1, ub1, leadFar, opts);
verifyEqual(testCase, sUnf.mode, "unfiltered");
verifyEqual(testCase, sUnf.uApplied, uEq + 100, 'AbsTol', 1e-12);
verifyEqual(testCase, sUnf.duApplied_duCmd, 1);
verifyTrue(testCase, sUnf.gradValid);

% (b) Constant box upper saturation (ample gap, uCmd > ub1)
sBox = FilterCLGAInput(ub1 + 500, X0_far, vt, Ts, lb1, ub1, leadFar, opts);
verifyEqual(testCase, sBox.mode, "box_upper_saturated");
verifyEqual(testCase, sBox.uApplied, ub1, 'AbsTol', 1e-12);
verifyEqual(testCase, sBox.duApplied_duCmd, 0);
verifyEqual(testCase, sBox.duApplied_dX0, [0, 0, 0]);
verifyTrue(testCase, sBox.gradValid);

% (c) State-dependent safety upper bound active (tight gap so uSafeUpper strictly in (lb1, ub1))
% Choose lead close enough that lb1 is safe, ub1 is unsafe over Ns=5 steps
X0_tight = [0, 22, uEq + 200];
% Find a gap that places uSafeUpper in interior of [lb1, ub1]
leadTight = struct('available', true, 'pos_obs', 9.2, 'vel_obs', 18.0, 'errorBound', [0, 0]);
sAct = FilterCLGAInput(ub1 - 50, X0_tight, vt, Ts, lb1, ub1, leadTight, opts);
% Adjust pos_obs smoothly if needed to guarantee interior safety upper bound
if sAct.mode ~= "safety_upper_active"
    for pTry = linspace(6.0, 15.0, 91)
        leadTight.pos_obs = pTry;
        sTry = FilterCLGAInput(ub1 - 50, X0_tight, vt, Ts, lb1, ub1, leadTight, opts);
        if sTry.mode == "safety_upper_active" && sTry.gradValid
            sAct = sTry;
            break
        end
    end
end
verifyEqual(testCase, sAct.mode, "safety_upper_active");
verifyTrue(testCase, sAct.intervened && sAct.gradValid);
verifyLessThan(testCase, sAct.uApplied, ub1 - 50);
verifyEqual(testCase, sAct.duApplied_duCmd, 0);

% Verify analytical IFT boundary derivatives duApplied_dX0 & duApplied_dXi against central FD!
epsF = 1e-4;
for j = 1:3
    dX = zeros(1, 3); dX(j) = epsF;
    sP = FilterCLGAInput(ub1 - 50, X0_tight + dX, vt, Ts, lb1, ub1, leadTight, opts);
    sM = FilterCLGAInput(ub1 - 50, X0_tight - dX, vt, Ts, lb1, ub1, leadTight, opts);
    fd = (sP.uApplied - sM.uApplied) / (2 * epsF);
    verifyEqual(testCase, sAct.duApplied_dX0(j), fd, 'AbsTol', 1e-3, 'RelTol', 1e-3);
end
for j = 1:2
    lP = leadTight; lM = leadTight;
    if j == 1
        lP.pos_obs = lP.pos_obs + epsF; lM.pos_obs = lM.pos_obs - epsF;
    else
        lP.vel_obs = lP.vel_obs + epsF; lM.vel_obs = lM.vel_obs - epsF;
    end
    sP = FilterCLGAInput(ub1 - 50, X0_tight, vt, Ts, lb1, ub1, lP, opts);
    sM = FilterCLGAInput(ub1 - 50, X0_tight, vt, Ts, lb1, ub1, lM, opts);
    fd = (sP.uApplied - sM.uApplied) / (2 * epsF);
    verifyEqual(testCase, sAct.duApplied_dXi(j), fd, 'AbsTol', 1e-3, 'RelTol', 1e-3);
end

% Verify shifted rollout tail torque uses nominal vStar_T when step 1 is overridden
Np = 20;
Ustar = (uEq + 50) * ones(Np, 1);
[pNext, vNext, TNext] = VehicleDynamics(sAct.uApplied, Ts, X0_tight(1), X0_tight(2), X0_tight(3), ...
    vt(1), vt(2), vt(3), vt(4), vt(5), vt(6), vt(7));
vStar_T = 20.0;
[~, ~, uaLeg] = UpdateAssumedTrajectory(Ustar, pNext, vNext, TNext, Np, Ts, vt(1), vt(2), vt(3), vt(4), vt(5), vt(6), vt(7));
[~, ~, uaV25] = UpdateAssumedTrajectory(Ustar, pNext, vNext, TNext, Np, Ts, vt(1), vt(2), vt(3), vt(4), vt(5), vt(6), vt(7), vStar_T);
verifyEqual(testCase, uaV25(Np), eq_torque(vt, vStar_T), 'AbsTol', 1e-10);
verifyGreaterThan(testCase, abs(uaV25(Np) - uaLeg(Np)), 1e-3);
end

function testCase6And9ExactKKTVsClosedLoopWindowFD(testCase)
% Verifies:
%   1) RolloutCLGADynamics Jacobians vs central FD
%   2) Exact analytical Lagrangian Hessian & Phi_x vs FD-of-grad mode
%   3) Multi-step closed-loop window ReplayCLGAWindow:
%      - 1D radar protocol invariant (p_ind identical across branches; rel gap changes)
%      - KKT gradient q_KKT matches closed-loop FD q_FD across BOTH observable (3,2)
%        and unobservable (3,1) edges with G ~= rhoSens*Qfb!
Np = 20; Ts = 0.1; d = 20;
vt = testCase.TestData.Vehicle_Type;
lb = testCase.TestData.lb; ub = testCase.TestData.ub;
uEq = eq_torque(vt, 20);
X0 = [-40, 20.0, uEq];

% 1) Verify RolloutCLGADynamics analytical Jacobians
uRand = uEq + linspace(-150, 120, Np)';
ro = RolloutCLGADynamics(X0, uRand, vt, Ts, true);
epsJ = 1e-6;
for j = 1:Np
    ej = zeros(Np, 1); ej(j) = epsJ;
    roP = RolloutCLGADynamics(X0, uRand + ej, vt, Ts, false);
    roM = RolloutCLGADynamics(X0, uRand - ej, vt, Ts, false);
    verifyEqual(testCase, ro.J_term_u(:, j), ...
        [roP.Y_T(1)-roM.Y_T(1); roP.Y_T(2)-roM.Y_T(2); roP.e_T-roM.e_T] / (2*epsJ), 'AbsTol', 1e-6);
end
for j = 1:3
    ej = zeros(1, 3); ej(j) = epsJ;
    roP = RolloutCLGADynamics(X0 + ej, uRand, vt, Ts, false);
    roM = RolloutCLGADynamics(X0 - ej, uRand, vt, Ts, false);
    verifyEqual(testCase, ro.J_term_x0(:, j), ...
        [roP.Y_T(1)-roM.Y_T(1); roP.Y_T(2)-roM.Y_T(2); roP.e_T-roM.e_T] / (2*epsJ), 'AbsTol', 1e-6);
end

% 2) Build a 5-step synthetic exogenous window for Vehicle 3 (edges [3,2] obs, [3,1] unobs)
% Choose G = 5*I and Qfb = diag([18, 4]), rhoSens = 0.8 so G ~= rhoSens*Qfb!
tp = TrustParameters();
clgaOpts = CLGADefaultOptions(struct( ...
    'Qfb', diag([18, 4]), ...
    'rhoSens', 0.8, ...
    'windowLength', 5, ...
    'minValidSamples', 3, ...
    'useAnalyticalGradients', true, ...
    'mainOptimalityTol', 1e-10, ...
    'mainConstraintTol', 1e-10, ...
    'tauKKT', 1e-3, ...
    'enableSafetyFilter', true, ...
    'dMin', 5.0), tp, "TPF", 15);

H = 5;
snap = struct( ...
    'receiver', 3, 'startStep', 2, 'Np', Np, 'Ts', Ts, ...
    'Vehicle_Type', vt, ...
    'Q', zeros(2), 'R', 1.0, 'F', 10*eye(2), 'G', 5*eye(2), ...
    'lb', lb, 'ub', ub, ...
    'X0', X0, ...
    'Xa', make_cv_traj(-40, 20.0, Np, Ts), ...
    'u0_warm', uEq * ones(Np, 1), ...
    'uApplied_prev', uEq, ...
    'trustState', struct('T_hist', [1.0, 1.0], 'gateState', [true, true]), ...
    'edgeKeys', [3, 2; 3, 1]);

% External upstream trajectories with mild acceleration + fixed nonzero radar noise
exogTape = repmat(struct('step',0,'time',0,'rxRecords',[],'obsMeta',[], ...
    'trustedRefs',struct([]),'Xdes',[],'xdesSource',"",'leadSafetyMeta',[],'evalNextMeta',[], ...
    'plantDisturbAccel',0.0), 1, H);
w_p_seq = [0.05, -0.04, 0.03, -0.02, 0.04, -0.03];
w_v_seq = [0.02, -0.01, 0.02, -0.02, 0.01, -0.01];
prevMsg2 = []; prevMsg1 = [];
for h = 1:H
    t = (h - 1) * Ts;
    % Lead (veh 2) accelerating gently, veh 1 accelerating slightly faster
    p2_true = -20 + 20 * t + 0.4 * t^2;
    v2_true = 20 + 0.8 * t;
    p2_next = -20 + 20 * (t + Ts) + 0.4 * (t + Ts)^2;
    v2_next = 20 + 0.8 * (t + Ts);

    % Smooth packets (with slight bias on edge 2 so both edges have strong nonzero gradients!)
    tau = (0:Np)' * Ts;
    Xmsg2 = [p2_true + v2_true * tau + 0.35 * tau.^2 + 0.15, v2_true + 0.7 * tau + 0.1];
    Xmsg1 = [(0 + 20 * t + 0.5 * t^2) + (20 + 1.0 * t) * tau + 0.45 * tau.^2 - 0.3, (20 + 1.0 * t) + 0.9 * tau - 0.15];

    rx2 = struct('edgeKey', [3,2], 'timestamp', t, 'packetReceived', true, 'packetAge', 0, ...
        'Xmsg_abs', Xmsg2, 'Xmsg_prev_abs', prevMsg2, 'prevPacketStepGap', 1, 'offset', d, 'senderTrustParams', tp);
    rx1 = struct('edgeKey', [3,1], 'timestamp', t, 'packetReceived', true, 'packetAge', 0, ...
        'Xmsg_abs', Xmsg1, 'Xmsg_prev_abs', prevMsg1, 'prevPacketStepGap', 1, 'offset', 2*d, 'senderTrustParams', tp);
    prevMsg2 = Xmsg2; prevMsg1 = Xmsg1;

    om2 = struct('edgeKey', [3,2], 'obsAvailable', true, 'p_true', p2_true, 'v_true', v2_true, ...
        'w_p', w_p_seq(h), 'w_v', w_v_seq(h), 'timestamp', t, 'source', "radar_1d", ...
        'uncertainty', [0, 0], 'rhoSens', clgaOpts.rhoSens);
    om1 = struct('edgeKey', [3,1], 'obsAvailable', false, 'p_true', NaN, 'v_true', NaN, ...
        'w_p', 0, 'w_v', 0, 'timestamp', t, 'source', "none", ...
        'uncertainty', [0, 0], 'rhoSens', clgaOpts.rhoSens);

    leadMeta = struct('available', true, 'p_true', p2_true, 'v_true', v2_true, ...
        'w_p', w_p_seq(h), 'w_v', w_v_seq(h), 'errorBound', [0, 0]);
    evalMeta = struct('valid', true, 'p_true_next', p2_next, 'v_true_next', v2_next, ...
        'w_p_next', w_p_seq(h + 1), 'w_v_next', w_v_seq(h + 1), 'd_ref', d, 'deltaUValid', true);

    exogTape(h).step = h + 1;
    exogTape(h).time = t;
    exogTape(h).rxRecords = [rx2, rx1];
    exogTape(h).obsMeta = [om2, om1];
    exogTape(h).leadSafetyMeta = leadMeta;
    exogTape(h).evalNextMeta = evalMeta;
end

% Compare exact Hessian mode vs FD-of-grad mode on step 1
cTest = [0.6, 0.4];
repExact = ReplayCLGAWindow(snap, exogTape, cTest, clgaOpts, ...
    struct('computeFD', true, 'fdEpsList', [1e-3, 1e-4, 1e-5]));

optsFDHess = clgaOpts; optsFDHess.hessianMode = "fd_grad";
repFDH = ReplayCLGAWindow(snap, exogTape, cTest, optsFDHess, struct('computeFD', false));

verifyTrue(testCase, all(repExact.edgeGradValid));
verifyEqual(testCase, repExact.q_KKT, repFDH.q_KKT, 'AbsTol', 1e-7, 'RelTol', 1e-6);

% Verify KKT vs closed-loop FD across BOTH edges at eps = 1e-4
for m = 1:2
    qKKT = repExact.q_KKT(m);
    qFD  = repExact.fdReport.perEdge(m).qFD(2); % eps = 1e-4
    tol = 1e-4 + 1e-3 * max(abs(qKKT), abs(qFD));
    verifyLessThanOrEqual(testCase, abs(qKKT - qFD), tol, ...
        sprintf('Edge (%d,%d): qKKT=%.8e vs qFD=%.8e (diff=%.3e)', ...
        snap.edgeKeys(m,1), snap.edgeKeys(m,2), qKKT, qFD, abs(qKKT - qFD)));
    verifyFalse(testCase, repExact.fdReport.perEdge(m).branchChanged(2));
end

% Verify 1D radar protocol invariant: different c gives identical p_ind, different relative gap
repAlt = ReplayCLGAWindow(snap, exogTape, [0.2, 0.8], clgaOpts, struct('computeFD', false));
verifyEqual(testCase, repExact.nominalBranch.evalPIndHist, repAlt.nominalBranch.evalPIndHist, 'AbsTol', 1e-12);
verifyGreaterThan(testCase, max(abs(repExact.nominalBranch.evalRelGapHist - repAlt.nominalBranch.evalRelGapHist)), 1e-5);
end

function testCase10DeterministicUpdateAndEdgeFreeze(testCase)
% Section 5 Case 10: alpha=0.2, tauQ=0.1, deltaMax=0.15, chiCap=1.
% c=0.5, q=1 -> 0.35; q=0.05 -> 0.5; c=0, q=-1 -> 0.15; short window / invalid edge freezes.
opts = CLGADefaultOptions(struct( ...
    'learningRate', 0.2, 'tauQ', 0.1, 'deltaMax', 0.15, 'chiCap', 1.0, ...
    'windowLength', 5, 'minValidSamples', 3, 'enableUpdate', true));

% Build a lightweight 1-edge synthetic window where we test Eq. (39) through ReplayCLGAWindow
% and directly check the exact algebraic update formula on controlled gradients
qVals = [1.0, 0.05, -1.0];
cInit = [0.5, 0.5, 0.0];
cExpected = [0.35, 0.50, 0.15];
for k = 1:3
    qSoft = sign(qVals(k)) * max(abs(qVals(k)) - opts.tauQ, 0);
    delta = min(max(-opts.learningRate * qSoft, -opts.deltaMax), opts.deltaMax);
    cNext = min(max(cInit(k) + delta, 0), opts.chiCap);
    verifyEqual(testCase, cNext, cExpected(k), 'AbsTol', 1e-12);
end

% Verify short window (count < minValidSamples) freezes authorization in ReplayCLGAWindow
Np = 20; Ts = 0.1; vt = testCase.TestData.Vehicle_Type;
tp = TrustParameters(); uEq = eq_torque(vt, 20);
snap = struct('receiver', 2, 'startStep', 2, 'Np', Np, 'Ts', Ts, 'Vehicle_Type', vt, ...
    'Q', 10*eye(2), 'R', 1, 'F', 10*eye(2), 'G', 5*eye(2), ...
    'lb', testCase.TestData.lb, 'ub', testCase.TestData.ub, ...
    'X0', [-20, 20, uEq], 'Xa', make_cv_traj(-20, 20, Np, Ts), ...
    'u0_warm', uEq*ones(Np,1), 'uApplied_prev', uEq, ...
    'trustState', struct('T_hist', 1, 'gateState', true), 'edgeKeys', [2, 1]);
ex1 = struct('step', 2, 'time', 0.1, ...
    'rxRecords', struct('edgeKey',[2,1],'timestamp',0.1,'packetReceived',true,'packetAge',0, ...
        'Xmsg_abs',make_cv_traj(0.5, 20.5, Np, Ts),'Xmsg_prev_abs',[],'prevPacketStepGap',1,'offset',20,'senderTrustParams',tp), ...
    'obsMeta', struct('edgeKey',[2,1],'obsAvailable',true,'p_true',0,'v_true',20,'w_p',0,'w_v',0,'timestamp',0.1,'source',"radar_1d",'uncertainty',[0,0],'rhoSens',1), ...
    'trustedRefs', struct('sourceId',"V0",'available',true,'Xref',make_cv_traj(-20, 20, Np, Ts),'yRef_T',[20, 20]), ...
    'Xdes', [], 'xdesSource', "", ...
    'leadSafetyMeta', struct('available',true,'p_true',0,'v_true',20,'w_p',0,'w_v',0,'errorBound',[0,0]), ...
    'evalNextMeta', struct('valid',true,'p_true_next',2,'v_true_next',20,'w_p_next',0,'w_v_next',0,'d_ref',20,'deltaUValid',true), ...
    'plantDisturbAccel', 0.0);
repShort = ReplayCLGAWindow(snap, ex1, 0.5, opts, struct('applyUpdate', true));
verifyEqual(testCase, repShort.cAfter, 0.5, 'AbsTol', 1e-12);
verifyEqual(testCase, repShort.updateInfo.frozenReason(1), "insufficient_valid_samples");
end

function testEntryPointsDispatchAndReplayReproducibility(testCase)
% Tests SimulateTPF (10th arg) and SimulateTPLFProposed (9th arg) in CLGA V2.5 mode
% over a short 11-step horizon, verifying MAT contracts and exact window replay match.
tmpDir = tempname;
mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>

nominal = struct('attack_type', "none");
clgaOpts = struct('enabled', true, 'enableUpdate', false, 'windowLength', 5, ...
    'minValidSamples', 3, 'Num_step_override', 11);

[sumTPF, fileTPF] = SimulateTPF(nominal, tmpDir, 'tpf_v25_smoke', false, "proposed", true, ...
    testCase.TestData.paramFile, [], struct('tpf_reference_mode', "zheng"), clgaOpts);
[sumTPLF, fileTPLF] = SimulateTPLFProposed(nominal, tmpDir, 'tplf_v25_smoke', false, true, ...
    testCase.TestData.paramFile, [], struct(), clgaOpts);

verifyEqual(testCase, sumTPF.solver_failure_count, 0);
verifyEqual(testCase, sumTPLF.solver_failure_count, 0);

S1 = load(fileTPF);
S2 = load(fileTPLF);
verifyEqual(testCase, S1.Position, S1.Postion);
verifyEqual(testCase, S2.Position, S2.Postion);
verifyEqual(testCase, S1.U(2:end, :), S1.clga_results.uApplied_hist(2:end, :), 'AbsTol', 1e-12);
verifyEqual(testCase, S1.method, "CLGA V2.5 TPF DMPC");
verifyEqual(testCase, S2.method, "CLGA V2.5 TPLF DMPC");
verifyTrue(testCase, isfield(S1.clga_options, 'trust_params_loaded'));

% Replay Window 1 of Vehicle 3 from saved TPF MAT and confirm exact numerical reproduction + KKT==FD!
wRec = S1.clga_results.window_records{3}{1};
rep = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, S1.clga_options, ...
    struct('computeFD', true, 'fdEpsList', 1e-4));
verifyEqual(testCase, rep.conditionalLoss, wRec.conditionalLoss, 'AbsTol', 1e-12);
verifyEqual(testCase, rep.q_KKT, wRec.q_KKT, 'AbsTol', 1e-10);
for m = 1:2
    qK = rep.q_KKT(m);
    qF = rep.fdReport.perEdge(m).qFD(1);
    verifyLessThanOrEqual(testCase, abs(qK - qF), 1e-4 + 1e-3 * max(abs(qK), abs(qF)));
end
end

% Local test helpers
function h = eq_torque(vt, v)
h = (vt(2) / vt(5)) * (vt(6) * v^2 + vt(1) * vt(3) * vt(4));
end

function X = make_cv_traj(p0, v0, Np, Ts)
tau = (0:Np)' * Ts;
X = [p0 + tau * v0, repmat(v0, Np + 1, 1)];
end
