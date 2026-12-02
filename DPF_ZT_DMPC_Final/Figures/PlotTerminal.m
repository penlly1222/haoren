function varargout = PlotTerminal(kind,varargin)

% Draw one publication figure from this group using its original data and style.
switch lower(string(kind))
    case "controlled"
        plot_controlled(varargin{:});
    case "coordination"
        plot_coordination(varargin{:});
    otherwise
        error('Figures:UnknownKind','Unknown PlotTerminal figure: %s',string(kind));
end
end

function plot_controlled

style = FigureStyle();

% Vehicle-level terminal controlled use under staggered TPLF attacks.
% The plotted quantities are aggregate deviations from the saved safe
% aggregate; no terminal target is reconstructed from admission factors.
sources = FigureData();
matPath = sources.tplf_terminal;
assert(strcmp(matPath,sources.tplf_admission), ...
    'Terminal and admission figures must use the same TPLF Proposed MAT.');
D = load(matPath);
figureDir = sources.figure_dir;
if ~exist(figureDir,'dir')
    mkdir(figureDir);
end
required = {
'terminal_original_aggregate_history'
'terminal_safe_aggregate_history'
'terminal_trust_aggregate_raw_history'
'terminal_applied_history'
'terminal_projection_used_history'
'scenario'
'attack_edge_history'
'time'
};
for k = 1:numel(required)
    assert(isfield(D,required{k}),'Missing required field: %s',required{k});
end
receivers = [3 7 11 15];
primaryEdges = [3 2;7 6;11 10;15 14];
secondaryEdges = [3 1;7 5;11 9;15 13];
assert(all(ismember(primaryEdges,D.scenario.attack_edges,'rows')) && ...
    all(ismember(secondaryEdges,D.scenario.attack_edges,'rows')), ...
    'The staggered scenario does not contain all eight required edges.');
assert(strcmp(matPath,sources.tplf_proposed), ...
    'Terminal figure is not using the authoritative staggered Proposed MAT.');
t = D.time(:);
validRows = 2:numel(t);
aggregateFields = {
'terminal_original_aggregate_history'
'terminal_safe_aggregate_history'
'terminal_trust_aggregate_raw_history'
'terminal_applied_history'
};
for k = 1:numel(aggregateFields)
    values = D.(aggregateFields{k})(:,receivers,1:2);

    % The simulation logs terminal aggregates from the first control update
    % at t=0.1 s. Preserve the unrecorded t=0 NaN row rather than replacing it.
    assert(all(isnan(values(1,:,:)),'all') && ...
        all(isfinite(values(validRows,:,:)),'all'), ...
        '%s must be finite at every logged control instant.',aggregateFields{k});
end
projectionUsed = D.terminal_projection_used_history(:,receivers);
assert(~any(projectionUsed(:)), ...
    'Unexpected terminal projection in selected mechanism cases.');
ztAggregate = D.terminal_trust_aggregate_raw_history(:,receivers,1:2);
appliedAggregate = D.terminal_applied_history(:,receivers,1:2);
aggregateDifference = abs(ztAggregate-appliedAggregate);
finiteMask = isfinite(aggregateDifference);
maxAggregateDifference = max(aggregateDifference(finiteMask));
assert(maxAggregateDifference<1e-10, ...
    'ZT aggregate and actually applied terminal target differ.');
fprintf('Maximum |ZT aggregate - applied target| = %.17g\n', ...
    maxAggregateDifference);
