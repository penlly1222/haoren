# CLGA-ZT-DMPC 五图交付报告

## 1. 新增与修改文件

- `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Simulation\RunCLGA5FigSupplement.m` · 2×2 仿真与验收
- `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Figures\BuildCLGA5FigAuxData.m` · 可达域、安全区间与梯度辅助数据
- `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Figures\PlotCLGAZTDMPCPaper.m` · 五张论文图
- `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Figures\CLGA5FigWindowStats.m` · 按实际授权差量统计
- `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\RunCLGA5FigPaperPipeline.m` · 一键流水线与验收
- `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Figures\PlotFigures.m` · 新增分发
- `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\tests\clga_v25\TestCLGAV25Round2Regressions.m` · 追加一项冒烟回归

## 2. Phase 0 关键结果与图 1–2 口径

主图采用 **C/D**。B-A 损失 [TPF 慢漂移、TPF 混合 FDI、TPLF 慢漂移、TPLF 混合 FDI] 为 [3.54964421e-05, -0.0030990191, 5.39326091e-05, -0.00198041912]，B 的 TPF 慢漂移最大绝对间距误差 2.27950926 m（上限 2.5 m）。

A 组边拍 26640 个，门控偏差为 0。A/C 八组的最大授权偏移、碰撞、主求解失败和回退均为 0。`C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\aux_data\ab_cd_decision.mat` 保存数值定案。

从 16 份源 MAT 独立复算 10 项位置、速度、转矩和授权指标，CSV 最大绝对偏差为 `5.11590769747272e-13`。逐组结果见 `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\Table2_SourceChecks.csv`。B 相对 A 在两种拓扑的混合 FDI 场景降低了统一任务损失，在两种慢漂移场景均略升。C 与 D 在各自拓扑和场景使用相同的 DPF 准入设置，D 的四组统一任务损失均低于 C。

| Group | Topology | Scenario | CommonTaskLoss_Fix20 | Ed_RMS | Collision | SolverFail | FallbackCnt | MatFile |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| A | TPF | SlowDrift_Combined | 0.00513503068 | 0.261171254 | false | 0 | 0 | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\ab_fixed_pgo\N20_TPF_SlowDrift_Combined.mat |
| A | TPF | Formal_FDI_Mixed | 0.00934473947 | 0.217274912 | false | 0 | 0 | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\ab_fixed_pgo\N20_TPF_Formal_FDI_Mixed.mat |
| A | TPLF | SlowDrift_Combined | 0.0028096752 | 0.152868609 | false | 0 | 0 | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\ab_fixed_pgo\N20_TPLF_SlowDrift_Combined.mat |
| A | TPLF | Formal_FDI_Mixed | 0.00324151934 | 0.085098199 | false | 0 | 0 | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\ab_fixed_pgo\N20_TPLF_Formal_FDI_Mixed.mat |
| B | TPF | SlowDrift_Combined | 0.00517052712 | 0.25148645 | false | 0 | 0 | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\package3_20261204\packet_gate_only\N20_TPF_SlowDrift_Combined.mat |
| B | TPF | Formal_FDI_Mixed | 0.00624572036 | 0.194478542 | false | 0 | 0 | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\package3_20261204\packet_gate_only\N20_TPF_Formal_FDI_Mixed.mat |
| B | TPLF | SlowDrift_Combined | 0.00286360781 | 0.153065012 | false | 0 | 0 | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\package3_20261204\packet_gate_only\N20_TPLF_SlowDrift_Combined.mat |
| B | TPLF | Formal_FDI_Mixed | 0.00126110022 | 0.0495961347 | false | 0 | 0 | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\package3_20261204\packet_gate_only\N20_TPLF_Formal_FDI_Mixed.mat |
| C | TPF | SlowDrift_Combined | 0.00146952951 | 0.155908131 | false | 0 | 0 | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\cd_fixed_dpf\N20_TPF_SlowDrift_Combined.mat |
| C | TPF | Formal_FDI_Mixed | 0.00136541679 | 0.150180895 | false | 0 | 0 | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\cd_fixed_dpf\N20_TPF_Formal_FDI_Mixed.mat |
| C | TPLF | SlowDrift_Combined | 0.000277788185 | 0.0433630773 | false | 0 | 0 | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\cd_fixed_dpf\N20_TPLF_SlowDrift_Combined.mat |
| C | TPLF | Formal_FDI_Mixed | 0.000186026649 | 0.0213210833 | false | 0 | 0 | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\cd_fixed_dpf\N20_TPLF_Formal_FDI_Mixed.mat |
| D | TPF | SlowDrift_Combined | 0.00133743795 | 0.150482166 | false | 0 | 0 | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_Combined.mat |
| D | TPF | Formal_FDI_Mixed | 0.00130535164 | 0.146846153 | false | 0 | 0 | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_Formal_FDI_Mixed.mat |
| D | TPLF | SlowDrift_Combined | 0.000250915411 | 0.0406322751 | false | 0 | 0 | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPLF_SlowDrift_Combined.mat |
| D | TPLF | Formal_FDI_Mixed | 0.000180872287 | 0.020949197 | false | 0 | 0 | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPLF_Formal_FDI_Mixed.mat |

