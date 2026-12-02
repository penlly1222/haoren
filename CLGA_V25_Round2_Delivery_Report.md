# CLGA V2.5 Round 2 Delivery Conclusion (`run_id: round2_20261129`)

> [!IMPORTANT]
> All Round 2 outputs are preserved in an isolated directory [results_clga_v25/round2_20261129](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129) without altering prior runs or frozen 15-vehicle baselines. All **18 / 18 MATLAB tests** (14 existing + 4 new Round 2 regressions) pass ([test_suite_18tests.log](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/logs/test_suite_18tests.log)), and legacy 11-field compatibility passes with **`max_abs_diff = 0.000e+00`** on both TPF and TPLF ([Legacy_11Field_Compatibility.csv](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/legacy_regression/Legacy_11Field_Compatibility.csv)).

---

## 1. Executive Conclusions by Task (with Commands, Configs & Applicability Bounds)

### Task 1 — TPF Complete-Revocation Root Cause & CTH Local Stabilization
- **Failure Cascade Diagnosis (`N20_TPF_Revoke_c0_h00`, `h_fb = 0.0`, `c = 0`, `enableUpdate = false`)**:
  - Leader V0 accelerates `20 → 22 m/s` on `t ∈ [1.0, 2.0] s`. Unpinned vehicles (`V3–V20`, `Q = 0`) tracking constant-spacing radar fallback (`d = 20 m`) without V2V preview are string-unstable: spacing error first amplifies downstream (`> 0.25 m`) at **`t = 1.5 s` (step 16, Veh 3: `0.223 → 0.295 m`)**; peak velocity error grows exponentially (`V3: 1.01 → V8: 6.22 → V11: 18.08 → V12: 31.00 m/s`).
  - Terminal projection first activates at **`t = 5.1 s` (Veh 9)** and **`5.8 s` (Veh 10, 11)**. Chasing Veh 10's speed surge (`32.28 m/s`), Veh 11 saturates full throttle (`uCmd = uApp = +3578.4 N·m`) on `t = 5.5–8.0 s` (`v_11 → 34.92 m/s`). Once Veh 10 hard-brakes, Veh 11 already commands full braking (`-3578.4 N·m`) from `t = 8.5 s` onward.
  - Because `safetyHorizon = 5 (0.5 s)` checks 0.5 s ahead, `FilterCLGAInput` switches abruptly from `proven_nonempty` at `t = 10.1 s` (`gap = 9.49 m`) to **first `proven_empty` at `t = 10.2 s` (step 103, Veh 11: `gap = 8.45 m`, closing speed `10.4 m/s`)**, leading to **first collision at `t = 11.1 s` (step 112, Veh 11, `gap = -1.003 m`)** and global minimum gap **`-46.171 m` at `t = 18.0 s` (Veh 14)** (`262` empty-safe-set vehicle-steps total; 15-veh `h_fb = 0.0` also collides with `-46.171 m`, `232` empty steps).
- **Explicit Local Stabilization Option (`fallbackTimeHeadway = 0.8 s`, `fallbackNominalSpeed = 20.0 m/s`, default `0.0` preserved)**:
  - Introduces linear Constant Time-Headway (CTH) fallback operator $E_{\text{cth}} = \begin{bmatrix} 1 & h_{\text{fb}} \\ 0 & 1 \end{bmatrix}$:
    - **Running cost**: $e_{\text{fb}, s} = E_{\text{cth}} y_s - [p_{\text{base}, s} + h_{\text{fb}} v_{\text{nom}},\; v_{\text{obs}}]$, remaining quadratic in $y_s$ with exact analytical gradient, Hessian $E_{\text{cth}}^\top Q_{\text{fb}} E_{\text{cth}}$, and Eq. (11) mixed partial (verified against closed-loop multi-eps FD in `TestCLGAV25Round2Regressions`).
    - **Terminal anchor**: $y_{\text{fb}, T} = [p_{\text{base}}(N_p) - h_{\text{fb}}(v_{\text{obs}} - v_{\text{nom}}),\; v_{\text{obs}}]$.
    - **Evaluation error & sensitivities**: Physical task loss benchmark keeps nominal spacing `d = 20 m` unchanged (steady-state headway shift $+h_{\text{fb}}(v - v_{\text{nom}}) = +1.6\text{ m}$ at `22 m/s`, shifting `N20 TPF` nominal `Ed_RMS` to `1.063 m` while CTH spacing error decays monotonically across `V3–V20`: `0.26 → 0.16 m`, `MaxEdCthAmp = 0.988 < 1`).
