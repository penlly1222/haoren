function report = RunTPLF15VehStaggeredAttack()

% Run exactly one isolated TPLF Proposed mechanism-illustration case.
% The frozen MainComparison results and scenarios are never written here.
expDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(expDir);
resultRoot = fullfile(projectRoot, ...
    'results_main_comparison_15veh_tpf_tplf_directevidence');
outputDir = fullfile(resultRoot,'Mechanism_TPLF_StaggeredDualEdge');

% Optional offline audit directory and script removed from this delivery.
runTag = 'TPLF_Proposed_StaggeredDualEdgeAttack';
resultPath = fullfile(outputDir,[runTag '.mat']);
parameterFile = fullfile(projectRoot,'Parameters','PlatoonParameter_15veh_T18.mat');
if isfile(resultPath)
    error('StaggeredTPLF:RefuseOverwrite', ...
        'Mechanism result already exists and will not be overwritten: %s',resultPath);
end
if ~exist(outputDir,'dir')
    mkdir(outputDir);
end
scenario = LoadTPLF15VehStaggeredScenario();
override = struct('enable_terminal_specific_admission',true, ...
    'terminal_admission_mode','direct_evidence','allow_non20',true);
[summary,resultPath] = SimulateTPLFProposed( ...
    scenario,outputDir,runTag,false,true,parameterFile,[],override);
Annotate15VehResult(resultPath,"TPLF","Proposed DPF-ZT-DMPC",true,parameterFile);

% Override the generic MainComparison annotation for this new MAT
% only, so it cannot be mistaken for a formal MainComparison case.
experiment_role = "TPLF-only admission mechanism illustration";
main_comparison = false;
attack_design = "staggered primary-secondary repeated attack";
formal_experiment_id = "Mechanism_TPLF_15veh_StaggeredDualEdgeAttack";
formal_topology_pair = "TPLF only";
formal_source_manifest = string(scenario.formal_parent_manifest) + ...
    " (primary-pulse source only; auxiliary scenario)";
formal_source_lineage = ...
    "Frozen TPLF Proposed N=15 wrapper; auxiliary staggered attack scenario";
save(resultPath,'experiment_role','main_comparison','attack_design', ...
    'formal_experiment_id','formal_topology_pair','formal_source_manifest', ...
    'formal_source_lineage','-append');
audit = [];

% Optional postprocessing audit omitted.
figurePath = PlotAdmission("tplf", ...
    resultPath,outputDir);
report = struct('experiment_role',experiment_role, ...
    'main_comparison',main_comparison,'result_path',string(resultPath), ...
    'audit',audit,'figure_path',string(figurePath),'runner_summary',summary);
fprintf('TPLF staggered dual-edge mechanism case completed.\nMAT: %s\nFIG: %s\n', ...
    resultPath,figurePath);
end