originalAggregate = D.terminal_original_aggregate_history(:,receivers,1:2);
safeAggregate = D.terminal_safe_aggregate_history(:,receivers,1:2);
appliedAggregate = D.terminal_applied_history(:,receivers,1:2);
originalDeviation = originalAggregate-safeAggregate;
appliedDeviation = appliedAggregate-safeAggregate;
primaryActive = false(numel(t),numel(receivers));
secondaryActive = false(numel(t),numel(receivers));
expectedPrimary = {
[2.8 3.7;7.0 7.8]
[3.5 4.4;8.6 9.5]
[3.0 3.9;8.0 9.0]
[4.0 4.9;7.2 8.1]
};
expectedSecondary = {
[4.3 5.2;8.5 9.3]
[5.0 5.9;10.1 11.0]
[4.5 5.4;9.5 10.5]
[5.5 6.4;8.7 9.6]
};
for row = 1:numel(receivers)
    primaryActive(:,row) = controlled_validatedEdgeActivity( ...
        D,t,primaryEdges(row,:),expectedPrimary{row});
    secondaryActive(:,row) = controlled_validatedEdgeActivity( ...
        D,t,secondaryEdges(row,:),expectedSecondary{row});
end
positionData = [reshape(originalDeviation(:,:,1),[],1); ...
    reshape(appliedDeviation(:,:,1),[],1)];
velocityData = [reshape(originalDeviation(:,:,2),[],1); ...
    reshape(appliedDeviation(:,:,2),[],1)];
positionLimit = 3;
velocityLimit = 1.5;
assert(max(abs(positionData),[],'omitnan')<=positionLimit, ...
    'Clean terminal-position axis would clip plotted data.');
assert(max(abs(velocityData),[],'omitnan')<=velocityLimit, ...
    'Clean terminal-velocity axis would clip plotted data.');

% Attack-active sanity values are reported but never used to alter curves.
peakValues = zeros(numel(receivers),4);
for row = 1:numel(receivers)
    active = primaryActive(:,row)|secondaryActive(:,row);
    dpOriginal = originalDeviation(:,row,1);
    dpApplied = appliedDeviation(:,row,1);
    dvOriginal = originalDeviation(:,row,2);
    dvApplied = appliedDeviation(:,row,2);
    peakValues(row,:) = [ ...
        max(abs(dpOriginal(active)),[],'omitnan'), ...
        max(abs(dpApplied(active)),[],'omitnan'), ...
        max(abs(dvOriginal(active)),[],'omitnan'), ...
        max(abs(dvApplied(active)),[],'omitnan')];
    assert(all(isfinite(peakValues(row,:))) && ...
        peakValues(row,1)>peakValues(row,2) && ...
        peakValues(row,3)>peakValues(row,4), ...
        'Attack-active aggregate deviations are not interpretable for V%d.', ...
        receivers(row));
    fprintf(['V%d attack-active peaks: |dp_original|=%.12g, ' ...
        '|dp_applied|=%.12g, |dv_original|=%.12g, |dv_applied|=%.12g\n'], ...
        receivers(row),peakValues(row,1),peakValues(row,2), ...
        peakValues(row,3),peakValues(row,4));
end
fontName = 'Times New Roman';

% Single-column publication style: designed at final IEEE column width.
axisFontSize = 22;
labelFontSize = 24;
legendFontSize = 24;
panelFontSize = 22;
originalLineWidth = 2.8;
ztLineWidth = 4.0;
referenceLineWidth = 2.2;
colors = struct('original',[0.10 0.35 0.65], ...
    'reference',[0.62 0.62 0.62],'zt',[0.10 0.55 0.32]);
panelLetters = {'(a)','(b)';'(c)','(d)';'(e)','(f)';'(g)','(h)'};
fig = figure('Units','centimeters','Position',[2 2 18.6 18.0], ...
    'Color','w','Renderer','painters','ToolBar','none','MenuBar','none');
