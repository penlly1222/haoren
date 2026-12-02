function sources = FigureData()

% Authoritative read-only MAT mapping for the seven final-figure results.
% TPLF Original refers to the formal main comparison; terminal mechanism plots
% use the Proposed staggered-dual-edge result exclusively.
expDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(expDir);
sources.result_root = fullfile(projectRoot, ...
    'results_main_comparison_15veh_tpf_tplf_directevidence');
sources.figure_dir = fullfile(sources.result_root,'Figures_Formal_15veh');
sources.mechanism_dir = fullfile(sources.result_root, ...
    'Mechanism_TPLF_StaggeredDualEdge');
sources.tpf_original = fullfile(sources.result_root,'TPF','Attack', ...
    'TPF_Original_Attack.mat');
sources.tpf_proposed = fullfile(sources.result_root,'TPF','Attack', ...
    'TPF_Proposed_Attack.mat');
sources.tplf_original = fullfile(sources.result_root,'TPLF','Attack', ...
    'TPLF_Original_Attack.mat');
sources.tplf_proposed = fullfile(sources.mechanism_dir, ...
    'TPLF_Proposed_StaggeredDualEdgeAttack.mat');
sources.tplf_admission = sources.tplf_proposed;
sources.tplf_terminal = sources.tplf_proposed;
fileFields = {'tpf_original','tpf_proposed','tplf_original', ...
    'tplf_proposed','tplf_admission','tplf_terminal'};
for k = 1:numel(fileFields)
    name = fileFields{k};
    assert(isfile(sources.(name)),'Missing synchronized figure MAT: %s',sources.(name));
end
assert(strcmp(sources.tplf_proposed,sources.tplf_admission) && ...
    strcmp(sources.tplf_proposed,sources.tplf_terminal), ...
    'TPLF Proposed state/admission/terminal source paths differ.');
end
