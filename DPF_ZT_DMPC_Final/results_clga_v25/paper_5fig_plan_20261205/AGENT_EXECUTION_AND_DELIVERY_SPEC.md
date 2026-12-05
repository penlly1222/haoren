# CLGA-ZT-DMPC 五图重构与 2×2 补充实验：执行 Agent 指令与交付验收方案

> 用途：直接将下方 **《第一部分：发给执行 Agent 的完整指令》** 复制给负责实施的 Agent；待其完成后，按 **《第二部分：交付方案与对抗验收标准》** 对其产物逐项核验。

---

## 第一部分：发给执行 Agent 的完整指令（可直接整段复制）

```markdown
你现在负责在现有 MATLAB 工程 `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final` 上落实 **CLGA-ZT-DMPC 论文实验图片重构（5 张核心实验图 × 4 子图 + 4 张配套表格）与 2×2 正交对照补充实验**。

请严格按 **Phase 0 → Phase 1 → Phase 2 → Phase 3** 顺序执行，遵守全部工程红线，并按文末《交付清单与交付报告规范》落盘全部产物。

---

### 0. 硬性工程边界与代码防呆约束（必须逐条遵守）

1. **MATLAB 运行方式**：
   - 可执行文件：`& 'D:\matlabware\bin\matlab.exe' -singleCompThread -batch "..."`（PowerShell 双引号内一律使用 MATLAB 单引号 `'...'`，避免引号被剥离）。
2. **只读归档保护（严禁覆盖或修改）**：
   - 严禁改动或覆盖以下既有实验与核验目录：`paper_unified_20261202`、`paper_unified_20261202_ablation15`、`paper_unified_20261202_platoon20`、`package2_20261204`、`package3_20261204`、`paper_plot_audit_20261204*`、`round2`–`round10`、`verify_20261205`。
   - 严禁破坏现有 `Figures/PlotCLGAV25Paper.m`、`RunCLGAV25PaperPipeline.m` 及既有 39 项单元测试（`tests/clga_v25`）。
3. **本轮独立运行标识 (`run_id`) 与输出根目录**：
   - 所有新增仿真数据、辅助后处理 `.mat`、5 张新图、4 张论文表格及交付报告统一写入：
     `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\`
   - 所有项目脚本、报告、数据必须直接保存在工作区目录内，不得只留在临时目录或 `.gemini` 目录。
4. **五个已知代码/数据陷阱（务必规避）**：
   - **陷阱 A（历史 `updatedEdgeMask` 缺陷）**：`2026-12-02` 生成的归档 MAT 中，`clga_results.window_records{veh}{wi}.updatedEdgeMask` 在死区未更新时仍为 `true`。本轮所有新图与新表统计“真实授权更新”时，**必须统一使用 `abs(w.cAfter - w.cBefore) > 1e-12` 判定**，死区保持用 `w.edgeGradValid & abs(w.q_KKT) <= tauQ & abs(w.cAfter - w.cBefore) <= 1e-12` 判定，冻结/无效用 `~w.edgeGradValid | strlength(string(w.frozenReason)) > 0` 判定，禁止直接读取旧 MAT 的 `updatedEdgeMask`。
   - **陷阱 B（`SummarizeCLGAExperimentMetrics` 接口签名）**：签名为 `row = SummarizeCLGAExperimentMetrics(matFile, label, wallTimeSec)`，必须传 3 个参数（文件路径字符串、标签、`wallTimeSec` 或 `NaN`），不能直接传 `load` 后的结构体。
   - **陷阱 C（MAT 字段名兼容）**：位置字段兼容 `S.Position` 与旧基线 `S.Postion`；实际执行控制为 `S.U`；有向边列表为 `S.topology_edges`（`nEdges × 2`，`[receiver, sender]`）；完整单车步耗时为 `S.clga_results.per_veh_complete_step_time_hist(2:end, :)`。
   - **陷阱 D（禁止伪造机制样本）**：在 20 车 `SlowDrift_Combined` 的边 `6←4` 上，全部 18 个窗口梯度均有效（`0` 个冻结窗）。Fig. 2(b) 必须如实展示主动更新窗与死区保持窗并注明 `0 frozen windows on 6←4`，不得人工伪造冻结标记。
   - **陷阱 E（术语去开发化）**：所有新图（标题、轴标签、图例、文字注释）统一将本文方法命名为 **`CLGA-ZT-DMPC`**，严禁出现 `V2.5`、`Legacy`、`Round10` 等开发期词汇（对比表中的历史 DPF 基线若需提及，改称 `DPF-ZT-DMPC (Fixed-Structure)` 或归入补充说明）。

---

### 1. Phase 0：补齐 20 车 2×2 正交对照实验（A 组与 C 组）

新增脚本 `Simulation/RunCLGA5FigSupplement.m`，补齐无 DPF / 有 DPF 与固定授权 / CLGA 梯度授权的 2×2 正交矩阵（20 车，`TPF` 与 `TPLF`，场景 `["SlowDrift_Combined", "Formal_FDI_Mixed"]`）：

- **A 组（无 DPF + 固定授权，需新跑 4 组）**：
  调用 `RunCLGAV25Platoon20Experiments('ALL', 'paper_5fig_20261205/ab_fixed_pgo', skipExisting, ["SlowDrift_Combined", "Formal_FDI_Mixed"], struct('admissionMode', "packet_gate_only", 'initialAuthorization', 0.5, 'enableUpdate', false))`
- **B 组（无 DPF + CLGA 梯度授权，只读复用已有 4 组）**：
  读取 `results_clga_v25/package3_20261204/packet_gate_only/N20_{TPF,TPLF}_{SlowDrift_Combined,Formal_FDI_Mixed}.mat`
- **C 组（双通道 DPF + 固定授权，需新跑 4 组）**：
  调用 `RunCLGAV25Platoon20Experiments('ALL', 'paper_5fig_20261205/cd_fixed_dpf', skipExisting, ["SlowDrift_Combined", "Formal_FDI_Mixed"], struct('admissionMode', "dpf", 'initialAuthorization', 0.5, 'enableUpdate', false))`
- **D 组（双通道 DPF + CLGA 梯度授权，只读复用已有 4 组）**：
  读取 `results_clga_v25/paper_unified_20261202_platoon20/N20_{TPF,TPLF}_{SlowDrift_Combined,Formal_FDI_Mixed}.mat`

**Phase 0 校验与主图口径自动定案规则**：
1. 校验新跑的 8 份 MAT：碰撞数 `Collision == 0`、主求解失败 `SolverFail == 0`、回退 `FallbackCnt == 0`；A 组全部 `26,640` 个控制边拍满足 `lambda_run == 1`、`lambda_term == 1`、`gate == double(packet_valid)`；A 组与 C 组全程 `max|c_hist - 0.5| == 0`。
2. 汇总 A/B/C/D 共 16 行完整指标至 `results_clga_v25/paper_5fig_20261205/tables/Table2_20Veh_ABCD_2x2_Matrix.csv`。
3. **主图口径自动选择（写入 `ab_cd_decision.mat` 并在交付报告写明数值依据）**：
   - 若 **B 相对 A** 在 TPF 与 TPLF 的 `SlowDrift_Combined` 和 `Formal_FDI_Mixed` 上均实现 `CommonTaskLoss_Fix20` 下降、`Collision/SolverFail/Fallback == 0`，且 `SlowDrift_Combined` TPF 下 `max_t max_i |e_{d,i}(t)| <= 2.5 m`，则 **Fig. 1 与 Fig. 2 采用纯报文门控口径（A vs B）**（使正文完全无需铺垫 DPF 即可独立闭环证明 CLGA）；
   - 否则 **Fig. 1 与 Fig. 2 采用同准入条件下的 C vs D 口径**（将前置报文准入作为统一输入接口，不展示 DPF 内部量；若用 C vs D，Fig. 2(c)(d) 同时保留 `No-Directional-Gradient` 对照），并在 Table II 重点呈现 A vs B 的独立净收益。
   - **无论选哪套口径，Fig. 1 与 Fig. 2 中的 `Fixed Authorization` 曲线必须来自对应的真实闭环仿真 MAT（A 组或 C 组），严禁用常数水平线代替闭环结果。**

---

### 2. Phase 1：生成三个只读高精度辅助数据集

新增脚本 `Figures/BuildCLGA5FigAuxData.m`，输出至 `results_clga_v25/paper_5fig_20261205/aux_data/`：

1. **`ReachableSet_SingleState.mat`（供 Fig. 3a）**：
   - 读取 `paper_unified_20261202_platoon20/N20_TPF_Occlusion_Brake_Disturb.mat`，选取主动终端投影位移显著的代表拍 `(k*, i*)`（例如急刹段 V10 或 V14 的主动投影拍），通过重放该拍所在 `window_records{i*}` 提取**唯一固定初态** `X0`（`1×3` `[p, v, T]`）、`Vehicle_Type`、`Np`、`Ts`、`lb`、`ub`、`u0_warm` 及真实不可达候选 `yBar_unreach` 与其投影结果 `yStar_proj`。
   - **固定同一个 `X0`**，以一内点 `(p_c, v_c)` 为极点，在归一化平面 `((p_T - p_c)/20, (v_T - v_c)/5)` 上沿 `M = 72` 个均匀极角 `theta_m` 使用多起点 SQP（`fmincon`）最大化极径/支持函数，严格受限于终端均衡等式 `T_N - h_i(v_N) = 0` 及输入盒约束 `lb <= U <= ub`。每个边界点必须通过 `RolloutCLGADynamics` 独立校验：`|T_N - h_i(v_N)| <= 1e-4` 且盒约束越界 `<= 1e-8`。
   - 在**同一个 `X0`** 上选取一个域内可达候选 `yBar_reach`（如内点或当拍移位假设终端点），调用 `ProjectCLGATerminal` 验证 `projectionActive == false` 且 `max(abs(yStar_reach - yBar_reach)) <= 1e-4`。
2. **`SafetyInterval_S2.mat`（供 Fig. 3c）**：
   - 读取 `round3_20261130/s1_s2_branch_diag/S2_TPF.mat` 中 `window_records{3}{1}`，调用只读 `ReplayCLGAWindow`（无需 FD），逐拍提取 `rep.nominalBranch.stepRecs{h}.safety` 中的 `uSafeLower`、`uSafeUpper`、`uCmd`、`uApplied`、`intervened` 与对应时间戳。
3. **`GradientAudit_6Mod_Branches.mat`（供 Fig. 4）**：
   - 整合 `package2_20261204/S1_S2_Analytical_ClosedLoopFD.csv`（8 边 × 3 步长 = 24 条记录，保留 `S2/TPF [3 1] @ 1e-3` 的 `both_sides_branch_switched` 无效标记）与 `S1_TPLF_Edge31_FD_Refinement.csv`（含 `7.8125e-5` 单侧分支守卫相对误差 `6.304e-5`）。
   - 对 `S1_TPF`（`3←2`，主动投影）与 `S2_TPF`（`3←2`，主动安全）调用 `ReplayCLGAWindow(..., struct('computeFD', true, 'computeLayerBreakdown', true, 'fdEpsList', 1e-4))`，从 `layerBreakdown{1}` 与 `nom.diffRecs` 计算 **全部 6 个传播模块的无量纲归一化相对误差**（分母取 `max(1e-12, max_h ||解析方向导数||_inf)`）：
     1) 终端投影 `D_{ij} y_{i,T}^\star`（`maxErrTerminal`）
     2) 主 DMPC 解 `D_{ij} U_i^\star`（`maxErrMainUstar`）
     3) 安全滤波输入 `D_{ij} u_i^{\mathrm{A}}`（`maxErrSafetyUApplied`）
     4) 车辆状态递推 `S_{ij}^x`（`maxErrStateXNext`）
     5) 假设轨迹移位 `S_{ij}^a`（`maxErrBroadcastPa`）
     6) 闭环单拍损失 `D_{ij} \ell_i`（`maxErrStepLoss`）
   - 统计 4 个代表性 20 车工况（`N20_TPF_NoAttack_V25`、`N20_TPF_SlowDrift_Combined`、`N20_TPLF_Occlusion_Brake_Disturb`、`package2_20261204/analytical/N20_TPF_Occlusion_Brake_Disturb`）全部 `6660` 个控制边拍的敏感度分支占比：
     `Interior Identity` / `Active Proj (Analytical Layer-1)` / `Active Proj (Strict FD Fallback)` / `Active Safety Boundary` / `Invalid or Frozen (Disturbance / Switch)`。

---

### 3. Phase 2：重构 5 张出版级核心实验图（`Figures/PlotCLGAZTDMPCPaper.m`）

新增 `Figures/PlotCLGAZTDMPCPaper.m`，并在 `Figures/PlotFigures.m` 新增 `"clga_paper_5fig"` 分发分支（不动原有 `"clga"` 与 `"clga_paper"`）。每张图同步输出矢量 `.pdf`、`.fig` 与 `300 DPI .png` 至 `results_clga_v25/paper_5fig_20261205/figures/`。

#### 3.1 全局强制视觉规范
- **尺寸**：双栏宽 `18.0 cm × 12.0 cm`（`Units = 'centimeters'`, `Color = 'w'`），统一 `2×2` `tiledlayout`（`TileSpacing = 'compact'`, `Padding = 'compact'`）。
- **字体与公式**：全局坐标轴字体 `Times New Roman`（刻度 `8.5 pt`、轴标题 `9.5 pt`、子图标题 `9.5 pt`、图例 `8.0 pt` 无边框）；所有数学符号与上下标使用 `Interpreter = 'latex'`，严格执行变量斜体、描述性上下标正体（如 `$c_{ij}[m]$`、`$y_{i,T}^{\star}$`、`$D_{ij}u_i^{\mathrm{A}}$`、`$\widehat{q}_{ij}[m]$`）。
- **标准配色与线型**：
  - `CLGA-ZT-DMPC`：`#245B9E`（RGB `[0.141, 0.357, 0.620]`），实线 `-`，线宽 `2.0 pt`
  - `Fixed Authorization`：`#D17A32`（RGB `[0.820, 0.478, 0.196]`），虚线 `--`，线宽 `1.6 pt`
  - `Running-only`：`#388B6F`（RGB `[0.220, 0.545, 0.435]`），点划线 `-.`，线宽 `1.5 pt`
  - `No-terminal-gradient`：`#8468A4`（RGB `[0.518, 0.408, 0.643]`），点线 `:`，线宽 `1.5 pt`
  - `Original DMPC` / `No-directional-gradient` / 辅助灰色：`#898989`，细虚线/点线，`1.2–1.4 pt`
