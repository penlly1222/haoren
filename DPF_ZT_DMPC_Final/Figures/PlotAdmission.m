function varargout = PlotAdmission(kind,varargin)

% Draw one publication figure from this group using its original data and style.
switch lower(string(kind))
    case "tpf"
        plot_tpf(varargin{:});
    case "tplf"
        [varargout{1:nargout}] = plot_tplf(varargin{:});
    otherwise
        error('Figures:UnknownKind','Unknown PlotAdmission figure: %s',string(kind));
end
end

function plot_tpf(resultRoot)

style = FigureStyle();

% Formal admission-factor evolution for the frozen 15-vehicle attack cases.
% This plotting-only routine reads lambda_run_history and writes the formal TPF FIG.
if nargin<1 || isempty(resultRoot)
    resultRoot = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
        'results_main_comparison_15veh_tpf_tplf_directevidence');
end
figureDir = fullfile(resultRoot,'Figures_Formal_15veh');
if ~exist(figureDir,'dir')
    mkdir(figureDir);
end
tpfPath = fullfile(resultRoot,'TPF','Attack','TPF_Proposed_Attack.mat');
tplfPath = fullfile(resultRoot,'TPLF','Attack','TPLF_Proposed_Attack.mat');
assert(isfile(tpfPath),'Missing formal MAT: %s',tpfPath);
assert(isfile(tplfPath),'Missing formal MAT: %s',tplfPath);
TPF = load(tpfPath);
TPLF = load(tplfPath);
typedAttacks=isfield(TPF,'attack_effective_type_history') && ...
    any(TPF.attack_effective_type_history=="packet_loss",'all');
primaryEdges = [3 2; 7 6; 11 10; 15 14];

% [receiver sender]
secondaryEdges = [3 1; 7 5; 11 9; 15 13];
expectedIntervals = {
[2.8 3.7; 7.0 7.8]
[3.5 4.4; 8.6 9.5]
[3.0 3.9; 8.0 9.0]
[4.0 4.9; 7.2 8.1]
};
expectedDurations = [0.9 0.8; 0.9 0.9; 0.9 1.0; 0.9 0.9];
required = {'time','scenario','attack_edge_history','topology_edges','lambda_run_history'};
tpf_assertRequiredFields(TPF,required,'TPF Proposed Attack');
tpf_assertRequiredFields(TPLF,required,'TPLF Proposed Attack');
assert(size(TPF.lambda_run_history,2)==15 && size(TPF.lambda_run_history,3)==15, ...
    'TPF lambda_run_history is not N=15.');
assert(size(TPLF.lambda_run_history,2)==15 && size(TPLF.lambda_run_history,3)==15, ...
    'TPLF lambda_run_history is not N=15.');
assert(all(ismember(primaryEdges,TPF.topology_edges,'rows')), ...
    'A required TPF primary edge is missing from topology_edges.');
assert(all(ismember(primaryEdges,TPLF.topology_edges,'rows')), ...
    'A required TPLF primary edge is missing from topology_edges.');
assert(all(ismember(secondaryEdges,TPLF.topology_edges,'rows')), ...
    'A required TPLF secondary edge is missing from topology_edges.');
tTPF = TPF.time(:);
tTPLF = TPLF.time(:);
assert(numel(tTPF)==size(TPF.lambda_run_history,1),'TPF time/log length mismatch.');
assert(numel(tTPLF)==size(TPLF.lambda_run_history,1),'TPLF time/log length mismatch.');
assert(abs(tTPF(1))<1e-12 && abs(tTPF(end)-18)<1e-12,'Unexpected TPF time grid.');
assert(abs(tTPLF(1))<1e-12 && abs(tTPLF(end)-18)<1e-12,'Unexpected TPLF time grid.');

% MAT metadata is authoritative. These checks also verify the scheduler's
% half-open [start,end) samples against attack_edge_history.
activeTPF = tpf_validateAttackMetadata(TPF,primaryEdges,expectedIntervals,expectedDurations,'TPF');
activeTPLF = tpf_validateAttackMetadata(TPLF,primaryEdges,expectedIntervals,expectedDurations,'TPLF');
fontName = 'Times New Roman';

% Single-column publication style: designed at final IEEE column width.
axisFontSize = 22;
labelFontSize = 24;
legendFontSize = 24;
mainLineWidth = 3.8;
refLineWidth = 2.2;
rowColors = [
0.12 0.47 0.71
0.20 0.63 0.17
0.85 0.37 0.01
0.49 0.18 0.56
];

