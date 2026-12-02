function [summary,resultPath] = SimulateZhang( ...
    topology,scenario,outputDir,runTag,verbose,parameterFile)

% Method-faithful Zhang et al. trust-guided tracking DMPC on the frozen
% 15-vehicle common testbed. This file contains no DPF-ZT mechanism.
% Initialization
if nargin<2 || isempty(scenario)
    switch upper(string(topology))
        case "TPF"
            scenario = LoadTPFTPLF15VehMainComparisonScenario();
        case "TPLF"
            scenario = LoadTPLF15VehStaggeredScenario();
        otherwise
            error('Zhang:Topology','Unsupported topology: %s',string(topology));
    end
end
if nargin < 5 || isempty(verbose)
    verbose = false;
end
expDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(expDir);
SetupPaths();
if nargin < 6 || isempty(parameterFile)
    parameterFile = fullfile(projectRoot,'Parameters','PlatoonParameter_15veh_T18.mat');
end
if nargin < 3 || isempty(outputDir)
    outputDir = fullfile(projectRoot, ...
        'results_main_comparison_15veh_tpf_tplf_directevidence', ...
        'LiteratureComparison_Zhang15');
end
if nargin < 4 || isempty(runTag)
    runTag = sprintf('%s_Zhang_Attack',upper(char(topology)));
end
resultPath=fullfile(outputDir,[char(runTag) '.mat']);
if isfile(resultPath)
    error('Zhang:RefuseOverwrite', ...
        'Zhang result already exists; use a clean result directory: %s',resultPath);
end
assert(isfile(parameterFile),'Missing common parameter file: %s',parameterFile);
if ~exist(outputDir,'dir')
    mkdir(outputDir);
end
P = load(parameterFile);
requiredParameters = {'Num_veh','Num_step','Tim_step','Time_sim','Mass','R', ...
    'g','f','Eta','Ca','Tao','Torquebound','AccMin','AccMax'};
for k = 1:numel(requiredParameters)
    assert(isfield(P,requiredParameters{k}), ...
        'Parameter file lacks %s.',requiredParameters{k});
end
Num_veh = P.Num_veh;
Num_step = P.Num_step;
Tim_step = P.Tim_step;
Time_sim = P.Time_sim;
Mass = P.Mass;
radius = P.R;
gravity = P.g;
rolling = P.f;
efficiency = P.Eta;
drag = P.Ca;
lag = P.Tao;
Torquebound = P.Torquebound;
AccMin = P.AccMin;
AccMax = P.AccMax;
assert(Num_veh==15 && abs(Tim_step-0.1)<1e-12 && abs(Time_sim-18)<1e-12, ...
    'Zhang common-testbed runner requires N=15, Ts=0.1 s, T=18 s.');
Np = 20;
d = 20;
Ts = Tim_step;
N = Num_veh;
T_end = Time_sim;
topology = upper(string(topology));
graph = zhang_build_neighbor_sets(Num_veh,topology);

% Zhang vehicle Case 2 / Table II parameters (N is overridden by the
% common benchmark horizon Np=20 as required for fair comparison).
zhang_parameters = struct('mu1',0.01,'mu2',0.05,'sigma',0.8,'eta',0.5, ...
    'Q',10*eye(2),'paper_case',"Vehicle platoon Case 2", ...
    'paper_horizon',10,'benchmark_horizon',Np,'eps_trust',1e-12);

% Frozen common leader profile and initial plant state.
[x0Ref,v0Ref,a0,x0,v0] = LeaderReference(Num_step,Np,Tim_step);
a0Ref = zeros(Num_step+Np,1);
a0Ref(1/Tim_step+1:2/Tim_step)=2;
Postion = zeros(Num_step,Num_veh);
Velocity = zeros(Num_step,Num_veh);
Torque = zeros(Num_step,Num_veh);
U = NaN(Num_step,Num_veh);
Cost = NaN(Num_step,Num_veh);
Exitflg = NaN(Num_step,Num_veh);
solve_time_history = NaN(Num_step,Num_veh);
fallback_history = false(Num_step,Num_veh);
for veh = 1:Num_veh
    Postion(1,veh)=x0(1)-veh*d;
    Velocity(1,veh)=20;
    Torque(1,veh)=(Mass(veh)*gravity*rolling+drag(veh)*20^2)* ...
        radius(veh)/efficiency;
