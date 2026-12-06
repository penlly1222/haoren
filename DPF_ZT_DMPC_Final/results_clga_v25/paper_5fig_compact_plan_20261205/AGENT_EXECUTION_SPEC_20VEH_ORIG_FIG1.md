# Agent 执行指令：20 车原始 DMPC（Zheng et al.）补跑与 Fig. 1 / Table II 升级

> 请先完整阅读方案文档：`C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_compact_plan_20261205\PLAN_20VEH_ORIGINAL_DMPC_FIG1.md`  
> 工作区根目录：`C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final`  
> MATLAB 调用：`& 'D:\matlabware\bin\matlab.exe' -singleCompThread -batch "..."`

---

## 一、铁律与只读边界
1. **严禁修改受保护归档与历史绘图脚本**：`results_clga_v25/paper_5fig_20261205/`、`paper_5fig_ieee_20261205/`、`paper_unified_20261202*/`、`package2_20261204/`、`package3_20261204/`、`round3_20261130/`、`round10_final_20261202/`、`Figures/PlotCLGAZTDMPCPaper.m`、`Figures/PlotCLGAZTDMPCPaperIEEE.m`、`Figures/PlotCLGAV25Paper.m` 均严格只读（交付前须对比时间戳与 `git status` 确认 0 改动）。
2. **仅补跑 2 组仿真**：只跑 20 车 `SlowDrift_Combined` 下的 `Original DMPC`（TPF + TPLF），输出目录限定为 `results_clga_v25/paper_5fig_compact_20261205/original_dmpc_n20/`；其余 16 组 A/B/C/D、15 车消融与 20 车压力工况全部复用既有归档，严禁重跑。
3. **术语红线**：全图、全表、LaTeX 图注及交付报告中严禁出现 `V2.5`、`Legacy`、`Round10`（计数必须为 `0`）。
4. **数值严禁硬编码**：所有图元与表格指标均须从源 MAT/CSV 实时计算并经 `openfig` / CSV 回读核验（`MaxAbsDiff < 1e-12`）。

---

## 二、逐阶段实施要求

### Phase 1：向后兼容补齐 `slow_drift` 注入与仿真器接口
1. 修改 `Attack/ApplyOriginalAttack.m`：
   - 函数签名扩展为 `function [XcommAtt,XmsgAtt]=ApplyOriginalAttack(Xmsg,Xcomm,receiver,sender,sched,scenario,cfg,Ts,tNow)`（`if nargin < 9, tNow = NaN; end`）。
   - 保持现有 `mixed`、`data_bias`、`physics_envelope`、`none` 分支位级不变。
   - 新增 `if attackType == "slow_drift"` 分支，与 `Simulation/SimulateCLGAPlatoonCore.m` L1175–1186 **逐行同公式**：
     - 断言 `isfinite(tNow)`；
     - 读取 `tStartEdge`（优先 `scenario.attack_pulses(edgeIdx).start_time(sched.pulse_index(edgeIdx))`，否则 `scenario.attack_starts(edgeIdx)`）；
     - `dtDrift = max(0.0, tNow - tStartEdge + Ts)`；
     - `tauH = (0:size(Xmsg,1)-1)' * Ts`；
     - `driftRate = [0.35, 0.25]`（若 `isfield(cfg,'slow_drift_rate') && ~isempty(cfg.slow_drift_rate)` 则取 `cfg.slow_drift_rate`）；
     - `pBias = cfg.data_weight * driftRate(1) * dtDrift`，`vBias = cfg.data_weight * driftRate(2) * dtDrift`；
     - 同时对 `XmsgAtt(:,1:2)` 与 `XcommAtt(:,1:2)` 叠加 `[pBias + tauH * vBias, vBias]`。
2. 修改 `Simulation/SimulateTPF.m`：
   - 在 `attack_cfg` 初始化处增加 `attack_cfg.slow_drift_rate = [0.35, 0.25];`；
   - 第 409 行调用改为 `ApplyOriginalAttack(Xmsg_eval,Xcomm,veh,sender,sched,scenario,attack_cfg,Tim_step,t_now);`。
3. 修改 `Simulation/SimulateTPLFOriginal.m`：
   - 在 `diagnosticOverride` 读取处新增可选标志 `allow_custom_scenario = false`（仅当 `isfield(diagnosticOverride,'allow_custom_scenario') && logical(diagnosticOverride.allow_custom_scenario)` 时置为 `true`）；
   - `validate_main_scenario(scenario, allow_non20, Num_veh, allow_custom_scenario)`：当 `allow_custom_scenario` 为 `true` 时，跳过 `[3 2; 7 6; ...]` 攻击边前缀锁，但仍强制断言 `attack_edges` 为有效 `(receiver, sender)` 合法边且 `numel(attack_pulses) == size(attack_edges,1)`；默认调用行为完全不变；
   - `attackCfg` 增加 `slow_drift_rate = [0.35, 0.25]`；第 189 行调用传入 `tNow` 作为第 9 参数；
   - 第 304 行 `save(...)` 列表补入 `'time'`（修复缺失 `'time'` 字段）。
