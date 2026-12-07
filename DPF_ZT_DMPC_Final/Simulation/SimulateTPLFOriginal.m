function [summary, resultPath] = SimulateTPLFOriginal(...
    scenario, outputDir, runTag, verbose, parameterFile, diagnosticOverride)

% Original TPLF DMPC with direct received trajectories and its original solver.
assert(nargin >= 1 && ~isempty(scenario), ...
    'A scenario must be supplied by the 15-vehicle experiment entry.');

% Initialization
if nargin < 2 || isempty(outputDir)
    outputDir = pwd;
end
if nargin < 3 || isempty(runTag)
    runTag = 'TPLF_Original';
end
if nargin < 4 || isempty(verbose)
    verbose = false;
end
if nargin < 5 || isempty(parameterFile)
    expDir = fileparts(mfilename('fullpath'));
    parameterFile = fullfile(fileparts(expDir), 'Parameters', 'PlatoonParameter_15veh_T18.mat');
end
if nargin < 6 || isempty(diagnosticOverride)
    diagnosticOverride = struct();
end
exact_zheng_reproduction = false;
allow_non20 = false;
allow_custom_scenario = false;
allow_custom_horizon = false;
if isstruct(diagnosticOverride) && isfield(diagnosticOverride, 'exact_zheng_reproduction')
    exact_zheng_reproduction = logical(diagnosticOverride.exact_zheng_reproduction);
end
if isstruct(diagnosticOverride) && isfield(diagnosticOverride, 'allow_non20')
    allow_non20 = logical(diagnosticOverride.allow_non20);
end
if isstruct(diagnosticOverride) && isfield(diagnosticOverride, 'allow_custom_scenario')
    allow_custom_scenario = logical(diagnosticOverride.allow_custom_scenario);
end
if isstruct(diagnosticOverride) && isfield(diagnosticOverride, 'allow_custom_horizon')
    allow_custom_horizon = logical(diagnosticOverride.allow_custom_horizon);
end
expDir = fileparts(mfilename('fullpath'));
rootDir = fileparts(expDir);
SetupPaths();
load(parameterFile);
if ~exact_zheng_reproduction
    validate_main_scenario(scenario, allow_non20, Num_veh, allow_custom_scenario);
end
if ~exact_zheng_reproduction
    assert((Num_veh == 15 || allow_non20) && abs(Tim_step - 0.1) < 1e-12 && ...
        (abs(Time_sim - 18) < 1e-12 || allow_custom_horizon), ...
        'Original TPLF requires N=15, Ts=0.1 s and T=18 s unless an explicit dimension override is supplied.');
end
if ~exist('seed', 'var')
    seed = [];
end
Np = 20;
Postion = zeros(Num_step, Num_veh);
Velocity = zeros(Num_step, Num_veh);
Torque = zeros(Num_step, Num_veh);
U = zeros(Num_step, Num_veh);
Cost = NaN(Num_step, Num_veh);
Exitflg = NaN(Num_step, Num_veh);
fallback_used = false(Num_step, Num_veh);
Xend = zeros(Num_step, Num_veh);
Vend = zeros(Num_step, Num_veh);
d = 20;
[x0Ref,v0Ref,a0,x0,v0] = LeaderReference(Num_step,Np,Tim_step);
for veh = 1:Num_veh
    Postion(1, veh) = x0(1) - veh*d;
    Velocity(1, veh) = 20;
    Torque(1, veh) = (Mass(veh)*g*f + Ca(veh)*Velocity(1, veh)^2) * R(veh) / Eta;
end

