function out = PlotCLGAZTDMPCPaper(run_id)
% Draw the five core figures from the validated factorial and auxiliary data.
if nargin < 1 || isempty(run_id), run_id='paper_5fig_20261205'; end
assert(~isempty(regexp(char(run_id),'^paper_5fig_(?!plan_)[A-Za-z0-9_]+$','once')), ...
    'CLGA:UnsafePaperOutput','Use a new paper_5fig_ run identifier.');
root=fullfile(fileparts(fileparts(mfilename('fullpath'))),'results_clga_v25');
outDir=fullfile(root,run_id); aux=fullfile(outDir,'aux_data');
figDir=fullfile(outDir,'figures'); if ~isfolder(figDir), mkdir(figDir); end
D=load(fullfile(aux,'ab_cd_decision.mat')); D=D.decision;
formal=fullfile(root,'paper_unified_20261202_platoon20');
palette = [36,91,158;209,122,50;56,139,111;132,104,164;137,137,137]/255;
names=["Fig1_Platoon20_TrackingComparison","Fig2_ClosedLoopGradientAuthorization", ...
    "Fig3_TerminalFeasibility_And_Safety","Fig4_ClosedLoopGradientVerification","Fig5_CoreMechanismAblation"];
expected=cell(5,1); mapping=cell(5,1);

[f,mapping{1}]=tracking(D,palette);
expected{1}=save_plot(f,figDir,names(1));
[f,mapping{2},windowStats]=authorization(D,formal,palette);
expected{2}=save_plot(f,figDir,names(2));
[f,mapping{3}]=terminal_safety(root,formal,aux,palette);
expected{3}=save_plot(f,figDir,names(3));
[f,mapping{4}]=gradient_figure(aux,palette);
expected{4}=save_plot(f,figDir,names(4));
[f,mapping{5},table1]=ablation(root,palette);
expected{5}=save_plot(f,figDir,names(5));
out=struct('figureDir',figDir,'names',names,'expected',{expected}, ...
    'mapping',cell2table(vertcat(mapping{:}),'VariableNames',{'Panel','Source','Fields','Measurement'}), ...
    'table1',table1,'windowStats',windowStats);
end

function [fig,map] = tracking(D,P)
[fig,layout]=paper_figure('Large-scale platoon responses under mixed communication disturbances');
methodFiles=squeeze(D.files(:,1,D.selection)); good=cell(2,1); fixed=good;
errors=cell(2,2); ref=errors; limits=zeros(1,2);
for j=1:2
    good{j}=load(methodFiles(j,2)); fixed{j}=load(methodFiles(j,1));
    [errors{j,1},errors{j,2}]=tracking_errors(good{j});
    [ref{j,1},ref{j,2}]=tracking_errors(fixed{j});
    for k=1:2, limits(k)=max([limits(k);abs(errors{j,k}(:));abs(ref{j,k}(:))]); end
end
map=cell(4,4); letters='abcd'; cars=[6,10,14,18]; accent=P([3,4,2,1],:)*0.72+0.20;
carStyle={'-','--','-.',':'};
for j=1:2
    S=good{j}; t=S.time(:);
    for k=1:2
        n=2*(j-1)+k; ax=nexttile(layout); lim=limits(k)*1.10;
        style(ax,sprintf('(%s) %s %s',letters(n),D.topologies(j),choose(k==1,'spacing','velocity')), ...
            'Time (s)',choose(k==1,'$e_{d,i}$ (m)','$e_{v,i}$ (m/s)'));
        xlim(ax,[t(1),t(end)]); ylim(ax,[-lim,lim]);
        activity=string(S.attack_effective_type_history);
        for z=1:3
            types=["slow_drift","packet_loss","mixed"];
            col=[0.73 0.83 0.95;0.96 0.84 0.61;0.93 0.72 0.77];
            band(ax,t,any(activity==types(z),2),[-lim,lim],col(z,:));
        end
        E=errors{j,k}; R=ref{j,k}; T=fixed{j}.time(:);
        for v=setdiff(1:20,cars)
            trace(ax,t,E(:,v),[0.78 0.78 0.78],'-',0.65,sprintf('Follower %d',v));
        end
        hc=gobjects(1,4);
        for z=1:4
            hc(z)=trace(ax,t,E(:,cars(z)),accent(z,:),carStyle{z},1.15,sprintf('V%d',cars(z)));
        end
        eFixed=max(abs(R),[],2); eFull=max(abs(E),[],2);
        h1=trace(ax,T,eFixed,P(2,:),'--',1.6,'Fixed authorization envelope');
        trace(ax,T,-eFixed,P(2,:),'--',1.6,'Fixed authorization lower envelope');
        h2=trace(ax,t,eFull,P(1,:),'-',2,'CLGA-ZT-DMPC envelope');
        trace(ax,t,-eFull,P(1,:),'-',2,'CLGA-ZT-DMPC lower envelope');
        if n==1
            lg=paper_legend(ax,[h2,h1,hc],{'CLGA-ZT-DMPC','Fixed Authorization','V6','V10','V14','V18'},'northoutside',3);
            lg.Layout.Tile='north';
        end
        if k==1, field='Position/Postion, x0, d (spacing)'; else, field='Velocity, v0 (relative to leader)'; end
        map(n,:)={"1"+letters(n), strjoin(methodFiles(j,:),'; '), ...
            string(field)+"; time; attack_effective_type_history", ...
            sprintf('181 samples each. Full peak %.8g, fixed peak %.8g.',max(eFull),max(eFixed))};
    end
