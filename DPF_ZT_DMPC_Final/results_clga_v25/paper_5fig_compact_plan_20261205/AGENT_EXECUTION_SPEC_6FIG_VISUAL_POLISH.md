# Agent Execution Specification: Six-Figure IEEE Visual Clarity & Narrative Polish (Zero Re-Simulation)

## 1. Mission & Strict Boundaries
Upgrade the visual clarity, semantic self-readability, and narrative focus of all six paper figures (**Fig. 1–Fig. 5** in `results_clga_v25/paper_5fig_compact_20261205/figures/` and **Fig. 6** in `results_clga_v25/paper_fig6_raad_20261206/figures/`) **strictly without changing any simulation data, archived `.mat` files, or numerical tables (Table I–III & Table_Fig6)**.

### Hard Constraints (Must Not Violate)
1. **Zero simulation reruns**: Read existing archived `.mat` and `.csv` files read-only. Do NOT modify any simulation code under `Simulation/`, `Algorithm/`, `Attack/`, or `Comparison/RAAD_2026/SimulateTPFRAADAdapted.m`.
2. **Zero table numerical changes**: Do NOT modify `Table1_Benchmark_And_Ablation.csv`, `Table2_20Veh_Attack_And_ABCD.csv`, `Table3_Verification_Safety_Timing.csv`, `Table_Fig6_RAAD2026_Summary.csv`, or `Figures/ExportCLGACompactTables.m`.
3. **Allowed code modifications ONLY**:
   - `Figures/PlotCLGAZTDMPCPaperCompact.m` (Fig. 1–Fig. 5 visual polish)
   - `Figures/PlotCLGAFig6RAADComparison.m` (Fig. 6 refactor to focused `1×3` layout — Route 6B)
   - `Comparison/RAAD_2026/RunFig6RAADComparisonPipeline.m` (only `write_caption_tex` updated for 3-panel Fig. 6 `(a)–(c)`)
   - `tests/raad_2026/TestRAADCommonPlatformFig6.m` (only updating `C.Panels` expectation from `4` to `3` while keeping all numerical, fairness, and edge-weight assertions intact)
   - `results_clga_v25/paper_5fig_compact_20261205/tables/FIGURE_CAPTIONS_IEEE.tex` (only if caption wording needs alignment with updated Fig. 5/Fig. 2 descriptions; do NOT alter any numbers)
4. **Preserve IEEE compact visual audit contract**:
   - Every figure must pass `verify_figure`: `Insets == 0`, `MaxAbsDiff == 0`, `ForbiddenTerms == 0`, `NonTimesAxes == 0`, `BoldObjects == 0`, `BoxedLegends == 0`, `VerticalGridAxes == 0`, `OtherStyleFailures == 0`, `Passed == true`.
   - **CRITICAL**: `verify_figure` enforces `isempty(a.Title.String)` on every axis and `numel(CompactPanelLetter) == panelCount`. Put ALL subplot semantic subtitles inside the `CompactPanelLetter` text object (`(a) Subtitle text`), NEVER via `title(ax, ...)`.
   - **CRITICAL**: `TestCLGAV25Round2Regressions.m` asserts `c.Panels == [4;4;3;2;2]` and `c.CheckedPoints(1) == 2220`. Do NOT add or remove plotted data series in Fig. 1.
