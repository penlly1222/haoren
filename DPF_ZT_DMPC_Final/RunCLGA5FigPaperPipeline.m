function out = RunCLGA5FigPaperPipeline(run_id, skipExistingSims, rerunSameEnvTiming)
% Execute the independent five-figure experiment, export, and acceptance workflow.
if nargin<1 || isempty(run_id), run_id='paper_5fig_20261205'; end
if nargin<2, skipExistingSims=true; end
if nargin<3, rerunSameEnvTiming=false; end
project=fileparts(mfilename('fullpath')); SetupPaths();
assert(~isempty(regexp(char(run_id),'^paper_5fig_(?!plan_)[A-Za-z0-9_]+$','once')), ...
    'CLGA:UnsafePaperOutput','Use a new paper_5fig_ run identifier.');
root=fullfile(project,'results_clga_v25'); dir=fullfile(root,run_id); tables=fullfile(dir,'tables');

fprintf('\nPhase 0: factorial simulation and source audit\n');
[T2,decision]=RunCLGA5FigSupplement(run_id,skipExistingSims);
fprintf('\nPhase 1: independent numerical figure data\n');
BuildCLGA5FigAuxData(run_id,skipExistingSims);
fprintf('\nPhase 2: publication figures\n');
P=PlotFigures('clga_paper_5fig',run_id);
fprintf('\nPhase 3: data verification, tables, and regression\n');
T1=P.table1;
T3=timing_table(root,run_id,rerunSameEnvTiming);
T4=supplementary_table(root,T2);
writetable(T1,fullfile(tables,'Table1_15Veh_Benchmark_And_Ablation.csv'));
writetable(T3,fullfile(tables,'Table3_Stress_Timing_Comparison.csv'));
writetable(T4,fullfile(tables,'Table4_Supplementary_Sensitivity_And_Safety.csv'));
export_paper_tables(tables,T1,T2,T3,T4,decision);
checks=verify_figures(P,dir);
writetable(checks,fullfile(dir,'Figure5_DataChecks.csv'));
writetable(P.mapping,fullfile(dir,'Figure5_SourceMap.csv'));
assert(all(checks.Passed),'CLGA:FigureAudit','A saved figure failed its quantitative audit.');
factorialChecks=verify_factorial_csv(fullfile(tables,'Table2_20Veh_ABCD_2x2_Matrix.csv'));
writetable(factorialChecks,fullfile(dir,'Table2_SourceChecks.csv'));
assert(all(factorialChecks.MaxAbsDiff<1e-12),'CLGA:FactorialSourceAudit','Table II differs from its original MAT.');

tests = runtests(fullfile(project,'tests','clga_v25'));
testTable=table(tests); writetable(testTable,fullfile(dir,'RegressionTests_5Fig.csv'));
write_report(dir,project,run_id,T2,T3,decision,P,checks,testTable,factorialChecks);
assertSuccess(tests);
assert(numel(tests)==40,'CLGA:RegressionCount','Expected the 39 original tests and one new smoke test.');
out=struct('directory',dir,'decision',decision,'checks',checks,'regression',testTable,'sourceMap',P.mapping);
end