% Exact previous-paper TPLF baseline weights.
F = repmat({10*eye(2)}, 1, Num_veh);
G = repmat({5*eye(2)}, 1, Num_veh);
Q = repmat({10*eye(2)}, 1, Num_veh);
Rcost = ones(1, Num_veh);
G{1} = zeros(2);
Pa = zeros(Np+1, Num_veh);
Va = zeros(Np+1, Num_veh);
ua = zeros(Np, Num_veh);
Pa_next = zeros(Np+1, Num_veh);
Va_next = zeros(Np+1, Num_veh);
ua_next = zeros(Np, Num_veh);
for veh = 1:Num_veh
    ua(:, veh) = Torque(1, veh);
    Pa(1, veh) = Postion(1, veh);
    Va(1, veh) = Velocity(1, veh);
    Ta = Torque(1, veh);
    for k = 1:Np
        [Pa(k+1, veh), Va(k+1, veh), Ta] = VehicleDynamics(ua(k, veh), ...
            Tim_step, Pa(k, veh), Va(k, veh), Ta, Mass(veh), R(veh), ...
            g, f, Eta, Ca(veh), Tao(veh));
    end
end

% Preserve the previous-paper Baseline solver configuration exactly.
tol_opt = 1e-5;
options = optimset('Display', 'off', 'TolFun', tol_opt, 'MaxIter', 2000, ...
    'LargeScale', 'off', 'RelLineSrchBnd', [], ...
    'RelLineSrchBndDuration', 1);
attackCfg = struct('position_bias', 5.0, 'velocity_bias', 3.0, ...
    'physics_tail_length', 3, 'physics_acc_excess', 0.5, ...
    'data_weight', 1.0, 'physics_weight', 1.0, 'slow_drift_rate', [0.35,0.25]);
attackEdgeHistory = false(Num_step, size(scenario.attack_edges, 1));
attackPulseIndexHistory = zeros(size(attackEdgeHistory));
attackDataScaleHistory = ones(size(attackEdgeHistory));
attackPhysicsScaleHistory = ones(size(attackEdgeHistory));
attack_effective_type_history = repmat("none",Num_step,size(scenario.attack_edges,1));
packet_received_history = NaN(Num_step,Num_veh,Num_veh);
held_packet_used_history = false(Num_step,Num_veh,Num_veh);
packet_age_history = NaN(Num_step,Num_veh,Num_veh);
sender_prediction_head_hist = NaN(Num_step,Num_veh,Num_veh,2);
log_fresh_prediction_horizon=isfield(scenario,'logFreshPredictionHorizon') && logical(scenario.logFreshPredictionHorizon);
if log_fresh_prediction_horizon
    fresh_prediction_history=NaN(Num_step,size(scenario.attack_edges,1),Np+1,2);
    held_prediction_history=NaN(Num_step,size(scenario.attack_edges,1),Np+1,2);
end
received_message_head_hist = sender_prediction_head_hist;
used_message_head_history = sender_prediction_head_hist;
Xhold_state = cell(Num_veh,Num_veh);
packet_age_state = zeros(Num_veh,Num_veh);
wallClockTimePerControlStep = NaN(Num_step, 1);
if exact_zheng_reproduction
    step_end = Num_step - Np;
else
    step_end = Num_step;
end