5. **Global Output Rule**: Save all delivery/verification reports directly inside `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final\results_clga_v25\`.

---

## 2. Exact Per-Figure Modifications

### Fig. 1 (`Fig1_Platoon20_TrackingComparison`, `17.6 × 9.8 cm`, `2×2`, 4 panels)
- **Goal**: Make TPF vs. TPLF topology distinction immediately obvious without adding noisy insets or altering data.
- **Changes**:
  - Replace bare `(a)` `(b)` `(c)` `(d)` labels with concise semantic panel subtitles inside `CompactPanelLetter`:
    - `(a) TPF spacing error`
    - `(b) TPF velocity error`
    - `(c) TPLF spacing error`
    - `(d) TPLF velocity error`
  - Keep all 3 curves (`CLGA-ZT-DMPC`, `Fixed authorization`, `Original DMPC`), exact vertical scales, single-row 4-item top legend, and `CheckedPoints(1) == 2220`. Do NOT add insets or broken axes.

### Fig. 2 (`Fig2_ClosedLoopGradientAuthorization`, `16.0 × 12.6 cm`, `4×1`, 4 panels) — HIGH PRIORITY
- **Goal**: Make the 4-stage causal chain (`Injected drift → Window gradient → Authorization step-down → Tracking gain`) immediately readable at a glance.
- **Changes**:
  1. **Causal step labels**: Replace bare top-left `(a)` `(b)` `(c)` `(d)` inside each panel's `CompactPanelLetter` with:
     - `(a) Injected slow drift`
     - `(b) Window sensitivity gradient`
     - `(c) Realized authorization`
     - `(d) V6 spacing error`
     (Keep `FontSize = 8.2–8.5`, normal weight, positioned cleanly in top-left white space without touching any curve or shaded text.)
  2. **Cross-panel causal alignment guides**: Add subtle vertical dashed alignment lines (`xline`, color `[0.45 0.62 0.78]`, style `':'`, linewidth `0.75`, `'HandleVisibility', 'off'`) at the two major authorization drop timestamps **`t = 6 s` and `t = 14 s`** across panels **`(b)`, `(c)`, and `(d)`** so the reader visually tracks: *gradient exits dead-zone (blue dot in b) → authorization steps down (blue stair in c) → second-pulse spacing trough narrows (blue vs. red/gray in d)*. Register each `xline` with `check(h, {'Value'}, {tVal})` (or exclude non-data guides consistently — registering via `check` guarantees exact readback audit).
  3. **Legend placement fix**: Move `keyC` (`CLGA-ZT-DMPC`, `Fixed authorization`, `No-dir.-grad.`) OUT of the top-of-figure stack above `(a)` and place it cleanly in the gap **immediately above panel `(c)`** (adjust panel vertical positions smoothly across the `12.6 cm` height so `keyA` sits cleanly above `(a)`, `keyB` cleanly above `(b)`, `keyC` cleanly above `(c)`, with zero overlap against panel borders, ticks, or shaded regions).
  4. **Second-pulse gain callout in `(d)`**: Add one tiny, unobtrusive non-overlapping text annotation near the second-pulse trough (`t ≈ 14.2 s`) noting the reduced error trough vs. Fixed authorization (computed directly from archived `ed(:,6)` and `e0(:,6)` data, e.g., `sprintf('-%.0f\\%% vs. Fixed', 100*(1 - max(abs(ed(t>=11,6)))/max(abs(e0(t>=11,6)))))`, normal weight, `FontSize = 7.2`, IEEE blue).

### Fig. 3 (`Fig3_TerminalFeasibility_And_Safety`, `17.6 × 5.8 cm`, `1×3`, 3 panels)
- **Goal**: Make the physical meaning of each panel and its mathematical symbols self-explanatory without reading the caption.
- **Changes**:
  1. Replace bare `(a)` `(b)` `(c)` `CompactPanelLetter` labels with:
     - `(a) Terminal reachable-set projection`
     - `(b) Safety-filter torque clamping`
     - `(c) Collision-free spacing margin`
     (Adjust figure height slightly from `5.4` to `5.8 cm` and bottom margin so the wider subtitles sit cleanly with generous spacing and never collide horizontally.)
  2. Enrich purely symbolic legends in `(a)` and `(b)` with compact physical descriptors (keeping borderless legends & zero curve overlap):
     - Panel `(a)` legend (`FontSize = 7.2`):
       - `$\partial\mathcal{Y}_T(X_0)$ (reachable)`
       - `$\bar{y}_T$ (unreachable)`
       - `$y_T^\star$ (projected)`
       - `Identity (feasible)`
     - Panel `(b)` legend (`FontSize = 7.2`):
       - `Safe set`
       - `$u_3^{\mathrm{cmd}}$ (nominal)`
       - `$u_3^{\mathrm{A}}$ (safe applied)`
     - Ensure legends do not overlap the blue polygon, red projection arrow, or torque curves (verify visually on 300 DPI PNG; slightly widen x/y limits only if needed).

### Fig. 4 (`Fig4_ClosedLoopGradientVerification`, `17.6 × 6.4 cm`, `1×2`, 2 panels) — LOW PRIORITY
- **Goal**: Keep the already-strong visual design intact; merely align panel subtitle style with Fig. 1–Fig. 6.
- **Changes**:
  - Update `CompactPanelLetter` labels from `(a)` / `(b)` to:
    - `(a) KKT vs. FD magnitude and sign`
    - `(b) Step-size relative error`

### Fig. 5 (`Fig5_CoreMechanismAblation`, `17.6 × 6.0 cm`, `1×2`, 2 panels) — HIGH PRIORITY
- **Goal**: Eliminate opaque `M0–M3` abbreviations so the ablation design is understood in 2 seconds.
- **Changes**:
  1. Keep `M0` `M1` `M2` `M3` tick labels (`TickLabelInterpreter = 'latex'`) for exact cross-reference with Table I, AND add crisp centered second-line semantic descriptors directly beneath each x-tick using `text(a, k, yDesc, ...)` (`Units` in data-x / normalized-y via `'Clipping','off'`, `Times New Roman`, `FontSize = 7.0`, normal weight — avoiding MATLAB LaTeX interpreter's `\n` limitation):
     - Under `M0`: `Fixed auth.`
     - Under `M1`: `Running only`
     - Under `M2`: `No term. grad.`
     - Under `M3`: `CLGA (full)`
  2. Adjust bottom margin (`axesPos(:,2) ≈ 0.255`) so the two-line labels sit comfortably above the panel subtitles:
     - `(a) Unified task loss`
     - `(b) Control variation`
  3. Visually verify zero overlap between adjacent descriptors (`Fixed auth.`, `Running only`, `No term. grad.`, `CLGA (full)`) and panel letters.

### Fig. 6 (`Fig6_RAAD2026_MechanismComparison`, `17.6 × 6.2 cm`, `1×3`, 3 panels — Route 6B) — HIGH PRIORITY
- **Goal**: Focus the entire figure on ONE cohesive scientific story (*communication-reliability attention mitigates packet loss but is blind to zero-delay content tampering*), eliminating the scattered feel of mixing 4 disparate metrics in a `2×2` grid.
- **Layout (`1×3` horizontal three-panel IEEE double-column figure, `w = 17.6 cm`, `h = 6.2 cm`, shared top single-row legend)**:
  - **Shared top legend** (centered at `y ≈ 0.935`, borderless, 1 row, 4 items):
    `CLGA-ZT-DMPC` (blue solid), `RAAD-DMPC (adapted)` (red dashed), `Original DMPC` (gray dotted), `Fault/attack intervals` (light gray patch).
  - **Panel `(a) Link weight: PL vs. zero-delay FDI`**:
    - Same exact data from `N20_TPF_SlowDrift_Combined.mat` & `N20_TPF_SlowDrift_Combined_RAAD_Adapted.mat`: normalized running weight on `10←9` (PL: `[4.5,6.0)`, `[12.0,13.0)`) and `18←17` (FDI: `[8.5,10.5)`, `[14.0,15.5)`).
    - Keep `ylim = [0 1.08]`, crisp non-overlapping `PL` / `FDI` tags, compact 2×2 borderless legend at `'north'` (`FontSize = 6.2–6.5`, compact `ItemTokenSize = [9 5]`), `xticks = 0:6:18` (prevents crowding on narrow 1/3-width axis).
  - **Panel `(b) Zero-delay mixed FDI tracking`**:
    - Same exact data from `Formal_FDI_Mixed` (`N20_TPF_Formal_FDI_Mixed*.mat`): `E_d^{max}(t)` for `CLGA-ZT-DMPC` (`0.653 m`), `RAAD-DMPC (adapted)` (`3.234 m`), `Original DMPC` (`2.582 m`), `ylim = [0 4.0]`, `yticks = 0:1:4`, `xticks = 0:6:18`, shaded attack intervals.
  - **Panel `(c) Cross-regime unified task loss`**:
    - Same exact 4-regime log-scale grouped bar chart `J_fix20 (×10⁻³)` from `Table_Fig6_RAAD2026_Summary.csv` (`No attack`, `Early PL`, `Combined`, `Mixed FDI`), directly presenting BOTH Gate-2 pure packet-loss fairness (`Early PL`: `3.44 → 1.51` [`-56.1%`], `CLGA 1.48`) AND cyber-physical attack margins (`Combined`: `9.7 → 1.34`; `Mixed FDI`: `26.2 → 1.31`).
    - **CRITICAL visual check on 1/3-width bar panel**: Rotate or shorten x-tick labels cleanly (`No att.`, `Early PL`, `Comb.`, `FDI` at `0°` with `FontSize = 7.2`, or 2-line clean labels), ensure all 12 bar value labels (`FontSize = 5.4–5.6`, staggered vertical lift on close pairs) have **ZERO touching or clipping** on the 300 DPI PNG!
  - Update `write_caption_tex` in `Comparison/RAAD_2026/RunFig6RAADComparisonPipeline.m` to match the 3-panel structure `(a)` `(b)` `(c)` cleanly (preserving all exact numbers from `Table_Fig6_RAAD2026_Summary.csv`, zero raw code identifiers like `Formal_FDI_Mixed`).
  - Update `TestRAADCommonPlatformFig6.m`: change `testCase.verifyEqual(C.Panels, 4)` → `3` while keeping ALL Gate 1, Gate 2 (`EarlyPacketLoss` fairness + cumulative loss check), Gate 3, CSV recomputation (`< 1e-12`), and `MaxAbsDiff == 0` assertions intact.

---

## 3. Mandatory Verification & Delivery Gates

Execute ALL of the following checks after edits and include exact observed outputs in the delivery report:

1. **Regenerate Fig. 1–Fig. 5 & Audit**:
   ```matlab
   addpath('C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final'); SetupPaths();
   PlotFigures("clga_paper_5fig_compact", 'paper_5fig_20261205', 'paper_5fig_compact_20261205', false);
   ```
   - Must pass `5/5` figures: `Panels = [4;4;3;2;2]`, `Insets = 0`, `CheckedPoints(1) == 2220`, `MaxAbsDiff == 0`, all style failure counts `== 0`.
2. **Regenerate Fig. 6 & Audit**:
   ```matlab
   addpath('C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Comparison/RAAD_2026');
   RunFig6RAADComparisonPipeline('paper_fig6_raad_20261206');
   ```
   - Must pass: `Panels == 3`, `Insets == 0`, `MaxAbsDiff == 0`, all style failure counts `== 0`.
3. **Visual Inspection of ALL 6 Regenerated 300 DPI PNGs**:
   - Inspect every single PNG (`Fig1`–`Fig6`) directly via image viewer/read tool.
   - Explicitly confirm zero text clipping, zero legend/curve collisions, zero touching bar labels in Fig. 5 & Fig. 6(c), aligned panel subtitles, and crisp causal guide alignment in Fig. 2. Fix and re-render any microscopic overlap before completing.
4. **Full MATLAB Regression & Unit Test Suites**:
   - Run `tests/clga_v25/TestCLGAV25Round2Regressions.m` (must pass **42/42**).
   - Run `tests/raad_2026/TestRAADCommonPlatformFig6.m` (must pass **4/4**) and `tests/raad_2026/TestRAADDMPCReproduction.m` (must pass **7/7**).
5. **IEEEtran Double-Column `pdflatex` Compilation Check**:
   - Re-compile both `paper_5fig_compact_20261205` LaTeX check (if present) and `paper_fig6_raad_20261206/latex_check/check_fig6_ieee.tex` (2 passes, 0 errors, 0 Overfull `\hbox`).
6. **Table & Archive Integrity Audit**:
   - Confirm via `git status --short` and file timestamp/size checks that ZERO simulation files, ZERO archived `.mat` files, and ZERO Table I–III CSVs were altered.
7. **Workspace Delivery Report**:
   - Save a concise verification summary at `results_clga_v25/paper_fig6_raad_20261206/SIX_FIG_VISUAL_POLISH_REPORT.md` containing the audit table for all 6 figures, test pass counts, and clickable workspace paths.
