# CLGA V2.5 第三节验收、正式消融与 20 车扩展实验报告

> **工程根目录**：`C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final`  
> **运行环境**：MATLAB R2025a (`25.1.0.2943329`) + Optimization Toolbox `25.1`（Windows 11）  
> **结果目录**：`results_clga_v25/`（原 `results_main_comparison_15veh_tpf_tplf_directevidence/` 及 15 车正式参数文件保持未改动）

---

## 1. 第一阶段与第三节核心改动与新增文件对照

| 模块 | 文件 | 职责与关键实现 |
|---|---|---|
| 原入口扩展 | [SimulateTPF.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPF.m) / [SimulateTPLFProposed.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPLFProposed.m) | 末尾分别追加可选第 10 / 第 9 参数 `clgaOptions`；默认空走旧路径（与改造前基线最大绝对误差 `0.000e+00`） |
| 求解器与移位 | [SolveValidatedDMPC.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/SolveValidatedDMPC.m) / [BuildSolverDiagnostic.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/BuildSolverDiagnostic.m) / [UpdateAssumedTrajectory.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/UpdateAssumedTrajectory.m) | `run_attempt` 捕获第 5 输出 `lambda`（`eqnonlin/lower/upper`）；固定目标重试支持 `witness_start`；移位尾部支持显式传入名义 `vStar_T` |
| 配置与动力学 | [CLGADefaultOptions.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/CLGADefaultOptions.m) / [RolloutCLGADynamics.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/RolloutCLGADynamics.m) | 隔离 `windowLength/learningRate/rhoSens/Qfb/W_T/R_U`，记录校准后 `trust_params_loaded` 与溯源；复用 `VehicleDynamics` 及解析一阶 Jacobian |
| 模块 A | [BuildCLGAReferences.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/BuildCLGAReferences.m) | 拆分 `packetValid/obsValid/shiftValid/phyValid`；不可观测边仅用时标重叠与发送车型物理包络；支持 `dual_channel` 与 `running_only` 消融；首包缺包走无通信路径 |
| 模块 B | [ProjectCLGATerminal.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/ProjectCLGATerminal.m) | 式（17a/b）可行优先检查 → 式（17）纯 2D `[p,v]` 输出投影（硬约束 `T_N-h(v_N)=0`）→ 式（18）固定 `yStar_T` 二级见证选择 → 式（21）内点/边界分支判别 |
| 模块 C | [FilterCLGAInput.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/FilterCLGAInput.m) / [StepCLGAVehicle.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/StepCLGAVehicle.m) | 式（24–25）三阶滞后可认证短时域安全集与隐函数定理状态相关边界导数（式 25a）；区分主优化盒约束直通与真实安全切换边界；分存 `Ustar/uCmd/uApplied` |
| 模块 D/E | [DifferentiateCLGAStep.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/DifferentiateCLGAStep.m) / [ReplayCLGAWindow.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/ReplayCLGAWindow.m) | 精确解析拉格朗日 Hessian `H_L` 与 `Φ_x`、单次 `K` 分解（活跃投影边界支持 SVD 降秩 + 全约束一致残差检查）、快速暖启动式（20a）投影差分、一维雷达分支重生成重放、多步长 FD（式 38a）、逐层误差表、式（29）离线反事实诊断与式（39）更新 |
| 调度与批处理 | [SimulateCLGAPlatoonCore.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateCLGAPlatoonCore.m) / [RunCLGAV25Comparison.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/RunCLGAV25Comparison.m) / [RunCLGAV25Ablation.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/RunCLGAV25Ablation.m) / [RunCLGAV25Platoon20Experiments.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/RunCLGAV25Platoon20Experiments.m) | 双拓扑共享窗口生命周期、同步广播缓冲、20 车参数构造 [BuildCLGA20VehParameters.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Parameters/BuildCLGA20VehParameters.m) 与统一指标统计 [SummarizeCLGAExperimentMetrics.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/SummarizeCLGAExperimentMetrics.m) |
| 自动化测试 | [TestCLGAV25Stage1Interfaces.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/tests/clga_v25/TestCLGAV25Stage1Interfaces.m) / [TestCLGAV25Section3Acceptance.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/tests/clga_v25/TestCLGAV25Section3Acceptance.m) | 共 **14/14 全部通过**（`SetupPaths; results = runtests('tests/clga_v25'); assertSuccess(results);`） |

