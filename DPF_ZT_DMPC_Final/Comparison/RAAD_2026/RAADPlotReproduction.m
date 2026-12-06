function channelTable = RAADPlotReproduction(outDir,cfg,raad,cv,scale)
% Render the four figure deliverables from the simulated trajectories.
powers = [-20 0 20 23];
distance = (0:1000).';
p = RAADChannelSuccessProb(distance,cfg.channel,powers);
anchors = cfg.channel.anchorMeters.';
atAnchor = RAADChannelSuccessProb(anchors,cfg.channel,powers);
target = cfg.channel.anchorProbability.';
channelTable = table(anchors,atAnchor(:,1),atAnchor(:,2),atAnchor(:,3),atAnchor(:,4),target, ...
    abs(atAnchor(:,4)-target),'VariableNames',{'Distance_m','P_Neg20dBm','P_0dBm','P_20dBm','P_23dBm', ...
    'SpecifiedAnchor23dBm','AbsoluteError'});
% Approximate readings from p. 2809, kept separate from the specified fit anchors.
readFromFig6 = [1 1 1 1; .34 .69 .92 .95; .19 .46 .81 .85; .10 .28 .61 .66; ...
    .07 .20 .48 .54; .05 .15 .39 .44; .04 .12 .33 .38];
channelTable = [channelTable,array2table(readFromFig6,'VariableNames', ...
    {'Fig6Approx_Neg20dBm','Fig6Approx_0dBm','Fig6Approx_20dBm','Fig6Approx_23dBm'})];
channelTable.DistanceMonotone = repmat(all(diff(p,1,1)<0,'all'),height(channelTable),1);
channelTable.PowerMonotone = repmat(all(diff(p(2:end,:),1,2)>0,'all'),height(channelTable),1);
writetable(channelTable,fullfile(outDir,'Channel_Fig6_Calibration.csv'));
colors = [105 105 105;191 71 61;39 105 161;39 131 106]/255;
fig = new_figure(18,11);
clean = onCleanup(@() close(fig));
ax = axes(fig); hold(ax,'on');
styles = {':','--','-.','-'};
for k=1:numel(powers)
    plot(ax,distance,p(:,k),styles{k},'Color',colors(k,:),'LineWidth',1.8, ...
        'DisplayName',sprintf('%d dBm',powers(k)));
end
plot(ax,anchors,target,'o','Color',colors(4,:),'MarkerFaceColor','white', ...
    'LineWidth',1.2,'DisplayName','23 dBm reference points');
xlabel(ax,'Communication distance (m)'); ylabel(ax,'Success probability');
xlim(ax,[0 1000]); ylim(ax,[0 1.02]);
format_axis(ax);
legend(ax,'Location','northeast','Box','off');
export_figure(fig,fullfile(outDir,'Fig_Repro_Fig6_ChannelReliability.png'),'Resolution',300);
export_figure(fig,fullfile(outDir,'Fig_Repro_Fig6_ChannelReliability.pdf'),'ContentType','vector');
clear clean
plot_tracking(raad,fullfile(outDir,'Fig_Repro_Fig7_RAAD.png'));
plot_tracking(cv,fullfile(outDir,'Fig_Repro_Fig8_CV.png'));
plot_scale(scale,fullfile(outDir,'Fig_Repro_Fig13_Scalability30.png'));
end

function plot_tracking(S,file)
t = S.time;
n = S.config.nFollowers;
ed = S.Position(:,1)-S.Position(:,2:end)-S.config.dDes*(1:n);
fig = new_figure(24,18); clean = onCleanup(@() close(fig));
layout = tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
names = ["(a) Velocity","(b) Leader-referenced spacing error","(c) Acceleration","(d) Position"];
units = ["Velocity (m/s)","Spacing error (m)","Acceleration (m/s^2)","Position (m)"];
signals = {S.Velocity,ed,S.Acc,S.Position};
colors = parula(n+2);
for j=1:4
    ax = nexttile(layout); hold(ax,'on');
    values = signals{j};
    if j==2, ids = 1:n; else, ids = 0:n; end
    h = gobjects(1,numel(ids));
    for k=1:numel(ids)
        h(k)=vehicle_curve(ax,t,values(:,k),ids(k),colors(ids(k)+1,:));
    end
    if j==1
        L = legend(ax,h,'NumColumns',min(n+1,8),'Box','off');
        L.Layout.Tile = 'north';
    end
    title(ax,names(j),'FontWeight','normal'); ylabel(ax,units(j)); xlabel(ax,'Time (s)');
    xlim(ax,[0 t(end)]); ylim(ax,'padded'); format_axis(ax);
