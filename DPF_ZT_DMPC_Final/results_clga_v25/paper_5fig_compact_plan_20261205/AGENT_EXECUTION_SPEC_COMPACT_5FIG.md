# CLGA-ZT-DMPC 极简顶刊五图与三表重构：Agent 执行与交付指令

> 适用目标：将现有 5×(2×2) 诊断型图表重构为面向 *IEEE TAC / T-ITS / T-ASE / TCSI* 审稿人的 **15 子图极简论文图件 + 3 张紧凑三线表**。  
> 工作区根目录：`C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final`  
> MATLAB 可执行文件：`D:\matlabware\bin\matlab.exe`（统一使用 `-singleCompThread -batch` 调用）  
> 核心原则：**严禁重跑任何仿真，100% 只读复用已核验的原始 MAT/CSV 归档；严禁覆盖任何历史目录与既有绘图脚本。**

---

## 0. 硬性约束与只读保护边界

1. **禁止触碰以下受保护目录与文件**（完成后须用 `git status --short` 及时间戳核查确认 0 修改）：
   - `results_clga_v25/paper_5fig_20261205/`（仅只读读取 `aux_data/` 与 `ab_fixed_pgo/`、`cd_fixed_dpf/`）
   - `results_clga_v25/paper_5fig_ieee_20261205/`
   - `results_clga_v25/paper_unified_20261202*/`
   - `results_clga_v25/package2_20261204/`、`results_clga_v25/package3_20261204/`
   - `results_clga_v25/round3_20261130/`、`results_clga_v25/round10_final_20261202/`
   - `Figures/PlotCLGAZTDMPCPaper.m`、`Figures/PlotCLGAZTDMPCPaperIEEE.m`、`Figures/PlotCLGAV25Paper.m`
2. **新增交付全部落盘于以下路径**：
   - 新增绘图主函数：`Figures/PlotCLGAZTDMPCPaperCompact.m`
   - 新增三表导出脚本：`Figures/ExportCLGACompactTables.m`
   - 新增一键流水线：`RunCLGA5FigCompactPipeline.m`
   - 仅微调分发入口：`Figures/PlotFigures.m`（追加 `"clga_paper_5fig_compact"` 分支，不改动既有分支）
   - 追加 1 项轻量冒烟回归：`tests/clga_v25/TestCLGAV25Round2Regressions.m`（测试 `clga_paper_5fig_compact` 分发、15 子图数量、零误差与无禁用词）
   - 唯一输出目录：`results_clga_v25/paper_5fig_compact_20261205/`
     - `figures/`（5 图 × `.pdf` / `.fig` / `.png` = 15 文件）
     - `tables/`（`Table1_Benchmark_And_Ablation.csv`、`Table2_20Veh_Attack_And_ABCD.csv`、`Table3_Verification_Safety_Timing.csv`、`PAPER_COMPACT_TABLES_1_TO_3.md`、`PAPER_COMPACT_TABLES_1_TO_3.tex`、`FIGURE_CAPTIONS_IEEE.tex`）
     - `Figure5_Compact_DataChecks.csv`
     - `Table_Compact_SourceChecks.csv`
     - `COMPACT_5FIG_DELIVERY_REPORT.md`
3. **术语与统计铁律**：
   - 全图、全表、图注中严禁出现 `V2.5`、`Legacy`、`Round10`（大小写不敏感检查计数必须为 `0`）；历史 `Legacy DPF` 在 Table I 中统一命名为 `DPF-ZT`。
   - 窗口实际授权更新必须通过既有函数 `CLGA5FigWindowStats(w, tauQ)`（即 `abs(w.cAfter - w.cBefore) > 1e-12`）统计，禁止使用历史字段 `w.updatedEdgeMask`。
   - 所有表格数值必须由 MATLAB 脚本直接从原始 MAT/CSV 实时计算并导出，严禁手工抄写硬编码数字。

---

## 1. 统一极简顶刊视觉规范（所有 5 张图强制执行）