- **网格**：仅开浅灰主网格（`GridAlpha = 0.18`），关闭 `MinorGrid`。所有图例与文字标签严禁遮挡数据峰值或越出坐标框。

#### 3.2 五张主图逐子图定义

1. **`Fig1_Platoon20_TrackingComparison`**（*Large-scale platoon responses under mixed communication disturbances*）
   - `(a)` TPF 全车车距误差 `$e_{d,i}(t)$`；`(b)` TPF 全车速度误差 `$e_{v,i}(t)$`；`(c)` TPLF 全车车距误差；`(d)` TPLF 全车速度误差。
   - 绘制层次：低饱和度扰动背景带（慢漂移/丢包/FDI，透明度 `0.22`）→ 16 辆正常车浅灰半透明细线（`0.8 pt`）→ 4 辆受攻击接收车 `V6, V10, V14, V18`（4 种可区分柔和色/线型，`1.2 pt`，清晰图例标注车号）→ 真实闭环 `Fixed Authorization` 正负最大包络 `$\pm \max_i |e_i(t)|$`（`#D17A32` 虚线 `1.6 pt`）→ `CLGA-ZT-DMPC` 正负最大包络（`#245B9E` 粗实线 `2.0 pt`）。若 TPF 与 TPLF 纵轴范围不同，在子图角标或轴旁明确标出量程差异。

