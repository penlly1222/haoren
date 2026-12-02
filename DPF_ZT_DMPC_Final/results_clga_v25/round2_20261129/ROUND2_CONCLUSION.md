# CLGA V2.5 Round 2 Delivery Conclusion (run_id: round2_20261129)

All Round 2 outputs are stored under `results_clga_v25/round2_20261129/`.
- **Tests**: 18/18 PASS (`logs/test_suite_18tests.log`: 14 existing + 4 new Round 2 regressions).
- **Legacy 11-field compatibility**: PASS on both TPF and TPLF (`max_abs_diff = 0.000e+00`, `legacy_regression/Legacy_11Field_Compatibility.csv`).

## 1. Task 1 — TPF Complete-Revocation Stabilization
- **Unstabilized baseline (`h_fb = 0.0`)**: On 20-veh TPF (`c=0`), spacing error first amplifies downstream at `t = 1.5 s` (Veh 3), terminal projection starts `t = 5.1 s` (Veh 9), Veh 11 saturates `+3578.4 N*m` (`5.5-8.0 s`) then `-3578.4 N*m` (`>= 8.5 s`), safe set first empties at `t = 10.2 s` (Veh 11, `gap = 8.45 m`, closing speed `10.4 m/s`), first collision at `t = 11.1 s` (Veh 11, `-1.003 m`), global min gap `-46.171 m` (`t = 18.0 s`, Veh 14; 262 empty-safe-set steps). 15-veh TPF `h_fb = 0.0` also collides (`-46.171 m`, 232 empty steps).
- **Explicit CTH stabilization (`fallbackTimeHeadway = 0.8 s`, `v_nom = 20 m/s`, default `0.0`)**:
  - 15-veh & 20-veh TPF under BOTH `c = 0` and `forceCloseCommGate = true` (`gate = 0`, `c = 0.5`): `Collision = 0`, `MinSpacing = 19.803 m >= dMin (5.0 m)`, `AllStatesFinite = 1`, `SolverFail = 0`, `Proj = 0`, `SafeCnt_ProvenEmpty = 0`, `max|wRun| = 0`, `max|wTer| = 0`. CTH spacing error decays monotonically across V3-V20 (`0.26 -> 0.16 m`, `MaxEdCthAmp = 0.988`).
  - 15-veh & 20-veh TPLF `c = 0` regressions (`h_fb = 0.0` and `0.8`): `Collision = 0`, `MinSpacing = 19.803 m`, `SafeCnt_ProvenEmpty = 0`. Trade-off: `h_fb = 0.8` shifts nominal fixed-spacing `Ed_RMS` (`0.031 -> 0.193 m` on N20 TPLF), so `h_fb` stays an explicit option (default `0.0`).
  - Evidence: `revocation/Revocation_Metrics_ALL.csv` and raw MATs in `revocation/`.

## 2. Task 2 — Disturbance-Aligned Certification (N=20 `Occlusion_Brake_Disturb`)
- Configured `plantDisturbAccel(60:80) = +0.05 m/s^2` with pre-declared `egoDisturbAccelMax = 0.06 m/s^2` (`validateDisturbanceEnvelope = true`).
- **20-veh TPF**: `MinSpacing = 8.202 m`, `Collision = 0`, `SolverFail = 9` (first at `t = 11.0 s`, Veh 11, `exit = -2`, all 9 recovered via `verified_terminal_witness_backup`), `SafetyInt = 0`, statuses: `proven_nonempty = 3580`, `proven_empty = 0`, `unverified_no_lead_obs = 20`, `unproven_within_budget = 0`.
- **20-veh TPLF**: `MinSpacing = 19.233 m`, `Collision = 0`, `SolverFail = 0`, `SafetyInt = 0`, statuses: `3580 / 0 / 20 / 0`.
- **Scope**: Certified strictly within `a_dist <= 0.06 m/s^2`, `a_lead >= -6.0 m/s^2`, `dMin = 5.0 m`, `safetyHorizon = 5 (0.5 s)`, excluding the 20 occluded steps.
- Evidence: `disturb_aligned/DisturbAligned_Metrics_ALL.csv`.

