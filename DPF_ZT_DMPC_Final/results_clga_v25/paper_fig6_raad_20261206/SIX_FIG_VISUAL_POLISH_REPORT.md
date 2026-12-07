# 六张论文图精修与核验报告

## 1. 图元与版式验收

六张图各输出矢量 PDF、MATLAB FIG 和 300 DPI PNG。逐张目检了最终 PNG 的文字、图例、坐标轴和曲线范围。Fig. 5 双行标签与柱顶数字分隔清楚，Fig. 6(c) 的 12 个柱顶数字分层错开。子图语义文字均保存在相应的 CompactPanelLetter 对象。

| 图 | 画幅 cm | 子图 | 已核验点数 | Insets | MaxAbsDiff | 样式违规 | 结论 | 文件 |
| --- | --- | ---: | ---: | ---: | ---: | ---: | --- | --- |
| Fig. 1 | 17.6 × 9.8 | 4 | 2220 | 0 | 0 | 0 | 通过 | [PDF](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/figures/Fig1_Platoon20_TrackingComparison.pdf) / [FIG](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/figures/Fig1_Platoon20_TrackingComparison.fig) / [PNG](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/figures/Fig1_Platoon20_TrackingComparison.png) |
| Fig. 2 | 16.0 × 12.6 | 4 | 1523 | 0 | 0 | 0 | 通过 | [PDF](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/figures/Fig2_ClosedLoopGradientAuthorization.pdf) / [FIG](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/figures/Fig2_ClosedLoopGradientAuthorization.fig) / [PNG](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/figures/Fig2_ClosedLoopGradientAuthorization.png) |
| Fig. 3 | 17.6 × 5.8 | 3 | 730 | 0 | 0 | 0 | 通过 | [PDF](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/figures/Fig3_TerminalFeasibility_And_Safety.pdf) / [FIG](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/figures/Fig3_TerminalFeasibility_And_Safety.fig) / [PNG](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/figures/Fig3_TerminalFeasibility_And_Safety.png) |
| Fig. 4 | 17.6 × 6.4 | 2 | 47 | 0 | 0 | 0 | 通过 | [PDF](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/figures/Fig4_ClosedLoopGradientVerification.pdf) / [FIG](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/figures/Fig4_ClosedLoopGradientVerification.fig) / [PNG](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/figures/Fig4_ClosedLoopGradientVerification.png) |
| Fig. 5 | 17.6 × 6.0 | 2 | 16 | 0 | 0 | 0 | 通过 | [PDF](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/figures/Fig5_CoreMechanismAblation.pdf) / [FIG](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/figures/Fig5_CoreMechanismAblation.fig) / [PNG](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/figures/Fig5_CoreMechanismAblation.png) |
| Fig. 6 | 17.6 × 6.2 | 3 | 1299 | 0 | 0 | 0 | 通过 | [PDF](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_fig6_raad_20261206/figures/Fig6_RAAD2026_MechanismComparison.pdf) / [FIG](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_fig6_raad_20261206/figures/Fig6_RAAD2026_MechanismComparison.fig) / [PNG](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_fig6_raad_20261206/figures/Fig6_RAAD2026_MechanismComparison.png) |

各图的 ForbiddenTerms、NonTimesAxes、BoldObjects、BoxedLegends、VerticalGridAxes 和 OtherStyleFailures 均为 0。Fig. 1 的 2,220 点及原有曲线、纵轴和图例口径保持一致。Fig. 2 新增的六条导引线计入点数。

[Fig. 1–5 回读 CSV](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/Figure5_Compact_DataChecks.csv) · [Fig. 6 回读 CSV](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_fig6_raad_20261206/tables/Figure6_RAAD2026_DataChecks.csv)

## 2. 重点改动与数值来源