% Communication, optimization, and receding-horizon execution
for step = 2:step_end
    stepTimer = tic;

    % Zheng updates all vehicles from the same previous assumed-state bank;
    % the newly shifted bank is committed only after the vehicle loop.
    Pa_next = Pa;
    Va_next = Va;
    ua_next = ua;
    tNow = (step - 1) * Tim_step;
    schedule = BuildAttackSchedule(tNow, scenario);
    attackEdgeHistory(step, :) = schedule.active(:).';
    attackPulseIndexHistory(step, :) = schedule.pulse_index(:).';
    attackDataScaleHistory(step, :) = schedule.data_scale(:).';
    attackPhysicsScaleHistory(step, :) = schedule.physics_scale(:).';
    attack_effective_type_history(step, :) = schedule.effective_type(:).';
    for veh = 1:Num_veh
        vehicleType = [Mass(veh), R(veh), g, f, Eta, Ca(veh), Tao(veh)];
        X0 = [Postion(step-1, veh), Velocity(step-1, veh), Torque(step-1, veh)];
        Xa = [Pa(:, veh), Va(:, veh)];
        Xdes = [x0Ref(step-1:step+Np-1)-veh*d, v0Ref(step-1:step+Np-1)];
        u0 = ua(:, veh);
        lb = Torquebound(veh, 1) * ones(Np, 1);
        ub = Torquebound(veh, 2) * ones(Np, 1);
        if veh == 1
            originalTarget = Xdes(end, :);
            Pnp = originalTarget(1);
            Vnp = originalTarget(2);
            if exact_zheng_reproduction
                costFun = @(u) SingleNeighborRunningCost(Np, Tim_step, X0, u, vehicleType, ...
                    Q{veh}, Xdes, Rcost(veh), F{veh}, Xa, G{veh}, zeros(Np+1,2));
            else
                costFun = @(u) TPLFOriginalRunningCost(Np, Tim_step, X0, u, vehicleType, ...
                    Q{veh}, Xdes, Rcost(veh), F{veh}, Xa, G{veh}, zeros(Np+1,2));
            end
        else
            neighbors = veh-1;
            if veh >= 3
                neighbors = [veh-1, veh-2];
            end
            neighborPackets = cell(1, numel(neighbors));
            for mm = 1:numel(neighbors)
                sender = neighbors(mm);
                offset = (veh - sender) * d;
                Xmsg_nom = [Pa(:, sender), Va(:, sender)];
                Xcomm = [Xmsg_nom(:,1)-offset, Xmsg_nom(:,2)];
                edgeIdx=find(scenario.attack_edges(:,1)==veh & scenario.attack_edges(:,2)==sender,1);
                if log_fresh_prediction_horizon && ~isempty(edgeIdx)
                    fresh_prediction_history(step,edgeIdx,:,:)=reshape(Xmsg_nom,1,1,Np+1,2);
                end
                isPacketLoss=~isempty(edgeIdx) && schedule.active(edgeIdx) && ...
                    string(schedule.effective_type(edgeIdx))=="packet_loss";
                if isPacketLoss
                    if isempty(Xhold_state{veh,sender})
                        error('ZT20:MissingHeldPacket', ...
                            'Packet loss without prior delivery at t=%g, edge %d<-%d.',tNow,veh,sender);
                    end
                    Xused_abs=ShiftHeldPacket(Xhold_state{veh,sender},Tim_step);
                    Xhold_state{veh,sender}=Xused_abs;
                    packet_age_state(veh,sender)=packet_age_state(veh,sender)+1;
                    Xcomm=[Xused_abs(:,1)-offset,Xused_abs(:,2)];
                    Xmsg_eval=NaN(size(Xused_abs));
                    packet_received_history(step,veh,sender)=0;
                    held_packet_used_history(step,veh,sender)=true;
                    packet_age_history(step,veh,sender)=packet_age_state(veh,sender);
                else
                    [Xcomm,Xmsg_eval] = ApplyOriginalAttack(Xmsg_nom, Xcomm, ...
                        veh, sender, schedule, scenario, attackCfg, Tim_step, tNow);
                    Xused_abs=Xmsg_eval;
                    Xhold_state{veh,sender}=Xmsg_eval;
                    packet_age_state(veh,sender)=0;
                    packet_received_history(step,veh,sender)=1;
                    packet_age_history(step,veh,sender)=0;
                end
                sender_prediction_head_hist(step,veh,sender,:)=Xmsg_nom(1,1:2);
                if log_fresh_prediction_horizon && ~isempty(edgeIdx) && isPacketLoss
                    held_prediction_history(step,edgeIdx,:,:)=reshape(Xused_abs,1,1,Np+1,2);
                end
                received_message_head_hist(step,veh,sender,:)=Xmsg_eval(1,1:2);
                used_message_head_history(step,veh,sender,:)=Xused_abs(1,1:2);
                neighborPackets{mm} = Xcomm;
            end
            originalTarget = Xdes(end, :);
            for mm = 1:numel(neighborPackets)
                originalTarget = originalTarget + neighborPackets{mm}(end, :);
            end
            originalTarget = originalTarget / (numel(neighborPackets) + 1);
            Pnp = originalTarget(1);
            Vnp = originalTarget(2);
            if veh == 2
                if exact_zheng_reproduction
                    costFun = @(u) SingleNeighborRunningCost(Np, Tim_step, X0, u, vehicleType, ...
                        Q{veh}, Xdes, Rcost(veh), F{veh}, Xa, G{veh}, neighborPackets{1});
                else
                    costFun = @(u) TPLFOriginalRunningCost(Np, Tim_step, X0, u, vehicleType, ...
                        Q{veh}, Xdes, Rcost(veh), F{veh}, Xa, G{veh}, neighborPackets{1});
                end
            else
                if exact_zheng_reproduction
                    costFun = @(u) TwoPredecessorRunningCost(Np, Tim_step, X0, u, ...
                        vehicleType, Q{veh}, Xdes, Rcost(veh), F{veh}, Xa, ...
                        G{veh}, neighborPackets{1}, neighborPackets{2});
                else
                    costFun = @(u) TPLFOriginalLeaderRunningCost(Np, Tim_step, X0, u, ...
                        vehicleType, Q{veh}, Xdes, Rcost(veh), F{veh}, Xa, ...
                        G{veh}, neighborPackets{1}, neighborPackets{2});
                end
            end
        end
        Xend(step, veh) = Pnp;
        Vend(step, veh) = Vnp;
        Tnp = (Ca(veh)*Vnp^2 + Mass(veh)*g*f) / Eta * R(veh);
        nonlinearFun=@(u) TerminalCoordinationConstraints(Np, ...
            Tim_step, X0, u, vehicleType, Pnp, Vnp, Tnp);
        [u, Cost(step, veh), Exitflg(step, veh)] = fmincon(costFun, u0, ...
            [], [], [], [], lb, ub, nonlinearFun, options);
        if isempty(u) || any(~isfinite(u))
            error('OriginalTPLF:InvalidControl', ...
                'Invalid control at step %d, vehicle %d.', step, veh);
        end
        U(step, veh) = u(1);
        [Postion(step, veh), Velocity(step, veh), Torque(step, veh)] = ...
            VehicleDynamics(U(step, veh), Tim_step, Postion(step-1, veh), ...
            Velocity(step-1, veh), Torque(step-1, veh), Mass(veh), R(veh), ...
            g, f, Eta, Ca(veh), Tao(veh));
        [Pa_next(:, veh), Va_next(:, veh), ua_next(:, veh)] = UpdateAssumedTrajectory( ...
            u, Postion(step, veh), Velocity(step, veh), Torque(step, veh), ...
            Np, Tim_step, Mass(veh), R(veh), g, f, Eta, Ca(veh), Tao(veh));
    end
    Pa = Pa_next;
    Va = Va_next;
    ua = ua_next;
    wallClockTimePerControlStep(step) = toc(stepTimer);
    if verbose
        fprintf('Original TPLF step %d/%d, t=%.1f s\n', step, Num_step-1, tNow);
    end