end
end

function [fig,map,summary]=authorization(D,formal,P)
files=squeeze(D.files(1,1,D.selection)); F=load(files(1)); S=load(files(2)); c=S.clga_results;
extraPath=fullfile(formal,'N20_TPF_SlowDrift_NoDirGrad.mat');
keepExtra=D.selectedGroups(1)=="C";
if keepExtra, EX=load(extraPath); else, EX=[]; end
[fig,layout]=paper_figure('Task-driven authorization under stealthy trajectory corruption');
t=S.time(:); ct=t(2:end); gate=c.gate_hist(2:end,6,4);
edge=find(all(S.attack_configuration.attack_edges==[6,4],2),1);
delta=zeros(numel(ct),2);
chosen=string(S.attack_effective_type_history(2:end,edge))=="slow_drift";
for h=find(chosen)'
    pulse=S.attack_pulse_index_history(h+1,edge);
    p=S.attack_configuration.attack_pulses(edge);
    start=p.start_time(pulse);
    delta(h,:)=S.attack_data_scale_history(h+1,edge)*S.clga_options.slowDriftRate*max(0,ct(h)-start+S.Ts);
end
ax=nexttile(layout); style(ax,'(a) Ground-truth injection (unobserved)','Time (s)','Scaled bias and gate');
h1=trace(ax,ct,delta(:,1),P(1,:),'-',2,'Position bias');
h2=trace(ax,ct,delta(:,2),P(3,:),'-.',1.5,'Velocity bias');
h3=stairs(ax,ct,gate,':','Color',P(5,:),'LineWidth',1.3); remember(h3,ct,gate,'Reception gate');
paper_legend(ax,[h1,h2,h3],{'$\delta p/(1\,\mathrm{m})$','$\delta v/(1\,\mathrm{m/s})$','$g_{6,4}$'},'northoutside',3);
xlim(ax,[0,t(end)]);
ylim(ax,[0,1.09*max([1;delta(:)])]);

windows=c.window_records{6}; q=NaN(numel(windows),1); updated=false(size(q)); dead=updated; frozen=updated;
for h=1:numel(windows)
    w=windows{h}; j=find(all(w.snapshot.edgeKeys==[6,4],2),1);
    a=CLGA5FigWindowStats(w,S.clga_options.tauQ);
    q(h)=w.q_KKT(j); updated(h)=a.updated(j); dead(h)=a.deadzone(j); frozen(h)=a.frozen(j);
end
assert(numel(q)==18 && nnz(frozen)==0 && all(updated|dead), ...
    'CLGA:DriftWindows','The plotted experiment does not support the stated window counts.');
ax=nexttile(layout); style(ax,'(b) Window gradient and dead zone','Window $m$','$\widehat{q}_{6,4}[m]$');
m=(1:numel(q))'; tau=S.clga_options.tauQ;
transform=@(x) asinh(x/tau); z=transform(q);
band(ax,[0.5,18.5],true(2,1),transform([-tau,tau]),[0.86 0.90 0.95]);
trace(ax,m,z,P(5,:),'-',0.8,'Signed asinh of archived KKT gradient');
scatter_checked(ax,m(updated),z(updated),24,P(1,:),'filled','Actual authorization update');
scatter_checked(ax,m(dead),z(dead),24,P(5,:),'none','Dead-zone hold');
ticks=[-0.04,-0.01,-0.001,0,0.001,0.01,0.04];
ax.YTick=transform(ticks); ax.YTickLabel=compose('%g',ticks);
xlim(ax,[0.5,18.5]); ylim(ax,[min([z;-transform(0.04)])-0.38,max([z;transform(0.04)])+0.40]);
text(ax,0.02,0.04,sprintf('%d updates, %d holds\n%d invalid/frozen windows',nnz(updated),nnz(dead),nnz(frozen)), ...
    'Units','normalized','VerticalAlignment','bottom','FontSize',7.4,'BackgroundColor','w');

