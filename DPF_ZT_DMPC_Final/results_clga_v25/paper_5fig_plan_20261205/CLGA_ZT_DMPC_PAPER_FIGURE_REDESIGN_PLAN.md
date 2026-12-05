# CLGA-ZT-DMPC 论文实验图片重构与补充实验详细实施方案

- **制定日期**: 2026-12-05
- **独立运行批次 (`run_id`)**: `paper_5fig_20261205`
- **归档保护原则**: 不覆盖既有 `paper_unified_20261202*`、`package2_20261204`、`package3_20261204`、`round2`–`round10` 只读归档；不破坏现有 39/39 回归测试与原 `PlotCLGAV25Paper.m`。
- **核心叙事主线**: 以 **CLGA-ZT-DMPC** 为独立创新方法（不将 DPF 作为论文主创新展开），全部 5 张正文实验图与 4 张配套表格围绕五个核心问题展开：
  1. **Q1（机制）**：CLGA 能否仅凭闭环任务表现自主调整邻居授权？→ **Fig. 2**
  2. **Q2（必要性）**：Running 与 Terminal 双通道协同及终端敏感度是否必要？→ **Fig. 5**
  3. **Q3（约束与安全）**：两阶段终端可达性修正与短时域安全滤波是否真正有效？→ **Fig. 3**
  4. **Q4（正确性）**：闭环全方向敏感度链是否数值准确、分支透明？→ **Fig. 4**
  5. **Q5（闭环收益）**：新方法在规模化编队下是否切实改善实际控制性能？→ **Fig. 1 + Table I/II**

---

## 一、总体架构拍板（5 正文实验图 + 4 配套表格）

采用 **5 张正文实验图（20 个子图）+ 4 张规范表格**（系统架构图另作 Method 节配图，不占 5 张实验图名额）：

| 产物 | 对应论证问题 | 定位与职责 | 相对现有版本的核心升级 |
| :--- | :---: | :--- | :--- |
| **Fig. 1** | Q5 | 20 车规模化编队跟踪性能对比（TPF/TPLF） | 加入**真实闭环运行**的 Fixed Authorization 最大误差包络；不混入 15 车外部基线 |
| **Fig. 2** | Q1 | 闭环梯度连续授权因果机制（`V4→V6`） | 删除 DPF `λ` 与重合权重图，改为“注入偏差+门控 → 窗口梯度+死区 → 阶梯授权 → V6 闭环误差/损失”4 步因果链 |
| **Fig. 3** | Q3 | 终端可达性修正与安全滤波执行（合并旧 Fig. 4+5） | 新增**同一固定状态 `X0` 的二维数值可达域边界**、三项无量纲归一化残差（阈值 1）、精确认证安全输入区间阴影 `[u_safe_min, u_safe_max]` |
| **Fig. 4** | Q4 | 全方向 KKT 梯度数值验证（重构旧 Fig. 6） | 全部 8 条边显式标出分支切换无效点；等轴 `y=x` 散点+小梯度放大图；6 模块归一化误差；以分支结构与有效率替换反事实价值 |
| **Fig. 5** | Q2 | 双通道与终端敏感度核心消融（重构旧 Fig. 7） | 聚焦 4 核心消融，新增对数梯度幅值（5 量级差异）与按 `|Δc|>1e-12` 统计的真实更新次数，并结合 `τ_q=1e-5/0` 排除死区伪因 |
| **Table I** | Q5 | 15 车 9 方法完整外部基准与消融表（正文） | 完整收纳 `Original DMPC`、`Zhang et al.`、`Legacy DPF-ZT`、`Fallback` 及 5 组 CLGA 变体 |
| **Table II** | Q1/Q5 | 20 车 2×2 正交矩阵（A/B/C/D）与分组指标表（正文） | 补齐 A（无DPF+固定）、C（有DPF+固定），与现有 B、D 构成完整 2×2 公平对照 |
| **Table III** | 工程开销 | 急刹 4 配置计算耗时与任务损失表（正文/附录） | 同环境单线程重测（或明确标注归档基线来源），如实说明极端急刹 > 100 ms |
| **Table IV** | 补充验证 | 死区/初值/尺度敏感性、5 步包络、雷达缓存与 `V_ij`（补充材料） | 完整保留归档深度核验证据，避免正文图过载 |

