# CLGA V2.5 Round 3 Delivery & Verification Summary (`run_id = round3_20261130`)

- **Project Root**: `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final`
- **Round 3 Archive Root**: `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round3_20261130`
- **Baseline Preserved (Untouched)**: `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round2_20261129`
- **File Constraint Check**: **Zero** new MATLAB source or test files created; all modifications were applied directly to existing MATLAB implementation, test, and experiment entry files.

---

## 1. Item-by-Item Acceptance Summary

| Task | Scope | Verdict | Key Verified Evidence (`round3_20261130`) |
|---|---|---|---|
| **Task 1** | Safety filter vs simulation dynamics alignment (20-veh TPF & TPLF `Occlusion_Brake_Disturb`, plant `+0.05` vs declared `0.06 m/s²`, `Ns=5`) | **PASS** *(coverage 0 violations; Full6 has 8 witness-recovered main-DMPC fallbacks)* | TPF Full6: V0 `0/176`, Ord `0/3324` violations (Round 2: `161`), `MinSpacing=8.3409 m`, `Collision=0`, `SafetyInt=0`, `5-status=3580/0/20/0/0`, `SolverFail=8/Fallback=8` (first `step=105 t=10.4s Veh 9 exit=-2`). TPF EarlyStop: V0 `0/176`, Ord `0/3324`, `SolverFail=0`. TPLF: V0 `0/176`, Ord `0/3324` (Round 2: `20`), `MinSpacing=19.1542 m`, `Collision=0`, `SolverFail=0`, `5-status=3580/0/20/0/0`. |
| **Task 2a** | Unified 20-veh TPF lifecycle (`h_fb=0.8 s`, `enableUpdate=true`): normal → outage `[4.0, 7.6) s` → recovery → hard brake `[11, 13) s` | **PASS** | `AllStatesFinite=1`, `MinSpacing=17.7119 m`, `Collision=0`, `SolverFail=0`, `Fallback=0`, `SafetyInt=0`; `Outage_MaxAbs_wRun/wTer=0`; mid-window `"gate_transition_truncated"` on `19/19` followers at both `step=41` and `step=77`; `RecoverStep77_MaxWeightErr=0`; post-recovery `390` valid / `0` invalid edge updates; `Ed_Fixed20_RMS=0.6234 m (Peak 2.2881 m)`, `Ed_CTH08_RMS=2.0170 m (Peak 6.4016 m)`; `EnvCov=0/176 V0, 0/3344 Ord`. |
| **Task 2b** | Paired 20-veh `SlowDrift_Combined` (`h_fb=0.8 s`, `c0=0.5`, Fixed vs Dynamic) vs Round 2 (`h=0`) | **PASS on TPLF / QUALIFIED TRADE-OFF on TPF** | **TPLF (`h=0.8`)**: Dynamic reduces `MeanTaskLoss` `-7.40%` (`3.392e-4 -> 3.141e-4`), `Ed_RMS` `-2.51%`, `DeltaU_RMS` `-3.96%`, suppresses `(6,4) -> 0.3514` and `(14,12) -> 0.2608`. **TPF (`h=0.8`)**: Dynamic lowers `Ed_RMS` (`0.3579 -> 0.3522 m`), `Ed_Peak`, `Ev_RMS` and suppresses `(6,4) -> 0.2254`, `(14,12) -> 0.4142`, **but** target tension between CTH fallback (`21.6 m`) and fixed-20m `L_task` causes `219` updates (`92` at `h=0`), raising `DeltaU_RMS` (`+40.7%`) and `MeanTaskLoss` (`1.131e-3 -> 1.656e-3`, `+46.4%` vs `-8.99%` at `h=0`). |
| **Task 3** | One-sided conflict freeze, compatible update, `c=0` recovery, S1/S2 signatures (`@H8`), Layer-1 SQP & `verificationScope` | **PASS** | `testOneSidedConflictCompatibilityAndLayer1Diagnostics` passes on both real `settle_window` and `ReplayCLGAWindow` (`cAfter(1)==cBefore(1)` with `"onesided_left_inconsistent_with_increase"`, `cAfter(2)<cBefore(2)`, `c=0` recovery). S1 TPLF `(3,1)` guards cross-branch at `1e-3` (`RelErr=3.52e-4`) and `1e-4` (`RelErr=2.48e-3`). S2 logs `safety_upper_active@H8` and `Nom/Plus/MinusSignature`. Layer-1 explicitly reports `witness_feasibility_and_local_sqp_convergence_verified_not_global` vs `witness_feasibility_verified_only_sqp_unconverged`. |
| **Task 4** | Latency re-measurement & controlled Layer-1 Full-6 vs Early-Stop A/B benchmark | **PASS (benchmark) / QUALIFIED (real-time budget)** | On 20-veh TPF `Occlusion_Brake_Disturb`, EarlyStop cuts active Layer-1 mean `6.21x` (`261.6 -> 42.1 ms`, `1.0009` starts), drops `VehStep_P95` below `100 ms` (`334.1 -> 87.2 ms`), cuts `Veh>100 ms` `1098 -> 103`, cuts `PlatoonStep_P95` `2.92x` (`3380.8 -> 1157.2 ms`), cuts `WallTime` `2.81x` (`391.5 -> 139.5 s`), and eliminates `SolverFail` (`8 -> 0`). Exact-snapshot S1/S2 parity: `maxObjDiff <= 1.93e-5`, `maxQKKTDiff <= 3.32e-8` (`3.56x - 8.94x` speedup). Closed-loop 20-veh `MaxLayer1ObjDiff = 0.1602` confirms local nonconvex SQP basin difference. Serial MATLAB `PlatoonStep_P95 > 100 ms` in all 20-veh runs. |
| **Regressions** | Full test suite (`20` tests) + Legacy 11-field compatibility | **PASS** | `20 / 20` tests PASSED (`logs/test_suite_20tests.log`); Legacy 11-field `MaxAbsDiff = 0.000e+00`, `NaNPatternMatch = 1` across all 22 TPF/TPLF rows (`legacy_regression/Legacy_11Field_Compatibility.csv`). |

