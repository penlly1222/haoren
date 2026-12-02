function scenario = LoadTPLF15VehStaggeredScenario()

% Build the isolated TPLF-only staggered primary/secondary attack scenario.
% Primary pulses and all attack settings are inherited from the frozen N=15
% MainComparison scenario. Secondary pulses only change edge identity and
% shift both time endpoints by exactly 1.5 s.
base = LoadTPFTPLF15VehMainComparisonScenario();
primaryEdges = [3 2; 7 6; 11 10; 15 14];

% [receiver sender]
secondaryEdges = [3 1; 7 5; 11 9; 15 13];
expectedPrimary = {
[2.8 3.7; 7.0 7.8]
[3.5 4.4; 8.6 9.5]
[3.0 3.9; 8.0 9.0]
[4.0 4.9; 7.2 8.1]
};
expectedSecondary = {
[4.3 5.2; 8.5 9.3]
[5.0 5.9; 10.1 11.0]
[4.5 5.4; 9.5 10.5]
[5.5 6.4; 8.7 9.6]
};
timeShift = 1.5;
tol = 1e-10;
assert(isequal(base.attack_edges,primaryEdges), ...
    'StaggeredTPLF:PrimaryIdentity', ...
    'Frozen N=15 primary attack-edge identity has changed.');
assert(isfield(base,'half_open_attack_intervals') && ...
    logical(base.half_open_attack_intervals), ...
    'StaggeredTPLF:IntervalSemantics', ...
    'Frozen scenario must use half-open [start,end) intervals.');
attackEdges = zeros(8,2);
attackPulses = repmat(base.attack_pulses(1),8,1);
attackTypes = strings(8,1);
attackStarts = zeros(8,1);
attackEnds = zeros(8,1);
for row = 1:4
    baseIndex = find(all(base.attack_edges==primaryEdges(row,:),2),1);
    assert(~isempty(baseIndex),'StaggeredTPLF:MissingPrimary', ...
        'Frozen scenario lacks primary edge %d<-%d.', ...
        primaryEdges(row,1),primaryEdges(row,2));
    primaryPulse = base.attack_pulses(baseIndex);
    primaryIntervals = [primaryPulse.start_time(:) primaryPulse.end_time(:)];
    assert(isequal(size(primaryIntervals),[2 2]) && ...
        max(abs(primaryIntervals(:)-expectedPrimary{row}(:)))<tol, ...
        'StaggeredTPLF:PrimaryTiming', ...
        'Frozen primary timing mismatch for edge %d<-%d.', ...
        primaryEdges(row,1),primaryEdges(row,2));
    secondaryPulse = primaryPulse;
    secondaryPulse.start_time = primaryPulse.start_time + timeShift;
    secondaryPulse.end_time = primaryPulse.end_time + timeShift;
    secondaryIntervals = [secondaryPulse.start_time(:) secondaryPulse.end_time(:)];
    assert(max(abs(secondaryIntervals(:)-expectedSecondary{row}(:)))<tol, ...
        'StaggeredTPLF:SecondaryTiming', ...
        'Shifted secondary timing mismatch for edge %d<-%d.', ...
        secondaryEdges(row,1),secondaryEdges(row,2));
    assert(max(abs((secondaryIntervals-primaryIntervals)-timeShift),[],'all')<tol, ...
        'StaggeredTPLF:ShiftMismatch', ...
        'Secondary pulses are not shifted by exactly 1.5 s.');
    assert(max(abs(diff(primaryIntervals,1,2)-diff(secondaryIntervals,1,2)))<tol, ...
        'StaggeredTPLF:DurationMismatch', ...
        'Primary/secondary pulse durations differ for receiver V%d.', ...
        primaryEdges(row,1));
    assertPulseConfigurationEqual(primaryPulse,secondaryPulse);

    % Check corresponding pulses and every cross-pulse pair for overlap.
    assert(all(primaryIntervals(:,2)<=secondaryIntervals(:,1)+tol), ...
        'StaggeredTPLF:CorrespondingPulseOverlap', ...
        'Primary/secondary corresponding pulses overlap for receiver V%d.', ...
        primaryEdges(row,1));
    for pp = 1:2
        for ss = 1:2
            overlaps = max(primaryIntervals(pp,1),secondaryIntervals(ss,1)) < ...
                min(primaryIntervals(pp,2),secondaryIntervals(ss,2))-tol;
            assert(~overlaps,'StaggeredTPLF:AnyPulseOverlap', ...
                'Primary/secondary pulses overlap for receiver V%d.', ...
                primaryEdges(row,1));
        end
    end
    primarySlot = 2*row-1;
    secondarySlot = 2*row;
    attackEdges(primarySlot,:) = primaryEdges(row,:);
    attackEdges(secondarySlot,:) = secondaryEdges(row,:);
    attackPulses(primarySlot) = primaryPulse;
    attackPulses(secondarySlot) = secondaryPulse;
    attackTypes(primarySlot) = string(base.attack_type_by_edge(baseIndex));
    attackTypes(secondarySlot) = string(base.attack_type_by_edge(baseIndex));
    attackStarts(primarySlot) = primaryIntervals(1,1);
    attackStarts(secondarySlot) = secondaryIntervals(1,1);
    attackEnds(primarySlot) = primaryIntervals(end,2);
    attackEnds(secondarySlot) = secondaryIntervals(end,2);
end
scenario = base;
scenario.attack_edges = attackEdges;
scenario.attack_pulses = attackPulses;
scenario.attack_type_by_edge = attackTypes;
scenario.attack_starts = attackStarts;
scenario.attack_ends = attackEnds;
scenario.case_name = "TPLF_15veh_StaggeredDualEdgeAttack";
scenario.experiment_role = "TPLF-only admission mechanism illustration";
scenario.main_comparison = false;
scenario.attack_design = "staggered primary-secondary repeated attack";
scenario.secondary_time_shift = timeShift;
scenario.base_scenario_case = string(base.case_name);
scenario.formal_prefix_rule = ...
    "primary pulses inherited from frozen N=15 scenario; secondary pulses shifted by 1.5 s";
fprintf('Loaded isolated TPLF staggered dual-edge scenario: 8 edges, 16 pulses.\n');
end

function assertPulseConfigurationEqual(primaryPulse,secondaryPulse)
fields = fieldnames(primaryPulse);
for k = 1:numel(fields)
    name = fields{k};
    if any(strcmp(name,{'start_time','end_time'}))
        continue;
    end
    assert(isequaln(primaryPulse.(name),secondaryPulse.(name)), ...
        'StaggeredTPLF:AttackConfigurationMismatch', ...
        'Secondary pulse field %s differs from its primary pulse.',name);
end
end
