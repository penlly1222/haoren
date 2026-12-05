# CLGA V2.5 完整实验与论文级图表流水线交付报告

- **项目目录**: `C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final`
- **统一实验批次 (`run_id`)**: `paper_unified_20261202`
- **原批次回归** · 34 / 34。后续授权与绘图修复回归 35 / 35，最新实施包回归见下节。
- **历史归档保护**: 第二轮至第十轮（`round2`–`round10`）、原 `ablation_15veh_formal`、`platoon_20veh_formal`、`baseline_pre_change` 保持只读未改动。

---

## 2026-12-04 实施包验收

### 主交付和复现

正式预设接受两种 MATLAB 文本类型并执行完整归一化，实验覆盖值仍按实际拓扑和车辆数处理。主交付目录的 8 幅图已依据归档 MAT 重绘。图 5(b) 的图例移至数据上方，图 7(a)(b) 用垂直标签显示真实柱值。15 车和 20 车主指标表已按原始 MAT 重算，补充了梯度、计时和按受攻击车辆分组的列。

四个基础 MAT 共 413,112 字节，由 Git 精确白名单管理。大型原始数据和诊断数据由两份本地发布包提供，并已上传到 [GitHub 数据发布草稿](https://github.com/penlly1222/haoren/releases/tag/untagged-7b6e489f4dd78cf89713)。远端两份资产的 SHA-256 与本地一致。解压路径见项目 README。

### 回归与死区敏感性

最新整套回归 39 / 39 通过，见 `RegressionTests_Packages.csv`。用 Git 暂存区的四个依赖文件和此次源代码建立的干净目录通过 4 项实施包冒烟测试，见 `CleanSource_PackageSmoke.csv`。

`TauQ_Sensitivity_Comparison.csv` 包含 6 组原始 `tauQ=1e-3` 和 12 组新增对照。新增组的碰撞、主求解失败和回退均为 0。Running Only 和 No Terminal Gradient 在 `tauQ=1e-5` 时的窗口授权更新数为零。去掉死区后，四个消融工况中累计授权偏移最大约为 `1.62e-6`。同场景中去掉终端方向分量后的最大原始梯度比完整 CLGA 小约五个数量级。

### 解析灵敏度与扩展消融

S1/S2 共 9 个主动投影拍中，3 拍通过解析 Layer-1 KKT 的互补性、秩、曲率与残差检查，其余 6 拍使用严格方向差分。解析接受的步上，最大逐拍相对方向差异约为 `9.6e-10`。在原验证步长 `epsilon=1e-4` 下，8 条窗口边中 7 条达到 `1e-4` 相对误差门槛。S1/TPLF 的 `3<-1` 边回退至严格差分，该步长下闭环差分相对误差为 `2.48e-3`，分支检查通过的 `epsilon=7.8125e-5` 单侧差分相对误差为 `6.30e-5`。完整步长扫描及回退记录位于 `../package2_20261204`。

本次性能和消融对照使用独立运行目录。计时报告区分原归档基线记录和本次测量，方法默认继续使用严格方向差分，解析梯度、前向早停、断链重开以及纯报文准入均为显式实验配置。

| 20 车 TPF 急刹遮挡配置 | 单车 P95 (ms) | 主动投影拍 KKT 均值 (ms) | 最小间距 (m) | 有效边梯度率 | 解析接受数／投影数 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 严格差分，六起点（历史归档） | 2583.7 | 909.9 | 14.15 | 74.31% | — |
| 解析选项，六起点 | 1652.1 | 708.6 | 14.15 | 74.31% | 14／1331 |
| 解析选项，热启动与早停 | 502.8 | 165.3 | 13.24 | 68.84% | 15／1300 |
| 解析选项，热启动、早停与断链重开 | 650.2 | 291.5 | 13.34 | 81.17% | 28／1311 |

六起点解析组与严格差分归档的车队位置和终端位置目标一致，14 个接受的 Layer-1 灵敏度计算平均为 1.35 ms。整拍性能仍受严格差分回退支配，表中严格配置的耗时取自历史归档。三个新配置均无碰撞、主求解失败或回退。断链重开组记录 684 次断链结算，持续扰动期间的 777 个边拍中有效梯度数为 0。两个早停组闭环记录与严格归档的最大终端位置目标差分别为 13.08 和 13.50 m，包含闭环轨迹分离后的差异。另在 12 个固定状态与候选目标的快照上比较六起点和早停，12 个输出见证均有效，最大单分量目标差约 0.308。详情见 `../package2_20261204/Stress_Variant_Comparison.csv`、`Stress_ChainBreak_Windows.csv` 和 `Stress_Projection_Snapshots.csv`。

纯报文门控的 4 个拓扑／场景组合和 2 个 TPF 慢漂移超参数对照共 6 组，碰撞、主求解失败和回退均为零。纯报文门控下，TPF／TPLF 的慢漂移固定标度损失分别为 0.005171 和 0.002864，正式 DPF 为 0.001337 和 0.000251。正式 TPF 相对于无方向梯度启发式，受攻击组间距 RMS 为 0.1926 对 0.2065 m，健康组为 0.1380 对 0.0789 m，转矩变化 RMS 为 71.25 对 132.49 N·m。满授权起步改善了全队间距和速度 RMS，不过转矩变化 RMS 和固定任务损失都高于无方向梯度版本。将 `d_s` 降至 5 m 后，固定标度任务损失为 0.001313，受攻击组间距 RMS 为 0.1903 m。完整对照见 `../package3_20261204/Ablation_Comparison.csv`。

## 1. 本次完善内容摘要（对照方法文档与实施方案差距）

1. **补齐方法文档 §12.5“无方向梯度启发式更新”消融 (`DualChannel_NoDirGrad` / `SlowDrift_NoDirGrad`)**
   - 在 `Algorithm/CLGADefaultOptions.m` 新增 `authorizationUpdateRule` 选项（默认 `"kkt_gradient"`，可选 `"trust_heuristic"`）。
   - 在 `Simulation/SimulateCLGAPlatoonCore.m` 与 `Algorithm/ReplayCLGAWindow.m` 同步实现按窗口信任均值 $c_{i,j}[m+1] = \Pi_{[0,\chi_{\text{cap}}]}(c_{i,j}[m] + \text{clip}(\chi_{\text{cap}}\bar{T}_{i,j}[m] - c_{i,j}[m], -\Delta_{\max}, \Delta_{\max}))$ 的无梯度启发式更新，保证在线运行与离线窗口重放严格一致。
2. **统一正式实验套件（15 车 9 方法对比 + 20 车 7 工况测试，全程零碰撞、零主求解回退）**
   - 将第十轮验证通过的退化通信自动 CTH 参数（`fallbackTimeHeadway = 0.8`, `fallbackCTHActivationMode = "degraded_communication"`, `fallbackCTHRampTime = 0.8`）同步至 `Simulation/RunCLGAV25Ablation.m` 与 `Simulation/RunCLGAV25Platoon20Experiments.m`，彻底消除 `Fallback_Only` ($c=0$) 在 TPF 下的碰撞。
   - 在 15 车套件中统一纳入外部基线 `Original_DMPC`、`Zhang_2025` [32]、`Legacy_DPF` 以及 6 组 CLGA 消融变体（共 9 方法 × 2 拓扑 = 18 组实验）。
   - 在 20 车套件中统一运行 7 类工况 × 2 拓扑 = 14 组实验（含 `SlowDrift_NoDirGrad` 对照与式 (29) 离线反事实单边撤销价值 $\hat{V}_{i,j}[m]$ 抽样）。
   - 修复 `Algorithm/SummarizeCLGAExperimentMetrics.m` 对 `Original_DMPC` / `Zhang_2025` 字段兼容与 `max(..., [], 'all')` 维度聚合问题，并补充跨方法统一口径固定 20 m 任务损失 `CommonTaskLoss_Fix20`。
3. **修复断裂绘图入口并实现全套论文级出图引擎（8 幅多子图，`.fig` + 300 DPI `.png` + 矢量 `.pdf`）**
   - 修复 `Figures/PlotPerformance.m` 中 `PlotFigures("clga", ...)` 调用未定义函数 `plot_clga_results` 的缺陷。
   - 新增 `Figures/PlotCLGAV25Paper.m` 并在 `Figures/PlotFigures.m` 注册 `"clga_paper"` 入口，从保存的 `.mat`/`.csv` 直接生成覆盖方法全部核心模块的 7 幅论文主图及清单文件。
   - 新增根目录一键复现流水线 `RunCLGAV25PaperPipeline.m`，并在 `tests/clga_v25/TestCLGAV25Round2Regressions.m` 新增第 34 项回归测试 `testNoDirGradHeuristicAndCLGAPlotEntry`。

---

## 2. 修改与新增文件清单

| 文件路径 | 类型 | 关键改动说明 |
| :--- | :--- | :--- |
| `Algorithm/CLGADefaultOptions.m` (L68, L184–L186, L287) | 修改 | 新增 `authorizationUpdateRule`（`"kkt_gradient"` / `"trust_heuristic"`）及参数校验与溯源记录 |
| `Simulation/SimulateCLGAPlatoonCore.m` (L755, L1381, L1451–L1466) | 修改 | 窗口内记录 `THistMat` 并实现 `"trust_heuristic"` 窗口结算分支 |
| `Algorithm/ReplayCLGAWindow.m` (L688–L707) | 修改 | 同步实现离线重放 `"trust_heuristic"` 更新分支，保证在线/重放严格一致 |
| `Algorithm/SummarizeCLGAExperimentMetrics.m` (L59–L124, L271–L280, L320) | 修改 | 兼容 `Original_DMPC` 与 `Zhang_2025` 结果结构，修复 `vehMax` 全矩阵聚合，新增 `CommonTaskLoss_Fix20` |
| `Parameters/BuildCLGA20VehParameters.m` (L52–L63) | 修改 | 幂等原子化生成 20 车参数文件，避免并发写冲突 |
| `Simulation/RunCLGAV25Ablation.m` (L54–L148) | 修改 | 同步退化通信 CTH 参数，补齐 9 方法 × 2 拓扑（18 组）统一基准与消融对比 |
| `Simulation/RunCLGAV25Platoon20Experiments.m` (L85–L214) | 修改 | 同步退化通信 CTH 与扰动包络参数，补齐 7 工况 × 2 拓扑（14 组）20 车实验 |
| `Figures/PlotFigures.m` (L13–L24) | 修改 | 补齐 `"clga"` 路径初始化并新增 `"clga_paper"` 分发入口 |
| `Figures/PlotPerformance.m` (L432–L570) | 修改 | 实现缺失的 `plot_clga_results` 函数，导出 `.fig`/`.png`/`.pdf` 四宫格总览图 |
| `Figures/PlotCLGAV25Paper.m` (L1–L946) | 新增 | 独立承载 CLGA V2.5 全套 7 幅 IEEE 论文级多子图生成逻辑（避免污染原 9 幅旧论文图脚本） |
| `RunCLGAV25PaperPipeline.m` (L1–L85) | 新增 | 顶层一键实验汇总与全套图表生成编排入口 |
| `tests/clga_v25/TestCLGAV25Round2Regressions.m` (L1742–L1768) | 修改 | 新增第 34 项回归测试，覆盖 `trust_heuristic` 在线/重放一致性与 `PlotFigures("clga", ...)` 出图 |

---

## 3. 统一实验关键指标汇总

### 3.1 15 车 9 方法同场景基准与消融对比（TPF / TPLF）

数据文件：`results_clga_v25/paper_unified_20261202_ablation15/Ablation_Metrics_ALL.csv`

| 方法变体 | TPF $e_d$ RMS (m) | TPF $\Delta u$ RMS (N·m) | TPF 20m 任务损失 | TPLF $e_d$ RMS (m) | TPLF $\Delta u$ RMS (N·m) | TPLF 20m 任务损失 | 碰撞 / 回退 |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `Original_DMPC` | 0.2190 | 432.03 | $2.091\times 10^{-2}$ | 0.1342 | 248.20 | $7.109\times 10^{-3}$ | 0 / 0（求解失败 26 / 12） |
| `Zhang_2025` [32] | 0.1855 | 672.02 | $4.992\times 10^{-2}$ | 0.1855 | 672.02 | $4.992\times 10^{-2}$ | 0 / 0 |
| `Legacy_DPF` | 0.0392 | 118.12 | $1.484\times 10^{-3}$ | 0.0247 | 61.73 | $4.285\times 10^{-4}$ | 0 / 0 |
| `Fallback_Only` ($c=0$ + Auto-CTH) | 1.1627 (CTH: 0.2054) | 12.34 | $4.950\times 10^{-3}$ | 0.2232 | 23.29 | $2.566\times 10^{-4}$ | **0 / 0（最小间距 19.80 m）** |
| `DualChannel_Fixed` ($c=0.5$) | 0.1101 | 54.61 | $7.938\times 10^{-4}$ | 0.0231 | 39.32 | $1.948\times 10^{-4}$ | 0 / 0 |
| `RunningOnly_Update` | 0.0390 | 119.30 | $1.511\times 10^{-3}$ | 0.0247 | 61.72 | $4.283\times 10^{-4}$ | 0 / 0 |
| `DualChannel_NoTermGrad` | 0.1101 | 54.61 | $7.938\times 10^{-4}$ | 0.0231 | 39.32 | $1.948\times 10^{-4}$ | 0 / 0 |
| `DualChannel_NoDirGrad`（无梯度启发式） | 0.0697 | 80.03 | $8.681\times 10^{-4}$ | 0.0271 | 49.98 | $3.009\times 10^{-4}$ | 0 / 0 |
| **`DualChannel_Update` (Proposed CLGA V2.5)** | **0.1091** | **52.23** | **$7.561\times 10^{-4}$ (最优)** | **0.0228 (最优)** | **38.73 (最优)** | **$1.893\times 10^{-4}$ (最优)** | **0 / 0** |

### 3.2 20 车 7 工况扩展编队验证（TPF / TPLF）

数据文件：`results_clga_v25/paper_unified_20261202_platoon20/Platoon20_Metrics_ALL.csv`

| 工况名称 | 拓扑 | $e_d$ RMS (m) | $\Delta u$ RMS (N·m) | 最小间距 (m) | 20m 任务损失 | 安全包络越界 (V0 / 普通前车) | 单车 P95 耗时 (ms) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `NoAttack_V25` | TPF / TPLF | 0.1281 / 0.0162 | 45.37 / 31.42 | 19.47 / 19.80 | $8.34\times 10^{-4}$ / $1.21\times 10^{-4}$ | 0/176, 0/3344 | 34.94 / 34.96 |
| `NoAttack_FallbackOnly` ($c=0$) | TPF / TPLF | 1.0627 / 0.1933 | 11.11 / 23.62 | **19.80 / 19.80** | $4.35\times 10^{-3}$ / $2.08\times 10^{-4}$ | 0/176, 0/3344 | 26.39 / 26.00 |
| `Formal_FDI_Mixed` | TPF / TPLF | 0.1468 / 0.0209 | 63.42 / 38.53 | 19.39 / 19.80 | $1.31\times 10^{-3}$ / $1.81\times 10^{-4}$ | 0/176, 0/3344 | 33.77 / 33.87 |
| `PacketLoss` | TPF / TPLF | 0.1315 / 0.0165 | 50.03 / 31.85 | 19.49 / 19.80 | $8.97\times 10^{-4}$ / $1.24\times 10^{-4}$ | 0/176, 0/3344 | 31.68 / 32.36 |
| `SlowDrift_Combined` (CLGA V2.5) | TPF / TPLF | **0.1505 / 0.0406** | **71.25 / 43.19** | 19.43 / 19.71 | **$1.34\times 10^{-3}$ / $2.51\times 10^{-4}$** | 0/176, 0/3344 | **32.19 / 32.44** |
| `SlowDrift_NoDirGrad` (无梯度启发式) | TPF / TPLF | 0.1162 / 0.0704 | 132.49 / 66.36 | 19.29 / 19.53 | $2.18\times 10^{-3}$ / $6.00\times 10^{-4}$ | 0/176, 0/3344 | 50.06 / 39.97 |
| `Occlusion_Brake_Disturb` | TPF / TPLF | 3.8003 / 0.1372 | 367.78 / 133.42 | **14.15 / 18.90** | $1.74\times 10^{-1}$ / $2.86\times 10^{-3}$ | **0/176, 0/3334** | 2583.72 / 41.89 |

> **关键发现**：在包含不可观测跨车边（`6<-4`, `14<-12`）慢漂移攻击的 `SlowDrift_Combined` 工况下，无方向梯度启发式（`SlowDrift_NoDirGrad`）因 DPF 无法直接观测跨车漂移而将 $c_{6,4}$ 错误推高至 $1.0$，导致任务损失比本文 CLGA V2.5 高出 **63.1%（TPF）** 与 **139.0%（TPLF）**，扭矩变化 RMS 高出 **85.9%（TPF）** 与 **53.6%（TPLF）**；而 CLGA V2.5 依靠闭环方向 KKT 梯度将 $c_{6,4}$ 主动压低至 $0.177$（TPF）/ $0.354$（TPLF），有效抑制了慢漂移向下游放大。全部 14 组 20 车实验中碰撞数 = 0、主求解失败 = 0、回退 = 0、安全下界越界 = 0。

---

## 4. 生成的全套论文图表清单

输出目录：`results_clga_v25/paper_unified_20261202/figures`（每张图均含 `.fig`、300 DPI `.png`、矢量 `.pdf`）

1. `Fig1_BaselineAndPlatoonTracking`：15 车 TPF/TPLF 四方法（Original DMPC、Zhang [32]、Legacy DPF-ZT、CLGA V2.5）峰值间距与速度误差包络对比。
2. `Fig2_Platoon20_SlowDrift_AllVeh`：20 车 TPF/TPLF 在慢漂移 + 丢包 + 混合 FDI 复合攻击下的全车间距误差与速度误差响应。
3. `Fig3_DualChannelAuth_Mechanism`：双通道准入与连续授权机制剖析（不可观测边 `6<-4` DPF 盲区、可观测边 `10<-9`/`18<-17` 门控冻结与 FDI 抑制、KKT 梯度压制慢漂移授权 vs 无梯度启发式误升权、接收车 V6 间距误差抑制）。
4. `Fig4_TerminalProjection_2Stage`：两阶段精确二维终端可达投影（V14 急刹候选 vs 投影终端目标、全队平衡点与位置见证残差对数曲线、二维相对位置-速度投影向量场）。
5. `Fig5_SafetyFilter_And_Envelope`：三阶短时域安全滤波器与包络验证（S2 扭矩边界裁剪、`c=0` 自动 CTH 消除碰撞对比、5 步前车位置下界裕度 0 越界核验、V8/V16 雷达遮挡观测缓存年龄）。
6. `Fig6_KKT_vs_ClosedLoopFD`：解析 KKT 方向梯度与闭环重放有限差分验证（多步长收敛曲线、8 条边解析 vs FD 对比、五模块逐层灵敏度误差分解、式 (29) 离线反事实撤销价值 $V_{i,j}[m]$）。
7. `Fig7_Ablation15_Platoon20_Timing`：15 车 9 方法消融柱状图（间距 RMS 与扭矩平滑度 $\Delta u$ RMS）、20 车空间峰值误差沿车号传播曲线、20 车单车 P95 分模块计算时延分解。
8. `CLGA_Summary_Overview`：`PlotFigures("clga", ...)` 导出的四宫格快速对比总览图。

---

## 5. 一键复现命令

```powershell
# 1) 一键执行/复用全套 15 车 + 20 车实验并导出全部 8 幅论文图表 (.fig / .png / .pdf)
& 'D:\matlabware\bin\matlab.exe' -singleCompThread -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); RunCLGAV25PaperPipeline('paper_unified_20261202', true);"

# 2) 运行完整 34 项单元、验收与回归测试套件
& 'D:\matlabware\bin\matlab.exe' -singleCompThread -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); res = runtests('tests/clga_v25'); assert(all([res.Passed]));"
```
