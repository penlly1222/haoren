function varargout = PlotZhangComparison(kind,varargin)

% Draw one publication figure from this group using its original data and style.
switch lower(string(kind))
    case "performance"
        [varargout{1:nargout}] = plot_performance(varargin{:});
    case "rmse"
        [varargout{1:nargout}] = plot_rmse(varargin{:});
    case "mechanism"
        [varargout{1:nargout}] = plot_mechanism(varargin{:});
    otherwise
        error('Figures:UnknownKind','Unknown PlotZhangComparison figure: %s',string(kind));
end
end

function figPath = plot_performance()

% Literature-comparison figure: common maximum-error metrics only.
% Attack shading uses the union of all formal attacked-edge active intervals.
% Zhang and DPF-ZT-DMPC must share exactly the same formal attack realization.
expDir = fileparts(mfilename('fullpath'));
resultRoot = fullfile(fileparts(expDir), ...
    'results_main_comparison_15veh_tpf_tplf_directevidence');
literatureDir = fullfile(resultRoot,'LiteratureComparison_Zhang15');
sources = FigureData();
paths = { ...
    fullfile(literatureDir,'TPF_Zhang_Attack.mat'), sources.tpf_proposed; ...
    fullfile(literatureDir,'TPLF_Zhang_Attack_Formal4Edge.mat'), ...
    fullfile(resultRoot,'TPLF','Attack','TPLF_Proposed_Attack.mat')};
for k = 1:numel(paths)
    assert(isfile(paths{k}),'Missing result: %s',paths{k});
end
data = cell(2,2);
attackUnionMask = cell(2,1);
for topologyIndex = 1:2
    loaded = cell(1,2);
    for methodIndex = 1:2
        D = performance_loadAvailable(paths{topologyIndex,methodIndex},{ ...
            'time','velocity_error','velocity_error_history','velocityError', ...
            'spacing_error','spacing_error_history','spacingError', ...
            'attack_edge_history','scenario'});
        ev = performance_getField(D,{'velocity_error','velocity_error_history','velocityError'});
        ed = performance_getField(D,{'spacing_error','spacing_error_history','spacingError'});
        assert(size(ev,2) >= 15 && size(ed,2) >= 15, ...
            'Expected at least 15 vehicle/gap error columns in %s.', ...
            paths{topologyIndex,methodIndex});
        loaded{methodIndex} = D;
        data{topologyIndex,methodIndex} = struct('time',D.time(:), ...
            'Evmax',max(abs(ev(:,1:15)),[],2), ...
            'Edmax',max(abs(ed(:,1:15)),[],2));
    end
    performance_assertSameAttackRealization(loaded{1},loaded{2},paths(topologyIndex,:));
    attackUnionMask{topologyIndex} = ...
        any(logical(loaded{1}.attack_edge_history),2);
    assert(any(attackUnionMask{topologyIndex}), ...
        'No attack-active samples found for topology %d.',topologyIndex);
end
fontName='Times New Roman';

% Single-column publication style: designed at final IEEE column width.
axisFontSize=22;
labelFontSize=24;
legendFontSize=24;
panelFontSize=22;
colors = [0.76 0.42 0.16; 0.12 0.52 0.34];
lineStyles = {'--','-'};
lineWidths = [3.0 4.0];
methodNames = {'[32]','DPF-ZT-DMPC'};
titles = {'TPF: $E_v^{\max}$','TPF: $E_d^{\max}$', ...
    'TPLF: $E_v^{\max}$','TPLF: $E_d^{\max}$'};
fig = figure('Units','centimeters','Position',[2 2 18.4 13.2], ...
    'Color','w','ToolBar','none','MenuBar','none','Renderer','painters');
