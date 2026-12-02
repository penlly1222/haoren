# CLGA V2.5 原方案一致性修复与分阶段验收总结 (`run_id = round6_20261201`)

- **工程根目录**: `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final`
- **方法依据**: `C:\Users\penlly\Desktop\DMPC2\CLGA_V25_Method_Final.md`
- **本轮正式归档目录**: `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201`
- **只读基线保护核查**: `baseline_pre_change`、`round2_20261129`、`round3_20261130`、`round4_20261130`、`round5_20261130` 全程只读未修改（修改文件数 = `0`）。
- **新增 MATLAB 文件核查**: **零新增 `.m` 源码、测试或脚本文件**；全部修复、单元回归与分阶段验收模式均在既有 8 个 `.m` 文件中完成。

---

## 一、逐项验收表（Steps 0–5）

| 阶段 | 状态 | 预期指标 / 判据 | 实测结果 | 样本数 / 分母 | 第一处失败 |
|---|---|---|---|---|---|
| **第 0 步：基线与配置锁定** | **通过** | 记录 MATLAB/Optim 版本、参数、种子、学习与投影配置；核对 3 类只读基线参数与种子一致；固定组与学习组仅切换 `enableUpdate` | MATLAB `25.1 (R2025a)`、Optimization Toolbox `25.1 (R2025a)`；`Ts=0.1 s, Np=20, W=10, minValid=5, lr=5.0, tauQ=1e-3, deltaMax=0.15, chiCap=1.0`；`fallbackTimeHeadway=0, authorizationMode="dual_channel", lossUseCTHSpacing=false, disableTerminalGrad=false, projectionMaxStarts=6, projectionLayer1EarlyStop=false, terminalDiffMode="strict_forward_consistent", enableSafetyFilter=true`；迟滞门控 `enabled=false [0.15, 0.35]`；异常跟驰阈值 `enabled=true, enter=[5.0 m, 3.0 m/s], recover=[4.0 m, 2.4 m/s]`；固定组与动态组配置差异字段唯一为 `enableUpdate`；7 份基线 MAT 质量/步长/种子 `100%` 匹配 | 配置项 `16` 项；只读基线 MAT `7` 份 | 无 |
| **第 1 步：雷达误差界预检** | **通过** | `enableSafetyFilter=true` 时闭环前拦截超界安全观测噪声；合法有界非零噪声安全时域零越界；零噪声基线保留声明误差界保守下移 | 1) 反例 `std=[0.2,0], bound=[0,0]` 在闭环前抛出 `CLGA:RadarNoiseExceedsSafetyBound`；<br>2) 有界非零噪声（`clipped_gaussian, seed=202601, std=[0.05,0.02], clip=[0.12,0.05], bound=[0.15,0.06]`）实测最大注入误差 `[0.120000 m, 0.050000 m/s]`，TPF/TPLF 安全预测时域越界均为 `0`（TPF `MinSpacing=7.452 m`，TPLF `19.062 m`，均零碰撞）；<br>3) 零噪声带声明界 `[0.15, 0.06]` 相比零界将 `pLeadLowerBound` 保守下移 `>= 0.156000 m` | 反例 `2` 组（TPF/TPLF）；安全观测输入核对 `3580/3580` 车拍/组；每组安全时域核对：V0 `176` 窗（无观测 `0` 拍）、普通前车 `3324` 窗（遮挡无观测 `20` 拍），共 `6` 组 20 车运行 | 反例按预期在 `veh=1, step=2 (t=0.100 s)` 拦截；合法与零噪声组无失败 |
| **第 2 步：受扰窗口回放修复** | **通过** | 在线写入 `exogTape.plantDisturbAccel` 并传入名义及各 FD 分支；旧归档按保存配置+绝对车拍恢复，未知扰动标待验证；第 62 拍及进入/退出/零扰动窗一致，式(40) `r_pred≈0.005 m/s` 判梯度无效 | 1) R5 TPLF 2 号车第 62 拍修复前 `vNext` 差 `0.005000 m/s`、`r_pred=0`（误判有效），修复后（旧归档恢复与 R6 在线记录）`uApplied`、`pNext`、`vNext`、`TNext`、`yStar_T`、`ell`、`r_pred` 偏差全为 `0`，在线与回放 `r_pred = 0.005000 m/s > 1e-6` 且一致判 `GradValid = false`；<br>2) 零扰动窗 `W02(12..21)`、进入窗 `W06(52..61)`、活动窗 `W07(62..71)`、退出窗 `W08(72..81)` 全量零偏差（`W02` `1e-4` 整窗 FD 相对误差 `3.33e-5`）；<br>3) 剥离扰动记录后自动标记 `"pending_verification_unknown_disturbance"` | R5 旧归档 `4` 窗 + 未知扰动对照 `1` 窗 + R6 新归档 `4` 窗（共 `9` 窗，`90` 个回放车拍） | 无（未知扰动对照按预期标为待验证） |
| **第 3 步：式(20a)严格终端投影差分** | **通过** | 保存名义 `u0_warm` 与求解配置，正负同时扰动 `(yBar_T, X0)`，复用六起点/可达检查/二级见证/选解规则；TPF/TPLF 覆盖内点、活动投影、边界切换（`1e-3, 1e-4, 1e-5`）；记录四项范围依据与单起点差异 | 1) 稳定样本（`Interior_P0`、`ActiveProj_S1` 非切换边）在 `1e-4` 下 `AbsErr = 2.82e-8 ~ 8.31e-7`（`RelErr = 2.74e-6 ~ 2.23e-4`）；`ActiveProj_S1` TPLF 边 `(3,1)` 在 `1e-4` 下触发单侧保护 `AbsErr = 1.60e-5`（`RelErr = 2.48e-3`）；<br>2) `BoundarySwitch_P0P1`（TPF/TPLF 边 `(3,1)`）在三尺度 `+eps` 进入 `P1`、`-eps` 留 `P0`，严格路径识别 `onesided_left_verified`（`1e-4` `RelErr = 5.11e-4 / 5.93e-4`），因更新步长需增大 `c` 与左导数方向相反，按规则冻结为 `"onesided_left_inconsistent_with_increase"`；零容差不可验证样本冻结为 `"branch_switch_frozen"`；<br>3) 与 `fast_single_start` 对照：在 `ActiveProj_S1` TPLF 第 `6` 拍（名义选解 `Layer1StartUsed=2/6`）单起点出现 `MaxStepAbsDiff_DyStar = 8.74685` | `2` 拓扑 × `3` 机制 × `2` 边 × `3` 尺度 = `36` 组逐尺度 FD 对照；`32` 个单步范围核查；梯度有效率分母：`120/120`（全车拍）、`112/112`（跟随车拍）、`216/216`（边拍，边界组 `75/75, 70/70, 135/135`） | 无（不兼容/不可验证边界均按规则显式冻结） |
| **第 4 步：异常跟驰窗口事件** | **通过** | 提交后用独立参考计算 `e_d_ind, e_v_ind`；按进入异常触发，保留触发拍损失，旧窗仅结算一次，下一拍生效新授权；覆盖正常满窗、异常截断、短窗冻结、相邻门控事件 | TPF/TPLF 1–4 号车全部窗口无重叠连续覆盖 `steps 2..26`：覆盖正常满窗（`window_complete`）、多边车异常进入截断并更新（TPF 3 号车 `W2: 7..11 -> step 12` 生效）、相邻门控短窗冻结（TPF 3 号车 `W3: 12..12, len=1<3 -> insufficient_valid_samples`）、持续异常不重复截断（`W4: 13..16`）、异常短窗冻结（TPF 4 号车 `W3: 12..13, len=2<3 -> cAfter==cBefore`）；`OnlineNextStepAuthExactMatch = 45/45`，回放偏差 `0` | `45` 个结算窗口（TPF `23` 窗 + TPLF `22` 窗） | 无 |
| **第 5 步：正式回归与 `h=0` 闭环** | **通过（代码一致性） / 分工况判定性能** | 全套 CLGA 测试通过；旧模式 11 字段一致；20 车 TPF/TPLF `h=0` 固定/动态配对及 `h=0, c=0` 核查（TPF `h=0, c=0` 若失败保留首败车拍与 MAT） | 1) 单元测试 `24/24` 全通过；旧模式 11 字段对 `baseline_pre_change` 与 `round5_20261130` 共 `44/44` 项 `MaxAbsDiff = 0`；<br>2) `SlowDrift_Combined (h=0)`：TPF 动态较固定损失 `-8.99%`（`0.001470->0.001337`）、`DeltaU_RMS -6.53%`（`76.23->71.25 N·m`），零碰撞零失败；TPLF 动态较固定损失 `-9.67%`（`2.778e-4->2.509e-4`）、`DeltaU_RMS -4.74%`（`45.34->43.19 N·m`），零碰撞零失败；<br>3) `Fallback-only (h=0, c=0)`：TPLF 零碰撞通过（`MinSpacing=19.8029 m`）；TPF 复现 R2 串不稳定级联碰撞（`MinSpacing=-46.1712 m`），完整保留首败车拍与 MAT | 测试 `24` 项；旧模式字段 `44` 项；20 车闭环 `6` 组 + R2 对照 `2` 组（每组 `3600` 控制车拍、`6660` 边拍） | **工况性能失败样本**：`N20_TPF_OrigH0_FallbackOnly_c0` 首个主求解失败/回退 `step=67 (6.6s), veh=10`；首个 `proven_empty` `step=103 (10.2s), veh=11`；首个 `<dMin` `step=107 (10.6s), veh=11`；首次碰撞 `step=112 (11.1s), veh=11` |

