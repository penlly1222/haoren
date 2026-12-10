function out = PlotCLGAZTDMPCPaperCompact(sourceRunId, outputRunId, auditOnly)
% Draw and verify the compact paper figures using archived experiment data.
if nargin < 1 || isempty(sourceRunId), sourceRunId = 'paper_5fig_20261205'; end
if nargin < 2 || isempty(outputRunId), outputRunId = 'paper_5fig_compact_20261205'; end
if nargin < 3, auditOnly = false; end
assert(~isempty(regexpi(char(outputRunId),'^paper_5fig_compact_(?!plan_)[a-z0-9_]+$','once')) ...
    && ~strcmpi(sourceRunId,outputRunId),'CLGA:UnsafeCompactOutput','Use a dedicated compact output directory.');
root = fullfile(fileparts(fileparts(mfilename('fullpath'))),'results_clga_v25');
aux = fullfile(root,sourceRunId,'aux_data');
formal = fullfile(root,'paper_unified_20261202_platoon20');
abl = fullfile(root,'paper_unified_20261202_ablation15');
outDir = fullfile(root,outputRunId);
figureDir = fullfile(outDir,'figures');
if ~auditOnly && ~isfolder(figureDir), mkdir(figureDir); end
S = load(fullfile(aux,'ab_cd_decision.mat'),'decision'); D = S.decision;
assert(isequal(D.selectedGroups,["C","D"]),'CLGA:CompactDesign','This paper layout uses the C/D comparison.');

P = [0 82 155;200 55 45;89 89 89;217 217 217;46 139 87;31 90 153;217 107 39]/255;
names = ["Fig1_Platoon20_TrackingComparison","Fig2_ClosedLoopGradientAuthorization", ...
    "Fig3_TerminalFeasibility_And_Safety","Fig4_ClosedLoopGradientVerification","Fig5_CoreMechanismAblation"];
sizes = [17.6 9.8;17.6 6.2;17.6 6.7;17.6 6.8;17.6 6.0];
panels = [4,3,3,2,2];
spacedDir = fullfile(outDir,'slowdrift_spaced_t30');
build = {@(f) tracking(f,D,P,fullfile(outDir,'original_dmpc_n20'),spacedDir),@(f) authorization(f,spacedDir,P), ...
    @(f) safety(f,aux,formal,P),@(f) gradient(f,aux,P),@(f) ablation(f,abl,P)};
rows = cell(5,12);
for k = 1:5
    w = sizes(k,1); h = sizes(k,2);
    fig = figure('Visible','off','Color','w','Units','centimeters','Position',[1 1 w h], ...
        'DefaultAxesFontName','Times New Roman','DefaultTextFontName','Times New Roman', ...
        'DefaultLegendFontName','Times New Roman');
    clean = onCleanup(@() close(fig));
    build{k}(fig);
    if k==1
        trackingScale = getappdata(fig,'TrackingScale');
        rmappdata(fig,'TrackingScale');
    end
    expected = getappdata(fig,'CompactExpected');
    rmappdata(fig,'CompactExpected');
    set(findall(fig,'-property','FontWeight'),'FontWeight','normal');
    drawnow;
    base = fullfile(figureDir,names(k));
    if ~auditOnly
        args = {'Units','centimeters','Width',w,'Height',h,'Padding','figure','BackgroundColor','white'};
        savefig(fig,base + ".fig");
        exportgraphics(fig,base + ".pdf",'ContentType','vector',args{:});
        exportgraphics(fig,base + ".png",'Resolution',300,args{:});
    end
    rows(k,:) = verify_figure(base + ".fig",names(k),panels(k),expected);
    clear clean
end
checks = cell2table(rows,'VariableNames',{'Name','Panels','Insets','CheckedPoints','MaxAbsDiff', ...
    'ForbiddenTerms','NonTimesAxes','BoldObjects','BoxedLegends','VerticalGridAxes','OtherStyleFailures','Passed'});
if ~auditOnly, writetable(checks,fullfile(outDir,'Figure5_Compact_DataChecks.csv')); end
assert(all(checks.Passed),'CLGA:CompactFigureAudit','The compact figure audit did not pass.');
assert(checks.CheckedPoints(1)==3692 && all(checks.MaxAbsDiff==0), ...
    'CLGA:CompactFigureAudit','The figure data do not exactly match their sources.');
out = struct('outputDir',outDir,'figureDir',figureDir,'names',names,'checks',checks, ...
    'trackingScale',trackingScale);
end

function tracking(f,D,P,originalDir,spacedDir)
files = squeeze(D.files(:,1,D.selection));
topologies = ["TPF"; "TPLF"];
axisTop = zeros(2,2);
lateGap = zeros(2,1);
labels = {'$E_d^{\max}$ (m)','$E_{v,\mathrm{loc}}^{\max}$ (m/s)'};
subtitles = ["TPF spacing error","TPF local velocity error","TPLF spacing error","TPLF local velocity error"];
xy = [0.087 0.580 0.375 0.315;0.581 0.580 0.375 0.315; ...
      0.087 0.148 0.375 0.315;0.581 0.148 0.375 0.315];
