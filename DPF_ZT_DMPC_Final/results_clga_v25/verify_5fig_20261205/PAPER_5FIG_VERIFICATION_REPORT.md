# CLGA-ZT-DMPC 五图重构与 2×2 补充实验：独立对抗核验报告

- **核验日期**: 2026-12-05
- **被核验交付目录**: `C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_20261205`
- **独立复核目录**: `C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/verify_5fig_20261205`
  - 独立零信任复核脚本: `VerifyPaper5FigIndependent.m`
  - 独立复核结构化数据: `Independent_5Fig_Audit.mat`
- **总体结论**: **十项硬性验收门槛（Gates 1–10）全部通过（10 / 10 通过）**。所有曲线、柱高、散点、单状态 72 向可达域边界及安全区间均经独立从原始 `.mat`、`RolloutCLGADynamics`、`ReplayCLGAWindow` 与 `openfig(.fig)` 复算验证（图元最大数值差 `<= 6.94e-18`，表格最大数值差 `<= 5.12e-13`）。另附 1 处表格原始标签名细节与 3 处论文图注/版式润色建议。

---

## 一、十项硬门槛逐项验收表

| 门槛编号与核验项 | 结论 | 实际独立读取的绝对路径 | 独立实测值与分母 | 最大绝对差异 (`MaxAbsDiff`) |
| :--- | :---: | :--- | :--- | :--- |
| **Gate 1：只读归档保护与交付完整性** | **通过** | `C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Figures/PlotCLGAV25Paper.m`<br>`C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/RunCLGAV25PaperPipeline.m`<br>`C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_20261205/figures/Fig{1..5}_*.{pdf,fig,png}` | `git status` 确认既有归档目录与 `PlotCLGAV25Paper.m` 零改动；`15/15` 图形文件齐备，5 张 PNG 均为 `2126×1418`（300 DPI），5 份 PDF 均为合法矢量文件（`>= 44,876 B`） | `0` |
| **Gate 2：Phase 0 2×2 正交实验与自动定案** | **通过** | `C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/RunCLGA5FigSupplement.m`<br>`C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_20261205/{ab_fixed_pgo,cd_fixed_dpf}/*.mat` (8 份新 MAT)<br>`C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_20261205/tables/Table2_20Veh_ABCD_2x2_Matrix.csv` | A/C 新增 `8/8` 份 MAT 均满足 `Collision=0, SolverFail=0, FallbackCnt=0`；A 组 `26,640/26,640` 边拍纯报文门控违例 `0`；A/C 共 `53,280/53,280` 边拍 `|c_hist - 0.5| = 0`；`B-A` 损失差 `[+3.55e-5, -3.10e-3, +5.39e-5, -1.98e-3]`，`D-C` 四组全负，严格按规则定案 `C/D` | `5.116e-13`（16 行 × 13 项指标） |
| **Gate 3：拒绝假固定授权参考线（Fig. 1 & 2）** | **通过** | `C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Figures/PlotCLGAZTDMPCPaper.m` (L31–L168)<br>`Fig1_Platoon20_TrackingComparison.fig`<br>`Fig2_ClosedLoopGradientAuthorization.fig`<br>`cd_fixed_dpf/N20_{TPF,TPLF}_SlowDrift_Combined.mat` | `openfig` 提取 Fig. 1 全部 `4/4` 子图正负包络线（各 `181` 点）与 Fig. 2(c)(d) 阶梯授权/V6 误差线，100% 匹配 Phase 0 新跑 C 组闭环 MAT 与 D 组闭环 MAT | Fig. 1: `0`<br>Fig. 2(c)(d): `0`（2b `asinh` 逆变换反查 `6.939e-18`） |
| **Gate 4：真实更新计数与零伪造冻结（Fig. 2b & 5d）** | **通过** | `C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Figures/CLGA5FigWindowStats.m`<br>`N20_TPF_SlowDrift_Combined.mat` (`window_records{6}`)<br>15 车 8 份核心消融原始 MAT + `Fig2.fig` + `Fig5.fig` | 严格按 `|cAfter - cBefore| > 1e-12` 计数：边 `6←4` 实测 `6` 更新 + `12` 死区 + `0` 冻结（`.fig` 散点 `[6, 12]`，零伪造冻结）；15 车更新窗数 `TPF=[0,0,0,60]`、`TPLF=[0,0,0,19]`，`τ_q=1e-5` 消融 `0` 次、`τ_q=0` 最大漂移 `1.62e-6` | `0` |
| **Gate 5：单状态 72 向二维可达域严密性（Fig. 3a）** | **通过** | `C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Figures/BuildCLGA5FigAuxData.m` (L37–L121)<br>`aux_data/ReachableSet_SingleState.mat`<br>`N20_TPF_Occlusion_Brake_Disturb.mat` (`V14, step 141`)<br>`Fig3_TerminalFeasibility_And_Safety.fig` | `R.X0` 与闭环 `step-1` 状态差 `0`；独立用同一 `X0` 回代 `72/72` 条边界控制序列：最大均衡残差 `7.390e-13`（`<=1e-4`），最大盒越界 `0`（`<=1e-8`）；可达内点 `projectionActive=0`，不可达投影点与 `.fig` 73 点边界多边形完全一致 | `0`（回代最大均衡残差 `7.390e-13`） |
| **Gate 6：三项无量纲残差与精确安全区间（Fig. 3b–d）** | **通过** | `aux_data/SafetyInterval_S2.mat`<br>`round3_20261130/s1_s2_branch_diag/S2_TPF.mat`<br>`N20_TPF_R10_H0_FINAL.mat`<br>`Fig3_TerminalFeasibility_And_Safety.fig` | Fig. 3(b) 位置/速度/转矩 3 条归一化残差峰值 `0.999978 / 0.495979 / 0.004384`（全 `< 1`）；独立重放 `S2_TPF` 验证 `6/6` 拍认证区间 `[uSafeLower, uSafeUpper]` 与 `2` 次干预；Fig. 3(d) 主图最小间距 `14.1502 / 18.8999 / 19.8029 m`、独立插图碰撞峰值 `-45.9888 m` | `0` |
| **Gate 7：梯度验证完整性与 6 模块归一化（Fig. 4）** | **通过** | `aux_data/GradientAudit_6Mod_Branches.mat`<br>`round3_20261130/s1_s2_branch_diag/S{1,2}_TPF.mat`<br>`Fig4_ClosedLoopGradientVerification.fig` | `(a)` 标题精确一致，`8/8` 条边，顶部状态带显式标红 `'x'` 无效点，含 `7.8125e-5` 细化黑点（`0.0063%`）；`(b)` 正方形等范围 `[-0.25, 3.95]` 含 `8/8` 正负对 + `[-0.045, 0.005]` 插图 `4` 点；`(c)` 独立重放复算 `6×2=12` 个无量纲模块相对误差；`(d)` `4×6660` 边拍互斥分支百分比和严格 `= 100%` | `0` |
| **Gate 8：出版排版、字体与术语净空** | **通过** | 全部 5 份 `.png`（多模态逐张目检）与 5 份 `.fig`（全对象属性扫描）<br>`tables/PAPER_TABLES_1_TO_4.md` & `.tex` | 全部 5 份 `.fig` 坐标轴 `100%` 为 `Times New Roman`（`nonTimesAxes=0`），可见文本命中 `V2.5 / Legacy / Round10` 为 **`0` 处**；`16/16` 柱顶数字在框内，LaTeX 渲染无报错。（注：`Table I` 的原始 `Label` 列仍有 2 行 `TPF_Legacy_DPF` / `TPLF_Legacy_DPF` 文件名，见下节建议） | 图内禁用词 `0`；表 I 原始文件名含 `Legacy` `2` 行 |
| **Gate 9：计时表诚实披露（Table III）** | **通过** | `tables/Table3_Stress_Timing_Comparison.csv`<br>`PAPER_5FIG_DELIVERY_REPORT.md` (L81–L89) | 完整保留 `TimingSource`（`archived_reference` vs `new_parallel_run`）与 `ExceedsSamplePeriod=true`（`502.84–2583.72 ms > 100 ms`），未做跨环境加速比虚报 | `0` |
| **Gate 10：全量回归测试（40 / 40）** | **通过** | `tests/clga_v25/TestCLGAV25Round2Regressions.m` (L1881–L1890)<br>`results_clga_v25/paper_5fig_20261205/RegressionTests_5Fig.csv` | 交付回归表 `40/40` 全部通过（`0` 失败，`423.67 s`），且现场独立运行新增第 40 项 `testPaper5FigPlotDispatchAndRealizedUpdateCount` 实测通过（`1/1`） | `0` |

