function result = RunCLGA5FigCompactPipeline(sourceRunId,outputRunId)
% Rebuild the compact paper deliverables and run the complete regression suite.
if nargin<1 || isempty(sourceRunId), sourceRunId='paper_5fig_20261205'; end
if nargin<2 || isempty(outputRunId), outputRunId='paper_5fig_compact_20261205'; end
project=fileparts(mfilename('fullpath'));
SetupPaths();
assert(~strcmpi(sourceRunId,outputRunId),'CLGA:UnsafeCompactOutput','Use a dedicated compact output directory.');
O=RunCLGA20VehOriginalDMPC(outputRunId,true);
fprintf('Rendering and checking the five compact figures from the verified simulations and archives.\n');
F=PlotFigures('clga_paper_5fig_compact',sourceRunId,outputRunId);
fprintf('Running the complete regression suite, including the compact plot audit.\n');
results=runtests(fullfile(project,'tests','clga_v25'));
tests=table(results);
writetable(tests,fullfile(F.outputDir,'RegressionTests_Compact.csv'));
assertSuccess(results);
assert(height(tests)==42,'CLGA:CompactRegressionCount','Expected 42 regression cases.');
fprintf('Recomputing the three compact tables and their source checks.\n');
T=ExportCLGACompactTables(sourceRunId,outputRunId);
write_report(project,sourceRunId,outputRunId,F,T,tests,O);
result=struct('figures',F,'tables',T,'regression',tests,'original',O);
fprintf('Compact paper figures and tables delivered in %s.\n',F.outputDir);
end

function write_report(project,sourceRunId,outputRunId,F,T,tests,O)
root=fullfile(project,'results_clga_v25'); src=fullfile(root,sourceRunId);
formal=fullfile(root,'paper_unified_20261202_platoon20'); aux=fullfile(src,'aux_data');
raw=load(fullfile(aux,'ab_cd_decision.mat'),'decision');
d=raw.decision; pair=squeeze(d.files(:,1,d.selection));
extra=fullfile(formal,'N20_TPF_SlowDrift_NoDirGrad.mat');
brake=fullfile(formal,["N20_TPF_Occlusion_Brake_Disturb.mat","N20_TPLF_Occlusion_Brake_Disturb.mat","N20_TPF_NoAttack_FallbackOnly.mat"]);
ref=fullfile(root,'paper_unified_20261202_ablation15');
methods=["DualChannel_Fixed","RunningOnly_Update","DualChannel_NoTermGrad","DualChannel_Update"];
bench=reshape(fullfile(ref,["TPF_";"TPLF_"]+methods+".mat"),1,[]);
mainPair=strjoin([pair(1,:),string(extra)],'; ');
tracking=[O.files,pair];
meta={ ...
    '1a',strjoin(tracking(1,:),'; '),'time, Position/Postion, x0, d; shading from D.attack_effective_type_history'; ...
    '1b',strjoin(tracking(1,:),'; '),'time, Velocity, v0; shading from D.attack_effective_type_history'; ...
    '1c',strjoin(tracking(2,:),'; '),'time, Position/Postion, x0, d; shading from D.attack_effective_type_history'; ...
    '1d',strjoin(tracking(2,:),'; '),'time, Velocity, v0; shading from D.attack_effective_type_history'; ...
    '2a',pair(1,2),'attack_configuration, attack_data_scale_history, attack_pulse_index_history, slowDriftRate'; ...
    '2b',pair(1,2),'window_records{6}: exogTape(end).time, q_KKT, edgeGradValid, cBefore, cAfter, frozenReason; tauQ'; ...
    '2c',mainPair,'time, clga_results.c_hist(:,6,4)'; ...
    '2d',mainPair,'time, Position/Postion(:,[5 6]), d'; ...
    '3a',fullfile(aux,'ReachableSet_SingleState.mat'),'center, yBoundary, yBar_unreach, yStar_proj, yBar_reach'; ...
    '3b',fullfile(aux,'SafetyInterval_S2.mat'),'time, uSafeLower, uSafeUpper, uCmd, uApplied'; ...
    '3c',strjoin(brake,'; '),'time, Position/Postion, x0, clga_options.dMin'; ...
    '4a',fullfile(aux,'GradientAudit_6Mod_Branches.mat'),'fd.Eps, fd.Case, fd.StrictKKT, fd.ClosedLoopFD'; ...
    '4b',fullfile(aux,'GradientAudit_6Mod_Branches.mat'),'fd.Eps, fd.FDScheme, fd.StrictRelErrVsFD, refinement.Eps, refinement.RelativeError'; ...
    '5a',strjoin(bench,'; '),'Position/Postion, x0, d, Velocity, v0, U, Torque'; ...
    '5b',strjoin(bench,'; '),'U'};