| 项目 | 强制参数 |
|---|---|
| 字体与字重 | 全图 `Times New Roman`，数学表达式使用 `LaTeX` 解释器；**所有坐标轴、刻度、图例、文字 `FontWeight = 'normal'`**（禁止加粗） |
| 字号层级 | 刻度标签 `8.0 pt`；坐标轴标签 `8.5 pt`；图例 `7.8–8.0 pt`；子图编号 `(a)`–`(d)` `8.5 pt` |
| 坐标框与刻度 | 四面闭合黑框 `Box = 'on'`，`LineWidth = 0.70`；内向刻度 `TickDir = 'in'`，`TickLength = [0.014, 0.02]`，`Layer = 'top'` |
| 网格线 | **仅保留极浅灰水平网格**：`XGrid = 'off'`、`YGrid = 'on'`、`GridLineStyle = '-'`（或 `':'`）、`GridColor = [0.78 0.78 0.78]`、`GridAlpha = 0.20`、`XMinorGrid = 'off'`、`YMinorGrid = 'off'` |
| 图例 | **无外边框 `Box = 'off'`**；共享图例置整图顶部居中；单子图图例保持无框紧凑置于空白处 |
| 子图标签 | **画布内无总标题（`suptitle`）**；子图仅标 `(a)`, `(b)`, `(c)`, `(d)`（不写长英文子标题，详细含义放入 `FIGURE_CAPTIONS_IEEE.tex`），使用 `text(ax, 0.5, -yDropFig/ax.Position(4), '(a)', 'Units','normalized', 'HorizontalAlignment','center', 'VerticalAlignment','top', 'Clipping','off')` 精确居中置底 |
| 统一语义配色 | Proposed (`CLGA-ZT-DMPC`)：`#00529B` `[0.000, 0.322, 0.608]` 实线 `1.25 pt`<br>Baseline (`Fixed authorization`)：`#C8372D` `[0.784, 0.216, 0.176]` 虚线 `1.20 pt`<br>Ablation (`No-dir.-grad.` / 辅线)：`#595959` `[0.349, 0.349, 0.349]` 点线 `1.15 pt`<br>攻击区间阴影：`#D9D9D9` `[0.851, 0.851, 0.851]`，`FaceAlpha = 0.28`，`EdgeColor = 'none'`<br>安全集合/次强调青绿：`#2E8B57` `[0.180, 0.545, 0.341]`<br>双拓扑消融柱色：TPF `#1F5A99` `[0.122, 0.353, 0.600]`，TPLF `#D96B27` `[0.851, 0.420, 0.153]`，描边 `[0.2 0.2 0.2]` `0.55 pt` |
| 导出参数 | `savefig` 导出 `.fig`；`exportgraphics(..., 'Units','centimeters','Width',w,'Height',h,'Padding','figure','BackgroundColor','white')` 同步导出 `300 DPI .png` 与 `'ContentType','vector'` `.pdf` |

---

## 2. 五张核心图精确规格（总计 15 子图，严禁多余 inset 与图内文字块）

所有数据源路径均相对于 `resRoot = fullfile(projectRoot, 'results_clga_v25')`，其中：
- `srcDir = fullfile(resRoot, 'paper_5fig_20261205')`
- `auxDir = fullfile(srcDir, 'aux_data')`
- `formalP20 = fullfile(resRoot, 'paper_unified_20261202_platoon20')`
- `formalAbl = fullfile(resRoot, 'paper_unified_20261202_ablation15')`

### Fig. 1：`Fig1_Platoon20_TrackingComparison`（`2×2`，`17.6 × 9.6 cm`）
- **数据源**：读取 `fullfile(auxDir, 'ab_cd_decision.mat')` 中的 `D.files(:, 1, D.selection)`（2×2：`[TPF; TPLF] × [Fixed C; CLGA D]`，场景为 `SlowDrift_Combined`）。
- **子图排布**：
  - `(a)` 左上：TPF 最大绝对间距误差 \(E_d^{\max}(k) = \max_i |e_{d,i}(k)|\)，Y 标签 `$E_d^{\max}$ (m)`，`ylim = [0, 0.68]`，`YTick = [0, 0.2, 0.4, 0.6]`
  - `(b)` 右上：TPF 最大绝对速度误差 \(E_v^{\max}(k) = \max_i |e_{v,i}(k)|\)，Y 标签 `$E_v^{\max}$ (m/s)`，`ylim = [0, 4.10]`，`YTick = [0, 1, 2, 3, 4]`
  - `(c)` 左下：TPLF 最大绝对间距误差，Y 标签 `$E_d^{\max}$ (m)`，`ylim = [0, 0.34]`，`YTick = [0, 0.1, 0.2, 0.3]`
  - `(d)` 右下：TPLF 最大绝对速度误差，Y 标签 `$E_v^{\max}$ (m/s)`，`ylim = [0, 0.64]`，`YTick = [0, 0.2, 0.4, 0.6]`