### 四条可直接定位的关键证据

1. **噪声反例拦截证据**：`results_clga_v25/round6_20261201/step1_radar_bound/Step1_Counterexample_Interception.csv` 第 2 行 —— `radarSeed=202601, radarNoiseStd=[0.2, 0], radarErrorBound=[0, 0]` 在进入闭环前被 `SimulateCLGAPlatoonCore.m:288` 拦截：`CLGA:RadarNoiseExceedsSafetyBound`（`veh=1, step=2, t=0.100s, component=position, actual=0.158361 m, declaredBound=0.000000 m`）。
2. **第 62 拍受扰回放证据**：`results_clga_v25/round6_20261201/step2_disturb_replay/Step2_Veh2_Step62_BeforeAfter.csv` 第 2–5 行及 `N20_TPLF_Occlusion_Brake_Disturb_R6.mat`（`clga_results.window_records{2}{7}`，`startStep=62`）—— 修复前 `vNext` 偏差 `0.005000 m/s`、`r_pred=0`；修复后 `uApplied=586.245996 N·m`、`vNext=11.746782 m/s`、`yStar_T=[93.971908, 13.967342]`、`ell=0.006009291` 偏差均为 `0`，在线与回放 `r_pred = 0.005000 m/s` 一致判 `GradValid = 0`。
3. **活动投影严格差分证据**：`results_clga_v25/round6_20261201/step3_strict_terminal_fd/Step3_ActiveProj_S1_TPLF.mat`（`clga_results.window_records{3}{1}`）及 `Step3_StepProjectionScope_Audit.csv` 第 28 行、`Step3_StrictVsFast_Comparison.csv` 第 6–7 行 —— 第 `6` 拍（窗内 `h=5`）前向六起点选解落在 `Layer1StartUsed = 2`（`Layer1Objective = 0.218781`），严格路径使用 `nominal_step_u0_warm` + 6 起点与整窗 FD 在 `1e-4` 下误差仅 `2.69e-7`（边 `3,2`）/ `1.60e-5`（边 `3,1`），而旧单起点路径在该拍产生 `MaxStepAbsDiff_DyStar = 8.74685`。
4. **异常跟驰截断证据**：`results_clga_v25/round6_20261201/step4_abnormal_window_events/Step4_AbnormalEvents_TPF.mat`（`clga_results.window_records{3}{2..3}` 与 `window_records{4}{3}`）及 `Step4_WindowEvents_BoundaryAudit.csv` 第 14、15、21 行 —— 3 号车 `WinIdx=2 (steps 7..11, t=1.0s)` 因 `e_d_ind = 0.117828 m > 0.105 m` 触发 `abnormal_tracking_truncated`，保留末拍损失 `0.00263917`，单次结算将 `c` 由 `[0.35, 0.35]` 更新为 `[0.5, 0.5]` 并在 `step=12` 立即生效；紧邻 `step=12` 因丢包触发 `gate_transition_truncated`（`len=1<3` 冻结）；4 号车 `WinIdx=3 (steps 12..13, len=2<3)` 触发异常截断并因样本不足保持 `cAfter == cBefore = [0.5, 0.569789]`。

