# CLGA-ZT-DMPC 极简五图与三表独立核验报告

> 核验日期：2026-12-05  
> 被核验交付目录：`DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/`  
> 对照执行规范：`DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_plan_20261205/AGENT_EXECUTION_SPEC_COMPACT_5FIG.md`  
> 总体结论：**10/10 条硬性验收红线全部通过（PASS）**；另记录 3 处可选的投稿终稿微润建议（不阻塞交付）。

---

## 1. 独立零信任 `openfig` 图元与格式复核（不依赖被测脚本内置校验）

直接用独立 MATLAB 脚本 `openfig` 逐份打开 5 份 `.fig`，并与原始 MAT/CSV、PNG 像素分辨率、PDF 矢量结构交叉比对：

| 图号 | 文件基名 | 子图数（期望） | `MaxAbsDiff`（原始 MAT） | 禁用词 | 非 Times 轴 | 加粗对象 | 有框图例 | 竖网格轴 | PNG 像素（300 DPI） | 矢量 PDF | 结论 |
|---:|---|:---:|---:|---:|---:|---:|---:|---:|:---:|:---:|:---:|
| Fig. 1 | `Fig1_Platoon20_TrackingComparison` | 4 (4) | `0` | 0 | 0 | 0 | 0 | 0 | `2079×1134` (`17.6×9.6 cm`) | 是 | PASS |
| Fig. 2 | `Fig2_ClosedLoopGradientAuthorization` | 4 (4) | `0` | 0 | 0 | 0 | 0 | 0 | `1890×1441` (`16.0×12.2 cm`) | 是 | PASS |
| Fig. 3 | `Fig3_TerminalFeasibility_And_Safety` | 3 (3) | `0` | 0 | 0 | 0 | 0 | 0 | `2079×638` (`17.6×5.4 cm`) | 是 | PASS |
| Fig. 4 | `Fig4_ClosedLoopGradientVerification` | 2 (2) | `0` | 0 | 0 | 0 | 0 | 0 | `2079×733` (`17.6×6.2 cm`) | 是 | PASS |
| Fig. 5 | `Fig5_CoreMechanismAblation` | 2 (2) | `0` | 0 | 0 | 0 | 0 | 0 | `2079×662` (`17.6×5.6 cm`) | 是 | PASS |

- 全部 5 图合计严格 **15 个数据子图、0 个 inset**；
- `tables/` 下全部 6 份表格与图注文件扫描禁用术语（`V2.5 / Legacy / Round10`）计数为 **0**；
- Fig. 1 攻击阴影按归档有效掩码保留 `6.0–6.5 s` 空档，实际绘制 `[2.5, 6.0)`、`[6.5, 10.5)`、`[11.0, 16.0)` 三段，与 `attack_configuration` 完全一致，属忠实于源数据的正确修正。

---

## 2. 十条验收红线逐条核查结论

| # | 验收项 | 独立核验结果 | 状态 |
|---:|---|---|:---:|
| 1 | 15 个图件（矢量 PDF / FIG / 300 DPI PNG） | 15/15 齐备，PDF 均含矢量字体且无光栅位图，PNG 尺寸与设定厘米幅面分毫不差 | PASS |
| 2 | 精确子图数 `[4,4,3,2,2]` 与 0 inset | 独立 `openfig` 实测 `[4,4,3,2,2]`，共 15，0 inset | PASS |
| 3 | 原始 MAT 数值零误差（`< 1e-12`） | 独立复核 5 图核心包络/梯度时间戳/可达边界/安全区间/8 边符号与中位最大误差/16 柱高，全部 `MaxAbsDiff = 0` | PASS |
| 4 | 三表源数据复算与 CSV 回读 | `Table_Compact_SourceChecks.csv` 核验 1,457 项，最大绝对差 `4.97×10^-13 < 1e-12`；抽核三表关键数值与既有归档一致 | PASS |
| 5 | 极简排版规范自动审计 | 独立扫描 5 图与 6 份表格/图注：`Forb=0, NonTimes=0, Bold=0, BoxLeg=0, VGrid=0` | PASS |
| 6 | 全部 5 张 PNG 逐张目视审查 | 整体极简清爽，无文字重叠、无图例遮挡、无 LaTeX 报错，达到顶刊主图水准 | PASS |
| 7 | `PlotFigures` 分发入口 | `git diff PlotFigures.m` 仅增加 5 行 `clga_paper_5fig_compact` 分发，旧入口未动 | PASS |
| 8 | MATLAB 回归验证 | 现场实跑 `testPaper5FigPlotDispatchAndRealizedUpdateCount` 与 `testPaper5FigCompactDispatchAndStyleAudit` **2/2 通过**；核对 `RegressionTests_Compact.csv` 全套 **41/41 通过**（0 失败） | PASS |
| 9 | 只读归档保护与 Git 隔离 | `git status --short` 仅改 `PlotFigures.m` 与 `TestCLGAV25Round2Regressions.m`；全部受保护历史目录时间戳未变动 | PASS |
| 10 | 交付报告与复现命令 | `COMPACT_5FIG_DELIVERY_REPORT.md` 完整齐备，15 子图源字段映射、校验表、回归表与一键复现命令一致 | PASS |

---

## 3. 终稿微润实施与二次复验（已完成）

上述 3 项润色建议已全部直接落入源码（`ExportCLGACompactTables.m`、`PlotCLGAZTDMPCPaperCompact.m`）并重新生成与复验：

1. **Table I 外部基线 `Upd. windows` 语义修正**：`window_values` / `count_update_windows` 对不含 `clga_results` 的 3 组外部对比方法（`Original DMPC`、`Zhang et al.`、`DPF-ZT`）返回 `NaN`，在 Markdown 与 LaTeX 中自动输出 `--`；`Fallback-Only` 与 `M0–M2` 仍保持 `0`。重新复算 155 项表格校验，最大绝对差 `4.974×10^-13 < 1e-12`。
2. **LaTeX 图注完善**：`FIGURE_CAPTIONS_IEEE.tex` 中 Fig. 4 图注已转为标准科学计数 `$7.8125\times 10^{-5}$` 与 `$6.304\times 10^{-5}$`；Fig. 5 图注末尾已补充 `Without terminal sensitivity, M2 gradients stay below $\tau_q$ (zero updates, Table~I), so M2 coincides with M0.`。
3. **Fig. 1 与 Fig. 2(b) 边距精修与二次目检**：
   - Fig. 1 上下两排子图高度统一为 `0.302`、行间留白扩大至 `0.112`，`(a)(b)` 居中落于行间白带；
   - Fig. 2 四面板共享横轴微扩至对称 `[-0.25, 18.25]`、`(b)` 纵轴顶留白增至 `+0.90`，`t = 18 s` 末点与 `t = 6 s` 主峰均完整落入框内。
   - 重新运行 `PlotFigures('clga_paper_5fig_compact', ...)` 与 `testPaper5FigPlotDispatchAndRealizedUpdateCount`、`testPaper5FigCompactDispatchAndStyleAudit`：**5/5 图 `MaxAbsDiff = 0`，0 违规，回归 2/2 全部通过**。