ax=nexttile(layout); style(ax,'(c) Realized continuous authorization','Time (s)','$c_{6,4}[m]$');
ax.YLim=[0,1.05]; xlim(ax,[0,t(end)]);
hc(1)=stairs(ax,ct,c.c_hist(2:end,6,4),'-','Color',P(1,:),'LineWidth',2);
remember(hc(1),ct,c.c_hist(2:end,6,4),'Learned authorization from control history');
fc=F.clga_results.c_hist(2:end,6,4);
hc(2)=stairs(ax,F.time(2:end),fc,'--','Color',P(2,:),'LineWidth',1.6);
remember(hc(2),F.time(2:end),fc,'Fixed authorization from control history');
labels={'CLGA-ZT-DMPC','Fixed Authorization'};
if keepExtra
    no=EX.clga_results.c_hist(2:end,6,4);
    hc(3)=stairs(ax,EX.time(2:end),no,':','Color',P(5,:),'LineWidth',1.3);
    remember(hc(3),EX.time(2:end),no,'No-directional-gradient authorization');
    labels{3}='No-directional-gradient';
end
lg=paper_legend(ax,hc,labels,'southoutside',3); lg.Layout.Tile='south';

ax=nexttile(layout); style(ax,'(d) V6 closed-loop spacing error','Time (s)','$e_{d,6}$ (m)');
E=tracking_errors(S); ref=tracking_errors(F);
trace(ax,t,E(:,6),P(1,:),'-',2,'Learned V6 trajectory');
trace(ax,F.time,ref(:,6),P(2,:),'--',1.6,'Fixed V6 trajectory');
plotted=[E(:,6);ref(:,6)];
if keepExtra
    e=tracking_errors(EX); trace(ax,EX.time,e(:,6),P(5,:),':',1.3,'No-directional-gradient V6 trajectory');
    plotted=[plotted;e(:,6)];
end
lo=min(plotted); hi=max(plotted); span=hi-lo;
xlim(ax,[0,t(end)]); ylim(ax,[lo-0.35*span,hi+0.10*span]);
loss=[mean(c.task_loss_hist(2:end,6),'omitnan'),mean(F.clga_results.task_loss_hist(2:end,6),'omitnan')];
rms=[sqrt(mean(E(2:end,6).^2)),sqrt(mean(ref(2:end,6).^2))];
txt=sprintf('CLGA / Fixed loss %.3g / %.3g\nRMS %.3f / %.3f m',loss(1),loss(2),rms(1),rms(2));
text(ax,0.98,0.04,txt,'Units','normalized','HorizontalAlignment','right','VerticalAlignment','bottom', ...
    'FontSize',7.2,'BackgroundColor','w');
summary=struct('q',q,'updated',updated,'deadzone',dead,'frozen',frozen,'loss',loss,'rms',rms);
src=strjoin(files,'; ');
if keepExtra, src=src+"; "+string(extraPath); end
map={"2a",files(2),"attack_configuration.attack_pulses; attack_pulse_index_history; attack_data_scale_history; clga_options.slowDriftRate; clga_results.gate_hist", ...
    sprintf('At packet head: peak position bias %.8g m; peak velocity bias %.8g m/s.',max(delta(:,1)),max(delta(:,2))); ...
    "2b",files(2),"clga_results.window_records{6}; cBefore; cAfter; q_KKT; edgeGradValid; frozenReason; clga_options.tauQ", ...
    sprintf('18 windows, %d updated, %d dead-zone holds, 0 invalid/frozen, peak %.8g (asinh axis).',nnz(updated),nnz(dead),max(abs(q))); ...
    "2c",src,"time; clga_results.c_hist(:,6,4)",sprintf('Final learned %.8g; fixed %.8g.',c.c_hist(end,6,4),fc(end)); ...
    "2d",src,"Position/Postion(:,[5 6]); d; time; clga_results.task_loss_hist(:,6)", ...
    sprintf('Learned/fixed loss %.8g / %.8g; RMS %.8g / %.8g m.',loss(1),loss(2),rms(1),rms(2))};
end

function [fig,map]=terminal_safety(root,formal,aux,P)
reachPath=fullfile(aux,'ReachableSet_SingleState.mat'); R=load(reachPath);
safePath=fullfile(aux,'SafetyInterval_S2.mat'); Q=load(safePath);
[fig,layout]=paper_figure('Terminal feasibility correction and safety-filtered execution');
ax=nexttile(layout); style(ax,sprintf('(a) Fixed-state reachability, V%d / step %d',R.vehicle,R.step), ...
    '$p_T-p_c$ (m)','$v_T-v_c$ (m/s)');
B=R.yBoundary-R.center; B(end+1,:)=B(1,:);
h=patch(ax,B(:,1),B(:,2),[0.83 0.90 0.97],'EdgeColor','none','FaceAlpha',0.56); remember(h,B(:,1),B(:,2),'Fixed-state boundary fill');
hb=trace(ax,B(:,1),B(:,2),P(1,:),'-',2,'Verified reachable boundary');
a=R.yBar_unreach-R.center; b=R.yStar_proj-R.center;
h=quiver(ax,a(1),a(2),b(1)-a(1),b(2)-a(2),0,'Color',P(2,:),'LineWidth',1.4,'MaxHeadSize',0.18);
remember(h,a(1),a(2),'Unreachable-to-projected arrow origin');
hp=scatter_checked(ax,b(1),b(2),28,P(2,:),'filled','Projected terminal point');
hu=scatter_checked(ax,a(1),a(2),24,P(2,:),'none','Unreachable candidate');
z=R.yBar_reach-R.center; hr=scatter_checked(ax,z(1),z(2),32,P(3,:),'filled','Reachable identity');
ylim(ax,[min(B(:,2))-0.55,max(B(:,2))+0.55]);
paper_legend(ax,[hb,hu,hp,hr],{'Boundary','Candidate','Projected','Reachable identity'},'northoutside',2);