---

## 二、修改清单

**新增文件说明**：无任何新增 `.m` 文件；仅在正式结果目录 `results_clga_v25/round6_20261201/` 下产出实验 MAT、CSV、测试日志及本结题报告。

| 文件绝对路径 | 关键函数 / 行号 | 修改内容 | 对应方法公式 / 章节 | 覆盖测试 |
|---|---|---|---|---|
| `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Algorithm\CLGADefaultOptions.m` | `CLGADefaultOptions` (`L59-L60, L98, L138-L142, L174-L185, L226-L233`) | 新增有界雷达噪声配置（`radarNoiseMode`, `radarNoiseClip`）、严格终端差分默认项（`terminalDiffMode="strict_forward_consistent"`）及异常跟驰进入/恢复阈值配置与不变量断言、溯源元数据 | §2.4、式(20a)、§6.2、§9.3 | `testOptionsAndProvenance`, `testRound6RadarBoundDisturbReplayAndStrictTerminalFD`, `testRound6AbnormalCarFollowingWindowEvents` |
| `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Algorithm\ProjectCLGATerminal.m` | `ProjectCLGATerminal`, `finalize_projection` (`L47-L50, L94-L98, L241-L244, L330-L343`) | 在全部返回分支显式导出 `candidateReachable`、`witnessFeasible`、`locallyConverged`、`globalOptimalityBasis` 四项认证依据字段 | 式(16)–(21)、§5.2–5.3 | `testCase4ReachableCandidateAndWitnessInvariance`, `testRound6RadarBoundDisturbReplayAndStrictTerminalFD` |
| `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Algorithm\StepCLGAVehicle.m` | `StepCLGAVehicle` (`L43-L54, L213-L215`) | 在单步输出记录中保存名义终端投影使用的原始热启动 `u0_warm` 与实际生效投影求解配置 `projOptsUsed` | 式(17)–(19)、式(20a) | `testRound6RadarBoundDisturbReplayAndStrictTerminalFD` |
| `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Algorithm\DifferentiateCLGAStep.m` | `DifferentiateCLGAStep`, `pack_proj_pert_diag` (`L101-L105, L128-L270, L352-L353, L879-L890`) | 建立默认严格前向一致式(20a)路径：使用 `stepRec.u0_warm` 与 `projOptsUsed`（保留 Step 1 可达检查、六起点 SQP、Layer-2 见证与相同选解规则）同时正负扰动 `(yBar_T, X0)`；保留 `fast_single_start` 仅作显式性能对照并导出 `termFdTime_s` 与 `termProjDiag` | 式(20a)、式(21) | `testS1ActiveProjectionMultiEpsBothTopologies`, `testBranchAwareTerminalFDAndOneSidedUpdateRules`, `testRound6RadarBoundDisturbReplayAndStrictTerminalFD` |
| `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Algorithm\ReplayCLGAWindow.m` | `ReplayCLGAWindow`, `run_single_branch`, `resolve_step_disturbance` (`L122-L169, L276-L299, L352-L354, L379-L383, L475-L477, L663-L718`) | 名义与全部整窗 FD 分支统一解析并向 `StepCLGAVehicle` 传入每拍扰动标量（优先 `exogTape.plantDisturbAccel`，旧归档按 `clgaOpts.plantDisturbAccel` + 绝对 `step` 恢复，无法确定时标为 `pending_verification_unknown_disturbance`）；补充逐尺度终端输出、残差与耗时记录 | 式(27)–(28)、式(38)–(40) | `testCase6And9ExactKKTVsClosedLoopWindowFD`, `testRound6RadarBoundDisturbReplayAndStrictTerminalFD`, `testRound6AbnormalCarFollowingWindowEvents` |
| `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Simulation\SimulateCLGAPlatoonCore.m` | `SimulateCLGAPlatoonCore`, `settle_window` (`L245-L311, L373-L407, L652-L655, L707-L708, L795-L838, L900-L920, L954-L999, L1419-L1451`) | 1) 噪声生成后、闭环启动前核查进入安全观测的实际雷达噪声是否落在声明 `radarErrorBound` 内并导出 `radar_noise_audit`；<br>2) 在线将每拍实际 `plantDisturbAccel` 写入 `exogTape`；<br>3) 提交后基于独立评价参考实现异常跟驰进入触发截断、恢复迟滞、单窗单次结算与短窗冻结；<br>4) 导出投影四项依据历史与 `grad_validity_summary` 梯度有效率分母 | §2.4、式(24)–(25)、式(38)–(40)、§9.3 | 全套 24 项测试（尤其 `testRound6RadarBoundDisturbReplayAndStrictTerminalFD` 与 `testRound6AbnormalCarFollowingWindowEvents`） |
| `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\tests\clga_v25\TestCLGAV25Round2Regressions.m` | `testRound6RadarBoundDisturbReplayAndStrictTerminalFD`, `testRound6AbnormalCarFollowingWindowEvents` (`L862-L1134`) | 新增覆盖第 1–4 步全部通过判据与反例拦截的两项综合单元回归测试 | 第 1–4 步全部对应公式 | `runtests('tests/clga_v25')`（`24/24` 通过） |
| `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Simulation\RunCLGAV25Round2Experiments.m` | `RunCLGAV25Round2Experiments` 及 `run_r6_step0..step5` (`L32-L35, L108-L125, L2026-L3025`) | 新增 `R6_STEP0`–`R6_STEP5` 与 `R6_ALL` 分阶段正式验收运行与 MAT/CSV 导出逻辑 | 第 0–5 步验收规范 | `round6_20261201` 全阶段正式运行验证 |