---

## 2. 第三节验收：活跃终端投影、活跃安全干预与多步长 KKT vs 闭环 FD 对照

统一重放验收口径：固定外部绝对前车轨迹与同份测量噪声，各分支按自车状态重生成一维相对雷达测量；`Qfb = diag([18, 4])`, `rhoSens = 0.8`（满足 `G ≠ rhoSens·Qfb`），初始授权 `c = [0.5, 0.5]`，窗口长 `H = 6`，以 `eps ∈ {1e-3, 1e-4, 1e-5}` 扫频并对比逐层误差（`T`=终端 `DyStar`, `M`=主优化 `DUstar`, `S`=安全 `DuApplied`, `X`=物理状态 `Sx`, `B`=广播 `Pa`, `L`=单步损失 `D_ell`）。

### 2.1 S1：活跃终端投影短工况（TPF 与 TPLF，V3 第 1 窗含 3 拍活跃投影，最大平衡残差 `≤ 3.24e-12`）

| 拓扑 | 边 `(i,j)` | `qKKT` | `qKKT (关终端方向)` | `eps` | `qFD` | `absErr` | `relErr` | `brChg` | 逐层最大误差 `[T, S, X, B, L]` |
|---|---|---|---|---:|---:|---:|---:|---:|---|
| TPF | `(3,2)` 可观测 | `-4.029109e-2` | `+4.63e-9` | `1e-3` | `-4.029137e-2` | `2.77e-7` | `6.88e-6` | 0 | `[1.89e-6, 1.07e-2, 1.39e-3, 2.00e-6, 2.01e-6]` |
| TPF | `(3,2)` 可观测 | `-4.029109e-2` | `+4.63e-9` | `1e-4` | `-4.029026e-2` | `8.31e-7` | `2.06e-5` | 0 | `[1.74e-6, 1.66e-2, 2.16e-3, 1.83e-6, 5.83e-6]` |
| TPF | `(3,1)` 不可观测 | `-2.044633e-2` | `+1.18e-8` | `1e-3` | `-2.044628e-2` | `5.13e-8` | `2.51e-6` | 0 | `[2.96e-7, 6.78e-4, 8.82e-5, 2.52e-7, 3.62e-7]` |
| TPF | `(3,1)` 不可观测 | `-2.044633e-2` | `+1.18e-8` | `1e-4` | `-2.044611e-2` | `2.26e-7` | `1.11e-5` | 0 | `[1.20e-6, 7.36e-3, 9.59e-4, 1.27e-6, 1.62e-6]` |
| TPLF | `(3,2)` 可观测 | `-2.174491e-2` | `-1.21e-11` | `1e-3` | `-2.174542e-2` | `5.14e-7` | `2.36e-5` | 0 | `[2.07e-6, 1.34e-2, 1.97e-3, 2.20e-6, 3.61e-6]` |
| TPLF | `(3,2)` 可观测 | `-2.174491e-2` | `-1.21e-11` | `1e-4` | `-2.174464e-2` | `2.69e-7` | `1.24e-5` | 0 | `[4.00e-6, 1.61e-2, 2.65e-3, 4.25e-6, 3.44e-6]` |
| TPLF | `(3,1)` 不可观测 | `-6.441363e-3` | `+7.11e-9` | `1e-3` | `-6.441568e-3` | `2.05e-7` | `3.18e-5` | 1 | `[2.43e+0, 2.83e-3, 3.53e-4, 6.50e-1, 1.46e-6]` |
| TPLF | `(3,1)` 不可观测 | `-6.441363e-3` | `+7.11e-9` | `1e-4` | `-6.433455e-3` | `7.91e-6` | `1.23e-3` | 1 | `[8.25e-5, 2.88e-1, 3.85e-2, 6.69e-5, 5.23e-5]` |