2. **`Fig2_ClosedLoopGradientAuthorization`**（*Task-driven continuous authorization under stealthy trajectory corruption*）
   - 聚焦 20 车 TPF `SlowDrift_Combined` 非相邻隐蔽漂移边 `$V_4 \to V_6$`：
   - `(a)` 发送轨迹被注入的位置偏差 `$\delta p_{6,4}(t)$` 与速度偏差 `$\delta v_{6,4}(t)$`（双轴或归一化清晰展示），叠加细阶梯线 `$g_{6,4}(t)$`，标注 *Ground-truth injection (unobserved)*。
   - `(b)` 窗口闭环任务梯度 `$\widehat{q}_{6,4}[m]$`（`$m=1,\dots,18$`）与死区带 `$[-\tau_q, \tau_q] = [-10^{-3}, 10^{-3}]$`（可使用主图 + 死区局部放大插图或双尺度变换，确保 `10^{-3}` 死区带与 `4.1\times 10^{-2}` 峰值同时清晰可辨）；按 `abs(cAfter - cBefore) > 1e-12` 用实心 `#245B9E` 标记真实更新窗、空心灰圈标记死区保持窗，并标注 `0 invalid/frozen windows`。
   - `(c)` 阶梯线（`stairs`）绘制真实闭环运行的 `Fixed Authorization`（`#D17A32` 虚线）、`CLGA-ZT-DMPC`（`#245B9E` 实线）及可选对照（如 `No-directional-gradient`）的 `$c_{6,4}[m]$`。
   - `(d)` 同一接收车 `V6` 的闭环间距误差 `$e_{d,6}(t)$`（并在框内附 `V6` 窗口任务损失均值与 `$e_{d,6}$` RMS 对比值）。