file=fullfile(F.outputDir,'COMPACT_5FIG_DELIVERY_REPORT.md');
f=fopen(file,'w','n','UTF-8'); cleanup=onCleanup(@() fclose(f));
fprintf(f,'# CLGA-ZT-DMPC 极简五图与三表交付报告\n\n');
fprintf(f,'## 1. 源码与交付物\n\n');
sources={'Attack/ApplyOriginalAttack.m','Simulation/SimulateTPF.m','Simulation/SimulateTPLFOriginal.m', ...
    'Simulation/RunCLGA20VehOriginalDMPC.m','Figures/PlotCLGAZTDMPCPaperCompact.m','Figures/ExportCLGACompactTables.m', ...
    'RunCLGA5FigCompactPipeline.m','Figures/PlotFigures.m','tests/clga_v25/TestCLGAV25Round2Regressions.m'};
for j=1:numel(sources), fprintf(f,'- `%s`\n',fullfile(project,sources{j})); end
fprintf(f,'\n图件位于 `%s`（5 张图各有矢量 PDF、可编辑 FIG 和 300 DPI PNG）。三表及 LaTeX 图注位于 `%s`。\n\n',F.figureDir,T.directory);
fprintf(f,'本轮仅补跑 TPF 和 TPLF 两组 Original DMPC。其余 16 组因子对照、15 车消融和 20 车压力工况均使用原始归档。\n\n');
fprintf(f,'### 20 车 Original DMPC 数据审计\n\n');
fprintf(f,'同口径参数源 `%s`。逐拍核验 `attack_effective_type_history`、`attack_edge_history`、脉冲编号和注入倍率。\n\n',O.parameterFile);
fprintf(f,'| 拓扑 | 车辆 × 样本 | 参数最大差 | 初态/头车/日程 | NaN/Inf | 慢漂移头部最大差 | 丢包异常/样本 | 混合偏置最大差 | 最小车距 (m) | 非正退出 | 碰撞 |\n');
fprintf(f,'| --- | --- | ---: | --- | --- | ---: | --- | ---: | ---: | ---: | ---: |\n');
for j=1:height(O.audit)
    a=O.audit(j,:);
    fprintf(f,'| %s | %d × %d | %.3g | 一致 | %d/%d | %.3g | %d/%d | %.3g | %.6f | %d | %d |\n', ...
        a.Topology,a.Num_veh,a.Num_step,a.ParameterMaxAbsDiff,a.NaNCount,a.InfCount,max(a.Slow64MaxAbsDiff,a.Slow1412MaxAbsDiff), ...
        a.PacketLossFailures,a.PacketLossSamples,a.Mixed1817MaxAbsDiff,a.MinSpacing_m,a.SolverFailCnt,a.Collision);
end
fprintf(f,['\n审计明细 `%s`。注入对比 `received_message_head_hist` 与 `sender_prediction_head_hist`。' ...
    '丢包区间核对 `packet_received_history` 和 `held_packet_used_history`。有限性检查覆盖轨迹、实际控制、' ...
    '领航参考、误差、控制拍的 `Cost` 和 `Exitflg`。通信数组在未通信位置保留占位值。\n\n'],O.auditPath);