---

## 二、分阶段实施路线（Phase 0 → Phase 3）

### Phase 0：补齐 2×2 矩阵缺失实验（A 组与 C 组，预计 10–15 分钟）

新增脚本 `Simulation/RunCLGA5FigSupplement.m`，在独立目录 `results_clga_v25/paper_5fig_20261205/ab_cd/` 运行 8 组 20 车仿真（与既有 B、D 组使用完全一致的 `paper_formal` 基准参数、随机种子、场景日程与 `initialAuthorization = 0.5`）：

| 组别 | DPF 证据 (`admissionMode`) | 授权更新 (`enableUpdate`) | 拓扑 × 场景 | 数据状态 |
| :---: | :--- | :---: | :--- | :--- |
| **A** | `"packet_gate_only"`（无 DPF） | `false`（固定 `0.5`） | `{TPF, TPLF} × {SlowDrift_Combined, Formal_FDI_Mixed}` | **Phase 0 新跑（4 组）** |
| **B** | `"packet_gate_only"`（无 DPF） | `true`（CLGA 梯度更新） | 同上 | 复用 `package3_20261204/packet_gate_only/`（已有 4 组） |
| **C** | `"dpf"`（双通道 DPF） | `false`（固定 `0.5`） | 同上 | **Phase 0 新跑（4 组）** |
| **D** | `"dpf"`（双通道 DPF） | `true`（CLGA 梯度更新） | 同上 | 复用 `paper_unified_20261202_platoon20/`（已有 4 组） |

**Phase 0 门控口径规则（自动定案，消除含糊）**：
- **判据**：检查 `A vs B` 在 `SlowDrift_Combined` 与 `Formal_FDI_Mixed` 上的统一任务损失 `CommonTaskLoss_Fix20`、`DeltaU_RMS`、`Ed_RMS_AttackedVeh` 及碰撞/求解失败数。
- **情景 1（去 DPF 独立主线成立）**：若无 DPF 条件下 B 相对 A 在综合损失与受攻击车误差/转矩平滑度上均取得清晰且零故障的闭环改善，则 **Fig. 1 与 Fig. 2 直接采用纯报文门控的 A vs B**（彻底不依赖 DPF 即可讲通全文），同时在 **Table II** 完整报告 A/B/C/D 四组数据。
- **情景 2（强混合 FDI 下需准入前置保护）**：若 `SlowDrift_Combined` 中可观测强 FDI（`18←17`）在纯报文门控下主导了全队误差，导致 `C vs D` 更能干净揭示隐蔽漂移下的梯度授权收益，则 **Fig. 1 与 Fig. 2 采用 C vs D**（正文仅将前置报文准入视作已知门控接口、不展开 DPF 细节），并在 **Table II** 独立突出 **A vs B** 的无 DPF 净收益。

---

### Phase 1：三个只读数值后处理数据集（预计 2–3 分钟）

新增脚本 `Figures/BuildCLGA5FigAuxData.m`，输出至 `results_clga_v25/paper_5fig_20261205/aux_data/`：

1. **`ReachableSet_SingleState.mat`（支撑 Fig. 3a）**：
   - 从 `N20_TPF_Occlusion_Brake_Disturb.mat` 自动定位急刹中最大投影位移的主动投影拍 `(k*, i*)`，取出该拍**唯一固定状态** `X0 = [p, v, T]`、车辆参数 `Vehicle_Type` 及盒约束 `[lb, ub]`。
   - 在固定 `X0`、终端均衡约束 `e_T = T_N - h(v_N) = 0` 和 `lb <= U <= ub` 下，在归一化 `(Δp_T / 20, v_T / 5)` 平面沿 **72 个均匀极角方向** `θ_r` 用 `fmincon` 求解支持函数最大值，获得精确数值可达域边界 `∂Y_T(X0)`（所有边界点独立校验残差 `< 1e-4`）。
   - 在同一个固定状态 `X0` 上构造并验证两个演示点：
     - **不可达分支**：该拍真实原始候选 `y_bar_T` 与 `ProjectCLGATerminal` 输出的精确投影 `y*_T ∈ ∂Y_T(X0)`；
     - **可达分支**：取可达域内部一实际可达候选（如 shifted assumed 终端点或缩放内点），调用 `ProjectCLGATerminal` 验证 `projectionActive == false` 且 `y*_T == y_bar_T`。