- 重放损失误差均为 `0.00e+00`；`disableTerminalGrad=true` 消融导致梯度差达 `6.44e-3 ~ 4.03e-2`，直接验证了式（32）终端路径贡献。

### 2.2 S2：活跃安全监督干预短工况（`safety_upper_active`，`uCmd ≠ uApplied`）

两种拓扑均构造了“前序步未干预使 `Sx ≠ 0`、随后状态相关安全上界 `uSafeUpper < ub1` 强激活”的真实闭环窗口（`Ns = 8`，`leadWorstBrake = -6.0 m/s²`）：
- **TPF**（`dataScale=0.75, dMin=17.80 m`）：第 5、6 拍触发 `safety_upper_active`——第 5 拍 `uCmd = +2049.90` 被覆写为 `uApplied = -1511.72 N·m`，且 `DuCmd(1) = +849.7` 经式（25a）反号为 `DuApplied(1) = -1127.0`；第 6 拍 `uCmd = +2372.90 → uApplied = -2622.03 N·m`。
- **TPLF**（`dataScale=1.50, dMin=17.55 m`）：第 6 拍触发 `safety_upper_active`——`uCmd = +1658.02 → uApplied = -1851.84 N·m`，`DuCmd(1) = +586.2` 经式（25a）反号为 `DuApplied(1) = -873.6`。

| 拓扑 | 边 `(i,j)` | `qKKT` | `eps` | `qFD` | `absErr` | `relErr` | `brChg` | 逐层最大误差 `[S, X, L]` |
|---|---|---|---|---:|---:|---:|---:|---|
| TPF | `(3,2)` | `+2.730847e-1` | `1e-3` | `+2.730806e-1` | `4.10e-6` | `1.50e-5` | 0 | `[1.69e-2, 1.73e-3, 2.90e-5]` |
| TPF | `(3,2)` | `+2.730847e-1` | `1e-4` | `+2.730944e-1` | `9.69e-6` | `3.55e-5` | 0 | `[3.76e-2, 4.16e-3, 6.69e-5]` |
| TPF | `(3,1)` | `+2.745573e+0` | `1e-4` | `+2.745571e+0` | `1.86e-6` | `6.76e-7` | 0 | `[6.91e-3, 7.25e-4, 1.25e-5]` |
| TPF | `(3,1)` | `+2.745573e+0` | `1e-5` | `+2.745551e+0` | `2.16e-5` | `7.86e-6` | 0 | `[9.80e-2, 1.10e-2, 1.20e-4]` |
| TPLF | `(3,2)` | `+2.265064e-1` | `1e-3` | `+2.265063e-1` | `8.73e-8` | `3.86e-7` | 0 | `[3.96e-4, 5.15e-5, 5.77e-7]` |
| TPLF | `(3,2)` | `+2.265064e-1` | `1e-4` | `+2.265064e-1` | `3.70e-8` | `1.64e-7` | 1 | `[5.93e-4, 1.24e-4, 1.67e-7]` |
| TPLF | `(3,1)` | `+3.574661e+0` | `1e-4` | `+3.574664e+0` | `2.35e-6` | `6.56e-7` | 0 | `[1.06e-2, 1.38e-3, 1.56e-5]` |
| TPLF | `(3,1)` | `+3.574661e+0` | `1e-5` | `+3.574659e+0` | `2.77e-6` | `7.74e-7` | 0 | `[1.78e-2, 2.32e-3, 1.66e-5]` |

### 2.3 S3 & S4：`enableUpdate=true` 联调与冻结/恢复规则验收

