# CLGA V2.5 Round 5 Delivery & Verification Summary (`run_id = round5_20261130`)

- **Project Root**: `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final`
- **Round 5 Archive Root**: `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round5_20261130`
- **Read-Only Baselines Preserved (Untouched)**:
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round2_20261129`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round3_20261130`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round4_20261130`
- **Formal Configuration**: Strictly 6-start (`projectionMaxStarts = 6`, `projectionLayer1EarlyStop = false`).
- **File Constraint Check**: **Zero** new MATLAB source or test files were added; all code, regression, and experiment updates were implemented directly inside existing MATLAB files. Only this archive summary markdown (`ROUND5_CONCLUSION.md`) and generated experiment logs/MAT/CSV files were written under `results_clga_v25/round5_20261130/`.

---

## 1. Three-Task Acceptance Summary

| Task | Scope | Verdict | Key Verified Evidence (`round5_20261130`) |
|---|---|---|---|
| **Task 1** | Decouple V0 safety-envelope checks (`x0(k+1)-x0(k) >= Ts*v0(k)-tol`, `v0MinVelocity`, `v0WorstBrake`) from `validateDisturbanceEnvelope` so they ALWAYS run when `enableSafetyFilter=true`; verify counterexample/compliant samples under `validateDisturbanceEnvelope=true/false`; re-run TPF/TPLF hard braking (6-start) + TPF real `packet_loss` recovery | **PASS** | Counterexample (`-4.5 m/s²` semi-implicit `x0`, deficit `0.045000 m` at `k=5`) rejected pre-loop under **both** `validateDisturbanceEnvelope=true` and `false`; V0 brake/min-speed bounds also rejected when `validateDisturbanceEnvelope=false`; compliant Forward-Euler `x0` runs under both settings with `x0` preserved verbatim (`AbsTol=0`) and `0` coverage violations.<br>• **TPF HardBrake (6-start)**: V0 `0/176`, Ord `0/3324` violations; `NoLeadObs=20` (`V0=0`, `Ord=20`); `MinSpacing=8.3409 m`; `Collision=0`; `SolverFail=8`, `Fallback=8` (matches R4 `8/8`).<br>• **TPLF HardBrake (6-start)**: V0 `0/176`, Ord `0/3324`; `NoLeadObs=20` (`V0=0`, `Ord=20`); `MinSpacing=19.1542 m`; `Collision=0`; `SolverFail=0`, `Fallback=0`.<br>• **TPF Real PacketLoss (6-start)**: V0 `0/176`, Ord `0/3344`; `NoLeadObs=0`; `MinSpacing=18.0594 m`; `Collision=0`; `SolverFail=0`, `Fallback=0`; outage `0/1332` delivered (`1332` dropped). |
| **Task 2** | Single-step 4-way dual-channel (Running vs Terminal) diagnostic on R4 `N20_TPF_SlowDrift_h08_CTHLoss_Dynamic.mat` step 32, Veh 3 (`edgeKeys=[3 2;3 1]`, `c_old=[0.512075, 0.507299]`, `c_new=[0.491747, 0.499536]`) for `h=0` and `h=0.8 s` | **PASS** | Reproduced reference dual-channel deltas (`h=0`: **`-6.8851 N·m`** ≈ `-6.9 N·m`; `h=0.8 s`: **`-79.2195 N·m`** ≈ `-79.2 N·m`, matching R4 archived `U(32,3)=123.7602 N·m` to `<1e-6`). All 8 solves stay on `reachable_exact|P0`, `unfiltered`, zero active box constraints, `MainSolveOk=1`, `Fallback=0`, virtually exact additivity (`|nonAdd| <= 4.41e-5 N·m`).<br>• **`h=0`**: RunningOnly `+0.0001 N·m` (`-0.0008%`), **TerminalOnly `-6.8851 N·m` (`100.0002%`)** (`ΔyBar_T_p = -2.59 mm`).<br>• **`h=0.8 s`**: RunningOnly `-0.0002 N·m` (`0.0003%`), **TerminalOnly `-79.2193 N·m` (`99.9997%`)** (`ΔyBar_T_p = -26.62 mm`).<br>**Scoped conclusion (step 32, Veh 3 snapshot)**: Prioritize the **Terminal channel** (`yFb_T` CTH offset entering hard terminal equality `yBar_T`/`yStar_T`), not the Running cost weights. |
| **Task 3** | Gate-triggered smooth CTH ramp (`degraded_gate` + `fallbackCTHRampTime=0.8 s`, max `±0.1 s/step` at `Ts=0.1 s`) on 20-veh TPF `SlowDrift_Combined` (6-start), online-vs-replay/FD on ramping windows, Veh 10 transition audit (`steps 46, 61, 121, 131`), and dual verdict | **Switching Improvement: PASS**<br>**Matched Learning Gain: PASS**<br>**Overall Strategy vs `R3 h=0.8 Always Fixed`: NOT PASSED (TPF CTH 学习收益继续标为待验收)** | • **Ramp mechanics & replay/FD**: `rampTime=0` reproduces hard switch (`MaxAbsDiff=0`); `rampTime=0.8 s` ramps at exact `±0.1 s/step` and reverses mid-ramp cleanly; dropped-edge comm weights immediately zero; all 4 Veh-10 ramping windows (`46..55, 61..70, 121..130, 131..140`) match replay `h_fb_eff`, `h_fb_target`, loss, and `q_KKT` to `0`, with 16/16 `central` FD checks (`BranchChanged=0`).<br>• **Veh 10 switching spikes genuinely suppressed (not delayed)**: 4 transition intervals peak `|Δu|` drops `69.2%–85.0%` vs R4 hard switch (`2012→330`, `1500→252`, `1281→212`, `1332→411 N·m`), Veh-10 full-run RMS drops `263.7→79.1 N·m` (`-70.0%`), platoon `DeltaU_RMS` drops `104.55→77.92 N·m` (`-25.5%`).<br>• **Verdict 1 (Learning gain vs matched `Ramp08_Fixed`)**: **PASS** (`Ext_MeanTaskLoss_Fix20` `1.7606e-3→1.6560e-3` **`-5.94%`**, `DeltaU_RMS` `81.76→77.92 N·m` **`-4.69%`**).<br>• **Verdict 2 (Overall strategy vs `R3_h08_Always_Fixed`)**: **NOT PASSED** (`Ext_MeanTaskLoss_Fix20` `1.6560e-3` vs `1.1308e-3`, **`+46.45%`**; `DeltaU_RMS` `77.92` vs `70.66 N·m`, **`+10.27%`**) because 19/20 vehicles remain at `h=0` (`Ext_Loss_VelRel = 9.908e-4` vs `3.140e-4`). |
| **Regressions** | Full CLGA test suite + TPF/TPLF Legacy 11-field compatibility | **PASS** | **`22 / 22` tests PASSED** (`logs/test_suite_22tests.log`); Legacy 11-field `22 / 22` rows `MaxAbsDiff = 0.000e+00`, `NaNPatternMatch = 1`. |

---

## 2. Modified Existing Files & Key Line Ranges

1. `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Algorithm\CLGADefaultOptions.m` (`L55, L185-L186, L203`): Added `fallbackCTHRampTime` (`0.0` default = Round 4 hard switch), input validation, and provenance logging.
2. `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Algorithm\BuildCLGAReferences.m` (`L79-L129, L186-L214, L424-L428`): Added `degraded_gate` slew-rate-limited headway ramp (`dh_max = h_fb_cfg * Ts / rampTime`) driving both Running and Terminal fallback references from one `h_fb_eff`, exported `h_fb_target`/`h_fb_eff`/`cthTargetActive`, and added diagnostic-only `vehicleCtx.diagnosticChannelAuthOverride` (with `edgeKeys` alignment assertion).
3. `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Algorithm\ReplayCLGAWindow.m` (`L287-L300, L321-L322, L345, L416-L437`): Initialized `hFbCur` from `snap.h_fb_prev` (backward-compatible default), propagated `vehicleCtx.h_fb_prev` across nominal and FD replay branches, and returned `h_fb_target_hist` and `h_fb_eff_hist`.
4. `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Simulation\SimulateCLGAPlatoonCore.m` (`L130-L189, L295-L296, L361-L373, L456-L497, L561-L566, L800-L803, L1130-L1150`): Decoupled V0 brake/min-speed/one-step-position validation into `if clgaOpts.enableSafetyFilter || clgaOpts.validateDisturbanceEnvelope`; added `h_fb_prev_state`, `h_fb_target_hist`, `h_fb_eff_hist` logging and saved `h_fb_prev` in window snapshots (`open_window`).
5. `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\tests\clga_v25\TestCLGAV25Round2Regressions.m` (`L198-L297, L734-L855`): Extended `testDisturbanceEnvelopeCertificationAlignment` to verify counterexample/compliant V0 profiles under both `validateDisturbanceEnvelope=true/false`; added `testDualChannelOverrideAndDegradedGateCTHRamp` (`22` tests total).
6. `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Simulation\RunCLGAV25Round2Experiments.m` (`L32-L34, L95-L106, L1492-L2002`): Added `R5_TASK1`, `R5_TASK2`, `R5_TASK3`, `R5_LEGACY`, `R5_ALL` modes.

---

## 3. Reproducible Commands & Evidence Paths (`run_id = round5_20261130`)

```powershell
# Run all Round 5 experiments + legacy 11-field regression sequentially (6-start)
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); RunCLGAV25Round2Experiments('round5_20261130', 'R5_ALL');"

