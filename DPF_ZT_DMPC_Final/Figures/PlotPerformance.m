function varargout = PlotPerformance(kind,varargin)

% Draw one publication figure from this group using its original data and style.
switch lower(string(kind))
    case "velocity"
        plot_velocity(varargin{:});
    case "spacing"
        plot_spacing(varargin{:});
    case "clga"
        [varargout{1:nargout}] = plot_clga_results(varargin{:});
    otherwise
        error('Figures:UnknownKind','Unknown PlotPerformance figure: %s',string(kind));
end
end

function plot_velocity(resultRoot)

style = FigureStyle();

% Formal Fig.3: both TPF and TPLF use the frozen primary-edge
% MainComparison attack cases. Plotting only; no simulation is rerun.
expDir = fileparts(mfilename('fullpath'));
if nargin<1 || isempty(resultRoot)
    resultRoot = fullfile(fileparts(expDir), ...
        'results_main_comparison_15veh_tpf_tplf_directevidence');
end
figureDir = fullfile(resultRoot,'Figures_Formal_15veh');
if ~exist(figureDir,'dir')
    mkdir(figureDir);
end
paths = { ...
    fullfile(resultRoot,'TPF','Attack','TPF_Original_Attack.mat'), ...
    fullfile(resultRoot,'TPF','Attack','TPF_Proposed_Attack.mat'), ...
    fullfile(resultRoot,'TPLF','Attack','TPLF_Original_Attack.mat'), ...
    fullfile(resultRoot,'TPLF','Attack','TPLF_Proposed_Attack.mat')};
for kk = 1:numel(paths)
    assert(isfile(paths{kk}),'Missing formal result: %s',paths{kk});
end
panelTitles = {'TPF Original','TPF Proposed','TPLF Original','TPLF Proposed'};
panelLabels = {'(a)','(b)','(c)','(d)'};
primaryEdges = [3 2;7 6;11 10;15 14];
attackedReceivers = [3 7 11 15];
otherVehicles = setdiff(1:15,attackedReceivers,'stable');
D = cell(4,1);
globalMax = 0;
for k = 1:4
    D{k} = load(paths{k},'time','velocity_error','attack_edge_history', ...
        'scenario','N','Ts','Np','Time_sim','topology','method');
    matVariables=whos('-file',paths{k});
    if any(strcmp({matVariables.name},'attack_effective_type_history'))
        extra=load(paths{k},'attack_effective_type_history');
        D{k}.attack_effective_type_history=extra.attack_effective_type_history;
    end
    assert(D{k}.N==15 && size(D{k}.velocity_error,2)==15, ...
        'Invalid N=15 velocity data: %s',paths{k});
    assert(size(D{k}.velocity_error,1)==numel(D{k}.time), ...
        'Velocity/time length mismatch: %s',paths{k});
    globalMax = max(globalMax, ...
        max(abs(D{k}.velocity_error(:,1:15)),[],'all','omitnan'));
end
velocity_assertAttackPairIdentity(D{1},D{2},primaryEdges,8,'TPF');
velocity_assertAttackPairIdentity(D{3},D{4},primaryEdges,8,'TPLF');
yLimit = ceil(1.02*globalMax);
assert(yLimit>=globalMax, ...
    'Clean velocity-error axis would clip plotted data.');
yTicks = [-yLimit -yLimit/2 0 yLimit/2 yLimit];
fontName = 'Times New Roman';

% Single-column publication style: designed at final IEEE column width.
axisFontSize = 22;
labelFontSize = 24;
legendFontSize = 24;
panelFontSize = 22;
otherLineWidth = 2.4;
attackedLineWidth = 3.2;
mainLineWidth = 4.0;
refLineWidth = 2.2;
otherColor = [0.72 0.84 0.94];
attackColor = [0.10 0.32 0.62];
summaryColor = [0.05 0.05 0.05];
fig = figure('Units','centimeters','Position',[2 2 18.4 13.2], ...
    'Color','w','Renderer','painters','ToolBar','none','MenuBar','none');
