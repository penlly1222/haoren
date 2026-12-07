# Fig. 1 Extended Post-Attack Stabilization (`T = 30 s`) Delivery & Verification Report

**Date:** 2026-12-06  
**Workspace:** `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final`  
**Extended Tail Archive:** `results_clga_v25/paper_5fig_compact_20261205/fig1_extended_tail/`  
**Updated Figure:** `results_clga_v25/paper_5fig_compact_20261205/figures/Fig1_Platoon20_TrackingComparison.{pdf,png,fig}`

---

## 1. Objective & Design (Route 1A)
To display complete post-attack platoon stabilization without altering any attack pulse or any published `0–18 s` Table II / Fig. 2 / Fig. 6 numbers:
- Extended all six Fig. 1 trajectories (`TPF`/`TPLF` × `CLGA-ZT-DMPC`, `Fixed authorization`, `Original DMPC`) from `T = 18 s` to **`T = 30 s`** (`xticks = 0:5:30`) using the **exact same 20-vehicle parameters**, **exact same `0–16 s` `SlowDrift_Combined` attack schedule**, and **exact same `clga_options`**.
- Attack bands (`[2.5, 6.0)`, `[6.5, 10.5)`, `[11.0, 16.0) s`) now span **45%** of the horizontal axis (previously 75%), leaving a clean **14-second post-attack recovery & steady-state plateau (`[16, 30] s`)**.
- Table I–III CSVs (`2026/12/5 22:02:47`), Fig. 2–Fig. 6, and all historical archives remain completely unchanged.

---

## 2. Exact `0–18 s` Prefix Causality & Post-Attack Convergence Audit

From `Fig1_ExtendedTail_Audit.csv`:

| Topology | Method | `0–18 s` Max Diff vs. Archive | Peak `Ed` (m) | Peak `Ev` (m/s) | `Ed` at `t=18 / 24 / 30 s` (m) | `Ev` at `t=18 / 24 / 30 s` (m/s) | `MinGap` (m) | Solver Fails (`0–30 s`) |
| --- | --- | ---: | ---: | ---: | --- | --- | ---: | ---: |
| `TPF` | `CLGA-ZT-DMPC` | **0** | 0.575 | 3.600 | `0.110 / 0.012 / 0.0008` | `0.472 / 0.093 / 0.0008` | 19.425 | **0** |
| `TPF` | `Fixed authorization` | **0** | 0.597 | 3.597 | `0.131 / 0.016 / 0.0011` | `0.665 / 0.125 / 0.0010` | 19.403 | **0** |
| `TPF` | `Original DMPC` | **0** | 3.744 | 2.856 | `0.316 / 0.000 / 0.0000` | `1.096 / 0.000 / 0.0000` | 16.256 | 59 |
| `TPLF` | `CLGA-ZT-DMPC` | **0** | 0.292 | 0.564 | `0.024 / 0.000 / 0.0000` | `0.055 / 0.001 / 0.0000` | 19.708 | **0** |
| `TPLF` | `Fixed authorization` | **0** | 0.292 | 0.563 | `0.032 / 0.000 / 0.0000` | `0.074 / 0.001 / 0.0000` | 19.708 | **0** |
| `TPLF` | `Original DMPC` | **0** | 2.484 | 1.847 | `0.104 / 0.000 / 0.0000` | `0.435 / 0.000 / 0.0000` | 17.516 | 27 |

---

## 3. Revision Update (Local Inter-Vehicle Velocity Metric + Top Attack-Type Strip)
- **Fig. 1(b)(d) aligned to local inter-vehicle velocity error** $E_{v,\mathrm{loc}}^{\max}(t) = \max_i |v_{i-1}(t) - v_i(t)|$ (exact same definition as the TPF predecessor control objective, $J_{\mathrm{fix20}}$, and Table II `Ev_Local_RMS`):
  - **TPF**: `CLGA-ZT-DMPC` peak `0.563 m/s` (`RMS = 0.139`), `Fixed authorization` `0.565 m/s` (`0.144`), `Original DMPC` `2.702 m/s` (`0.331`) — **-79.2% peak / -58.0% RMS**.
  - **TPLF**: `CLGA-ZT-DMPC` peak `0.522 m/s` (`RMS = 0.039`; `< 0.211 m/s` during attacks), `Fixed authorization` `0.522 m/s` (`0.041`), `Original DMPC` `1.799 m/s` (`0.231`) — **-71.0% peak / -83.1% RMS**.
- **Top 3-track attack-type timeline strip (`SD / PL / FDI`)** added cleanly above panels `(a)` and `(b)` directly from `attack_effective_type_history` (`SD`: `[2.5,5.5)`, `[6.5,9.5)`, `[11.0,16.0)`; `PL`: `[4.5,6.0)`, `[12.0,13.0)`; `FDI`: `[8.5,10.5)`, `[14.0,15.5)`), while keeping background shading strictly neutral light gray on the exact active union `[2.5,6.0)`, `[6.5,10.5)`, `[11.0,16.0)` with zero unattacked gaps filled.

## 4. Verification Summary

- **Point-by-point `.fig` audit (`Figure5_Compact_DataChecks.csv`)**: Fig. 1 **3,688 checked points**, `MaxAbsDiff = 0`, `Panels = 4`, `Insets = 0`, all style checks `0` failures; Fig. 2–Fig. 5 all `MaxAbsDiff = 0`, `Passed = 1`.
- **Visual inspection of 300 DPI PNG**: All four subplots `(a)–(d)` clearly show decisive suppression under attacks and smooth stabilization to 0 on `16–30 s`; top `SD / PL / FDI` strip aligns cleanly with the gray intervals and never crowds the legend or axes.
- **Automated Tests**: `TestCLGAV25Round2Regressions` (`*Compact*`) passed (`CheckedPoints(1) == 3688`).
- **IEEEtran `pdflatex` Compilation**: `check_fig1_ext.pdf` compiled cleanly (0 errors, 0 warnings, 0 Overfull/Underfull `\hbox`).
- **One-Command Reproduction**:
  ```matlab
  addpath('C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final'); SetupPaths();
  RunCLGA20VehFig1ExtendedTail(30);
  PlotFigures('clga_paper_5fig_compact', 'paper_5fig_20261205', 'paper_5fig_compact_20261205', false);
  ```