---

## 三、正式原始结果清单（`round6_20261201`）

- **测试日志与旧模式兼容回归**：
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\logs\test_suite_24tests.log`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\legacy_regression\Legacy_11Field_Compatibility_PreChange_And_R5.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\legacy_regression\TPF_Legacy_NoAttack_R2.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\legacy_regression\TPLF_Legacy_NoAttack_R2.mat`
- **第 0 步（基线与生效配置清单）**：
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step0_manifest\Step0_Effective_Config.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step0_manifest\Step0_ReadOnly_Baselines.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step0_manifest\Step0_Manifest.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\PlatoonParameter_20veh_T18_Constructed.mat`
- **第 1 步（雷达误差界拦截与安全覆盖）**：
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step1_radar_bound\Step1_Counterexample_Interception.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step1_radar_bound\Step1_RadarNoise_SafetyCoverage_Audit.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step1_radar_bound\N20_TPF_BoundedRadarNoise_HardBrake_R6.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step1_radar_bound\N20_TPLF_BoundedRadarNoise_HardBrake_R6.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step1_radar_bound\N20_TPF_ZeroNoise_WithDeclBound_HardBrake_R6.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step1_radar_bound\N20_TPLF_ZeroNoise_WithDeclBound_HardBrake_R6.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step1_radar_bound\N20_TPF_ZeroNoise_ZeroBound_HardBrake_R6.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step1_radar_bound\N20_TPLF_ZeroNoise_ZeroBound_HardBrake_R6.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step1_radar_bound\Step1_Summary.mat`
- **第 2 步（第 62 拍修复前后对照与完整受扰窗回放）**：
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step2_disturb_replay\Step2_Veh2_Step62_BeforeAfter.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step2_disturb_replay\Step2_DisturbedWindow_FullAudit.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step2_disturb_replay\N20_TPLF_Occlusion_Brake_Disturb_R6.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step2_disturb_replay\Step2_Summary.mat`
- **第 3 步（严格六起点式 20a 方向差分、逐尺度 FD 与范围依据）**：
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step3_strict_terminal_fd\Step3_PerScale_TerminalFD_Audit.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step3_strict_terminal_fd\Step3_StepProjectionScope_Audit.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step3_strict_terminal_fd\Step3_StrictVsFast_Comparison.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step3_strict_terminal_fd\Step3_BoundarySwitch_And_Freeze_Audit.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step3_strict_terminal_fd\Step3_GradValidityDenominators.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step3_strict_terminal_fd\Step3_Interior_TPF.mat`、`Step3_Interior_TPLF.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step3_strict_terminal_fd\Step3_ActiveProj_S1_TPF.mat`、`Step3_ActiveProj_S1_TPLF.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step3_strict_terminal_fd\Step3_BoundarySwitch_TPF.mat`、`Step3_BoundarySwitch_TPLF.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step3_strict_terminal_fd\Step3_Summary.mat`
- **第 4 步（异常跟驰窗口事件边界核查）**：
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step4_abnormal_window_events\Step4_WindowEvents_BoundaryAudit.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step4_abnormal_window_events\Step4_AbnormalEvents_TPF.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step4_abnormal_window_events\Step4_AbnormalEvents_TPLF.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\step4_abnormal_window_events\Step4_Summary.mat`
- **第 5 步（20 车原公式 `h=0` 固定/动态授权配对与 `h=0, c=0` Fallback-only）**：
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\original_h0_closed_loop\Step5_OriginalFormula_ClosedLoop_Metrics.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\original_h0_closed_loop\Step5_SlowDrift_OrigH0_Edge64_1412.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\original_h0_closed_loop\Step5_FallbackOnly_c0_h0_FirstFailureAudit.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\original_h0_closed_loop\N20_TPF_OrigH0_SlowDrift_Fixed.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\original_h0_closed_loop\N20_TPF_OrigH0_SlowDrift_Dynamic.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\original_h0_closed_loop\N20_TPLF_OrigH0_SlowDrift_Fixed.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\original_h0_closed_loop\N20_TPLF_OrigH0_SlowDrift_Dynamic.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\original_h0_closed_loop\N20_TPF_OrigH0_FallbackOnly_c0.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\original_h0_closed_loop\N20_TPLF_OrigH0_FallbackOnly_c0.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round6_20261201\original_h0_closed_loop\Step5_Summary.mat`