4. 修改 `tests/clga_v25/TestCLGAV25Round2Regressions.m`：
   - 末尾追加单元测试 `testOriginalAttackSlowDriftParity(testCase)`：
     - 验证 `ApplyOriginalAttack` 在 `slow_drift` 脉冲内（如 `t = 2.5, 4.0, 5.4, 11.0, 13.4 s`）输出与 `SimulateCLGAPlatoonCore` 公式最大差 `< 1e-12`；
     - 验证不传 `tNow` 调用 `slow_drift` 抛出明确错误；
     - 验证 `mixed / data_bias / physics_envelope / none` 4 类攻击在 8 参和 9 参调用下输出与原逻辑位级一致。

### Phase 2：补跑 2 组 20 车 `Original DMPC` 并过审计闸门
1. 新增 `Simulation/RunCLGA20VehOriginalDMPC.m`，签名：
   `function out = RunCLGA20VehOriginalDMPC(outputRunId, skipExisting)`（默认 `outputRunId='paper_5fig_compact_20261205'`, `skipExisting=true`）。
   - 强制校验 `outputRunId` 匹配 `^paper_5fig_compact_(?!plan_)[a-z0-9_]+$`，输出目录 `outDir = fullfile(resRoot, outputRunId, 'original_dmpc_n20')`。
   - 加载归档 `formalDir = fullfile(resRoot, 'paper_unified_20261202_platoon20')` 下的 `PlatoonParameter_20veh_T18.mat` 与 `N20_TPF_SlowDrift_Combined.mat`。
   - 硬断言 20 车物理参数（`Mass, R, Ca, Tao, Torquebound, g, f, Eta, Num_veh, Tim_step, Time_sim`）与归档 `vehicle_parameters` 偏差为 `0`；提取 `scenario = Sref.attack_configuration` 并断言 `isequal(scenario.attack_edges, [6 4; 10 9; 14 12; 18 17])` 且 `scenario.half_open_attack_intervals == true`。
   - 若 `~skipExisting || ~isfile(...)` 分别运行：
     - `SimulateTPF(scenario, outDir, 'N20_TPF_SlowDrift_OriginalDMPC', false, 'original', false, param20File, [], struct('allow_non20', true))`
     - `SimulateTPLFOriginal(scenario, outDir, 'N20_TPLF_SlowDrift_OriginalDMPC', false, param20File, struct('allow_non20', true, 'allow_custom_scenario', true))`
   - **强制口径与注入审计**（结果写出 `fullfile(outDir, 'OriginalDMPC_N20_Audit.csv')`）：
     - 校验两份新 MAT 的 `Num_veh == 20, Num_step == 181, nan_count == 0, inf_count == 0`；
     - 校验 `isequal(string(Sorig.attack_effective_type_history), string(Sref.attack_effective_type_history))`；
     - 校验边 `6←4` 与 `14←12` 上 `received_message_head_hist - sender_prediction_head_hist` 与理论 `[0.35, 0.25] * dtDrift` 逐拍最大误差 `< 1e-12`；
     - 校验边 `10←9` 在丢包窗内 `packet_received_history == 0` 且 `held_packet_used_history == true`；
     - 校验边 `18←17` 在混合 FDI 窗内头部注入偏置等于 `[+5.0, +3.0]`（`< 1e-12`）；
     - 记录并打印两份 MAT 的 `max|e_d|, max|e_v|, Ed_RMS_Attacked, Ed_RMS_Healthy, Ev_Local_RMS, DeltaU_RMS, J_fix20_x1e3, MinSpacing_m, SolverFailCnt`。
2. **纵轴尺度闸门检查（关键！）**：
   - 跑完 Phase 2 后，检查实测 `max|e_d|` 与 `max|e_v|`：
     - **情形 A（TPF `max|e_d| <= 3.5 m` 且 TPLF `max|e_d| <= 1.8 m`，三曲线同量级）**：直接进入 Phase 3，Fig. 1 采用极简三线同轴（`0 inset`）。
     - **情形 B（若某拓扑 `Original DMPC` 尖峰极大导致 `CLGA` 与 `Fixed` 在 12–18 s 间距差小于纵轴高度 6% 肉眼不可辨）**：先确保不截断任何数据，在交付说明中明确报告实测数值并先按合理纵轴完成三线绘制，同时判断是否需要在该子图说明或与用户确认是否微调纵轴方案（不要擅自违反 `Insets == 0` 规格）。