3. **`Fig3_TerminalFeasibility_And_Safety`**（*Terminal feasibility correction and safety-filtered execution*）
   - `(a)` 基于 `ReachableSet_SingleState.mat` 绘制固定单状态 `$X_0$` 下的精确二维数值可达集 `$\mathcal{Y}_{i,T}(X_0)$`（浅蓝填充 + 实线边界），同图展示同一 `$X_0$` 下的**不可达修正分支** `$\bar{y}_{i,T} \to y_{i,T}^{\star}$` 与**可达保持分支** `$\bar{y}_{i,T} = y_{i,T}^{\star}$`（轴标题注明固定时刻与车辆编号）。
   - `(b)` 20 车急刹全队最大无量纲终端见证残差：`$\max_i r_p/\mathrm{tol}_p$`、`$\max_i r_v/\mathrm{tol}_v$`、`$\max_i r_T/\mathrm{tol}_T$`（对数纵轴，红色虚线阈值 `$1$`）。
   - `(c)` 基于 `SafetyInterval_S2.mat` 绘制 `S2` 车辆 `V3` 的标称输入 `$u_3^{\mathrm{cmd}}(k)$`、滤波执行输入 `$u_3^{\mathrm{A}}(k)$` 及浅绿色阴影安全可用输入区间 `$[u_{3,\min}^{\mathrm{safe}}(k), u_{3,\max}^{\mathrm{safe}}(k)]$`。
   - `(d)` 全车队最小车间距离 `$d_{\mathrm{global}}^{\min}(t)$`：主图展示 `TPF Hard-Brake`（`14.15 m`）、`TPLF Hard-Brake`（`18.90 m`）、`TPF Degraded (c=0) + Auto-CTH`（`19.80 m`）与安全阈值 `$d_{\min}=5\,\mathrm{m}$`；独立小插图专门展示降级失败对照 `$c=0, h_{\mathrm{fb}}=0$` 完整负间距轨迹（`min = -45.99 m`）。