---

## 四、复现命令

```powershell
# 1. 全套 24 项 CLGA V2.5 单元与回归测试
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); res = runtests('tests/clga_v25'); disp(table(res)); assert(all([res.Passed]));"

# 2. 按阶段或全量重跑第六轮正式验收（run_id = 'round6_20261201'，也可换任意新 run_id）
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); RunCLGAV25Round2Experiments('round6_20261201', 'R6_ALL');"
# 单步独立入口：'R6_STEP0' | 'R6_STEP1' | 'R6_STEP2' | 'R6_STEP3' | 'R6_STEP4' | 'R6_STEP5'

# 3. 独立重现关键反例与核心数值（直接从源码与 MAT 复核）：
# 3a) 雷达超界反例（std=[0.2,0], bound=[0,0], seed=202601 -> 闭环前拦截 veh=1, step=2）
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); try, SimulateTPF(struct('attack_type','none'), tempdir, 'ce_rad', false, 'proposed', true, 'Parameters/PlatoonParameter_15veh_T18.mat', [], struct('tpf_reference_mode','zheng'), struct('enabled',true,'enableSafetyFilter',true,'radarSeed',202601,'radarNoiseStd',[0.2,0],'radarErrorBound',[0,0])); catch ME, fprintf('%s: %s\n', ME.identifier, ME.message); end"

# 3b) 第五轮 TPLF 2 号车第 62 拍受扰回放核查
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); S = load('results_clga_v25/round5_20261130/disturb_aligned/N20_TPLF_Occlusion_Brake_Disturb_R5.mat'); w7 = S.clga_results.window_records{2}{7}; rep = ReplayCLGAWindow(w7.snapshot, w7.exogTape, w7.cBefore, S.clga_options, struct('computeFD',false)); fprintf('dvNext=%.3e, r_pred_on=%.6f, r_pred_rep=%.6f, gradValid=%d\n', abs(rep.nominalBranch.stepRecs{1}.X_next(2)-S.Velocity(62,2)), S.clga_results.r_pred_hist(62,2), rep.nominalBranch.diffRecs{1}.r_pred, all(rep.nominalBranch.diffRecs{1}.edgeGradValid));"

# 3c) 活动投影严格六起点式(20a) vs 整窗闭环 FD 核查
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); S = load('results_clga_v25/round6_20261201/step3_strict_terminal_fd/Step3_ActiveProj_S1_TPLF.mat'); w = S.clga_results.window_records{3}{1}; rep = ReplayCLGAWindow(w.snapshot, w.exogTape, w.cBefore, S.clga_options, struct('computeFD',true,'fdEpsList',[1e-3,1e-4,1e-5])); disp(struct2table(rep.fdReport.perEdge));"

# 3d) 20 车 TPF h=0, c=0 Fallback-only 首败定位复核
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); T = readtable('results_clga_v25/round6_20261201/original_h0_closed_loop/Step5_FallbackOnly_c0_h0_FirstFailureAudit.csv'); disp(T);"
```