end
export_figure(fig,file,'Resolution',300);
end

function plot_scale(S,file)
t = S.time;
n = S.config.nFollowers;
ed = S.Position(:,1)-S.Position(:,2:end)-S.config.dDes*(1:n);
ev = S.Velocity(:,end)-S.Velocity(:,1);
ids = [0,3:3:n];
colors = parula(numel(ids)+1);
fig = new_figure(31,18); clean = onCleanup(@() close(fig));
layout = tiledlayout(fig,2,3,'TileSpacing','compact','Padding','compact');
values = {S.Velocity,S.Acc,S.Position};
titles = ["(a) Velocity","(b) Acceleration","(c) Position", ...
    "(d) Spacing error after 5 s","(e) Vehicle 30 spacing error","(f) Vehicle 30 velocity error"];
units = ["Velocity (m/s)","Acceleration (m/s^2)","Position (m)", ...
    "Spacing error (m)","Spacing error (m)","Velocity error (m/s)"];
for k=1:6
    ax = nexttile(layout); hold(ax,'on');
    if k<=3
        h = gobjects(1,numel(ids));
        for j=1:numel(ids)
            h(j)=vehicle_curve(ax,t,values{k}(:,ids(j)+1),ids(j),colors(j,:));
        end
        if k==1
            L = legend(ax,h,'NumColumns',numel(ids),'Box','off');
            L.Layout.Tile = 'north';
        end
    elseif k==4
        window = t>=5;
        boxchart(ax,repelem(ids(2:end).',nnz(window)),reshape(ed(window,ids(2:end)),[],1), ...
            'BoxFaceColor',[.20 .44 .64]);
        xticks(ax,ids(2:end));
    else
        if k==5, series = ed(:,end); bound = .5; else, series = ev; bound = .6; end
        tTail = max(0,t(end)-10);
        patch(ax,[tTail t(end) t(end) tTail],bound*[-1 -1 1 1],[.78 .88 .82], ...
            'EdgeColor','none','FaceAlpha',.6);
        plot(ax,t,series,'Color',[.14 .33 .57],'LineWidth',1.4);
        yline(ax,0,':','Color',[.4 .4 .4]);
        amplitude = max(series)-min(series);
        ylim(ax,[min([series;-bound]),max([series;bound])]+[-1 1]*max(.05,.04*amplitude));
    end
    title(ax,titles(k),'FontWeight','normal'); ylabel(ax,units(k));
    if k==4
        xlabel(ax,'Vehicle');
    else
        xlim(ax,[0 t(end)]); xlabel(ax,'Time (s)');
    end
    if k<=4, ylim(ax,'padded'); end
    format_axis(ax);
end
export_figure(fig,file,'Resolution',300);
end

function h = vehicle_curve(ax,t,y,id,color)
if id==0, style = '--'; color = [.16 .16 .16]; else, style = '-'; end
h=plot(ax,t,y,style,'Color',color,'LineWidth',1.2,'DisplayName',sprintf('Veh%d',id));
end

function fig = new_figure(w,h)
fig = figure('Visible','off','Color','white','Units','centimeters','Position',[1 1 w h], ...
    'DefaultAxesFontName','Times New Roman','DefaultTextFontName','Times New Roman');
end

function format_axis(ax)
set(ax,'FontSize',10,'Box','on','TickDir','out','YGrid','on','GridAlpha',0.17);
end

function export_figure(fig,path,varargin)
pos = fig.Position;
exportgraphics(fig,path,'Units','centimeters','Width',pos(3),'Height',pos(4), ...
    'Padding',0.35,'BackgroundColor','white',varargin{:});
end
