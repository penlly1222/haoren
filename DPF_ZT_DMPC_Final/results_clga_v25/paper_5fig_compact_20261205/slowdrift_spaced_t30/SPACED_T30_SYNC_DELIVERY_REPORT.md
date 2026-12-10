# Synchronized Two-Wave Spaced Combined-Attack (`T = 30 s`) Delivery & Verification Report

**Date:** 2026-12-07  
**Workspace:** `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final`  
**Backup of Pre-Update Outputs:** `results_clga_v25/backup_before_spaced_t30_20261207/`  
**New Simulation Archive (`13` runs):** `results_clga_v25/paper_5fig_compact_20261205/slowdrift_spaced_t30/`

---

## 1. Spaced Two-Wave Schedule (`T = 30.0 s`, Strictly $\le 30$ s)

Preserves the exact 4 attacked edges, attack types, intensities, and pulse durations of `SlowDrift_Combined`, shifting Wave 2 by $+6.5$ s so the platoon achieves a clean synchronized steady-state plateau between waves and at the end:

| Edge | Attack Type | Wave 1 (Unchanged) | Wave 2 (Shifted $+6.5$ s) |
| --- | --- | --- | --- |
| `6←4` | Slow drift (`SD`) | `[2.5, 5.5)` s | `[17.5, 20.0)` s |
| `10←9` | Packet loss (`PL`) | `[4.5, 6.0)` s | `[18.5, 19.5)` s |
| `14←12` | Slow drift (`SD`) | `[6.5, 9.5)` s | `[20.0, 22.5)` s |
| `18←17` | Mixed FDI (`FDI`) | `[8.5, 10.5)` s | `[20.5, 22.0)` s |

- **Exact Active Intervals by Attack Class (color-coded translucent bands in Fig. 1, legend-indexed, zero unattacked gaps filled):** `FDI` `[2.5, 5.5)`, `[6.5, 10.5)`, `[17.5, 22.5)` s (soft lavender, combining slow-drift and mixed FDI detailed in Table II); `Packet loss` `[4.5, 6.0)`, `[18.5, 19.5)` s (warm amber); union `[2.5, 6.0)`, `[6.5, 10.5)`, `[17.5, 22.5)` s.
- **Middle Synchronized Steady-State Window:** `[10.5, 17.5)` s (**7.0 s** completely attack-free).
- **Final Stabilization Plateau:** `[22.5, 30.0]` s (**7.5 s** completely attack-free).
- **Wave-1 Causal Prefix Identity (`t ∈ [0, 10.9] s`):** Max diff = **`0`** across all 11 matched runs against original archives.

---

## 2. Synchronized Quantitative Summary (`SpacedSlowDrift_T30_Audit.csv`)