end
[spacing_error, velocity_error] = compute_errors_original(Postion, Velocity, x0, v0, d);
spacingError = spacing_error;
velocityError = velocity_error;
sim_end = Num_step;
N = Num_veh;
T_end = Time_sim;
Ts = Tim_step;
Num_control_steps = Num_step-1;
time = (0:Num_step-1)' * Ts;
Position = Postion;
topology = "TPLF";
method = "Original DMPC";
vehicle_parameters = struct('Mass', Mass, 'R', R, 'Ca', Ca, 'Tao', Tao, ...
    'Torquebound', Torquebound, 'g', g, 'f', f, 'Eta', Eta, 'seed', seed);
attack_cfg = attackCfg;
attack_configuration = scenario;
attack_schedule = make_attack_schedule(scenario, time, attackEdgeHistory, ...
    attackPulseIndexHistory, attackDataScaleHistory, attackPhysicsScaleHistory);
attack_schedule.effective_type_history=attack_effective_type_history;
if isfield(scenario,'packet_loss_policy')
    attack_schedule.packet_loss_policy=scenario.packet_loss_policy;
end
attack_edge_history = attackEdgeHistory;
attack_pulse_index_history = attackPulseIndexHistory;
attack_data_scale_history = attackDataScaleHistory;
attack_physics_scale_history = attackPhysicsScaleHistory;
topology_edges = zeros(0, 2);
for receiver = 2:Num_veh
    topology_edges(end+1, :) = [receiver, receiver-1];

    %#ok<AGROW>
    if receiver >= 3
        topology_edges(end+1, :) = [receiver, receiver-2];

        %#ok<AGROW>
    end