- **Acceptance Results** ([Revocation_Metrics_ALL.csv](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/revocation/Revocation_Metrics_ALL.csv)):

| Case | N | `h_fb` | `c0` | `gate=0` | `MinSpacing` (m) | Coll | `SolverFail` | `Proj` | `SafeEmpty` | `max|wRun|,|wTer|` | Finite |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `N15_TPF_Revoke_c0_h00` | 15 | 0.0 | 0.0 | 0 | **-46.171** | **1** | 4 | 707 | 232 | `0, 0` | 1 |
| `N15_TPF_Revoke_c0_h08` | 15 | 0.8 | 0.0 | 0 | **19.803** | **0** | 0 | 0 | **0** | `0, 0` | 1 |
| `N15_TPF_Revoke_gate0_h08` | 15 | 0.8 | 0.5 | 1 | **19.803** | **0** | 0 | 0 | **0** | `0, 0` | 1 |
| `N20_TPF_Revoke_c0_h00` | 20 | 0.0 | 0.0 | 0 | **-46.171** | **1** | 15 | 1157 | 262 | `0, 0` | 1 |
| `N20_TPF_Revoke_c0_h08` | 20 | 0.8 | 0.0 | 0 | **19.803** | **0** | 0 | 0 | **0** | `0, 0` | 1 |
| `N20_TPF_Revoke_gate0_h08` | 20 | 0.8 | 0.5 | 1 | **19.803** | **0** | 0 | 0 | **0** | `0, 0` | 1 |
| `N15_TPLF_Revoke_c0_h00` | 15 | 0.0 | 0.0 | 0 | **19.803** | **0** | 0 | 0 | **0** | `0, 0` | 1 |
| `N15_TPLF_Revoke_c0_h08` | 15 | 0.8 | 0.0 | 0 | **19.803** | **0** | 0 | 0 | **0** | `0, 0` | 1 |
| `N20_TPLF_Revoke_c0_h00` | 20 | 0.0 | 0.0 | 0 | **19.803** | **0** | 0 | 0 | **0** | `0, 0` | 1 |
| `N20_TPLF_Revoke_c0_h08` | 20 | 0.8 | 0.0 | 0 | **19.803** | **0** | 0 | 0 | **0** | `0, 0` | 1 |

- **Scope boundary**: Default `h_fb = 0.0` remains string-unstable under complete TPF revocation; CTH stabilization requires explicit `fallbackTimeHeadway = 0.8` (which introduces a `0.8*(v - 20)` headway offset relative to fixed-spacing `d = 20 m`, raising TPLF `c=0` `Ed_RMS` from `0.031 → 0.193 m`).

### Task 2 — Aligned Disturbance Certification (`Occlusion_Brake_Disturb`, N = 20)
- **Configuration**: Injected `plantDisturbAccel(60:80) = +0.05 m/s²`, **pre-declared `egoDisturbAccelMax = 0.06 m/s²`** verified online by `validateDisturbanceEnvelope = true` (`CLGA:DisturbanceExceedsSafetyBound` tested on `0.05 > 0.0`), `dMin = 5.0 m`, `safetyHorizon = 5 (0.5 s)`, `leadWorstBrake = -6.0 m/s²`, occlusion on `8←7` (`[3.5, 4.5) s`) and `16←15` (`[8.0, 9.0) s`).
- **Results** ([DisturbAligned_Metrics_ALL.csv](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/disturb_aligned/DisturbAligned_Metrics_ALL.csv)):

