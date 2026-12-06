function result = SimulateRAADDMPC(cfg)
% Standalone synchronous Algorithm 1 implementation. Vehicle IDs start at 0.
% delayModel: [] for a nominal-distance Eq. (51) tape; K-by-E tape; or
% @(k,t,edges,currentStates,baselineDelay) -> E-by-1 integer delays.
% packetHook: @(k,t,edges,packets) -> E-by-4 replacement packet bank.
if nargin==0, cfg=RAADDefaultConfig(); end
validateattributes(cfg.Ts,{'double'},{'scalar','positive','finite'});
validateattributes(cfg.Tsim,{'double'},{'scalar','positive','finite'});
validateattributes(cfg.Np,{'numeric'},{'scalar','integer','>=',3});
validateattributes(cfg.nFollowers,{'numeric'},{'scalar','integer','positive'});
validateattributes(cfg.mPF,{'numeric'},{'scalar','integer','positive'});
validateattributes(cfg.maxDelay,{'numeric'},{'scalar','integer','nonnegative'});
n = cfg.nFollowers;
K = round(cfg.Tsim/cfg.Ts);
assert(K>=1 && abs(K*cfg.Ts-cfg.Tsim)<1e-10,'RAAD:SampleGrid','Tsim must span full sample intervals.');
cfg.vehicle = expand_parameters(cfg.vehicle,n);
opts = optimoptions('fmincon','Algorithm','sqp','Display','off', ...
    'SpecifyObjectiveGradient',true,'SpecifyConstraintGradient',true, ...
    'OptimalityTolerance',cfg.solver.tolerance,'ConstraintTolerance',cfg.solver.tolerance, ...
    'MaxIterations',cfg.solver.maxIterations);

