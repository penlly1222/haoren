function varargout = PlotFigures(kind,varargin)

% The authoritative entry for all nine figures or one named figure.
% PlotFigures("clga", matFiles, outputDir, Labels=labels, Receiver=vehicle)
% exports CLGA V2.5 plots directly from saved simulation results.
if nargin<1 || isempty(kind)
    kind = "all";
end

% Force-refresh all nine paper figures from the plotting files in THIS folder.
% This avoids stale .fig files and duplicate MATLAB functions elsewhere on path.
expDir = fileparts(mfilename('fullpath'));
if strcmpi(string(kind), "clga")
    % Resolve relative data and output paths in the caller's directory.
    addpath(expDir,'-begin');
    SetupPaths();
    [varargout{1:nargout}] = PlotPerformance("clga",varargin{:});
    return
elseif strcmpi(string(kind), "clga_paper_5fig")
    addpath(expDir,'-begin');
    SetupPaths();
    [varargout{1:nargout}] = PlotCLGAZTDMPCPaper(varargin{:});
    return
elseif strcmpi(string(kind), "clga_paper_5fig_ieee")
    addpath(expDir,'-begin');
    SetupPaths();
    [varargout{1:nargout}] = PlotCLGAZTDMPCPaperIEEE(varargin{:});
    return
elseif strcmpi(string(kind), "clga_paper_5fig_compact")
    addpath(expDir,'-begin');
    SetupPaths();
    [varargout{1:nargout}] = PlotCLGAZTDMPCPaperCompact(varargin{:});
    return
elseif strcmpi(string(kind), "clga_paper")
    addpath(expDir,'-begin');
    SetupPaths();
    [varargout{1:nargout}] = PlotCLGAV25Paper(varargin{:});
    return
end
originalDir = pwd;
restoreDir = onCleanup(@() cd(originalDir)); %#ok<NASGU>
cd(expDir);
addpath(expDir,'-begin');
SetupPaths();
rehash toolboxcache;
rehash;
names = {'PlotFigures','PlotPerformance','PlotAdmission','PlotTerminal', ...
    'PlotZhangComparison','FigureData','FigureStyle'};
for k = 1:numel(names)
    if ~strcmp(names{k},'PlotFigures')
        clear(names{k});
    end
    expected = fullfile(expDir,[names{k} '.m']);
    actual = which(names{k});
    assert(strcmpi(actual,expected), ...
        'MATLAB is calling a different copy of %s:\n%s\nExpected:\n%s', ...
        names{k},actual,expected);
end
if lower(string(kind)) ~= "all"
    switch lower(string(kind))
        case {"velocity","spacing"}
            PlotPerformance(kind,varargin{:});
        case "tpf_admission"
            PlotAdmission("tpf",varargin{:});
        case "tplf_admission"
            [varargout{1:nargout}] = PlotAdmission("tplf",varargin{:});
        case {"controlled","coordination"}
            PlotTerminal(kind,varargin{:});
        case {"performance","rmse","mechanism"}
            [varargout{1:nargout}] = PlotZhangComparison(kind,varargin{:});
        otherwise
            error('Figures:UnknownFigure','Unknown publication figure: %s',string(kind));
    end
    return
end
close all force;
fprintf('\n========== Force-refreshing 9 publication figures ==========\n');
fprintf('[1/9] Fig.3 velocity...\n');
PlotPerformance("velocity");
fprintf('[2/9] Fig.4 spacing...\n');
PlotPerformance("spacing");
fprintf('[3/9] Fig.5 TPF admission...\n');
PlotAdmission("tpf");
fprintf('[4/9] Fig.6 TPLF staggered admission...\n');
PlotAdmission("tplf");
fprintf('[5/9] Fig.7 terminal controlled use...\n');
PlotTerminal("controlled");
fprintf('[6/9] Fig.8 terminal coordination...\n');
PlotTerminal("coordination");
fprintf('[7/9] Fig.9 Zhang comparison...\n');
PlotZhangComparison("performance");
fprintf('[8/9] Fig.10 attack RMSE...\n');
PlotZhangComparison("rmse");
fprintf('[9/9] Fig.11 mechanism response...\n');
PlotZhangComparison("mechanism");
fprintf('========== All 9 FIG files have been regenerated ==========\n');
root = fullfile(fileparts(expDir), ...
    'results_main_comparison_15veh_tpf_tplf_directevidence');
figPaths = { ...
    fullfile(root,'Figures_Formal_15veh','Fig3_WholePlatoonVelocity_15veh.fig'), ...
    fullfile(root,'Figures_Formal_15veh','Fig4_WholePlatoonSpacing_15veh.fig'), ...
    fullfile(root,'Figures_Formal_15veh','Fig5_AdmissionFactor_TPF_15veh.fig'), ...
    fullfile(root,'Mechanism_TPLF_StaggeredDualEdge','Fig_TPLF_StaggeredDualEdge_AdmissionFactor_15veh.fig'), ...
    fullfile(root,'Figures_Formal_15veh','Fig6_TerminalControlledUse_15veh.fig'), ...
    fullfile(root,'Figures_Formal_15veh','Fig_TerminalCoordination_15veh_Preview.fig'), ...
    fullfile(root,'LiteratureComparison_Zhang15','Fig_ZhangComparison_15veh.fig'), ...
    fullfile(root,'LiteratureComparison_Zhang15','Fig_ZhangComparison_AttackRMSE_15veh.fig'), ...
    fullfile(root,'LiteratureComparison_Zhang15','Fig_Zhang_vs_DPFZT_MechanismResponse_15veh.fig')};
for k = 1:numel(figPaths)
    assert(isfile(figPaths{k}),'Expected FIG was not generated: %s',figPaths{k});
    info = dir(figPaths{k});
    fprintf('  [%d] %s  |  modified %s\n',k,figPaths{k},info.date);
    openfig(figPaths{k},'new','visible');
end
end