2. **`SafetyInterval_S2.mat`（支撑 Fig. 3c）**：
   - 对 `round3_20261130/s1_s2_branch_diag/S2_TPF.mat` 的 V3 窗口调用只读 `ReplayCLGAWindow`，从 `stepRecs{h}.safety` 提取每拍精确认证安全输入区间 `[uSafeLower(k), uSafeUpper(k)]`、标称 `uCmd(k)`、实际执行 `uApplied(k)` 及干预标记 `intervened(k)`。
3. **`GradientAudit_6Mod_Branches.mat`（支撑 Fig. 4）**：
   - 汇总 `S1_S2_Analytical_ClosedLoopFD.csv`（8 条边 × 3 步长 = 24 点，保留 `S2/TPF (3←1) @ 1e-3` 的 `both_sides_branch_switched` 无效标记）与 `S1_TPLF_Edge31_FD_Refinement.csv`（`7.8125e-5` 单侧分支守卫 `6.304e-5`）。
   - 对 `S1_TPF` `(3←2)`（主动投影）和 `S2_TPF` `(3←2)`（主动安全）重放并计算 **6 个传播模块的归一化相对误差**：
     - (1) 终端投影 `D_{ij} y*`
     - (2) 主 DMPC 解 `D_{ij} U*`（补齐旧 Fig. 6c 缺失的主优化层）
     - (3) 安全滤波执行 `D_{ij} u^A`
     - (4) 状态递推 `S_{ij}^x`
     - (5) 假设轨迹移位 `S_{ij}^a`
     - (6) 单拍闭环损失 `D_{ij} ℓ`
     每个模块误差均除以该模块有限差分敏感度范数（分母下界 `1e-12`），消除不同物理量纲不可比问题。
   - 统计 4 类典型工况（`N20_TPF_NoAttack_V25`、`N20_TPF_SlowDrift_Combined`、`N20_TPLF_Occlusion_Brake_Disturb`、`package2_20261204/analytical/N20_TPF_Occlusion_Brake_Disturb`）中全部评估边拍的分支占比：*内部恒等（Eq. 21）*、*主动投影解析 Layer-1 接受*、*主动投影严格差分回退（Eq. 20a）*、*安全边界激活*、*冻结/无效（扰动或分支切换）*。

---

### Phase 2：五张出版级核心实验图规范（`Figures/PlotCLGAZTDMPCPaper.m`）

#### 统一出版视觉规范
- **画幅**：双栏宽 `180 mm × 118–124 mm`（统一 2×2 `tiledlayout`，`Padding = 'compact'`，`TileSpacing = 'compact'`）。
- **字体与字号**：全局 `Times New Roman`；坐标轴刻度 `8.5 pt`，轴标签 `9 pt`，子图标题 `9.5 pt`（加粗），图例 `8 pt`（无边框）。
- **公式**：全部数学标签启用 `Interpreter = 'latex'`，严格执行变量斜体、描述性上下标正体（如 `$c_{ij}[m]$`、`$y_{i,T}^{\star}$`、`$D_{ij}u_i^{\mathrm{A}}$`、`$\widehat{q}_{ij}[m]$`、`$\widetilde{q}_{ij}[m]$`）。
- **配色与线型**：
  - `CLGA-ZT-DMPC`：`#245B9E`，实线 `-`，`2.0 pt`
  - `Fixed Authorization`：`#D17A32`，虚线 `--`，`1.6 pt`
  - `Running-only`：`#388B6F`，点划线 `-.`，`1.5 pt`
  - `No-terminal-gradient`：`#8468A4`，点线 `:`，`1.5 pt`
  - `Original DMPC` / 健康车 / 辅助基线：`#898989`，细线 `0.9–1.3 pt`