# Run full 22-test CLGA suite and save log
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); diary('results_clga_v25/round5_20261130/logs/test_suite_22tests.log'); res = runtests('tests/clga_v25'); disp(table(res)); diary off; assert(all([res.Passed]));"
```

- **Test Log (`22/22 PASSED`)**: `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round5_20261130\logs\test_suite_22tests.log`
- **Legacy 11-Field Regression**: `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round5_20261130\legacy_regression\Legacy_11Field_Compatibility.csv`
- **Task 1 CSV & MATs**:
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round5_20261130\disturb_aligned\Task1_SafetyAndPacketLoss_R5_Summary.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round5_20261130\disturb_aligned\N20_TPF_Occlusion_Brake_Disturb_R5.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round5_20261130\disturb_aligned\N20_TPLF_Occlusion_Brake_Disturb_R5.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round5_20261130\cth_lifecycle\N20_TPF_CTH08_Lifecycle_RealPacketLoss_R5.mat`
- **Task 2 CSVs & MAT**:
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round5_20261130\dual_channel_diag\Task2_DualChannel_Step32_Veh3_Detail.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round5_20261130\dual_channel_diag\Task2_DualChannel_Step32_Veh3_Summary.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round5_20261130\dual_channel_diag\Task2_DualChannel_Step32_Veh3.mat`
- **Task 3 CSVs & MATs**:
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round5_20261130\slowdrift_cth08\Task3_Ramp08_Unified_Comparison.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round5_20261130\slowdrift_cth08\Task3_Ramp08_Replay_And_FD_Audit.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round5_20261130\slowdrift_cth08\Task3_Veh10_Transition_DeltaU_Audit.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round5_20261130\slowdrift_cth08\Task3_Veh10_StepByStep_Profile.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round5_20261130\slowdrift_cth08\N20_TPF_SlowDrift_h08_DegradedGate_Ramp08_Fixed.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round5_20261130\slowdrift_cth08\N20_TPF_SlowDrift_h08_DegradedGate_Ramp08_Dynamic.mat`
