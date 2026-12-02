# CLGA V2.5 Round 4 Delivery & Verification Summary (`run_id = round4_20261130`)

- **Project Root**: `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final`
- **Round 4 Archive Root**: `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round4_20261130`
- **Read-Only Baselines Preserved (Untouched)**:
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round2_20261129`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round3_20261130`
- **File Constraint Check**: **Zero** new MATLAB source or test files were added; all code, regression, and experiment updates were implemented inside existing MATLAB files. Formal comparisons strictly use the 6-start configuration (`projectionMaxStarts = 6`, `projectionLayer1EarlyStop = false`).

---

## 1. Three-Task Acceptance & Comparison Summary

| Task | Scope & Metric | Prior Round Baseline (`round2`/`round3`) | Current Round (`round4_20261130`) | Config Differences | Verdict |
|---|---|---|---|---|---|
| **Task 1a** | Custom `leaderProfileOverride` one-step position safety check (`x0(k+1)-x0(k) >= Ts*v0(k)-tol`) | Not checked (legal `-4.5 m/s²` semi-implicit `x0` bypassed check with `0.045 m` shortfall while filter reported `proven_nonempty`) | Counterexample intercepted **before** closed loop (`CLGA:V0PositionUpdateBelowSafetyBound`, reports `k=5`, deficit `0.045000 m`); length/NaN rejected; compliant Forward-Euler `x0` with identical `v0` runs with `x0` preserved verbatim and `0` V0/Ord coverage violations | Added pre-loop length/finiteness & one-step position check in `SimulateCLGAPlatoonCore.m`; added counterexample & compliant samples in `TestCLGAV25Round2Regressions` | **PASS** |
| **Task 1b** | 20-veh TPF built-in `hard_braking` + occlusion + `+0.05` vs `0.06 m/s²` (6-start) | `round3` Full6: V0 `0/176`, Ord `0/3324`, `NoLeadObs=20` (unsplit), `MinSpacing=8.3409 m`, `Collision=0`, `SolverFail=8`, `Fallback=8` (`step=105 t=10.4s Veh 9 exit=-2`) | `round4`: V0 `0/176`, Ord `0/3324`, `NoLeadObs=20` (`V0=0`, `Ord=20`), `MinSpacing=8.3409 m`, `Collision=0`, `SolverFail=8`, `Fallback=8`, `SafetyInt=0`, `Layer1EarlyStop=0` (`6` starts), first solver fail `step=105 t=10.4s Veh 9 exit=-2` (witness-recovered) | Identical 6-start config + explicit `SafeCnt_NoLeadObs_V0/Ord` split | **PASS** *(0/176 V0 & 0/3324 Ord envelope violations; 8 witness-recovered main-DMPC fallbacks match R3)* |
| **Task 1c** | 20-veh TPLF built-in `hard_braking` + occlusion + `+0.05` vs `0.06 m/s²` (6-start) | `round3`: V0 `0/176`, Ord `0/3324`, `NoLeadObs=20`, `MinSpacing=19.1542 m`, `Collision=0`, `SolverFail=0`, `Fallback=0` | `round4`: V0 `0/176`, Ord `0/3324`, `NoLeadObs=20` (`V0=0`, `Ord=20`), `MinSpacing=19.1542 m`, `Collision=0`, `SolverFail=0`, `Fallback=0`, `SafetyInt=0`, `Layer1EarlyStop=0` | Identical 6-start config + explicit `SafeCnt_NoLeadObs_V0/Ord` split | **PASS** |
| **Task 2a** | CTH-aligned learning loss (`lossUseCTHSpacing=true`) online/no-grad/replay parity & `-h*Dv_ego_next` multi-eps FD | N/A (new in Round 4) | Online grad vs no-grad diff `0`; replay loss diff `0`; 18/18 FD entries (3 windows × 2 edges × `eps={1e-3, 1e-4, 1e-5}`) `central`, `BranchChanged=0`, `EdgeGradValid=1`, `RelErr` `2.27e-7..9.82e-6` (`eps=1e-3`), `1.28e-6..2.43e-5` (`eps=1e-4`) | `lossUseCTHSpacing=true`, `h_fb=0.8 s`, `v_nom=20 m/s` | **PASS** *(gradient & replay consistency verified)* |
| **Task 2b** | 20-veh TPF `SlowDrift_Combined` (`h=0.8 s`, `c0=0.5`, 6-start) learning gain vs `h=0.8 Fixed` (`round3`: `ExtLoss_Fix20=1.1308e-3`, `DeltaU_RMS=70.66 N·m`, `Own_CTH08_Total=3.8011e-3`) | `round2` (`h=0` Dyn vs Fix): Fix20 Loss `-8.99%` (`1.4695e-3 -> 1.3374e-3`), `DeltaU_RMS` `-6.53%` (`76.23 -> 71.25 N·m`).<br>`round3` (`h=0.8 always` Dyn, Fix20 loss): Fix20 Loss `1.6555e-3` (`+46.40%`), `DeltaU_RMS` `99.39 N·m` (`+40.65%`) | **Variant 1 (`lossUseCTHSpacing=true`, `always`)**: Fix20 Loss `1.7573e-3` (**`+55.40%`**), `DeltaU_RMS` `102.15 N·m` (**`+44.55%`**), `Own_CTH08_Loss` `4.1653e-3` (**`+9.58%`** vs `h=0.8 Fixed` `3.8011e-3`), `Ed_CTH08_RMS` `1.0503 m` (vs `1.0937 m`), `UpdatedWinCnt=268`.<br>**Contingency (`fallbackCTHActivationMode="degraded_gate"`, `25/3600` veh-steps on Veh 10)**: Dynamic vs matched `DegradedGate_Fixed` improves Fix20 Loss **`-12.24%`** (`2.4623e-3 -> 2.1610e-3`) and `DeltaU_RMS` **`-9.49%`** (`115.51 -> 104.55 N·m`); **however**, vs `h=0.8 always Fixed`, still degrades **`+91.10%`** on Fix20 Loss and **`+47.95%`** on `DeltaU_RMS` | Variant 1 flips `lossUseCTHSpacing=true`; Contingency sets `fallbackCTHActivationMode="degraded_gate"`, `lossUseCTHSpacing=false`; all other weights/seed/schedule verified identical (`ConfigVerified=1`, `EvalSampleCount=3600`) | **FAIL (TPF 组合工况未通过)** — Hypothesis 1 refuted; `degraded_gate` restores matched learning gain (`-12.24%`) but step-switching `h_fb` `0↔0.8` on Veh 10 (`step=46 t=4.5s`, `|Δu|=2018.2/2012.4 N·m`) keeps absolute loss/Δu above `h=0.8 always Fixed` |
| **Task 3** | 20-veh TPF `h=0.8 s`, `enableUpdate=true`, `lifecycle_brake`, real receiver `packet_loss` `[4.0, 7.6) s` on all 37 TPF edges vs `round3` forced gate close | `round3` (`forceCloseCommGateIntervals=[4.0,7.6)`): `Delivered=1332`, `Dropped=0`, `MaxAge=0`, `Min_T_hist=0.9220`, `RecStep77_T_hist=0.9972`, `MinSpacing=17.7119 m`, `Ed_Fix20_RMS=0.6234 m`, `DeltaU_RMS=326.58 N·m`, `UpdatedWin=229`, `ViolV0=0`, `ViolOrd=0` | `round4` (real `packet_loss`, `forceClose=false`): Outage `Delivered=0`, `Dropped=1332/1332` (`36×37`), `Age=1..36` strictly increasing, `last_delivery_step` frozen at `40`, old cache never fused (`wRun=wTer=0`), `Min_T_hist=1.8403e-7`, `76/76` outage windows (`148/148` edge-windows) frozen (`gate_closed_full_window`); first recovery packet & all-37 gate reopen at `step=77 (t=7.6s)` (`stepGap=37`, obs=`evidence_sufficient`, unobs=`first_packet_no_overlap` -> step 78 `unobs_overlap_and_physics`), `RecStep77_T_hist=0.0800`; first valid learning window `steps 77..86 (t=7.6..8.5s)` (`Veh 3 W09: c=[0.5068,0.5024]->[0.4729,0.4589]`), post-recovery `189` updated windows (`356` valid / `0` invalid edge updates); `MinSpacing=18.0594 m`, `Collision=0`, `SolverFail=0`, `Fallback=0`, `DeltaU_RMS=283.64 N·m`, `ViolV0=0`, `ViolOrd=0` | Replaced `forceCloseCommGateIntervals` with real `packet_loss` schedule on all 37 TPF edges; same `h=0.8 s`, radar, learning, and `[11, 13) s` braking | **PASS** |
| **Regressions** | Full CLGA test suite + Legacy TPF/TPLF 11-field compatibility | `round3`: `20/20` tests passed; Legacy `22/22` rows `MaxAbsDiff=0` | `round4`: **`21/21` tests PASSED** (`logs/test_suite_21tests.log`); Legacy `22/22` rows `MaxAbsDiff = 0.000e+00`, `NaNPatternMatch = 1` | Added custom leader validation samples + `testCTHAlignedLossGradientFDAndDegradedGateTrigger` | **PASS** |

