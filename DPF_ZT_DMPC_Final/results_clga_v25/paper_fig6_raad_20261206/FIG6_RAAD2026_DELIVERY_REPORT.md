# Standalone Fig. 6 Delivery Report: Common-Platform Comparison Against RAAD-DMPC (Gao et al., 2026)

**Date:** 2026-12-06  
**Workspace:** `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final`  
**Delivery Directory:** `results_clga_v25/paper_fig6_raad_20261206/`  
**Protection Scope:** Existing **Fig. 1–Fig. 5**, **Table I–Table III** (`results_clga_v25/paper_5fig_compact_20261205/`), and all previously tracked repository files remain **100% untouched** (`0` new tracked edits).

---

## 1. Deliverables & One-Command Reproduction

### Core Code Files (New, Isolated)
- Common-platform adapted runner: `Comparison/RAAD_2026/SimulateTPFRAADAdapted.m`
- End-to-end Fig. 6 pipeline: `Comparison/RAAD_2026/RunFig6RAADComparisonPipeline.m`
- IEEE figure renderer & readback auditor: `Figures/PlotCLGAFig6RAADComparison.m`
- Automated verification suite: `tests/raad_2026/TestRAADCommonPlatformFig6.m`

### Output Artifacts (`results_clga_v25/paper_fig6_raad_20261206/`)
- **Vector PDF (17.6 × 10.2 cm):** `figures/Fig6_RAAD2026_MechanismComparison.pdf`
- **300 DPI PNG:** `figures/Fig6_RAAD2026_MechanismComparison.png`
- **Editable MATLAB FIG:** `figures/Fig6_RAAD2026_MechanismComparison.fig`
- **Full 12-row Metrics CSV:** `tables/Table_Fig6_RAAD2026_Summary.csv`
- **Point-by-Point Figure Audit CSV:** `tables/Figure6_RAAD2026_DataChecks.csv`
- **IEEEtran LaTeX Caption Snippet:** `tables/FIGURE6_CAPTION_IEEE.tex`
- **IEEEtran Double-Column Compile Proof:** `latex_check/check_fig6_ieee.pdf`
- **Archived Datasets:** `data/N20_TPF_*.mat` (9 files; `CLGA-ZT-DMPC` `NoAttack`, `SlowDrift_Combined`, and `Formal_FDI_Mixed` read read-only from `results_clga_v25/paper_unified_20261202_platoon20/`)

### One-Command Reproduction
```matlab
addpath('C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final');
SetupPaths();
addpath('C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Comparison/RAAD_2026');
RunFig6RAADComparisonPipeline('paper_fig6_raad_20261206');
runtests('C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/tests/raad_2026/TestRAADCommonPlatformFig6.m');
```

---

## 2. Quantitative Summary (20-Vehicle TPF Common Platform)

`Original DMPC` and `RAAD-DMPC (adapted)` share the exact same 20-vehicle assumed-trajectory DMPC backbone (`PlatoonParameter_20veh_T18_Constructed.mat`, `LeaderReference`, `F = 10I`, `G = 5I`, `Q_1 = 10I`, `R = 1`, analytic-gradient `sqp`, `ShiftHeldPacket`, `ApplyOriginalAttack`) and differ **solely** in uniform weights (`1/|N_i|`) versus Gao et al. (2026) Eq. (14)–(19) stochastic-geometry channel success probability $p_{\mathrm{succ}}(d_{ij})$, packet-age $\tau_{ij}$, and distance $d_{ij}$ softmax attention weights ($[10, 4, 0.005]$, tuned solely on `NoAttack` and pure packet loss).

| Scenario | Method | `Max\|e_d\|` (m) | `Max\|e_v\|` (m/s) | `Ed_RMS` (m) | `Ed_Att_RMS` (m) | `DeltaU_RMS` (N·m) | `J_fix20` ($\times 10^{-3}$) | `MinGap` (m) | `SolverFailCnt` | `AvgW_Direct` | `AvgW_Drop` |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `NoAttack` | `Original DMPC` | 0.197 | 0.905 | 0.0185 | — | 112.56 | 1.294 | 19.80 | 0 | 0.500 | — |
| `NoAttack` | `RAAD-DMPC (adapted)` | 0.197 | 1.008 | 0.0201 | — | 113.04 | 1.308 | 19.80 | 0 | 0.569 | — |
| `NoAttack` | `CLGA-ZT-DMPC` | 0.526 | 3.388 | 0.1281 | — | 45.37 | **0.834** | 19.47 | 0 | 0.503 | — |
| `EarlyPacketLoss` | `Original DMPC` | 0.358 | 1.283 | 0.0526 | 0.0828 | 162.40 | 3.437 | 19.64 | 0 | 0.500 | 0.5000 |
| `EarlyPacketLoss` | `RAAD-DMPC (adapted)` | **0.197** | **0.838** | **0.0186** | **0.0027** | 121.72 | 1.509 | 19.80 | 0 | 0.556 | **0.0012** |
| `EarlyPacketLoss` | `CLGA-ZT-DMPC` | 0.706 | 4.171 | 0.1626 | 0.1496 | **61.06** | **1.476** | 19.29 | 0 | 0.485 | — |
| `SlowDrift_Combined` | `Original DMPC` | 3.845 | 2.815 | 0.4544 | 0.8908 | 235.54 | 9.981 | 16.15 | 41 | 0.500 | 0.5000 |
| `SlowDrift_Combined` | `RAAD-DMPC (adapted)` | 4.221 | 3.007 | 0.4753 | 0.9649 | 228.33 | 9.745 | 15.78 | 47 | 0.565 | 0.0019 |
| `SlowDrift_Combined` | `CLGA-ZT-DMPC` | **0.575** | 3.600 | **0.1505** | **0.1926** | **71.25** | **1.337** | **19.43** | **0** | 0.496 | — |
| `Formal_FDI_Mixed` | `Original DMPC` | 2.582 | 2.716 | 0.2948 | 0.5254 | 481.06 | 26.061 | 17.42 | 38 | 0.500 | — |
| `Formal_FDI_Mixed` | `RAAD-DMPC (adapted)` | 3.234 | 3.292 | 0.3908 | 0.7135 | 468.17 | 26.171 | 16.77 | 67 | 0.569 | — |
| `Formal_FDI_Mixed` | `CLGA-ZT-DMPC` | **0.653** | 3.593 | **0.1468** | **0.1749** | **63.42** | **1.305** | **19.39** | **0** | 0.472 | — |