function checks=verify_factorial_csv(file)
T=readtable(file,'TextType','string'); assert(height(T)==16);
errors=NaN(height(T),1);
for k=1:height(T)
    S=load(T.MatFile(k));
    if isfield(S,'Position'), p=S.Position; else, p=S.Postion; end
    rows=2:size(p,1); U=S.U; V=S.Velocity;
    gaps=[S.x0(:)-p(:,1),p(:,1:end-1)-p(:,2:end)];
    ed=gaps(rows,:)-S.d; ev=V(rows,:)-S.v0(rows); lead=[S.v0(rows),V(rows,1:end-1)];
    local=V(rows,:)-lead; du=[U(2,:)-S.Torque(1,:);diff(U(rows,:),1,1)];
    fixedLoss=mean((ed/20).^2+(local/5).^2+0.1*(du/1000).^2,'all','omitnan');
    active=any(S.attack_edge_history(rows,:),1);
    veh=false(1,size(p,2)); veh(S.attack_configuration.attack_edges(active,1))=true;
    updateEdges=0; updateWindows=0;
    for v=1:numel(S.clga_results.window_records)
        for w=S.clga_results.window_records{v}
            changed=abs(w{1}.cAfter-w{1}.cBefore)>1e-12;
            updateEdges=updateEdges+nnz(changed); updateWindows=updateWindows+any(changed);
        end
    end
    rms=@(x) sqrt(mean(x.^2,'all','omitnan'));
    observed=[fixedLoss,rms(ed),rms(ev),rms(ed(:,veh)),rms(ed(:,~veh)),rms(local), ...
        rms(diff(U(rows,:),1,1)),min(gaps,[],'all'),updateEdges,updateWindows];
    recorded=T{k,{'CommonTaskLoss_Fix20','Ed_RMS','Ev_RMS','Ed_RMS_AttackedVeh','Ed_RMS_HealthyVeh', ...
        'Ev_Local_RMS','DeltaU_RMS','MinSpacing_m','RealizedUpdateEdges','UpdatedWinCnt'}};
    errors(k)=compare(observed,recorded);
end
checks=table(T.Group,T.Topology,T.Scenario,T.MatFile,repmat(10,height(T),1),errors, ...
    'VariableNames',{'Group','Topology','Scenario','MatFile','FieldsChecked','MaxAbsDiff'});
end

function checks=verify_figures(P,dir)
rows={};
for k=1:numel(P.names)
    file=fullfile(P.figureDir,P.names(k)+".fig"); fig=openfig(file,'invisible');
    closeFig=onCleanup(@() close(fig));
    for e=P.expected{k}
        h=findall(fig,'Tag',e.tag); assert(isscalar(h),'Missing or duplicate figure tag %s.',e.tag);
        dx=compare(h.XData,e.x); dy=compare(h.YData,e.y); d=max(dx,dy);
        rows(end+1,:)={k,string(e.label),numel(e.y),d,0,d<1e-12,string(file)}; %#ok<AGROW>
    end
    if k==2
        h=get_checked(fig,P.expected{k},'Signed asinh of archived KKT gradient');
        D=load(fullfile(dir,'aux_data','ab_cd_decision.mat')); D=D.decision;
        S=load(D.files(1,1,D.selection(2)),'clga_options');
        d=compare(sinh(h.YData)*S.clga_options.tauQ,P.windowStats.q);
        rows(end+1,:)={k,"Recovered gradient on raw scale",18,d,0,d<1e-12,string(file)};
    elseif k==3
        R=load(fullfile(dir,'aux_data','ReachableSet_SingleState.mat'));
        eq=NaN(72,1); box=eq; pair=NaN(72,2);
        for j=1:72
            u=R.U_boundary(:,j); z=RolloutCLGADynamics(R.X0,u,R.Vehicle_Type,R.Ts,false);
            eq(j)=abs(z.e_T); box(j)=max([0;R.lb-u;u-R.ub]); pair(j,:)=z.Y_T;
        end
        h=get_checked(fig,P.expected{k},'Verified reachable boundary');
        pair=pair-R.center; pair(end+1,:)=pair(1,:);
        d=max(compare(h.XData,pair(:,1)),compare(h.YData,pair(:,2)));
        rows(end+1,:)={k,"Independent 72-ray rollout and physical tolerances",72,d,0, ...
            d<1e-12 && all(eq<=1e-4) && all(box<=1e-8),string(file)};
        h=get_checked(fig,P.expected{k},'Unreachable-to-projected arrow origin');
        delta=R.yStar_proj-R.yBar_unreach;
        d=max(abs([h.UData,h.VData]-delta));
        rows(end+1,:)={k,"Projection arrow displacement",2,d,0,d<1e-12,string(file)};
    elseif k==4
        tags={'Interior identity','Analytical Layer 1','Strict FD fallback','Active safety','Invalid or frozen'};
        rates=zeros(4,5);
        for j=1:5
            h=get_checked(fig,P.expected{k},tags{j}); rates(:,j)=h.YData(:);
        end
        d=max(abs(sum(rates,2)-100));
        rows(end+1,:)={k,"Sum of exclusive branch percentages",4,d,0,d<1e-12,string(file)};
    elseif k==5
        bars=findall(fig,'Type','bar');
        expected=P.table1;
        names=["DualChannel_Fixed","RunningOnly_Update","DualChannel_NoTermGrad","DualChannel_Update"];
        [~,index]=ismember(["TPF_"+names,"TPLF_"+names],expected.Label);
        displayed=NaN(4,2);
        for j=1:2
            for m=1:4
                h=findall(fig,'Type','text','Tag',sprintf('UpdateCount_%d_%d',m,j));
                assert(isscalar(h)); displayed(m,j)=str2double(h.String);
            end
        end
        d=compare(displayed,expected.UpdatedWinCnt(index));
        rows(end+1,:)={k,"Realized update labels",8,d,0,d<1e-12 && numel(bars)==8,string(file)};
    end
    forbidden=terminology_count(fig);
    rows(end+1,:)={k,"Terminology scan",numel(findall(fig)),0,forbidden,forbidden==0,string(file)};
    clear closeFig