4. **`Fig4_ClosedLoopGradientVerification`**（*Numerical verification of closed-loop directional sensitivities*）
   - `(a)` 标题严格定为 `(a) KKT-FD Consistency Across Perturbation Scales`：绘制 S1/S2 全部 8 条边在 `$\epsilon \in \{10^{-3}, 10^{-4}, 10^{-5}\}$` 下的 `$E_q = |q_{\mathrm{KKT}}-q_{\mathrm{FD}}|/\max(10^{-12},|q_{\mathrm{KKT}}|,|q_{\mathrm{FD}}|)$`，标出 `1%` 阈值线、`$\epsilon=10^{-4}$` 最大误差 `0.248%` 及 `S1/TPLF (3←1)` 在 `$\epsilon=7.81\times 10^{-5}$` 的单侧守卫点 `0.0063%`；对分支切换无效样本（`S2/TPF (3←1) @ 10^{-3}`）在顶部独立状态带用红色 `×` 显式标为 `Branch-switched (invalid)`，不得静默丢弃或置零。
   - `(b)` 等横纵轴范围的 `$q_{\mathrm{KKT}}$` vs `$q_{\mathrm{FD}}$`（`$\epsilon=10^{-4}$`，全部 8 条边，含正负梯度）散点一致性图，配 `$y=x$` 对角虚线，并加入零点附近负/小梯度簇 `[-0.045, +0.005]` 局部放大插图。
   - `(c)` 基于 `GradientAudit_6Mod_Branches.mat` 绘制 **6 个敏感度模块**（`$D_{ij}y_{i,T}^{\star}$`、`$D_{ij}\mathbf{U}_i^{\star}$`、`$D_{ij}u_i^{\mathrm{A}}$`、`$S_{ij}^x$`、`$S_{ij}^a$`、`$D_{ij}\ell_i$`）的无量纲归一化相对误差对数柱状图（对照 S1 主动投影与 S2 主动安全）。
   - `(d)` 删除原反事实价值图，替换为 4 个代表性 20 车工况的**敏感度分支构成与有效边梯度率 100% 堆叠图**（区分可达恒等、主动投影解析 Layer-1、主动投影严格差分回退、主动安全边界、扰动/切换冻结），图注或标题体现“主 DMPC KKT + 终端守卫解析/严格差分回退”的真实实现结构。