fprintf(f,'## 2. 15 个子图的精确数据映射\n\n| 子图 | 源文件 | 变量或字段 |\n| --- | --- | --- |\n');
for j=1:size(meta,1), fprintf(f,'| %s | `%s` | `%s` |\n',meta{j,:}); end
intervals=strjoin(compose('[%.1f, %.1f)',T.info.shade(:,1),T.info.shade(:,2)),', ');
fprintf(f,'\nFig. 1 以 MAT 有效扰动掩码为准，实际为 %s s。6.0–6.5 s 的记录为空档，图中保留该空档。\n\n',intervals);
fprintf(f,'| 拓扑 | 方法 | 最大车距误差 (m) | 最大速度误差 (m/s) | 车距 RMS (m) | 速度 RMS (m/s) | 输入变化 RMS (N m) | Jfix20 × 10³ | 最小车距 (m) |\n');
fprintf(f,'| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |\n');
names=["Original DMPC","Fixed authorization","CLGA-ZT-DMPC"];
for j=1:height(O.audit)
    for k=1:numel(names)
        m=SummarizeCLGAExperimentMetrics(tracking(j,k),names(k),NaN);
        fprintf(f,'| %s | %s | %.6f | %.6f | %.6f | %.6f | %.6f | %.6f | %.6f |\n', ...
            O.audit.Topology(j),names(k),m.Ed_Peak,m.Ev_Peak,m.Ed_RMS,m.Ev_RMS,m.DeltaU_RMS, ...
            1e3*m.CommonTaskLoss_Fix20,m.MinSpacing_m);
    end
end
fprintf(f,'\nFig. 1 保留全部峰值，四个子图均使用完整纵轴，无局部插图。\n\n');
for j=1:height(F.trackingScale)
    v=F.trackingScale(j,:);
    fprintf(f,['- %s 车距与速度面板的纵轴上限分别为 %.3g m、%.3g m/s。' ...
        '12–18 s 内，C/D 车距误差包络最大差 %.6f m，占该车距面板纵轴高度 %.2f%%。\n'], ...
        v.Topology,v.SpacingAxisMax,v.VelocityAxisMax,v.LateSpacingGap,100*v.LateSpacingAxisShare);
end
fprintf(f,'\n');
fprintf(f,'Fig. 2 共 %d 窗，%d 次更新、%d 次死区保持、%d 窗无效或冻结。Fig. 4 符号一致 %d/8，有效差分 %d/%d。\n\n', ...
    T.info.windows,T.info.totals,T.info.signOK,T.info.valid,T.info.sampleCount);
fprintf(f,'## 3. 保存后图元与排版审核\n\n');
fprintf(f,'| 图 | 子图 | inset | 核验点 | MaxAbsDiff | 禁用词 | 非 Times 轴 | 加粗对象 | 有框图例 | 竖网格轴 |\n');
fprintf(f,'| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |\n');
for k=1:height(F.checks)
    v=F.checks(k,:);
    fprintf(f,'| %d | %d | %d | %d | %.12g | %d | %d | %d | %d | %d |\n',k,v.Panels,v.Insets, ...
        v.CheckedPoints,v.MaxAbsDiff,v.ForbiddenTerms,v.NonTimesAxes,v.BoldObjects,v.BoxedLegends,v.VerticalGridAxes);
end
fprintf(f,'\n明细 `%s`。\n\n',fullfile(F.outputDir,'Figure5_Compact_DataChecks.csv'));
fprintf(f,'## 4. 三表来源与复算\n\n');
fprintf(f,'Table I 为 18 行 15 车基准及消融，Table II 为 4 条受攻边、16 组因子对照和 2 行 Original DMPC，Table III 汇总终端、安全、梯度和计时。\n\n');
fprintf(f,'源数据复算及 CSV 回读共核验 %d 个数据值，全表最大绝对差 %.12g。明细 `%s`。\n\n', ...
    sum(T.checks.CheckedValues),max(T.checks.MaxAbsDiff),fullfile(F.outputDir,'Table_Compact_SourceChecks.csv'));
fprintf(f,'压力工况单车步 P95 为 %.3f–%.3f ms，均超过 100 ms。原始计时来源保留在 TimingSource。\n\n', ...
    min(T.timing.VehStep_P95_ms),max(T.timing.VehStep_P95_ms));
fprintf(f,'## 5. 全量回归\n\n%d/%d 通过，%d 失败，%d 未完成。总测试耗时 %.3f s。\n\n明细 `%s`。\n\n', ...
    nnz(tests.Passed),height(tests),nnz(tests.Failed),nnz(tests.Incomplete),sum(tests.Duration), ...
    fullfile(F.outputDir,'RegressionTests_Compact.csv'));
fprintf(f,'## 6. 一键复现\n\n');
fprintf(f,'```powershell\n& ''D:\\matlabware\\bin\\matlab.exe'' -singleCompThread -batch "cd(''%s''); RunCLGA5FigCompactPipeline(''%s'', ''%s'');"\n```\n', ...
    strrep(project,char(92),'/'),sourceRunId,outputRunId);
end