- **背景与网格**：纯白底，浅灰主网格（`GridAlpha = 0.18`），关闭次网格，开启 `box on`。
- **术语清理**：图中杜绝 `V2.5`、`Legacy`、`Round10` 等开发期命名；正文方法名统一为 `CLGA-ZT-DMPC`。
- **更新统计口径**：一律从原始 MAT 的 `abs(w.cAfter - w.cBefore) > 1e-12` 统计真实非零授权更新，不直接使用历史 MAT 的 `w.updatedEdgeMask`。
- **导出格式**：每图输出矢量 `.pdf`（`ContentType = 'vector'`）、可编辑 `.fig` 及 300 DPI `.png` 至 `results_clga_v25/paper_5fig_20261205/figures/`。

#### 逐图详细规格

1. **Fig. 1 (`Fig1_Platoon20_TrackingComparison`)**
   - **图名**：*Large-scale platoon tracking responses under mixed communication disturbances.*
   - **子图**：`(a) TPF Spacing Error`、`(b) TPF Velocity Error`、`(c) TPLF Spacing Error`、`(d) TPLF Velocity Error`。
   - **内容**：浅饱和背景区标注慢漂移 / 丢包 / 混合 FDI；16 辆健康车用半透明浅灰细线（`#B8B8B8`, `0.8 pt`）；4 辆受攻击车 `V6, V10, V14, V18` 用 4 种不同颜色/线型（`1.2 pt`）清晰标注车号；叠加 `CLGA-ZT-DMPC` 最大绝对误差包络（`#245B9E` 粗实线 `2.1 pt`）与真实闭环 `Fixed Authorization` 最大绝对误差包络（`#D17A32` 虚线 `1.7 pt`）。TPF 与 TPLF 使用各自合适纵轴并在图注中明确提醒尺度差异。

2. **Fig. 2 (`Fig2_ClosedLoopGradientAuthorization`)**
   - **图名**：*Task-driven continuous authorization under stealthy trajectory corruption.*
   - **目标边**：典型非相邻隐蔽漂移边 `V4 → V6`（TPF 20 车 `SlowDrift_Combined`）。
   - **子图**：
     - `(a)` 注入的发送轨迹位置偏差 `δp_{6,4}(k)`（左轴）与速度偏差 `δv_{6,4}(k)`（右轴）+ 细阶梯门控线 `g_{6,4}(k) = 1`，标注“仿真评价真值（控制器不可见）”，直观体现“报文正常接收但对控制有害”。
     - `(b)` 窗口闭环梯度 `\widehat{q}_{6,4}[m]`（`m = 1..18`）与死区带 `[-\tau_q, \tau_q] = [-10^{-3}, 10^{-3}]`（采用对称对数/线性分段刻度使 `10^{-3}` 死区与 `4.1\times 10^{-2}` 峰值同时清晰）；用实心深蓝圆点标出真实主动更新窗（含 `w02` 良性微升权与 `w04–w06, w13–w14` 漂移降权）、空心灰圆点标出死区保持窗，并标注该边 `0` 冻结窗（绝不虚构冻结样本）。
     - `(c)` 窗口阶梯线（`stairs`）展示真实闭环 `Fixed Authorization`（`#D17A32` 虚线）、`CLGA-ZT-DMPC`（`#245B9E` 粗实线）及对比项（若采用 C/D 线则含 `No-Directional-Gradient` `#898989` 点线）的 `c_{6,4}[m]` 演化。
     - `(d)` 同一接收车 `V6` 的闭环间距误差 `e_{d,6}(k)`（附瞬时/平均任务损失与 RMS 数值框），直接闭环验证降权带来的实际控制改善。

