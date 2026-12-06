# 20 车原始 DMPC（Zheng et al.）同口径补跑与 Fig. 1 / Table II 升级执行方案

> 生成日期：2026-12-05  
> 工作区：`C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final`  
> 目标：在**严格同车数（N = 20）、同车辆参数、同 `SlowDrift_Combined` 复合攻击日程**下，补跑 TPF 与 TPLF 两组 `Original DMPC`（Zheng et al., *IEEE TCST* 2017）闭环仿真，将极简五图的 **Fig. 1** 升级为三线对比（`CLGA-ZT-DMPC` vs `Fixed authorization` vs `Original DMPC`），并同步更新 **Table II**、**LaTeX 图注**与**全量回归验证**。  
> 红线约束：**不修改任何既有历史归档（`paper_5fig_20261205`、`paper_unified_20261202*`、`paper_5fig_ieee_20261205` 等），严格向后兼容既有 15 车测试与原绘图脚本。**

---

## 一、现状核查与必须先补齐的 3 处底层缺口

经核查源码，仓库已完整集成 Zheng et al. (2017) 原始 DMPC（`SimulateTPF(..., "original")` 与 `SimulateTPLFOriginal`），但直接跑 20 车 `SlowDrift_Combined` 前存在 3 处必须精准修补的缺口：

| # | 文件 | 当前缺口 | 向后兼容修补方案 |
|---|---|---|---|
| 1 | `Attack/ApplyOriginalAttack.m` | 仅实现 `mixed / data_bias / physics_envelope`，**缺少 `slow_drift` 分支**，直接跑会导致边 `6←4` 与 `14←12` 慢漂移静默失效 | 增加可选第 9 参数 `tNow`（默认 `NaN`）与 `cfg.slow_drift_rate`（默认 `[0.35, 0.25]`），按 `SimulateCLGAPlatoonCore.m` L1175–1186 **逐行同公式**实现 `slow_drift` 注入；若 `attackType=="slow_drift"` 且 `~isfinite(tNow)` 直接报错 |
| 2 | `Simulation/SimulateTPF.m`<br>`Simulation/SimulateTPLFOriginal.m` | 调用 `ApplyOriginalAttack` 未传入当前时刻 `t_now` / `tNow`；`SimulateTPLFOriginal.m` 的 `validate_main_scenario` 硬锁攻击边为 `[3 2; 7 6; ...]`，且 `save(...)` 漏存 `'time'` 变量 | (a) 两处均传入 `t_now`/`tNow` 及 `slow_drift_rate = [0.35, 0.25]`；<br>(b) `SimulateTPLFOriginal.m` 在 `diagnosticOverride` 增加可选开关 `allow_custom_scenario`（默认 `false`，不弱化既有 15 车默认断言）；<br>(c) `SimulateTPLFOriginal.m` 的 `save(...)` 列表补入 `'time'` |
| 3 | 参数与攻击日程一致性 | 需保证 20 车 `Original DMPC` 与归档 C/D 组（`N20_TPF_SlowDrift_Combined.mat`）使用完全一致的 20 车物理参数与攻击日程 | 新建独立运行入口 `Simulation/RunCLGA20VehOriginalDMPC.m`，直接读取归档 `paper_unified_20261202_platoon20/PlatoonParameter_20veh_T18.mat` 与归档 `SlowDrift_Combined` 的 `attack_configuration`，运行前做字段一致性硬断言 |

---

## 二、分阶段执行计划（Phase 1 → Phase 4）

### Phase 1：向后兼容补齐 `slow_drift` 注入与仿真器接口（改动最小化）
1. 修改 `Attack/ApplyOriginalAttack.m`：
   ```matlab
   function [XcommAtt,XmsgAtt]=ApplyOriginalAttack(Xmsg,Xcomm,receiver,sender,sched,scenario,cfg,Ts,tNow)
   ```
   当 `attackType == "slow_drift"` 时：
   - 断言 `nargin >= 9 && isfinite(tNow)`；
   - 取脉冲起止时刻 `tStartEdge`（优先从 `scenario.attack_pulses(edgeIdx).start_time(sched.pulse_index(edgeIdx))` 读取）；
   - 计算 `dtDrift = max(0.0, tNow - tStartEdge + Ts)`、`tauH = (0:size(Xmsg,1)-1)' * Ts`；
   - 取 `driftRate = [0.35, 0.25]`（若 `isfield(cfg,'slow_drift_rate')` 则用该值）；
   - `pBias = cfg.data_weight * driftRate(1) * dtDrift`，`vBias = cfg.data_weight * driftRate(2) * dtDrift`；
   - 同步叠加至 `XmsgAtt` 与 `XcommAtt` 的位置列（`+ pBias + tauH * vBias`）与速度列（`+ vBias`）。