| Case | `MinSpacing` (m) | Coll | `SolverFail` | `SafetyInt` | `proven_nonempty` | `proven_empty` | `no_lead_obs` | `unproven_budget` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `N20_TPF_Occlusion_Brake_Disturb_Aligned` | **8.202** | **0** | 9* | 0 | **3580** | **0** | **20** | **0** |
| `N20_TPLF_Occlusion_Brake_Disturb_Aligned` | **19.233** | **0** | 0 | 0 | **3580** | **0** | **20** | **0** |

- *Unmet/qualified item (`TPF SolverFail = 9`)*: First occurs at **`step = 111 (t = 11.0 s), Veh 11, exit = -2`** (subsequently steps `112–177`, Veh `11, 12, 14, 16, 17`, all on active boundary projections `projAct = 1`). All 9 were seamlessly recovered by `verified_terminal_witness_backup` (`WitnessValidRate = 1.0`, `proven_nonempty`, `MinSpacing = 8.202 m >= 5.0 m`).
- **Safety applicability bound**: Safety certification holds strictly for forward disturbance `a_dist <= 0.06 m/s²`, worst-case lead braking `a_lead >= -6.0 m/s²`, and horizon `N_s = 5 (0.5 s)`, and excludes the **20 occluded vehicle-steps** explicitly labeled `unverified_no_lead_obs`.

### Task 3 — Branch-Aware Terminal/Replay FD & Actual-Gate Hysteresis Truncation
- **Branch-Aware FD (`DifferentiateCLGAStep.m`, `ProjectCLGATerminal.m`, `ReplayCLGAWindow.m`)**:
  - `ProjectCLGATerminal` separates `reachable_exact|P0` from `projected_active|P1` (excluding non-unique 20-D witness `U_wit` active-set jitter). `DifferentiateCLGAStep` verifies `P0/P1` branch match AND right/left directional slope consistency across `(epsT, 0.5*epsT)`: uses central FD on matching stable branches, multi-step-verified one-sided direction with sign tag (`±1`) on switches, freezes with explicit reason (`terminal_kink_direction_ambiguous` / `terminal_branch_switch_unverified` / `onesided_*_inconsistent_with_*`) when unreliable or misaligned with intended update direction, and preserves right-sided `c = 0` soft recovery.
  - **S1/S2 Verification** ([S1_S2_Branch_Verification.csv](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/s1_s2_branch_diag/S1_S2_Branch_Verification.csv), [S1_S2_Projection_Witness_Scope.csv](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/s1_s2_branch_diag/S1_S2_Projection_Witness_Scope.csv)):
    - **S1 TPLF edge `(3,1)`** (`q_KKT = -0.00644136`): `eps = 1e-3` → `onesided_right_branch_guard` (`BranchChangedMinus = 1`, `AbsErr = 2.27e-6`); `eps = 1e-4` → `onesided_left_branch_guard` (`BranchChangedPlus = 1`, `AbsErr = 1.60e-5`); `eps = 1e-5` → `central` (`BranchChanged = 0`, `AbsErr = 6.11e-5`).
    - All other S1 edges stayed `central` with `AbsErr ∈ [5.13e-8, 3.24e-5]`. S2 TPF/TPLF `(3,1)` honestly flagged main-DMPC active-set switches at `eps = 1e-3` and stayed `central` at `1e-4, 1e-5` with `AbsErr ∈ [1.85e-6, 2.16e-5]`.
    - **Projection numerical verification scope**: All active S1/S2 witnesses solved with `Layer1Status = projected_exact_2d`, `Layer2Status = layer2_converged`, `ResPos <= 1.60e-14 m`, `ResVel <= 7.11e-15 m/s`, `ResEq <= 3.24e-12 N·m` (validating numerical feasibility well inside `1e-4` tolerances).