set(fig,'PaperUnits','centimeters','PaperPositionMode','auto');
tl = tiledlayout(fig,2,2,'TileSpacing','loose','Padding','none');
tl.Units = 'normalized';
tl.OuterPosition = [0 0 1 1];
axesList = gobjects(4,1);
representative = gobjects(1,3);
for k = 1:4
    ax = nexttile(tl);
    axesList(k) = ax;
    hold(ax,'on');
    t = D{k}.time(:);
    xlim(ax,[t(1),t(end)]);
    ylim(ax,[-yLimit,yLimit]);
    xticks(ax,0:3:18);
    yticks(ax,yTicks);
    xticklabels(ax,style.ticks(ax.XTick));
    yticklabels(ax,style.ticks(ax.YTick));
    if isfield(D{k},'attack_effective_type_history') && ...
            any(D{k}.attack_effective_type_history=="packet_loss",'all')
        [fdiColor,lossColor]=style.shade( ...
            ax,t,D{k}.attack_effective_type_history);
    else
        primaryActive = velocity_edgeClassActivity(D{k},primaryEdges);
        secondaryActive = false(size(primaryActive));
        velocity_shadeAttackClasses(ax,t,primaryActive,secondaryActive);
    end
    for veh = 1:15
        if ismember(veh,attackedReceivers)
            lineColor = attackColor;
            lineWidth = attackedLineWidth;
        else
            lineColor = otherColor;
            lineWidth = otherLineWidth;
        end
        h = plot(ax,t,D{k}.velocity_error(:,veh),'-', ...
            'Color',lineColor,'LineWidth',lineWidth, ...
            'HandleVisibility','off');
        if k==2 && veh==otherVehicles(1)
            representative(1)=h;
        end
        if k==2 && veh==attackedReceivers(1)
            representative(2)=h;
        end
    end
    envelope = max(abs(D{k}.velocity_error(:,1:15)),[],2);
    hEnv = plot(ax,t,envelope,'-','Color',summaryColor, ...
        'LineWidth',mainLineWidth,'DisplayName','$E_v^{\max}$');
    if k==2
        representative(3)=hEnv;
    end
    yline(ax,0,'--','Color',[0.35 0.35 0.35], ...
        'LineWidth',refLineWidth,'HandleVisibility','off');
    title(ax,panelTitles{k},'FontName',fontName,'FontSize',labelFontSize, ...
        'FontWeight','normal','Interpreter','latex');
    if k <= 2
        ax.XTickLabel = [];
    else
        xlabel(ax,'\textbf{Time (s)}','FontName',fontName,'FontSize',labelFontSize, ...
            'Interpreter','latex');
    end
    ylabel(ax,'\textbf{Velocity error (m/s)}','FontName',fontName, ...
        'FontSize',labelFontSize,'Interpreter','latex');
    text(ax,0.015,0.965,panelLabels{k},'Units','normalized', ...
        'FontWeight','bold','FontName',fontName,'FontSize',panelFontSize, ...
        'VerticalAlignment','top','Interpreter','latex');
    set(ax,'FontName',fontName,'FontSize',axisFontSize, ...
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
set(representative(1),'DisplayName','Other vehicles');
set(representative(2),'DisplayName','Attacked receivers');
if isfield(D{1},'attack_effective_type_history') && ...
        any(D{1}.attack_effective_type_history=="packet_loss",'all')
    hFDI=patch(axesList(2),nan(1,4),nan(1,4),fdiColor, ...
        'EdgeColor','none','FaceAlpha',0.30);
    hLoss=patch(axesList(2),nan(1,4),nan(1,4),lossColor, ...
        'EdgeColor','none','FaceAlpha',0.36);
    lgd = legend(axesList(2),[representative hFDI hLoss], ...
        {'Other vehicles','Attacked receivers','$E_v^{\max}$','FDI','Packet loss'}, ...
        'Interpreter','latex','FontName',fontName,'FontSize',legendFontSize, ...
        'FontWeight','bold','Orientation','horizontal','NumColumns',3);
else
    lgd = legend(axesList(2),representative, ...
        {'Other vehicles','Attacked receivers','$E_v^{\max}$'}, ...
        'Interpreter','latex','FontName',fontName,'FontSize',legendFontSize, ...
        'FontWeight','bold','Orientation','horizontal','NumColumns',3);
end
lgd.Layout.Tile = 'north';
lgd.ItemTokenSize = [24 18];
fig.UserData = struct('data_paths',{paths}, ...
    'tpf_scenario','four primary edges / eight pulses', ...
    'tplf_scenario','four primary edges / eight pulses');
style.labels(fig,2);
style.interactions(fig);
savefig(fig,fullfile(figureDir,'Fig3_WholePlatoonVelocity_15veh.fig'));
close(fig);
end

function active = velocity_edgeClassActivity(S,edges)
active = false(numel(S.time),1);
for k = 1:size(edges,1)
    idx = find(all(S.scenario.attack_edges==edges(k,:),2),1);
    assert(~isempty(idx),'Missing attack edge %d<-%d.',edges(k,1),edges(k,2));
    active = active | logical(S.attack_edge_history(:,idx));
end
end

function velocity_assertAttackPairIdentity(A,B,expectedEdges,expectedPulseCount,label)
assert(isequal(A.scenario.attack_edges,expectedEdges) && ...
    isequal(B.scenario.attack_edges,expectedEdges), ...
    '%s plot sources have unexpected attack edges.',label);
assert(isequaln(A.scenario.attack_pulses,B.scenario.attack_pulses) && ...
    isequaln(string(A.scenario.attack_type_by_edge), ...
    string(B.scenario.attack_type_by_edge)) && ...
    isequaln(A.attack_edge_history,B.attack_edge_history), ...
    '%s Original/Proposed attack realization mismatch.',label);
pulseCount = sum(arrayfun(@(p)numel(p.start_time),A.scenario.attack_pulses));
assert(pulseCount==expectedPulseCount, ...
    '%s plot sources have an unexpected pulse count.',label);
end

function velocity_shadeAttackClasses(ax,t,primaryActive,secondaryActive)
velocity_shadeLogicalIntervals(ax,t,primaryActive,[0.88 0.76 0.76],0.30);
if any(secondaryActive)
    velocity_shadeLogicalIntervals(ax,t,secondaryActive,[0.88 0.76 0.76],0.30);
end
end

function velocity_shadeLogicalIntervals(ax,t,active,color,faceAlpha)
active = logical(active(:));
t = t(:);
assert(numel(t)==numel(active),'Attack history/time mismatch.');
edges = diff([false;active;false]);
starts = find(edges==1);
stops = find(edges==-1)-1;
yl = ylim(ax);
dt = median(diff(t));
for k = 1:numel(starts)
    x1 = t(starts(k));
    x2 = min(t(stops(k))+dt,t(end));
    patch(ax,[x1 x2 x2 x1],[yl(1) yl(1) yl(2) yl(2)],color, ...
        'EdgeColor','none','FaceAlpha',faceAlpha,'HandleVisibility','off');
end
end

function plot_spacing(resultRoot)

style = FigureStyle();

% Formal Fig.4 using the exact same four MainComparison MAT sources as Fig.3.
expDir = fileparts(mfilename('fullpath'));
if nargin<1 || isempty(resultRoot)
    resultRoot = fullfile(fileparts(expDir), ...
        'results_main_comparison_15veh_tpf_tplf_directevidence');
end
figureDir = fullfile(resultRoot,'Figures_Formal_15veh');
if ~exist(figureDir,'dir')
    mkdir(figureDir);
end
paths = { ...
    fullfile(resultRoot,'TPF','Attack','TPF_Original_Attack.mat'), ...
    fullfile(resultRoot,'TPF','Attack','TPF_Proposed_Attack.mat'), ...
    fullfile(resultRoot,'TPLF','Attack','TPLF_Original_Attack.mat'), ...
    fullfile(resultRoot,'TPLF','Attack','TPLF_Proposed_Attack.mat')};
for kk = 1:numel(paths)
    assert(isfile(paths{kk}),'Missing formal result: %s',paths{kk});
end
panelTitles = {'TPF Original','TPF Proposed','TPLF Original','TPLF Proposed'};
panelLabels = {'(a)','(b)','(c)','(d)'};
primaryEdges = [3 2;7 6;11 10;15 14];
attackedReceivers = [3 7 11 15];
otherVehicles = setdiff(1:15,attackedReceivers,'stable');
D = cell(4,1);
globalMax = 0;
for k = 1:4
    D{k} = load(paths{k},'time','spacing_error','attack_edge_history', ...
        'scenario','N','Ts','Np','Time_sim','topology','method');
    matVariables=whos('-file',paths{k});
    if any(strcmp({matVariables.name},'attack_effective_type_history'))
        extra=load(paths{k},'attack_effective_type_history');
        D{k}.attack_effective_type_history=extra.attack_effective_type_history;
    end
    assert(D{k}.N==15 && size(D{k}.spacing_error,2)==15, ...
        'Invalid N=15 spacing data: %s',paths{k});
    assert(size(D{k}.spacing_error,1)==numel(D{k}.time), ...
        'Spacing/time length mismatch: %s',paths{k});
    globalMax = max(globalMax, ...
        max(abs(D{k}.spacing_error(:,1:15)),[],'all','omitnan'));
end
velocity_assertAttackPairIdentity(D{1},D{2},primaryEdges,8,'TPF');
velocity_assertAttackPairIdentity(D{3},D{4},primaryEdges,8,'TPLF');
yLimit = ceil(1.02*globalMax);
assert(yLimit>=globalMax, ...
    'Clean spacing-error axis would clip plotted data.');
yTicks = [-yLimit -yLimit/2 0 yLimit/2 yLimit];
fontName = 'Times New Roman';

% Single-column publication style: designed at final IEEE column width.
axisFontSize = 22;
labelFontSize = 24;
legendFontSize = 24;
panelFontSize = 22;
otherLineWidth = 2.4;
attackedLineWidth = 3.2;
mainLineWidth = 4.0;
refLineWidth = 2.2;
otherColor = [0.72 0.84 0.94];
attackColor = [0.10 0.32 0.62];
summaryColor = [0.05 0.05 0.05];
fig = figure('Units','centimeters','Position',[2 2 18.4 13.2], ...
    'Color','w','Renderer','painters','ToolBar','none','MenuBar','none');
set(fig,'PaperUnits','centimeters','PaperPositionMode','auto');
tl = tiledlayout(fig,2,2,'TileSpacing','loose','Padding','none');
tl.Units = 'normalized';
tl.OuterPosition = [0 0 1 1];
axesList = gobjects(4,1);
representative = gobjects(1,3);
for k = 1:4
    ax = nexttile(tl);
    axesList(k) = ax;
    hold(ax,'on');
    t = D{k}.time(:);
    xlim(ax,[t(1),t(end)]);
    ylim(ax,[-yLimit,yLimit]);
    xticks(ax,0:3:18);
    yticks(ax,yTicks);
    xticklabels(ax,style.ticks(ax.XTick));
    yticklabels(ax,style.ticks(ax.YTick));
    if isfield(D{k},'attack_effective_type_history') && ...
            any(D{k}.attack_effective_type_history=="packet_loss",'all')
        [fdiColor,lossColor]=style.shade( ...
            ax,t,D{k}.attack_effective_type_history);
    else
        primaryActive = velocity_edgeClassActivity(D{k},primaryEdges);
        secondaryActive = false(size(primaryActive));
        velocity_shadeAttackClasses(ax,t,primaryActive,secondaryActive);
    end
    for edge = 1:15
        if ismember(edge,attackedReceivers)
            lineColor = attackColor;
            lineWidth = attackedLineWidth;
        else
            lineColor = otherColor;
            lineWidth = otherLineWidth;
        end
        h = plot(ax,t,D{k}.spacing_error(:,edge),'-', ...
            'Color',lineColor,'LineWidth',lineWidth, ...
            'HandleVisibility','off');
        if k==2 && edge==otherVehicles(1)
            representative(1)=h;
        end
        if k==2 && edge==attackedReceivers(1)
            representative(2)=h;
        end
    end
    envelope = max(abs(D{k}.spacing_error(:,1:15)),[],2);
    hEnv = plot(ax,t,envelope,'-','Color',summaryColor, ...
        'LineWidth',mainLineWidth,'DisplayName','$E_d^{\max}$');
    if k==2
        representative(3)=hEnv;
    end
    yline(ax,0,'--','Color',[0.35 0.35 0.35], ...
        'LineWidth',refLineWidth,'HandleVisibility','off');
    title(ax,panelTitles{k},'FontName',fontName,'FontSize',labelFontSize, ...
        'FontWeight','normal','Interpreter','latex');
    if k <= 2
        ax.XTickLabel = [];
    else
        xlabel(ax,'\textbf{Time (s)}','FontName',fontName,'FontSize',labelFontSize, ...
            'Interpreter','latex');
    end
    ylabel(ax,'\textbf{Spacing error (m)}','FontName',fontName, ...
        'FontSize',labelFontSize,'Interpreter','latex');
    text(ax,0.015,0.965,panelLabels{k},'Units','normalized', ...
        'FontWeight','bold','FontName',fontName,'FontSize',panelFontSize, ...
        'VerticalAlignment','top','Interpreter','latex');
    set(ax,'FontName',fontName,'FontSize',axisFontSize, ...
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
set(representative(1),'DisplayName','Other vehicles');
set(representative(2),'DisplayName','Attacked receivers');
if isfield(D{1},'attack_effective_type_history') && ...
        any(D{1}.attack_effective_type_history=="packet_loss",'all')
    hFDI=patch(axesList(2),nan(1,4),nan(1,4),fdiColor, ...
        'EdgeColor','none','FaceAlpha',0.30);
    hLoss=patch(axesList(2),nan(1,4),nan(1,4),lossColor, ...
        'EdgeColor','none','FaceAlpha',0.36);
    lgd = legend(axesList(2),[representative hFDI hLoss], ...
        {'Other vehicles','Attacked receivers','$E_d^{\max}$','FDI','Packet loss'}, ...
        'Interpreter','latex','FontName',fontName,'FontSize',legendFontSize, ...
        'FontWeight','bold','Orientation','horizontal','NumColumns',3);
else
    lgd = legend(axesList(2),representative, ...
        {'Other vehicles','Attacked receivers','$E_d^{\max}$'}, ...
        'Interpreter','latex','FontName',fontName,'FontSize',legendFontSize, ...
        'FontWeight','bold','Orientation','horizontal','NumColumns',3);
end
lgd.Layout.Tile = 'north';
lgd.ItemTokenSize = [24 18];
fig.UserData = struct('data_paths',{paths}, ...
    'tpf_scenario','four primary edges / eight pulses', ...
    'tplf_scenario','four primary edges / eight pulses');
style.labels(fig,2);
style.interactions(fig);
savefig(fig,fullfile(figureDir,'Fig4_WholePlatoonSpacing_15veh.fig'));
close(fig);
end