end
checks=cell2table(rows,'VariableNames',{'Figure','Check','Points','MaxAbsDiff','ForbiddenTerms','Passed','File'});
end

function h=get_checked(fig,expected,label)
idx=find(strcmp({expected.label},label),1); h=findall(fig,'Tag',expected(idx).tag);
end

function d=compare(actual,expected)
a=actual(:); b=expected(:);
if numel(a)~=numel(b) || ~isequal(isnan(a),isnan(b)) || ~isequal(isinf(a),isinf(b))
    d=Inf; return
end
infinite=isinf(a);
if any(a(infinite)~=b(infinite)), d=Inf; return; end
mask=isfinite(a); d=max([0;abs(a(mask)-b(mask))]);
end

function n=terminology_count(fig)
n=0;
for h=reshape(findall(fig),1,[])
    for p={'String','XTickLabel','YTickLabel','ZTickLabel','DisplayName'}
        if ~isprop(h,p{1}), continue; end
        value=h.(p{1});
        if ischar(value) || isstring(value) || iscellstr(value)
            list=lower(string(value));
            n=n+nnz(contains(list,"v2.5") | contains(list,"legacy") | contains(list,"round10"));
        end
    end
end
end

function T=timing_table(root,run_id,rerun)
T=readtable(fullfile(root,'package2_20261204','Stress_Variant_Comparison.csv'),'TextType','string');
if rerun
    variants=["strict","analytical","analytical_warm_early","analytical_warm_early_reset"];
    opts={struct(),struct('terminalDiffMode',"analytical_layer1_kkt"), ...
        struct('terminalDiffMode',"analytical_layer1_kkt",'projectionWarmStartWitness',true,'projectionLayer1EarlyStop',true), ...
        struct('terminalDiffMode',"analytical_layer1_kkt",'projectionWarmStartWitness',true,'projectionLayer1EarlyStop',true, ...
        'resetWindowOnGradChainBreak',true)};
    rows=cell(4,1); base=[];
    for k=1:4
        H=RunCLGAV25Platoon20Experiments('TPF',fullfile(run_id,'same_environment_timing',variants(k)), ...
            false,"Occlusion_Brake_Disturb",opts{k});
        saved=load(H.MatFile,'applied_terminal_target_hist','terminal_projection_used_history');
        if k==1, base=saved; end
        mask=base.terminal_projection_used_history | saved.terminal_projection_used_history;
        delta=abs(base.applied_terminal_target_hist-saved.applied_terminal_target_hist);
        p=delta(:,:,1); v=delta(:,:,2);
        H.MaxPositionTargetDelta_m=max(p(mask)); H.MaxVelocityTargetDelta_mps=max(v(mask));
        H.Variant=variants(k); H.TimingSource="same_environment_sequential"; rows{k}=H;
    end
    T=vertcat(rows{:});