- **Actual-Gate Hysteresis Truncation & Single `T_hist` Advance (`EvaluateCLGAEdgeDPF.m`, `SimulateCLGAPlatoonCore.m`)**:
  - `EvaluateCLGAEdgeDPF` runs once per step before window-boundary evaluation and passes `preEvalDPF` into `StepCLGAVehicle`/`BuildCLGAReferences`. Actual post-DPF `gate` transitions trigger `"gate_transition_truncated"` settlement before opening the new window at `startStep = step` with new `cBefore = prev.cAfter`.
  - Verified in `TestCLGAV25Round2Regressions/testHysteresisGateTruncationReopenAndSingleTrustAdvance`: steady `packetReceived = 1`, unchanged `obsAvailable = 1`, hysteresis `gate: 1 → 0 → 1`, exact `startStep`/`"gate_transition_truncated"`, new-window `c` applied on reopen step, single `T_hist` advance verified to `<= 1e-12`, and `ReplayCLGAWindow` `conditionalLoss` matched to `<= 1e-12`.

### Task 4 — Paired 20-veh `SlowDrift_Combined` Ablation & Full-Path Real-Time Timing
- **Paired Learning Gain (`Dynamic c0 = 0.5` vs `Fixed c = 0.5`, identical params, scenario, `radarSeed = 202601`, weights)** ([SlowDrift_Paired_Metrics_ALL.csv](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/slowdrift_paired/SlowDrift_Paired_Metrics_ALL.csv), [SlowDrift_Edge64_1412_Summary.csv](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/slowdrift_paired/SlowDrift_Edge64_1412_Summary.csv)):

| Case | `MeanTaskLoss` | `Ed_RMS` (m) | `Ev_RMS` (m/s) | `DeltaU_RMS` (N·m) | `MinGap` (m) | `Fallback` | `UpdWin` | `(6,4)` `c`: init→dur→final | `(14,12)` `c`: init→dur→final |
|---|---:|---:|---:|---:|---:|---:|---:|---|---|
| `TPF Fixed (c=0.5)` | `1.470e-3` | 0.1559 | 0.8084 | 76.23 | 19.403 | 0 | 0 | `0.500 → 0.500 → 0.500` | `0.500 → 0.500 → 0.500` |
| `TPF Dynamic (c0=0.5)` | **`1.337e-3` (-9.0%)** | **0.1505 (-3.5%)** | **0.8003 (-1.0%)** | **71.25 (-6.5%)** | **19.425** | 0 | 92 | **`0.500 → 0.310 → 0.177`** (6 upd) | **`0.500 → 0.355 → 0.205`** (8 upd) |
| `TPLF Fixed (c=0.5)` | `2.778e-4` | 0.0434 | 0.1175 | 45.34 | 19.708 | 0 | 0 | `0.500 → 0.500 → 0.500` | `0.500 → 0.500 → 0.500` |
| `TPLF Dynamic (c0=0.5)` | **`2.509e-4` (-9.7%)** | **0.0406 (-6.3%)** | **0.1168 (-0.6%)** | **43.19 (-4.7%)** | **19.708** | 0 | 22 | **`0.500 → 0.409 → 0.354`** (4 upd) | **`0.500 → 0.346 → 0.259`** (3 upd) |

  - On both `(6,4)` and `(14,12)` during active drift, `GateOpenRate = 100%` and DPF `AlarmRate_During = 0%` (`LamRun_Min >= 0.984`); post-drift DPF alarms (`21.7%` on `(6,4)`, `47.6%` on `(14,12)`) only occur at drift step-off. Dynamic authorization uniquely learns from closed-loop task loss to suppress both unobservable slow-drift edges while drift is active. *Paper framing*: **Dynamic vs Fixed (`c = 0.5`)** quantifies online learning gain; **CLGA V2.5 vs Legacy DPF** quantifies full-architecture difference.
- **Full-Path Timing Breakdown & Bottleneck** ([Round2_Timing_Breakdown_ALL.csv](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/Round2_Timing_Breakdown_ALL.csv)):