- **S3（联调配置：`c0 = [0.5, 0.5]`, `chiCap = 1.0`, `windowLength = 6`, `minValidSamples = 4`, `learningRate = 50.0`, 单独记录联调死区 `tauQ = 1e-4`, `deltaMax = 0.15`）**：
  - **TPF V3**：Win 2 `cBefore=[0.5, 0.5] → cAfter=[0.59902, 0.65]`；Win 3 `→ [0.44902, 0.5]`；下一窗首拍核验 `|cNext - cAfter| = 0.00e+00`、`|wRun - λRun·g·cAfter| = 0.00e+00`、`|wTer - λTer·g·cAfter| = 0.00e+00`。
  - **TPLF V3**：Win 1 `cBefore=[0.5, 0.5] → cAfter=[0.65, 0.35]`（健康边 `(3,2)` 增权、偏置边 `(3,1)` 降权）；Win 2 `→ [0.8, 0.5]`；Win 3 `→ [0.65, 0.35]`；下一窗 Running 与 Terminal 有效权重误差均为 `0.00e+00`。
- **S4 冻结与恢复验证（全部通过自动化断言）**：
  - **全窗关门控（S4a）**：边 `(3,1)` 全窗丢包（`gateOpenCount = 0`）且 `tauQ = 0` 时保持 `cAfter = cBefore = 0.5`（`frozenReason = "gate_closed_full_window"`），同车开门控边 `(3,2)` 正常更新为 `0.35`。
  - **有效样本不足（S4b）**：`validSampleCount = 4 < minValidSamples = 6` 时双边保持 `0.5`（`frozenReason = "insufficient_valid_samples"`）。
  - **梯度无效（S4c）**：注入真实植物加速度扰动 `0.5 m/s²` 触发式（40）`prediction_residual_above_tauPred`，双边 `edgeValid = false`、`cAfter = cBefore = 0.5`（`frozenReason = "edge_gradient_invalid"`），同时控制执行与实际任务损失照常记录无 NaN。
  - **零剂量软恢复（S4d）**：从 `c0 = [0, 0]` 出发，在 `gate = 1` 且负右导数有效时 TPF V3 经两窗增权至 `[0.15, 0.1534]`。
  - **断联–恢复–重开窗回归（S4e，第 3C 节）**：令 V2 在 `t ∈ [0.4, 0.7) s` 失去全部锚点且 `fallbackTerminalStrategy="none"`，确认 V2 广播标 `broadcastValid=false`、V3 下游边 `(3,2)` 立即闭门 `gate=0`、恢复后重连并重新开窗运行，全程无 NaN。

---

## 3. 15 车正式消融实验（第 6 节）

- **统一配置**：`PlatoonParameter_15veh_T18.mat`（15 车、`18 s`、`Ts=0.1 s`），冻结重复混合攻击场景 `LoadTPFTPLF15VehMainComparisonScenario()`（4 攻击边 `3<-2, 7<-6, 11<-10, 15<-14` 各两次 `mixed` 脉冲）；CLGA 公共参数 `c0=0.5, chiCap=1.0, H=10, minValid=5, lr=5.0, tauQ=1e-3, deltaMax=0.15, Qfb=diag([80,0]), rhoSens=1.0, dMin=5.0, Ns=5`。
- **说明**：`DualChannel_Fixed` 同时代表固定剂量与关闭更新（`c=0.5, enableUpdate=false`）；`RunningOnly_Update` 固定终端规则为 `wTer = lambdaTer·gate·1.0`（`dyBar_dc = 0`）。结果目录：`results_clga_v25/ablation_15veh_formal/`。

### 3.1 TPLF 消融结果（15 车，重复混合攻击）