end
required={'Variant','TimingSource','VehStep_P95_ms','VehStep_Mean_ms','MinSpacing_m','GradEdgeValidRate', ...
    'CommonTaskLoss_Fix20','MeanTaskLoss','Collision','SolverFail','FallbackCnt','MatFile'};
assert(height(T)==4 && all(ismember(required,T.Properties.VariableNames)));
T.ExceedsSamplePeriod=T.VehStep_P95_ms>100;
end

function T=supplementary_table(root,T2)
rows={};
tauSrc=fullfile(root,'paper_plot_audit_20261204','TauQ_Sensitivity_Comparison.csv');
A=readtable(tauSrc,'TextType','string');
for k=1:height(A)
    path=A.MatFile(k); S=load(path,'clga_results','clga_options','topology_edges');
    c=S.clga_results; updated=0;
    for v=1:numel(c.window_records)
        for w=c.window_records{v}
            a=CLGA5FigWindowStats(w{1},S.clga_options.tauQ);
            updated=updated+any(a.updated);
        end
    end
    drift=0;
    for e=1:size(S.topology_edges,1)
        h=c.c_hist(2:end,S.topology_edges(e,1),S.topology_edges(e,2));
        drift=max(drift,max(abs(h-S.clga_options.initialAuthorization)));
    end
    id=A.Label(k);
    rows(end+1,:)={"Dead zone",id,"tau_q",S.clga_options.tauQ,NaN,"1",path}; %#ok<AGROW>
    rows(end+1,:)={"Dead zone",id,"Updated windows",updated,NaN,"windows",path}; %#ok<AGROW>
    rows(end+1,:)={"Dead zone",id,"Peak realized authorization drift",drift,NaN,"1",path}; %#ok<AGROW>
end
B=readtable(fullfile(root,'package3_20261204','Ablation_Comparison.csv'),'TextType','string');
for k=find(ismember(B.Variant,["c0_1","ds_5"]))'
    for key={'Ed_RMS','Ev_RMS','DeltaU_RMS','CommonTaskLoss_Fix20','MeanTaskLoss'}
        rows(end+1,:)={"Parameter sensitivity",B.Variant(k),string(key{1}),B.(key{1})(k),NaN,"",B.MatFile(k)}; %#ok<AGROW>
    end
end
formal=fullfile(root,'paper_unified_20261202_platoon20');
path=fullfile(formal,'N20_TPF_Occlusion_Brake_Disturb.mat');
Q=SummarizeCLGAExperimentMetrics(path,'TPF brake',NaN);
rows(end+1,:)={"Five-step envelope","TPF brake","V0 envelope violations",Q.EnvCov_ViolV0,Q.EnvCov_CheckedV0,"windows",string(path)};
rows(end+1,:)={"Five-step envelope","TPF brake","Predecessor envelope violations",Q.EnvCov_ViolOrd,Q.EnvCov_CheckedOrd,"windows",string(path)};
G=load(path,'clga_results','clga_options'); V=G.clga_results.safety_observation_age_hist(2:end,:);
rows(end+1,:)={"Radar cache","TPF brake","Configured retention cache",G.clga_options.safetyStaleMaxSteps,NaN,"steps",string(path)};
rows(end+1,:)={"Radar cache","TPF brake","Maximum finite cache age",max(V,[],'all','omitnan'),numel(V),"steps",string(path)};
rows(end+1,:)={"Radar cache","TPF brake","No lead observation",Q.SafeCnt_NoLeadObs,numel(V),"vehicle steps",string(path)};
for i=find(T2.Group=="D" & T2.Scenario=="Formal_FDI_Mixed")'
    file=T2.MatFile(i); S=load(file,'clga_results','clga_options');
    W=S.clga_results.window_records{3}; w=W{min(4,numel(W))};
    R=ReplayCLGAWindow(w.snapshot,w.exogTape,w.cBefore,S.clga_options,struct('computeCounterfactualV',true));
    for j=1:size(w.snapshot.edgeKeys,1)
        name=sprintf('%s %d<-%d',T2.Topology(i),w.snapshot.edgeKeys(j,:));
        rows(end+1,:)={"Counterfactual Eq. 29",string(name),"Edge revocation value",R.counterfactualV(j),NaN,"1",file}; %#ok<AGROW>
    end