set(fig,'PaperUnits','centimeters','PaperPositionMode','auto');
tl = tiledlayout(fig,4,2,'TileSpacing','loose','Padding','none');
tl.Units = 'normalized';
tl.OuterPosition = [0 0 1 1];
axesHandles = gobjects(4,2);
legendHandles = gobjects(1,3);
for row = 1:numel(receivers)
    for state = 1:2
        tileIndex = (row-1)*2+state;
        ax = nexttile(tl,tileIndex);
        axesHandles(row,state) = ax;
        hold(ax,'on');
        xlim(ax,[2.5 11.2]);
        xticks(ax,[3 5 7 9 11]);
        xticklabels(ax,style.ticks(ax.XTick));
        if state==1
            ylim(ax,[-positionLimit positionLimit]);
            yticks(ax,[-3 -1.5 0 1.5 3]);
        else
            ylim(ax,[-velocityLimit velocityLimit]);
            yticks(ax,[-1.5 -0.5 0 0.5 1.5]);
        end
        yticklabels(ax,style.ticks(ax.YTick));
        controlled_shadeLogicalIntervals(ax,t,primaryActive(:,row), ...
            [0.88 0.76 0.76],0.30);
        controlled_shadeLogicalIntervals(ax,t,secondaryActive(:,row), ...
            [0.88 0.76 0.76],0.30);
        hOriginal = plot(ax,t,originalDeviation(:,row,state),'-', ...
            'Color',colors.original,'LineWidth',originalLineWidth, ...
            'DisplayName','Original aggregate');
        hReference = yline(ax,0,'--','Color',colors.reference, ...
            'LineWidth',referenceLineWidth,'DisplayName','Safe reference');
        hZT = plot(ax,t,appliedDeviation(:,row,state),'-', ...
            'Color',colors.zt,'LineWidth',ztLineWidth, ...
            'DisplayName','ZT-authorized aggregate');
        if row==1 && state==2
            legendHandles = [hOriginal hReference hZT];
        end
        if state==1
            ylabel(ax, ...
                '$\mathbf{\Delta p}_{\scriptscriptstyle \mathbf{T}}\;(\mathbf{m})$', ...
                'Interpreter','latex','FontSize',labelFontSize);
        else
            ylabel(ax, ...
                '$\mathbf{\Delta v}_{\scriptscriptstyle \mathbf{T}}\;(\mathbf{m/s})$', ...
                'Interpreter','latex','FontSize',labelFontSize);
        end
        if row<numel(receivers)
            ax.XTickLabel = [];
        else
            xlabel(ax,'\textbf{Time (s)}','Interpreter','latex', ...
                'FontSize',labelFontSize);
        end
        if row==1 && state==1
            title(ax,'Terminal position','Interpreter','latex', ...
                'FontWeight','normal','FontName',fontName, ...
                'FontSize',labelFontSize);
        elseif row==1 && state==2
            title(ax,'Terminal velocity','Interpreter','latex', ...
                'FontWeight','normal','FontName',fontName, ...
                'FontSize',labelFontSize);
        end
        panelText = sprintf('%s $V_{%d}$',panelLetters{row,state},receivers(row));
        text(ax,0.01,0.95,panelText,'Units','normalized', ...
            'FontWeight','bold','FontName',fontName,'FontSize',panelFontSize, ...
            'VerticalAlignment','top','Interpreter','latex');
        controlled_styleAxis(ax,fontName,axisFontSize);
    end
end
lgd = legend(axesHandles(1,2),legendHandles, ...
    {'Original aggregate','Safe reference','ZT-authorized aggregate'}, ...
    'Interpreter','latex','FontName',fontName,'FontSize',legendFontSize, ...
    'FontWeight','bold','Orientation','horizontal','NumColumns',3);
lgd.Layout.Tile = 'north';
lgd.ItemTokenSize = [24 18];
fig.UserData = struct('data_path',matPath,'receivers',receivers, ...
    'primary_edges',primaryEdges,'secondary_edges',secondaryEdges, ...
    'quantity','vehicle-level terminal aggregate deviation', ...
    'reference','terminal_safe_aggregate_history', ...
    'max_zt_applied_difference',maxAggregateDifference, ...
    'attack_active_peak_values',peakValues);
style.labels(fig,2);
style.interactions(fig);
savefig(fig,fullfile(figureDir,'Fig6_TerminalControlledUse_15veh.fig'));
close(fig);
end