set(fig,'PaperUnits','centimeters','PaperPositionMode','auto');
tl = tiledlayout(fig,2,2,'TileSpacing','loose','Padding','none');
tl.Units = 'normalized';
tl.OuterPosition = [0 0 1 1];
axesHandles = gobjects(4,1);
legendHandles = gobjects(2,1);
for panel = 1:4
    topologyIndex = 1 + (panel>2);
    quantityVelocity = mod(panel,2)==1;
    ax = nexttile(tl,panel);
    axesHandles(panel)=ax;
    hold(ax,'on');
    t = data{topologyIndex,1}.time;
    performance_shadeLogicalIntervals(ax,t,attackUnionMask{topologyIndex});
    for methodIndex = 1:2
        assert(numel(data{topologyIndex,methodIndex}.time) == numel(t) && ...
            max(abs(data{topologyIndex,methodIndex}.time(:)-t(:))) < 1e-12, ...
            'Time grids differ within topology %d.',topologyIndex);
        if quantityVelocity
            y = data{topologyIndex,methodIndex}.Evmax;
        else
            y = data{topologyIndex,methodIndex}.Edmax;
        end
        h = plot(ax,t,y,'Color',colors(methodIndex,:), ...
            'LineStyle',lineStyles{methodIndex}, ...
            'LineWidth',lineWidths(methodIndex), ...
            'DisplayName',methodNames{methodIndex});
        if panel==1
            legendHandles(methodIndex)=h;
        else
            h.HandleVisibility='off';
        end
    end
    xlim(ax,[0 18]);
    xticks(ax,[0 3 6 9 12 15 18]);
    if quantityVelocity
        ylim(ax,[0 3]);
        yticks(ax,0:0.5:3);
    else
        ylim(ax,[0 2.5]);
        yticks(ax,0:0.5:2.5);
    end
    performance_cleanTickLabels(ax);
    title(ax,titles{panel},'FontName',fontName,'FontSize',labelFontSize, ...
        'FontWeight','bold','Interpreter','latex');
    if panel>2
        xlabel(ax,'Time (s)','FontName',fontName,'FontSize',labelFontSize, ...
            'FontWeight','bold');
    end
    if quantityVelocity
        ylabel(ax,'$E_v^{\max}$ (m/s)','FontName',fontName, ...
            'FontSize',labelFontSize,'FontWeight','bold','Interpreter','latex');
    else
        ylabel(ax,'$E_d^{\max}$ (m)','FontName',fontName, ...
            'FontSize',labelFontSize,'FontWeight','bold','Interpreter','latex');
    end
    text(ax,0.02,0.94,sprintf('(%c)','a'+panel-1),'Units','normalized', ...
        'FontName',fontName,'FontSize',panelFontSize,'FontWeight','bold', ...
        'VerticalAlignment','top');
    set(ax,'FontName',fontName,'FontSize',axisFontSize,'FontWeight','bold', ...
        'LineWidth',2.6,'Box','off','TickDir','out','TickLength',[0.008 0.008], ...
        'XAxisLocation','bottom','YAxisLocation','left','XMinorTick','off', ...
        'YMinorTick','off','XMinorGrid','off','YMinorGrid','off', ...
        'GridAlpha',0.12,'GridLineStyle','-','Layer','top');
    grid(ax,'on');
    try
        disableDefaultInteractivity(ax);
        axtoolbar(ax,{});
        ax.Toolbar.Visible='off';
    catch
        axtoolbar(ax,{});
    end
end
tl.Units='normalized';
tl.OuterPosition=[0 0 1 1];
lgd=legend(legendHandles,methodNames,'Orientation','horizontal', ...
    'NumColumns',2,'Location','northoutside','FontName',fontName, ...
    'FontSize',legendFontSize,'FontWeight','bold');
lgd.Layout.Tile='north';
lgd.ItemTokenSize = [24 18];
fig.UserData=struct('data_paths',{paths},'quantity', ...
    'maximum whole-platoon velocity and spacing errors', ...
    'methods',{methodNames}, ...
    'attack_shading_semantics', ...
    'union of all formal attacked-edge active intervals');
delete(findall(fig,'Type','datatip'));
try
    datacursormode(fig,'off');
catch
end
figPath=fullfile(literatureDir,'Fig_ZhangComparison_15veh.fig');
savefig(fig,figPath);
fprintf('Saved Zhang comparison FIG: %s\n',figPath);
end

function performance_assertSameAttackRealization(A,B,pathPair)
assert(isfield(A,'scenario') && isfield(B,'scenario') && ...
    isfield(A.scenario,'attack_edges') && isfield(B.scenario,'attack_edges'), ...
    'Missing attack-edge metadata.');
assert(isequal(A.scenario.attack_edges,B.scenario.attack_edges), ...
    ['Formal attack-edge sets/order differ:\n  %s\n  %s'], ...
    pathPair{1},pathPair{2});