---

## 五、结论边界

1. **原公式代码一致性：通过**
   - 对照《CLGA_V25_Method_Final.md》，雷达安全观测误差界预检（§2.4 / §6.2）、受扰窗口在线记录与跨分支一致回放及式(40)名义残差筛查、式(20a)与前向六起点选解严格一致的终端投影方向求导及四项认证依据记录、提交后基于独立参考的异常跟驰窗口进入截断与短窗冻结（§9.3），以及旧模式 11 字段完全兼容回归（`44/44` 零差异）和 24 项单元测试已全部通过。
2. **已通过的闭环工况性能**：
   - **20 车 TPF 与 TPLF 原公式 `h=0` `SlowDrift_Combined` 固定/动态授权配对**：两组均零碰撞、零求解失败、零安全下界越界（`0/176` V0、`0/3344` 普通前车）；动态授权相比固定授权在 TPF 上降低任务损失 `8.99%`、降低 `DeltaU_RMS` `6.53%`（漂移边 `(6,4)` 压至 `0.1770`、`(14,12)` 压至 `0.2048`），在 TPLF 上降低任务损失 `9.67%`、降低 `DeltaU_RMS` `4.74%`（漂移边 `(6,4)` 压至 `0.3542`、`(14,12)` 压至 `0.2591`）。
   - **20 车 TPLF 原公式 `h=0, c=0` Fallback-only（`NoAttack`）**：依托可信头车锚点 `V0_trusted`，全程零碰撞、零求解失败、零投影触发（`MinSpacing = 19.8029 m`），与第二轮基线逐位一致。
   - **20 车 TPF 与 TPLF 有界非零雷达噪声急刹（`hard_braking` + 局部遮挡）**：全时域安全覆盖零越界、零碰撞（`MinSpacing = 7.4521 m / 19.0619 m`）。