---

## 2. Task 2 Detailed Unified External Metrics & Failure Diagnostics

| Group | Archive | `h_fb` / Mode / Loss | `Ext_MeanTaskLoss_Fix20` | `Loss_Pos_Fix20` | `Loss_VelRel` | `Loss_DeltaU` | `Own_LearningLoss` | `Ed_CTH08_RMS` (m) | `DeltaU_RMS` (N·m) | `c_final (6,4) / (14,12)` | `UpdWin` | `ΔLoss vs h08_Fix` | `ΔDU vs h08_Fix` |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|---|---:|---:|---:|
| `h0_Fixed` | `round2` | `0 / always / Fix20` | `1.4695e-3` | `6.077e-5` | `8.309e-4` | `5.779e-4` | `1.4695e-3` | `1.6382` | `76.23` | `0.500 / 0.500` | `0` | `+29.95%` | `+7.87%` |
| `h0_Dynamic` | `round2` | `0 / always / Fix20` | `1.3374e-3` | `5.661e-5` | `7.760e-4` | `5.048e-4` | `1.3374e-3` | `1.6351` | `71.25` | `0.177 / 0.205` | `92` | `+18.27%` | `+0.83%` |
| `h08_Fixed` | `round3` | `0.8 / always / Fix20` | `1.1308e-3` | `3.202e-4` | `3.140e-4` | `4.966e-4` | `1.1308e-3` *(CTH08 total `3.8011e-3`)* | `1.0937` | `70.66` | `0.500 / 0.500` | `0` | `0.00%` | `0.00%` |
| `h08_Fix20Loss_Dyn` | `round3` | `0.8 / always / Fix20` | `1.6555e-3` | `3.101e-4` | `3.629e-4` | `9.824e-4` | `1.6555e-3` | `1.1027` | `99.39` | `0.225 / 0.414` | `219` | `+46.40%` | `+40.65%` |
| `h08_CTHLoss_Dyn` | `round4` | `0.8 / always / CTH08` | `1.7573e-3` | `3.499e-4` | `3.699e-4` | `1.0376e-3` | `4.1653e-3` *(+9.58% vs Fix CTH08)* | `1.0503` | `102.15` | `0.180 / 0.431` | `268` | `+55.40%` | `+44.55%` |
| `h08_DegradedGate_Fix` | `round4` | `0.8 / degraded_gate / Fix20` | `2.4623e-3` | `6.435e-5` | `1.071e-3` | `1.3270e-3` | `2.4623e-3` | `1.6129` | `115.51` | `0.500 / 0.500` | `0` | `+117.75%` | `+63.47%` |
| `h08_DegradedGate_Dyn` | `round4` | `0.8 / degraded_gate / Fix20` | `2.1610e-3` | `6.101e-5` | `1.013e-3` | `1.0870e-3` | `2.1610e-3` | `1.6127` | `104.55` | `0.177 / 0.177` | `105` | `+91.10%` *(`-12.24%` vs matched Fix)* | `+47.95%` *(`-9.49%` vs matched Fix)* |