assert(isequal(size(A.attack_edge_history),size(B.attack_edge_history)), ...
    'Attack histories have incompatible dimensions.');
assert(isequal(logical(A.attack_edge_history),logical(B.attack_edge_history)), ...
    ['Attack-active samples differ between formal method results:\n  %s\n  %s'], ...
    pathPair{1},pathPair{2});
assert(numel(A.time)==numel(B.time) && ...
    max(abs(A.time(:)-B.time(:))) < 1e-12, ...
    'Time grids differ between formal method results.');
end

function performance_cleanTickLabels(ax)

style = FigureStyle();
ax.XTickLabel=style.ticks(ax.XTick);
ax.YTickLabel=style.ticks(ax.YTick);
end

function performance_shadeLogicalIntervals(ax,t,active)
active=logical(active(:));
t=t(:);
assert(numel(active)==numel(t),'Attack mask and time grid have different lengths.');
if ~any(active)
    return;
end
starts=find(diff([false;active])==1);
ends=find(diff([active;false])==-1);
dt=median(diff(t));
for k=1:numel(starts)
    x1=t(starts(k));
    x2=t(ends(k))+dt;
    patch(ax,[x1 x2 x2 x1],[-1e6 -1e6 1e6 1e6],[0.88 0.76 0.76], ...
        'FaceAlpha',0.30,'EdgeColor','none','HandleVisibility','off');
end
end

function value = performance_getField(S,names)
for k=1:numel(names)
    if isfield(S,names{k})
        value=S.(names{k});
        return;
    end
end
error('Missing one of: %s',strjoin(names,', '));
end

function S = performance_loadAvailable(path,names)
available = string({whos('-file',path).name});
requested = string(names);
requested = requested(ismember(requested,available));
S = load(path,requested{:});
end

function [figPath,csvPath] = plot_rmse()

% Attack-period RMS of the maximum whole-platoon error envelopes.
% This is plotting/postprocessing only; frozen simulation MAT files are read.
expDir = fileparts(mfilename('fullpath'));
resultRoot = fullfile(fileparts(expDir), ...
    'results_main_comparison_15veh_tpf_tplf_directevidence');
literatureDir = fullfile(resultRoot,'LiteratureComparison_Zhang15');
sources = FigureData();

% Keep the data mapping identical to the performance figure in this file.
paths = { ...
    fullfile(literatureDir,'TPF_Zhang_Attack.mat'), sources.tpf_proposed; ...
    fullfile(literatureDir,'TPLF_Zhang_Attack_Formal4Edge.mat'), ...
    fullfile(resultRoot,'TPLF','Attack','TPLF_Proposed_Attack.mat')};
for k = 1:numel(paths)
    assert(isfile(paths{k}),'Missing frozen result: %s',paths{k});
end
methodNames = {'[32]','DPF-ZT-DMPC'};
velocityRMSE = zeros(2,2);
spacingRMSE = zeros(2,2);
for topologyIndex = 1:2
    for methodIndex = 1:2
        D = performance_loadAvailable(paths{topologyIndex,methodIndex},{ ...
            'time','velocity_error','velocity_error_history','velocityError', ...
            'spacing_error','spacing_error_history','spacingError', ...
            'attack_edge_history'});
        velocityError = rmse_getField(D,{ ...
            'velocity_error','velocity_error_history','velocityError'});
        spacingError = rmse_getField(D,{ ...
            'spacing_error','spacing_error_history','spacingError'});
        assert(size(velocityError,2) >= 15 && size(spacingError,2) >= 15, ...
            'Expected at least 15 vehicle/gap error columns in %s.', ...
            paths{topologyIndex,methodIndex});
        Evmax = max(abs(velocityError(:,1:15)),[],2);
        Edmax = max(abs(spacingError(:,1:15)),[],2);
        attackMask = any(logical(D.attack_edge_history),2);
        assert(numel(attackMask) == numel(Evmax) && ...
            numel(attackMask) == numel(Edmax), ...
            'Attack history and error histories have inconsistent lengths in %s.', ...
            paths{topologyIndex,methodIndex});
        assert(any(attackMask),'No attack-active samples found in %s.', ...
            paths{topologyIndex,methodIndex});
        assert(all(isfinite(Evmax(attackMask))) && ...
            all(isfinite(Edmax(attackMask))), ...
            'Non-finite attack-period envelope metric in %s.', ...
            paths{topologyIndex,methodIndex});
        velocityRMSE(topologyIndex,methodIndex) = ...
            sqrt(mean(Evmax(attackMask).^2));
        spacingRMSE(topologyIndex,methodIndex) = ...
            sqrt(mean(Edmax(attackMask).^2));
    end
