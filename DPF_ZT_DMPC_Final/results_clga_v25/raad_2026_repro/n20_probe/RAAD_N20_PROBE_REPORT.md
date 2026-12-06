# Gao et al. (2026) `RAAD-DMPC` 20-Vehicle Common-Platform Adaptation Probe Report

**Date:** 2026-12-06  
**Workspace:** `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final`  
**Probe Directory (isolated, read-only on all tracked files & archived results):**  
`results_clga_v25/raad_2026_repro/n20_probe/`

---

## 1. Executive Verdict: **GO (Strategy 2 Only)** / **NO-GO (Raw CV-Extrapolation Solver)**

We executed an isolated, three-gate fairness and feasibility probe of **Gao et al. (IEEE IoT J., 2026, `RAAD-DMPC`)** on our exact 20-vehicle TPF common platform (`PlatoonParameter_20veh_T18_Constructed.mat`, `LeaderReference`, `Ts = 0.1 s`, `Np = 20`, `T = 18 s`, `d = 20 m`, exact `BuildAttackSchedule` / `ShiftHeldPacket` / `ApplyOriginalAttack`).

| Candidate Adaptation | Gate 1: `NoAttack` Stability | Gate 2: Pure Packet Loss Beats `Original DMPC` | Gate 3: Cyber-Physical Contrast (`SlowDrift` / `Mixed FDI`) | Verdict |
| --- | --- | --- | --- | --- |
| **Strategy 1 — Raw Gao CV-Extrapolation (`SimulateRAADDMPC`)** | **FAIL** for `[250,17,2]` (`49.8 m`, crash `-25.5 m`) & `[50,5,0.05]` (`36.6 m`, `318` fails) & Zheng-scale `Q` (`30–66 m`, crash); marginal for `[10,4,0.005]` (`1.33 m`, `J = 16.92`, `13×` worse than `Original DMPC`) | **FAIL** (`J = 19.98` vs equal-weight CV `17.42`; `5.8×` worse than `Original DMPC`) | Confounded by CV-extrapolation chattering (`duRMS = 385–766 Nm`) | **NO-GO** |
| **Strategy 2 — Common-Platform Assumed-Trajectory DMPC + Gao Eq. (14)–(19) Attention (`w = [10, 4, 0.005]`)** | **PASS** (`Max\|e_d\| = 0.197 m`, `J = 1.308 × 10⁻³`, `MinGap = 19.80 m`, **`0` fails**; `equal` reduces to `Original DMPC` to 4 digits) | **STRONG PASS** (`Max\|e_d\|: 0.358 → 0.197 m` [`-45.0%`], `Ed_RMS: -64.7%`, **`J: 3.437 → 1.509 × 10⁻³` [`-56.1%`]**, `0` fails, dropped-edge weight `0.500 → 0.0012`) | **CLEAN & INSIGHTFUL** (`SlowDrift`: `Max\|e_d\| = 4.221 m`, `J = 9.745 × 10⁻³` [`7.3×` CLGA]; `Mixed FDI`: `Max\|e_d\| = 3.234 m`, `J = 26.171 × 10⁻³` [`20.0×` CLGA]; zero collisions) | **GO (Recommended)** |

**Core Conclusion:**  
A **mechanism-faithful common-platform adaptation** (`RAAD-DMPC (adapted from [Gao2026])`)—retaining our platform's assumed-trajectory DMPC backbone (`Pa, Va`, `F = 10I`, `G = 5I`, `R = 1`) while replacing uniform neighbor weights with **Gao et al.'s Eq. (14)–(19) stochastic-geometry channel-reliability (`p_succ`), packet-age (`tau`), and distance (`d`) softmax attention fusion** (`w = [10, 4, 0.005]`, tuned solely on `NoAttack`/packet-loss)—is **scientifically fair, strictly passes both Gate 1 and Gate 2, and yields a sharp, reviewer-proof physical contrast against `CLGA-ZT-DMPC`**.

---

## 2. Why Strategy 1 (Raw Gao CV-Extrapolation Solver) Fails Gate 1 & Gate 2

In `RunRAADN20Probe.m` (`RAAD_N20_Probe_Summary.csv`) and follow-up weight diagnostics, the unmodified `SimulateRAADDMPC` solver (2-second constant-velocity straight-line extrapolation of instantaneous neighbor speed `p_j(k) + Np*Ts*v_j(k) - d_ij` enforced as a hard terminal equality constraint) failed Gate 1 across almost every weight regime on 20-vehicle `NoAttack` (zero delay, zero attack, zero initial error):