stress=fullfile(formal,'N20_TPF_Occlusion_Brake_Disturb.mat'); S=load(stress); c=S.clga_results; opts=S.clga_options;
ax=nexttile(layout); style(ax,'(b) Terminal witness residuals','Time (s)','Residual / tolerance');
res=[max(abs(c.proj_res_pos_hist(2:end,:)),[],2,'omitnan')/opts.terminalTolPos, ...
    max(abs(c.proj_res_vel_hist(2:end,:)),[],2,'omitnan')/opts.terminalTolVel, ...
    max(abs(c.proj_res_eq_hist(2:end,:)),[],2,'omitnan')/opts.terminalTolEq];
t=S.time(2:end); h=gobjects(1,3);
for j=1:3
    names={'Position','Velocity','Torque equilibrium'}; styles={'-','--','-.'};
    h(j)=trace(ax,t,res(:,j),P(j,:),styles{j},1.45,names{j});
end
ax.YScale='log'; ylim(ax,[1e-13,3]); yline(ax,1,'--','Color',[0.73 0.19 0.21]);
ax.YTick=10.^[-12,-9,-6,-3,0];
paper_legend(ax,h,{'Position','Velocity','Torque'},'northoutside',3);

ax=nexttile(layout); style(ax,'(c) S2 certified input interval, V3','Time (s)','Torque (kN m)');
x=[Q.time;flipud(Q.time)]; y=[Q.uSafeLower;flipud(Q.uSafeUpper)]/1e3;
hf=patch(ax,x,y,[0.74 0.87 0.80],'FaceAlpha',0.45,'EdgeColor','none'); remember(hf,x,y,'Certified safety interval fill');
trace(ax,Q.time,Q.uSafeLower/1e3,P(3,:),':',1,'Certified lower bound');
trace(ax,Q.time,Q.uSafeUpper/1e3,P(3,:),':',1,'Certified upper bound');
h1=trace(ax,Q.time,Q.uCmd/1e3,P(2,:),'--',1.6,'Nominal torque');
h2=trace(ax,Q.time,Q.uApplied/1e3,P(1,:),'-',2,'Executed torque');
paper_legend(ax,[hf,h1,h2],{'Certified interval','$u_3^{\mathrm{cmd}}$','$u_3^{\mathrm{A}}$'},'northoutside',3);

ax=nexttile(layout); style(ax,'(d) Platoon minimum gap','Time (s)','Minimum gap (m)');
files=[string(stress),string(fullfile(formal,'N20_TPLF_Occlusion_Brake_Disturb.mat')), ...
    string(fullfile(formal,'N20_TPF_NoAttack_FallbackOnly.mat'))];
mins=zeros(1,3); hs=gobjects(1,3); names={'TPF hard brake','TPLF hard brake','TPF degraded + auto-CTH'};
for j=1:3
    J=load(files(j)); gap=min(platoon_gaps(J),[],2); mins(j)=min(gap);
    styles={'-','--','-.'}; hs(j)=trace(ax,J.time,gap,P(j,:),styles{j},1.65,names{j});
end
yline(ax,opts.dMin,'--','Color',[0.73 0.19 0.21]); xlim(ax,[0,S.time(end)]); ylim(ax,[4,22]);
names{3}='TPF degraded / auto-CTH';
paper_legend(ax,hs,names,'northoutside',2);
p=fullfile(root,'round10_final_20261202','r10_fallback_checks','N20_TPF_R10_H0_FINAL.mat'); H=load(p);
gap=min(platoon_gaps(H),[],2);
ia=inset(fig,ax,[0.52,0.17,0.43,0.29]);
trace(ia,H.time,gap,[0.73 0.19 0.21],':',1.1,'Full fixed-spacing degraded trajectory');
yline(ia,0,'-','Color',[0.45 0.45 0.45]); xlim(ia,[H.time(1),H.time(end)]); ylim(ia,[min(gap)-4,max(gap)+4]);
ia.XTick=[0,8,16]; ia.YTick=[-40,0,20];
title(ia,['$c=0,\ h_{\mathrm{fb}}=0$ ',sprintf('(min %.2f m)',min(gap))],'Interpreter','latex','FontSize',6.5);
map={"3a",string(reachPath)+"; "+string(R.source),"X0; Vehicle_Type; U_boundary; yBoundary; yBar_unreach; yStar_proj; yBar_reach; yStar_reach", ...
    sprintf('V%d step %d, 72 rays, max equilibrium %.8g, box %.8g.',R.vehicle,R.step,max(R.equilibriumResidual),max(R.boundResidual)); ...
    "3b",string(stress),"clga_results.proj_res_pos_hist; proj_res_vel_hist; proj_res_eq_hist; clga_options.terminalTolPos/Vel/Eq", ...
    sprintf('Max normalized position %.8g, velocity %.8g, equilibrium %.8g.',max(res(:,1)),max(res(:,2)),max(res(:,3))); ...
    "3c",string(safePath)+"; "+string(Q.source),"time; uSafeLower; uSafeUpper; uCmd; uApplied; intervened; intervalCertified", ...
    sprintf('%d certified samples, %d interventions.',nnz(Q.intervalCertified),nnz(Q.intervened)); ...
    "3d",strjoin([files,string(p)],'; '),"time; x0; Position/Postion; clga_options.dMin", ...
    sprintf('Min gaps %.8g / %.8g / %.8g m; collision inset %.8g m.',mins(1),mins(2),mins(3),min(gap))};