| Topology | Group / Method | Peak `Ed` (m) | Peak `Ev_loc` (m/s) | `Ed_RMS_Att` (m) | `Ed_RMS_Hlt` (m) | `Ev_Local_RMS` (m/s) | `J_fix20` ($\times 10^{-3}$) | Middle Steady `Ed / Ev_loc` (`15.5–17.5 s`) | Final Steady `Ed / Ev_loc` (`28–30 s`) | Solver Fails |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- | --- | ---: |
| `TPF` | `Orig.` (`SimulateTPF`) | 3.744 | 2.682 | 0.586 | 0.156 | 0.256 | 6.723 | `0.003 / 0.007` | `0.002 / 0.003` | 61 |
| `TPF` | `Group A` (No-DPF Fixed) | 2.205 | 1.784 | 0.375 | 0.130 | 0.186 | 3.128 | `0.030 / 0.047` | `0.072 / 0.139` | 0 |
| `TPF` | `Group B` (No-DPF CLGA) | 2.042 | 1.665 | 0.331 | 0.129 | 0.178 | 3.000 | `0.034 / 0.050` | `0.063 / 0.112` | 0 |
| `TPF` | `Group C` (Fixed auth.) | 0.597 | 0.565 | 0.158 | 0.112 | 0.114 | 0.904 | `0.048 / 0.115` | `0.066 / 0.130` | 0 |
| `TPF` | **`Group D` (`CLGA-ZT-DMPC`)** | **0.575** | **0.563** | **0.151** | **0.108** | **0.109** | **0.813 (-10.0% vs C)** | `0.040 / 0.091` | `0.046 / 0.087` | **0** |
| `TPF` | `RAAD-DMPC (adapted)` (Fig. 6) | 4.221 | 2.894 | 0.754 | 0.175 | 0.258 | 6.273 | `0.018 / 0.039` | `0.004 / 0.018` | 46 |
| `TPLF` | `Orig.` (`SimulateTPLFOriginal`) | 2.484 | 1.785 | 0.379 | 0.126 | 0.178 | 3.073 | `0.002 / 0.003` | `0.001 / 0.002` | 29 |
| `TPLF` | `Group A` (No-DPF Fixed) | 1.495 | 1.091 | 0.226 | 0.069 | 0.109 | 1.680 | `0.005 / 0.015` | `0.003 / 0.002` | 0 |
| `TPLF` | `Group B` (No-DPF CLGA) | 1.536 | 1.150 | 0.215 | 0.067 | 0.108 | 1.727 | `0.005 / 0.019` | `0.004 / 0.003` | 0 |
| `TPLF` | `Group C` (Fixed auth.) | 0.292 | 0.522 | 0.059 | 0.023 | 0.032 | 0.167 | `0.001 / 0.002` | `0.001 / 0.002` | 0 |
| `TPLF` | **`Group D` (`CLGA-ZT-DMPC`)** | **0.292** | **0.522** | **0.055** | **0.022** | **0.030** | **0.151 (-9.7% vs C)** | `0.001 / 0.002` | `0.001 / 0.001` | **0** |