| Variant (Raw `SimulateRAADDMPC`, N=20 TPF `NoAttack`) | Attention Weights `[w1, w2, w3]` | MPC Weights `(Q, R, F)` | `Max\|e_d\|` (m) | `J_fix20` (`×10⁻³`) | `MinGap` (m) | `SolverFailCnt` |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| `RAAD_Literal_250_17_2` | `[250, 17, 2]` | `diag(1e5,1e8), 1e-4, 10I` | 49.772 | 639.11 | **-25.54** (crash) | 679 |
| `RAAD_Adapted_50_5_005` | `[50, 5, 0.05]` | `diag(1e5,1e8), 1e-4, 10I` | 36.626 | 186.87 | 8.75 | 318 |
| `RAAD_Adapted_MidQ` | `[50, 5, 0.05]` | `diag(1e4,1e6), 1e-4, 10I` | 39.423 | 220.14 | 8.28 | 348 |
| `ZhengQ10F10R1_Att` | `[50, 5, 0.05]` | `10I, 1, 10I` | 58.333 | 680.54 | **-38.33** (crash) | 1121 |
| `ZhengQ10F10R1_Eq` | equal (`0.5/0.5`) | `10I, 1, 10I` | 30.007 | 284.69 | **-10.01** (crash) | 957 |
| `HighQ_Eq` | equal (`0.5/0.5`) | `diag(1e5,1e8), 1e-4, 10I` | 1.118 | 17.27 | 18.88 | 0 |
| `S1_CV_Bal_10_4_0005` | `[10, 4, 0.005]` | `diag(1e5,1e8), 1e-4, 10I` | 1.329 | 16.92 | 18.67 | 0 |

**Root Cause:**
1. Enforcing `p_i(k + Np) = p_j(k) + 2.0 v_j(k) - d_ij` as a hard terminal equality amplifies transient speed overshoots down a 20-vehicle chain (`0.53 → 0.57 → 0.86 → 1.77 → 4.84 → 9.96 → 19.20 → 36.63 m` on `NoAttack`).
2. Suppressing that amplification requires extreme velocity-pinning gain (`Q_v = 1e8, R = 1e-4`) plus near-equal weights (`w(i-1) ≈ 0.56`), which still produces severe torque chattering (`DeltaU_RMS = 385 Nm`, `J_fix20 = 16.92 × 10⁻³` — `13×` worse than `Original DMPC` on `NoAttack`) and fails Gate 2 (`19.98` vs `17.42`).

Using Strategy 1 in a paper would be scientifically unfair ("strawman baseline").

---

## 3. Strategy 2: Common-Platform Assumed-Trajectory Adaptation (`RAAD-DMPC (adapted)`)

### 3.1 Exact Formulation
On our exact 20-vehicle TPF assumed-trajectory DMPC platform (`PlatoonParameter_20veh_T18_Constructed.mat`, `VehicleDynamics` / exact analytic `RAADVehicleRollout`, shifted assumed trajectories `(Pa, Va)`, `F = 10I`, `G = 5I`, `Q_1 = 10I`, `R = 1`, `ShiftHeldPacket`, `ApplyOriginalAttack`):
- For each vehicle `i >= 2` with incoming neighbors `j ∈ N_i`, compute **Gao et al. Eq. (14)–(19)** attention weights:
  $$s_{ij}(k) = w_1 \, p_{\text{succ}}(d_{ij}(k)) - w_2 \, \tau_{ij}(k) - w_3 \, d_{ij}(k), \qquad w_{ij}(k) = \frac{\exp(s_{ij}(k))}{\sum_{l \in \mathcal{N}_i} \exp(s_{il}(k))}$$
  where `p_succ` is calibrated to Gao et al. Fig. 6 (`23 dBm`), `tau_{ij}` is the real consecutive packet-loss age (`0` when fresh), and `d_{ij} = |p_{j,\text{rx}}(k) - p_i(k)|`.
- Replace uniform neighbor coupling `G` and terminal average `1/|N_i|` with attention-weighted running coupling `(|N_i| w_{ij}) G` and terminal target `\sum_{j} w_{ij} X_{\text{comm},j}(N_p)`.
- **Exact Reduction Property:** When `w_{ij} = 1/|N_i|` (`S2_AT_Equal_OrigChk`), the formulation reduces **identically** to Zheng's `Original DMPC` (`NoAttack`: `Max|e_d| = 0.1971 m`, `Ed_RMS = 0.0185 m`, `DeltaU_RMS = 112.6 Nm`, `J_fix20 = 1.294 × 10⁻³` — matching `SimulateTPF` to 4 significant digits with `0` solver failures).

### 3.2 Gate 1 — Nominal `NoAttack` (N=20 TPF, Zero Attack & Zero Delay)

