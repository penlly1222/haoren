function scenario = LoadTPFTPLF15VehMainComparisonScenario()

% Load the exact N=15 prefix of the frozen formal repeated-attack scenario.
% The N=20 manifest is the only source of pulse timing and attack type.
expDir = fileparts(mfilename('fullpath'));
rootDir = fileparts(expDir);
manifestFile = fullfile(rootDir, 'Parameters', ...
    'MainComparison_Manifest_20veh.mat');
if ~isfile(manifestFile)
    error('MainComparison15:MissingManifest', ...
        'Frozen N=20 formal manifest was not found: %s', manifestFile);
end
data = load(manifestFile, 'scenario');
if ~isfield(data, 'scenario')
    error('MainComparison15:MissingScenario', ...
        'Formal manifest does not contain scenario: %s', manifestFile);
end
scenario = data.scenario;
expectedKeep = all(double(scenario.attack_edges) <= 15, 2);
if ~any(expectedKeep)
    error('MainComparison15:NoPrefixEdges', ...
        'The formal scenario contains no attack edge supported by N=15.');
end
scenario.attack_edges = double(scenario.attack_edges(expectedKeep, :));
scenario.attack_starts = double(scenario.attack_starts(expectedKeep));
scenario.attack_ends = double(scenario.attack_ends(expectedKeep));
scenario.attack_type_by_edge = string(scenario.attack_type_by_edge(expectedKeep));
scenario.attack_pulses = scenario.attack_pulses(expectedKeep);
scenario.case_name = "MainComparison_15veh_Repeated";
scenario.formal_parent_manifest = string(manifestFile);
scenario.formal_prefix_rule = "retain edges with receiver and sender <= 15";
if numel(scenario.attack_pulses) ~= size(scenario.attack_edges, 1)
    error('MainComparison15:PulseEdgeMismatch', ...
        'Prefix attack_pulses count does not match prefix edge count.');
end
for ee = 1:size(scenario.attack_edges, 1)
    p = scenario.attack_pulses(ee);
    if ~isfield(p, 'start_time') || ~isfield(p, 'end_time') || ...
            numel(p.start_time) ~= 2 || numel(p.end_time) ~= 2
        error('MainComparison15:InvalidPulseList', ...
            'Each retained edge must contain two formal attack pulses.');
    end
end
fprintf('N=15 scenario loaded as an exact prefix of the frozen formal manifest:\n  %s\n', manifestFile);
fprintf('retained directed edges = %s\n', mat2str(scenario.attack_edges));
for ee = 1:size(scenario.attack_edges, 1)
    p = scenario.attack_pulses(ee);
    fprintf('  %d<-%d: [%g,%g] and [%g,%g] s; type=%s\n', ...
        scenario.attack_edges(ee, 1), scenario.attack_edges(ee, 2), ...
        p.start_time(1), p.end_time(1), p.start_time(2), p.end_time(2), ...
        string(scenario.attack_type_by_edge(ee)));
end
end