end
source_chain = {'SimulateTPLFOriginal.m (local TPLFOriginalRunningCost / TPLFOriginalLeaderRunningCost)', ...
    'TerminalCoordinationConstraints.m','VehicleDynamics.m','BuildAttackSchedule.m', ...
    'LeaderReference.m','UpdateAssumedTrajectory.m','ApplyOriginalAttack.m'};
if ~exist(outputDir, 'dir')
    mkdir(outputDir);
end
resultPath = fullfile(outputDir, [char(runTag) '.mat']);
save(resultPath, 'Num_veh', 'Tim_step', 'Ts', 'Time_sim', 'T_end', 'time', ...
    'Num_step', 'Num_control_steps', 'Np', 'N', 'Postion', 'Position', 'Pa', 'Va', 'ua', 'Xend', 'Vend', ...
    'Velocity', 'Torque', 'U', 'Cost', 'Exitflg', 'fallback_used', 'd', ...
    'a0', 'x0', 'v0', 'sim_end', 'spacingError', 'velocityError', ...
    'spacing_error', 'velocity_error', 'scenario', 'attack_configuration', ...
    'attack_cfg', 'attack_schedule', 'attackEdgeHistory', ...
    'attackPulseIndexHistory', 'attackDataScaleHistory', ...
    'attackPhysicsScaleHistory', 'attack_edge_history', ...
    'attack_pulse_index_history', 'attack_data_scale_history', ...
    'attack_physics_scale_history', 'attack_effective_type_history', ...
    'packet_received_history', 'held_packet_used_history', 'packet_age_history', ...
    'sender_prediction_head_hist', 'received_message_head_hist', ...
    'used_message_head_history', 'topology', 'topology_edges', 'method', ...
    'vehicle_parameters', 'parameterFile', 'source_chain', ...
    'wallClockTimePerControlStep', 'F', 'G', 'Q', 'Rcost', 'exact_zheng_reproduction');
if log_fresh_prediction_horizon
    save(resultPath,'fresh_prediction_history','held_prediction_history','-append');
end
badExit = sum(Exitflg(2:end, :) <= 0, 'all');
summary = struct('topology', topology, 'method', method, ...
    'result_path', string(resultPath), 'Num_veh', Num_veh, 'Ts', Ts, ...
    'Time_sim', Time_sim, 'Np', Np, 'solver_failure_count', badExit, ...
    'nan_count', sum(~isfinite([Postion(:); Velocity(:); Torque(:); U(:)])), ...
    'inf_count', sum(isinf([Postion(:); Velocity(:); Torque(:); U(:)])));
fprintf('TPLF Original completed: %s; nonpositive Exitflg = %d\n', resultPath, badExit);
end

function [spacing_error, velocity_error] = compute_errors_original(Postion, ...
    Velocity, x0, v0, d)