end
initial_state = [Postion(1,:);Velocity(1,:);Torque(1,:)];

% Initial feasible prediction bank, used only as the k=0 packet from which
% Zhang's first candidate trajectory is shifted.
previousOptimal = zeros(Num_veh,Np+1,3);
previousInput = zeros(Np,Num_veh);
for veh = 1:Num_veh
    previousOptimal(veh,1,:) = [Postion(1,veh),Velocity(1,veh),Torque(1,veh)];
    ueq = radius(veh)/efficiency*(drag(veh)*Velocity(1,veh)^2 + ...
        Mass(veh)*gravity*rolling);
    previousInput(:,veh)=ueq;
    state = squeeze(previousOptimal(veh,1,:)).';
    for s = 1:Np
        [state(1),state(2),state(3)] = VehicleDynamics(ueq,Tim_step, ...
            state(1),state(2),state(3),Mass(veh),radius(veh),gravity, ...
            rolling,efficiency,drag(veh),lag(veh));
        previousOptimal(veh,s+1,:)=state;
    end
end

% Complete Zhang-method logging.
gamma_D_history = NaN(Num_step,Num_veh,Num_veh);
gamma_I_history = NaN(Num_step,Num_veh,Num_veh);
gamma_global_history = NaN(Num_step,Num_veh,Num_veh);
recommendation_credibility_history = NaN(Num_step,Num_veh,Num_veh);
recommendation_error_history = NaN(Num_step,Num_veh,Num_veh);
bpa_trust_history = NaN(Num_step,Num_veh,Num_veh,Num_veh);
bpa_distrust_history = NaN(size(bpa_trust_history));
bpa_uncertainty_history = NaN(size(bpa_trust_history));
candidate_trajectory_history = NaN(Num_step,Num_veh,Num_veh,Np,2);
clean_packet_history = NaN(Num_step,Num_veh,Num_veh,Np,2);
attacked_packet_history = NaN(size(clean_packet_history));
attack_packet_delta_history = NaN(size(clean_packet_history));
artificial_reference_history = NaN(Num_step,Num_veh,Np,2);
optimal_prediction_history = NaN(Num_step,Num_veh,Np+1,3);
optimal_prediction_history(1,:,:,:) = reshape(previousOptimal, ...
    [1 Num_veh Np+1 3]);
z_history = zeros(Num_step,Num_veh,2);
for veh = 1:Num_veh
    z_history(1,veh,:) = [Postion(1,veh)-(x0Ref(1)-veh*d), ...
        Velocity(1,veh)-v0Ref(1)];
end
for edgeIndex = 1:size(graph.edges,1)
    receiver=graph.edges(edgeIndex,1);
    sender=graph.edges(edgeIndex,2);
    gamma_D_history(1,receiver,sender)=1;
    gamma_I_history(1,receiver,sender)=1;
    gamma_global_history(1,receiver,sender)=1;
end
attack_cfg = struct('position_bias',5.0,'velocity_bias',3.0, ...
    'physics_tail_length',3,'physics_acc_excess',0.5, ...
    'data_weight',1.0,'physics_weight',1.0);
attack_trust_base = TrustParameters();
sender_attack_trust_params = cell(Num_veh,1);
for sender = 1:Num_veh
    sender_attack_trust_params{sender} = BindVehicleTrustParameters( ...
        attack_trust_base,Mass(sender),radius(sender),efficiency,lag(sender), ...
        Torquebound(sender,:),AccMin,AccMax);
end
nAttackEdges = size(scenario.attack_edges,1);
attack_edge_history = false(Num_step,nAttackEdges);
attack_pulse_index_history = zeros(Num_step,nAttackEdges);
attack_data_scale_history = ones(Num_step,nAttackEdges);
attack_physics_scale_history = ones(Num_step,nAttackEdges);
wallClockTimePerControlStep = NaN(Num_step,1);
solver_settings = DMPCSolverSettings();
options = solver_settings.primary_options;