| Method | `Max\|e_d\|` (m) | `Max\|e_v\|` (m/s) | `Ed_RMS` (m) | `DeltaU_RMS` (N·m) | `J_fix20` (`×10⁻³`) | `MinGap` (m) | `SolverFailCnt` | `AvgW_DirectPred` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `CLGA-ZT-DMPC` (archive) | 0.526 | 3.388 | 0.1281 | 45.37 | 0.834 | 19.47 | 0 | — |
| `Original_DMPC` (`SimulateTPF`) | 0.197 | 0.905 | 0.0185 | 112.56 | 1.294 | 19.80 | 25 | — |
| `S2_AT_Equal_OrigChk` (`sqp`) | 0.197 | 0.905 | 0.0185 | 112.56 | 1.294 | 19.80 | 0 | 0.500 |
| `S2_AT_RAAD_250_17_2` (unscaled) | 0.550 | 2.000 | 0.0521 | 178.63 | 3.351 | 19.80 | 7 | 1.000 |
| `S2_AT_RAAD_50_5_005` | 0.265 | 1.688 | 0.0326 | 129.49 | 1.746 | 19.80 | 2 | 0.869 |
| **`S2_AT_RAAD_10_4_0005` (Recommended)** | **0.197** | **1.008** | **0.0201** | **113.04** | **1.308** | **19.80** | **0** | **0.569** |

**Gate 1 Verdict:** **PASS.** `S2_AT_RAAD_10_4_0005` is collision-free, has `0` solver failures, and matches `Original DMPC` tracking accuracy (`0.197 m`, `J = 1.308 × 10⁻³`) while preserving multi-predecessor coupling (`0.569 / 0.431`).

### 3.3 Gate 2 — Pure Communication Packet Loss (Gao's Home Turf)

Note: In our archived `N20_TPF_PacketLoss.mat`, drops begin at `t >= 2.0 s` after the `Np = 2.0 s` lookahead has already propagated the `t = 1..2 s` leader ramp across the platoon, so `ShiftHeldPacket` matches steady `22 m/s` cruise (`Original_DMPC` stays at `0.197 m` / `1.294`). To rigorously stress-test Gate 2 when held packets genuinely lag behind accelerating neighbors, `RunRAADGate2EarlyDrop.m` drops direct-predecessor links `(3<-2, 5<-4, 8<-7, 12<-11)` during the active preview/ramp propagation window `t = [0.1, 2.0) s`:

| Method (`Gate2EarlyDrop`, N=20 TPF) | `Max\|e_d\|` (m) | `Max\|e_v\|` (m/s) | `Ed_RMS` (m) | `Ev_RMS` (m/s) | `DeltaU_RMS` (N·m) | `J_fix20` (`×10⁻³`) | `SolverFailCnt` | `AvgW_DroppedEdge` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `Original_DMPC_Equal` (`w = 0.5/0.5`) | 0.358 | 1.283 | 0.0526 | 0.3013 | 162.40 | 3.437 | 0 | 0.5000 |
| `RAAD_AT_250_17_2` (unscaled) | 1.080 | 1.750 | 0.0912 | 0.2202 | 308.37 | 10.397 | 16 | 0.0999 |
| `RAAD_AT_50_5_005` | 0.205 | 1.210 | 0.0256 | 0.1360 | 133.28 | 1.823 (-47.0%) | 2 | 0.0018 |
| **`RAAD_AT_10_4_0005` (Recommended)** | **0.197 (-45.0%)** | **0.838 (-34.7%)** | **0.0186 (-64.7%)** | **0.1018 (-66.2%)** | **121.72 (-25.0%)** | **1.509 (-56.1%)** | **0** | **0.0012** |
| `S1_CV_Equal` (Gao CV) | 1.194 | 5.487 | 0.1778 | 0.8917 | 391.79 | 17.424 | 0 | 0.5000 |
| `S1_CV_RAAD_10_4_0005` (Gao CV) | 1.229 | 5.317 | 0.1642 | 0.8257 | 426.29 | 19.980 | 0 | 0.0013 |

**Gate 2 Verdict:** **STRONG PASS** for `RAAD_AT_10_4_0005` (and `RAAD_AT_50_5_005`). Under pure packet loss, `RAAD_AT_10_4_0005` suppresses the dropped edge's attention weight to `0.0012`, shifts immediately to the healthy `i-2` link, and cuts unified task loss `J_fix20` by **56.1%** (`3.437 → 1.509 × 10⁻³`) relative to `Original DMPC`, with `0` solver failures. (Notice unscaled `[250, 17, 2]` fails Gate 2 because `2 * 20 = 40` distance penalty still outweighs `17 * age` for `age = 1, 2`.)

### 3.4 Gate 3 — Cyber-Physical Attack Benchmarks (`SlowDrift_Combined` & `Formal_FDI_Mixed`, N=20 TPF)