% Distinct curve-independent pastel fills for the 2 top-level attack classes: FDI & Packet loss
attackColors = [166 94 196; 245 176 36]/255;
attackAlphas = [0.18, 0.28];
for j = 1:2
    [~,edRefD,~,~,vRefD] = tracks(files(j,2));
    [~,edRefC,~,~,vRefC] = tracks(files(j,1));
    [~,edRefO,~,~,vRefO] = tracks(fullfile(originalDir,'N20_'+topologies(j)+'_SlowDrift_OriginalDMPC.mat'));
    [L,ed,~,~,v] = tracks(fullfile(spacedDir,'N20_'+topologies(j)+'_SlowDriftSpacedT30_GroupD_CLGADPF.mat'));
    [B,ed0,~,~,v0] = tracks(fullfile(spacedDir,'N20_'+topologies(j)+'_SlowDriftSpacedT30_GroupC_FixedDPF.mat'));
    [O,edOrig,~,~,vOrig] = tracks(fullfile(spacedDir,'N20_'+topologies(j)+'_SlowDriftSpacedT30_OriginalDMPC.mat'));
    assert(numel(L.time)==301 && isequal(L.time,B.time,O.time));
    % Exact Wave-1 causal prefix identity [0, 10.9] s against original archive
    assert(max(abs(ed(1:110,:)-edRefD(1:110,:)),[],'all')<1e-10 && max(abs(v(1:110,:)-vRefD(1:110,:)),[],'all')<1e-10);
    assert(max(abs(ed0(1:110,:)-edRefC(1:110,:)),[],'all')<1e-10 && max(abs(v0(1:110,:)-vRefC(1:110,:)),[],'all')<1e-10);
    assert(max(abs(edOrig(1:110,:)-edRefO(1:110,:)),[],'all')<1e-10 && max(abs(vOrig(1:110,:)-vRefO(1:110,:)),[],'all')<1e-10);
    signals = [max(abs(ed),[],2),max(abs(v),[],2)];
    baseline = [max(abs(ed0),[],2),max(abs(v0),[],2)];
    original = [max(abs(edOrig),[],2),max(abs(vOrig),[],2)];
    lateGap(j) = max(abs(signals(L.time>=17.5 & L.time<=25,1)-baseline(L.time>=17.5 & L.time<=25,1)));
    attHist = string(L.attack_effective_type_history);
    spans = intervals(L.time,any(attHist~="none",2));
    assert(isequal(spans,[2.5 6;6.5 10.5;17.5 22.5]));
    fdiAllSpans = intervals(L.time,any(attHist=="slow_drift" | attHist=="mixed",2));
    plSpans     = intervals(L.time,any(attHist=="packet_loss",2));
    assert(isequal(fdiAllSpans,[2.5 5.5;6.5 10.5;17.5 22.5]) && isequal(plSpans,[4.5 6;18.5 19.5]));
    for k = 1:2
        n = 2*(j-1)+k;
        xl = ''; if j==2, xl='Time (s)'; end
        ax = panel(f,xy(n,:),xl,labels{k});
        peak = max([signals(:,k);baseline(:,k);original(:,k)]);
        requested = 1.05*peak/4;
        stepChoices = [1 2 2.5 4 5 10]*10^floor(log10(requested));
        tick = stepChoices(find(stepChoices>=requested,1));
        axisTop(j,k) = tick*ceil(1.05*peak/tick);
        xlim(ax,[0 30]); xticks(ax,0:5:30);
        ylim(ax,[0 axisTop(j,k)]); yticks(ax,0:tick:axisTop(j,k));
        hFDI = shade(ax,fdiAllSpans,ylim(ax),attackColors(1,:),attackAlphas(1));
        hPL  = shade(ax,plSpans,    ylim(ax),attackColors(2,:),attackAlphas(2));
        h3 = curve(ax,O.time,original(:,k),P(3,:),':',1.15);
        h2 = curve(ax,B.time,baseline(:,k),P(2,:),'--',1.20);
        h1 = curve(ax,L.time,signals(:,k),P(1,:),'-',1.25);
        if j==1, drop=0.056; else, drop=0.105; end
        letter(ax,n,drop,subtitles(n));
        if n==1
            key = legend_key(ax,[h1 h2 h3 hFDI hPL], ...
                {'CLGA-ZT-DMPC','Fixed authorization','Original DMPC','FDI','Packet loss'},5,'north');
            key.Orientation = 'horizontal';
            key.NumColumns = 5;
            key.ItemTokenSize = [13 7];
        end
    end
end
center_key(key,0.950);
assert(key.Position(1)>0 && sum(key.Position([1 3]))<1 && sum(key.Position([2 4]))<1 ...
    && key.Position(2) > xy(1,2) + xy(1,4) + 0.008);