5. **`Fig5_CoreMechanismAblation`**（*Ablation study of dual-channel authorization and closed-loop gradients*）
   - 仅保留 4 种核心机制消融（15 车 TPF & TPLF 同场景：`Fixed`、`Running-only`、`No-terminal-gradient`、`CLGA-ZT-DMPC`）：
   - `(a)` 统一评价任务损失 `$J_{\mathrm{fix20}}$`（柱顶垂直标注精确数值）；
   - `(b)` 车距跟踪误差 RMS；
   - `(c)` 控制输入变化 `$\Delta u$` RMS；
   - `(d)` 最大窗口梯度幅值 `$\max |\widehat{q}_{ij}[m]|$`（对数纵轴，起点 `$10^{-8}$`，突出 `TPF` 下 `$1.27\times 10^{-7}$` / `$1.09\times 10^{-7}$` 与 `$5.72\times 10^{-2}$` 的 5 个数量级差距），同时在柱顶/标签直接标出按 `$|\Delta c_{ij}|>10^{-12}$` 统计的真实有效更新次数（TPF：`0 / 0 / 60`；TPLF：`0 / 0 / 19`），并标注 `$\tau_q=10^{-5}$`（更新仍为 `0`）与 `$\tau_q=0$`（最大漂移 `$1.62\times 10^{-6}$`）结论。

---

### 4. Phase 3：配套表格自动导出、流水线入口与自检回归

1. **新增顶层一键入口 `RunCLGA5FigPaperPipeline.m`**（支持参数 `(run_id, skipExistingSims, rerunSameEnvTiming)`，默认 `('paper_5fig_20261205', true, false)`）：
   - 串联 Phase 0 → Phase 1 → Phase 2，并在 `results_clga_v25/paper_5fig_20261205/tables/` 自动导出 4 张论文表格（同时输出 `.csv` 与可直接贴入论文的 `.md` / `.tex` 汇总 `PAPER_TABLES_1_TO_4.md`）：
     - `Table1_15Veh_Benchmark_And_Ablation.csv`（15 车全部 9 方法 TPF/TPLF 对比）
     - `Table2_20Veh_ABCD_2x2_Matrix.csv`（20 车 A/B/C/D 2×2 正交对照 + 受攻击车/健康车/局部速度 RMS + 真实更新次数）
     - `Table3_Stress_Timing_Comparison.csv`（急刹 4 配置 P95 耗时与任务损失表；若 `rerunSameEnvTiming == false` 必须保留 `TimingSource` 列区分历史严格基线与新测运行，不虚报精确加速比；若 `true` 则在同一 `-singleCompThread` 会话顺序重测 4 组）
     - `Table4_Supplementary_Sensitivity_And_Safety.csv`（汇总 `tauQ` 死区、`c0=1`、`ds=5`、5 步包络越界 `0/176` & `0/3334`、雷达缓存与式 29 反事实价值 `V_ij`）
2. **编写并执行自动图元数值校验**：
   - 在流水线末尾用 `openfig(..., 'invisible')` 逐一打开 5 张 `.fig`，自动核对：
     - Fig. 1 四子图 CLGA 与 Fixed 包络曲线点数（`181`）与源 MAT 最大误差；
     - Fig. 2(b)(c)(d) 的 18 个窗口梯度值、阶梯授权值、V6 车距误差与源 MAT 最大误差；
     - Fig. 3(a) 72 个边界点的均衡残差（`<= 1e-4`）与盒约束残差（`<= 1e-8`）、Fig. 3(b) 3 条归一化残差曲线、Fig. 3(c) 安全上下界、Fig. 3(d) 最小间距曲线（含插图 `-45.9888 m`）；
     - Fig. 4(a)–(d) 散点/误差柱/分支比例之和（`= 100%`）；
     - Fig. 5(a)–(d) 全部柱高与真实更新计数。
   - 所有图元与源数据的数值最大绝对误差必须 `< 1e-12`，校验结果写入 `results_clga_v25/paper_5fig_20261205/Figure5_DataChecks.csv`。
3. **新增冒烟回归并重跑全量测试**：
   - 在 `tests/clga_v25/TestCLGAV25Round2Regressions.m` 末尾新增 1 项非破坏性测试 `testPaper5FigPlotDispatchAndRealizedUpdateCount`（验证 `PlotFigures("clga_paper_5fig", ...)` 可正常调用或验证辅助统计函数按 `|Δc|>1e-12` 计数且输出无开发期术语）。
   - 运行完整 `runtests('tests/clga_v25')`，确保 **40 / 40 全绿通过**，结果保存为 `results_clga_v25/paper_5fig_20261205/RegressionTests_5Fig.csv`。