end

function [fig,map]=gradient_figure(aux,P)
source=fullfile(aux,'GradientAudit_6Mod_Branches.mat'); A=load(source); T=A.fd; F=A.refinement;
[fig,layout]=paper_figure('Numerical verification of closed-loop directional sensitivities');
axesA=nexttile(layout); style(axesA,'(a) KKT-FD Consistency Across Perturbation Scales', ...
    'Perturbation $\epsilon$','$E_q$');
axesA.XScale='log'; axesA.YScale='log'; axesA.XDir='reverse';
xlim(axesA,[8e-6,1.4e-3]); ylim(axesA,[1e-7,0.085]);
axesA.YTick=10.^(-7:-2);
g=T.Case+" "+T.Topology+" "+T.Edge; series=unique(g,'stable');
colors=[P(1:4,:); 0.54 0.31 0.24; 0.35 0.49 0.67; 0.42 0.55 0.31; 0.59 0.38 0.53];
hc=gobjects(1,8);
for j=1:8
    v=g==series(j); h=trace(axesA,T.Eps(v),T.StrictRelErrVsFD(v),colors(j,:),'-',1.05,series(j));
    markers={'o','s','^','d','v','>','<','p'}; h.Marker=markers{j}; h.MarkerSize=3.8;
    hc(j)=h;
end
yline(axesA,0.01,'--','Color',P(5,:));
patch(axesA,[1.4e-3,8e-6,8e-6,1.4e-3],[0.027,0.027,0.083,0.083],[0.96 0.88 0.88], ...
    'EdgeColor','none','FaceAlpha',0.65);
bad=T.FDScheme=="both_sides_branch_switched";
h=scatter_checked(axesA,T.Eps(bad),0.048,30,[0.72 0.18 0.21],'none','Invalid branch-switch marker (status band)'); h.Marker='x';
text(axesA,7.2e-4,0.045,'S2/TPF (3<-1) branch switch, invalid', ...
    'Interpreter','none','Color',[0.62 0.16 0.18],'FontSize',7.2);
s=abs(F.Eps-7.8125e-5)<1e-12;
scatter_checked(axesA,F.Eps(s),F.RelativeError(s),27,[0.12 0.12 0.12],'filled','Refined one-sided comparison');
mid=abs(T.Eps-1e-4)<1e-12;
text(axesA,1.15e-5,0.013,'1\%','HorizontalAlignment','right','FontSize',7.0,'Interpreter','latex');
xlabel(axesA,{'Perturbation $\epsilon$',sprintf('$10^{-4}$ max %.3f\\%%; refined one-sided %.4f\\%%', ...
    100*max(T.StrictRelErrVsFD(mid)),100*F.RelativeError(s))},'Interpreter','latex','FontSize',8.4);
lg=paper_legend(axesA,hc,cellstr(series),'southoutside',4); lg.Layout.Tile='south';

ax=nexttile(layout); style(ax,'(b) Directional gradient agreement','$q_{\mathrm{KKT}}$','$q_{\mathrm{FD}}$');
x=T.StrictKKT(mid); y=T.ClosedLoopFD(mid); range=[-0.25,3.95];
diag_line(ax,range); scatter_checked(ax,x,y,27,P(1,:),'filled','Eight edge gradient pairs');
xlim(ax,range); ylim(ax,range); axis(ax,'square');
ia=inset(fig,ax,[1.38,0.29,0.62,0.58]); small=[-0.045,0.005];
diag_line(ia,small); v=x>=small(1)&x<=small(2);
scatter_checked(ia,x(v),y(v),12,P(1,:),'filled','Near-zero signed gradient pairs'); xlim(ia,small); ylim(ia,small);
ia.XTick=[-0.04,0]; ia.YTick=ia.XTick;
xlabel(ia,'Near zero','FontSize',6.5);