**First Degradation / Transient Locations (Task 2 Unpassed Item)**:
- **Variant 1 (`h08_CTHLoss_Dynamic`)**: First `|Δu|` spike exceeding `h08_Fixed` by `> 50 N·m` occurs at **`step=32 (t=3.1 s), Veh 3`** (`|Δu| = 91.0 N·m` vs `11.1 N·m` in `h08_Fixed`), driven by window-boundary authorization updates interpolating between the fixed-20m V2V reference `Xcomm` and the `21.6 m` CTH fallback reference `Xfb` at `v = 22 m/s`, causing `Loss_DeltaU` to double (`4.966e-4 -> 1.0376e-3`).
- **Contingency (`h08_DegradedGate_Fixed/Dynamic`)**: Triggered strictly on **Veh 10** (`25/3600` veh-steps, `steps 46..60` and `121..130` when `gate_(10,9) == 0`). First transient occurs at **`step=46 (t=4.5 s), Veh 10`**: abrupt `h_fb: 0 -> 0.8 s` step switching raises `|Δu|` to **`2018.2 N·m`** (Fixed) / **`2012.4 N·m`** (Dynamic) vs `773.6 N·m` in `h08_Fixed`; subsequent `0.8 -> 0` switch-off at `step=61 (t=6.0 s)` causes `1595.6 / 1500.0 N·m` vs `81.8 N·m`, and again at `step=121 (t=12.0 s)` and `step=131 (t=13.0 s)`.