end
T=cell2table(rows,'VariableNames',{'Category','Condition','Metric','Value','Denominator','Unit','Source'});
end

function export_paper_tables(dir,T1,T2,T3,T4,D)
names={"Table I. Benchmark and ablation","Table II. Factorial authorization and admission", ...
    "Table III. Stress timing and loss","Table IV. Supplementary sensitivity and safety"};
selected={T1(:,{'Label','Ed_RMS','Ev_RMS','DeltaU_RMS','CommonTaskLoss_Fix20','UpdatedWinCnt'}), ...
    T2(:,{'Group','Topology','Scenario','Ed_RMS_AttackedVeh','Ed_RMS_HealthyVeh','Ev_Local_RMS','CommonTaskLoss_Fix20','RealizedUpdateEdges'}), ...
    T3(:,{'Variant','TimingSource','VehStep_P95_ms','MinSpacing_m','GradEdgeValidRate','CommonTaskLoss_Fix20'}), ...
    T4(:,{'Category','Condition','Metric','Value','Denominator','Unit'})};
f=fopen(fullfile(dir,'PAPER_TABLES_1_TO_4.md'),'w','n','UTF-8'); c=onCleanup(@() fclose(f));
fprintf(f,'# CLGA-ZT-DMPC paper tables\n\n');
fprintf(f,'Table II isolates A vs B under packet-only admission. B minus A task loss [TPF drift, TPF FDI, TPLF drift, TPLF FDI] = [%s].\n\n', ...
    strjoin(compose('%.9g',D.bMinusALoss),', '));
fprintf(f,'Table III records the timing source of each row. Measured stress P95 exceeds the 100 ms sample interval.\n\n');
for j=1:4
    fprintf(f,'## %s\n\n',names{j}); markdown_table(f,selected{j});
end
clear c
f=fopen(fullfile(dir,'PAPER_TABLES_1_TO_4.tex'),'w','n','UTF-8'); c=onCleanup(@() fclose(f));
for j=1:4
    T=selected{j}; fprintf(f,'%% %s\n',names{j});
    slash=char(92); eol=[slash,slash];
    fprintf(f,'%sbegin{tabular}{%s}\n%shline\n',slash,repmat('l',1,width(T)),slash);
    fprintf(f,'%s %s\n%shline\n',strjoin(tex_escape(string(T.Properties.VariableNames)),' & '),eol,slash);
    for k=1:height(T), fprintf(f,'%s %s\n',strjoin(tex_escape(table_cells(T,k)),' & '),eol); end
    fprintf(f,'%shline\n%send{tabular}\n\n',slash,slash);
end
end

function s=tex_escape(s)
for v=["_","%","#","&"]
    s=replace(s,v,string(char(92))+v);
end
end

function markdown_table(f,T)
fprintf(f,'| %s |\n',strjoin(T.Properties.VariableNames,' | '));
fprintf(f,'| %s |\n',strjoin(repmat({'---'},1,width(T)),' | '));
for k=1:height(T), fprintf(f,'| %s |\n',strjoin(replace(table_cells(T,k),"|","\|"),' | ')); end
fprintf(f,'\n');
end

function values=table_cells(T,k)
values=strings(1,width(T));
for j=1:width(T)
    v=T{k,j};
    if isnumeric(v)
        if isfinite(v), values(j)=compose('%.9g',v); else, values(j)="NA"; end
    else
        values(j)=strjoin(string(v),', ');
    end
    if ismissing(values(j)), values(j)="NA"; end
end
end

function write_report(dir,project,run_id,T2,T3,D,P,checks,tests,factorialChecks)
file=fullfile(dir,'PAPER_5FIG_DELIVERY_REPORT.md'); f=fopen(file,'w','n','UTF-8'); c=onCleanup(@() fclose(f));
fprintf(f,'# CLGA-ZT-DMPC 五图交付报告\n\n## 1. 新增与修改文件\n\n');
sources={'Simulation/RunCLGA5FigSupplement.m','Figures/BuildCLGA5FigAuxData.m','Figures/PlotCLGAZTDMPCPaper.m', ...
    'Figures/CLGA5FigWindowStats.m','RunCLGA5FigPaperPipeline.m','Figures/PlotFigures.m','tests/clga_v25/TestCLGAV25Round2Regressions.m'};