3. **未通过的工况性能及待验证边界（与代码一致性分开判定）**：
   - **20 车 TPF 原公式 `h=0, c=0` Fallback-only（`NoAttack`）性能不通过（符合原方案适用边界预期）**：在无头车 `V0` 锚点的纯前车拓扑（`veh >= 3`）下完全撤除通信授权（`c=0`）并采用恒定间距局部后备（`h=0`）时，长车队发生已知的固定间距串不稳定放大级联。复现条件：`fallbackTimeHeadway=0, initialAuthorization=0, enableUpdate=false, radarSeed=202601`；原始记录位于 `results_clga_v25/round6_20261201/original_h0_closed_loop/N20_TPF_OrigH0_FallbackOnly_c0.mat` 与 `Step5_FallbackOnly_c0_h0_FirstFailureAudit.csv`（首个主求解失败/回退：`step=67, t=6.6s, veh=10`；首个安全集 `proven_empty`：`step=103, t=10.2s, veh=11`；首个间距 `< dMin=5m`：`step=107, t=10.6s, veh=11`；首次碰撞：`step=112, t=11.1s, veh=11`；最小间距 `-46.1712 m`）。
   - **后续独立实验边界**：终端融合加权改造、TPF 完全撤权下的 CTH 时距策略优化，以及非凸多起点终端投影的全局最优性形式化证明，不在本轮原公式一致性验收范围内，保持为后续独立研究项。