### Key Mechanism Findings Visualized in Fig. 6
- **Panel (a) — Fairness Check (`EarlyPacketLoss`, $[0.1, 2.0)$ s):** Cumulative unified closed-loop task loss $\bar{J}_{\mathrm{fix20}}(t)$ (whose terminal value at $t = 18$ s matches Panel (d) to $< 10^{-12}$): `RAAD-DMPC (adapted)` suppresses dropped links to weight `0.0012` and cuts task loss by **56.1%** (`3.437 → 1.509 × 10⁻³`; peak spacing error `0.358 → 0.197 m`) relative to `Original DMPC`, while `CLGA-ZT-DMPC` remains **strictly lowest across the entire 0–18 s horizon** (`0.133` vs `1.504` vs `2.846` at $t = 3$ s, finishing at `1.476 × 10⁻³`).
- **Panel (b) — Edge-Weight Mechanism Contrast (`SlowDrift_Combined`):** On packet-loss edge $10\leftarrow9$ ($[4.5, 6.0)$ and $[12.0, 13.0)$ s), **both** `RAAD` and `CLGA` drop the link weight to `~0`. On zero-delay mixed-FDI edge $18\leftarrow17$ ($[8.5, 10.5)$ and $[14.0, 15.5)$ s), `RAAD` remains blind near `0.56` because $\tau = 0$ and $p_{\mathrm{succ}} \approx 0.984$, whereas `CLGA-ZT-DMPC` immediately suppresses the link to `0.034`.
- **Panel (c) — Five-Edge Zero-Delay Mixed FDI (`Formal_FDI_Mixed`):** Zero curve overlap with Fig. 1. Proximity-biased attention peaks at `3.234 m` (higher than uniform `Original DMPC`'s `2.582 m`), while `CLGA-ZT-DMPC` bounds error to `0.653 m`.
- **Panel (d) — Cross-Regime Unified Task Loss ($J_{\mathrm{fix20}}$, log scale):** Relative to `RAAD-DMPC (adapted)`, `CLGA-ZT-DMPC` lowers $J_{\mathrm{fix20}}$ by **86.3%** (`9.745 → 1.337 × 10⁻³`) on `SlowDrift_Combined` and **95.0%** (`26.171 → 1.305 × 10⁻³`) on `Formal_FDI_Mixed`, eliminating all `47` / `67` non-positive solver exits.

---

## 3. Verification Audit Log

| Check | Result |
| --- | --- |
| Fig. 6 `.fig` point-by-point readback | **PASS** — `4` panels, `0` insets, **1,846 points**, `MaxAbsDiff = 0` |
| IEEE style & typography audit | **PASS** — `0` forbidden terms, `0` non-Times axes, `0` bold objects, `0` boxed legends, `0` vertical grids, `0` style failures |
| Visual inspection of 300 DPI PNG | **PASS** — clean single-row top legend, non-overlapping `PL`/`FDI` tags, staggered non-touching bar value labels on log scale, aligned `(a)–(d)` panel labels |
| Independent 12-row CSV recomputation from raw `.mat`s | **PASS** — max diff `< 1e-12` |
| MATLAB unit tests (`TestRAADCommonPlatformFig6`) | **PASS** — **4/4** |
| MATLAB standalone RAAD tests (`TestRAADDMPCReproduction`) | **PASS** — **7/7** |
| IEEEtran `pdflatex` double-column compilation (`check_fig6_ieee.tex`) | **PASS** — 0 warnings, 0 Overfull/Underfull `\hbox` |
| Existing Fig. 1–5 & Table I–III preservation (`paper_5fig_compact_20261205/`) | **PASS** — all timestamps (`2026/12/5`) and sizes 100% unchanged; `0` new tracked file edits |