## 3. 二十个子图的来源与字段

| Panel | Source | Fields | Measurement |
| --- | --- | --- | --- |
| 1a | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\cd_fixed_dpf\N20_TPF_SlowDrift_Combined.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_Combined.mat | Position/Postion, x0, d (spacing); time; attack_effective_type_history | 181 samples each. Full peak 0.57481536, fixed peak 0.596709. |
| 1b | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\cd_fixed_dpf\N20_TPF_SlowDrift_Combined.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_Combined.mat | Velocity, v0 (relative to leader); time; attack_effective_type_history | 181 samples each. Full peak 3.5995851, fixed peak 3.597428. |
| 1c | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\cd_fixed_dpf\N20_TPLF_SlowDrift_Combined.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPLF_SlowDrift_Combined.mat | Position/Postion, x0, d (spacing); time; attack_effective_type_history | 181 samples each. Full peak 0.29171817, fixed peak 0.29242667. |
| 1d | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\cd_fixed_dpf\N20_TPLF_SlowDrift_Combined.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPLF_SlowDrift_Combined.mat | Velocity, v0 (relative to leader); time; attack_effective_type_history | 181 samples each. Full peak 0.56357691, fixed peak 0.56334609. |
| 2a | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_Combined.mat | attack_configuration.attack_pulses; attack_pulse_index_history; attack_data_scale_history; clga_options.slowDriftRate; clga_results.gate_hist | At packet head: peak position bias 1.05 m; peak velocity bias 0.75 m/s. |
| 2b | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_Combined.mat | clga_results.window_records{6}; cBefore; cAfter; q_KKT; edgeGradValid; frozenReason; clga_options.tauQ | 18 windows, 6 updated, 12 dead-zone holds, 0 invalid/frozen, peak 0.041040848 (asinh axis). |
| 2c | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\cd_fixed_dpf\N20_TPF_SlowDrift_Combined.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_Combined.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_NoDirGrad.mat | time; clga_results.c_hist(:,6,4) | Final learned 0.17696951; fixed 0.5. |
| 2d | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\cd_fixed_dpf\N20_TPF_SlowDrift_Combined.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_Combined.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_NoDirGrad.mat | Position/Postion(:,[5 6]); d; time; clga_results.task_loss_hist(:,6) | Learned/fixed loss 0.0022243703 / 0.0027555377; RMS 0.17908862 / 0.19443431 m. |
| 3a | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\aux_data\ReachableSet_SingleState.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_Occlusion_Brake_Disturb.mat | X0; Vehicle_Type; U_boundary; yBoundary; yBar_unreach; yStar_proj; yBar_reach; yStar_reach | V14 step 141, 72 rays, max equilibrium 7.3896445e-13, box 0. |
| 3b | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_Occlusion_Brake_Disturb.mat | clga_results.proj_res_pos_hist; proj_res_vel_hist; proj_res_eq_hist; clga_options.terminalTolPos/Vel/Eq | Max normalized position 0.99997842, velocity 0.49597887, equilibrium 0.0043839049. |
| 3c | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\aux_data\SafetyInterval_S2.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round3_20261130\s1_s2_branch_diag\S2_TPF.mat | time; uSafeLower; uSafeUpper; uCmd; uApplied; intervened; intervalCertified | 6 certified samples, 2 interventions. |
| 3d | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_Occlusion_Brake_Disturb.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPLF_Occlusion_Brake_Disturb.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_NoAttack_FallbackOnly.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round10_final_20261202\r10_fallback_checks\N20_TPF_R10_H0_FINAL.mat | time; x0; Position/Postion; clga_options.dMin | Min gaps 14.150178 / 18.899902 / 19.802905 m; collision inset -45.988829 m. |
| 4a | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\aux_data\GradientAudit_6Mod_Branches.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\package2_20261204\S1_S2_Analytical_ClosedLoopFD.csv; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\package2_20261204\S1_TPLF_Edge31_FD_Refinement.csv | fd.Eps; fd.StrictRelErrVsFD; fd.FDScheme; refinement.Eps/RelativeError | 24 comparisons, 1 branch-switch invalid; fixed-step max 0.0024768346; refined 6.3042524e-05. |
| 4b | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\aux_data\GradientAudit_6Mod_Branches.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\package2_20261204\S1_S2_Analytical_ClosedLoopFD.csv | fd.StrictKKT; fd.ClosedLoopFD at Eps=1e-4 | 8 pairs; gradient range [-0.040291092, 3.656272]. |
| 4c | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\aux_data\GradientAudit_6Mod_Branches.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round3_20261130\s1_s2_branch_diag\S1_TPF.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round3_20261130\s1_s2_branch_diag\S2_TPF.mat | relativeError; absoluteError; denominator; moduleFields; ReplayCLGAWindow nominalBranch.diffRecs | 6 modules per case; max normalized error 9.9626525e-05. |
| 4d | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\aux_data\GradientAudit_6Mod_Branches.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_NoAttack_V25.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_SlowDrift_Combined.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPLF_Occlusion_Brake_Disturb.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\package2_20261204\analytical\N20_TPF_Occlusion_Brake_Disturb.mat | branchCounts; branchPercent; edge_grad_valid_hist; proj_branch_hist; proj_layer1_kkt_status_hist; safety_mode_hist | 4 x 6660 edge samples; valid rates 100 / 100 / 86.8 / 74.31 percent. |
| 5a | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_Fixed.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_RunningOnly_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_NoTermGrad.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_Fixed.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_RunningOnly_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_NoTermGrad.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_Update.mat | Position/Postion; x0; d; Velocity; v0; U; Torque | 8 bars; range 0.00018925387 to 0.0015113024. |
| 5b | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_Fixed.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_RunningOnly_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_NoTermGrad.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_Fixed.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_RunningOnly_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_NoTermGrad.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_Update.mat | Position/Postion; x0; d | 8 bars; range 0.022755346 to 0.11007992. |
| 5c | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_Fixed.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_RunningOnly_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_NoTermGrad.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_Fixed.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_RunningOnly_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_NoTermGrad.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_Update.mat | U | 8 bars; range 38.726961 to 119.30016. |
| 5d | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_Fixed.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_RunningOnly_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_NoTermGrad.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPF_DualChannel_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_Fixed.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_RunningOnly_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_NoTermGrad.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_ablation15\TPLF_DualChannel_Update.mat; C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_plot_audit_20261204\TauQ_Sensitivity_Comparison.csv | clga_results.window_records; q_KKT; edgeGradValid; cBefore; cAfter | 8 bars; range 1.6702596e-08 to 0.063460497. Realized updated windows TPF/TPLF [0 0 0 60;0 0 0 19] |