%% TPF: four attacked predecessor edges
figTPF = figure('Units','centimeters','Position',[2 2 18.2 15.5], ...
    'Color','w','Renderer','painters','ToolBar','none','MenuBar','none');
set(figTPF,'PaperUnits','centimeters','PaperPositionMode','auto');
tlTPF = tiledlayout(figTPF,4,1,'TileSpacing','compact','Padding','none');
tlTPF.Units = 'normalized';
tlTPF.OuterPosition = [0 0 1 1];
axesTPF = gobjects(4,1);
for row = 1:4
    receiver = primaryEdges(row,1);
    sender = primaryEdges(row,2);
    lam = tpf_edgeAdmission(TPF,receiver,sender,'TPF');
    ax = nexttile(tlTPF,row);
    axesTPF(row) = ax;
    hold(ax,'on');
    xlim(ax,[0 18]);
    ylim(ax,[0 1.05]);
    if typedAttacks
        edgeIdx=find(all(TPF.scenario.attack_edges==primaryEdges(row,:),2),1);
        [fdiColor,lossColor]=style.shade( ...
            ax,tTPF,TPF.attack_effective_type_history(:,edgeIdx));
    else
        tpf_shadeLogicalIntervals(ax,tTPF,activeTPF(:,row));
    end
    plot(ax,tTPF,lam,'-','Color',rowColors(row,:), ...
        'LineWidth',mainLineWidth,'HandleVisibility','off');
    yline(ax,1,'--','Color',[0.60 0.60 0.60], ...
        'LineWidth',refLineWidth,'HandleVisibility','off');
    ylabel(ax,sprintf( ...
        '$\\mathbf{\\lambda}_{\\mathbf{%d,%d}}^{\\mathbf{run}}$', ...
        receiver,sender), ...
        'Interpreter','latex','FontSize',labelFontSize);
    xticks(ax,0:3:18);
    yticks(ax,[0 0.5 1]);
    xticklabels(ax,style.ticks(ax.XTick));
    yticklabels(ax,style.ticks(ax.YTick));
    if row < 4
        ax.XTickLabel = [];
    else
        xlabel(ax,'\textbf{Time (s)}','Interpreter','latex', ...
            'FontSize',labelFontSize);
    end
    tpf_styleAxis(ax,fontName,axisFontSize);
end
tpf_auditFigure(figTPF,axesTPF,4,2,'TPF');

% Global legend for TPF admission panels
hLegAdmission = plot(axesTPF(1),nan,nan,'-','Color',[0 0 0],'LineWidth',mainLineWidth);
hLegReference = plot(axesTPF(1),nan,nan,'--','Color',[0.60 0.60 0.60],'LineWidth',refLineWidth);
if typedAttacks
    hLegFDI=patch(axesTPF(1),nan(1,4),nan(1,4),fdiColor, ...
        'EdgeColor','none','FaceAlpha',0.30);
    hLegLoss=patch(axesTPF(1),nan(1,4),nan(1,4),lossColor, ...
        'EdgeColor','none','FaceAlpha',0.36);
    lgdTPF = legend(axesTPF(1), ...
        [hLegAdmission hLegReference hLegFDI hLegLoss], ...
        {'Running admission factor','Nominal full admission','FDI','Packet loss'}, ...
        'Interpreter','latex','FontName',fontName,'FontSize',legendFontSize, ...
        'FontWeight','bold','Orientation','horizontal','NumColumns',2);
else
    hLegAttack = patch(axesTPF(1),[0 1 1 0],[0 0 1 1],[0.88 0.76 0.76],'EdgeColor','none','FaceAlpha',0.30);
    lgdTPF = legend(axesTPF(1),[hLegAdmission hLegReference hLegAttack], ...
        {'Running admission factor','Nominal full admission','Attack interval'}, ...
        'Interpreter','latex','FontName',fontName,'FontSize',legendFontSize, ...
        'FontWeight','bold','Orientation','horizontal','NumColumns',3);
end
lgdTPF.Layout.Tile = 'north';
lgdTPF.ItemTokenSize = [24 18];
tpfFigPath = fullfile(figureDir,'Fig5_AdmissionFactor_TPF_15veh.fig');
style.labels(figTPF,2);
style.interactions(figTPF);
savefig(figTPF,tpfFigPath);
close(figTPF);
fprintf('TPF admission-factor FIG generated successfully:\n  %s\n',tpfFigPath);
end