spacing_error = zeros(size(Postion));
spacing_error(:,1) = x0(:) - Postion(:,1) - d;
for veh = 2:size(Postion,2)
    spacing_error(:,veh) = Postion(:,veh-1) - Postion(:,veh) - d;
end
velocity_error = Velocity - v0(:);
end

function schedule = make_attack_schedule(scenario, time, active, pulseIndex, dataScale, physicsScale)
schedule = struct('edges', scenario.attack_edges, ...
    'attack_type', scenario.attack_type_by_edge, ...
    'start_time', scenario.attack_starts(:), ...
    'end_time', scenario.attack_ends(:), 'time', time, 'active', active, ...
    'pulse_index', pulseIndex, 'data_scale', dataScale, ...
    'physics_scale', physicsScale, 'pulses', scenario.attack_pulses);
end

function validate_main_scenario(scenario, allow_non20, Num_veh, allow_custom_scenario)
if allow_custom_scenario
    edges = scenario.attack_edges;
    assert(size(edges,2)==2 && all(isfinite(edges),'all') && ...
        all(edges==fix(edges),'all') && all(edges(:,1)<=Num_veh) && ...
        all(edges(:,2)>=1) && all(ismember(edges(:,1)-edges(:,2),[1 2])) && ...
        size(unique(edges,'rows'),1)==size(edges,1), ...
        'Original TPLF custom scenario contains an invalid attack edge.');
    assert(numel(scenario.attack_pulses)==size(edges,1), ...
        'Original TPLF custom scenario requires pulse metadata for each edge.');
    return;
end
if string(scenario.attack_type) == "none" && isempty(scenario.attack_edges)
    return;
end
isStaggeredMechanismCase = isfield(scenario,'main_comparison') && ...
    isscalar(scenario.main_comparison) && ~logical(scenario.main_comparison) && ...
    isfield(scenario,'experiment_role') && ...
    string(scenario.experiment_role)=="TPLF-only admission mechanism illustration" && ...
    isfield(scenario,'attack_design') && ...
    string(scenario.attack_design)=="staggered primary-secondary repeated attack";
if isStaggeredMechanismCase
    expected = [3 2;3 1;7 6;7 5;11 10;11 9;15 14;15 13];
    assert(Num_veh==15 && isequal(scenario.attack_edges,expected), ...
        'Original TPLF staggered mechanism case has invalid N/edge identity.');
    assert(numel(scenario.attack_pulses)==8 && ...
        sum(arrayfun(@(p)numel(p.start_time),scenario.attack_pulses))==16, ...
        'Original TPLF staggered mechanism case requires eight edges and sixteen pulses.');
    return;
end
expectedFull = [3 2; 7 6; 11 10; 15 14; 19 18];
if Num_veh==15 || (nargin >= 2 && allow_non20)
    expected = expectedFull(all(expectedFull <= Num_veh, 2), :);
else
    expected = expectedFull;
end
assert(isequal(scenario.attack_edges, expected), ...
    'Original TPLF requires the formal primary attack-edge prefix only.');
assert(numel(scenario.attack_pulses) == size(expected, 1), ...
    'Original TPLF requires two-pulse metadata for every retained edge.');
end

function Cost = TPLFOriginalRunningCost(Np, Tim_step, X0, u, Vehicle_Type, Q, Xdes, ...
    R, F, Xa, G, Xnba)
mass = Vehicle_Type(1);
radius = Vehicle_Type(2);
gravity = Vehicle_Type(3);
rolling = Vehicle_Type(4);
efficiency = Vehicle_Type(5);
drag = Vehicle_Type(6);
lag = Vehicle_Type(7);
Pp = zeros(Np, 1);
Vp = zeros(Np, 1);
Tp = zeros(Np, 1);
[Pp(1), Vp(1), Tp(1)] = VehicleDynamics(u(1), Tim_step, X0(1), X0(2), X0(3), ...
    mass, radius, gravity, rolling, efficiency, drag, lag);