---

## 3. Modified Existing Files & Key Line Ranges

1. `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Algorithm\CLGADefaultOptions.m` (`L54, L131, L161-L164, L199-L200`): Added `fallbackCTHActivationMode` (`"always"` / `"degraded_gate"`), `lossUseCTHSpacing` (`false` default), validation assertions, and provenance metadata.
2. `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Algorithm\BuildCLGAReferences.m` (`L79-L106, L384-L385`): Implemented online `degraded_gate` CTH activation (`cthActive = (h_fb_cfg > 0) && (nIn > 0) && anyGateClosed`, `h_fb = h_fb_cfg * double(cthActive)`) and exported `ref.cthActive`, `ref.h_fb_eff`.
3. `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Algorithm\DifferentiateCLGAStep.m` (`L478-L484, L775-L787`): Aligned `eval_step_loss` and analytic `D_ell_pos` (`Dp_ind - P_next - h_loss * V_next`) when `lossUseCTHSpacing=true`.
4. `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Algorithm\ReplayCLGAWindow.m` (`L367-L379`): Recomputed `d_eff = evalNext.d_ref + h_loss * (st.X_next(2) - v_nom_loss)` per perturbed branch during closed-loop FD replay.
5. `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Simulation\SimulateCLGAPlatoonCore.m` (`L112-L183, L286-L289, L549, L595-L597, L654-L665, L781-L784, L1271-L1282`): Added pre-loop leader trajectory field/length/finiteness checks and one-step position lower-bound check `x0(k+1)-x0(k) >= Ts*v0(k)-tol` reporting first abnormal step & deficit while keeping caller `x0` untouched; aligned no-gradient `task_loss_hist` with `lossUseCTHSpacing`; persisted `comm_source_hist`, `last_delivery_step_hist`, `prev_packet_step_gap_hist`, and `cth_active_hist` in `clga_results`.
6. `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Algorithm\SummarizeCLGAExperimentMetrics.m` (`L84-L94, L167-L171, L225-L229`): Split `SafeCnt_NoLeadObs` into `SafeCnt_NoLeadObs_V0` and `SafeCnt_NoLeadObs_Ord` and added `CTH_ActiveVehSteps`.
7. `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\tests\clga_v25\TestCLGAV25Round2Regressions.m` (`L198-L266, L617-L703`): Extended `testDisturbanceEnvelopeCertificationAlignment` with Task 1 counterexample (`CLGA:V0PositionUpdateBelowSafetyBound` at `k=5`, `0.045000 m`), length/NaN rejection, and compliant Forward-Euler sample; added `testCTHAlignedLossGradientFDAndDegradedGateTrigger` covering online/no-grad/FD parity, `degraded_gate` activation, and real receiver-side `packet_loss` + step-gap recovery.
8. `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\Simulation\RunCLGAV25Round2Experiments.m` (`L82-L93, L889-L1479`): Added `R4_TASK1`, `R4_TASK2`, `R4_TASK3`, `R4_LEGACY`, and `R4_ALL` modes implementing all three Round 4 benchmarks and audit CSV exports.