2. 修改 `Simulation/SimulateTPF.m`（约 L409）与 `Simulation/SimulateTPLFOriginal.m`（约 L30、L95、L189、L304）：
   - `attack_cfg.slow_drift_rate = [0.35, 0.25]`，传入 `t_now`/`tNow`；
   - `SimulateTPLFOriginal.m` 支持 `diagnosticOverride.allow_custom_scenario = true` 跳过主攻击边前缀硬锁，但仍强制检查 `attack_edges` 与 `attack_pulses` 维度合法性；`save(...)` 补入 `'time'`。
3. 立即补充 1 项单元测试 `testOriginalAttackSlowDriftParity`（放入 `tests/clga_v25/TestCLGAV25Round2Regressions.m`）：
   - 核验 `ApplyOriginalAttack` 在 `slow_drift` 下输出与 `SimulateCLGAPlatoonCore` 注入公式逐点差 `< 1e-12`；
   - 核验 `mixed / data_bias / physics_envelope / none` 四类既有行为与修改前 0 偏差。

---

### Phase 2：补跑 2 组 20 车 `Original DMPC` 仿真与物理口径审计（闸门检查）
新建 `Simulation/RunCLGA20VehOriginalDMPC.m`，输出目录固定为：
`results_clga_v25/paper_5fig_compact_20261205/original_dmpc_n20/`

1. **输入对齐与强断言**：
   - 加载 `paper_unified_20261202_platoon20/PlatoonParameter_20veh_T18.mat`；
   - 加载 `paper_unified_20261202_platoon20/N20_TPF_SlowDrift_Combined.mat` 提取 `scenario = S.attack_configuration`，断言 20 车参数（`Mass, R, Ca, Tao, Torquebound, g, f, Eta`）与归档 `vehicle_parameters` 逐元素一致（`MaxAbsDiff == 0`），且 `attack_edges == [6 4; 10 9; 14 12; 18 17]`、`half_open_attack_intervals == true`。
2. **运行 2 组闭环仿真**：
   - **TPF**：`SimulateTPF(scenario, outDir, 'N20_TPF_SlowDrift_OriginalDMPC', false, 'original', false, param20File, [], struct('allow_non20', true))`
   - **TPLF**：`SimulateTPLFOriginal(scenario, outDir, 'N20_TPLF_SlowDrift_OriginalDMPC', false, param20File, struct('allow_non20', true, 'allow_custom_scenario', true))`
3. **强制闸门核查（写入 `OriginalDMPC_N20_Audit.csv`）**：
   - **完整性**：`Num_veh == 20`、`Num_step == 181`、`nan_count == 0`、`inf_count == 0`；如实记录 `solver_failure_count`（`Exitflg <= 0` 次数）与 `minGap`（是否发生碰撞）。
   - **攻击注入逐拍一致性**：
     - `isequal(Sorig.attack_effective_type_history, Sclga.attack_effective_type_history)` 必须为 `true`；
     - 边 `6←4` 与 `14←12` 上，实测注入偏置 `received_message_head_hist - sender_prediction_head_hist` 与理论 `[0.35, 0.25] * dtDrift` 逐拍误差 `< 1e-12`；
     - 边 `10←9` 在 `[4.5, 6.0)` 与 `[12.0, 13.0)` 期间 `packet_received_history == 0` 且 `held_packet_used_history == true`；
     - 边 `18←17` 在 `[8.5, 10.5)` 与 `[14.0, 15.5)` 期间注入偏置等于 `[+5.0 m, +3.0 m/s]`。
   - **纵轴尺度闸门（决定 Fig. 1 呈现方式）**：
     - 输出 `Original DMPC / Fixed / CLGA` 三者的 `max|e_d|`、`max|e_v|`、`Ed_RMS`、`Ev_RMS`、`DeltaU_RMS`、`J_fix20`、`minGap`。
     - **分支判据**：
       - **情形 A（预期，TPF `max|e_d| <= 3.5 m`、TPLF `max|e_d| <= 1.5 m` 且三者同量级）**：Fig. 1 直接三线同轴绘制，零 inset，一图尽显宏观压制 + 微观优于固定授权！
       - **情形 B（极端尖峰，若 `Original DMPC` 某拍冲高至 `> 4 m` 导致 `CLGA` 与 `Fixed` 被压扁至轴高 `< 10%`）**：停下汇报实测数值，经确认后择优采用（例如：① Fig. 1(a)(c) 保留三线并在空白区加 1 个极简局部放大框展示 12–18 s `CLGA vs Fixed`；或 ② 采用纵轴合理截断+标注真实峰值），**绝不静默压缩或截断数据**。

