# CLGA-ZT-DMPC 极简五图与三表交付报告

## 1. 源码与交付物

- `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Attack\ApplyOriginalAttack.m`
- `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Simulation\SimulateTPF.m`
- `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Simulation\SimulateTPLFOriginal.m`
- `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Simulation\RunCLGA20VehOriginalDMPC.m`
- `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Figures\PlotCLGAZTDMPCPaperCompact.m`
- `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Figures\ExportCLGACompactTables.m`
- `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\RunCLGA5FigCompactPipeline.m`
- `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Figures\PlotFigures.m`
- `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\tests\clga_v25\TestCLGAV25Round2Regressions.m`

图件位于 `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_compact_20261205\figures`（5 张图各有矢量 PDF、可编辑 FIG 和 300 DPI PNG）。三表及 LaTeX 图注位于 `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_compact_20261205\tables`。

本轮仅补跑 TPF 和 TPLF 两组 Original DMPC。其余 16 组因子对照、15 车消融和 20 车压力工况均使用原始归档。

### 20 车 Original DMPC 数据审计

同口径参数源 `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\PlatoonParameter_20veh_T18_Constructed.mat`。逐拍核验 `attack_effective_type_history`、`attack_edge_history`、脉冲编号和注入倍率。

| 拓扑 | 车辆 × 样本 | 参数最大差 | 初态/头车/日程 | NaN/Inf | 慢漂移头部最大差 | 丢包异常/样本 | 混合偏置最大差 | 最小车距 (m) | 非正退出 | 碰撞 |
| --- | --- | ---: | --- | --- | ---: | --- | ---: | ---: | ---: | ---: |
| TPF | 20 × 181 | 0 | 一致 | 0/0 | 1.39e-14 | 0/25 | 0 | 16.255504 | 59 | 0 |
| TPLF | 20 × 181 | 0 | 一致 | 0/0 | 1.39e-14 | 0/25 | 0 | 17.516053 | 27 | 0 |

审计明细 `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_compact_20261205\original_dmpc_n20\OriginalDMPC_N20_Audit.csv`。注入对比 `received_message_head_hist` 与 `sender_prediction_head_hist`。丢包区间核对 `packet_received_history` 和 `held_packet_used_history`。有限性检查覆盖轨迹、实际控制、领航参考、误差、控制拍的 `Cost` 和 `Exitflg`。通信数组在未通信位置保留占位值。

## 2. 15 个子图的精确数据映射

| 子图 | 源文件 | 变量或字段 |
| --- | --- | --- |
| 1a | `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_compact_20261205\original_dmpc_n20\N20_TPF_SlowDrift_OriginalDMPC.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\cd_fixed_dpf\N20_TPF_SlowDrift_Combined.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_Combined.mat` | `time, Position/Postion, x0, d; shading from D.attack_effective_type_history` |
| 1b | `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_compact_20261205\original_dmpc_n20\N20_TPF_SlowDrift_OriginalDMPC.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\cd_fixed_dpf\N20_TPF_SlowDrift_Combined.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_Combined.mat` | `time, Velocity, v0; shading from D.attack_effective_type_history` |
| 1c | `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_compact_20261205\original_dmpc_n20\N20_TPLF_SlowDrift_OriginalDMPC.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\cd_fixed_dpf\N20_TPLF_SlowDrift_Combined.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPLF_SlowDrift_Combined.mat` | `time, Position/Postion, x0, d; shading from D.attack_effective_type_history` |
| 1d | `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_compact_20261205\original_dmpc_n20\N20_TPLF_SlowDrift_OriginalDMPC.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\cd_fixed_dpf\N20_TPLF_SlowDrift_Combined.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPLF_SlowDrift_Combined.mat` | `time, Velocity, v0; shading from D.attack_effective_type_history` |
| 2a | `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_Combined.mat` | `attack_configuration, attack_data_scale_history, attack_pulse_index_history, slowDriftRate` |
| 2b | `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_Combined.mat` | `window_records{6}: exogTape(end).time, q_KKT, edgeGradValid, cBefore, cAfter, frozenReason; tauQ` |
| 2c | `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\cd_fixed_dpf\N20_TPF_SlowDrift_Combined.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_Combined.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_NoDirGrad.mat` | `time, clga_results.c_hist(:,6,4)` |
| 2d | `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\cd_fixed_dpf\N20_TPF_SlowDrift_Combined.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_Combined.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_NoDirGrad.mat` | `time, Position/Postion(:,[5 6]), d` |
| 3a | `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\aux_data\ReachableSet_SingleState.mat` | `center, yBoundary, yBar_unreach, yStar_proj, yBar_reach` |
| 3b | `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\aux_data\SafetyInterval_S2.mat` | `time, uSafeLower, uSafeUpper, uCmd, uApplied` |
| 3c | `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_Occlusion_Brake_Disturb.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPLF_Occlusion_Brake_Disturb.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_NoAttack_FallbackOnly.mat` | `time, Position/Postion, x0, clga_options.dMin` |
| 4a | `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\aux_data\GradientAudit_6Mod_Branches.mat` | `fd.Eps, fd.Case, fd.StrictKKT, fd.ClosedLoopFD` |
| 4b | `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\aux_data\GradientAudit_6Mod_Branches.mat` | `fd.Eps, fd.FDScheme, fd.StrictRelErrVsFD, refinement.Eps, refinement.RelativeError` |
| 5a | `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_Fixed.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_Fixed.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_RunningOnly_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_RunningOnly_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_NoTermGrad.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_NoTermGrad.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_Update.mat` | `Position/Postion, x0, d, Velocity, v0, U, Torque` |
| 5b | `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_Fixed.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_Fixed.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_RunningOnly_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_RunningOnly_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_NoTermGrad.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_NoTermGrad.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_Update.mat` | `U` |