- **绘图规则**：
  - 仅绘制 2 条非负曲线：`CLGA-ZT-DMPC`（蓝实线 `1.25 pt`）与 `Fixed authorization`（红虚线 `1.20 pt`）；**删除全部 20 车个体轨迹与负半轴镜像**。
  - 攻击区间：计算 `any(string(Sfull.attack_effective_type_history) ~= "none", 2)`（实测并集为 `[2.5, 10.5] s` 与 `[11.0, 16.0] s` 两段连续浅灰带），用统一浅灰阴影绘制。
  - `XLim = [0, 18]`，`XTick = 0:3:18`；仅下排 `(c)(d)` 显示 `Time (s)`（或四图均简洁显示，确保下置 `(a)`–`(d)` 间距完全对称）。
  - 顶部置中无框 1×3 共享图例：`CLGA-ZT-DMPC`、`Fixed authorization`、`Attack intervals`。

### Fig. 2：`Fig2_ClosedLoopGradientAuthorization`（`4×1` 纵向共享时间轴，`16.0 × 12.2 cm`）
- **数据源**：`D.files(1, 1, D.selection)`（TPF `SlowDrift_Combined` 的 `Fixed C` 与 `CLGA D`）+ `fullfile(formalP20, 'N20_TPF_SlowDrift_NoDirGrad.mat')`，聚焦受攻非相邻边 `6 ← 4` 与接收车 `V6`。
- **公共时间轴与垂直穿透阴影**：
  - 4 个子图严格对齐 `XLim = [0, 18]`、`XTick = 0:3:18`。
  - `(a)(b)(c)` 隐藏 `XTickLabel`（`XTickLabel = {}`），仅 `(d)` 显示横轴刻度数字与 `Time (s)`。
  - 全部 4 个子图背景均用统一浅灰阴影标出边 `(6, 4)` 的真实慢漂移区间（`[2.5, 5.5] s` 与 `[11.0, 13.5] s`），形成垂直因果对齐线。
  - 各子图标签 `(a)`、`(b)`、`(c)`、`(d)` 可置于**各子图左上角外侧/右侧或内部左上空白处**（统一推荐置于**各子图左内上角 `(0.015, 0.93)`** 或左外侧统一列，避免 4×1 纵向堆叠中下置标签与下一子图顶框冲突；必须保持 4 个子图位置完全对齐且绝不碰曲线）。
