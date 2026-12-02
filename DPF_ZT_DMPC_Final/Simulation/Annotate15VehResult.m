function Annotate15VehResult(resultPath, topology, methodLabel, isProposed, parameterFile)

% Add N=15 provenance/lineage metadata without changing trajectories.
% This helper only appends metadata and explicitly separates formal
% experiment configuration from terminal-admission applicability.
if ~isfile(resultPath)
    error('MainComparison15:MissingResult', 'Cannot annotate missing MAT: %s', resultPath);
end
topology = string(topology);
methodLabel = string(methodLabel);
isProposed = logical(isProposed);
parameterFile = string(parameterFile);
formalMode = "direct_evidence";
if isProposed
    terminalMode = "direct_evidence";
    terminalApplicable = true;
else
    terminalMode = "N/A";
    terminalApplicable = false;
end
N = 15;
Num_veh = 15;
leader_index = 0;
controlled_vehicle_indices = 1:15;
formal_topology_pair = ["TPF", "TPLF"];
formal_experiment_id = "MainComparison_15veh_TPF_TPLF_DirectEvidence";
formal_terminal_admission_mode = formalMode;
terminal_admission_mode = terminalMode;
terminal_admission_applicable = terminalApplicable;
formal_parameter_file = parameterFile;
parameter_file = char(parameterFile);
time = (0:180)' * 0.1;
formal_parameter_scope = "V1:V15 from frozen PlatoonParameter_15veh_T18.mat";
formal_method_document = string(fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
    'trust_dmpc_method_updated.md'));
formal_vehicle_semantics = "V0 external leader/reference; V1:V15 controlled vehicles";
formal_source_manifest = "MainComparison_Manifest_20veh.mat; exact N=15 prefix";
formal_source_lineage = methodLabel + "; Zheng-aligned " + topology + " backbone";
if isProposed
    if topology == "TPF"
        simulationSource = 'SimulateTPF.m';
    else
        simulationSource = 'SimulateTPLFProposed.m';
    end
    source_chain = {'RunTPFTPLF15VehMainComparison.m',simulationSource, ...
        'TrajectoryRisk.m','TrustParameters.m','TrustAdmission.m', ...
        'SafeTrajectory.m','AlignPreviousPacket.m', ...
        char(topology+"DPFZTRunningCost.m"), ...
        'SolveValidatedDMPC.m','SelectExecutedControl.m', ...
        'BuildTerminalProjectionContext.m','ApplyAttack.m','BuildAttackSchedule.m', ...
        'LeaderReference.m','UpdateAssumedTrajectory.m','VehicleDynamics.m','TerminalCoordinationConstraints.m'};
elseif topology == "TPF"
    source_chain = {'RunTPFTPLF15VehMainComparison.m','SimulateTPF.m', ...
        'TwoPredecessorRunningCost.m','SingleNeighborRunningCost.m','ApplyOriginalAttack.m', ...
        'LeaderReference.m','UpdateAssumedTrajectory.m', ...
        'TerminalCoordinationConstraints.m','VehicleDynamics.m','BuildAttackSchedule.m'};
else
    source_chain = {'RunTPFTPLF15VehMainComparison.m', ...
        'SimulateTPLFOriginal.m (local TPLFOriginalRunningCost / TPLFOriginalLeaderRunningCost)', ...
        'ApplyOriginalAttack.m','LeaderReference.m','UpdateAssumedTrajectory.m', ...
        'TerminalCoordinationConstraints.m','VehicleDynamics.m','BuildAttackSchedule.m'};
end
caller = dbstack;
if numel(caller)>1
    source_chain{1} = [caller(2).name '.m'];
end
save(resultPath, 'N', 'Num_veh', 'leader_index', ...
    'controlled_vehicle_indices', 'formal_topology_pair', ...
    'formal_experiment_id', 'formal_terminal_admission_mode', ...
    'terminal_admission_mode', 'terminal_admission_applicable', ...
    'formal_parameter_file', 'formal_parameter_scope', 'parameter_file', 'time', ...
    'formal_method_document', 'formal_vehicle_semantics', ...
    'formal_source_manifest', 'formal_source_lineage', 'source_chain', '-append');
end