固定状态边界采用 72 个均匀方向的多起点 SQP 数值极径，回代认证的是各序列的同状态可行性。分支计数优先判无效、再判安全边界、再判解析、恒等或严格差分。

## 4. 保存后数值与术语自检

- Fig. 1 · 96 个对象/派生量检查，17376 个采样值，最大绝对差 0，禁用术语 0。
- Fig. 2 · 13 个对象/派生量检查，1677 个采样值，最大绝对差 6.93889390391e-18，禁用术语 0。
- Fig. 3 · 20 个对象/派生量检查，1524 个采样值，最大绝对差 0，禁用术语 0。
- Fig. 4 · 20 个对象/派生量检查，74 个采样值，最大绝对差 0，禁用术语 0。
- Fig. 5 · 9 个对象/派生量检查，40 个采样值，最大绝对差 0，禁用术语 0。

明细 `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\Figure5_DataChecks.csv`。计时按 TimingSource 单列，压力工况的单车 P95 超过 100 ms。

最终导出的五张 PNG 均为 2126 × 1418 像素、300 DPI。逐张目检确认图例、插图和柱顶数字可读，公式正常渲染。排版调整后重新打开五份 `.fig`，关键曲线、散点和柱高的原始坐标逐点相等。五份 PDF 均为 MATLAB 矢量导出。