### Phase 3：同步升级 Fig. 1、Table II、LaTeX 图注与一键流水线
1. 修改 `Figures/PlotCLGAZTDMPCPaperCompact.m`（仅更新 Fig. 1 `tracking` 函数，Fig. 2–5 保持 0 退化）：
   - 读取 `fullfile(outDir, 'original_dmpc_n20', 'N20_TPF_SlowDrift_OriginalDMPC.mat')` 与 `N20_TPLF_SlowDrift_OriginalDMPC.mat`；
   - 绘制顺序（由底至顶）：
     1. 攻击阴影 `shade(ax, spans, ylim(ax), P(4,:), 0.28)`（`[2.5,6.0), [6.5,10.5), [11.0,16.0)`）；
     2. `h3 = curve(ax, O.time, max(abs(orig{k}), [], 2), P(3,:), ':', 1.15)`（`Original DMPC`，深灰点线）；
     3. `h2 = curve(ax, B.time, max(abs(baseline{k}), [], 2), P(2,:), '--', 1.20)`（`Fixed authorization`，红虚线）；
     4. `h1 = curve(ax, L.time, max(abs(signals{k}), [], 2), P(1,:), '-', 1.25)`（`CLGA-ZT-DMPC`，深蓝实线）；
   - 根据实测三线最大值选用洁净且不裁切峰值的 `limits` 与 `ticks`（确保顶留白充足，无曲线碰顶边框）；
   - 顶部无框共享图例升级为 1×4：`{'CLGA-ZT-DMPC','Fixed authorization','Original DMPC','Attack intervals'}`，水平居中于 `y = 0.940`（必要时微调字号 `7.6` 或 `ItemTokenSize=[12 7]` 确保严格单行不换行、不溢出画布）；
   - 全部 4×181 = 724 个 `Original DMPC` 点通过 `curve(...)` 自动纳入 `openfig` `verify_figure` 反查（`MaxAbsDiff < 1e-12`）。
2. 修改 `Figures/ExportCLGACompactTables.m`：
   - 在 Table II Block B 新增 2 行 20 车 `Original DMPC` 基线（`Group = "Orig."`，`Topology = "TPF"/"TPLF"`，`Scenario = "Slow drift"`，`Updated edges = NaN` 显示为 `--`），实时计算 `Ed_RMS_Attacked, Ed_RMS_Healthy, Ev_Local_RMS, J_fix20_x1e3` 并独立双通道复算纳入 `Table_Compact_SourceChecks.csv`（`< 1e-12`）；
   - 在 Table II 注脚中如实补充 20 车 `Original DMPC` 的最小车距与非正求解退出数（`Exitflg <= 0`）；
   - 更新 `write_captions` 中 Fig. 1 的 LaTeX 图注，清晰说明对比对象为 `Original DMPC (Zheng et al.)`、同 DPF 准入固定授权（C）与 `CLGA-ZT-DMPC`（D）。
3. 修改 `RunCLGA5FigCompactPipeline.m`：
   - 在调用 `PlotFigures('clga_paper_5fig_compact', ...)` 前调用 `O = RunCLGA20VehOriginalDMPC(outputRunId, true);`；
   - 第 14 行回归用例数断言更新为 `assert(height(tests)==42, ...)`；
   - 更新报告生成中的源码清单、`1a–1d` 源文件映射、Table II 行数说明与 `Original DMPC` 审计摘要。

---

## 三、强制验收清单（全部通过方可交付）
1. 运行一键复现流水线：
   `RunCLGA5FigCompactPipeline('paper_5fig_20261205', 'paper_5fig_compact_20261205')`
2. **20 车原始 DMPC 审计通过**：`OriginalDMPC_N20_Audit.csv` 确认 20 车参数 0 误差、4 边攻击注入 0 偏差（`< 1e-12`）、`nan/inf == 0`。
3. **图元与风格审计全绿**：`Figure5_Compact_DataChecks.csv` 5/5 `Passed == true`，`Panels == [4;4;3;2;2]`，`Insets == 0`，`MaxAbsDiff == 0`（Fig. 1 核验点应包含全部 3 条曲线共 2,220 点），`ForbiddenTerms / NonTimesAxes / BoldObjects / BoxedLegends / VerticalGridAxes / OtherStyleFailures` 全为 `0`。
4. **强制逐张目视审查 PNG**：使用图像读取工具重新查看 `Fig1_Platoon20_TrackingComparison.png`（及抽查 Fig. 2–5），确认三线清晰分明、顶部 1×4 无框图例单行居中无挤压、无标签重叠或曲线裁切；如有任何瑕疵必须微调重出并二次目视确认。
5. **三表核对与 IEEEtran 编译**：`Table_Compact_SourceChecks.csv` 全部 `MaxAbsDiff < 1e-12`；`tables/` 全目录禁用词为 `0`；验证三表与五条图注可无错编入 IEEEtran 双栏模板且无超宽。
6. **全量 MATLAB 回归**：`tests/clga_v25` **42/42 通过，0 失败，0 未完成**。
7. **只读归档保护核查**：`git status --short` 确认受保护历史目录与既有旧绘图脚本 0 变更；更新 `COMPACT_5FIG_DELIVERY_REPORT.md` 并汇总实测数据与复现命令。