---

### Phase 3：同步升级 Fig. 1、Table II、LaTeX 图注与一键流水线
1. **升级 Fig. 1（`Figures/PlotCLGAZTDMPCPaperCompact.m`）**：
   - 加载 `original_dmpc_n20/N20_{TPF,TPLF}_SlowDrift_OriginalDMPC.mat`；
   - 图层绘制顺序（由底至顶，确保主方法最醒目）：
     1. 3 段真实有效攻击阴影 `[2.5, 6.0)`、`[6.5, 10.5)`、`[11.0, 16.0)`（浅灰 `#D9D9D9`, `FaceAlpha = 0.28`）；
     2. `Original DMPC`（深灰点线 `#595959`, `':'`, `LineWidth = 1.15`）；
     3. `Fixed authorization`（红虚线 `#C8372D`, `'--'`, `LineWidth = 1.20`）；
     4. `CLGA-ZT-DMPC`（深蓝实线 `#00529B`, `'-'`, `LineWidth = 1.25`）。
   - 顶部无框共享图例升级为 1×4：`CLGA-ZT-DMPC`、`Fixed authorization`、`Original DMPC`、`Attack intervals`（确保单行无换行、水平居中、与上排顶框留白均衡）。
   - 按实测三线峰值自动选用洁净整数/整小数纵轴上限与刻度（绝不裁切 `Original DMPC` 峰值），并将 4×181 = 724 个 `Original DMPC` 采样点纳入 `verify_figure` 零误差 `openfig` 反查（Fig. 1 总核验点从 1,496 增至 2,220）。
2. **升级 Table II（`Figures/ExportCLGACompactTables.m`）**：
   - 在 Table II Block B（20 车对比矩阵）顶部或底部新增 `Orig.` 分组 2 行（`Orig. | TPF | Slow drift` 与 `Orig. | TPLF | Slow drift`），实时计算 `Attacked RMS`、`Healthy RMS`、`Local speed RMS`、`Jfix20 (×10^-3)`，并将 `Updated edges` 标为 `--`（无授权更新机制），全部纳入 `Table_Compact_SourceChecks.csv` 独立复算与 CSV 回读核验（`< 1e-12`）。
   - 若 20 车 `Original DMPC` 出现 `Exitflg <= 0` 或最小车距显著下降，在 Table II 注脚如实注明求解器非正退出数与最小车距。
3. **升级 Fig. 1 LaTeX 图注（`FIGURE_CAPTIONS_IEEE.tex`）**：
   - 明确说明 Fig. 1 对比了无防护原始 DMPC（Zheng et al.）、同 DPF 准入固定授权（C）与完整 CLGA-ZT-DMPC（D），在完全相同的 20 车参数与三段复合攻击下运行。
4. **串联 `RunCLGA5FigCompactPipeline.m`**：
   - 在绘图与导表前自动调用 `RunCLGA20VehOriginalDMPC(..., skipExisting=true)`，确保单条命令即可完整复现（含缺失时自动生成、已存在时跳过复用）。

---

### Phase 4：全量验收与交付红线
1. **重新渲染并目视审查 Fig. 1 PNG**（确认三线层次清晰、顶部 1×4 无框图例无挤压、纵轴刻度无重叠、`(a)(b)` 行间留白均衡，其余 Fig. 2–5 零退化）。
2. **自动化审计全绿**：
   - `Figure5_Compact_DataChecks.csv`：5/5 `Passed = true`，`MaxAbsDiff = 0`，`Panels = [4,4,3,2,2]`，`Insets = 0`（情形 A 下），`ForbiddenTerms / NonTimesAxes / BoldObjects / BoxedLegends / VerticalGridAxes` 全为 `0`；
   - `Table_Compact_SourceChecks.csv`：全表 `MaxAbsDiff < 1e-12`；
   - IEEEtran 双栏编译验证三表与图注无超宽。
3. **全量 MATLAB 回归**：`tests/clga_v25` 全部通过（原 41 项 + 新增 `testOriginalAttackSlowDriftParity` = **42/42 通过，0 失败**）。
4. **只读保护核查**：`git status --short` 确认受保护历史归档与既有 `PlotCLGAZTDMPCPaper.m` / `PlotCLGAZTDMPCPaperIEEE.m` / `PlotCLGAV25Paper.m` 0 改动；输出更新后的交付与核验报告。