| 20-veh Scenario | `ProjCnt` | `VehStep` P95 / Max (ms) | `Veh > 100ms` | `Proj` P95 / Max (ms) | `DMPC` P95 | `KKT` P95 / Max | `WinSettle` P95 / Max | Serial `PlatoonStep` P95 / Max (ms) | `Platoon > 100ms` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `TPF SlowDrift Dynamic` | 0 | **21.2 / 40.1** | **0 / 3600** | 4.6 / 10.0 | 14.8 | 1.2 / 2.2 | 0.06 / 0.93 | 362.6 / 380.0 | 180 / 180 |
| `TPLF SlowDrift Dynamic` | 0 | **20.6 / 38.5** | **0 / 3600** | 4.5 / 9.9 | 14.3 | 1.2 / 1.7 | 0.06 / 0.87 | 362.2 / 400.7 | 180 / 180 |
| `TPLF Occl_Brake Aligned` | 0 | **24.0 / 51.5** | **0 / 3600** | 5.2 / 27.2 | 17.1 | 1.7 / 30.2 | 0.07 / 2.71 | 443.7 / 505.3 | 180 / 180 |
| `TPF Occl_Brake Aligned` | 1069 | **321.8 / 673.1** | **1069 / 3600** | **300.3 / 666.6** | 27.7 | 16.8 / 29.9 | 0.07 / 2.53 | **3196.6 / 3497.5** | 180 / 180 |

  - **Pinpointed bottleneck**: Across the `1069` active projection steps in `N20_TPF_Occlusion_Brake_Disturb_Aligned`, mean projection time is `265.7 ms`, broken down into **Step 1 = `13.0 ms` (4.9%)**, **Layer 1 6-start SQP = `250.0 ms` (94.1%)**, and **Layer 2 = `2.1 ms` (0.8%)**.
  - **Real-time scope**: Routine decentralized per-vehicle execution (`VehStep_P95 = 20.6–24.0 ms`, `Max <= 51.5 ms`, `0` violations of `Ts = 100 ms`) meets real-time with ~4× margin. Serial centralized 20-vehicle MATLAB execution (`362–444 ms` routine) and active 6-start terminal projection (`300–667 ms/veh`, `3.20 s` serial platoon) exceed `Ts = 100 ms` and require parallel per-vehicle deployment plus compiled/reduced-start Layer 1 projection for hard real-time under extreme boundary saturation.

---

## 2. Modified / Added Files & Exact Line Numbers