---

## 4. Reproducible Commands & Result Paths

```powershell
# Run all Round 4 experiments sequentially under run_id = round4_20261130
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); RunCLGAV25Round2Experiments('round4_20261130', 'R4_ALL');"

# Or run individual stages used in this delivery:
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); RunCLGAV25Round2Experiments('round4_20261130', 'R4_TASK1');"
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); RunCLGAV25Round2Experiments('round4_20261130', 'R4_TASK2');"
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); RunCLGAV25Round2Experiments('round4_20261130', 'R4_TASK3');"
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); RunCLGAV25Round2Experiments('round4_20261130', 'R4_LEGACY');"

# Run full 21-test CLGA suite and save log
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); diary('results_clga_v25/round4_20261130/logs/test_suite_21tests.log'); res = runtests('tests/clga_v25'); disp(table(res)); diary off; assert(all([res.Passed]));"
```

### Key Artifacts (`run_id = round4_20261130`)
- **Test Log (21/21 PASSED)**: `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round4_20261130\logs\test_suite_21tests.log`
- **Legacy 11-Field Regression**: `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round4_20261130\legacy_regression\Legacy_11Field_Compatibility.csv`
- **Task 1 (Hard Braking, 6-Start)**:
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round4_20261130\disturb_aligned\Task1_HardBrake_R4_Summary.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round4_20261130\disturb_aligned\N20_TPF_Occlusion_Brake_Disturb_R4.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round4_20261130\disturb_aligned\N20_TPLF_Occlusion_Brake_Disturb_R4.mat`
- **Task 2 (TPF 0.8 s CTH Diagnosis)**:
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round4_20261130\slowdrift_cth08\Task2_TPF_CTH_Diagnosis_Comparison.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round4_20261130\slowdrift_cth08\Task2_CTHLoss_FD_Verification.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round4_20261130\slowdrift_cth08\Task2_DegradedGate_Activation_Audit.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round4_20261130\slowdrift_cth08\N20_TPF_SlowDrift_h08_CTHLoss_Dynamic.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round4_20261130\slowdrift_cth08\N20_TPF_SlowDrift_h08_DegradedGate_Fixed.mat`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round4_20261130\slowdrift_cth08\N20_TPF_SlowDrift_h08_DegradedGate_Dynamic.mat`
- **Task 3 (Real Receiver-Side Packet Loss & Recovery)**:
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round4_20261130\cth_lifecycle\Task3_RealPacketLoss_PhaseSummary.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round4_20261130\cth_lifecycle\Task3_RealPacketLoss_WindowAndRecoveryAudit.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round4_20261130\cth_lifecycle\Task3_RealPacketLoss_vs_R3ForcedGate.csv`
  - `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\round4_20261130\cth_lifecycle\N20_TPF_CTH08_Lifecycle_RealPacketLoss.mat`