| 变体 | `Ed_RMS (m)` | `Ed_Peak (m)` | `Ev_RMS (m/s)` | `DeltaU_RMS (N·m)` | `MinGap (m)` | `Fail / Proj / SafeInt` | `GradValid` | `c [min, mean, max]` | 更新窗数 | 单车步 P95 / Max (ms) |
|---|---:|---:|---:|---:|---:|---|---:|---|---:|---|
| `TPLF_Legacy_DPF` | 0.02472 | 0.1971 | 0.08720 | 61.73 | 19.803 | `0 / 0 / 0` | — | — | 0 | 37.7 / 1127.8 (`18 > Ts`) |
| `TPLF_Fallback_Only` (`c=0`) | 0.03607 | 0.3517 | 0.16512 | 25.43 | 19.803 | `0 / 0 / 0` | 100.0% | `[0, 0, 0]` | 0 | 19.3 / 139.2 (`1 > Ts`) |
| `TPLF_DualChannel_Fixed` | 0.02308 | 0.1971 | 0.11226 | 39.32 | 19.803 | `0 / 0 / 0` | 100.0% | `[0.5, 0.5, 0.5]` | 0 | 20.7 / 47.7 (`0 > Ts`) |
| `TPLF_RunningOnly_Update` | 0.02472 | 0.1971 | 0.08720 | 61.72 | 19.803 | `0 / 0 / 0` | 100.0% | `[0.5, 0.5, 0.5]` | **0** | 17.3 / 32.2 (`0 > Ts`) |
| **`TPLF_DualChannel_Update`** | **0.02276** | **0.1971** | 0.11222 | **38.73** | **19.803** | **`0 / 0 / 0`** | **100.0%** | `[0.442, 0.496, 0.501]` | **19** | 20.3 / 38.0 (`0 > Ts`) |
| `TPLF_DualChannel_NoTermGrad` | 0.02308 | 0.1971 | 0.11226 | 39.32 | 19.803 | `0 / 0 / 0` | 100.0% | `[0.5, 0.5, 0.5]` | **0** | 20.2 / 32.7 (`0 > Ts`) |

### 3.2 TPF 消融结果（15 车，重复混合攻击）

| 变体 | `Ed_RMS (m)` | `Ed_Peak (m)` | `Ev_RMS (m/s)` | `DeltaU_RMS (N·m)` | `MinGap (m)` | `Fail / Proj / SafeInt` | `GradValid` | `c [min, mean, max]` | 更新窗数 | 单车步 P95 / Max (ms) |
|---|---:|---:|---:|---:|---:|---|---:|---|---:|---|
| `TPF_Legacy_DPF` | 0.03915 | 0.2383 | 0.11588 | 118.12 | 19.762 | `0 / 0 / 0` | — | — | 0 | 62.3 / 491.7 (`52 > Ts`) |
| `TPF_Fallback_Only` (`c=0`) | **10.446** | **66.171** | **6.3993** | 307.33 | **-46.171 (碰撞)** | `4 / 707 / 63` | 89.7% | `[0, 0, 0]` | 0 | 292.9 / 560.9 (`708 > Ts`) |
| `TPF_DualChannel_Fixed` | 0.11008 | 0.4791 | 0.52359 | 54.61 | 19.521 | `0 / 0 / 0` | 100.0% | `[0.5, 0.5, 0.5]` | 0 | 21.2 / 40.6 (`0 > Ts`) |
| `TPF_RunningOnly_Update` | 0.03899 | 0.2376 | 0.11514 | 119.30 | 19.762 | `0 / 0 / 0` | 100.0% | `[0.5, 0.5, 0.5]` | **0** | 17.4 / 36.5 (`0 > Ts`) |
| **`TPF_DualChannel_Update`** | **0.10913** | 0.4802 | **0.52158** | **52.23** | 19.520 | **`0 / 0 / 0`** | **100.0%** | `[0.329, 0.499, 0.616]` | **60** | 20.7 / 39.0 (`0 > Ts`) |
| `TPF_DualChannel_NoTermGrad` | 0.11008 | 0.4791 | 0.52359 | 54.61 | 19.521 | `0 / 0 / 0` | 100.0% | `[0.5, 0.5, 0.5]` | **0** | 22.3 / 57.9 (`0 > Ts`) |

