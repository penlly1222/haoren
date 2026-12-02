function schedule = BuildAttackSchedule(time,scenario)

% Per-edge attack scheduler for refined 20-vehicle experiments.
% Legacy scenarios use one hard window per edge. The Figure 2 intermittent
% case additionally supplies scenario.attack_pulses, with mixed
% sub-events per edge and pulse-specific data/physics weights.
schedule = struct('active',false(0,1),'edge_type',strings(0,1), ...
    'edges',zeros(0,2),'starts',zeros(0,1),'ends',zeros(0,1), ...
    'pulse_index',zeros(0,1),'data_scale',zeros(0,1), ...
    'physics_scale',zeros(0,1),'pulse_type',strings(0,1), ...
    'effective_type',strings(0,1), ...
    'stage_index',zeros(0,1));
if nargin < 2 || isempty(scenario) || ~isfield(scenario,'attack_edges') || isempty(scenario.attack_edges)
    return
end
edges = scenario.attack_edges;
starts = scenario.attack_starts(:);
ends = scenario.attack_ends(:);
assert(size(edges,2)==2 && size(edges,1)==numel(starts) && numel(starts)==numel(ends), ...
    'Attack edge/time dimensions must match.');
num_edges=size(edges,1);
schedule.edges = edges;
schedule.starts = starts;
schedule.ends = ends;
schedule.active = false(num_edges,1);
schedule.pulse_index = zeros(num_edges,1);
schedule.data_scale = ones(num_edges,1);
schedule.physics_scale = ones(num_edges,1);
schedule.pulse_type = repmat("none",num_edges,1);
schedule.effective_type = repmat("none",num_edges,1);
schedule.stage_index = zeros(num_edges,1);
schedule.edge_type = repmat(string(scenario.attack_type),num_edges,1);
if isfield(scenario,'attack_type_by_edge') && ~isempty(scenario.attack_type_by_edge)
    types = string(scenario.attack_type_by_edge);
    if isscalar(types)
        types = repmat(types,numel(starts),1);
    else
        types = types(:);
    end
    schedule.edge_type = types;
end
if isfield(scenario,'attack_pulses') && ~isempty(scenario.attack_pulses)
    pulses=scenario.attack_pulses;
    assert(numel(pulses)==num_edges, ...
        'attack_pulses must contain one pulse list for each attack edge.');
    for ee=1:num_edges
        p=pulses(ee);
        ps=p.start_time(:);
        pe=p.end_time(:);
        assert(numel(ps)==numel(pe) && ~isempty(ps), ...
            'Each attack edge must have at least one pulse interval.');
        assert(all(pe>ps) && all(diff(ps)>=0) && all(ps(2:end)>=pe(1:end-1)), ...
            'Pulse intervals must be ordered, non-overlapping, and positive.');
        if isfield(scenario,'half_open_attack_intervals') && scenario.half_open_attack_intervals
            active_pulse=(time>=ps) & (time<pe);
        else
            active_pulse=(time>=ps) & (time<=pe);
        end
        kk=find(active_pulse,1,'last');
        if ~isempty(kk)
            schedule.active(ee)=true;
            schedule.pulse_index(ee)=kk;
            if isfield(p,'data_scale')
                schedule.data_scale(ee)=p.data_scale(kk);
            end
            if isfield(p,'physics_scale')
                schedule.physics_scale(ee)=p.physics_scale(kk);
            end
            if isfield(p,'attack_type')
                effectiveType=string(p.attack_type(kk));
            else
                effectiveType=schedule.edge_type(ee);
            end
            schedule.pulse_type(ee)=effectiveType;
            schedule.effective_type(ee)=effectiveType;
            if isfield(p,'stage_fraction') && isfield(p,'stage_scale')
                fraction=p.stage_fraction(kk);
                stage_cut=ps(kk)+fraction*(pe(kk)-ps(kk));
                stage_idx=1+double(time>=stage_cut);
                stage_idx=min(max(stage_idx,1),2);
                scale_pair=p.stage_scale(kk,:);
                schedule.data_scale(ee)=schedule.data_scale(ee)*scale_pair(stage_idx);
                schedule.physics_scale(ee)=schedule.physics_scale(ee)*scale_pair(stage_idx);
                schedule.stage_index(ee)=stage_idx;
            end
        end
    end
else
    schedule.active = time >= starts & time <= ends;
    schedule.effective_type(schedule.active) = schedule.edge_type(schedule.active);
end
schedule.active = schedule.active & schedule.effective_type ~= "none";
end