ax=nexttile(layout); style(ax,'(c) Six-module sensitivity error','Propagation module','Relative error');
opts={'$Dy^\star$','$DU^\star$','$Du^{\mathrm{A}}$','$S_x$','$S_a$','$D\ell$'};
h=bar(ax,1:6,A.relativeError,'grouped'); h(1).FaceColor=P(1,:); h(2).FaceColor=P(3,:);
for j=1:2, remember(h(j),1:6,A.relativeError(:,j),sprintf('Normalized module errors S%d',j)); end
ax.XTick=1:6; ax.XTickLabel=opts; ax.TickLabelInterpreter='latex'; ax.YScale='log';
positive=A.relativeError(A.relativeError>0 & isfinite(A.relativeError));
ax.YLim=[10^floor(log10(min(positive))-0.15),10^ceil(log10(max(positive))+0.20)];
ax.YTick=10.^(ceil(log10(ax.YLim(1))):2:floor(log10(ax.YLim(2))));
set(h,'BaseValue',ax.YLim(1)); paper_legend(ax,h,{'S1 active projection','S2 active safety'},'northoutside',2);

ax=nexttile(layout); style(ax,'(d) Main DMPC KKT and guarded branches','20-vehicle condition','Control edge samples (\%)');
h=bar(ax,1:4,A.branchPercent,'stacked'); colors=P([1,3,4,2,5],:);
bl={'Interior identity','Analytical Layer 1','Strict FD fallback','Active safety','Invalid or frozen'};
for j=1:5
    h(j).FaceColor=colors(j,:); remember(h(j),1:4,A.branchPercent(:,j),bl{j});
end
ax.XTick=1:4; ax.XTickLabel={'TPF nominal','TPF drift','TPLF brake','TPF brake'};
ax.XTickLabelRotation=12; ylim(ax,[0,115]);
for j=1:4
    text(ax,j,101.5,sprintf('%.1f%%',100-A.branchPercent(j,5)),'HorizontalAlignment','center', ...
        'VerticalAlignment','bottom','FontSize',7.5);
end
paper_legend(ax,h,bl,'northoutside',2);
map={"4a",string(source)+"; "+string(A.diagSource)+"; "+string(A.refineSource),"fd.Eps; fd.StrictRelErrVsFD; fd.FDScheme; refinement.Eps/RelativeError", ...
    sprintf('24 comparisons, %d branch-switch invalid; fixed-step max %.8g; refined %.8g.',nnz(bad),max(T.StrictRelErrVsFD(mid)),F.RelativeError(s)); ...
    "4b",string(source)+"; "+string(A.diagSource),"fd.StrictKKT; fd.ClosedLoopFD at Eps=1e-4",sprintf('8 pairs; gradient range [%.8g, %.8g].',min(x),max(x)); ...
    "4c",strjoin([string(source),A.layerSources],'; '),"relativeError; absoluteError; denominator; moduleFields; ReplayCLGAWindow nominalBranch.diffRecs", ...
    sprintf('6 modules per case; max normalized error %.8g.',max(A.relativeError,[],'all')); ...
    "4d",strjoin([string(source),A.branchSources],'; '),"branchCounts; branchPercent; edge_grad_valid_hist; proj_branch_hist; proj_layer1_kkt_status_hist; safety_mode_hist", ...
    sprintf('4 x 6660 edge samples; valid rates %.4g / %.4g / %.4g / %.4g percent.',100-A.branchPercent(:,5))};
end

function [fig,map,T]=ablation(root,P)
formal=fullfile(root,'paper_unified_20261202_ablation15');
M=readtable(fullfile(formal,'Ablation_Metrics_ALL.csv'),'TextType','string');
rows=cell(height(M),1);
for j=1:height(M)
    file=fullfile(formal,M.Label(j)+'.mat');
    r=SummarizeCLGAExperimentMetrics(file,M.Label(j),NaN);
    r.RealizedUpdateEdges=NaN; r.UpdatedWinCnt=NaN;
    info=whos('-file',file);
    if any(strcmp({info.name},'clga_results'))
        S=load(file,'clga_results','clga_options');
        r.RealizedUpdateEdges=0; r.UpdatedWinCnt=0;
        for v=1:numel(S.clga_results.window_records)
            for w=S.clga_results.window_records{v}
                a=CLGA5FigWindowStats(w{1},S.clga_options.tauQ);
                r.RealizedUpdateEdges=r.RealizedUpdateEdges+nnz(a.updated);
                r.UpdatedWinCnt=r.UpdatedWinCnt+any(a.updated);
            end
        end
    end
    rows{j}=r;
end
T=struct2table(vertcat(rows{:}));
core=["DualChannel_Fixed","RunningOnly_Update","DualChannel_NoTermGrad","DualChannel_Update"];
indices=NaN(4,2);
for j=1:2
    topo=["TPF","TPLF"];
    [found,k]=ismember(topo(j)+"_"+core,T.Label); assert(all(found)); indices(:,j)=k(:);