- Fig. 1 与 Fig. 4 补充语义副标题。Fig. 3 为可达、不可达、投影和安全输入补充图例说明。Fig. 5 保留 M0–M3 并补充对应方法名称。
- Fig. 2 的导引线位于 6.0 s 和 14.0 s 的梯度窗口结算时刻，归档授权阶跃发生在随后的 6.1 s 和 14.1 s。以第二次慢漂移开始后的 V6 最大绝对车距误差为口径，CLGA-ZT-DMPC 和固定授权在 13.9 s 分别为 0.263289378 m 和 0.365853705 m，降幅为 28.034245772%，图内标为 28%。
- Fig. 6 改为链路权重、零延迟混合 FDI 跟踪和跨四工况任务损失三联图。Early PL 中，适配版 RAAD 的任务损失从 Original DMPC 的 3.437 降至 1.509（以 10⁻³ 为单位），图中标为 −56.1%。五边零延迟 FDI 下，CLGA-ZT-DMPC、适配版 RAAD 和 Original DMPC 的车距误差峰值分别为 0.653 m、3.234 m 和 2.582 m。图注由流水线从冻结表重建，适配版标签和四工况口径保持一致。原有 Early PL 累计任务损失与终点数值校验仍在单测中执行。

[Fig. 6 现有数值表](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_fig6_raad_20261206/tables/Table_Fig6_RAAD2026_Summary.csv) · [更新后的 Fig. 6 LaTeX 图注](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/paper_fig6_raad_20261206/tables/FIGURE6_CAPTION_IEEE.tex)

## 3. 测试与双栏编译

| 核验项 | 实测结果 |
| --- | --- |
| CLGA 全量回归 `runtests('tests/clga_v25')` | 42/42 通过，0 失败，0 未完成。用例耗时合计 546.615 s。指定的 Round2Regressions 文件含其中 28 个用例。 |
| RAADCommonPlatformFig6 | 4/4 通过。只更新了子图数预期，保留原公平性、权重和数值断言。 |
| RAADDMPCReproduction | 7/7 通过。两套 RAAD 测试用例耗时合计 29.799 s。 |
| Fig. 1–5 图注与 Table I–III，IEEEtran | 编译两次，产出 6 页。两次均为 0 错误、0 Overfull hbox、0 浮动体过高。 |
| Fig. 6 现有 IEEEtran 验证文档 | 编译两次，产出 2 页。两次均为 0 错误、0 Overfull hbox、0 浮动体过高。 |

## 4. 保护范围与复现入口

- 前后核对了 545 个保护文件的路径、字节大小及 UTC 修改时间，其中 483 个 MAT、10 个 Table*.csv。新增、减少或变动均为 0。Git 核查确认仿真、算法、攻击、适配仿真器和三表导出代码的变更数为 0。本轮未重跑论文实验。全量回归中的短工况按测试原有逻辑使用临时夹具。
- 现有 Fig. 6 流水线会写入汇总 CSV。验收时将九个正式缓存复制进隔离的临时运行编号，执行原流水线并核对 MAT 哈希和重新汇总的 12 行数值。只回填正式目录的三种图件、图元审计和 LaTeX 图注。正式数据与汇总 CSV 保持原样，隔离目录核验结束后已清理。
- MATLAB 使用 R2025a 与 `D:\matlabware\bin\matlab.exe -singleCompThread -batch`。在工程根目录调用下列绘图入口可从正式归档重出图件。

```matlab
SetupPaths();
PlotFigures("clga_paper_5fig_compact",'paper_5fig_20261205','paper_5fig_compact_20261205',false);
PlotCLGAFig6RAADComparison('paper_fig6_raad_20261206',false);
```

[Fig. 1–5 绘图源码](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Figures/PlotCLGAZTDMPCPaperCompact.m) · [Fig. 6 绘图源码](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Figures/PlotCLGAFig6RAADComparison.m) · [Fig. 6 图注生成源码](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Comparison/RAAD_2026/RunFig6RAADComparisonPipeline.m) · [Fig. 6 单测源码](C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/tests/raad_2026/TestRAADCommonPlatformFig6.m)