| File | Status | Key Round 2 Changes & Line Ranges |
|---|---|---|
| [EvaluateCLGAEdgeDPF.m](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/EvaluateCLGAEdgeDPF.m) | **Added** | L1–L278: Single-pass split DPF & gate evaluator with `forceCloseCommGate` and hysteresis support. |
| [CLGADefaultOptions.m](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/CLGADefaultOptions.m) | Modified | L52–L54 (`fallbackTimeHeadway`, `fallbackNominalSpeed`, `forceCloseCommGate`), L105 (`validateDisturbanceEnvelope`), L131–L133 (`branchSwitch*`), L166–L179 (assertions & provenance). |
| [BuildCLGAReferences.m](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/BuildCLGAReferences.m) | Modified | L1–L10 & L70–L88 (`preEvalDPF` reuse + `E_cth_mat`), L130–L145 (`Xfb`/`Xfb_ref`), L614–L623 & L705–L709 (CTH Running gradient & Eq. 11 mixed partial). |
| [ProjectCLGATerminal.m](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/ProjectCLGATerminal.m) | Modified | L164, L213, L254 (Step1/Layer1/Layer2 timing), L306–L317 (`branchSignature`: `reachable_exact\|P0` vs `projected_active\|P1`), L490 (struct init). |
| [StepCLGAVehicle.m](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/StepCLGAVehicle.m) | Modified | L1–L20 & L46–L55 (optional 13th arg `preEvalDPF`), fine-grained `timing` struct (`ref/projStep1/projLayer1/projLayer2/dmpc/safety`). |
| [DifferentiateCLGAStep.m](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/DifferentiateCLGAStep.m) | Modified | L124–L249 (branch-aware multi-step terminal FD, slope consistency, one-sided sign/freeze, `c=0` right recovery), exact CTH `E_cth` Hessian & `eval_gradL_direct`. |
| [ReplayCLGAWindow.m](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/ReplayCLGAWindow.m) | Modified | L106–L207 (branch-aware multi-eps Replay FD), L224–L267 (`winOneSidedSign`), L378–L382 (`branchSignature`), L527–L578 (one-sided direction compatibility check). |
| [SimulateCLGAPlatoonCore.m](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateCLGAPlatoonCore.m) | Modified | L84–L91 (Task 2 disturbance-envelope assertion), L245–L252 & L416–L421 & L706–L713 (fine-grained timing), L326–L387 (single-pass DPF + actual-`gate` truncation `"gate_transition_truncated"`), L1052–L1137 (one-sided settlement guard). |
| [SummarizeCLGAExperimentMetrics.m](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/SummarizeCLGAExperimentMetrics.m) | Modified | L58–L115 & L155–L195 & L262–L288 (4-status safety counts, component timing P95/Max, `PlatoonSteps_Over_Ts`). |
| [TestCLGAV25Section3Acceptance.m](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/tests/clga_v25/TestCLGAV25Section3Acceptance.m) | Modified | L139–L154 (central vs O(eps) branch-guarded S2 check), L239–L241 (`s4c` `egoDisturbAccelMax = 0.5`). |
| [TestCLGAV25Round2Regressions.m](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/tests/clga_v25/TestCLGAV25Round2Regressions.m) | **Added** | L1–L350: 4 Round 2 regressions (CTH KKT-vs-FD & revocation, disturbance guard, branch-aware terminal/S1 `(3,1)`/recovery, hysteresis gate truncation & single `T_hist`). |
| [RunCLGAV25Round2Experiments.m](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/RunCLGAV25Round2Experiments.m) | **Added** | L1–L490: Reproducible Round 2 batch runner (`TPF`, `TPLF`, `DIAG`, `MERGE`, `ALL`). |

---

## 3. Reproducible Commands & Result Paths

```powershell
# 1. Full 18-test verification suite (14 existing + 4 Round 2 regressions)
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); diary('results_clga_v25/round2_20261129/logs/test_suite_18tests.log'); res = runtests('tests/clga_v25'); disp(table(res)); diary off; assert(all([res.Passed]));"

# 2. Full Round 2 experiment suites + S1/S2 diagnostics + legacy 11-field regression + unified CSV merge
& 'D:\matlabware\bin\matlab.exe' -batch "cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final'); addpath(genpath(pwd)); RunCLGAV25Round2Experiments('round2_20261129', 'ALL');"
```

- **Test log (18/18 PASS)**: [test_suite_18tests.log](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/logs/test_suite_18tests.log)
- **Legacy 11-field compatibility (`0.000e+00`)**: [Legacy_11Field_Compatibility.csv](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/legacy_regression/Legacy_11Field_Compatibility.csv)
- **Task 1 Revocation MATs & CSV**: [Revocation_Metrics_ALL.csv](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/revocation/Revocation_Metrics_ALL.csv)
- **Task 2 Disturbance-Aligned MATs & CSV**: [DisturbAligned_Metrics_ALL.csv](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/disturb_aligned/DisturbAligned_Metrics_ALL.csv)
- **Task 3 S1/S2 Branch & Witness CSVs**: [S1_S2_Branch_Verification.csv](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/s1_s2_branch_diag/S1_S2_Branch_Verification.csv), [S1_S2_Projection_Witness_Scope.csv](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/s1_s2_branch_diag/S1_S2_Projection_Witness_Scope.csv)
- **Task 4 Paired SlowDrift & Timing CSVs**: [SlowDrift_Paired_Metrics_ALL.csv](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/slowdrift_paired/SlowDrift_Paired_Metrics_ALL.csv), [SlowDrift_Edge64_1412_Summary.csv](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/slowdrift_paired/SlowDrift_Edge64_1412_Summary.csv), [Round2_Timing_Breakdown_ALL.csv](file:///C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/results_clga_v25/round2_20261129/Round2_Timing_Breakdown_ALL.csv)