% Communication, optimization, and receding-horizon execution
for step = 2:Num_step
    stepTimer = tic;
    tNow = (step-1)*Tim_step;
    schedule = BuildAttackSchedule(tNow,scenario);
    attack_edge_history(step,:)=schedule.active(:).';
    attack_pulse_index_history(step,:)=schedule.pulse_index(:).';
    attack_data_scale_history(step,:)=schedule.data_scale(:).';
    attack_physics_scale_history(step,:)=schedule.physics_scale(:).';
    zCurrent = zeros(Num_veh,2);
    zPrevious = zeros(Num_veh,2);
    for veh = 1:Num_veh
        zCurrent(veh,:)=[Postion(step-1,veh)-(x0Ref(step-1)-veh*d), ...
            Velocity(step-1,veh)-v0Ref(step-1)];
        if step==2
            zPrevious(veh,:)=z_history(1,veh,:);
        else
            zPrevious(veh,:)=z_history(step-2,veh,:);
        end
        z_history(step-1,veh,:)=zCurrent(veh,:);
    end
    gammaD = NaN(Num_veh,Num_veh);
    for edgeIndex = 1:size(graph.edges,1)
        receiver=graph.edges(edgeIndex,1);
        sender=graph.edges(edgeIndex,2);
        gammaD(receiver,sender)=zhang_direct_trust(zCurrent(receiver,:), ...
            zCurrent(sender,:),zPrevious(receiver,:),zPrevious(sender,:), ...
            zhang_parameters.mu1,zhang_parameters.eps_trust);
        gamma_D_history(step,receiver,sender)=gammaD(receiver,sender);
    end
    credibility = NaN(Num_veh,Num_veh);
    credibilityError = NaN(Num_veh,Num_veh);
    for receiver = 1:Num_veh
        recommenders = unique(cell2mat(graph.intermediators(receiver,:)), ...
            'stable');
        recommenders = recommenders(:).';
        for recommender = recommenders
            public = graph.public_neighbors{receiver,recommender};
            [credibility(receiver,recommender),credibilityError(receiver,recommender)] = ...
                zhang_recommendation_credibility(receiver,recommender,public, ...
                gammaD,zhang_parameters.mu2,zhang_parameters.eta);
            recommendation_credibility_history(step,receiver,recommender) = ...
                credibility(receiver,recommender);
            recommendation_error_history(step,receiver,recommender) = ...
                credibilityError(receiver,recommender);
        end
    end
    gammaGlobal = NaN(Num_veh,Num_veh);
    for edgeIndex = 1:size(graph.edges,1)
        receiver=graph.edges(edgeIndex,1);
        sender=graph.edges(edgeIndex,2);
        intermediators = graph.intermediators{receiver,sender};
        credibilityVector = zeros(numel(intermediators),1);
        recommendationVector = zeros(numel(intermediators),1);
        for q = 1:numel(intermediators)
            v = intermediators(q);
            credibilityVector(q)=credibility(receiver,v);
            recommendationVector(q)=gammaD(v,sender);
        end
        [gammaI,mTrust,mDistrust,mUncertainty] = ...
            zhang_indirect_trust_dst(credibilityVector,recommendationVector);
        for q = 1:numel(intermediators)
            v=intermediators(q);
            bpa_trust_history(step,receiver,sender,v)=mTrust(q);
            bpa_distrust_history(step,receiver,sender,v)=mDistrust(q);
            bpa_uncertainty_history(step,receiver,sender,v)=mUncertainty(q);
        end
        gamma_I_history(step,receiver,sender)=gammaI;
        gammaGlobal(receiver,sender)=zhang_global_trust( ...
            gammaD(receiver,sender),gammaI,zhang_parameters.sigma);
        gamma_global_history(step,receiver,sender)=gammaGlobal(receiver,sender);
    end
    baseCandidate = cell(Num_veh,1);
    for sender = 1:Num_veh
        vehicleParameters = [Mass(sender),radius(sender),gravity,rolling, ...
            efficiency,drag(sender),lag(sender)];
        baseCandidate{sender}=zhang_build_candidate_trajectory( ...
            squeeze(previousOptimal(sender,:,:)),Tim_step,vehicleParameters);
    end
    nextOptimal = previousOptimal;
    nextInput = previousInput;
    for veh = 1:Num_veh
        neighbors = graph.incoming{veh};
        edgeCandidates = cell(Num_veh,1);
        leaderFuturePosition = x0Ref(step:step+Np-1);
        leaderFutureVelocity = v0Ref(step:step+Np-1);
        for sender = neighbors
            cleanPacket=baseCandidate{sender}(:,1:2);
            [attackedPacket,attackDelta]=zhang_apply_attack_packet( ...
                cleanPacket,veh,sender,schedule,scenario,attack_cfg,Tim_step, ...
                sender_attack_trust_params{sender});
            zCandidate=[attackedPacket(:,1)-(leaderFuturePosition-sender*d), ...
                attackedPacket(:,2)-leaderFutureVelocity];
            edgeCandidates{sender}=zCandidate;
            clean_packet_history(step,veh,sender,:,:) = reshape( ...
                cleanPacket,[1 1 1 Np 2]);
            attacked_packet_history(step,veh,sender,:,:) = reshape( ...
                attackedPacket,[1 1 1 Np 2]);
            attack_packet_delta_history(step,veh,sender,:,:) = reshape( ...
                attackDelta,[1 1 1 Np 2]);
            candidate_trajectory_history(step,veh,sender,:,:) = reshape( ...
                zCandidate,[1 1 1 Np 2]);
        end
        if veh==1
            zReference=zeros(Np,2);

            % trusted exogenous leader/formation reference
        else
            zReference=zhang_build_artificial_reference(neighbors, ...
                edgeCandidates,gammaGlobal(veh,:),Np);
        end
        artificial_reference_history(step,veh,:,:) = reshape( ...
            zReference,[1 1 Np 2]);
        X0=[Postion(step-1,veh),Velocity(step-1,veh),Torque(step-1,veh)];
        u0=previousInput(:,veh);
        lb=Torquebound(veh,1)*ones(Np,1);
        ub=Torquebound(veh,2)*ones(Np,1);
        packedParameters=[Mass(veh),radius(veh),gravity,rolling,efficiency, ...
            drag(veh),lag(veh),veh,leaderFuturePosition(:).', ...
            leaderFutureVelocity(:).',d];
        objective=@(u)zhang_tracking_cost(u,Np,Tim_step,X0, ...
            packedParameters,zReference,zhang_parameters.Q);
        solveTimer=tic;
        [u,Cost(step,veh),Exitflg(step,veh)] = fmincon(objective,u0, ...
            [],[],[],[],lb,ub,[],options);
        solve_time_history(step,veh)=toc(solveTimer);
        if isempty(u) || any(~isfinite(u))
            u=min(max(u0,lb),ub);
            fallback_history(step,veh)=true;
            Cost(step,veh)=objective(u);
        end
        U(step,veh)=u(1);
        prediction=zeros(Np+1,3);
        prediction(1,:)=X0;
        state=X0;
        for s=1:Np
            [state(1),state(2),state(3)] = VehicleDynamics(u(s),Tim_step, ...
                state(1),state(2),state(3),Mass(veh),radius(veh),gravity, ...
                rolling,efficiency,drag(veh),lag(veh));
            prediction(s+1,:)=state;
        end
        nextOptimal(veh,:,:)=prediction;
        terminalInput=radius(veh)/efficiency*(drag(veh)*prediction(end,2)^2 + ...
            Mass(veh)*gravity*rolling);
        nextInput(:,veh)=[u(2:end);terminalInput];
        optimal_prediction_history(step,veh,:,:) = reshape( ...
            prediction,[1 1 Np+1 3]);
        [Postion(step,veh),Velocity(step,veh),Torque(step,veh)] = ...
            VehicleDynamics(U(step,veh),Tim_step,Postion(step-1,veh), ...
            Velocity(step-1,veh),Torque(step-1,veh),Mass(veh), ...
            radius(veh),gravity,rolling,efficiency,drag(veh),lag(veh));
        z_history(step,veh,:)=[Postion(step,veh)-(x0Ref(step)-veh*d), ...
            Velocity(step,veh)-v0Ref(step)];
    end
    previousOptimal=nextOptimal;
    previousInput=nextInput;
    wallClockTimePerControlStep(step)=toc(stepTimer);
    if verbose
        fprintf('%s Zhang step %d/%d, t=%.1f s\n',topology,step,Num_step,tNow);
    end
end
[spacing_error,velocity_error] = computeErrors(Postion,Velocity,x0,v0,d);
spacing_error_history=spacing_error;
velocity_error_history=velocity_error;
Position=Postion;
time=(0:Num_step-1)'*Tim_step;
sim_end=Num_step;
Num_control_steps=Num_step-1;
fallback_used=fallback_history;
solver_exitflag_history=Exitflg;
wall_clock_time_per_control_step=wallClockTimePerControlStep;
topology_edges=graph.edges;
intermediator_sets=graph.intermediators;
intermediator_mask=graph.intermediator_mask;
attack_configuration=scenario;
attack_schedule=makeAttackSchedule(scenario,time,attack_edge_history, ...
    attack_pulse_index_history,attack_data_scale_history,attack_physics_scale_history);
vehicle_parameters=struct('Mass',Mass,'R',radius,'Ca',drag,'Tao',lag, ...
    'Torquebound',Torquebound,'g',gravity,'f',rolling,'Eta',efficiency, ...
    'AccMin',AccMin,'AccMax',AccMax,'seed',getOptional(P,'seed',NaN));
method="Zhang-based Zero-Trust DMPC";
method_name=method;
method_source="Zhang et al., Distributed MPC for Safe and Scalable Consensus of Heterogeneous Multi-Agent Systems in a Zero-Trust Environment";
method_adaptation="method-faithful adaptation to common 15-vehicle platoon testbed";
source_chain={'SimulateZhang.m (local trust, trajectories, attack packet and cost)', ...
    'VehicleDynamics.m','LeaderReference.m','BuildAttackSchedule.m', ...
    'ApplyAttack.m','TrustParameters.m','BindVehicleTrustParameters.m', ...
    'DMPCSolverSettings.m'};
solver_options=options;
terminal_extension="plant-consistent equilibrium-input extension";
if isfile(resultPath)
    error('Zhang:RefuseOverwrite', ...
        'Zhang result already exists; use a clean result directory: %s',resultPath);
end
save(resultPath,'Num_veh','Num_step','Num_control_steps','Tim_step','Ts', ...
    'Time_sim','T_end','Np','N','d','time','sim_end','Postion','Position', ...
    'Velocity','Torque','U','Cost','Exitflg','solver_exitflag_history', ...
    'solve_time_history','wallClockTimePerControlStep', ...
    'wall_clock_time_per_control_step','fallback_history','fallback_used', ...
    'spacing_error','velocity_error','spacing_error_history', ...
    'velocity_error_history','gamma_D_history','gamma_I_history', ...
    'gamma_global_history','recommendation_credibility_history', ...
    'recommendation_error_history','bpa_trust_history', ...
    'bpa_distrust_history','bpa_uncertainty_history', ...
    'candidate_trajectory_history','clean_packet_history', ...
    'attacked_packet_history','attack_packet_delta_history', ...
    'artificial_reference_history','optimal_prediction_history','z_history', ...
    'topology','topology_edges','intermediator_sets','intermediator_mask', ...
    'graph','scenario','attack_configuration','attack_schedule','attack_cfg', ...
    'attack_trust_base','sender_attack_trust_params', ...
    'attack_edge_history','attack_pulse_index_history', ...
    'attack_data_scale_history','attack_physics_scale_history', ...
    'a0','v0','x0','a0Ref','v0Ref','x0Ref','initial_state', ...
    'vehicle_parameters','parameterFile','method','method_name','method_source', ...
    'method_adaptation','source_chain','zhang_parameters','solver_options', ...
    'solver_settings', ...
    'terminal_extension','-v7.3');
controlValues=U(2:end,:);
lowerBounds=repmat(Torquebound(:,1).',Num_step-1,1);
upperBounds=repmat(Torquebound(:,2).',Num_step-1,1);
finiteControlMask=isfinite(controlValues);
controlViolationCount=sum(finiteControlMask & ...
    (controlValues<lowerBounds | controlValues>upperBounds),'all');
summary=struct('topology',topology,'method',method,'result_path',string(resultPath), ...
    'Num_veh',Num_veh,'Ts',Ts,'Time_sim',Time_sim,'Np',Np, ...
    'solver_failure_count',sum(Exitflg(2:end,:)<=0,'all'), ...
    'fallback_count',sum(fallback_history(2:end,:),'all'), ...
    'control_bound_violation_count',controlViolationCount, ...
    'nan_count',sum(isnan([Postion(:);Velocity(:);Torque(:);controlValues(:)])), ...
    'inf_count',sum(isinf([Postion(:);Velocity(:);Torque(:);controlValues(:)])), ...
    'mean_solve_time',mean(solve_time_history(2:end,:),'all','omitnan'), ...
    'max_solve_time',max(solve_time_history(2:end,:),[],'all','omitnan'));
fprintf('%s Zhang completed: %s; nonpositive exits=%d; fallback=%d\n', ...
    topology,resultPath,summary.solver_failure_count,summary.fallback_count);
end

function value=getOptional(S,name,defaultValue)
if isfield(S,name)
    value=S.(name);
else
    value=defaultValue;
end
end

function [spacingError,velocityError]=computeErrors(position,velocity,x0,v0,d)
spacingError=zeros(size(position));
spacingError(:,1)=x0(:)-position(:,1)-d;
for veh=2:size(position,2)
    spacingError(:,veh)=position(:,veh-1)-position(:,veh)-d;
end
velocityError=velocity-v0(:);
end

function schedule=makeAttackSchedule(scenario,time,active,pulseIndex,dataScale,physicsScale)
schedule=struct('edges',scenario.attack_edges, ...
    'attack_type',scenario.attack_type_by_edge,'start_time',scenario.attack_starts(:), ...
    'end_time',scenario.attack_ends(:),'time',time,'active',active, ...
    'pulse_index',pulseIndex,'data_scale',dataScale, ...
    'physics_scale',physicsScale,'pulses',scenario.attack_pulses);
end

% Zhang Comparison: internal mathematical steps, in their original order.

function graph = zhang_build_neighbor_sets(numVehicles,topology)

% Build incoming neighbors, public-neighbor sets, and Zhang intermediators.
% All directed edges are stored as [receiver sender]. Leader V0 is excluded.
topology = upper(string(topology));
assert(topology=="TPF" || topology=="TPLF",'Unsupported topology: %s',topology);
edges = zeros(0,2);
for receiver = 2:numVehicles
    edges(end+1,:) = [receiver receiver-1];

    %#ok<AGROW>
    % The frozen 15-vehicle TPF and TPLF result files both use the common
    % two-upstream-neighbor communication graph.  Their controller/reference
    % semantics differ, but the Zhang trust graph must match topology_edges.
    if receiver>=3
        edges(end+1,:) = [receiver receiver-2];

        %#ok<AGROW>
    end
end
incoming = cell(numVehicles,1);
for receiver = 1:numVehicles
    incoming{receiver} = edges(edges(:,1)==receiver,2).';
end
publicNeighbors = cell(numVehicles,numVehicles);
intermediators = cell(numVehicles,numVehicles);
intermediatorMask = false(numVehicles,numVehicles,numVehicles);
for receiver = 1:numVehicles
    for sender = incoming{receiver}
        candidates = zeros(1,0);
        for v = 1:numVehicles
            if v==receiver || v==sender
                continue;
            end
            if ismember(sender,incoming{v}) && ismember(v,incoming{receiver})
                candidates(end+1) = v;

                %#ok<AGROW>
                intermediatorMask(receiver,sender,v) = true;
            end
        end
        intermediators{receiver,sender} = candidates;
        for v = candidates
            publicNeighbors{receiver,v} = intersect( ...
                incoming{receiver},incoming{v},'stable');
        end
    end
end
graph = struct('topology',topology,'edges',edges,'incoming',{incoming}, ...
    'public_neighbors',{publicNeighbors},'intermediators',{intermediators}, ...
    'intermediator_mask',intermediatorMask);
end

function gammaD = zhang_direct_trust(zReceiver,zSender,zReceiverPrev,zSenderPrev,mu1,epsTrust)

% Zhang et al. Eq. (4): direct behavioral trust.
if nargin < 6 || isempty(epsTrust)
    epsTrust = 1e-12;
end
currentDistance = norm(zReceiver(:)-zSender(:),2);
previousDistance = norm(zReceiverPrev(:)-zSenderPrev(:),2);
ratio = currentDistance/max(previousDistance,epsTrust);
gammaD = exp(-mu1*ratio);
gammaD = min(1,max(realmin('double'),gammaD));
end

function [credibility,evaluationError] = zhang_recommendation_credibility( ...
    receiver,recommender,publicNeighbors,gammaD,mu2,eta)

% Zhang et al. Eqs. (5)-(6). Empty public-neighbor sets naturally give S=1.
nPublic = numel(publicNeighbors);
if nPublic == 0
    evaluationError = 0;
else
    delta = zeros(nPublic,1);
    for k = 1:nPublic
        target = publicNeighbors(k);
        delta(k) = gammaD(receiver,target)-gammaD(recommender,target);
    end
    evaluationError = sqrt(sum(delta.^2)/nPublic);
end
availabilityWeight = nPublic/(nPublic+eta);
credibility = (1-availabilityWeight) + ...
    availabilityWeight*exp(-mu2*evaluationError);
credibility = min(1,max(realmin('double'),credibility));
end

function [gammaI,mTrust,mDistrust,mUncertainty] = ...
    zhang_indirect_trust_dst(credibility,directRecommendation)

% Zhang et al. Eqs. (8)-(12), including the empty-intermediator case.
credibility = credibility(:);
directRecommendation = directRecommendation(:);
assert(numel(credibility)==numel(directRecommendation), ...
    'Credibility/direct-recommendation dimensions differ.');
if isempty(credibility)
    gammaI = 0;
    mTrust = zeros(0,1);
    mDistrust = zeros(0,1);
    mUncertainty = zeros(0,1);
    return;
end
denominator = sum(credibility);
assert(isfinite(denominator) && denominator>0, ...
    'Zhang BPA normalization denominator must be positive.');
mTrust = credibility.*directRecommendation/denominator;
mTrust = min(1,max(0,mTrust));
mDistrust = zeros(size(mTrust));
mUncertainty = 1-mTrust;
gammaI = 1-prod(1-mTrust);
gammaI = min(1,max(0,gammaI));
end

function gamma = zhang_global_trust(gammaD,gammaI,sigma)

% Zhang et al. Eq. (13): convex fusion of direct and indirect trust.
gamma = sigma.*gammaD + (1-sigma).*gammaI;
gamma = min(1,max(0,gamma));
end

function candidate = zhang_build_candidate_trajectory(previousOptimal,Ts,vehicleParameters)

% Zhang candidate: previous optimum shifted once plus plant-consistent
% terminal extension. previousOptimal is (Np+1)-by-3 for [p,v,T].
assert(size(previousOptimal,2)==3 && size(previousOptimal,1)>=3, ...
    'Previous optimal prediction must be (Np+1)-by-3.');
Np = size(previousOptimal,1)-1;
candidate = zeros(Np,3);
candidate(1:Np-1,:) = previousOptimal(3:Np+1,:);
terminal = previousOptimal(Np+1,:);
mass = vehicleParameters(1);
radius = vehicleParameters(2);
gravity = vehicleParameters(3);
rolling = vehicleParameters(4);
efficiency = vehicleParameters(5);
drag = vehicleParameters(6);
lag = vehicleParameters(7);
terminalInput = radius/efficiency*(drag*terminal(2)^2 + mass*gravity*rolling);
[candidate(Np,1),candidate(Np,2),candidate(Np,3)] = VehicleDynamics( ...
    terminalInput,Ts,terminal(1),terminal(2),terminal(3),mass,radius, ...
    gravity,rolling,efficiency,drag,lag);
end

function reference = zhang_build_artificial_reference(neighbors,edgeCandidates,gammaRow,Np)

% Zhang et al. Eq. (14): direct adjacency/trust weighted sum, no renormalization.
if isempty(neighbors)
    reference = zeros(Np,2);
    return;
end
adjacencyWeight = 1/numel(neighbors);
reference = zeros(Np,2);
for k = 1:numel(neighbors)
    sender = neighbors(k);
    candidate = edgeCandidates{sender};
    assert(isequal(size(candidate),[Np 2]), ...
        'Candidate trajectory dimension mismatch for sender V%d.',sender);
    reference = reference + adjacencyWeight*gammaRow(sender)*candidate;
end
end

function [attackedPacket,attackDelta] = zhang_apply_attack_packet( ...
    cleanPacket,receiver,sender,schedule,scenario,attackCfg,Ts,senderTrustParams)

% Apply the common frozen trajectory-packet attack operator.
% Current measured states and trust quantities are never modified here.
attackedPacket = cleanPacket;
edgeIndex = find(scenario.attack_edges(:,1)==receiver & ...
    scenario.attack_edges(:,2)==sender,1);
if isempty(edgeIndex) || ~schedule.active(edgeIndex) || ...
        string(schedule.edge_type(edgeIndex))=="none"
    attackDelta = zeros(size(cleanPacket));
    return;
end
dataWeight = schedule.data_scale(edgeIndex);
physicsWeight = schedule.physics_scale(edgeIndex);
attackType = string(schedule.edge_type(edgeIndex));
pulseAttackCfg = attackCfg;
pulseAttackCfg.data_weight = dataWeight;
pulseAttackCfg.physics_weight = physicsWeight;
if nargin < 8 || isempty(senderTrustParams)

    % Backward-compatible replay of legacy Zhang MAT files. New formal
    % runs always pass the authenticated sender-specific physical envelope.
    senderTrustParams = struct('a_max',6);
end
[attackedPacket,~] = ApplyAttack( ...
    cleanPacket,cleanPacket,attackType,Ts,senderTrustParams,pulseAttackCfg);
attackDelta = attackedPacket-cleanPacket;
end

function cost = zhang_tracking_cost(u,Np,Ts,X0,vehicleParameters,zReference,Qzhang)

% Zhang vehicle-case tracking cost on coordination outputs [e_p,e_v].
% zReference already uses formation-error coordinates.
mass = vehicleParameters(1);
radius = vehicleParameters(2);
gravity = vehicleParameters(3);
rolling = vehicleParameters(4);
efficiency = vehicleParameters(5);
drag = vehicleParameters(6);
lag = vehicleParameters(7);
vehicleIndex = vehicleParameters(8);
leaderPosition = vehicleParameters(9:9+Np-1);
leaderVelocity = vehicleParameters(9+Np:9+2*Np-1);
spacing = vehicleParameters(end);
state = X0(:).';
cost = 0;
for s = 1:Np
    [state(1),state(2),state(3)] = VehicleDynamics(u(s),Ts, ...
        state(1),state(2),state(3),mass,radius,gravity,rolling, ...
        efficiency,drag,lag);
    z = [state(1)-(leaderPosition(s)-vehicleIndex*spacing), ...
        state(2)-leaderVelocity(s)];
    error = z-zReference(s,:);
    cost = cost + error*Qzhang*error.';
end
assert(isfinite(cost),'Nonfinite Zhang tracking cost.');
end