| Scenario | Method | `Max\|e_d\|` (m) | `Ed_RMS_Att` (m) | `Ed_RMS_Hlt` (m) | `Ev_Local_RMS` (m/s) | `J_fix20` (`×10⁻³`) | `MinGap` (m) | `SolverFailCnt` |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **`SlowDrift_Combined`** | `Original DMPC` (`SimulateTPF`) | 3.744 | 0.757 | 0.202 | 0.331 | 11.310 | 16.26 | 59 |
| **`SlowDrift_Combined`** | `Original DMPC` (`sqp` equal) | 3.845 | 0.891 | 0.244 | 0.314 | 9.981 | 16.15 | 41 |
| **`SlowDrift_Combined`** | **`RAAD-DMPC (adapted, [10,4,0.005])`** | **4.221** | **0.965** | **0.223** | **0.316** | **9.745** | **15.78** | **47** |
| **`SlowDrift_Combined`** | `RAAD-DMPC (adapted, [50,5,0.05])` | 5.993 | 1.428 | 0.118 | 0.378 | 11.813 | 14.01 | 73 |
| **`SlowDrift_Combined`** | **`CLGA-ZT-DMPC` (Ours)** | **0.575** | **0.193** | **0.138** | **0.139** | **1.337** | **19.43** | **0** |
| **`Formal_FDI_Mixed`** | `Original DMPC` (`sqp` equal) | 2.582 | 0.525 | 0.154 | 0.266 | 26.061 | 17.42 | 38 |
| **`Formal_FDI_Mixed`** | **`RAAD-DMPC (adapted, [10,4,0.005])`** | **3.234** | **0.713** | **0.184** | **0.316** | **26.171** | **16.77** | **67** |
| **`Formal_FDI_Mixed`** | `RAAD-DMPC (adapted, [50,5,0.05])` | 5.117 | 0.946 | 0.292 | 0.446 | 42.735 | 14.88 | 213 |
| **`Formal_FDI_Mixed`** | **`CLGA-ZT-DMPC` (Ours)** | **0.653** | **0.175** | **0.136** | **0.146** | **1.305** | **19.39** | **0** |

**Why This Result Is Scientifically High-Value:**
1. **Clean functional separation across fault classes:** `RAAD-DMPC (adapted)` genuinely beats `Original DMPC` on pure communication packet loss (`-56.1%` task loss), proving it is a strong, non-strawman baseline.
2. **Exact structural limitation exposed:** When an attacker injects **zero-delay content-level FDI or stealthy slow drift** (`tau_{ij} = 0`) over a **short, high-reliability V2V link** (`20 m`, `p_succ ≈ 0.984`), communication-reliability/delay attention cannot detect the forgery—and on direct-predecessor attacks (`18<-17` in `SlowDrift_Combined`; `3<-2, 7<-6, 11<-10, 15<-14, 19<-18` in `Formal_FDI_Mixed`), its proximity preference (`w_{i,i-1} ≈ 0.569`) actually amplifies peak spacing error above `Original DMPC` (`4.221` vs `3.845 m`, and `3.234` vs `2.582 m`).
3. **Decisive margin for `CLGA-ZT-DMPC` without blowing up figure axes:** Compared against `RAAD-DMPC (adapted, [10,4,0.005])`, `CLGA-ZT-DMPC` reduces `Max|e_d|` by **86.4%** (`4.221 → 0.575 m`) and `J_fix20` by **86.3%** (`9.745 → 1.337 × 10⁻³`, **7.3× lower**) on `SlowDrift_Combined`, and reduces `Max|e_d|` by **79.8%** (`3.234 → 0.653 m`) and `J_fix20` by **95.0%** (`26.171 → 1.305 × 10⁻³`, **20.0× lower**) on `Formal_FDI_Mixed`, while keeping `0` solver failures (vs `47` / `67`). Moreover, `4.221 m` sits cleanly in the same visual scale as `Original DMPC` (`3.744 m`), so it can be cleanly added to **Table II** (and optionally **Fig. 1** if desired) without crushing `CLGA-ZT-DMPC`'s curve.

---

## 4. Isolation & Reproducibility Audit

- **Tracked files modified during probe:** `0` (verified via `git status --short`).
- **Protected paper archives touched:** `0` (`paper_5fig_compact_20261205/` and all earlier archives completely untouched).
- **Probe Artifacts Saved Inside Workspace (`results_clga_v25/raad_2026_repro/n20_probe/`):**
  - `RunRAADN20Probe.m` & `RAAD_N20_Probe_Summary.csv`
  - `RunRAADStrategyCompare.m` & `RAAD_StrategyCompare_Summary.csv`
  - `RunRAADGate2EarlyDrop.m` & `RAAD_Gate2EarlyDrop_Summary.csv`
  - All per-scenario `.mat` files (`N20_TPF_*`, `S1_CV_*`, `S2_AT_*`, `Gate2EarlyDrop_*`).