> [!IMPORTANT]
> **消融核心结论**：
> 1. **终端方向敏感度的必要性**：在 TPF 与 TPLF 下，`RunningOnly_Update` 与 `DualChannel_NoTermGrad` 在同一死区 `tauQ=1e-3` 下更新窗数均为 `0`，而 `DualChannel_Update` 分别激活了 `60`（TPF）与 `19`（TPLF）个有效更新窗口，在两套拓扑下均同步改善了 `Ed_RMS` 与 `DeltaU_RMS`（输入抖动较 `Legacy_DPF` 分别下降 **56%** 与 **37%**）。
> 2. **Fallback-only 零剂量适用域边界（对照方法 §11.3）**：`TPLF_Fallback_Only` 依靠全局 V0 锚点保持稳定安全（`MinGap = 19.803 m`）；而 `TPF_Fallback_Only`（`Q3+=0`、恒定间距 `d=20 m`、无 V2V 前瞻）退化为单前车恒间距雷达跟驰，经验证在 `Qfb=diag([80,0])` 与 `diag([80,10])` 下均发生串稳失稳与碰撞（`MinGap = -46.17 m`），明确标定为 **TPF 零剂量撤权极限的失败样本与非适用域**。

---

## 4. 20 车扩展实验（`Nveh = 20`，第 6 节）

