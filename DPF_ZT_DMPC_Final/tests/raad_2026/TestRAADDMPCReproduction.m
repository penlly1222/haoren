function tests = TestRAADDMPCReproduction
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
project = fileparts(fileparts(fileparts(mfilename('fullpath'))));
pathBefore = path;
addpath(fullfile(project,'Comparison','RAAD_2026'));
testCase.addTeardown(@() path(pathBefore));
end

function testDynamicsTableIIAndJacobian(testCase)
cfg = RAADDefaultConfig();
verifyEqual(testCase,cfg.vehicle.mass,[1535 1524 1605 1658 1789 1743.10 1392.20]);
verifyEqual(testCase,cfg.vehicle.tau,[.51 .75 .78 .70 .73 .72 .62]);
verifyEqual(testCase,cfg.vehicle.drag,[.99 1.15 1.17 1.12 1.13 1.13 1.06]);
verifyEqual(testCase,cfg.vehicle.radius,[.30 .33 .35 .32 .37 .37 .34]);
vehicle = structfun(@(x)x(1),cfg.vehicle,'UniformOutput',false);
vehicle.g = cfg.g;
x0 = [14 22 200];
u = [230 215 204 190 170];
[X,DP,DV,DT] = RAADVehicleRollout(x0,u,vehicle,cfg.Ts);
force = vehicle.etaDrive/vehicle.radius*x0(3)-vehicle.drag*x0(2)^2-vehicle.mass*cfg.g*vehicle.rolling;
truth = x0+[x0(2),force/vehicle.mass,(u(1)-x0(3))/vehicle.tau]*cfg.Ts;
verifyEqual(testCase,X(2,:),truth,'AbsTol',1e-12);
for j=1:numel(u)
    delta = zeros(size(u)); delta(j) = 1e-3;
    approx = (RAADVehicleRollout(x0,u+delta,vehicle,cfg.Ts)-RAADVehicleRollout(x0,u-delta,vehicle,cfg.Ts))/(2e-3);
    verifyEqual(testCase,[DP(:,j),DV(:,j),DT(:,j)],approx,'AbsTol',5e-10);
end
end

function testChannelAnchorsAndMonotonicity(testCase)
cfg = RAADDefaultConfig();
x = (0:2:1000).';
p = RAADChannelSuccessProb(x,cfg.channel,[-20 0 20 23]);
verifyEqual(testCase,p(1,:),ones(1,4));
verifyGreaterThan(testCase,min(p,[],'all'),0);
verifyLessThan(testCase,max(diff(p,1,1),[],'all'),0);
verifyGreaterThan(testCase,min(diff(p(2:end,:),1,2),[],'all'),0);
verifyLessThan(testCase,RAADChannelSuccessProb(400,cfg.channel,23,-20),p(201,4));
anchors = cfg.channel.anchorProbability;
hasReference = isfinite(anchors);
observed = RAADChannelSuccessProb(cfg.channel.anchorMeters(hasReference),cfg.channel);
verifyLessThan(testCase,max(abs(observed-anchors(hasReference))),0.01);
end

function testAttentionStableAndMonotone(testCase)
cfg = RAADDefaultConfig();
packets = [500 20 0 .97;500 20 2 .97;500 20 10 .97];
[~,weights] = RAADAttentionFusion(4,[1 2 3],480,packets,cfg);
verifyEqual(testCase,sum(weights),1,'AbsTol',eps);
verifyTrue(testCase,all(diff(weights)<0));
cfg.attentionWeights = [1e6 1e6 1e6];
[~,weights] = RAADAttentionFusion(4,[1 2 3],480,packets,cfg);
verifyEqual(testCase,weights,[1;0;0]);
end

