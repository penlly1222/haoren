function projectRoot = SetupPaths()

% Register the folders required for the 15-vehicle paper experiments.
% Offline result audit scripts are intentionally omitted.
projectRoot = fileparts(mfilename('fullpath'));
addpath(projectRoot,'-begin');
folders = {'Simulation','Algorithm','Comparison','Attack','Figures','Parameters'};
for k = 1:numel(folders)
    sourceDir = fullfile(projectRoot,folders{k});
    assert(isfolder(sourceDir), 'Missing source directory: %s', sourceDir);
    addpath(sourceDir,'-begin');
end
fprintf('DPF-ZT-DMPC source paths initialized: %s\n',projectRoot);
end