---

## 二、论文定稿前的 4 条细微润色提示（不影响验收通过，供写正文与图注时注意）

1. **Table I 方法显示名微调**：
   - `tables/PAPER_TABLES_1_TO_4.md`（第 13、22 行）与 `PAPER_TABLES_1_TO_4.tex` 的 `Label` 列直接导出了原始 MAT 标签 `TPF_Legacy_DPF` / `TPLF_Legacy_DPF`（5 张图片中已彻底清零）。将表格贴入论文正文时，建议把方法名展示为 `DPF-ZT-DMPC`（以及 `CLGA-ZT-DMPC` 替代 `DualChannel_Update`）。
2. **Fig. 1(d) 纵轴量程与背景色块图注说明**：
   - `Fig. 1` 将 TPF 与 TPLF 设为相同纵轴（速度误差同为 `[-3.96, +3.96] m/s`），直观凸显了 TPLF 对速度误差的数量级抑制，但使 `Fig. 1(d)` 中 TPLF 的 `Fixed` 橙色虚线（峰值 `0.563 m/s`）几乎重合并藏在粗蓝线下方；同时图内 3 种浅色背景带（蓝=慢漂移、黄=丢包、红=混合 FDI）未放入顶部图例，建议在论文图注中写明三种底色含义。
3. **Fig. 4 底部图例归属说明**：
   - `Fig. 4` 底部的 8 条边图例（`S1 TPF [3 2]` 等）对应左上子图 `(a)`，因挂在 `tiledlayout` 的 `'south'` 槽位而位于 `(c)/(d)` 下方，建议在论文图注中注明 *Bottom legend corresponds to panel (a)*。
4. **Fig. 5(a)/(d) 图注补充说明**：
   - `Fig. 5` 顶部 `TPF (left) / TPLF (right)` 图例框显示的是首组橙色（深色代表左柱 TPF，半透明浅色代表右柱 TPLF，而四组方法本身按橙/绿/紫/蓝区分）；另 `Fig. 5(d)` 中 `Fixed` 组柱高 `0.0635` 上方标 `0`，是因为 `Fixed` 显式禁用了更新（`enableUpdate=false`），而 `Running-only` 和 `No-terminal-gradient` 标 `0` 是因为缺失终端通道/终端敏感度导致梯度幅值坍缩至 `~10^{-7}`——在正文讨论中点明这一区别会使论证更加无懈可击。