end
source=strjoin(T.MatFile(indices(:)),'; ');
[fig,layout]=paper_figure('Ablation of dual-channel authorization and closed-loop gradients');
vars={'CommonTaskLoss_Fix20','Ed_RMS','DeltaU_RMS','Grad_MaxAbsQ'};
titles={'(a) Common task loss','(b) Spacing tracking error','(c) Torque variation','(d) Window gradient magnitude'};
yLabels={'$J_{\mathrm{fix20}}$','RMS $e_d$ (m)','RMS $\Delta u$ (N m)','$\max |\widehat{q}_{ij}|$'};
labels={'Fixed','Running-only','No terminal grad.','CLGA-ZT-DMPC'};
map=cell(4,4); letters='abcd';
updates=reshape(T.UpdatedWinCnt(indices),4,2);
tauPath=fullfile(root,'paper_plot_audit_20261204','TauQ_Sensitivity_Comparison.csv');
[tauUpdates,zeroDrift]=ablation_tau_check(tauPath);
for j=1:4
    ax=nexttile(layout); style(ax,titles{j},'',yLabels{j});
    y=reshape(T.(vars{j})(indices),4,2);
    h=bar(ax,1:4,y,'grouped');
    for k=1:2
        h(k).FaceColor='flat'; h(k).CData=P(2:5,:); h(k).CData(4,:)=P(1,:);
        h(k).CData(2,:)=P(3,:); h(k).CData(3,:)=P(4,:);
        if k==2, h(k).FaceAlpha=0.48; end
        remember(h(k),1:4,y(:,k),sprintf('%s topology %d',vars{j},k));
    end
    xlim(ax,[0.45,4.55]); ax.XTick=1:4; ax.XTickLabel=labels; ax.XTickLabelRotation=17;
    if j==1
        ylim(ax,[0,max(y,[],'all')*1.52]);
        for k=1:2
            text(ax,h(k).XEndPoints,h(k).YEndPoints+0.015*max(y,[],'all'),compose('%.4g',y(:,k)'), ...
                'Rotation',90,'HorizontalAlignment','left','VerticalAlignment','middle','FontSize',7.1);
        end
        lg=paper_legend(ax,h,{'TPF (left)','TPLF (right)'},'northoutside',2); lg.Layout.Tile='north';
    elseif j==4
        ax.YScale='log'; ylim(ax,[1e-8,max(y,[],'all','omitnan')*9]); set(h,'BaseValue',1e-8);
        ax.YTick=10.^(-8:2:-2);
        for k=1:2
            for m=1:4
                text(ax,h(k).XEndPoints(m),max(h(k).YEndPoints(m),1.1e-8)*1.24,compose('%d',updates(m,k)), ...
                    'HorizontalAlignment','center','VerticalAlignment','bottom','FontSize',7.2, ...
                    'Tag',sprintf('UpdateCount_%d_%d',m,k));
            end
        end
        scientific=compose('%.2e',zeroDrift); parts=split(scientific,'e');
        text(ax,0.49,0.95,{'Bar labels count updated windows', ...
            ['$\tau_q=10^{-5}$: ',num2str(tauUpdates),' ablation updates'], ...
            ['$\tau_q=0$: max. drift $',char(parts(1)),'\times10^{',num2str(str2double(parts(2))),'}$']}, ...
            'Units','normalized','VerticalAlignment','top','HorizontalAlignment','center','Interpreter','latex','FontSize',7.0);
    else
        ylim(ax,[0,max(y,[],'all')*1.12]);
    end
    fields={'Position/Postion; x0; d; Velocity; v0; U; Torque', 'Position/Postion; x0; d', ...
        'U', 'clga_results.window_records; q_KKT; edgeGradValid; cBefore; cAfter'};
    measurement=sprintf('8 bars; range %.8g to %.8g.',min(y,[],'all','omitnan'),max(y,[],'all','omitnan'));
    if j==4, measurement=[measurement,' Realized updated windows TPF/TPLF ',mat2str(updates')]; end
    map(j,:)={"5"+letters(j),source,fields{j},measurement};
    if j==4, map{j,2}=source+"; "+string(tauPath); end
end
end

function [updates,drift]=ablation_tau_check(path)
T=readtable(path,'TextType','string');
T=T((contains(T.Label,"RunningOnly") | contains(T.Label,"NoTermGrad")) & ismember(T.TauQ,[0,1e-5]),:);
assert(height(T)==8);
updates=0; drift=0;
for j=1:height(T)
    S=load(T.MatFile(j),'clga_results','clga_options'); c=S.clga_results;
    if S.clga_options.tauQ==0
        drift=max(drift,max(abs(c.c_hist(2:end,:,:)-S.clga_options.initialAuthorization),[],'all','omitnan'));
    else
        for v=1:numel(c.window_records)
            for w=c.window_records{v}
                a=CLGA5FigWindowStats(w{1},S.clga_options.tauQ);
                updates=updates+any(a.updated);
            end
        end
    end
end
end

function [fig,layout]=paper_figure(heading)
fig=figure('Visible','off','Color','w','Units','centimeters','Position',[1,1,18,12]);
set(fig,'DefaultAxesFontName','Times New Roman','DefaultAxesFontSize',8.5, ...
    'DefaultTextFontName','Times New Roman','DefaultLegendFontName','Times New Roman');
layout=tiledlayout(fig,2,2,'Padding','compact','TileSpacing','compact');
title(layout,heading,'FontName','Times New Roman','FontSize',10,'FontWeight','normal');
end

function style(ax,heading,x,y)
hold(ax,'on'); grid(ax,'on');
set(ax,'FontName','Times New Roman','FontSize',8.5,'GridAlpha',0.18,'XMinorGrid','off','YMinorGrid','off', ...
    'Box','on','Layer','top','TickLabelInterpreter','latex');
title(ax,heading,'FontSize',9.5,'FontWeight','normal','Interpreter','none');
xlabel(ax,x,'Interpreter','latex','FontSize',9.5); ylabel(ax,y,'Interpreter','latex','FontSize',9.5);
end

function lg=paper_legend(ax,handles,labels,place,cols)
lg=legend(ax,handles,labels,'Box','off','Location',place,'NumColumns',cols,'FontSize',8, ...
    'Interpreter','latex','AutoUpdate','off');
end

function h=trace(ax,x,y,col,pattern,width,label)
h=plot(ax,x,y,pattern,'Color',col,'LineWidth',width);
remember(h,x,y,label);
end

function h=scatter_checked(ax,x,y,n,col,fillMode,label)
h=scatter(ax,x,y,n,'MarkerEdgeColor',col,'LineWidth',1);
if strcmp(fillMode,'filled'), h.MarkerFaceColor=col; end
remember(h,x,y,label);
end

function remember(h,x,y,label)
f=ancestor(h,'figure'); expected=getappdata(f,'ExpectedFigureData');
tag=sprintf('Data_%03d',numel(expected)+1); h.Tag=tag;
row=struct('tag',tag,'label',char(label),'x',x(:),'y',y(:));
if isempty(expected), expected=row; else, expected(end+1)=row; end
setappdata(f,'ExpectedFigureData',expected);
end

function expected=save_plot(fig,dir,name)
drawnow;
insets=findall(fig,'Tag','PaperInset');
for a=insets(:)'
    r=getappdata(a,'PaperInsetRelative');
    a.Position=relative_position(r.parent,r.fraction);
    rmappdata(a,'PaperInsetRelative');
end
expected=getappdata(fig,'ExpectedFigureData'); rmappdata(fig,'ExpectedFigureData');
savefig(fig,fullfile(dir,name+'.fig'));
sizeOptions={'Units','centimeters','Width',18,'Height',12,'Padding','figure','BackgroundColor','white'};
exportgraphics(fig,fullfile(dir,name+'.png'),'Resolution',300,sizeOptions{:});
exportgraphics(fig,fullfile(dir,name+'.pdf'),'ContentType','vector',sizeOptions{:});
close(fig);
end

function a=inset(fig,parent,r)
drawnow;
a=axes(fig,'Units','normalized','Position',relative_position(parent,r),'Tag','PaperInset', ...
    'Color','w','FontName','Times New Roman','FontSize',6.5,'Box','on','TickLabelInterpreter','latex','GridAlpha',0.18);
setappdata(a,'PaperInsetRelative',struct('parent',parent,'fraction',r));
hold(a,'on'); grid(a,'on');
end

function position=relative_position(parent,fraction)
parent.Units='normalized'; p=parent.Position;
position=[p(1)+fraction(1)*p(3),p(2)+fraction(2)*p(4),fraction(3)*p(3),fraction(4)*p(4)];
end

function diag_line(ax,range)
plot(ax,range,range,'--','Color',[0.56 0.56 0.56],'LineWidth',0.9);
end

function band(ax,t,mask,limits,col)
change=diff([false;mask(:);false]); start=find(change==1); stop=find(change==-1)-1;
dt=t(2)-t(1);
for j=1:numel(start)
    a=t(start(j)); b=min(t(stop(j))+dt,t(end));
    patch(ax,[a,b,b,a],limits([1,1,2,2]),col,'FaceAlpha',0.22,'EdgeColor','none','HandleVisibility','off');
end
end

function [ed,ev]=tracking_errors(S)
ed=platoon_gaps(S)-S.d; ev=S.Velocity-S.v0(:);
end

function gaps=platoon_gaps(S)
if isfield(S,'Position'), p=S.Position; else, p=S.Postion; end
gaps=[S.x0(:)-p(:,1),p(:,1:end-1)-p(:,2:end)];
end

function s=choose(flag,a,b)
if flag, s=a; else, s=b; end
end