function active = controlled_validatedEdgeActivity(D,t,edge,expectedIntervals)
idx = find(all(D.scenario.attack_edges==edge,2),1);
assert(~isempty(idx),'Missing attack edge %d<-%d.',edge(1),edge(2));
pulse = D.scenario.attack_pulses(idx);
intervals = [pulse.start_time(:) pulse.end_time(:)];
assert(max(abs(intervals(:)-expectedIntervals(:)))<1e-10, ...
    'Attack metadata mismatch for edge %d<-%d.',edge(1),edge(2));
active = logical(D.attack_edge_history(:,idx));
expectedActive = false(size(t));
for pp = 1:size(intervals,1)
    expectedActive = expectedActive | ...
        (t>=intervals(pp,1)-1e-10 & t<intervals(pp,2)-1e-10);
end
assert(isequal(active,expectedActive), ...
    'Attack history violates [start,end) for edge %d<-%d.',edge(1),edge(2));
end

function controlled_styleAxis(ax,fontName,fontSize)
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

function controlled_shadeLogicalIntervals(ax,t,active,faceColor,faceAlpha)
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
    patch(ax,[x1 x2 x2 x1],[yl(1) yl(1) yl(2) yl(2)],faceColor, ...
        'EdgeColor','none','FaceAlpha',faceAlpha,'HandleVisibility','off');
end
end

function plot_coordination

style = FigureStyle();

% Whole-platoon absolute applied terminal coordination under staggered
% TPLF attacks. Position is read directly from the saved terminal equality
% target; no terminal quantity is reconstructed.
sources = FigureData();
matPath = sources.tplf_terminal;
assert(strcmp(matPath,sources.tplf_admission), ...
    'Terminal coordination preview and admission figure must use the same MAT.');
[~,matName,matExt] = fileparts(matPath);
assert(strcmp([matName matExt],'TPLF_Proposed_StaggeredDualEdgeAttack.mat'), ...
    'Terminal coordination must use the staggered dual-edge Proposed MAT.');
D = load(matPath);
required = {
'terminal_applied_history'
'attack_edge_history'
'scenario'
'topology_edges'
'time'
'd'
'Num_veh'
'Np'
'Tim_step'
};
for k = 1:numel(required)
    assert(isfield(D,required{k}),'Missing required field: %s',required{k});
end
assert(D.Num_veh==15,'Expected Num_veh=15.');
assert(D.Np==20,'Expected Np=20.');
assert(abs(D.Tim_step-0.1)<1e-12,'Expected Tim_step=0.1 s.');
assert(size(D.terminal_applied_history,2)==15, ...
    'terminal_applied_history must contain 15 vehicles.');
assert(size(D.terminal_applied_history,3)>=1, ...
    'terminal_applied_history must contain the position state.');
t = D.time(:);
assert(size(D.terminal_applied_history,1)==numel(t), ...
    'Terminal history and time grid lengths differ.');
assert(size(D.attack_edge_history,1)==numel(t), ...
    'Attack history and time grid lengths differ.');
assert(size(D.attack_edge_history,2)==size(D.scenario.attack_edges,1), ...
    'Attack history columns do not match scenario edge identities.');
Pterm = squeeze(D.terminal_applied_history(:,:,1));
assert(isequal(size(Pterm),[numel(t) 15]), ...
    'Terminal position array must be numel(time)-by-15.');

% The first row is an intentionally unrecorded t=0 placeholder. Preserve it
% as NaN; every actual logged control instant must be finite.
assert(all(isnan(Pterm(1,:))) && ...
    all(isfinite(Pterm(2:end,:)),'all'), ...
    'Terminal positions must be finite at every logged control instant.');
attackedReceivers = [3 7 11 15];
primaryEdges = [3 2;7 6;11 10;15 14];
secondaryEdges = [3 1;7 5;11 9;15 13];
assert(all(ismember(primaryEdges,D.scenario.attack_edges,'rows')) && ...
    all(ismember(secondaryEdges,D.scenario.attack_edges,'rows')), ...
    'The scenario does not contain all eight staggered attack edges.');
assert(all(ismember(primaryEdges,D.topology_edges,'rows')) && ...
    all(ismember(secondaryEdges,D.topology_edges,'rows')), ...
    'The TPLF topology does not contain all eight plotted attack edges.');