- **四面板具体内容（零 inset、零统计文字框）**：
  - **`(a)` 隐蔽慢漂移注入**：按 `attack_pulse_index_history`、`attack_data_scale_history`、`slowDriftRate` 重建 `\delta p_{6,4}`（蓝实线 `1.20 pt`）与 `\delta v_{6,4}`（深灰虚线 `1.15 pt`），Y 标签 `Injected bias`（或 `$\delta p_{6,4}$ (m), $\delta v_{6,4}$ (m/s)`），`ylim = [-0.04, 1.22]`，`YTick = [0, 0.5, 1.0]`。**不画 `g_{6,4} ≡ 1` 曲线**（改为图注说明）。右上空白放 1 行无框图例：`$\delta p_{6,4}$ (m)`、`$\delta v_{6,4}$ (m/s)`。
  - **`(b)` 闭环窗口梯度与死区（按物理窗口结束时刻对齐）**：
    - 从 `c.window_records{6}` 读取 18 个窗口；横坐标必须取**精确物理窗口结束时刻** `tWin(wi) = w.exogTape(end).time`（实测为 `1, 2, ..., 18 s`），确保 `t = 6 s` 与 `t = 14 s` 梯度峰与 `(c)` 的降权跳变垂直对齐。
    - 按 `CLGA5FigWindowStats(w, tauQ)` 分类：实心蓝圆点（6 个实际更新点）、空心灰圆点（12 个死区保持点），以浅灰细折线连接。
    - **纵轴采用对称对数映射（零 inset 展示死区与双峰）**：`yMap(v) = asinh(v / tauQ)`（其中 `tauQ = Sfull.clga_options.tauQ = 1e-3`）。绘制映射后的死区浅灰带 `[-asinh(1), +asinh(1)]` 及 `y = 0` 细基线；设置真实物理刻度 `ticksRaw = [-0.002, 0, 0.001, 0.01, 0.04]` 映射到 `asinh(ticksRaw / tauQ)`，并标注真实物理值 `{'$-0.002$', '$0$', '$0.001$', '$0.01$', '$0.04$'}`（Y 标签 `$\widehat{q}_{6,4}[m]$`）。右上空白放 1 行无框图例：`Update`、`Dead-zone hold`、`$|q|\le\tau_q$`。
  - **`(c)` 连续授权变量 `c_{6,4}(t)`**：`stairs` 绘制 `CLGA-ZT-DMPC`（蓝实线 `1.25 pt`）、`Fixed authorization`（红虚线 `1.20 pt`）、`No-dir.-grad.`（深灰点线 `1.15 pt`），Y 标签 `$c_{6,4}$`，`ylim = [0.05, 1.08]`，`YTick = [0.2, 0.5, 0.8, 1.0]`。
  - **`(d)` 接收车 V6 间距误差 `e_{d,6}(t)`**：同上 3 条曲线（与 `(c)` 共享 1×3 顶部/面板间无框图例，不重复画两次图例），Y 标签 `$e_{d,6}$ (m)`，`ylim = [-0.78, 0.32]`，`YTick = [-0.6, -0.3, 0, 0.3]`，`yline(0)` 细基线。**删除 Loss/RMS 统计框与 2nd-pulse inset**。

### Fig. 3：`Fig3_TerminalFeasibility_And_Safety`（`1×3` 横排，`17.6 × 5.4 cm`）
- **数据源**：`ReachableSet_SingleState.mat`、`SafetyInterval_S2.mat`、以及 3 份 20 车压力/退化 MAT（`N20_TPF_Occlusion_Brake_Disturb.mat`、`N20_TPLF_Occlusion_Brake_Disturb.mat`、`N20_TPF_NoAttack_FallbackOnly.mat`）。
- **三面板内容（删去原对数残差面板与碰撞 inset）**：
  - **`(a)` 终端可达域与投影修正**：以 `R.center` 为原点绘制 72 方向闭合边界 `B = R.yBoundary - R.center`（浅蓝填充 `FaceAlpha = 0.22` + 深蓝边线 `1.20 pt`），红箭头从不可达候选 `aPt` 指向投影目标 `bPt`（空心红圆 → 实心红圆），青绿菱形标出可达恒等点 `zPt`。X 标签 `$p_T - p_c$ (m)`，Y 标签 `$v_T - v_c$ (m/s)`，无框图例置于右上空白处（`$\partial\mathcal{Y}_T(X_0)$`、`$\bar{y}_T$`、`$y_T^\star$`、`Interior identity`）。
  - **`(b)` 认证安全输入区间与滤波介入（S2, V3）**：浅青绿阴影表示 `[Q.uSafeLower, Q.uSafeUpper]/1e3`，红虚线空心圆 `Q.uCmd/1e3`，蓝实线实心方 `Q.uApplied/1e3`。X 标签 `Time (s)`，Y 标签 `Torque (kN$\cdot$m)`，`xlim = [0.08, 0.62]`，`ylim = [-4.0, 4.2]`，无框图例置于左下空白处（`Safe set`、`$u_3^{\mathrm{cmd}}$`、`$u_3^{\mathrm{A}}$`）。
  - **`(c)` 最小车间距保障**：绘制 3 条最小车距曲线 `TPF hard brake`（蓝实线）、`TPLF hard brake`（红虚线）、`TPF degraded + auto-CTH`（青绿点划线），加 `d_min = 5 m` 深灰/红水平虚线及轻标注 `$d_{\min}=5\,\mathrm{m}$`。X 标签 `Time (s)`，Y 标签 `Min. spacing (m)`，`xlim = [0, 18]`，`ylim = [3.5, 21.5]`，`YTick = [5, 10, 15, 20]`；无框图例置于中下空白处（`y ∈ [7, 13]`），**严禁再放 `c=0, h_fb=0` 碰撞 inset**（移入 Table III）。