3. **Fig. 3 (`Fig3_TerminalFeasibility_And_Safety`)**
   - **图名**：*Terminal feasibility correction and safety-filtered execution.*
   - **子图**：
     - `(a)` 单状态 `X0` 二维数值可达集 `Y_T(X0)`（浅蓝填充区域 + 72 向精确数值边界 `∂Y_T(X0)`），同图展示：① 不可达候选 `y_bar_T → y*_T` 投影箭头；② 域内可达候选 `y*_T = y_bar_T` 恒等分支。
     - `(b)` 20 车急刹全队最大归一化终端见证残差：`max_i r_p/tol_p`、`max_i r_v/tol_v`、`max_i r_T/tol_T`（对数纵轴，红色虚线阈值 `1`，100% 满足 `< 1`）。
     - `(c)` S2 V3 安全滤波：`u_3^{cmd}(k)`（`#D17A32` 虚线圆点）、实际执行 `u_3^{\mathrm{A}}(k)`（`#245B9E` 实线方块）及底层浅绿阴影精确安全可用输入区间 `[u_{\min}^{\mathrm{safe}}(k), u_{\max}^{\mathrm{safe}}(k)]`。
     - `(d)` 20 车全队最小车间距离 `d_{\mathrm{global}}^{\min}(k)`：`TPF Hard-Brake+Occ+Dist`（`min = 14.15 m`）、`TPLF Hard-Brake+Occ+Dist`（`min = 18.90 m`）、`TPF Degraded (c=0) + Auto-CTH`（`min = 19.80 m`）及安全底线 `d_min = 5 m`；右上/右下独立角标插图专门展示降级对照 `c=0, h_fb=0` 完整碰撞曲线（`min = -45.99 m`），明确与攻击主工况区隔。

4. **Fig. 4 (`Fig4_ClosedLoopGradientVerification`)**
   - **图名**：*Numerical verification of closed-loop directional sensitivities.*
   - **子图**：
     - `(a)` *KKT–FD Consistency Across Perturbation Scales*：全部 8 条边在 `ε ∈ {10^{-3}, 10^{-4}, 10^{-5}}` 下的 `E_q = |q_{\mathrm{KKT}}-q_{\mathrm{FD}}|/\max(10^{-12},|q_{\mathrm{KKT}}|,|q_{\mathrm{FD}}|)`，含 `1%` 门槛线、标注 `ε=10^{-4}` 最大相对误差 `0.248%` 以及 `S1/TPLF (3←1)` 在 `7.8125\times 10^{-5}` 的单侧分支守卫值 `6.30\times 10^{-5}`；顶部独立条带用 `×` 显式标出 `S2/TPF (3←1) @ 10^{-3}` 分支切换无效点。
     - `(b)` 等轴 `q_{\mathrm{KKT}}` vs `q_{\mathrm{FD}}`（`ε=10^{-4}`）散点一致性图：含 `y=x` 虚线，覆盖负值与正值双象限，并嵌入 `[-0.05, +0.01]` 局部放大插图清晰展示 S1 负梯度簇。
     - `(c)` 6 模块归一化灵敏度相对误差柱状图（`Dy*`、`DU*`、`Du^A`、`S_x`、`S_a`、`D_l`，对数纵轴，对照 S1 主动投影与 S2 主动安全）。
     - `(d)` 敏感度分支构成与有效梯度比例堆叠柱图（区分：内部恒等、主动投影解析 Layer-1、主动投影严格差分回退、安全边界、冻结/断链），如实反映“主 DMPC 解析 KKT + 终端解析守卫/严格差分回退”的混合数值架构。