4. **视觉自检**：
   - 逐张打开生成的 5 张 300 DPI `.png` 图像人工检查：确认无图例压线、无柱顶数字出框或重叠、无 LaTeX 解析报错文本、无 `V2.5 / Legacy / Round10` 字样残留。
5. **生成交付报告**：
   - 在 `results_clga_v25/paper_5fig_20261205/PAPER_5FIG_DELIVERY_REPORT.md` 写入完整交付报告（含新增/修改文件表、Phase 0 的 2×2 A/B/C/D 关键指标与主图口径选择理由、5 张图每子图对应的精确源 MAT 路径与字段名、`Figure5_DataChecks.csv` 最大偏差、全量回归结果及一键复现命令）。
```

---

## 第二部分：交付方案与对抗验收标准（供你收回结果后交给我核验）

当执行 Agent 宣称完成后，它必须交付以下 **五类可核验实体产物**，我们后续将直接用 **源码 + 原始 `.mat` + `openfig(.fig)`** 逐项对抗核验（不轻信任何口头总结或手填 CSV）：

### 1. 强制交付文件清单（缺一不可）

| 类别 | 必须存在的路径（相对于 `DPF_ZT_DMPC_Final/`） | 验收作用 |
| :--- | :--- | :--- |
| **代码入口** | `Simulation/RunCLGA5FigSupplement.m`<br>`Figures/BuildCLGA5FigAuxData.m`<br>`Figures/PlotCLGAZTDMPCPaper.m`<br>`RunCLGA5FigPaperPipeline.m`<br>`Figures/PlotFigures.m`（含 `"clga_paper_5fig"`） | 源码静态审查与一键重绘复现 |
| **Phase 0 原始数据** | `results_clga_v25/paper_5fig_20261205/ab_fixed_pgo/N20_{TPF,TPLF}_{SlowDrift_Combined,Formal_FDI_Mixed}.mat`（4 份）<br>`results_clga_v25/paper_5fig_20261205/cd_fixed_dpf/N20_{TPF,TPLF}_{SlowDrift_Combined,Formal_FDI_Mixed}.mat`（4 份） | 独立核验 A 组纯报文固定授权与 C 组 DPF 固定授权的真实闭环轨迹 |
| **Phase 1 辅助数据** | `results_clga_v25/paper_5fig_20261205/aux_data/ReachableSet_SingleState.mat`<br>`results_clga_v25/paper_5fig_20261205/aux_data/SafetyInterval_S2.mat`<br>`results_clga_v25/paper_5fig_20261205/aux_data/GradientAudit_6Mod_Branches.mat` | 独立调用 `RolloutCLGADynamics` 校验单状态可达域边界真实性、安全区间与 6 模块归一化公式 |
| **Phase 2 五张主图** | `results_clga_v25/paper_5fig_20261205/figures/` 下：<br>1. `Fig1_Platoon20_TrackingComparison.{pdf,fig,png}`<br>2. `Fig2_ClosedLoopGradientAuthorization.{pdf,fig,png}`<br>3. `Fig3_TerminalFeasibility_And_Safety.{pdf,fig,png}`<br>4. `Fig4_ClosedLoopGradientVerification.{pdf,fig,png}`<br>5. `Fig5_CoreMechanismAblation.{pdf,fig,png}`<br>（每种格式严格 5 个文件，共 15 个图形文件） | PNG 多模态排版目检 + `.fig` 的 `openfig` 原始曲线/散点/柱高反查 |
| **Phase 3 表格与自检** | `results_clga_v25/paper_5fig_20261205/tables/Table1_15Veh_Benchmark_And_Ablation.csv`<br>`results_clga_v25/paper_5fig_20261205/tables/Table2_20Veh_ABCD_2x2_Matrix.csv`<br>`results_clga_v25/paper_5fig_20261205/tables/Table3_Stress_Timing_Comparison.csv`<br>`results_clga_v25/paper_5fig_20261205/tables/Table4_Supplementary_Sensitivity_And_Safety.csv`<br>`results_clga_v25/paper_5fig_20261205/tables/PAPER_TABLES_1_TO_4.md`<br>`results_clga_v25/paper_5fig_20261205/Figure5_DataChecks.csv`<br>`results_clga_v25/paper_5fig_20261205/RegressionTests_5Fig.csv`<br>`results_clga_v25/paper_5fig_20261205/PAPER_5FIG_DELIVERY_REPORT.md` | 论文正文/补充材料直接制表 + 图表数值一致性与回归证明 |

---

### 2. 十条硬性对抗验收判据（Acceptance Gates）

收回交付后，按以下 10 条硬指标判定 **通过 / 失败**：

1. **只读归档完好性**：`git status` 与文件时间戳核查确认 `paper_unified_20261202*`、`package2_20261204`、`package3_20261204`、`PlotCLGAV25Paper.m` 未被篡改。
2. **2×2 正交实验真实性（Phase 0）**：新跑 8 份 A/C MAT 全部 `Collision=0, SolverFail=0, FallbackCnt=0`；A 组 `26,640` 个边拍 `lambda_run=lambda_term=1, gate=double(packet_valid)`；A/C 两组 `c_hist` 全程恒等于 `0.5`；Table II 全部 16 行由原始 MAT 独立复算误差 `< 1e-12`。
3. **禁止假固定授权线（Fig. 1 & Fig. 2c/d）**：`openfig` 提取 Fig. 1 包络线与 Fig. 2(d) V6 误差线，核对确认 `Fixed Authorization` 曲线 100% 来自 Phase 0 真实闭环 MAT（A 组或 C 组），而非静态参考线。
4. **真实更新次数与零伪造冻结（Fig. 2b & Fig. 5d）**：核对确认更新标记与更新次数严格等于 `sum(abs(cAfter - cBefore) > 1e-12)`（TPF 15 车消融为 `0 / 0 / 60`），且 Fig. 2(b) 在 `6←4` 上未伪造不存在的冻结数据点。
5. **单状态二维可达域数学严密性（Fig. 3a）**：从 `ReachableSet_SingleState.mat` 读取 `X0` 与全部边界控制序列 `U_boundary`，独立运行 `RolloutCLGADynamics` 验证：① 所有边界点共享完全相同的 `X0`（差异 `= 0`）；② 所有边界点均衡残差 `|T_N - h(v_N)| <= 1e-4`、盒约束越界 `<= 1e-8`；③ `openfig` 提取的边界多边形与验证点坐标误差 `< 1e-12`。
6. **无量纲三残差与精确认证安全区间（Fig. 3b/c）**：Fig. 3(b) 包含位置、速度、均衡转矩全部 3 条除以各自容差的无量纲曲线且全段 `< 1`；Fig. 3(c) 阴影上下界与 `FilterCLGAInput` 重放的 `[uSafeLower, uSafeUpper]` 误差 `< 1e-12`。
7. **梯度一致性散点、无效点显式标记与 6 模块归一化（Fig. 4）**：Fig. 4(a) 标题已更新、包含全部 8 条边且显式标出分支切换无效样本（未丢弃或置零）；Fig. 4(b) 为等轴范围 `y=x` 散点图（含正负梯度与零点附近放大插图）；Fig. 4(c) 完整覆盖 6 个模块且为无量纲归一化相对误差；Fig. 4(d) 各工况分支比例之和严格等于 `100%`。
8. **出版视觉与术语净空（全部 5 张 PNG + `.fig`）**：字体为 `Times New Roman`，LaTeX 数学公式无源码裸露或乱码，线型/色号匹配规范，无图例压曲线、无标签出框或重叠；遍历全部 `.fig` 的 `Text / Title / Legend / Axes` 字符串，确认 `0` 处出现 `V2.5`、`Legacy`、`Round10`。
9. **计时表诚实性（Table III）**：若未同环境单线程重跑急刹 4 组，表内必须明确标出 `TimingSource` 且正文/报告不声称跨环境精确加速比；明确保留 `> 100 ms` 实测结论。
10. **全量回归通过**：`tests/clga_v25` 全套回归（含新增 5 图冒烟用例，共 `40/40`）全部 `Passed == 1`。

---

### 3. 要求执行 Agent 返回的交付摘要结构

执行 Agent 结束任务时，必须在最终回复及 `PAPER_5FIG_DELIVERY_REPORT.md` 中按以下 6 节汇报：

1. **新增与修改文件清单**（含路径与职责说明）
2. **Phase 0（2×2 A/B/C/D）实测关键指标汇总表与 Fig. 1–2 口径选择依据**
3. **五张主图（20 子图）与源 MAT 字段精确映射表**（逐子图列出读取的 `.mat` 文件路径、变量名及关键实测极值）
4. **`Figure5_DataChecks.csv` 图元反查汇总**（逐图列出核对点数与 `MaxAbsDiff`）
5. **全量回归测试结果**（`Passed / Failed / Duration`）
6. **一键复现 MATLAB / PowerShell 命令**