end
Topology = categorical(["TPF";"TPF";"TPLF";"TPLF"], ...
    ["TPF","TPLF"],'Ordinal',true);
Method = string([methodNames,methodNames])';
AttackRMSEVelocity = reshape(velocityRMSE.',[],1);
AttackRMSESpacing = reshape(spacingRMSE.',[],1);
metrics = table(Topology,Method,AttackRMSEVelocity,AttackRMSESpacing);
csvPath = fullfile(literatureDir,'ZhangComparison_AttackRMSE_15veh.csv');
writetable(metrics,csvPath);
fontName = 'Times New Roman';

% Single-column publication style: designed at final IEEE column width.
axisFontSize = 22;
labelFontSize = 24;
ylabelFontSize = 23;
legendFontSize = 24;
panelFontSize = 22;
colors = [0.76 0.42 0.16; 0.12 0.52 0.34];
[velocityUpper,velocityTicks] = rmse_tidyPositiveAxis(max(velocityRMSE,[],'all'));
[spacingUpper,spacingTicks] = rmse_tidyPositiveAxis(max(spacingRMSE,[],'all'));
fig = figure('Units','centimeters','Position',[2 2 18.4 16.2], ...
    'Color','w','ToolBar','none','MenuBar','none','Renderer','painters');
set(fig,'PaperUnits','centimeters','PaperPositionMode','auto');
tl = tiledlayout(fig,2,2,'TileSpacing','loose','Padding','none');
tl.Units = 'normalized';
tl.OuterPosition = [0 0 1 1];
panelTitles = {'TPF: velocity error','TPF: spacing error', ...
    'TPLF: velocity error','TPLF: spacing error'};
legendHandles = gobjects(2,1);
for panel = 1:4
    topologyIndex = 1 + (panel > 2);
    isVelocity = mod(panel,2) == 1;
    ax = nexttile(tl,panel);
    hold(ax,'on');
    if isVelocity
        values = velocityRMSE(topologyIndex,:);
        yUpper = velocityUpper;
        yTicks = velocityTicks;
        yLabelText = '$\mathrm{RMSE}_{v,\mathrm{atk}}$ (m/s)';
    else
        values = spacingRMSE(topologyIndex,:);
        yUpper = spacingUpper;
        yTicks = spacingTicks;
        yLabelText = '$\mathrm{RMSE}_{d,\mathrm{atk}}$ (m)';
    end
    handles = gobjects(2,1);
    for methodIndex = 1:2
        handles(methodIndex) = bar(ax,methodIndex,values(methodIndex),0.58, ...
            'FaceColor',colors(methodIndex,:), ...
            'EdgeColor',[0.20 0.20 0.20],'LineWidth',2.0, ...
            'DisplayName',methodNames{methodIndex});
        text(ax,methodIndex,values(methodIndex) + 0.025*yUpper, ...
            sprintf('%.2f',values(methodIndex)), ...
            'HorizontalAlignment','center','VerticalAlignment','bottom', ...
            'FontName',fontName,'FontSize',18, ...
            'FontWeight','bold','Clipping','on');
    end
    if panel == 1
        legendHandles = handles;
    else
        set(handles,'HandleVisibility','off');
    end
    xlim(ax,[0.4 2.6]);
    xticks(ax,[]);
    ylim(ax,[0 yUpper]);
    yticks(ax,yTicks);
    ax.YTickLabel = rmse_cleanLabels(yTicks);
    ylabel(ax,yLabelText,'Interpreter','latex','FontName',fontName, ...
        'FontSize',ylabelFontSize,'FontWeight','bold');
    title(ax,panelTitles{panel},'FontName',fontName, ...
        'FontSize',labelFontSize,'FontWeight','bold');
    text(ax,0.02,0.94,sprintf('(%c)','a'+panel-1),'Units','normalized', ...
        'FontName',fontName,'FontSize',panelFontSize,'FontWeight','bold', ...
        'VerticalAlignment','top');
    set(ax,'FontName',fontName,'FontSize',axisFontSize,'FontWeight','bold', ...
        'LineWidth',2.6,'Box','off','TickDir','out', ...
        'TickLength',[0.008 0.008],'XAxisLocation','bottom', ...
        'YAxisLocation','left','XMinorTick','off','YMinorTick','off', ...
        'XMinorGrid','off','YMinorGrid','off','GridAlpha',0.12, ...
        'GridLineStyle','-','Layer','top','XGrid','off','YGrid','on');
    try
        disableDefaultInteractivity(ax);
        axtoolbar(ax,{});
        ax.Toolbar.Visible = 'off';
    catch
        axtoolbar(ax,{});
    end
end
lgd = legend(legendHandles,methodNames,'Orientation','horizontal', ...
    'NumColumns',2,'Location','northoutside','FontName',fontName, ...
    'FontSize',legendFontSize,'FontWeight','bold');
lgd.Layout.Tile = 'north';
lgd.ItemTokenSize = [24 18];
fig.UserData = struct('data_paths',{paths}, ...
    'metric','RMS of maximum whole-platoon error during attack-active samples', ...
    'csv_path',csvPath,'methods',{methodNames});
delete(findall(fig,'Type','datatip'));
try
    datacursormode(fig,'off');
catch
end
figPath = fullfile(literatureDir, ...
    'Fig_ZhangComparison_AttackRMSE_15veh.fig');
savefig(fig,figPath);
fprintf('Saved attack-period RMSE FIG: %s\n',figPath);
fprintf('Saved attack-period RMSE CSV: %s\n',csvPath);
end

function [upper,ticks] = rmse_tidyPositiveAxis(maxValue)
assert(isfinite(maxValue) && maxValue >= 0,'Invalid nonnegative axis maximum.');
target = max(1.18*maxValue,0.1);
rawStep = target/5;
base = 10^floor(log10(rawStep));
candidates = [1 2 2.5 5 10]*base;
step = candidates(find(candidates >= rawStep,1,'first'));
upper = ceil(target/step)*step;
ticks = 0:step:upper;
end

function labels = rmse_cleanLabels(values)
labels = strings(size(values));
for k = 1:numel(values)
    value = round(values(k),2);
    if abs(value-round(value)) < 1e-10
        labels(k) = sprintf('%d',round(value));
    elseif abs(10*value-round(10*value)) < 1e-10
        labels(k) = sprintf('%.1f',value);
    else
        labels(k) = sprintf('%.2f',value);
    end
end
end

function value = rmse_getField(S,names)
for k = 1:numel(names)
    if isfield(S,names{k})
        value = S.(names{k});
        return;
    end
end
error('Missing one of: %s',strjoin(names,', '));
end


function figPath = plot_mechanism()

style = FigureStyle();

% Temporal response on the same formal edge under the same attack realization.
% No simulation is run and no MAT file is modified.
% Shading denotes attacks on the target edge 15 <- 14 only.
expDir = fileparts(mfilename('fullpath'));
resultRoot = fullfile(fileparts(expDir), ...
    'results_main_comparison_15veh_tpf_tplf_directevidence');
literatureDir = fullfile(resultRoot,'LiteratureComparison_Zhang15');
sources = FigureData();

% Formal literature-comparison data only: primary-edge MainComparison attack.
paths = { ...
    fullfile(literatureDir,'TPF_Zhang_Attack.mat'), sources.tpf_proposed; ...
    fullfile(literatureDir,'TPLF_Zhang_Attack_Formal4Edge.mat'), ...
    fullfile(resultRoot,'TPLF','Attack','TPLF_Proposed_Attack.mat')};
for k = 1:numel(paths)
    assert(isfile(paths{k}),'Missing frozen result: %s',paths{k});
end
targetEdge = [15 14];
data = cell(2,2);
for topologyIndex = 1:2
    Zhang = load(paths{topologyIndex,1},'time','gamma_global_history', ...
        'attack_edge_history','scenario','topology_edges');
    DPFZT = load(paths{topologyIndex,2},'time','lambda_run_history', ...
        'attack_edge_history','scenario','topology_edges');
    mechanism_assertSameAttackRealization(Zhang,DPFZT,paths(topologyIndex,:));
    assert(ismember(targetEdge,Zhang.topology_edges,'rows') && ...
        ismember(targetEdge,DPFZT.topology_edges,'rows'), ...
        'Edge 15 <- 14 is absent from one topology result.');
    assert(isequal(size(Zhang.gamma_global_history), ...
        size(DPFZT.lambda_run_history)), ...
        'Zhang trust and DPF-ZT admission histories have incompatible sizes.');
    zEdgeIndex = find(ismember(Zhang.scenario.attack_edges,targetEdge,'rows'),1);
    dEdgeIndex = find(ismember(DPFZT.scenario.attack_edges,targetEdge,'rows'),1);
    assert(~isempty(zEdgeIndex) && ~isempty(dEdgeIndex), ...
        'Edge 15 <- 14 is not attacked in one formal result.');
    zTargetMask = logical(Zhang.attack_edge_history(:,zEdgeIndex));
    dTargetMask = logical(DPFZT.attack_edge_history(:,dEdgeIndex));
    assert(isequal(zTargetMask,dTargetMask), ...
        'Target-edge attack-active samples differ for edge 15 <- 14.');
    time = Zhang.time(:);
    assert(numel(time) == size(Zhang.attack_edge_history,1), ...
        'Time and attack history lengths differ.');
    commonTargetMask = zTargetMask;
    data{topologyIndex,1} = struct('time',time, ...
        'response',Zhang.gamma_global_history(:,15,14), ...
        'attackActive',commonTargetMask);
    data{topologyIndex,2} = struct('time',DPFZT.time(:), ...
        'response',DPFZT.lambda_run_history(:,15,14), ...
        'attackActive',commonTargetMask);
end
fontName = 'Times New Roman';

% Single-column publication style: designed at final IEEE column width.
axisFontSize = 22;
labelFontSize = 24;
legendFontSize = 24;
panelFontSize = 22;
orange = [0.76 0.42 0.16];
green = [0.12 0.52 0.34];
titles = {'TPF: [32]','TPF: DPF-ZT-DMPC', ...
    'TPLF: [32]','TPLF: DPF-ZT-DMPC'};
fig = figure('Units','centimeters','Position',[2 2 18.4 13.2], ...
    'Color','w','ToolBar','none','MenuBar','none','Renderer','painters');
set(fig,'PaperUnits','centimeters','PaperPositionMode','auto');
tl = tiledlayout(fig,2,2,'TileSpacing','loose','Padding','none');
tl.Units = 'normalized';
tl.OuterPosition = [0 0 1 1];
axesHandles = gobjects(4,1);
for panel = 1:4
    topologyIndex = 1 + (panel > 2);
    methodIndex = 1 + (mod(panel,2) == 0);
    ax = nexttile(tl,panel);
    axesHandles(panel) = ax;
    hold(ax,'on');
    t = data{topologyIndex,methodIndex}.time;
    mechanism_shadeLogicalIntervals(ax,t,data{topologyIndex,methodIndex}.attackActive);
    if methodIndex == 1
        plot(ax,t,data{topologyIndex,methodIndex}.response, ...
            'Color',orange,'LineStyle','--','LineWidth',3.0);
        yLabelText = '$\gamma_{15,14}$';
    else
        plot(ax,t,data{topologyIndex,methodIndex}.response, ...
            'Color',green,'LineStyle','-','LineWidth',4.0);
        yLabelText = '$\lambda_{15,14}^{\mathrm{run}}$';
    end
    xlim(ax,[0 18]);
    xticks(ax,[0 3 6 9 12 15 18]);
    ylim(ax,[0 1.05]);
    yticks(ax,[0 0.5 1]);
    ax.XTickLabel = style.ticks(ax.XTick);
    ax.YTickLabel = {'0','0.5','1'};
    title(ax,titles{panel},'Interpreter','none','FontName',fontName, ...
        'FontSize',labelFontSize,'FontWeight','bold');
    ylabel(ax,yLabelText,'Interpreter','latex','FontName',fontName, ...
        'FontSize',labelFontSize,'FontWeight','bold');
    if panel > 2
        xlabel(ax,'Time (s)','FontName',fontName, ...
            'FontSize',labelFontSize,'FontWeight','bold');
    end
    text(ax,0.02,0.94,sprintf('(%c)','a'+panel-1),'Units','normalized', ...
        'FontName',fontName,'FontSize',panelFontSize,'FontWeight','bold', ...
        'VerticalAlignment','top');
    set(ax,'FontName',fontName,'FontSize',axisFontSize,'FontWeight','bold', ...
        'LineWidth',2.6,'Box','off','TickDir','out', ...
        'TickLength',[0.008 0.008],'XAxisLocation','bottom', ...
        'YAxisLocation','left','XMinorTick','off','YMinorTick','off', ...
        'XMinorGrid','off','YMinorGrid','off','GridAlpha',0.12, ...
        'GridLineStyle','-','Layer','top');
    grid(ax,'on');
    try
        disableDefaultInteractivity(ax);
        axtoolbar(ax,{});
        ax.Toolbar.Visible = 'off';
    catch
        axtoolbar(ax,{});
    end
end
hLegZhang = plot(axesHandles(2),nan,nan,'--','Color',orange,'LineWidth',3.0);
hLegDPF = plot(axesHandles(2),nan,nan,'-','Color',green,'LineWidth',4.0);
hLegAttack = patch(axesHandles(2),[0 1 1 0],[0 0 1 1],[0.88 0.76 0.76],'EdgeColor','none','FaceAlpha',0.30);
lgd = legend(axesHandles(2),[hLegZhang hLegDPF hLegAttack], ...
    {'[32]','DPF-ZT-DMPC','Attack interval'}, ...
    'Interpreter','none','FontName',fontName,'FontSize',legendFontSize, ...
    'FontWeight','bold','Orientation','horizontal','NumColumns',3);
lgd.Layout.Tile = 'north';
lgd.ItemTokenSize = [24 18];
fig.UserData = struct('data_paths',{paths},'edge',targetEdge, ...
    'description',['Temporal responses of the global trust in [32] and the ' ...
    'proposed running admission factor on the same attacked communication edge.'], ...
    'attack_shading_semantics','active intervals of edge 15<-14 only');
delete(findall(fig,'Type','datatip'));
try
    datacursormode(fig,'off');
catch
end
figPath = fullfile(literatureDir, ...
    'Fig_Zhang_vs_DPFZT_MechanismResponse_15veh.fig');
savefig(fig,figPath);
fprintf('Saved mechanism-response FIG: %s\n',figPath);
end

function mechanism_assertSameAttackRealization(A,B,pathPair)
assert(isfield(A,'scenario') && isfield(B,'scenario') && ...
    isfield(A.scenario,'attack_edges') && ...
    isfield(B.scenario,'attack_edges'), ...
    'Missing attack-edge metadata.');
edgesA = A.scenario.attack_edges;
edgesB = B.scenario.attack_edges;
assert(isequal(edgesA,edgesB), ...
    ['Cannot generate a fair mechanism-response panel. The formal MATs ' ...
    'do not use the same attack-edge set/order:\n  %s\n  %s'], ...
    pathPair{1},pathPair{2});
assert(isequal(size(A.attack_edge_history),size(B.attack_edge_history)), ...
    'Attack histories have incompatible dimensions.');
assert(isequal(logical(A.attack_edge_history),logical(B.attack_edge_history)), ...
    'Attack-active samples differ between frozen method results.');
assert(numel(A.time) == numel(B.time) && ...
    max(abs(A.time(:)-B.time(:))) < 1e-12, ...
    'Time grids differ between frozen method results.');
end

function mechanism_shadeLogicalIntervals(ax,t,active)
active = logical(active(:));
t = t(:);
assert(numel(active)==numel(t),'Attack mask and time grid have different lengths.');
if ~any(active)
    return;
end
starts = find(diff([false;active]) == 1);
ends = find(diff([active;false]) == -1);
dt = median(diff(t));
for k = 1:numel(starts)
    x1 = t(starts(k));
    x2 = t(ends(k)) + dt;
    patch(ax,[x1 x2 x2 x1],[-1e6 -1e6 1e6 1e6], ...
        [0.88 0.76 0.76],'FaceAlpha',0.30,'EdgeColor','none', ...
        'HandleVisibility','off');
end
end