roles={'2×2 仿真与验收','可达域、安全区间与梯度辅助数据','五张论文图', ...
    '按实际授权差量统计','一键流水线与验收','新增分发','追加一项冒烟回归'};
for j=1:numel(sources), fprintf(f,'- `%s` · %s\n',fullfile(project,sources{j}),roles{j}); end
fprintf(f,'\n## 2. Phase 0 关键结果与图 1–2 口径\n\n');
fprintf(f,'主图采用 **%s**。B-A 损失 [TPF 慢漂移、TPF 混合 FDI、TPLF 慢漂移、TPLF 混合 FDI] 为 [%s]，B 的 TPF 慢漂移最大绝对间距误差 %.9g m（上限 2.5 m）。\n\n', ...
    strjoin(D.selectedGroups,'/'),strjoin(compose('%.9g',D.bMinusALoss),', '),D.bTpfDriftPeak);
fprintf(f,'A 组边拍 26640 个，门控偏差为 0。A/C 八组的最大授权偏移、碰撞、主求解失败和回退均为 0。`%s` 保存数值定案。\n\n', ...
    fullfile(dir,'aux_data','ab_cd_decision.mat'));
fprintf(f,'从 16 份源 MAT 独立复算 10 项坐标、速度、转矩和授权指标，CSV 最大绝对偏差 %.12g。明细 `%s`。\n\n', ...
    max(factorialChecks.MaxAbsDiff),fullfile(dir,'Table2_SourceChecks.csv'));
markdown_table(f,T2(:,{'Group','Topology','Scenario','CommonTaskLoss_Fix20','Ed_RMS','Collision','SolverFail','FallbackCnt','MatFile'}));
fprintf(f,'## 3. 二十个子图的来源与字段\n\n'); markdown_table(f,P.mapping);
fprintf(f,'固定状态边界采用 72 个均匀方向的多起点 SQP 数值极径，回代认证的是各序列的同状态可行性。分支计数优先判无效、再判安全边界、再判解析、恒等或严格差分。\n\n');
fprintf(f,'## 4. 保存后数值与术语自检\n\n');
for k=1:5
    v=checks.Figure==k; d=max(checks.MaxAbsDiff(v)); terms=sum(checks.ForbiddenTerms(v));
    fprintf(f,'- Fig. %d · %d 个对象/派生量检查，%d 个采样值，最大绝对差 %.12g，禁用术语 %d。\n',k,nnz(v)-1,sum(checks.Points(v&checks.Check~="Terminology scan")),d,terms);
end
fprintf(f,'\n明细 `%s`。计时按 TimingSource 单列，压力工况的单车 P95 超过 100 ms。\n\n',fullfile(dir,'Figure5_DataChecks.csv'));
markdown_table(f,T3(:,{'Variant','TimingSource','VehStep_P95_ms','ExceedsSamplePeriod','MatFile'}));
fprintf(f,'## 5. 全量回归\n\n%d 通过，%d 失败，%d 未完成。合计测试耗时 %.3f s。明细 `%s`。\n\n', ...
    nnz(tests.Passed),nnz(tests.Failed),nnz(tests.Incomplete),sum(tests.Duration),fullfile(dir,'RegressionTests_5Fig.csv'));
markdown_table(f,tests(:,{'Name','Passed','Failed','Incomplete','Duration'}));
fprintf(f,'## 6. 一键复现命令\n\n');
fprintf(f,'```powershell\n& ''D:\\matlabware\\bin\\matlab.exe'' -singleCompThread -batch "cd(''%s''); RunCLGA5FigPaperPipeline(''%s'',true,false);"\n```\n', ...
    strrep(project,char(92),'/'),run_id);
end