## 3. Task 3 — Branch-Aware Terminal/Replay FD & Hysteresis Gate Truncation
- **S1 TPLF `(3,1)`** (`q_KKT = -0.00644136`): `eps=1e-3` (`onesided_right_branch_guard`, `AbsErr = 2.27e-6`), `eps=1e-4` (`onesided_left_branch_guard`, `AbsErr = 1.60e-5`), `eps=1e-5` (`central`, `AbsErr = 6.11e-5`). Active projection witnesses converged with `ResPos <= 1.60e-14 m`, `ResVel <= 7.11e-15 m/s`, `ResEq <= 3.24e-12 N*m`.
- **Hysteresis gate truncation/reopen**: Verified with `packetReceived = 1` and `obsAvailable = 1` throughout, `gate: 1 -> 0 -> 1`, `"gate_transition_truncated"` settlement prior to reopening at exact `startStep`, single `T_hist` update per step (`<= 1e-12`), and `ReplayCLGAWindow` `<= 1e-12`.
- Evidence: `s1_s2_branch_diag/S1_S2_Branch_Verification.csv`, `s1_s2_branch_diag/S1_S2_Projection_Witness_Scope.csv`, `logs/test_suite_18tests.log`.

## 4. Task 4 — Paired SlowDrift Ablation & Full-Path Timing
- **Paired `SlowDrift_Combined` (Dynamic `c0=0.5` vs Fixed `c=0.5`)**:
  - **TPF**: `MeanTaskLoss` `-8.99%` (`1.470e-3 -> 1.337e-3`), `Ed_RMS` `-3.48%` (`0.1559 -> 0.1505 m`), `DeltaU_RMS` `-6.53%` (`76.23 -> 71.25 N*m`), `MinGap = 19.425 m`, `Fallback = 0`. `(6,4)` cut `c: 0.5 -> 0.310 (dur) -> 0.177 (final)`; `(14,12)` cut `c: 0.5 -> 0.355 -> 0.205` despite `0%` DPF alarm during drift.
  - **TPLF**: `MeanTaskLoss` `-9.67%` (`2.778e-4 -> 2.509e-4`), `Ed_RMS` `-6.30%` (`0.0434 -> 0.0406 m`), `DeltaU_RMS` `-4.74%` (`45.34 -> 43.19 N*m`), `MinGap = 19.708 m`, `Fallback = 0`. `(6,4)` cut `c: 0.5 -> 0.409 -> 0.354`; `(14,12)` cut `c: 0.5 -> 0.346 -> 0.259`.
- **Full-Path Timing**:
  - Routine 20-veh (`SlowDrift Dynamic`, `Proj=0`): `VehStep P95 = 20.6-21.2 ms` (`Max <= 40.1 ms`, `0/3600 > 100 ms`), `KKT P95 = 1.2 ms`, `WinSettle P95 = 0.06 ms`; serial `PlatoonStep P95 = 362.2-362.6 ms` (`180/180 > 100 ms`).
  - Extreme 20-veh (`TPF Occl_Brake Aligned`, `Proj=1069`): `VehStep P95 = 321.8 ms (Max 673.1 ms, 1069/3600 > 100 ms)`, serial `PlatoonStep P95 = 3196.6 ms (Max 3497.5 ms)`. Active projection mean `265.7 ms` is **94.1% Layer 1 6-start SQP (`250.0 ms`)**, `4.9%` Step 1 (`13.0 ms`), `0.8%` Layer 2 (`2.1 ms`).
- Evidence: `slowdrift_paired/SlowDrift_Paired_Metrics_ALL.csv`, `slowdrift_paired/SlowDrift_Edge64_1412_Summary.csv`, `Round2_Timing_Breakdown_ALL.csv`.
