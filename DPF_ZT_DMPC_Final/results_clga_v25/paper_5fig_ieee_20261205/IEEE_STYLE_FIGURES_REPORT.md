# CLGA-ZT-DMPC 顶刊风格五图重绘交付报告

> 生成日期：2026-12-05  
> 参考顶刊样文：IEEE T-ASE 2025、IEEE/CAA JAS 2025、IEEE T-ITS 2024、IEEE T-ASE 2026（4 篇参考论文）  
> 绘图入口：`PlotFigures('clga_paper_5fig_ieee', 'paper_5fig_20261205', 'paper_5fig_ieee_20261205')`  
> 核心源码：`DPF_ZT_DMPC_Final/Figures/PlotCLGAZTDMPCPaperIEEE.m`  
> 输出目录：`DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_ieee_20261205/`

## 1. 学习并落地的 IEEE/CAA 顶刊绘图规范

1. **去图内冗余总标题 + 下置子图标题**：遵循 IEEE 双栏通栏图排版规范，不在画布内部重复放置总标题（留交 LaTeX `\caption{}`）；全部子图编号 `(a)...(d)` 以 `Times New Roman` 居中置于各子图横轴标签正下方。
2. **标准期刊坐标框与字体**：全图四面闭合黑色坐标框（`LineWidth = 0.80`）、内向刻度线（`TickDir = 'in'`）、浅灰虚线网格、全 `Times New Roman` 英文与 LaTeX 数学符号（零非 Times 坐标轴、零内部开发术语）。
3. **黑框白底图例系统**：共享曲线采用顶部黑框横幅图例（Fig. 1 按“主包络+攻击区间 / 各受攻与健康车”分行 2×5 排版；Fig. 5 为 TPF/TPLF/CLGA 统一 1×3 图例）；独立子图全部采用白底黑框内嵌图例，置于各子图空白象限，消除悬空外置图例。
4. **标志性局部放大框（虚线 ROI + 指示箭头 + 黑框内嵌子轴）**：
   - **Fig. 2(b)**：保持线性梯度轴，对 `m = 1..13` 死区与过阈值点加红虚线 ROI、指向箭头与中央空白走廊放大框，同时完整露出 `m = 6`（0.0414）与 `m = 14`（0.0277）主峰。
   - **Fig. 2(d)**：对第二次慢漂移抑制段（`t ∈ [12.4, 15.5]`）加虚线 ROI、指向箭头与内嵌放大框。
   - **Fig. 3(d)**：在右下空白象限保留 `c = 0, h_fb = 0` 碰撞基线内嵌对照框（min `-45.99 m`），与左下角图例保持充足留白。
   - **Fig. 4(b)**：在右下空白象限以虚线 ROI + 指向箭头放大近零负梯度簇，完整避让主对角线全部 8 个散点。
5. **修复原五图全部 4 处视觉缺陷**：
   - Fig. 1 为 TPF/TPLF 各自配置独立洁净纵轴范围（解决原图 1(d) 压缩问题），并将三类攻击阴影色块纳入顶部黑框图例。
   - Fig. 2(a)(c) 参照 JAS 风格在阴影带顶部标注真实攻击持续时长（`3.0 s`、`2.5 s`）。
   - Fig. 4(a) 将 8 条边图例收束回子图 `(a)` 底部空白框内（不悬空也不探出纵轴）。
   - Fig. 5 全四 panel 统一为 TPF 深蓝（`#1B4F9C`）与 TPLF 朱橙（`#D95F02`）黑描边柱图，叠加 `CLGA-ZT-DMPC` 淡蓝高亮背景与 `0* (*off)` 显式标注。

## 2. 交付文件清单

全部 5 张图均同步导出矢量 `.pdf`、可编辑 `.fig` 及 `300 DPI` `.png`（共 15 个图形文件，位于 `figures/` 子目录）：

| 图号 | 文件基名 | 数据源（严格只读复用） |
|---|---|---|
| Fig. 1 | `Fig1_Platoon20_TrackingComparison` | `paper_5fig_20261205/aux_data/ab_cd_decision.mat`（C/D 20 车闭环 MAT） |
| Fig. 2 | `Fig2_ClosedLoopGradientAuthorization` | TPF SlowDrift C/D 闭环 MAT + `N20_TPF_SlowDrift_NoDirGrad.mat` |
| Fig. 3 | `Fig3_TerminalFeasibility_And_Safety` | `ReachableSet_SingleState.mat`、`SafetyInterval_S2.mat`、20 车急刹/退化与碰撞对照 MAT |
| Fig. 4 | `Fig4_ClosedLoopGradientVerification` | `GradientAudit_6Mod_Branches.mat`（8 边多步长 FD、6 模块误差、4 工况分支占比） |
| Fig. 5 | `Fig5_CoreMechanismAblation` | `paper_unified_20261202_ablation15` 核心消融 MAT + `TauQ_Sensitivity_Comparison.csv` |

## 3. `openfig` 数值保真度与规范反查结果

反查表已导出至 `Figure5_IEEE_DataChecks.csv`：

| Figure | Name | CheckedPoints | MaxAbsDiff | ForbiddenTerms | NonTimesAxes | Passed |
|---:|---|---:|---:|---:|---:|:---:|
| 1 | `Fig1_Platoon20_TrackingComparison` | 1448 | `0` | 0 | 0 | `true` |
| 2 | `Fig2_ClosedLoopGradientAuthorization` | 18 | `0` | 0 | 0 | `true` |
| 3 | `Fig3_TerminalFeasibility_And_Safety` | 73 | `0` | 0 | 0 | `true` |
| 4 | `Fig4_ClosedLoopGradientVerification` | 32 | `0` | 0 | 0 | `true` |
| 5 | `Fig5_CoreMechanismAblation` | 8 | `0` | 0 | 0 | `true` |

## 4. 一键复现与旧归档隔离

```matlab
cd('C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final');
SetupPaths();
out = PlotFigures('clga_paper_5fig_ieee', 'paper_5fig_20261205', 'paper_5fig_ieee_20261205');
disp(out.checks);
```

- 既有归档（`paper_5fig_20261205`、`paper_unified_20261202*`）及原绘图源码（`PlotCLGAZTDMPCPaper.m`、`PlotCLGAV25Paper.m`）均保持 100% 未修改。