---

## 2. Modified Existing Files & Key Locations

1. `Algorithm/CLGADefaultOptions.m` (`L55, L93, L106-L112, L180-L183`): added `forceCloseCommGateIntervals`, `projectionLayer1EarlyStop`, `v0WorstBrake`, `v0MinVelocity`, `leadRollDecel`, `leadDragCoeffMax`, `leadDisturbAccelMin`, `leadMinVelocity`, `safetyModelVelMin`, `safetyModelVelMax`, and input assertions.
2. `Algorithm/EvaluateCLGAEdgeDPF.m` (`L41, L64, L214-L215`): added timed communication-outage forcing (`forceCloseCommGateIntervals`, half-open `[t_start, t_end)`) applied consistently in online simulation and replay.
3. `Algorithm/FilterCLGAInput.m` (`L71-L169, L256, L534`): differentiated `"leader_v0"` vs `"vehicle"` braking/rolling/drag/velocity envelopes (`aLeadMin - g*f - max(Ca/Mass)*v^2`, `leadMinVelocity = -Inf`), added explicit `out_of_model_domain` status & applicability checks, updated analytical `dpLead_dXi` Jacobian with `dv_dvCur = 1 - 2*Ts*kDragLead*vCur`, and exposed `pLeadLowerBound`/`vLeadLowerBound`.
4. `Algorithm/ProjectCLGATerminal.m` (`L140-L144, L176, L242-L275, L538-L547`): recorded Layer-1 SQP `exitflag`, `firstorderopt`, equilibrium/bound residuals, starts evaluated/used, explicit `verificationScope`, and `projectionLayer1EarlyStop` warm-start early termination.
5. `Algorithm/ReplayCLGAWindow.m` (`L120, L139, L454-L472`): preserved `leadType` in safety observation regeneration, encoded active safety prediction horizon (`safety_upper_active@H<h*>`) into `branchSignature`, and stored `plusSignatures`/`minusSignatures` in `fdReport.perEdge`.
6. `Simulation/SimulateCLGAPlatoonCore.m` (`L85-L110, L249-L259, L505-L515, L728-L737, L988-L1010, L1202-L1251`): unified `build_leader_profile` (`hard_braking`, `sharp_brake_short`, `lifecycle_brake`) to Forward Euler `x_ref(k) = x_ref(k-1) + v_ref(k-1)*Ts` (leaving frozen `Algorithm/LeaderReference.m` untouched), auto-populated `leadRollDecel`/`leadDragCoeffMax`, added fleet/V0/disturbance envelope assertions, passed `leadType`, and persisted Layer-1 SQP & safety lower-bound histories.
7. `Algorithm/SummarizeCLGAExperimentMetrics.m` (`L132, L193, L213, L239, L349`): added `SafeCnt_OutOfModelDomain`, `Ed_CTH_RMS/Peak`, Layer-1 timing/convergence/starts metrics, and per-window full-horizon envelope coverage audit (`audit_safety_envelope_coverage`, separated for V0 vs ordinary predecessors).
8. `tests/clga_v25/TestCLGAV25Section3Acceptance.m` (`L90, L93`): calibrated synthetic S2 `dMinVal` (`17.66` TPF, `17.43` TPLF) for the physics rolling+drag shift (`~0.14 m`) so safety intervention stays active on steps `>= 2`.
9. `tests/clga_v25/TestCLGAV25Round2Regressions.m` (`L116-L198, L391-L546`): calibrated `pos_obs = 7.68`, extended `testDisturbanceEnvelopeCertificationAlignment` (`out_of_model_domain`, V0 vs vehicle rollout, short `hard_braking` 0-violation check), and added `testOneSidedConflictCompatibilityAndLayer1Diagnostics` and `testTimedCommOutageRecoveryAndCTHUpdate` (total `20` tests).
10. `Simulation/RunCLGAV25Round2Experiments.m` (`L68-L80, L557-L805`): added Round 3 modes (`R3_TPF_OCC`, `R3_CTH_LIFECYCLE`, `R3_TPLF_AND_DIAG`, `R3_MERGE`, `R3_ALL`) and extended S1/S2 diagnostic CSV exports.