### Fig. 4：`Fig4_ClosedLoopGradientVerification`（`1×2` 横排，`17.6 × 6.2 cm`，**完全零 inset**）
- **数据源**：`fullfile(auxDir, 'GradientAudit_6Mod_Branches.mat')`（字段 `A.fd` 与 `A.refinement`）。
- **两面板内容（删去 6 模块柱图与分支堆叠柱图，移入 Table III）**：
  - **`(a)` 闭环梯度幅值一致性（`\epsilon = 10^{-4}`，8 条边，双对数零 inset）**：
    - 取 `mid = abs(T.Eps - 1e-4) < 1e-12`，程序先执行硬断言 `assert(numel(find(mid)) == 8 && all(sign(T.StrictKKT(mid)) == sign(T.ClosedLoopFD(mid))))` 验证 8/8 符号完全一致。
    - `XScale = 'log'`，`YScale = 'log'`，范围 `[3e-3, 10]`，`XTick = YTick = [1e-2, 1e-1, 1e0, 1e1]`；浅灰虚线绘制 `y = x` 对角线。
    - 分别绘制 `q > 0`（S2 安全激活 4 边，蓝实心圆 `Size=32`）与 `q < 0`（S1 投影激活 4 边，红空心圆 `Size=36, LineWidth=1.15`）。
    - X 标签 `$|q_{\mathrm{KKT}}|$`，Y 标签 `$|q_{\mathrm{FD}}|$ ($\epsilon=10^{-4}$)`；左上角无框图例：`S2 ($q>0$)`、`S1 ($q<0$)`、`$y=x$`。
  - **`(b)` 多步长相对误差汇总（`\epsilon \in \{10^{-3}, 10^{-4}, 10^{-5}\}`）**：
    - 仅取有效分支一致样本 `validMask = T.FDScheme ~= "both_sides_branch_switched"`（断言共 23/24 有效，排除 `\epsilon = 10^{-3}` 处 1 个分支切换样本）。
    - 对 3 个步长分别计算 `minErr`, `medErr`, `maxErr`：
      - 浅蓝灰阴影带填充 `[minErr, maxErr]`（`FaceAlpha = 0.22`）；
      - 极淡小灰点绘出各步长下的单边分布（`Size=12`, `[0.65 0.65 0.65]`，不入图例）；
      - 红虚线方块绘制 `Max rel. error`，蓝实线圆点绘制 `Median rel. error`；
      - `10^{-2}`（`1%`）水平细虚线标注 `1%` 门槛；
      - 用深灰菱形可选标出单边细化点 `F.Eps(sRef) = 7.8125e-5, F.RelativeError(sRef) = 6.30e-5`（或仅在 Table III / 图注中给出，保持曲线极简——推荐直接标 1 个小黑菱形 `Refined S1` 并在无框图例中说明）。
    - `XScale = 'log'`，`YScale = 'log'`，`XDir = 'reverse'`，`XLim = [6e-6, 1.8e-3]`，`YLim = [1e-7, 3e-2]`，`XTick = [1e-5, 1e-4, 1e-3]`，`YTick = [1e-7, 1e-5, 1e-3, 1e-1]`；X 标签 `Perturbation step $\epsilon$`，Y 标签 `Relative error $E_q$`。

### Fig. 5：`Fig5_CoreMechanismAblation`（`1×2` 横排，`17.6 × 5.6 cm`）
- **数据源**：`formalAbl` 下 8 份核心消融 MAT（`{TPF, TPLF}_{DualChannel_Fixed, RunningOnly_Update, DualChannel_NoTermGrad, DualChannel_Update}.mat`），用 `SummarizeCLGAExperimentMetrics(fp, label, NaN)` 读取精确指标。
- **两面板内容（横轴统一简洁代号 `M0, M1, M2, M3`，严禁旋转长标签）**：
  - **`(a)` 统一闭环任务损失**：`CommonTaskLoss_Fix20 * 1e3`，Y 标签 `$J_{\mathrm{fix20}}$ ($\times 10^{-3}$)`，`ylim = [0, 1.85]`，`YTick = [0, 0.5, 1.0, 1.5]`；柱顶保留 3 位小数（`0.794, 0.195, ...`），`FontSize = 7.0`、`FontWeight = 'normal'`。
  - **`(b)` 控制输入变化平滑性**：`DeltaU_RMS`，Y 标签 `$\mathrm{RMS}(\Delta u)$ (N$\cdot$m)`，`ylim = [0, 148]`，`YTick = [0, 50, 100, 140]`（或 `[0, 40, 80, 120]` 避开 `119.3` 文本）；柱顶保留 1 位小数（`54.6, 39.3, ...`）。
  - 顶部居中无框 1×2 共享图例：`TPF`（`#1F5A99`）、`TPLF`（`#D96B27`）；无需整列高亮背景色块，保持极简干净。