Fig. 1 以 MAT 有效扰动掩码为准，实际为 [2.5, 6.0), [6.5, 10.5), [11.0, 16.0) s。6.0–6.5 s 的记录为空档，图中保留该空档。

| 拓扑 | 方法 | 最大车距误差 (m) | 最大速度误差 (m/s) | 车距 RMS (m) | 速度 RMS (m/s) | 输入变化 RMS (N m) | Jfix20 × 10³ | 最小车距 (m) |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| TPF | Original DMPC | 3.744496 | 2.855751 | 0.383695 | 0.448914 | 256.661683 | 11.309900 | 16.255504 |
| TPF | Fixed authorization | 0.596709 | 3.597428 | 0.155908 | 0.808413 | 76.229302 | 1.469530 | 19.403291 |
| TPF | CLGA-ZT-DMPC | 0.574815 | 3.599585 | 0.150482 | 0.800266 | 71.248553 | 1.337438 | 19.425185 |
| TPLF | Original DMPC | 2.483947 | 1.847416 | 0.263389 | 0.244157 | 169.388373 | 5.158394 | 17.516053 |
| TPLF | Fixed authorization | 0.292427 | 0.563346 | 0.043363 | 0.117469 | 45.342135 | 0.277788 | 19.707573 |
| TPLF | CLGA-ZT-DMPC | 0.291718 | 0.563577 | 0.040632 | 0.116784 | 43.193871 | 0.250915 | 19.708282 |

Fig. 1 保留全部峰值，四个子图均使用完整纵轴，无局部插图。

- TPF 车距与速度面板的纵轴上限分别为 4 m、4 m/s。12–18 s 内，C/D 车距误差包络最大差 0.102564 m，占该车距面板纵轴高度 2.56%。
- TPLF 车距与速度面板的纵轴上限分别为 3 m、2 m/s。12–18 s 内，C/D 车距误差包络最大差 0.057906 m，占该车距面板纵轴高度 1.93%。

原始基线的两个车距误差峰值均超过规格中的优先量程判据（TPF 3.5 m、TPLF 1.8 m）。图中按实测峰值和刻度设置纵轴，固定授权与本文方法在 12–18 s 内的间距差以表中数值和上面的轴高比例为准。固定授权与本文方法的归档另逐字段对照，车辆参数、初态、头车轨迹和攻击日程完全一致。

Fig. 2 共 18 窗，6 次更新、12 次死区保持、0 窗无效或冻结。Fig. 4 符号一致 8/8，有效差分 23/24。

## 3. 保存后图元与排版审核

| 图 | 子图 | inset | 核验点 | MaxAbsDiff | 禁用词 | 非 Times 轴 | 加粗对象 | 有框图例 | 竖网格轴 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 4 | 0 | 2220 | 0 | 0 | 0 | 0 | 0 | 0 |
| 2 | 4 | 0 | 1517 | 0 | 0 | 0 | 0 | 0 | 0 |
| 3 | 3 | 0 | 730 | 0 | 0 | 0 | 0 | 0 | 0 |
| 4 | 2 | 0 | 47 | 0 | 0 | 0 | 0 | 0 | 0 |
| 5 | 2 | 0 | 16 | 0 | 0 | 0 | 0 | 0 | 0 |

明细 `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_compact_20261205\Figure5_Compact_DataChecks.csv`。

逐张目检了五张 PNG。Fig. 1 顶部四项图例单行居中，子图标记与相邻坐标轴保有留白，曲线峰值完整显示。五张 PNG 的记录分辨率为 300 DPI。五份 PDF 的文本提取结果中，禁用术语命中数为 0。

## 4. 三表来源与复算

Table I 为 18 行 15 车基准及消融，Table II 为 4 条受攻边、16 组因子对照和 2 行 Original DMPC，Table III 汇总终端、安全、梯度和计时。

源数据复算及 CSV 回读共核验 1493 个数据值，全表最大绝对差 4.97379915032e-13。明细 `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_compact_20261205\Table_Compact_SourceChecks.csv`。

压力工况单车步 P95 为 502.842–2583.721 ms，均超过 100 ms。原始计时来源保留在 TimingSource。

IEEEtran 双栏模板已将三张表与五张带图图注编译为 6 页 PDF，超宽和浮动体过高警告均为 0。三表目录及本报告的禁用术语命中数均为 0。

## 5. 全量回归

42/42 通过，0 失败，0 未完成。总测试耗时 541.310 s。

明细 `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_compact_20261205\RegressionTests_Compact.csv`。

用 `git status --short` 和运行前后的文件大小、UTC 修改时间核查了 291 个受保护文件，变更数为 0。流水线复用了仅有的两份新增正式仿真 MAT，两份文件的 SHA-256 在流水线验收前后一致。

## 6. 一键复现

```powershell
& 'D:\matlabware\bin\matlab.exe' -singleCompThread -batch "cd('C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final'); RunCLGA5FigCompactPipeline('paper_5fig_20261205', 'paper_5fig_compact_20261205');"
```