function tpf_assertRequiredFields(S,required,caseName)
for k = 1:numel(required)
    assert(isfield(S,required{k}),'%s is missing field %s.',caseName,required{k});
end
end

function lam = tpf_edgeAdmission(S,receiver,sender,topologyName)
lam = squeeze(S.lambda_run_history(:,receiver,sender));
lam = lam(:);
assert(any(isfinite(lam)),'%s edge %d<-%d admission is entirely non-finite.', ...
    topologyName,receiver,sender);
finiteLam = lam(isfinite(lam));
assert(all(finiteLam>=-1e-10 & finiteLam<=1+1e-10), ...
    '%s edge %d<-%d admission lies outside [0,1].',topologyName,receiver,sender);
end

function activeByEdge = tpf_validateAttackMetadata(S,edges,expectedIntervals,expectedDurations,caseName)
assert(isfield(S.scenario,'attack_edges') && isfield(S.scenario,'attack_pulses'), ...
    '%s scenario lacks attack edge/pulse metadata.',caseName);
assert(isfield(S.scenario,'half_open_attack_intervals') && ...
    logical(S.scenario.half_open_attack_intervals), ...
    '%s scenario does not declare half-open attack intervals.',caseName);
t = S.time(:);
activeByEdge = false(numel(t),size(edges,1));
tol = 1e-10;
for row = 1:size(edges,1)
    edge = edges(row,:);
    idx = find(all(S.scenario.attack_edges==edge,2),1);
    assert(~isempty(idx),'%s scenario is missing attacked edge %d<-%d.', ...
        caseName,edge(1),edge(2));
    pulse = S.scenario.attack_pulses(idx);
    intervals = [pulse.start_time(:) pulse.end_time(:)];
    expected = expectedIntervals{row};
    assert(isequal(size(intervals),[2 2]) && max(abs(intervals(:)-expected(:)))<tol, ...
        '%s attack intervals disagree with the frozen schedule for edge %d<-%d.', ...
        caseName,edge(1),edge(2));
    durations = intervals(:,2)-intervals(:,1);
    assert(max(abs(durations(:)-expectedDurations(row,:).'))<tol, ...
        '%s attack durations disagree with the frozen schedule for edge %d<-%d.', ...
        caseName,edge(1),edge(2));
    expectedActive = false(size(t));
    for pulseIndex = 1:size(intervals,1)
        expectedActive = expectedActive | ...
            (t >= intervals(pulseIndex,1)-tol & t < intervals(pulseIndex,2)-tol);
    end
    actualActive = logical(S.attack_edge_history(:,idx));
    assert(isequal(actualActive,expectedActive), ...
        '%s attack_edge_history violates [start,end) timing for edge %d<-%d.', ...
        caseName,edge(1),edge(2));
    activeByEdge(:,row) = actualActive;
end
end

function tpf_auditFigure(fig,axesHandles,expectedAxes,expectedPatchesPerAxis,caseName)
assert(numel(findall(fig,'Type','axes'))==expectedAxes, ...
    '%s figure does not contain the expected number of axes.',caseName);
for k = 1:numel(axesHandles)
    ax = axesHandles(k);
    assert(numel(findall(ax,'Type','line'))==1, ...
        '%s panel %d does not contain exactly one admission curve.',caseName,k);
    assert(numel(findall(ax,'Type','patch'))==expectedPatchesPerAxis, ...
        '%s panel %d does not contain two attack patches.',caseName,k);
end
end

function tpf_styleAxis(ax,fontName,fontSize)
set(ax,'FontName',fontName,'FontSize',fontSize, ...
    'TitleFontSizeMultiplier',1.04,'LabelFontSizeMultiplier',1.04, ...
    'FontWeight','bold','LineWidth',2.6,'Box','off','TickDir','out', ...
    'TickLength',[0.008 0.008], ...
    'XAxisLocation','bottom','YAxisLocation','left', ...
    'XMinorTick','off','YMinorTick','off', ...
    'XMinorGrid','off','YMinorGrid','off', ...
    'GridAlpha',0.12,'GridLineStyle','-','Layer','top');
grid(ax,'on');
ax.XLabel.FontWeight = 'bold';
ax.YLabel.FontWeight = 'bold';
ax.Title.FontWeight = 'bold';
end

function tpf_shadeLogicalIntervals(ax,t,active)
active = logical(active(:));
t = t(:);
edges = diff([false;active;false]);
starts = find(edges==1);
stops = find(edges==-1)-1;
yl = ylim(ax);
dt = median(diff(t));
for k = 1:numel(starts)

    % The scheduler is [start,end); extend the last active sample by Ts so
    % the displayed patch reaches the metadata end time.
    x1 = t(starts(k));
    x2 = min(t(stops(k))+dt,t(end));
    patch(ax,[x1 x2 x2 x1],[yl(1) yl(1) yl(2) yl(2)], ...
        [0.88 0.76 0.76],'EdgeColor','none','FaceAlpha',0.30, ...
        'HandleVisibility','off');
end
end

function figurePath = plot_tplf(matPath,figureDir)

style = FigureStyle();

% Plot the isolated TPLF staggered dual-edge running-admission mechanism.
% Layout and visual style follow the existing formal 4-by-2 TPLF admission
% figure; each column now uses its own edge-specific attack windows.
expDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(expDir);
resultRoot = fullfile(projectRoot, ...
    'results_main_comparison_15veh_tpf_tplf_directevidence');
mechanismDir = fullfile(resultRoot,'Mechanism_TPLF_StaggeredDualEdge');
if nargin < 1 || isempty(matPath)
    matPath = fullfile(mechanismDir,'TPLF_Proposed_StaggeredDualEdgeAttack.mat');
end
if nargin < 2 || isempty(figureDir)
    figureDir = mechanismDir;
end
assert(isfile(matPath),'Missing staggered dual-edge MAT: %s',matPath);
if ~exist(figureDir,'dir')
    mkdir(figureDir);
end
S = load(matPath);
primaryEdges = [3 2; 7 6; 11 10; 15 14];
secondaryEdges = [3 1; 7 5; 11 9; 15 13];
plotEdges = [primaryEdges(:,1) primaryEdges(:,2) ...
    secondaryEdges(:,1) secondaryEdges(:,2)];
expectedIntervals = {
[2.8 3.7; 7.0 7.8], [4.3 5.2; 8.5 9.3]
[3.5 4.4; 8.6 9.5], [5.0 5.9; 10.1 11.0]
[3.0 3.9; 8.0 9.0], [4.5 5.4; 9.5 10.5]
[4.0 4.9; 7.2 8.1], [5.5 6.4; 8.7 9.6]
};
tol = 1e-10;
assert(string(S.topology)=="TPLF" && S.N==15 && ...
    string(S.experiment_role)=="TPLF-only admission mechanism illustration" && ...
    ~logical(S.main_comparison), ...
    'Input is not the isolated TPLF N=15 mechanism case.');
assert(all(ismember(primaryEdges,S.topology_edges,'rows')) && ...
    all(ismember(secondaryEdges,S.topology_edges,'rows')), ...
    'Required TPLF edge identity is missing from topology_edges.');
assert(isfield(S,'lambda_run_history'), ...
    'Input MAT lacks lambda_run_history.');
t = S.time(:);
fontName = 'Times New Roman';

% Single-column publication style: designed at final IEEE column width.
axisFontSize = 22;
labelFontSize = 24;
legendFontSize = 24;
mainLineWidth = 3.8;
refLineWidth = 2.2;
rowColors = [
0.12 0.47 0.71
0.20 0.63 0.17
0.85 0.37 0.01
0.49 0.18 0.56
];
fig = figure('Units','centimeters','Position',[2 2 18.6 18.0], ...
    'Color','w','Renderer','painters','ToolBar','none','MenuBar','none');
set(fig,'PaperUnits','centimeters','PaperPositionMode','auto');
tl = tiledlayout(fig,4,2,'TileSpacing','loose','Padding','none');
tl.Units = 'normalized';
tl.OuterPosition = [0 0 1 1];
axesHandles = gobjects(4,2);
for row = 1:4
    for col = 1:2
        edge = plotEdges(row,(2*col-1):(2*col));
        receiver = edge(1);
        sender = edge(2);
        scenarioIndex = find(all(S.scenario.attack_edges==edge,2),1);
        assert(~isempty(scenarioIndex), ...
            'Scenario metadata lacks edge %d<-%d.',receiver,sender);
        pulse = S.scenario.attack_pulses(scenarioIndex);
        intervals = [pulse.start_time(:) pulse.end_time(:)];
        assert(max(abs(intervals(:)-expectedIntervals{row,col}(:)))<tol, ...
            'Attack timing mismatch for edge %d<-%d.',receiver,sender);
        active = logical(S.attack_edge_history(:,scenarioIndex));
        expectedActive = false(size(t));
        for pp = 1:2
            expectedActive = expectedActive | ...
                (t>=intervals(pp,1)-tol & t<intervals(pp,2)-tol);
        end
        assert(isequal(active,expectedActive), ...
            'Attack history violates [start,end) for edge %d<-%d.',receiver,sender);
        lambda = squeeze(S.lambda_run_history(:,receiver,sender));
        lambda = lambda(:);
        assert(any(isfinite(lambda)) && min(lambda,[],'omitnan')<1-tol, ...
            'No valid admission degradation for edge %d<-%d.',receiver,sender);
        tileIndex = (row-1)*2+col;
        ax = nexttile(tl,tileIndex);
        axesHandles(row,col) = ax;
        hold(ax,'on');
        xlim(ax,[0 18]);
        ylim(ax,[0 1.05]);
        tplf_shadeLogicalIntervals(ax,t,active);
        plot(ax,t,lambda,'-','Color',rowColors(row,:), ...
            'LineWidth',mainLineWidth,'HandleVisibility','off');
        yline(ax,1,'--','Color',[0.60 0.60 0.60], ...
            'LineWidth',refLineWidth,'HandleVisibility','off');
        ylabel(ax,sprintf( ...
            '$\\mathbf{\\lambda}_{\\mathbf{%d,%d}}^{\\mathbf{run}}$', ...
            receiver,sender), ...
            'Interpreter','latex','FontSize',labelFontSize);
        xticks(ax,[0 6 12 18]);
        yticks(ax,[0 0.5 1]);
        xticklabels(ax,style.ticks(ax.XTick));
        yticklabels(ax,style.ticks(ax.YTick));
        if row < 4
            ax.XTickLabel = [];
        else
            xlabel(ax,'\textbf{Time (s)}','Interpreter','latex', ...
                'FontSize',labelFontSize);
        end
        if row==1 && col==1
            title(ax,'Primary upstream edge','FontWeight','normal', ...
                'FontName',fontName,'FontSize',labelFontSize);
        elseif row==1 && col==2
            title(ax,'Secondary upstream edge','FontWeight','normal', ...
                'FontName',fontName,'FontSize',labelFontSize);
        end
        tpf_styleAxis(ax,fontName,axisFontSize);
    end
end
assert(numel(findall(fig,'Type','axes'))==8,'Expected eight axes.');
for k = 1:numel(axesHandles)
    assert(numel(findall(axesHandles(k),'Type','line'))==1, ...
        'Each panel must contain exactly one lambda_run curve.');
    assert(numel(findall(axesHandles(k),'Type','patch'))==2, ...
        'Each panel must contain exactly two attack patches.');
end
hLegAdmission = plot(axesHandles(1,1),nan,nan,'-','Color',[0 0 0],'LineWidth',mainLineWidth);
hLegReference = plot(axesHandles(1,1),nan,nan,'--','Color',[0.60 0.60 0.60],'LineWidth',refLineWidth);
hLegAttack = patch(axesHandles(1,1),[0 1 1 0],[0 0 1 1],[0.88 0.76 0.76],'EdgeColor','none','FaceAlpha',0.30);
lgd = legend(axesHandles(1,1),[hLegAdmission hLegReference hLegAttack], ...
    {'Running admission factor','Nominal full admission','Attack interval'}, ...
    'Interpreter','latex','FontName',fontName,'FontSize',legendFontSize, ...
    'FontWeight','bold','Orientation','horizontal','NumColumns',3);
lgd.Layout.Tile = 'north';
lgd.ItemTokenSize = [24 18];
figurePath = fullfile(figureDir, ...
    'Fig_TPLF_StaggeredDualEdge_AdmissionFactor_15veh.fig');
style.labels(fig,2);
style.interactions(fig);
savefig(fig,figurePath);
close(fig);
fprintf('Saved staggered dual-edge admission FIG: %s\n',figurePath);
end

function tplf_shadeLogicalIntervals(ax,t,active)
active = logical(active(:));
t = t(:);
edges = diff([false;active;false]);
starts = find(edges==1);
stops = find(edges==-1)-1;
yl = ylim(ax);
dt = median(diff(t));
for k = 1:numel(starts)
    x1 = t(starts(k));
    x2 = min(t(stops(k))+dt,t(end));
    patch(ax,[x1 x2 x2 x1],[yl(1) yl(1) yl(2) yl(2)], ...
        [0.88 0.76 0.76],'EdgeColor','none','FaceAlpha',0.30, ...
        'HandleVisibility','off');
end
end