---

## 3. 三张紧凑三线表规格（`ExportCLGACompactTables.m`）

所有表格由脚本直接从源 MAT/CSV 实时计算生成，同时输出 `.csv`、合并 Markdown (`PAPER_COMPACT_TABLES_1_TO_3.md`) 与标准 IEEE `booktabs` LaTeX (`PAPER_COMPACT_TABLES_1_TO_3.tex`)，并输出配套五图 LaTeX 图注草稿 (`FIGURE_CAPTIONS_IEEE.tex`)：

1. **Table I：15 车基准对比与核心消融汇总（对应 Fig. 5）**
   - 覆盖 TPF 与 TPLF 下全部核心对比与消融变体：`Original DMPC`、`Zhang et al.`、`DPF-ZT`（严禁写 `Legacy DPF`）、`Fallback-Only`、`M0: Fixed`、`M1: Running-only`、`M2: No term. grad.`、`No-dir.-grad.`、`M3: CLGA-ZT-DMPC`。
   - 列：`Topology | Method | Ed_RMS (m) | Ev_RMS (m/s) | DeltaU_RMS (N·m) | J_fix20 (×10^-3) | UpdatedWinCnt | MaxAbsQ`。
   - 注脚明确说明：(i) `M1` 虽在 TPF 下降低 `Ed_RMS` 至 `0.039 m`，但以 `J_fix20` 与 `DeltaU_RMS` 翻倍为代价；(ii) `M2` 因 `MaxAbsQ ~ 10^-7 < tau_q` 产生 `0` 次更新，故闭环指标与 `M0` 重合。

2. **Table II：20 车攻击调度配置与 2×2 正交实验（A/B/C/D，对应 Fig. 1–2）**
   - **Block A（攻击调度配置）**：自动读取 `N20_TPF_SlowDrift_Combined.mat` 的 `attack_configuration`，列出 4 条受攻边（`6←4`, `10←9`, `14←12`, `18←17`）的攻击类型与双脉冲起止时刻（精确复现 `[2.5,5.5]/[11.0,13.5]` 等），完全承接 Fig. 1 删除多色攻击图例后的实验设置信息。
   - **Block B（16 组 2×2 正交矩阵）**：实时汇总 A/B/C/D 在 `TPF/TPLF × {SlowDrift_Combined, Formal_FDI_Mixed}` 下的 `Ed_RMS_Attacked`、`Ed_RMS_Healthy`、`Ev_Local_RMS`、`J_fix20 (×10^-3)`、`RealizedUpdateEdges`，附注说明 C/D 共享同一 DPF 准入且 D 四工况损失全降、B 相对 A 在 Mixed FDI 降损 33%–61%。

3. **Table III：数值验证、安全认证与实时性汇总（承接 Fig. 3–4 剥离项）**
   - **Block A（终端投影与安全认证）**：20 车急刹最大归一化残差（位置 `0.99998`、速度 `0.4960`、力矩平衡 `0.0044`，均 `< 1.0`）、S2 V3 安全滤波认证步数（`6/6`，介入 `2` 步）、退化无时距碰撞反事实（`c=0, h_fb=0` 最小车距 `-45.99 m` 碰撞 vs `auto-CTH` 保持 `19.80 m`）、五步干扰包络零违例（`0/176` 与 `0/3334`）与雷达缓存最大滞留 `5` 步。
   - **Block B（闭环梯度数值审计与分支有效率）**：`S1/S2` 6 模块最大归一化误差（`Dy*, DU*, Du^A, Sx, Sa, Dl`，全项最大值 `9.96×10^-5`）、4 工况分支占比与总有效率（`TPF nom. 100%`、`TPF drift 100%`、`TPLF brake 86.8%`、`TPF brake 74.3%`）、`\epsilon = 7.8125×10^-5` 细化单边误差 `6.30×10^-5`、以及 `\tau_q ∈ {10^-3, 10^-5, 0}` 死区灵敏度摘要（`\tau_q = 10^-5` 消融更新 `0`，`\tau_q = 0` 最大漂移 `1.62×10^-6`）。
   - **Block C（20 车压力工况单车耗时 P95）**：保留原 Table III 的 4 组变体及其 `TimingSource`、`VehStep_P95_ms`、`MinSpacing_m`、`GradEdgeValidRate`、`J_fix20`，明确标注压力工况 P95 超过 `100 ms` 采样周期。