function testCVExtrapolationAndOffsets(testCase)
cfg = RAADDefaultConfig(); cfg.mode = "equal";
[f,w,F,shifted] = RAADAttentionFusion(4,[1 3],80,[130 20 4 .97;100 15 2 .99],cfg);
t = (0:cfg.Np)'*cfg.Ts;
verifyEqual(testCase,F,[.97 4 50;.99 2 20]);
verifyEqual(testCase,w,[.5;.5]);
verifyEqual(testCase,shifted(:,:,1).',[78+20*t,83+15*t],'AbsTol',1e-12);
verifyEqual(testCase,f,[(161+35*t)/2,repmat(17.5,size(t))],'AbsTol',1e-12);
end

function testLeaderClosedForm(testCase)
t = [0 3 5.5 10.5 15.5 20.5 23 50].';
[p,v,a] = RAADLeaderTrajectory(t);
verifyEqual(testCase,v,[20 20 23 17 23 17 20 20].','AbsTol',1e-12);
verifyEqual(testCase,p([1 2 7 8]),20*t([1 2 7 8]),'AbsTol',1e-12);
verifyEqual(testCase,a([1 2 8]),[0;0.6*pi;0],'AbsTol',1e-12);
for s = [2 4 8 13 24]
    [pp,vv] = RAADLeaderTrajectory(s+[-1e-5,1e-5]);
    [~,vt,at] = RAADLeaderTrajectory(s);
    verifyEqual(testCase,diff(pp)/(2e-5),vt,'AbsTol',2e-8);
    verifyEqual(testCase,diff(vv)/(2e-5),at,'AbsTol',2e-8);
end
end

function testEightVehicleShortFeasibleRunAndCommonDelay(testCase)
cfg = RAADDefaultConfig(); cfg.Tsim = 0.8; cfg.initialPositionOffset = 0;
attention = SimulateRAADDMPC(cfg);
cfg.mode = "equal";
equal = SimulateRAADDMPC(cfg);
verifySize(testCase,attention.Position,[9 8]);
verifySize(testCase,attention.Exitflg,[8 7]);
verifyEqual(testCase,attention.topology_edges(1:3,:),[1 0;2 0;2 1]);
verifyEqual(testCase,attention.delay_steps_hist,equal.delay_steps_hist);
expectedDelay = (attention.delayGateUniform<1-attention.nominalDelayProbability) ...
    .*floor(attention.delaySizeUniform*(cfg.maxDelay+1));
verifyEqual(testCase,attention.delay_steps_hist,expectedDelay);
verifyEqual(testCase,attention.received_age_hist,min(expectedDelay,(0:7).'));
for run = [attention equal]
    m = RAADComputeMetrics(run);
    verifyEqual(testCase,[m.Collision m.SolverFailCnt m.NaNCount m.InfCount],[0 0 0 0]);
    verifyLessThan(testCase,max(run.terminal_abs_residual,[],'all'),cfg.solver.tolerance);
    verifyEqual(testCase,m.MinGap,20,'AbsTol',1e-9);
end
end

function testMetricsHandCalculation(testCase)
cfg = RAADDefaultConfig(); cfg.nFollowers = 1; cfg.Tsim = .2;
cfg.vehicle = structfun(@(x)x(1),cfg.vehicle,'UniformOutput',false);
z = zeros(2,1);
S = struct('config',cfg,'time',[0;.1;.2],'Position',[0 -19;2 -17;4 -15], ...
    'Velocity',[20 20;20 20.2;20 20.1],'Acc',[0 0;0 2;0 -1],'Torque',zeros(3,1), ...
    'U',z,'Cost',z,'Exitflg',[1;-2],'solve_time_s',z,'delay_steps_hist',z, ...
    'p_succ_hist',ones(2,1),'attention_weights_hist',ones(2,1),'terminal_abs_residual',zeros(2,1,3));
m = RAADComputeMetrics(S);
verifyEqual(testCase,m.CFI,52,'AbsTol',1e-12);
verifyEqual(testCase,m.CDC,25,'AbsTol',1e-12);
rawPower = (cfg.vehicle.drag*20.2^2+cfg.vehicle.mass*(cfg.g*cfg.vehicle.rolling+2))*20.2/cfg.vehicle.etaDrive;
verifyEqual(testCase,m.CFC,0.1*(rawPower/(32e6*cfg.metrics.fuelEfficiency)+.006),'AbsTol',1e-12);
verifyEqual(testCase,[m.MinGap m.SolverFailCnt],[19 1]);
end