for k = 1:Np-1
    [Pp(k+1), Vp(k+1), Tp(k+1)] = VehicleDynamics(u(k+1), Tim_step, ...
        Pp(k), Vp(k), Tp(k), mass, radius, gravity, rolling, efficiency, drag, lag);
end
Xp = [Pp, Vp];
Udes = radius/efficiency*(drag*Vp.^2 + mass*gravity*rolling);
U0 = radius/efficiency*(drag*X0(2).^2 + mass*gravity*rolling);
Cost = (X0(1:2)-Xdes(1,:))*Q*(X0(1:2)-Xdes(1,:))' + ...
    (u(1)-U0)*R*(u(1)-U0) + (X0(1:2)-Xa(1,:))*F*(X0(1:2)-Xa(1,:))' + ...
    (X0(1:2)-Xnba(1,:))*G*(X0(1:2)-Xnba(1,:))';
for k = 1:Np-1
    Cost = Cost + (Xp(k,:)-Xdes(k+1,:))*Q*(Xp(k,:)-Xdes(k+1,:))' + ...
        (u(k+1)-Udes(k))*R*(u(k+1)-Udes(k)) + ...
        (Xp(k,:)-Xa(k+1,:))*F*(Xp(k,:)-Xa(k+1,:))' + ...
        (Xp(k,:)-Xnba(k+1,:))*G*(Xp(k,:)-Xnba(k+1,:))';
end
end

function Cost = TPLFOriginalLeaderRunningCost(Np, Tim_step, X0, u, Vehicle_Type, Q, ...
    Xdes, R, F, Xa, G, Xnfa, Xnffa)
mass = Vehicle_Type(1);
radius = Vehicle_Type(2);
gravity = Vehicle_Type(3);
rolling = Vehicle_Type(4);
efficiency = Vehicle_Type(5);
drag = Vehicle_Type(6);
lag = Vehicle_Type(7);
Pp = zeros(Np, 1);
Vp = zeros(Np, 1);
Tp = zeros(Np, 1);
[Pp(1), Vp(1), Tp(1)] = VehicleDynamics(u(1), Tim_step, X0(1), X0(2), X0(3), ...
    mass, radius, gravity, rolling, efficiency, drag, lag);
for k = 1:Np-1
    [Pp(k+1), Vp(k+1), Tp(k+1)] = VehicleDynamics(u(k+1), Tim_step, ...
        Pp(k), Vp(k), Tp(k), mass, radius, gravity, rolling, efficiency, drag, lag);
end
Xp = [Pp, Vp];
Udes = radius/efficiency*(drag*Vp.^2 + mass*gravity*rolling);
U0 = radius/efficiency*(drag*X0(2).^2 + mass*gravity*rolling);
Cost = (X0(1:2)-Xdes(1,:))*Q*(X0(1:2)-Xdes(1,:))' + ...
    (u(1)-U0)*R*(u(1)-U0) + (X0(1:2)-Xa(1,:))*F*(X0(1:2)-Xa(1,:))' + ...
    (X0(1:2)-Xnfa(1,:))*G*(X0(1:2)-Xnfa(1,:))' + ...
    (X0(1:2)-Xnffa(1,:))*G*(X0(1:2)-Xnffa(1,:))';
for k = 1:Np-1
    Cost = Cost + (Xp(k,:)-Xdes(k+1,:))*Q*(Xp(k,:)-Xdes(k+1,:))' + ...
        (u(k+1)-Udes(k))*R*(u(k+1)-Udes(k)) + ...
        (Xp(k,:)-Xa(k+1,:))*F*(Xp(k,:)-Xa(k+1,:))' + ...
        (Xp(k,:)-Xnfa(k+1,:))*G*(Xp(k,:)-Xnfa(k+1,:))' + ...
        (Xp(k,:)-Xnffa(k+1,:))*G*(Xp(k,:)-Xnffa(k+1,:))';
end
end
