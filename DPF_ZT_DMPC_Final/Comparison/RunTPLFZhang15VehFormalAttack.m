function [summary,resultPath,audit] = RunTPLFZhang15VehFormalAttack(verbose)

% Run only the Zhang TPLF comparison method under the frozen formal 4-edge scenario.
if nargin < 1
    verbose = true;
end
expDir = fileparts(mfilename('fullpath'));
resultRoot = fullfile(fileparts(expDir), ...
    'results_main_comparison_15veh_tpf_tplf_directevidence');
literatureDir = fullfile(resultRoot,'LiteratureComparison_Zhang15');
formalDPFPath = fullfile(resultRoot,'TPLF','Attack', ...
    'TPLF_Proposed_Attack.mat');
assert(isfile(formalDPFPath),'Missing formal TPLF DPF-ZT result: %s',formalDPFPath);
formalDPF = load(formalDPFPath,'scenario');
scenario = LoadTPFTPLF15VehMainComparisonScenario();
assertSameScenario(scenario,formalDPF.scenario);
scenario.case_name = "TPLF_Zhang_Attack_Formal4Edge";
scenario.experiment_role = "formal Zhang literature comparison";
scenario.main_comparison = true;
scenario.attack_design = "formal four-primary-edge repeated attack";
[summary,resultPath] = SimulateZhang( ...
    "TPLF",scenario,literatureDir,'TPLF_Zhang_Attack_Formal4Edge',verbose, ...
    fullfile(fileparts(expDir),'Parameters','PlatoonParameter_15veh_T18.mat'));
audit = [];

% Optional fairness audit omitted; simulation outputs preserved.
end

function assertSameScenario(A,B)
assert(isequal(A.attack_edges,B.attack_edges), ...
    'Formal attack edges differ from TPLF_Proposed_Attack.mat.');
assert(isequal(string(A.attack_type_by_edge),string(B.attack_type_by_edge)), ...
    'Formal per-edge attack types differ.');
assert(isequaln(A.attack_pulses,B.attack_pulses), ...
    'Formal attack pulse definitions differ.');
end