expectedPrimary = {
[2.8 3.7;7.0 7.8]
[3.5 4.4;8.6 9.5]
[3.0 3.9;8.0 9.0]
[4.0 4.9;7.2 8.1]
};
expectedSecondary = {
[4.3 5.2;8.5 9.3]
[5.0 5.9;10.1 11.0]
[4.5 5.4;9.5 10.5]
[5.5 6.4;8.7 9.6]
};
primaryActiveByEdge = false(numel(t),size(primaryEdges,1));
secondaryActiveByEdge = false(numel(t),size(secondaryEdges,1));
for row = 1:size(primaryEdges,1)
    primaryActiveByEdge(:,row) = coordination_validatedEdgeActivity( ...
        D,t,primaryEdges(row,:),expectedPrimary{row});
    secondaryActiveByEdge(:,row) = coordination_validatedEdgeActivity( ...
        D,t,secondaryEdges(row,:),expectedSecondary{row});
end
primaryActive = any(primaryActiveByEdge,2);
secondaryActive = any(secondaryActiveByEdge,2);
positionSpread = max(Pterm,[],2,'omitnan') - ...
    min(Pterm,[],2,'omitnan');
fprintf('Final absolute terminal-position spread = %.12g m\n', ...
    positionSpread(end));
finiteP = Pterm(isfinite(Pterm));
assert(~isempty(finiteP), ...
    'No finite terminal coordination data are available.');
positionLimits = [-220 300];
positionTicks = [-200 -100 0 100 200 300];
fontName = 'Times New Roman';

% Single-column publication style: designed at final IEEE column width.
axisFontSize = 22;
labelFontSize = 24;
legendFontSize = 24;
titleFontSize = 24;
normalColor = [0.68 0.82 0.94];
attackedColor = [0.08 0.30 0.62];
normalLineWidth = 2.5;
attackedLineWidth = 3.6;
figureDir = sources.figure_dir;
if ~exist(figureDir,'dir')
    mkdir(figureDir);
end
fig = figure('Units','centimeters','Position',[2 2 18.2 9.0], ...
    'Color','w','Renderer','painters','ToolBar','none','MenuBar','none');
set(fig,'PaperUnits','centimeters','PaperPositionMode','auto');
axPosition = axes('Parent',fig);
set(axPosition,'Units','normalized','Position',[0.085 0.15 0.895 0.74]);
hold(axPosition,'on');
xlim(axPosition,[0 12]);
ylim(axPosition,positionLimits);
yticks(axPosition,positionTicks);
yticklabels(axPosition,style.ticks(axPosition.YTick));
coordination_shadeLogicalIntervals(axPosition,t,primaryActive,[0.88 0.76 0.76],0.30);
coordination_shadeLogicalIntervals(axPosition,t,secondaryActive,[0.88 0.76 0.76],0.30);
[hNormal,hAttack] = coordination_plotVehicleFamilies(axPosition,t,Pterm, ...
    attackedReceivers,normalColor,attackedColor, ...
    normalLineWidth,attackedLineWidth);
ylabel(axPosition,'\textbf{Terminal position (m)}', ...
    'Interpreter','latex','FontSize',labelFontSize);
xlabel(axPosition,'\textbf{Time (s)}','Interpreter','latex', ...
    'FontSize',labelFontSize);
title(axPosition,'Terminal position coordination','Interpreter','latex', ...
    'FontWeight','normal','FontName',fontName,'FontSize',titleFontSize);
lgd = legend(axPosition,[hNormal hAttack], ...
    {'Other vehicles','Attacked receivers'}, ...
    'Interpreter','latex','FontName',fontName,'FontSize',legendFontSize, ...
    'FontWeight','bold','Location','northoutside', ...
    'Orientation','horizontal','NumColumns',2);