time = (0:K)'*cfg.Ts;
leader = @RAADLeaderTrajectory;
if ~isempty(cfg.leaderProfile), leader = cfg.leaderProfile; end
[p0,v0,a0] = leader(time);
validateattributes([p0(:),v0(:),a0(:)],{'numeric'},{'size',[K+1 3],'finite','real'});
Position = zeros(K+1,n+1); Position(:,1) = p0(:);
Velocity = zeros(K+1,n+1); Velocity(:,1) = v0(:);
Acc = zeros(K+1,n+1); Acc(:,1) = a0(:);
Torque = zeros(K+1,n);
Position(1,2:end) = p0(1)-cfg.dDes*(1:n)+cfg.initialPositionOffset;
Velocity(1,2:end) = v0(1);
vehicles = cell(n,1);
horizon = cfg.Np;
assumed = zeros(horizon+1,2,n);
warm = zeros(horizon,n);
edges = zeros(sum(min(1:n,cfg.mPF)),2);
inbound = cell(n,1);
last = 0;
for i=1:n
    senders = (max(0,i-cfg.mPF):i-1).';
    inbound{i} = last+(1:numel(senders));
    edges(inbound{i},:) = [repmat(i,numel(senders),1),senders];
    last = last+numel(senders);
    vehicle = structfun(@(field)field(i),cfg.vehicle,'UniformOutput',false);
    vehicle.g = cfg.g;
    vehicles{i} = vehicle;
    Torque(1,i) = equilibrium_torque(v0(1),vehicle);
    warm(:,i) = Torque(1,i);
    assumed(:,:,i) = [Position(1,i+1)+(0:horizon)'*cfg.Ts*v0(1),repmat(v0(1),horizon+1,1)];
end

stream = RandStream('mt19937ar','Seed',cfg.seed);
nominalProbability = RAADChannelSuccessProb(cfg.dDes*(edges(:,1)-edges(:,2)),cfg.channel).';
delayGateUniform = rand(stream,K,last);
delaySizeUniform = rand(stream,K,last);
nominalDelay = (delayGateUniform<1-nominalProbability).*floor(delaySizeUniform*(cfg.maxDelay+1));
if isnumeric(cfg.delayModel) && ~isempty(cfg.delayModel)
    validateattributes(cfg.delayModel,{'numeric'},{'size',[K,last],'integer','nonnegative','<=',cfg.maxDelay});
    nominalDelay = cfg.delayModel;
end
U = zeros(K,n); Cost = zeros(K,n); Exitflg = zeros(K,n);
solve_time_s = zeros(K,n);
iterations = zeros(K,n);
terminal_abs_residual = zeros(K,n,3);
attention_weights_hist = zeros(K,last);
p_succ_hist = zeros(K,last);
delay_steps_hist = zeros(K,last);
received_age_hist = zeros(K,last);
sender = edges(:,2)+1; receiver = edges(:,1)+1;
runClock = tic;
for k=1:K
    % All packets read from one sample snapshot. Commands commit at k+1.
    states = [Position(k,:).',Velocity(k,:).',[0;Torque(k,:).']];
    distance = abs(states(sender,1)-states(receiver,1));
    probability = RAADChannelSuccessProb(distance,cfg.channel);
    delay = nominalDelay(k,:).';
    if isa(cfg.delayModel,'function_handle')
        delay = cfg.delayModel(k,time(k),edges,states,delay);
        validateattributes(delay,{'numeric'},{'size',[last 1],'integer','nonnegative','<=',cfg.maxDelay});
    end
    receiveIndex = max(1,k-delay);
    sampleIndex = sub2ind(size(Position),receiveIndex,sender);
    packets = [Position(sampleIndex),Velocity(sampleIndex),k-receiveIndex,probability];
    if ~isempty(cfg.packetHook)
        packets = cfg.packetHook(k,time(k),edges,packets);
        validateattributes(packets,{'double'},{'size',[last 4],'finite','real'});
    end
    delay_steps_hist(k,:) = delay.';
    received_age_hist(k,:) = packets(:,3).';
    p_succ_hist(k,:) = packets(:,4).';
    for i=1:n
        j = inbound{i};
        x0 = states(i+1,:);
        [ref,w] = RAADAttentionFusion(i,edges(j,2),states(i+1,1),packets(j,:),cfg);
        attention_weights_hist(k,j) = w.';
        vehicle = vehicles{i};
        solveClock = tic;
        [u, X, cost, exitFlag, solveOutput, terminalError] = solve_vehicle( ...
            x0,warm(:,i),ref,assumed(:,:,i),vehicle,cfg,opts);
        solve_time_s(k,i) = toc(solveClock);
        iterations(k,i) = solveOutput.iterations;
        terminal_abs_residual(k,i,:) = abs(terminalError);
        U(k,i) = u(1); Cost(k,i) = cost; Exitflg(k,i) = exitFlag;
        Position(k+1,i+1) = X(2,1); Velocity(k+1,i+1) = X(2,2);
        Torque(k+1,i) = X(2,3);
        Acc(k+1,i+1) = (X(2,2)-X(1,2))/cfg.Ts;
        warm(:,i) = [u(2:end);equilibrium_torque(X(end,2),vehicle)];
        assumed(1:end-1,:,i) = X(2:end,1:2);
        assumed(end,:,i) = X(end,1:2)+[cfg.Ts*X(end,2),0];
    end
end
result = struct('config',cfg,'time',time,'Position',Position,'Velocity',Velocity,'Acc',Acc, ...
    'Torque',Torque,'U',U,'Cost',Cost,'Exitflg',Exitflg,'topology_edges',edges, ...
    'delay_steps_hist',delay_steps_hist,'received_age_hist',received_age_hist, ...
    'delayGateUniform',delayGateUniform,'delaySizeUniform',delaySizeUniform, ...
    'nominalDelayProbability',nominalProbability,'p_succ_hist',p_succ_hist, ...
    'attention_weights_hist',attention_weights_hist,'solve_time_s',solve_time_s, ...
    'solver_iterations',iterations,'terminal_abs_residual',terminal_abs_residual,'wall_time_s',toc(runClock));
end

function [u, X, cost, flag, details, terminalError] = solve_vehicle(x0,warm,ref,assumed,vehicle,cfg,opts)
bound = cfg.accelLimit*vehicle.mass*vehicle.radius/vehicle.etaDrive;
uEqFactor = vehicle.radius/vehicle.etaDrive;
torqueTarget = equilibrium_torque(ref(end,2),vehicle);
target = [ref(end,:),torqueTarget];
n = cfg.Np;
Q = cfg.weights.Q; F = cfg.weights.F; R = cfg.weights.R;
lastZ = []; optimizedX = []; gradient = []; terminalJac = []; value = [];
objectiveScale = max([1e3,norm(Q,inf),norm(F,inf)]);
constraintScale = [1;1;100];
[z,~,flag,details] = fmincon(@objective,warm/bound,[],[],[],[], ...
    -ones(n,1),ones(n,1),@terminal,opts);
assert(~isempty(z) && all(isfinite(z)), 'RAAD:InvalidSolve','Solver returned an invalid command sequence.');
u = z*bound;
evaluate(z);
X = optimizedX;
cost = value;
terminalError = X(end,:)-target;

    function [y,g] = objective(z)
        evaluate(z);
        y = value/objectiveScale; g = gradient/objectiveScale;
    end

    function [c,ceq,dc,dceq] = terminal(z)
        evaluate(z);
        c = []; dc = [];
        ceq = (optimizedX(end,:)-target).'./constraintScale;
        dceq = terminalJac./constraintScale.';
    end

    function evaluate(z)
        if isequal(z,lastZ), return; end
        lastZ = z;
        [optimizedX,DP,DV,DT] = RAADVehicleRollout(x0,z*bound,vehicle,cfg.Ts);
        tracking = optimizedX(1:n,1:2)-ref(1:n,:);
        memory = optimizedX(1:n,1:2)-assumed(1:n,:);
        speed = optimizedX(1:n,2);
        effort = z*bound-equilibrium_torque(speed,vehicle);
        q = tracking*Q;
        f = memory*F;
        value = sum(q.*tracking+f.*memory,'all')+R*dot(effort,effort);
        gState = 2*(q+f);
        dEq = 2*uEqFactor*vehicle.drag*speed;
        gradient = bound*(DP(1:n,:).'*gState(:,1)+ ...
            DV(1:n,:).'*(gState(:,2)-2*R*effort.*dEq)+2*R*effort);
        terminalJac = bound*[DP(end,:).',DV(end,:).',DT(end,:).'];
    end
end

function torque = equilibrium_torque(speed,vehicle)
torque = (vehicle.radius/vehicle.etaDrive)*(vehicle.drag*speed.^2+vehicle.mass*vehicle.g*vehicle.rolling);
end

function vehicle = expand_parameters(vehicle,n)
for field = ["mass","tau","drag","radius","etaDrive","rolling"]
    value=vehicle.(field);
    validateattributes(value,{'numeric'},{'vector','nonempty','real','finite','positive'});
    vehicle.(field)=reshape(value(mod(0:n-1,numel(value))+1),1,[]);
end
end