### Key Consistency Highlights
- **Fig. 1**: Local velocity error $E_{v,\mathrm{loc}}^{\max}$ aligned with $J_{\mathrm{fix20}}$ & Table II; translucent color-coded shading distinguishing `FDI` (soft lavender, combining slow-drift and mixed FDI) and `Packet loss` (warm amber) in a single-row 5-item centered top legend (`CLGA-ZT-DMPC`, `Fixed authorization`, `Original DMPC`, `FDI`, `Packet loss`); wide 7.0 s synchronized middle steady plateau and 7.5 s final plateau inside `T = 30 s`.
- **Fig. 2 (`6←4`, `1×3`, `17.6 × 6.2 cm`)**: Sleek left-to-right causal chain linked by vertical dotted update guides (`t = 6, 20 s`) with unified Fig. 1/6 lavender `FDI` shading and single-row 5-item legend (`CLGA-ZT-DMPC`, `Fixed authorization`, `Trust heuristic`, `FDI`, `$|\widehat{q}|\le\tau_q$`): `(a)` linear-scale discrete stems at window end times (filled markers on the 6 update windows) with physical dead-zone band $\pm\tau_q=\pm 10^{-3}$ (`+0.041`, `+0.025`; `30` windows, `6` updates, `24` dead-zone holds, `0` invalid/frozen) → `(b)` realized authorization on `[0, 1]` scale with explicit `$g_{6,4}=1$ (gate open)` (`0.50 → 0.32 → 0.20` vs Fixed `0.50` and Trust heuristic `1.00`) → `(c)` absolute V6 spacing error $|e_{d,6}|$ with rigorous `Wave 2 peak` callout (`-28% vs. Fixed`, `-52% vs. Heuristic`).
- **Fig. 6 (`CLGA-ZT-DMPC` vs. `RAAD-DMPC (adapted)`, `2×2`, `17.6 × 9.8 cm`)**: Focused 2-method comparison (blue vs. red; `Original DMPC` omitted from visual panels and cited in caption for the `-56.1%` early-PL fairness check) with unified Fig. 1 `FDI` (lavender) / `Packet loss` (amber) shading and objective annotations; `(a)` packet-loss edge `10←9` (`Weight approaches zero`), `(b)` unobservable two-hop FDI edge `6←4` matching Fig. 2 (`g_{6,4}=1`, `RAAD: ≈ 0.43` vs. `CLGA: 0.50 → 0.28`), `(c)` five-edge zero-delay mixed FDI (`RAAD: 3.23 m` vs. `CLGA: 0.65 m`), `(d)` clean 2-bar `J_fix20` across 4 regimes (raw values only, no in-plot `%` clutter; caption states `Combined` `T = 30 s` vs. other regimes `T = 18 s`, `-87.0%` on Combined, `-95.0%` on Mixed FDI).
- **Fig. 5 (`M0–M3` mechanism ablation, `1×2`, `17.6 × 6.0 cm`)**: Replaced redundant Panel (b) (`RMS(Δu)`, retained in Table I) with direct **`(b) Authorization updates`** (`0, 0, 0, 60` TPF; `0, 0, 0, 19` TPLF) alongside `(a) Unified task loss` (`J_fix20`), with factual callout `M1, M2: max|q̂| ~ 10⁻⁷ < τ_q` proving why `M2` coincides with `M0` while `M1` degrades from losing dual-channel terminal gating (`c_ter = 1`).
- **Fig. 3 (`1×3`, `17.6 × 6.7 cm`)**: Standardized terminology and precision — `(a)` tightened x-axis (`[-6.5, 19.0]`) with 2-row top legend above axis (`Estimated reachable region / Uncorrected target / Corrected target / Feasible target`) and $(p_c, v_c)$ defined in caption; `(b)` highlighted 2/6 safety overrides (`t = 0.5, 0.6 s`) with compact `Safe torque interval / Commanded torque / Applied torque` legend; `(c)` renamed to `Minimum inter-vehicle spacing` matching $\min_i d_i(k)$ and scoped honestly to three distinct stress cases.
- **Fig. 4 (`1×2`, `17.6 × 6.8 cm`)**: `(a)` added `Sign agreement: 8/8` and explicit edge counts (`S1: 4 edges`, `S2: 4 edges`); `(b)` switched to ascending perturbation axis ($10^{-5} \to 10^{-4} \to 10^{-3}$), added full 5-item legend (`Median`, `Max`, `Refined S1`, `Min–max range`, `Valid samples`) and `Valid: 23/24 (1 switch at ε = 10⁻³)`, with scope boundary (`74.3%` valid rate under TPF hard braking, Table III) stated in caption.
- **Table I, Table III, and `NoAttack`/`EarlyPacketLoss`/`Formal_FDI_Mixed`**: **100% untouched**.

---

## 3. Verification Audit Summary

- **Tables I–III independent source audit (`Table_Compact_SourceChecks.csv`)**: max diff `4.974e-13` (`< 1e-12`).
- **Point-by-point `.fig` readback audit**:
  - Fig. 1: `3,692` pts, `MaxAbsDiff = 0`, `Passed = 1`
  - Fig. 2: `1,875` pts (`3` panels), `MaxAbsDiff = 0`, `Passed = 1`
  - Fig. 3–5: `663 / 47 / 16` pts, `MaxAbsDiff = 0`, `Passed = 1`
  - Fig. 6: `1,594` pts (`4` panels), `MaxAbsDiff = 0`, `Passed = 1`
- **MATLAB unit tests**: `TestCLGAV25Round2Regressions` (`*Compact*`) **1/1 passed**; `TestRAADCommonPlatformFig6` **4/4 passed**.
- **IEEEtran `pdflatex` compilation**: both `check_fig1_ext.pdf` (Figs. 1–5) and `check_fig6_ieee.pdf` (Fig. 6) compiled cleanly with **0 warnings and 0 Overfull/Underfull `\hbox`**.
