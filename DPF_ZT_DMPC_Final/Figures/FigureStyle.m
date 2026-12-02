function style = FigureStyle()

% Shared publication operations; each handle preserves its own small interface.
style = struct('ticks',@clean_tick_labels,'labels',@emphasize_ylabels_15veh, ...
    'interactions',@sanitize_figure_interactions_15veh, ...
    'shade',@ShadeTypedAttackIntervals);
end

function labels = clean_tick_labels(values)

% Format ordinary paper-figure ticks with at most one decimal place.
values = round(values,1);
labels = strings(size(values));
for k = 1:numel(values)
    if abs(values(k)-round(values(k)))<1e-10
        labels(k) = sprintf('%d',round(values(k)));
    else
        labels(k) = sprintf('%.1f',values(k));
    end
end
end

function emphasize_ylabels_15veh(fig,deltaPt)

% Increase axes x/y label sizes while preserving text and interpreters.
if nargin < 2
    deltaPt = 2;
end
assert(isscalar(deltaPt) && isfinite(deltaPt), ...
    'ylabel font-size increment must be a finite scalar.');
assert(isgraphics(fig,'figure'), ...
    'Input must be a valid MATLAB figure handle.');
axesHandles = findall(fig,'Type','axes');
for k = 1:numel(axesHandles)
    labels = [axesHandles(k).XLabel axesHandles(k).YLabel];
    for labelIndex = 1:numel(labels)
        axisLabel = labels(labelIndex);
        if isgraphics(axisLabel,'text')
            currentSize = axisLabel.FontSize;
            axisLabel.FontSize = currentSize + deltaPt;
            axisLabel.FontWeight = 'bold';
        end
    end
end
end

function sanitize_figure_interactions_15veh(fig)

% Remove interactive UI artifacts before saving a publication FIG.
assert(isgraphics(fig,'figure'),'Input must be a valid figure handle.');
try
    datacursormode(fig,'off');
catch
end
tipObjects = findall(fig,'Type','datatip');
for k = 1:numel(tipObjects)
    if isgraphics(tipObjects(k))
        delete(tipObjects(k));
    end
end
try
    classTips = findall(fig,'-isa','matlab.graphics.datatip.DataTip');
    for k = 1:numel(classTips)
        if isgraphics(classTips(k))
            delete(classTips(k));
        end
    end
catch
end
axesHandles = findall(fig,'Type','axes');
for k = 1:numel(axesHandles)
    ax = axesHandles(k);
    try
        disableDefaultInteractivity(ax);
    catch
    end
    try
        toolbarHandle = axtoolbar(ax,{});
        toolbarHandle.Visible = 'off';
    catch
        try
            ax.Toolbar.Visible = 'off';
        catch
        end
    end
end
brushObjects = findall(fig,'-property','BrushData');
for k = 1:numel(brushObjects)
    try
        brushObjects(k).BrushData = [];
    catch
    end
end
set(fig,'ToolBar','none','MenuBar','none');
figureToolbars = findall(fig,'Type','uitoolbar');
if ~isempty(figureToolbars)
    set(figureToolbars,'Visible','off');
end
end

function [fdiColor,lossColor] = ShadeTypedAttackIntervals(ax,t,effectiveHistory)

% Draw actual scheduled FDI and packet-loss union intervals behind data.
fdiColor=[0.88 0.76 0.76];
lossColor=[0.86 0.82 0.68];
assert(size(effectiveHistory,1)==numel(t), ...
    'Effective attack type history/time mismatch.');
shadeClass(ax,t,any(string(effectiveHistory)=="mixed",2),fdiColor,0.30);
shadeClass(ax,t,any(string(effectiveHistory)=="packet_loss",2),lossColor,0.36);
end

function shadeClass(ax,t,mask,color,faceAlpha)
t=t(:);
mask=logical(mask(:));
transitions=diff([false;mask;false]);
starts=find(transitions==1);
stops=find(transitions==-1)-1;
yl=ylim(ax);
dt=median(diff(t));
for kk=1:numel(starts)
    x1=t(starts(kk));
    x2=min(t(stops(kk))+dt,t(end));
    patch(ax,[x1 x2 x2 x1],[yl(1) yl(1) yl(2) yl(2)],color, ...
        'EdgeColor','none','FaceAlpha',faceAlpha,'HandleVisibility','off');
end
end
