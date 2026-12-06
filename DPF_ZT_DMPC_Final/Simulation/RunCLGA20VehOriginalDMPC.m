function out = RunCLGA20VehOriginalDMPC(outputRunId, skipExisting)
% Run or verify the two original-controller baselines for compact Fig. 1.
if nargin < 1 || isempty(outputRunId), outputRunId = 'paper_5fig_compact_20261205'; end
if nargin < 2, skipExisting = true; end
validateattributes(skipExisting, {'logical'}, {'scalar'});
assert(~isempty(regexp(char(outputRunId), '^paper_5fig_compact_(?!plan_)[a-z0-9_]+$', 'once')), ...
    'Use a compact paper output run ID.');
project = fileparts(fileparts(mfilename('fullpath')));
root = fullfile(project, 'results_clga_v25');
formal = fullfile(root, 'paper_unified_20261202_platoon20');
paramFile = fullfile(formal, 'PlatoonParameter_20veh_T18_Constructed.mat');
P = load(paramFile);
topologies = ["TPF"; "TPLF"];
refs = strings(2,1);
files = strings(2,1);
outDir = fullfile(root, char(outputRunId), 'original_dmpc_n20');
fields = {'Num_veh','Num_step','Ts','Np','d','time','x0','v0','Position','Velocity','Torque', ...
    'vehicle_parameters','attack_configuration','attack_effective_type_history','attack_edge_history', ...
    'attack_pulse_index_history','attack_data_scale_history','attack_physics_scale_history'};
for n = 1:2
    refs(n) = fullfile(formal, 'N20_' + topologies(n) + '_SlowDrift_Combined.mat');
    files(n) = fullfile(outDir, 'N20_' + topologies(n) + '_SlowDrift_OriginalDMPC.mat');
    R(n) = load(refs(n), fields{:}); %#ok<AGROW>
    assert(P.Num_veh==20 && R(n).Num_veh==20 && P.Num_step==181 && R(n).Num_step==181 && ...
        P.Tim_step==0.1 && R(n).Ts==P.Tim_step && P.Time_sim==18 && R(n).d==20 && R(n).Np==20 && ...
        parameter_difference(P,R(n).vehicle_parameters)==0, ...
        'The constructed parameter file differs from the archived 20-vehicle run.');
end
scenario = R(1).attack_configuration;
assert(isequaln(scenario, R(2).attack_configuration) && ...
    isequal(scenario.attack_edges,[6 4; 10 9; 14 12; 18 17]) && scenario.half_open_attack_intervals, ...
    'The two archived scenarios must share the specified four-edge half-open schedule.');

if ~isfolder(outDir), mkdir(outDir); end
simulated = false(2,1);
if ~skipExisting || ~isfile(files(1))
    SimulateTPF(scenario, outDir, 'N20_TPF_SlowDrift_OriginalDMPC', false, ...
        'original', false, paramFile, [], struct('allow_non20', true));
    simulated(1) = true;
end
if ~skipExisting || ~isfile(files(2))
    SimulateTPLFOriginal(scenario, outDir, 'N20_TPLF_SlowDrift_OriginalDMPC', false, ...
        paramFile, struct('allow_non20', true, 'allow_custom_scenario', true));
    simulated(2) = true;
end

for n = 1:2
    rows(n) = audit_original(files(n), R(n), scenario, topologies(n)); %#ok<AGROW>
end
audit = struct2table(rows);
auditPath = fullfile(outDir, 'OriginalDMPC_N20_Audit.csv');
writetable(audit, auditPath);
disp(audit(:, {'Topology','MaxAbsEd','MaxAbsEv','Ed_RMS','Ev_RMS','Ed_RMS_Attacked', ...
    'Ed_RMS_Healthy','Ev_Local_RMS','DeltaU_RMS','J_fix20_x1e3','MinSpacing_m','SolverFailCnt','Passed'}));
assert(all(audit.Passed), 'Original DMPC audit failed. See %s.', auditPath);
out = struct('outDir', outDir, 'files', files, 'referenceFiles', refs, 'parameterFile', paramFile, ...
    'audit', audit, 'auditPath', auditPath, 'simulated', simulated);
end

function row = audit_original(path,R,scenario,topology)
S = load(path);
t = S.time(:);
assert(numel(t)==181 && isequal(size(S.Position),[181 20]) && size(S.Exitflg,1)==181, ...
    'Unexpected sample dimensions in %s.', path);
paramDiff = parameter_difference(S.vehicle_parameters,R.vehicle_parameters);
sameInitial = isequal(S.Position(1,:),R.Position(1,:), S.Postion(1,:)) && ...
    isequal(S.Velocity(1,:),R.Velocity(1,:)) && isequal(S.Torque(1,:),R.Torque(1,:));