独立重放 S2 的 `window_records{3}{1}`，6 拍均获安全区间认证。`nominalBranch.stepRecs{h}.safety` 的上下界和执行输入与 `SafetyInterval_S2.mat` 逐值相等。

Git 变更与只读归档的文件时间戳已核查。既有绘图入口及本轮列出的保护归档均未被写入。表 III 使用存档计时，四组单车步 P95 为 502.842–2583.7209 ms。默认关闭同环境计时重测，表 III 按各行 `TimingSource` 给出实测时间。

| Variant | TimingSource | VehStep_P95_ms | ExceedsSamplePeriod | MatFile |
| --- | --- | --- | --- | --- |
| strict_archive | archived_reference | 2583.7209 | true | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_unified_20261202_platoon20\N20_TPF_Occlusion_Brake_Disturb.mat |
| analytical | new_parallel_run | 1652.1197 | true | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\package2_20261204\analytical\N20_TPF_Occlusion_Brake_Disturb.mat |
| analytical_warm_early | new_parallel_run | 502.842 | true | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\package2_20261204\analytical_warm_early\N20_TPF_Occlusion_Brake_Disturb.mat |
| analytical_warm_early_reset | new_parallel_run | 650.21 | true | C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\package2_20261204\analytical_warm_early_reset\N20_TPF_Occlusion_Brake_Disturb.mat |

## 5. 全量回归

40 通过，0 失败，0 未完成。合计测试耗时 423.668 s。明细 `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\paper_5fig_20261205\RegressionTests_5Fig.csv`。