setappdata(f,'TrackingScale',table(topologies,axisTop(:,1),axisTop(:,2),lateGap,lateGap./axisTop(:,1), ...
    'VariableNames',{'Topology','SpacingAxisMax','VelocityAxisMax','LateSpacingGap','LateSpacingAxisShare'}));
end

function authorization(f,spacedDir,P)
[S,ed] = tracks(fullfile(spacedDir,'N20_TPF_SlowDriftSpacedT30_GroupD_CLGADPF.mat'));
[F,e0] = tracks(fullfile(spacedDir,'N20_TPF_SlowDriftSpacedT30_GroupC_FixedDPF.mat'));
[N,en] = tracks(fullfile(spacedDir,'N20_TPF_SlowDriftSpacedT30_NoDirGrad.mat'));
c = S.clga_results; t = S.time(:); tc = t(2:end);
edge = find(all(S.attack_configuration.attack_edges==[6 4],2),1);
assert(~isempty(edge));
planned = S.attack_configuration.attack_pulses(edge);
spans = [planned.start_time(:) planned.end_time(:)];
mask = string(S.attack_effective_type_history(2:end,edge))=="slow_drift";
assert(isequal(intervals(t,[false;mask]),spans) && all(c.gate_hist(2:end,6,4)==1));

% Verify all 30 window records on edge 6<-4
w = c.window_records{6}; nw = numel(w);
q = zeros(nw,1); tw = q; upd = false(nw,1); dead = upd; frozen = upd;
tau = S.clga_options.tauQ;
for j = 1:nw
    rec = w{j}; i = find(all(rec.snapshot.edgeKeys==[6 4],2),1);
    flag = CLGA5FigWindowStats(rec,tau);
    q(j) = rec.q_KKT(i); tw(j) = rec.exogTape(end).time;
    upd(j) = flag.updated(i); dead(j) = flag.deadzone(i); frozen(j) = flag.frozen(i);