---

## 4. 强制验收门槛（10 条红线，全部通过方可交付）

1. **图件齐备**：`figures/` 下恰好 15 个文件（5 图 × `.pdf` / `.fig` / `.png`），PDF 必须为矢量导出，PNG 为 `300 DPI`。
2. **精确子图数与零多余 inset**：用 `openfig` 逐图统计主数据坐标轴数，必须严格等于 `[4, 4, 3, 2, 2]`（总计 **15 个数据子图**，且 `0` 个 `ZoomInset` 坐标轴）。
3. **原始 MAT 数值零误差**：`openfig` 逐图反查核心曲线/散点/柱高与源 MAT/CSV 对比（Fig. 1 核验 4 面板 `E_d^max/E_v^max` 共 1448 点；Fig. 2 核验 18 窗口映射后 `q_KKT` 与物理时间戳 `1..18 s`、以及 `c_{6,4}` 与 `e_{d,6}`；Fig. 3 核验 73 点可达边界、6 拍安全区间、3 条最小车距；Fig. 4 核验 8 边 `|q_KKT|, |q_FD|` 符号一致与 3 步长 `median/max`；Fig. 5 核验 2×8 根柱高），全部 `MaxAbsDiff < 1e-12`，写入 `Figure5_Compact_DataChecks.csv`。
4. **表格源数据零偏差**：Table I/II/III 所有核心指标与源 MAT/CSV 独立复算对比，写入 `Table_Compact_SourceChecks.csv`，最大绝对差 `< 1e-12`。
5. **极简排版规范自动化审计**：`openfig` 扫描全部 5 份 `.fig`，断言：
   - `ForbiddenTerms == 0`（无 `V2.5`、`Legacy`、`Round10`）
   - `NonTimesAxes == 0`（全部坐标轴 `Times New Roman`）
   - `BoldObjects == 0`（无 `FontWeight == 'bold'`）
   - `BoxedLegends == 0`（全部图例 `Box == 'off'`）
   - `VerticalGridAxes == 0`（全部数据坐标轴 `XGrid == 'off'`）
6. **强制逐图目视检查**：执行 Agent 必须使用图像读取工具逐张检查全部 5 张 `300 DPI .png`，确认**零文字重叠、零刻度碰撞、零图例遮挡曲线、零边界裁剪、LaTeX 公式渲染完整**；若发现任何细微瑕疵，必须修改坐标微调后重渲染并二次目视确认，直至 5 张图全部零瑕疵。
7. **一键入口与复现**：运行 `RunCLGA5FigCompactPipeline('paper_5fig_20261205', 'paper_5fig_compact_20261205')` 与 `PlotFigures('clga_paper_5fig_compact', 'paper_5fig_20261205', 'paper_5fig_compact_20261205')` 均一次无报错通过。
8. **全量 MATLAB 回归**：运行 `tests/clga_v25` 全部回归测试（原 40 项 + 新增 1 项 `testPaper5FigCompactDispatchAndStyleAudit` = **41/41 通过，0 失败**）。
9. **只读归档保护验证**：`git status --short` 仅显示本次新增文件及 `PlotFigures.m` / `TestCLGAV25Round2Regressions.m` 两处预期增量改动；受保护历史目录零变更。
10. **完整交付报告**：在 `results_clga_v25/paper_5fig_compact_20261205/COMPACT_5FIG_DELIVERY_REPORT.md` 输出交付总结，包含新增文件清单、15 子图来源映射表、自动化数值与规范审计表、三表复算结果、41/41 回归结果与一键复现命令。
