function RunAll()

% Generate the seven MAT data sources and all nine publication figures.
% Run in a fresh extracted project without preexisting formal result MATs.
projectRoot = fileparts(mfilename('fullpath'));
addpath(projectRoot,'-begin');
SetupPaths();

% Refuse an incomplete rerun before any formal result can be overwritten.
resultRoot = fullfile(projectRoot,'results_main_comparison_15veh_tpf_tplf_directevidence');
formalFiles = {
    'TPF/NoAttack/TPF_Original_NoAttack.mat'
    'TPF/NoAttack/TPF_Proposed_NoAttack.mat'
    'TPLF/NoAttack/TPLF_Original_NoAttack.mat'
    'TPLF/NoAttack/TPLF_Proposed_NoAttack.mat'
    'TPF/Attack/TPF_Original_Attack.mat'
    'TPF/Attack/TPF_Proposed_Attack.mat'
    'TPLF/Attack/TPLF_Original_Attack.mat'
    'TPLF/Attack/TPLF_Proposed_Attack.mat'
    'Mechanism_TPLF_StaggeredDualEdge/TPLF_Proposed_StaggeredDualEdgeAttack.mat'
    'LiteratureComparison_Zhang15/TPF_Zhang_Attack.mat'
    'LiteratureComparison_Zhang15/TPLF_Zhang_Attack_Formal4Edge.mat'};
for k = 1:numel(formalFiles)
    assert(~isfile(fullfile(resultRoot,formalFiles{k})), ...
        'RunAll:ExistingFormalResult','Use a clean result directory; existing MAT: %s',formalFiles{k});
end

% Four Attacked MATs from the primary Original/Proposed TPF/TPLF comparison;
% four NoAttack MATs are additionally produced by the original formal entry.
RunTPFTPLF15VehMainComparison(true);

% Fifth plotted MAT: TPLF Proposed staggered-dual-edge attack.
RunTPLF15VehStaggeredAttack();

% Sixth and seventh plotted MATs: Zhang Comparison for TPF and TPLF.
scenario = LoadTPFTPLF15VehMainComparisonScenario();
parameterFile = fullfile(projectRoot,'Parameters','PlatoonParameter_15veh_T18.mat');
literatureDir = fullfile(resultRoot,'LiteratureComparison_Zhang15');
SimulateZhang("TPF",scenario,literatureDir,'TPF_Zhang_Attack',false,parameterFile);
RunTPLFZhang15VehFormalAttack();

% Recreate the nine final paper plots from those seven attacked MAT files.
PlotFigures("all");
end