- **构造车队与溯源**：[BuildCLGA20VehParameters.m](file:///c:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Parameters/BuildCLGA20VehParameters.m) 生成 `results_clga_v25/platoon_20veh_formal/PlatoonParameter_20veh_T18_Constructed.mat`，第 1–15 车沿用 `PlatoonParameter_15veh_T18.mat`，第 16–20 车循环复用第 1–5 车参数（`source_vehicle_map = [1:15, 1:5]`，`is_constructed_platoon = true`）。
- **场景覆盖**：`NoAttack_V25`、`NoAttack_FallbackOnly`、`Formal_FDI_Mixed`（完整 5 边含 `19<-18`，取自 `MainComparison_Manifest_20veh.mat`）、`PacketLoss`（4 边覆盖可观测与不可观测边）、`SlowDrift_Combined`（不可观测边 `6<-4, 14<-12` 慢漂移 + `10<-9` 丢包 + `18<-17` 混合 FDI）、`Occlusion_Brake_Disturb`（`8<-7, 16<-15` 雷达遮挡 + `-4.5 m/s²` 急制动 + 第 60–80 拍 `+0.05 m/s²` 模型扰动）。
- **检测正例口径**：正例 = 边 `(i,j)` 在步 `k` 存在配置攻击或丢包；告警 = `lambda_run < 0.90 || gate == 0`。

### 4.1 20 车 TPLF 结果（`results_clga_v25/platoon_20veh_formal/Platoon20_Metrics_TPLF.csv`）

| 场景 | `Ed_RMS / Peak (m)` | `Ev_RMS / Peak (m/s)` | `Max_Ed_Amp` | `DeltaU_RMS` | `MinGap (m)` | `Fail / Proj / SafeInt` | `Witness / SafeNE / GradVal` | `c [min, max]` (更新窗) | `VehStep P95 / Max (ms)` (`>Ts`) | `KKT分解 / 额外终端` | `FPR / FNR_Obs / FNR_Unobs` |
|---|---|---|---:|---:|---:|---|---|---|---|---|---|
| `NoAttack_V25` | 0.0162 / 0.197 | 0.110 / 0.564 | 2.95 | 31.42 | 19.803 | `0 / 0 / 0` | `100% / 100% / 100%` | `[0.492, 0.500]` (10) | 21.1 / 705.1* (2) | `3420 / 0` | — |
| `NoAttack_FallbackOnly` | 0.0313 / 0.352 | 0.167 / 0.743 | 1.78 | 25.58 | 19.803 | `0 / 0 / 0` | `100% / 100% / 100%` | `[0, 0]` (0) | 18.4 / 38.3 (0) | `3420 / 0` | — |
| `Formal_FDI_Mixed` | 0.0209 / 0.197 | 0.114 / 0.564 | 6.70 | 38.53 | 19.803 | `0 / 0 / 0` | `100% / 100% / 100%` | `[0.442, 0.501]` (26) | 20.3 / 52.1 (0) | `3420 / 0` | `3.87% / 0% / —` |
| `PacketLoss` | 0.0165 / 0.197 | 0.110 / 0.564 | 2.95 | 31.85 | 19.803 | `0 / 0 / 0` | `100% / 100% / 100%` | `[0.492, 0.502]` (11) | 19.2 / 42.5 (0) | `3420 / 0` | `3.18% / 0% / 0%` |
| `SlowDrift_Combined` | 0.0406 / 0.292 | 0.117 / 0.564 | 27.46 | 43.19 | 19.708 | `0 / 0 / 0` | `100% / 100% / 100%` | **`[0.259, 0.509]`** (22) | 20.9 / 40.9 (0) | `3420 / 0` | `2.27% / 0% / 100%` |
| `Occlusion_Brake_Disturb` | 0.0789 / 0.767 | 0.349 / 1.181 | 4.99 | 98.24 | 19.233 | `0 / 0 / 0` | `100% / 99.4% / 87.7%` | `[0.359, 0.580]` (73) | 22.2 / 43.6 (0) | `3420 / 426` | — |

### 4.2 20 车 TPF 结果（`results_clga_v25/platoon_20veh_formal/Platoon20_Metrics_TPF.csv`）

| 场景 | `Ed_RMS / Peak (m)` | `Ev_RMS / Peak (m/s)` | `Max_Ed_Amp` | `DeltaU_RMS` | `MinGap (m)` | `Fail / Proj / SafeInt` | `Witness / SafeNE / GradVal` | `c [min, max]` (更新窗) | `VehStep P95 / Max (ms)` (`>Ts`) | `KKT分解 / 额外终端` | `FPR / FNR_Obs / FNR_Unobs` |
|---|---|---|---:|---:|---:|---|---|---|---|---|---|
| `NoAttack_V25` | 0.1281 / 0.526 | 0.723 / 3.388 | 1.12 | 45.37 | 19.474 | `0 / 0 / 0` | `100% / 100% / 100%` | `[0.473, 0.568]` (75) | 21.5 / 666.9* (2) | `3420 / 0` | — |
| `NoAttack_FallbackOnly` | **9.838 / 66.17** | 9.719 / 39.05 | 3.06 | 303.97 | **-46.17 (碰撞)** | `15 / 1157 / 67` | `100% / 92.7% / 89.9%` | `[0, 0]` (0) | 315.3 / 576.8 (1157) | `3401 / 3796` | — |
| `Formal_FDI_Mixed` | 0.1469 / 0.653 | 0.790 / 3.593 | 1.37 | 63.42 | 19.394 | `0 / 0 / 0` | `100% / 100% / 100%` | `[0.329, 0.616]` (100) | 21.0 / 40.5 (0) | `3420 / 0` | `3.88% / 0% / —` |
| `PacketLoss` | 0.1315 / 0.508 | 0.738 / 3.376 | 1.33 | 50.03 | 19.492 | `0 / 0 / 0` | `100% / 100% / 100%` | `[0.491, 0.700]` (79) | 20.6 / 44.3 (0) | `3420 / 0` | `3.23% / 0% / 0%` |
| `SlowDrift_Combined` | 0.1505 / 0.575 | 0.800 / 3.600 | 2.36 | 71.25 | 19.425 | `0 / 0 / 0` | `100% / 100% / 100%` | **`[0.177, 0.591]`** (92) | 20.9 / 40.4 (0) | `3420 / 0` | `2.27% / 0% / 100%` |
| `Occlusion_Brake_Disturb` | 3.3116 / 16.75 | 5.889 / 19.83 | 9.15 | 315.70 | **8.203 (无碰撞)** | `8 / 1076 / 0` | `100% / 99.4% / 86.4%` | `[0.039, 0.790]` (91) | 319.3 / 681.2 (1076) | `3412 / 4398` | — |

*\* 首个运行实例的首拍含 MATLAB JIT 冷启动峰值（约 0.67–0.71 s）；热态稳态常规工况单车步 P95 为 `18–22 ms`、Max 为 `38–52 ms < Ts = 100 ms`。*

### 4.3 可选离线反事实诊断抽样（式 29，不进入在线更新）
- **TPF `Formal_FDI_Mixed` V3 Win 4**（`startStep=32`，`edges=[3,2; 3,1]`，`cBefore=[0.4389, 0.5126]`）：`L_nom = 3.612e-3`，单边撤权条件收益 `V_ij = [+2.332e-3, +2.603e-3]`。
- **TPLF `Formal_FDI_Mixed` V3 Win 4**（`startStep=32`，`cBefore=[0.4765, 0.5000]`）：`L_nom = 1.040e-3`，`V_ij = [+8.290e-4, +4.410e-4]`。

---

## 5. 失败样本、认证适用域与未验证边界声明

1. **不可观测慢漂移的 DPF vs 闭环授权互补**：在 `SlowDrift_Combined` 中，DPF 对不可观测边的隐蔽慢漂移 `Det_FNR_Unobs = 100%`（因无独立雷达观测且未触发物理包络），而 CLGA V2.5 借助前车相对跟驰损失梯度自动将对应授权下调至 `0.177`（TPF）与 `0.259`（TPLF），直接验证了闭环梯度授权的价值边界（注意该梯度仅衡量局部条件控制价值，不构成恶意身份证明）。
2. **TPF 零剂量失败样本与适用域**：在恒间距（`d = 20 m`）且无 V0 钉扎（`Q3+ = 0`）的 Zheng TPF 下，`c = 0` 的 `Fallback-only` 工况（15 车与 20 车）均出现串稳发散与碰撞（`MinGap = -46.17 m`），说明 TPF 下完全撤权至 `c = 0` 需要配合时距策略或正的授权下界/局部稳定化策略；TPLF 下 `c = 0` 在 15 车与 20 车均稳定无碰撞（`MinGap = 19.803 m`）。
3. **重投影工况的实时性边界**：常规及多数攻击工况下单车步 P95 为 `18–22 ms`（远小于 `Ts = 100 ms`），但在 20 车 TPF 急制动+遮挡+扰动（`1076` 次活跃投影、`4398` 次额外终端求解）下，单车步 P95 升至 `319 ms > Ts`，标明多启点非凸投影在密集活跃投影场景下尚需更快近似/热启动裁剪才能满足硬实时要求。
4. **理论边界**：当前实现已验证有限时域安全证书非空率（正常工况 100%，遮挡/急制动 99.4%）、逐拍终端见证可回代率（100%）以及式（40）残差筛查对扰动窗口的自动冻结；**未证明**安全监督下的无限时域递归可行性、车队级串稳性，以及式（40）残差到式（41a）严格逐分量梯度误差界 `ε_ij ≤ τ_q` 的解析映射。

---

## 6. 复现命令汇总

```matlab
cd('C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final');
SetupPaths();

% 1. 运行全部 14 项单元与第三节验收测试（接口、投影、安全、多步长FD、enableUpdate、冻结恢复）
results = runtests('tests/clga_v25');
assertSuccess(results);

% 2. 15 车无异常原模式兼容回归与 V2.5 对照
report = RunCLGAV25Comparison('stage1_nominal_verification', struct('enabled',true,'enableUpdate',false));

% 3. 15 车正式消融（TPF + TPLF，6 变体）
tblAbl = RunCLGAV25Ablation('ALL', 'ablation_15veh_formal');

% 4. 20 车扩展实验（TPF + TPLF，6 场景 + 式 29 离线反事实抽样）
tbl20 = RunCLGAV25Platoon20Experiments('ALL', 'platoon_20veh_formal');
```