5. **Fig. 5 (`Fig5_CoreMechanismAblation`)**
   - **图名**：*Ablation study of dual-channel authorization and closed-loop gradients.*
   - **对比方法**：4 核心消融（`Fixed Authorization`、`Running-only`、`No-terminal-gradient`、`CLGA-ZT-DMPC`，TPF & TPLF 15 车同场景）。
   - **子图**：
     - `(a)` 统一固定口径任务损失 `J_{\mathrm{fix20}}`（对数柱图 + 柱顶真实数值）
     - `(b)` 车距误差 RMS（`e_d` RMS，如实呈现 `Running-only` 间距更紧但转矩剧烈抖动的权衡）
     - `(c)` 控制输入变化 RMS（`Δu` RMS）
     - `(d)` 最大窗口梯度幅值 `max |q_hat|`（对数柱图，直观凸显 `1.27\times 10^{-7}` / `1.09\times 10^{-7}` vs `5.72\times 10^{-2}` 的 5 个数量级差距）+ 柱顶/配对标注按 `|Δc|>1e-12` 统计的真实更新次数（`0` vs `0` vs `60`），并附 `τ_q = 10^{-5}`（更新仍 `0`）与 `τ_q = 0`（最大漂移仅 `1.62\times 10^{-6}`）的实测注记。

---

### Phase 3：表格自动导出、同环境计时（可选）与自动化验收

1. **新增统一流水线入口 `RunCLGA5FigPaperPipeline.m`**（并在 `Figures/PlotFigures.m` 注册 `"clga_paper_5fig"` 分发）：
   - 自动导出 4 张论文表格（`.csv` + Markdown + LaTeX 片段）：
     - `Table1_15Veh_Benchmark_And_Ablation.csv`
     - `Table2_20Veh_ABCD_2x2_Matrix.csv`
     - `Table3_Stress_Timing_Comparison.csv`（默认直接汇总现有 4 组并显式标注来源；提供显式开关 `rerunSameEnvTiming = true` 可在单一 `-singleCompThread` 会话内同条件重跑急刹 4 组，耗时约 35–45 分钟）
     - `Table4_Supplementary_Sensitivity_And_Safety.csv`
2. **自动化 `openfig` + 视觉双验收**：
   - 自动打开全部 5 份 `.fig`，抽检每条曲线/柱高/散点与源 MAT 数值差异（要求 `MaxAbsDiff < 1e-12`），输出 `Figure5_DataChecks.csv`；
   - 逐张人工/多模态审查 5 份 300 DPI `.png`，确认无图例遮挡、无标签出框、无字体/公式乱码、无开发命名残留；
   - 复跑 `runtests('tests/clga_v25')` 确认既有 **39 / 39 回归全部保持通过**。

---

## 三、交付物与修改文件清单预览

| 文件路径 | 操作 | 作用 |
| :--- | :---: | :--- |
| `Simulation/RunCLGA5FigSupplement.m` | 新增 | Phase 0：独立运行 20 车 A/C 共 8 组仿真并生成 2×2 A/B/C/D 对比表 |
| `Figures/BuildCLGA5FigAuxData.m` | 新增 | Phase 1：生成单状态数值可达边界、S2 安全输入区间、6 模块归一化梯度与分支统计 |
| `Figures/PlotCLGAZTDMPCPaper.m` | 新增 | Phase 2：按统一 IEEE 出版风格绘制并导出 5 张主图（`.pdf/.fig/.png`） |
| `RunCLGA5FigPaperPipeline.m` | 新增 | Phase 3：串联 Phase 0–3、导出 Table I–IV 及执行 `openfig` 零误差复核 |
| `Figures/PlotFigures.m` | 微调（+3 行） | 注册 `"clga_paper_5fig"` 入口，不改动旧 `"clga"` / `"clga_paper"` |

---

## 四、执行节奏

1. **第一步（~12 分钟）**：先执行 **Phase 0**（补跑 A/C 共 8 组 20 车实验），立刻出 **2×2 A/B/C/D 实测数据表**，自动触发口径判据定案 Fig. 1–2 主图数据源；
2. **第二步（~5 分钟）**：执行 **Phase 1 + Phase 2**，生成单状态可达边界、安全区间、6 模块归一化数据及全部 5 张新图（`.pdf/.fig/.png`）；
3. **第三步（~3 分钟，同环境计时重测另加 ~40 分钟）**：导出 Table I–IV，执行 `openfig` 数值零误差核对 + 5 张 PNG 逐图视觉审查 + 39 项回归护航。