---

## 3. Reproducible Commands

```powershell
# 1. Run full 20-test suite and save log
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); diary('results_clga_v25/round3_20261130/logs/test_suite_20tests.log'); res = runtests('tests/clga_v25'); disp(table(res)); diary off; assert(all([res.Passed]));"

# 2. Run all Round 3 experiments under run_id = round3_20261130
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); RunCLGAV25Round2Experiments('round3_20261130', 'R3_ALL');"
```

---

## 4. Saved Round 3 Evidence Files (`round3_20261130`)

- Test Log: `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round3_20261130\logs\test_suite_20tests.log`
- Unified Timing & Coverage CSV: `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round3_20261130\Round3_Timing_And_Coverage_ALL.csv`
- Task 1 (Safety Envelope): `disturb_aligned\DisturbAligned_R3_ALL.csv`, `disturb_aligned\N20_TPF_Occlusion_Brake_Disturb_R3_Full6.mat`, `disturb_aligned\N20_TPLF_Occlusion_Brake_Disturb_R3.mat`
- Task 2 (CTH Lifecycle & Slow-Drift): `cth_lifecycle\Lifecycle_CTH08_Audit.csv`, `cth_lifecycle\Lifecycle_CTH08_Metrics.csv`, `cth_lifecycle\N20_TPF_CTH08_Lifecycle_OutageRecoverBrake.mat`, `slowdrift_cth08\SlowDrift_CTH08_Metrics_ALL.csv`, `slowdrift_cth08\SlowDrift_CTH08_Edge64_1412_Summary.csv`, plus 4 `.mat` files
- Task 3 (Branch & Layer-1 Diagnostics): `s1_s2_branch_diag\S1_S2_Branch_Verification.csv`, `s1_s2_branch_diag\S1_S2_Projection_Witness_Scope.csv`, `s1_s2_branch_diag\S1_S2_Branch_Diag.mat`, `S1_TPF.mat`, `S1_TPLF.mat`, `S2_TPF.mat`, `S2_TPLF.mat`
- Task 4 (Layer-1 Early-Stop A/B): `latency_ab\Layer1_EarlyStop_AB_Metrics.csv`, `latency_ab\Layer1_EarlyStop_AB_Parity.csv`, `latency_ab\N20_TPF_Occlusion_Brake_Disturb_R3_EarlyStop.mat`
- Legacy Regression: `legacy_regression\Legacy_11Field_Compatibility.csv`, `TPF_Legacy_NoAttack_R2.mat`, `TPLF_Legacy_NoAttack_R2.mat`