| Name | Passed | Failed | Incomplete | Duration |
| --- | --- | --- | --- | --- |
| TestCLGAV25Round2Regressions/testCTHFallbackCostGradKKTAndRevocation | true | false | false | 16.89717 |
| TestCLGAV25Round2Regressions/testDisturbanceEnvelopeCertificationAlignment | true | false | false | 55.5863037 |
| TestCLGAV25Round2Regressions/testBranchAwareTerminalFDAndOneSidedUpdateRules | true | false | false | 22.7508659 |
| TestCLGAV25Round2Regressions/testHysteresisGateTruncationReopenAndSingleTrustAdvance | true | false | false | 16.5052923 |
| TestCLGAV25Round2Regressions/testOneSidedConflictCompatibilityAndLayer1Diagnostics | true | false | false | 18.3055741 |
| TestCLGAV25Round2Regressions/testTimedCommOutageRecoveryAndCTHUpdate | true | false | false | 6.430692 |
| TestCLGAV25Round2Regressions/testCTHAlignedLossGradientFDAndDegradedGateTrigger | true | false | false | 16.9431458 |
| TestCLGAV25Round2Regressions/testDualChannelOverrideAndDegradedGateCTHRamp | true | false | false | 14.5367793 |
| TestCLGAV25Round2Regressions/testRound6RadarBoundDisturbReplayAndStrictTerminalFD | true | false | false | 53.2271547 |
| TestCLGAV25Round2Regressions/testRound6AbnormalCarFollowingWindowEvents | true | false | false | 8.5971956 |
| TestCLGAV25Round2Regressions/testRound7RadarCertLoopholeAndPendingDisturbFreeze | true | false | false | 12.303649 |
| TestCLGAV25Round2Regressions/testRound8LocalReferenceDirections | true | false | false | 8.15233 |
| TestCLGAV25Round2Regressions/testRound9AutomaticHeadwayAndBranchReplay | true | false | false | 3.2986273 |
| TestCLGAV25Round2Regressions/testRound7TerminalBlendGradientAndReplay | true | false | false | 33.3169726 |
| TestCLGAV25Round2Regressions/testRound10TrustedReferenceWindowSegmentation | true | false | false | 4.1598779 |
| TestCLGAV25Round2Regressions/testRound10RetainedSafetyObservationAndHeadwayMetrics | true | false | false | 10.1716329 |
| TestCLGAV25Round2Regressions/testRound10ScaledFixedTerminalRetries | true | false | false | 12.4162695 |
| TestCLGAV25Round2Regressions/testRound10EquilibratedKKTWithLargeFallbackWeights | true | false | false | 3.9526443 |
| TestCLGAV25Round2Regressions/testRound10SkipTerminalDirectionsAfterMainFailure | true | false | false | 2.2777296 |
| TestCLGAV25Round2Regressions/testNoDirGradHeuristicAndCLGAPlotEntry | true | false | false | 5.9899123 |
| TestCLGAV25Round2Regressions/testAuthorizationReportsRealizedBoundedStep | true | false | false | 0.0255543 |
| TestCLGAV25Round2Regressions/testPaperPresetNormalization | true | false | false | 0.0352351 |
| TestCLGAV25Round2Regressions/testAnalyticalLayer1MapMatchesForwardFD | true | false | false | 0.1827475 |
| TestCLGAV25Round2Regressions/testPacketGateOnlyReceivesDropsAndRecovers | true | false | false | 0.008804 |
| TestCLGAV25Round2Regressions/testGradientChainBreakReopensAndReplays | true | false | false | 3.3188663 |
| TestCLGAV25Round2Regressions/testPaper5FigPlotDispatchAndRealizedUpdateCount | true | false | false | 0.3578982 |
| TestCLGAV25Section3Acceptance/testS1ActiveProjectionMultiEpsBothTopologies | true | false | false | 39.0347159 |
| TestCLGAV25Section3Acceptance/testS2ActiveSafetyInterventionMultiEpsBothTopologies | true | false | false | 19.2317291 |
| TestCLGAV25Section3Acceptance/testS3EnableUpdateAndNextWindowPropagation | true | false | false | 12.5619199 |
| TestCLGAV25Section3Acceptance/testS4FreezeRecoveryAndBroadcastOutageReopen | true | false | false | 14.2084332 |
| TestCLGAV25Stage1Interfaces/testOptionsAndProvenance | true | false | false | 0.3471475 |
| TestCLGAV25Stage1Interfaces/testCase1DualChannelAndGate | true | false | false | 0.0527214 |
| TestCLGAV25Stage1Interfaces/testCase2TerminalFusionAndPartials | true | false | false | 0.0207171 |
| TestCLGAV25Stage1Interfaces/testCase3SourceLossAndFirstPacketLoss | true | false | false | 0.0192058 |
| TestCLGAV25Stage1Interfaces/testCase4ReachableCandidateAndWitnessInvariance | true | false | false | 0.0116501 |
| TestCLGAV25Stage1Interfaces/testCase5SingleStepProjectionAndLegacy3DRegression | true | false | false | 0.1839468 |
| TestCLGAV25Stage1Interfaces/testCase7SafetyFilterAndShiftWithVStarT | true | false | false | 0.041281 |
| TestCLGAV25Stage1Interfaces/testCase6And9ExactKKTVsClosedLoopWindowFD | true | false | false | 1.3169887 |
| TestCLGAV25Stage1Interfaces/testCase10DeterministicUpdateAndEdgeFreeze | true | false | false | 0.0345138 |
| TestCLGAV25Stage1Interfaces/testEntryPointsDispatchAndReplayReproducibility | true | false | false | 6.8537504 |

## 6. 一键复现命令

```powershell
& 'D:\matlabware\bin\matlab.exe' -singleCompThread -batch "cd('C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final'); RunCLGA5FigPaperPipeline('paper_5fig_20261205',true,false);"
```