lgd.ItemTokenSize = [24 18];
controlled_styleAxis(axPosition,fontName,axisFontSize);
drawnow;
axesPosition = [0.085 0.15 0.895 0.74];
set(axPosition,'Units','normalized','Position',axesPosition);
set(lgd,'Units','normalized');
legendPosition = lgd.Position;
legendPosition(1) = axesPosition(1)+(axesPosition(3)-legendPosition(3))/2;
legendPosition(2) = min(0.985-legendPosition(4), ...
    axesPosition(2)+axesPosition(4)+0.075);
lgd.Position = legendPosition;
xticks(axPosition,[0 3 6 9 12]);
xticklabels(axPosition,style.ticks(axPosition.XTick));
fig.UserData = struct('data_path',matPath, ...
    'quantity','whole-platoon applied terminal position coordination', ...
    'attacked_receivers',attackedReceivers, ...
    'primary_edges',primaryEdges, ...
    'secondary_edges',secondaryEdges);
style.labels(fig,2);
style.interactions(fig);
savefig(fig,fullfile(figureDir,'Fig_TerminalCoordination_15veh_Preview.fig'));
close(fig);
end

function [hNormal,hAttack] = coordination_plotVehicleFamilies(ax,t,data, ...
    attackedReceivers,normalColor,attackedColor, ...
    normalLineWidth,attackedLineWidth)
hNormal = gobjects(1);
hAttack = gobjects(1);
normalVehicles = setdiff(1:size(data,2),attackedReceivers,'stable');
for veh = normalVehicles
    visibility = 'off';
    displayName = '';
    if veh==normalVehicles(1)
        visibility = 'on';
        displayName = 'Other vehicles';
    end
    h = plot(ax,t,data(:,veh),'-','Color',normalColor, ...
        'LineWidth',normalLineWidth,'HandleVisibility',visibility, ...
        'DisplayName',displayName);
    if veh==normalVehicles(1)
        hNormal = h;
    end
end
for veh = attackedReceivers
    visibility = 'off';
    displayName = '';
    if veh==attackedReceivers(1)
        visibility = 'on';
        displayName = 'Attacked receivers';
    end
    h = plot(ax,t,data(:,veh),'-','Color',attackedColor, ...
        'LineWidth',attackedLineWidth,'HandleVisibility',visibility, ...
        'DisplayName',displayName);
    if veh==attackedReceivers(1)
        hAttack = h;
    end
end
end

function active = coordination_validatedEdgeActivity(D,t,edge,expectedIntervals)
idx = find(all(D.scenario.attack_edges==edge,2));
assert(isscalar(idx),'Expected one scenario entry for edge %d<-%d.', ...
    edge(1),edge(2));
pulse = D.scenario.attack_pulses(idx);
intervals = [pulse.start_time(:) pulse.end_time(:)];
assert(isequal(size(intervals),size(expectedIntervals)) && ...
    max(abs(intervals(:)-expectedIntervals(:)))<1e-10, ...
    'Attack metadata mismatch for edge %d<-%d.',edge(1),edge(2));
active = logical(D.attack_edge_history(:,idx));
expectedActive = false(size(t));
for pp = 1:size(intervals,1)
    expectedActive = expectedActive | ...
        (t>=intervals(pp,1)-1e-10 & t<intervals(pp,2)-1e-10);
end
assert(isequal(active,expectedActive), ...
    'Attack history violates [start,end) for edge %d<-%d.',edge(1),edge(2));
end

function coordination_shadeLogicalIntervals(ax,t,active,faceColor,faceAlpha)
active = logical(active(:));
t = t(:);
transitions = diff([false;active;false]);
starts = find(transitions==1);
stops = find(transitions==-1)-1;
limits = ylim(ax);
dt = median(diff(t));
for k = 1:numel(starts)
    x1 = t(starts(k));
    x2 = min(t(stops(k))+dt,t(end));
    patch(ax,[x1 x2 x2 x1],[limits(1) limits(1) limits(2) limits(2)], ...
        faceColor,'EdgeColor','none','FaceAlpha',faceAlpha, ...
        'HandleVisibility','off');
end
end