end
assert(nw==30 && max(abs(tw-(1:30)'))<1e-12 && nnz(upd)==6 && nnz(dead)==24 && ~any(frozen));

% Unified Fig. 1 / Fig. 6 FDI lavender shading + sleek 1x3 layout (Cause -> Action -> Effect)
shadeFDI = [166 94 196]/255; alphaFDI = 0.18;
deadColor = [0.68 0.68 0.68]; deadAlpha = 0.48;
guideColor = [0.38 0.56 0.74];
xy = [0.080 0.252 0.240 0.606; 0.407 0.252 0.240 0.606; 0.734 0.252 0.240 0.606];
labels = {'$\widehat{q}_{6,4}[m]$', '$c_{6,4}$', '$|e_{d,6}|$ (m)'};
subtitles = ["Closed-loop gradient", "Realized authorization", "V6 spacing error"];
ax = gobjects(1,3);
for k = 1:3
    ax(k) = panel(f, xy(k,:), 'Time (s)', labels{k});
    xlim(ax(k), [0 30]); xticks(ax(k), 0:10:30);
    letter(ax(k), k, 0.158, subtitles(k));
end

% (a) Linear-scale discrete stem plot with actual dead-zone band [-tau_q, +tau_q]
ylim(ax(1), [-0.0035 0.0485]); yticks(ax(1), 0:0.01:0.04);
shade(ax(1), spans, ylim(ax(1)), shadeFDI, alphaFDI);
shade(ax(1), [0 30], [-tau tau], deadColor, deadAlpha);
threshold(ax(1),  tau, [0.40 0.40 0.40], '--', 0.55);
threshold(ax(1), -tau, [0.40 0.40 0.40], '--', 0.55);
causal_guides(ax(1), guideColor);
hs = stem(ax(1), tw, q, 'Color', P(1,:), 'LineWidth', 1.35, 'Marker', 'none');
hs.BaseLine.Visible = 'off';
check(hs, {'XData','YData'}, {tw, q});
points(ax(1), tw(upd), q(upd), 20, P(1,:), true);
text(ax(1), 6.0,  q(6)  + 0.0020, sprintf('%.3f', q(6)),  'HorizontalAlignment', 'center', ...
    'VerticalAlignment', 'bottom', 'FontSize', 6.7, 'Color', P(1,:));
text(ax(1), 20.0, q(20) + 0.0020, sprintf('%.3f', q(20)), 'HorizontalAlignment', 'center', ...
    'VerticalAlignment', 'bottom', 'FontSize', 6.7, 'Color', P(1,:));
text(ax(1), 13.0, 0.0028, '$\pm\tau_q$', 'HorizontalAlignment', 'center', ...
    'VerticalAlignment', 'bottom', 'FontSize', 6.8, 'Color', [0.30 0.30 0.30], 'Interpreter', 'latex');

% (b) Realized authorization c_{6,4} on unified [0, 1] scale (g_{6,4} = 1 throughout)
ylim(ax(2), [0 1.08]); yticks(ax(2), 0:0.2:1.0);
hFDI = shade(ax(2), spans, ylim(ax(2)), shadeFDI, alphaFDI);
causal_guides(ax(2), guideColor);
hDZKey = patch(ax(2), [NaN NaN NaN NaN], [NaN NaN NaN NaN], deadColor, ...
    'FaceAlpha', deadAlpha, 'EdgeColor', [0.40 0.40 0.40], 'LineStyle', '--', 'LineWidth', 0.55, 'HandleVisibility', 'off');
G = stairs(ax(2), N.time(2:end), N.clga_results.c_hist(2:end,6,4), ':',  'Color', P(3,:), 'LineWidth', 1.15);
B = stairs(ax(2), F.time(2:end), F.clga_results.c_hist(2:end,6,4), '--', 'Color', P(2,:), 'LineWidth', 1.20);
U = stairs(ax(2), tc,            c.c_hist(2:end,6,4),              '-',  'Color', P(1,:), 'LineWidth', 1.30);
check(U, {'XData','YData'}, {tc, c.c_hist(2:end,6,4)});
check(B, {'XData','YData'}, {F.time(2:end), F.clga_results.c_hist(2:end,6,4)});
check(G, {'XData','YData'}, {N.time(2:end), N.clga_results.c_hist(2:end,6,4)});
text(ax(2), 12.6, 0.345, '0.32', 'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', 'FontSize', 6.7, 'Color', P(1,:));
text(ax(2), 25.2, 0.225, '0.20', 'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', 'FontSize', 6.7, 'Color', P(1,:));
text(ax(2), 13.0, 0.095, '$g_{6,4}=1$ (gate open)', 'HorizontalAlignment', 'center', ...
    'VerticalAlignment', 'middle', 'FontSize', 6.6, 'Color', [0.25 0.25 0.25], 'Interpreter', 'latex');

% (c) Absolute V6 spacing error |e_{d,6}| (rigorous Wave 2 peak reduction annotation)
ylim(ax(3), [0 0.88]); yticks(ax(3), 0:0.2:0.8);
shade(ax(3), spans, ylim(ax(3)), shadeFDI, alphaFDI);
causal_guides(ax(3), guideColor);
curve(ax(3), N.time, abs(en(:,6)), P(3,:), ':',  1.15);
curve(ax(3), F.time, abs(e0(:,6)), P(2,:), '--', 1.20);
curve(ax(3), t,      abs(ed(:,6)), P(1,:), '-',  1.30);
second = find(t >= spans(2,1));
pkCLGA  = max(abs(ed(second,6)));
pkFixed = max(abs(e0(second,6)));
pkNoDir = max(abs(en(second,6)));
gainFixed = 100*(1 - pkCLGA/pkFixed);
gainNoDir = 100*(1 - pkCLGA/pkNoDir);
text(ax(3), 29.2, 0.60, {'Wave 2 peak:', sprintf('-%.0f%% vs. Fixed', gainFixed), sprintf('-%.0f%% vs. Heuristic', gainNoDir)}, ...
    'HorizontalAlignment', 'right', 'VerticalAlignment', 'bottom', 'FontSize', 6.4, 'Color', P(1,:));

key = legend_key(ax(2), [U B G hFDI hDZKey], ...
    {'CLGA-ZT-DMPC', 'Fixed authorization', 'Trust heuristic', 'FDI', '$|\widehat{q}|\leq\tau_q$'}, 5, 'north');
key.Orientation = 'horizontal';
key.NumColumns = 5;
key.ItemTokenSize = [11 7];
center_key(key, 0.938);
assert(key.Position(1)>0 && sum(key.Position([1 3]))<1 && sum(key.Position([2 4]))<1 ...
    && key.Position(2) > xy(1,2) + xy(1,4) + 0.008);
end

function causal_guides(ax, color)
for tMark = [6 20]
    h = xline(ax, tMark, ':', 'Color', color, 'LineWidth', 0.75, 'HandleVisibility', 'off');
    check(h, {'Value'}, {tMark});
end
end

function safety(f,aux,formal,P)
R=load(fullfile(aux,'ReachableSet_SingleState.mat'));
Q=load(fullfile(aux,'SafetyInterval_S2.mat'));
axesPos=[0.080 0.242 0.237 0.612;0.405 0.242 0.236 0.612;0.731 0.242 0.241 0.612];
a=panel(f,axesPos(1,:),'$p_T-p_c$ (m)','$v_T-v_c$ (m/s)');
b=panel(f,axesPos(2,:),'Time (s)','Torque (kN$\cdot$m)');
c=panel(f,axesPos(3,:),'Time (s)','Min. spacing (m)');

% (a) Estimated terminal reachable region & target projection
B=[R.yBoundary;R.yBoundary(1,:)]-R.center;
assert(size(B,1)==73 && all(R.equilibriumResidual<=1e-4) && all(R.boundResidual<=1e-8));
pa=R.yBar_unreach-R.center; pb=R.yStar_proj-R.center; pc=R.yBar_reach-R.center;
hf=fill_polygon(a,B(:,1),B(:,2),P(1,:),0.22,P(1,:));
hf.LineWidth=1.10;
delta=pb-pa;
arr=quiver(a,pa(1),pa(2),delta(1),delta(2),0,'Color',P(2,:),'LineWidth',1.05,'MaxHeadSize',0.22);
check(arr,{'XData','YData','UData','VData'},{pa(1),pa(2),delta(1),delta(2)});
ha=points(a,pa(1),pa(2),22,P(2,:),false);
hp=points(a,pb(1),pb(2),22,P(2,:),true);
hi=points(a,pc(1),pc(2),22,P(5,:),true,'d');
xlim(a,[-6.5 19.0]); ylim(a,[-6.6 6.8]); xticks(a,-5:5:15); yticks(a,-6:3:6);
ka=legend_key(a,[hf ha hp hi],{'Estimated reachable region', ...
    'Uncorrected target','Corrected target','Feasible target'},2,'north');
ka.Orientation='horizontal'; ka.NumColumns=2; ka.FontSize=6.2; ka.ItemTokenSize=[7 4];
drawnow;
paLeg=ka.Position; paLeg(1)=max(0.015, a.Position(1)+(a.Position(3)-paLeg(3))/2);
paLeg(2)=0.932-paLeg(4)/2; ka.Position=paLeg;
assert(paLeg(1)>0 && sum(paLeg([1 3]))<0.40 && sum(paLeg([2 4]))<1 && paLeg(2)>a.Position(2)+a.Position(4)+0.004);

% (b) Local 6-step safety-filter torque clamping window (2/6 override steps highlighted)
xy=[Q.time;flipud(Q.time)];
bounds=[Q.uSafeLower;flipud(Q.uSafeUpper)]/1e3;
hs=fill_polygon(b,xy,bounds,P(5,:),0.18,'none');
curve(b,Q.time,Q.uSafeLower/1e3,P(5,:),':',0.65);
curve(b,Q.time,Q.uSafeUpper/1e3,P(5,:),':',0.65);
ovIdx=find(abs(Q.uCmd-Q.uApplied)>1e-6);
assert(isequal(ovIdx(:)',[5 6]));
for ii=ovIdx(:)'
    curve(b,[Q.time(ii) Q.time(ii)],[Q.uCmd(ii) Q.uApplied(ii)]/1e3,[0.38 0.38 0.38],'-',0.90);
    points(b,Q.time(ii),0.5*(Q.uCmd(ii)+Q.uApplied(ii))/1e3,18,[0.38 0.38 0.38],true,'v');
end
hc=curve(b,Q.time,Q.uCmd/1e3,P(2,:),'--o',1.20,'w');
hu=curve(b,Q.time,Q.uApplied/1e3,P(1,:),'-s',1.25,P(1,:));
text(b,0.520,2.78,'Override (2/6)','HorizontalAlignment','center','VerticalAlignment','bottom', ...
    'FontSize',6.5,'Color',P(2,:));
xlim(b,[0.08 0.62]); xticks(b,0.1:0.1:0.6); ylim(b,[-4.0 4.2]); yticks(b,-4:2:4);
kb=legend_key(b,[hs hc hu],{'Safe torque interval','Commanded torque','Applied torque'},1,'southwest');
kb.FontSize=6.3; kb.ItemTokenSize=[8 5];

% (c) Minimum inter-vehicle spacing across 3 stress test cases
files=["N20_TPF_Occlusion_Brake_Disturb","N20_TPLF_Occlusion_Brake_Disturb","N20_TPF_NoAttack_FallbackOnly"]+".mat";
h=gobjects(1,3); widths=[1.25 1.20 1.15]; styles={'-','--','-.'}; colors=[1 2 5];
for j=1:3
    [S,~,~,G]=tracks(fullfile(formal,files(j)));
    h(j)=curve(c,S.time,min(G,[],2),P(colors(j),:),styles{j},widths(j));
    if j==1, dmin=S.clga_options.dMin; end
end
threshold(c,dmin,P(3,:),'--',0.80);
text(c,17.7,dmin+0.47,sprintf('$d_{\\min}=%g\\,\\mathrm{m}$',dmin),'Interpreter','latex', ...
    'HorizontalAlignment','right','VerticalAlignment','bottom','FontSize',7.6);
xlim(c,[0 18]); xticks(c,0:4.5:18); ylim(c,[3.5 21.5]); yticks(c,5:5:20);
kc=legend_key(c,h,{'TPF hard brake','TPLF hard brake','TPF degraded + auto-CTH'},1,'southwest');
kc.FontSize=6.8; kc.ItemTokenSize=[10 6];
drawnow;
kc.Position(2)=0.365;
letter(a,1,0.148,"Terminal target projection");
letter(b,2,0.148,"Safety-filter torque clamping");
letter(c,3,0.148,"Minimum inter-vehicle spacing");
end

function gradient(f,aux,P)
A=load(fullfile(aux,'GradientAudit_6Mod_Branches.mat'));
T=A.fd; F=A.refinement;
mid=abs(T.Eps-1e-4)<1e-12;
x=T.StrictKKT(mid); y=T.ClosedLoopFD(mid); signOK=sign(x)==sign(y);
assert(numel(x)==8 && all(signOK) && nnz(x>0)==4 && nnz(x<0)==4 ...
    && all((T.Case(mid)=="S2")==(x>0)));
a=panel(f,[0.098 0.240 0.370 0.618],'$|q_{\mathrm{KKT}}|$','$|q_{\mathrm{FD}}|$ ($\epsilon=10^{-4}$)');
b=panel(f,[0.592 0.240 0.374 0.618],'Perturbation step $\epsilon$','Relative error $E_q$');
span=[3e-3 10]; set(a,'XScale','log','YScale','log');
xlim(a,span); ylim(a,span); xticks(a,10.^(-2:1)); yticks(a,10.^(-2:1));
diagLine=curve(a,span,span,[0.65 0.65 0.65],'--',0.85);
pos=points(a,x(x>0),y(x>0),32,P(1,:),true);
neg=points(a,abs(x(x<0)),abs(y(x<0)),36,P(2,:),false);
neg.LineWidth=1.15;
ka=legend_key(a,[pos neg diagLine],{'S2 ($q>0$, 4 edges)','S1 ($q<0$, 4 edges)','$y=x$'},1,'northwest');
ka.FontSize=7.1; ka.ItemTokenSize=[10 6];
text(a,7.2,1.15e-2,'Sign agreement: 8/8','HorizontalAlignment','right','VerticalAlignment','bottom', ...
    'FontSize',7.4,'Color',[0.20 0.20 0.20]);

valid=T.FDScheme~="both_sides_branch_switched";
assert(height(T)==24 && nnz(valid)==23 && all(T.Eps(~valid)==1e-3));
E=[1e-5 1e-4 1e-3];
lo=zeros(1,3); med=lo; hi=lo;
for i=1:3
    mask=valid & T.Eps==E(i); e=T.StrictRelErrVsFD(mask);
    lo(i)=min(e); med(i)=median(e); hi(i)=max(e);
end
set(b,'XScale','log','YScale','log');
xlim(b,[6e-6 1.8e-3]); ylim(b,[5e-8 3.5e-2]); xticks(b,E); yticks(b,[1e-7 1e-5 1e-3 1e-1]);
hr=fill_polygon(b,[E fliplr(E)],[lo fliplr(hi)],P(1,:),0.22,'none');
hs=points(b,T.Eps(valid),T.StrictRelErrVsFD(valid),12,[0.58 0.58 0.58],true);
hm=curve(b,E,med,P(1,:),'-o',1.25,P(1,:));
hx=curve(b,E,hi,P(2,:),'--s',1.20,'w');
idx=abs(F.Eps-7.8125e-5)<1e-12;
assert(nnz(idx)==1);
ref=points(b,F.Eps(idx),F.RelativeError(idx),24,P(3,:),true,'d');
threshold(b,1e-2,[0.55 0.55 0.55],'--',0.65);
text(b,1.1e-5,1.15e-2,'1\%','Interpreter','latex','HorizontalAlignment','left','VerticalAlignment','bottom','FontSize',7.4);
text(b,1e-4,1.05e-7,'Valid: 23/24 (1 switch at $\epsilon=10^{-3}$)','Interpreter','latex', ...
    'HorizontalAlignment','center','VerticalAlignment','bottom','FontSize',6.6,'Color',[0.25 0.25 0.25]);
kb=legend_key(b,[hm hx ref hr hs],{'Median','Max','Refined S1','Min--max range','Valid samples'},3,'north');
kb.Orientation='horizontal'; kb.NumColumns=3; kb.FontSize=6.9; kb.ItemTokenSize=[9 5];
drawnow;
p=kb.Position; p(1)=b.Position(1)+(b.Position(3)-p(3))/2; p(2)=0.935-p(4)/2; kb.Position=p;
assert(p(1)>0 && sum(p([1 3]))<1 && sum(p([2 4]))<1 && p(2) > b.Position(2)+b.Position(4)+0.004);
letter(a,1,0.148,"KKT vs. FD magnitude and sign");
letter(b,2,0.148,"Step-size relative error");
end

function ablation(f,abl,P)
topologies=["TPF","TPLF"];
methods=["DualChannel_Fixed","RunningOnly_Update","DualChannel_NoTermGrad","DualChannel_Update"];
J=zeros(4,2); W=J;
for k=1:2
    for j=1:4
        label=topologies(k)+"_"+methods(j);
        matPath=fullfile(abl,label+".mat");
        M=SummarizeCLGAExperimentMetrics(matPath,label,NaN);
        J(j,k)=1e3*M.CommonTaskLoss_Fix20;
        S=load(matPath,'clga_results','clga_options');
        cnt=0;
        for grp=S.clga_results.window_records(:)'
            for entry=grp{1}(:)'
                fl=CLGA5FigWindowStats(entry{1},S.clga_options.tauQ);
                cnt=cnt+double(any(fl.updated));
            end
        end
        W(j,k)=cnt;
    end
end
assert(isequal(W,[0 0;0 0;0 0;60 19]),'CLGA:Fig5UpdateCountMismatch','Unexpected ablation update counts.');
data={J,W}; labels={'$J_{\mathrm{fix20}}$ ($\times 10^{-3}$)','Updated windows'};
descriptors=["Fixed auth.","Running only","No term. grad.","CLGA (full)"];
subtitles=["Unified task loss","Authorization updates"];
ticks={0:0.4:1.6,0:15:60}; limits=[1.85 72];
for j=1:2
    a=panel(f,[0.096+(j-1)*0.502 0.273 0.367 0.560],'',labels{j});
    Y=data{j};
    h=bar(a,1:4,Y,0.71,'grouped','EdgeColor',[0.2 0.2 0.2],'LineWidth',0.55);
    for k=1:2
        h(k).FaceColor=P(5+k,:);
        check(h(k),{'XData','YData'},{1:4,Y(:,k)});
    end
    xlim(a,[0.45 4.55]); xticks(a,1:4); xticklabels(a,{'M0','M1','M2','M3'});
    a.XTickLabelRotation=0; yticks(a,ticks{j}); ylim(a,[0 limits(j)]);
    text(a,1:4,repmat(-0.162*limits(j),1,4),descriptors, ...
        'HorizontalAlignment','center','VerticalAlignment','top','Clipping','off','FontSize',7.0);
    for k=1:2
        y=h(k).YEndPoints;
        if j==1
            offsets=max(0.018*limits(j),ticks{j}(1)-y);
            near=any(abs(y(:)+offsets(:)-ticks{j})<0.03*limits(j),2)';
            offsets(near)=offsets(near)+0.035*limits(j);
            format='%.3f';
        else
            offsets=repmat(0.022*limits(j),size(y));
            format='%.0f';
        end
        text(a,h(k).XEndPoints,y+offsets,compose(format,y),'HorizontalAlignment','center', ...
            'VerticalAlignment','bottom','FontSize',7.0);
    end
    if j==2
        text(a,2.10,20.0,'M1, M2: $\max|\widehat{q}|\sim 10^{-7}<\tau_q$', ...
            'HorizontalAlignment','center','VerticalAlignment','middle', ...
            'FontSize',6.8,'Color',[0.28 0.28 0.28],'Interpreter','latex');
    end
    if j==1, key=legend_key(a,h,{'TPF','TPLF'},2,'north'); end
    letter(a,j,0.205,subtitles(j));
end
center_key(key,0.922);
end

function a=panel(f,pos,x,y)
a=axes(f,'Units','normalized','Position',pos,'Tag','CompactDataPanel', ...
    'FontName','Times New Roman','FontWeight','normal','FontSize',8, ...
    'Box','on','LineWidth',0.70,'TickDir','in','TickLength',[0.014 0.02],'Layer','top', ...
    'XColor','k','YColor','k','XGrid','off','YGrid','on','GridAlpha',0.20, ...
    'GridColor',[0.78 0.78 0.78],'GridLineStyle','-','XMinorGrid','off','YMinorGrid','off', ...
    'TickLabelInterpreter','latex','NextPlot','add');
xlabel(a,x,'Interpreter','latex','FontSize',8.5);
ylabel(a,y,'Interpreter','latex','FontSize',8.5);
end

function letter(ax,k,drop,subtitle)
text(ax,0.5,-drop/ax.Position(4),sprintf('(%c) %s','a'+k-1,subtitle),'Units','normalized', ...
    'HorizontalAlignment','center','VerticalAlignment','top','Clipping','off','FontSize',8.5,'Tag','CompactPanelLetter');
end

function lg=legend_key(a,h,names,cols,place)
lg=legend(a,h,names,'FontName','Times New Roman','FontSize',7.8,'Interpreter','latex','Box','off', ...
    'NumColumns',cols,'Location',place,'AutoUpdate','off');
lg.ItemTokenSize=[14 7];
end

function center_key(lg,y)
drawnow;
p=lg.Position; p(1)=(1-p(3))/2; p(2)=y-p(4)/2; lg.Position=p;
end

function h=curve(a,x,y,color,lineStyle,width,markerFace)
h=plot(a,x,y,lineStyle,'Color',color,'LineWidth',width);
if nargin==7, set(h,'MarkerFaceColor',markerFace,'MarkerSize',3.8); end
check(h,{'XData','YData'},{x,y});
end

function h=points(a,x,y,sizePt,color,filled,marker)
if nargin<7, marker='o'; end
h=scatter(a,x,y,sizePt,marker,'MarkerEdgeColor',color,'LineWidth',0.90);
if filled, h.MarkerFaceColor=color; end
check(h,{'XData','YData'},{x,y});
end

function h=fill_polygon(a,x,y,color,alpha,edge)
h=patch(a,x,y,color,'FaceAlpha',alpha,'EdgeColor',edge,'HandleVisibility','off');
check(h,{'XData','YData'},{x,y});
end

function h=shade(a,spans,lim,color,alpha)
for i=1:size(spans,1)
    x=spans(i,[1 2 2 1]); y=lim([1 1 2 2]);
    hp=fill_polygon(a,x,y,color,alpha,'none');
    if i==1, h=hp; end
end
end

function threshold(a,value,color,style,width)
h=yline(a,value,style,'Color',color,'LineWidth',width,'HandleVisibility','off');
check(h,{'Value'},{value});
end

function spans=intervals(t,mask)
t=t(:); change=diff([false;mask(:);false]);
ends=find(change==-1);
next=[t; t(end)+median(diff(t))];
spans=[t(change(1:end-1)==1),min(next(ends),t(end))];
end

function [S,ed,ev,gaps,evLoc]=tracks(path)
S=load(path);
if isfield(S,'Position'), p=S.Position; else, p=S.Postion; end
gaps=[S.x0(:)-p(:,1),p(:,1:end-1)-p(:,2:end)];
ed=gaps-S.d; ev=S.Velocity-S.v0(:);
evLoc=[S.v0(:),S.Velocity(:,1:end-1)]-S.Velocity;
end

function check(h,properties,source)
fig=ancestor(h,'figure');
expected=getappdata(fig,'CompactExpected');
key=sprintf('CompactDatum_%03d',numel(expected)+1);
h.Tag=key;
record=struct('Tag',key,'Properties',{properties},'Source',{source});
if isempty(expected), expected=record; else, expected(end+1)=record; end
setappdata(fig,'CompactExpected',expected);
end

function row=verify_figure(file,name,count,expected)
fig=openfig(file,'new','invisible'); clean=onCleanup(@() close(fig));
ax=findall(fig,'Type','axes','Tag','CompactDataPanel');
other=numel(findall(fig,'Type','axes'))-numel(ax);
letters=findall(fig,'Type','text','Tag','CompactPanelLetter');
badTerms=0; bold=0; bad=double(numel(letters)~=count); worst=0; number=0;
for h=reshape(findall(fig),1,[])
    if isprop(h,'FontWeight'), bold=bold+strcmpi(h.FontWeight,'bold'); end
    for prop={'String','DisplayName','XTickLabel','YTickLabel'}
        if ~isprop(h,prop{1}), continue; end
        v=h.(prop{1});
        if ischar(v) || isstring(v) || iscellstr(v)
            badTerms=badTerms+nnz(contains(lower(string(v)),["v2.5","legacy","round10"]));
        end
    end
end
for a=reshape(ax,1,[])
    bad=bad+~(strcmp(a.Box,'on') && abs(a.LineWidth-0.70)<1e-12 && a.FontSize==8 ...
        && strcmp(a.TickDir,'in') && strcmp(a.YGrid,'on') && abs(a.GridAlpha-0.20)<1e-12 ...
        && isempty(a.Title.String) && a.XLabel.FontSize==8.5 && a.YLabel.FontSize==8.5);
end
wrongFonts=nnz(~strcmpi({ax.FontName},'Times New Roman'));
lg=findall(fig,'Type','legend'); boxes=nnz(strcmp({lg.Box},'on'));
vertical=nnz(strcmp({ax.XGrid},'on'));
for e=expected
    h=findall(fig,'Tag',e.Tag); assert(isscalar(h),'Missing or duplicate data tag %s.',e.Tag);
    for p=1:numel(e.Properties)
        v=h.(e.Properties{p}); s=e.Source{p};
        if ~isequaln(v(:),s(:))
            assert(numel(v)==numel(s) && isequal(isnan(v(:)),isnan(s(:))));
            valid=isfinite(v(:)) & isfinite(s(:));
            if ~isequaln(v(~valid),s(~valid)), worst=Inf; end
            delta=abs(v(valid)-s(valid)); worst=max([worst;delta(:)]);
        end
    end
    number=number+numel(e.Source{end});
end
passed=numel(ax)==count && other==0 && worst<1e-12 && ~any([badTerms,bold,bad,wrongFonts,boxes,vertical]);
row={name,numel(ax),other,number,worst,badTerms,wrongFonts,bold,boxes,vertical,bad,passed};
end