sameLeader = isequal(S.x0,R.x0) && isequal(S.v0,R.v0) && isequal(t,R.time(:));
scheduleMatch = isequal(S.attack_configuration.attack_edges,scenario.attack_edges) && ...
    isequal(S.attack_configuration.attack_pulses,scenario.attack_pulses) && ...
    S.attack_configuration.half_open_attack_intervals && ...
    isequal(S.attack_effective_type_history,R.attack_effective_type_history) && ...
    isequal(S.attack_edge_history,R.attack_edge_history) && ...
    isequal(S.attack_pulse_index_history,R.attack_pulse_index_history) && ...
    isequal(S.attack_data_scale_history,R.attack_data_scale_history) && ...
    isequal(S.attack_physics_scale_history,R.attack_physics_scale_history);

core = {t,S.x0,S.v0,S.Position,S.Velocity,S.Torque,S.U,S.Cost(2:end,:),S.Exitflg(2:end,:), ...
    S.spacing_error,S.velocity_error};
nanCount = sum(cellfun(@(x) nnz(isnan(x)), core));
infCount = sum(cellfun(@(x) nnz(isinf(x)), core));
sampleCount = zeros(4,1);
biasError = zeros(4,1);
packetFailures = 0;
for e = 1:4
    receiver = scenario.attack_edges(e,1);
    sender = scenario.attack_edges(e,2);
    pulse = scenario.attack_pulses(e);
    for p = 1:numel(pulse.start_time)
        active = t>=pulse.start_time(p) & t<pulse.end_time(p);
        sampleCount(e) = sampleCount(e) + nnz(active);
        scheduleMatch = scheduleMatch && isequal(active, S.attack_pulse_index_history(:,e)==p);
        if pulse.attack_type(p)=="packet_loss"
            packetFailures = packetFailures + nnz(S.packet_received_history(active,receiver,sender)~=0 | ...
                ~S.held_packet_used_history(active,receiver,sender));
        else
            if pulse.attack_type(p)=="slow_drift"
                expected = (t(active)-pulse.start_time(p)+S.Ts)*[0.35 0.25];
            else
                expected = repmat([5 3],nnz(active),1);
            end
            observed = reshape(S.received_message_head_hist(active,receiver,sender,:),[],2) - ...
                reshape(S.sender_prediction_head_hist(active,receiver,sender,:),[],2);
            difference = max(abs(observed-expected),[],'all','includenan');
            biasError(e) = max(biasError(e),difference,'includenan');
        end
    end
end

M = SummarizeCLGAExperimentMetrics(path,'Original DMPC',NaN);
originalMethod = "Original DMPC";
if topology=="TPF", originalMethod = "ORIGINAL TPF DMPC"; end
passed = string(S.method)==originalMethod && string(S.topology)==topology && ...
    S.Num_veh==20 && S.Num_step==181 && S.Ts==R.Ts && S.Np==R.Np && S.d==R.d && ...
    paramDiff==0 && sameInitial && sameLeader && scheduleMatch && nanCount==0 && infCount==0 && ...
    all(sampleCount==[55;25;55;35]) && all(biasError<1e-12) && packetFailures==0 && M.AttackedVehCount==4;
row = struct('Topology',topology,'Num_veh',S.Num_veh,'Num_step',S.Num_step, ...
    'ParameterMaxAbsDiff',paramDiff,'InitialStateMatch',sameInitial,'LeaderAndTimeMatch',sameLeader, ...
    'AttackHistoryMatch',scheduleMatch,'NaNCount',nanCount,'InfCount',infCount, ...
    'Slow64Samples',sampleCount(1),'Slow64MaxAbsDiff',biasError(1), ...
    'Slow1412Samples',sampleCount(3),'Slow1412MaxAbsDiff',biasError(3), ...
    'PacketLossSamples',sampleCount(2),'PacketLossFailures',packetFailures, ...
    'Mixed1817Samples',sampleCount(4),'Mixed1817MaxAbsDiff',biasError(4), ...
    'MaxAbsEd',M.Ed_Peak,'MaxAbsEv',M.Ev_Peak,'Ed_RMS',M.Ed_RMS,'Ev_RMS',M.Ev_RMS, ...
    'Ed_RMS_Attacked',M.Ed_RMS_AttackedVeh, ...
    'Ed_RMS_Healthy',M.Ed_RMS_HealthyVeh,'Ev_Local_RMS',M.Ev_Local_RMS, ...
    'DeltaU_RMS',M.DeltaU_RMS,'J_fix20_x1e3',1e3*M.CommonTaskLoss_Fix20, ...
    'MinSpacing_m',M.MinSpacing_m,'SolverFailCnt',nnz(S.Exitflg(2:end,:)<=0), ...
    'Collision',M.Collision,'Passed',passed);
end

function maxDiff = parameter_difference(actual,reference)
maxDiff = 0;
for name = string(fieldnames(reference)).'
    expected = reference.(name);
    observed = actual.(name);
    assert(isequal(size(expected),size(observed)) || ...
        (isvector(expected) && isvector(observed) && numel(expected)==numel(observed)), ...
        'Parameter shape differs for %s.',name);
    maxDiff = max([maxDiff; abs(double(expected(:))-double(observed(:)))],[],'includenan');
end
end
