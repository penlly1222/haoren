function report = PlotCLGAV25Paper(ablationDir, platoon20Dir, outputDir, diagDir)
% PlotCLGAV25Paper Generate the complete publication-grade figure suite for
% CLGA V2.5 directly from saved experiment MAT and CSV archives.
%
% Exports every figure in three formats:
%   - .fig (editable MATLAB figure)
%   - .png (300 DPI raster for quick inspection & Word/Markdown)
%   - .pdf (vector graphics for LaTeX / IEEE submission)
%
% Figures generated:
%   Fig1_BaselineAndPlatoonTracking  : 15-veh 4-method envelope comparison (Original, Zhang, Legacy DPF, CLGA)
%   Fig2_Platoon20_SlowDrift_AllVeh  : 20-veh TPF & TPLF all-vehicle spacing/velocity errors under SlowDrift_Combined
%   Fig3_DualChannelAuth_Mechanism   : Unobservable slow-drift (6<-4) vs observable loss/FDI (10<-9, 18<-17) mechanism
%   Fig4_TerminalProjection_2Stage   : Two-stage 2D terminal reachability, candidate vs projected target & eq residual
%   Fig5_SafetyFilter_And_Envelope   : Active safety clipping (S2), c=0 CTH stabilization, 5-step envelope & occlusion cache
%   Fig6_KKT_vs_ClosedLoopFD         : Multi-scale KKT vs closed-loop FD convergence, layer breakdown & counterfactual V_ij
%   Fig7_Ablation15_Platoon20_Timing : 9-method ablation bars, torque smoothness, string profile & module latency

expDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(expDir);
SetupPaths();

resRoot = fullfile(projectRoot, 'results_clga_v25');
if nargin < 1 || isempty(ablationDir)
    ablationDir = resolve_best_dir(resRoot, {'paper_unified_20261202_ablation15', 'paper_ablation_15veh_unified', 'ablation_15veh_formal'});
end
if nargin < 2 || isempty(platoon20Dir)
    platoon20Dir = resolve_best_dir(resRoot, {'paper_unified_20261202_platoon20', 'paper_platoon_20veh_unified', 'platoon_20veh_formal'});
end
if nargin < 3 || isempty(outputDir)
    outputDir = fullfile(resRoot, 'paper_unified_20261202', 'figures');
end
if nargin < 4 || isempty(diagDir)
    diagDir = resolve_best_dir(resRoot, { ...
        fullfile('round3_20261130', 's1_s2_branch_diag'), ...
        fullfile('round2_20261129', 's1_s2_branch_diag')});
end

if ~exist(outputDir, 'dir')
    mkdir(outputDir);
end

fprintf('\n========== Generating CLGA V2.5 Publication Figures ==========\n');
fprintf('  Ablation source : %s\n', ablationDir);
fprintf('  Platoon20 source: %s\n', platoon20Dir);
fprintf('  S1/S2 diag      : %s\n', diagDir);
fprintf('  Output folder   : %s\n', outputDir);

figRecords = [];
figRecords = [figRecords; make_fig1_baseline_tracking(ablationDir, outputDir)];
figRecords = [figRecords; make_fig2_platoon20_allveh(platoon20Dir, outputDir)];
figRecords = [figRecords; make_fig3_dual_channel_mechanism(platoon20Dir, outputDir)];
figRecords = [figRecords; make_fig4_terminal_projection(platoon20Dir, diagDir, outputDir)];
figRecords = [figRecords; make_fig5_safety_filter_and_envelope(platoon20Dir, diagDir, resRoot, outputDir)];
figRecords = [figRecords; make_fig6_kkt_fd_and_counterfactual(platoon20Dir, diagDir, outputDir)];
figRecords = [figRecords; make_fig7_ablation_platoon_timing(ablationDir, platoon20Dir, outputDir)];

manifestTbl = struct2table(figRecords);
manifestCsv = fullfile(outputDir, 'CLGAV25_Figure_Manifest.csv');
writetable(manifestTbl, manifestCsv);

report = struct( ...
    'output_dir', string(outputDir), ...
    'ablation_dir', string(ablationDir), ...
    'platoon20_dir', string(platoon20Dir), ...
    'diag_dir', string(diagDir), ...
    'manifest_csv', string(manifestCsv), ...
    'figures', figRecords);
save(fullfile(outputDir, 'CLGAV25_Figure_Manifest.mat'), 'report', 'manifestTbl');
fprintf('========== Generated %d publication figures (.fig/.png/.pdf) ==========\n', numel(figRecords));
end

% =========================================================================
% Figure 1: 15-Vehicle Common Benchmark Envelope Comparison
% (Original DMPC vs Zhang [32] vs Legacy DPF-ZT vs Proposed CLGA V2.5)
% =========================================================================
function rec = make_fig1_baseline_tracking(ablationDir, outputDir)
fprintf('  [1/7] Fig1_BaselineAndPlatoonTracking...\n');
fig = figure('Visible', 'off', 'Units', 'centimeters', 'Position', [2 2 22.0 13.8], 'Color', 'w');
tl = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

topos = ["TPF", "TPLF"];
methodSpecs = { ...
    'Original_DMPC',      'Original DMPC',       [0.55 0.55 0.55], ':',  1.5; ...
    'Zhang_2025',         'Zhang et al. [32]',   [0.82 0.42 0.12], '-.', 1.8; ...
    'Legacy_DPF',         'Legacy DPF-ZT',       [0.16 0.56 0.34], '--', 1.9; ...
    'DualChannel_Update', 'Proposed CLGA V2.5',  [0.08 0.32 0.68], '-',  2.3};

panelIdx = 0;
pLabels = {'(a)', '(b)', '(c)', '(d)'};
legHandles = gobjects(0);
legNames = {};

for tt = 1:2
    topo = topos(tt);
    loaded = cell(size(methodSpecs, 1), 1);
    keepMask = false(size(methodSpecs, 1), 1);
    for mm = 1:size(methodSpecs, 1)
        fPath = fullfile(ablationDir, sprintf('%s_%s.mat', char(topo), methodSpecs{mm, 1}));
        if isfile(fPath)
            loaded{mm} = load(fPath);
            keepMask(mm) = true;
        end
    end
    idxAvail = find(keepMask);
    Sref = loaded{idxAvail(end)};
    t = Sref.time(:);
    attMask = any(logical(Sref.attack_edge_history), 2);

    for qIdx = 1:2
        panelIdx = panelIdx + 1;
        ax = nexttile(tl, panelIdx); hold(ax, 'on'); grid(ax, 'on');
        yMaxPlot = 0;
        curves = cell(numel(idxAvail), 1);
        for ii = 1:numel(idxAvail)
            mm = idxAvail(ii);
            Sm = loaded{mm};
            Pm = get_pos(Sm);
            if qIdx == 1
                gaps = [Sm.x0(:) - Pm(:, 1), Pm(:, 1:end-1) - Pm(:, 2:end)];
                yCurve = max(abs(gaps - Sm.d), [], 2);
            else
                yCurve = max(abs(Sm.Velocity - Sm.v0(:)), [], 2);
            end
            curves{ii} = yCurve;
            yMaxPlot = max(yMaxPlot, max(yCurve));
        end
        yLimTop = max(0.3, 1.22 * yMaxPlot);
        ylim(ax, [0, yLimTop]);
        xlim(ax, [0, t(end)]);
        shade_mask(ax, t, attMask, [0.92 0.80 0.80], 0.35);

        for ii = 1:numel(idxAvail)
            mm = idxAvail(ii);
            yCurve = curves{ii};
            h = plot(ax, t, yCurve, ...
                'Color', methodSpecs{mm, 3}, 'LineStyle', methodSpecs{mm, 4}, ...
                'LineWidth', methodSpecs{mm, 5}, 'DisplayName', methodSpecs{mm, 2});
            if panelIdx == 1
                legHandles(end+1) = h; %#ok<AGROW>
                legNames{end+1} = methodSpecs{mm, 2}; %#ok<AGROW>
            end
        end
        if qIdx == 1
            ylabel(ax, 'Max |e_d(t)| (m)');
            title(ax, sprintf('%s %s: Peak Spacing Error', pLabels{panelIdx}, char(topo)));
        else
            ylabel(ax, 'Max |e_v(t)| (m/s)');
            title(ax, sprintf('%s %s: Peak Velocity Error', pLabels{panelIdx}, char(topo)));
        end
        if tt == 2
            xlabel(ax, 'Time (s)');
        end
        style_axis(ax);
    end
end
hShade = patch(ax, nan(1,4), nan(1,4), [0.92 0.80 0.80], 'EdgeColor', 'none', 'FaceAlpha', 0.35);
lgd = legend([legHandles, hShade], [legNames, {'Attack pulse'}], ...
    'Orientation', 'horizontal', 'NumColumns', 5, 'Box', 'off', 'FontSize', 9.5);
lgd.Layout.Tile = 'north';

rec = export_pub_fig(fig, outputDir, 'Fig1_BaselineAndPlatoonTracking', ...
    '15-veh TPF & TPLF peak spacing/velocity error comparison across Original, Zhang [32], Legacy DPF-ZT, and CLGA V2.5');
end

% =========================================================================
% Figure 2: 20-Vehicle Platoon Spacing & Velocity Errors (SlowDrift_Combined)
% =========================================================================
function rec = make_fig2_platoon20_allveh(platoon20Dir, outputDir)
fprintf('  [2/7] Fig2_Platoon20_SlowDrift_AllVeh...\n');
fig = figure('Visible', 'off', 'Units', 'centimeters', 'Position', [2 2 22.0 13.8], 'Color', 'w');
tl = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

topos = ["TPF", "TPLF"];
attRx = [6, 10, 14, 18];
pLabels = {'(a)', '(b)', '(c)', '(d)'};
panel = 0;
repH = gobjects(1, 5);

for tt = 1:2
    topo = topos(tt);
    S = load(fullfile(platoon20Dir, sprintf('N20_%s_SlowDrift_Combined.mat', char(topo))));
    t = S.time(:);
    P = get_pos(S);
    gaps = [S.x0(:) - P(:, 1), P(:, 1:end-1) - P(:, 2:end)];
    edMat = gaps - S.d;
    evMat = S.Velocity - S.v0(:);

    sdMask   = any(S.attack_effective_type_history == "slow_drift", 2);
    lossMask = any(S.attack_effective_type_history == "packet_loss", 2);
    fdiMask  = any(S.attack_effective_type_history == "mixed", 2);

    for qIdx = 1:2
        panel = panel + 1;
        ax = nexttile(tl, panel); hold(ax, 'on'); grid(ax, 'on');
        M = edMat; yUnit = 'Spacing error e_d (m)';
        if qIdx == 2
            M = evMat; yUnit = 'Velocity error e_v (m/s)';
        end
        yLim = max(0.35, 1.18 * max(abs(M), [], 'all'));
        ylim(ax, [-yLim, yLim]); xlim(ax, [0, t(end)]);

        shade_mask(ax, t, sdMask,   [0.80 0.88 0.98], 0.45);
        shade_mask(ax, t, lossMask, [0.95 0.90 0.74], 0.45);
        shade_mask(ax, t, fdiMask,  [0.93 0.78 0.78], 0.40);

        for v = 1:S.Num_veh
            if ~ismember(v, attRx)
                hO = plot(ax, t, M(:, v), '-', 'Color', [0.74 0.82 0.90], 'LineWidth', 1.0);
                if panel == 1 && v == 1, repH(1) = hO; end
            end
        end
        for v = attRx
            hA = plot(ax, t, M(:, v), '-', 'Color', [0.10 0.34 0.68], 'LineWidth', 1.7);
            if panel == 1 && v == attRx(1), repH(2) = hA; end
        end
        env = max(abs(M), [], 2);
        hE = plot(ax, t, env, '-k', 'LineWidth', 2.1);
        if panel == 1, repH(3) = hE; end
        yline(ax, 0, '--', 'Color', [0.4 0.4 0.4], 'LineWidth', 0.9);

        ylabel(ax, yUnit);
        if qIdx == 1
            title(ax, sprintf('%s 20-Veh %s: Spacing Error', pLabels{panel}, char(topo)));
        else
            title(ax, sprintf('%s 20-Veh %s: Velocity Error', pLabels{panel}, char(topo)));
        end
        if tt == 2, xlabel(ax, 'Time (s)'); end
        style_axis(ax);
    end
end
pSD  = patch(ax, nan(1,4), nan(1,4), [0.80 0.88 0.98], 'EdgeColor', 'none', 'FaceAlpha', 0.55);
pPL  = patch(ax, nan(1,4), nan(1,4), [0.95 0.90 0.74], 'EdgeColor', 'none', 'FaceAlpha', 0.55);
pFDI = patch(ax, nan(1,4), nan(1,4), [0.93 0.78 0.78], 'EdgeColor', 'none', 'FaceAlpha', 0.50);
lgd = legend([repH(1:3), pSD, pPL, pFDI], ...
    {'Healthy followers', 'Attacked (V6,V10,V14,V18)', 'Max |error| envelope', ...
     'Slow drift (unobs)', 'Packet loss', 'Mixed FDI'}, ...
    'Orientation', 'horizontal', 'NumColumns', 3, 'Box', 'off', 'FontSize', 9.0);
lgd.Layout.Tile = 'north';

rec = export_pub_fig(fig, outputDir, 'Fig2_Platoon20_SlowDrift_AllVeh', ...
    '20-vehicle TPF & TPLF spacing and velocity error trajectories under combined slow-drift, packet-loss, and FDI');
end

% =========================================================================
% Figure 3: Dual-Channel Admission & Continuous Authorization Mechanism
% Contrasting Unobservable Slow-Drift (6<-4) vs Observable Loss/FDI (10<-9, 18<-17)
% =========================================================================
function rec = make_fig3_dual_channel_mechanism(platoon20Dir, outputDir)
fprintf('  [3/7] Fig3_DualChannelAuth_Mechanism...\n');
STpf  = load(fullfile(platoon20Dir, 'N20_TPF_SlowDrift_Combined.mat'));
STplf = load(fullfile(platoon20Dir, 'N20_TPLF_SlowDrift_Combined.mat'));
hasNoDir = isfile(fullfile(platoon20Dir, 'N20_TPF_SlowDrift_NoDirGrad.mat'));
if hasNoDir
    SNoDir = load(fullfile(platoon20Dir, 'N20_TPF_SlowDrift_NoDirGrad.mat'));
end

t = STpf.time(:);
sd64  = (t >= 2.5 & t < 5.5) | (t >= 11.0 & t < 13.5);
pl109 = (t >= 4.5 & t < 6.0) | (t >= 12.0 & t < 13.0);
fdi18 = (t >= 8.5 & t < 10.5) | (t >= 14.0 & t < 15.5);

fig = figure('Visible', 'off', 'Units', 'centimeters', 'Position', [2 2 22.5 16.5], 'Color', 'w');
tl = tiledlayout(fig, 3, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

% (a) Unobservable edge (6,4) DPF factors (blind to slow drift!)
ax1 = nexttile(tl, 1); hold(ax1, 'on'); grid(ax1, 'on');
ylim(ax1, [-0.18, 1.08]); xlim(ax1, [0, t(end)]);
shade_mask(ax1, t, sd64, [0.80 0.88 0.98], 0.45);
plot(ax1, t, STpf.lambda_run_history(:, 6, 4), '-',  'Color', [0.12 0.46 0.72], 'LineWidth', 1.9, 'DisplayName', '\lambda_{6,4}^{run}');
plot(ax1, t, STpf.lambda_term_history(:, 6, 4), '--', 'Color', [0.86 0.42 0.08], 'LineWidth', 1.8, 'DisplayName', '\lambda_{6,4}^{ter}');
stairs(ax1, t, STpf.clga_results.gate_hist(:, 6, 4), ':', 'Color', [0.25 0.25 0.25], 'LineWidth', 1.5, 'DisplayName', 'g_{6,4}');
ylabel(ax1, 'DPF / Gate');
title(ax1, '(a) Unobservable Edge (6\leftarrow4): DPF Blind (\lambda \approx 1)');
legend(ax1, 'Location', 'southwest', 'Orientation', 'horizontal', 'Box', 'off', 'FontSize', 8.5);
style_axis(ax1);

% (b) Observable edge (10,9) packet loss & freeze + (18,17) mixed FDI
ax2 = nexttile(tl, 2); hold(ax2, 'on'); grid(ax2, 'on');
ylim(ax2, [-0.22, 1.08]); xlim(ax2, [0, t(end)]);
shade_mask(ax2, t, pl109, [0.95 0.90 0.74], 0.50);
shade_mask(ax2, t, fdi18, [0.93 0.78 0.78], 0.42);
stairs(ax2, t, STpf.clga_results.gate_hist(:, 10, 9), '-', 'Color', [0.76 0.52 0.04], 'LineWidth', 1.8, 'DisplayName', 'g_{10,9} (loss)');
plot(ax2, t, STpf.lambda_run_history(:, 18, 17), '-', 'Color', [0.78 0.18 0.18], 'LineWidth', 1.8, 'DisplayName', '\lambda_{18,17}^{run} (FDI)');
plot(ax2, t, STpf.lambda_term_history(:, 18, 17), '--', 'Color', [0.48 0.16 0.58], 'LineWidth', 1.7, 'DisplayName', '\lambda_{18,17}^{ter} (FDI)');
ylabel(ax2, 'DPF / Gate');
title(ax2, '(b) Observable Edges (10\leftarrow9 Loss, 18\leftarrow17 FDI)');
legend(ax2, 'Location', 'southwest', 'Orientation', 'horizontal', 'Box', 'off', 'FontSize', 8.0);
style_axis(ax2);

% (c) Window continuous authorization c_{6,4}[m] (Proposed KKT vs No-Grad Heuristic vs TPLF)
ax3 = nexttile(tl, 3); hold(ax3, 'on'); grid(ax3, 'on');
ylim(ax3, [0, 1.34]); xlim(ax3, [0, t(end)]);
shade_mask(ax3, t, sd64, [0.80 0.88 0.98], 0.45);
if hasNoDir
    stairs(ax3, t, SNoDir.clga_results.c_hist(:, 6, 4), '-.', 'Color', [0.80 0.22 0.18], 'LineWidth', 1.9, ...
        'DisplayName', 'No-Grad Trust Heuristic (TPF)');
end
yline(ax3, 0.5, ':k', 'LineWidth', 1.3, 'DisplayName', 'Fixed c_0=0.5');
stairs(ax3, t, STplf.clga_results.c_hist(:, 6, 4), '--', 'Color', [0.14 0.58 0.34], 'LineWidth', 1.9, ...
    'DisplayName', 'CLGA V2.5 c_{6,4} (TPLF)');
stairs(ax3, t, STpf.clga_results.c_hist(:, 6, 4), '-', 'Color', [0.08 0.32 0.68], 'LineWidth', 2.2, ...
    'DisplayName', 'CLGA V2.5 c_{6,4} (TPF)');
yticks(ax3, 0:0.25:1.0);
ylabel(ax3, 'Auth c_{6,4}[m]');
title(ax3, '(c) Closed-Loop Gradient Suppresses Unobservable Drift');
legend(ax3, 'Location', 'north', 'NumColumns', 2, 'Box', 'off', 'FontSize', 7.8);
style_axis(ax3);

% (d) Authorization freeze on full-window outage c_{10,9} & c_{14,12} slow drift
ax4 = nexttile(tl, 4); hold(ax4, 'on'); grid(ax4, 'on');
ylim(ax4, [0, 0.85]); xlim(ax4, [0, t(end)]);
shade_mask(ax4, t, pl109, [0.95 0.90 0.74], 0.45);
shade_mask(ax4, t, (t >= 6.5 & t < 9.5) | (t >= 13.5 & t < 16.0), [0.80 0.88 0.98], 0.42);
stairs(ax4, t, STpf.clga_results.c_hist(:, 10, 9), '-', 'Color', [0.76 0.52 0.04], 'LineWidth', 1.9, ...
    'DisplayName', 'c_{10,9} (frozen during g=0)');
stairs(ax4, t, STpf.clga_results.c_hist(:, 14, 12), '-', 'Color', [0.08 0.32 0.68], 'LineWidth', 2.1, ...
    'DisplayName', 'c_{14,12} (TPF slow drift)');
stairs(ax4, t, STplf.clga_results.c_hist(:, 14, 12), '--', 'Color', [0.14 0.58 0.34], 'LineWidth', 1.9, ...
    'DisplayName', 'c_{14,12} (TPLF slow drift)');
ylabel(ax4, 'Auth c_{i,j}[m]');
title(ax4, '(d) Outage Freeze (10\leftarrow9) & Downstream Drift (14\leftarrow12)');
legend(ax4, 'Location', 'southwest', 'Box', 'off', 'FontSize', 8.2);
style_axis(ax4);

% (e) Effective dual-channel weights w^{run}, w^{ter} on (6,4)
ax5 = nexttile(tl, 5); hold(ax5, 'on'); grid(ax5, 'on');
ylim(ax5, [0, 0.70]); xlim(ax5, [0, t(end)]);
shade_mask(ax5, t, sd64, [0.80 0.88 0.98], 0.45);
plot(ax5, t, STpf.clga_results.w_run_hist(:, 6, 4), '-', 'Color', [0.08 0.32 0.68], 'LineWidth', 2.0, 'DisplayName', '\omega_{6,4}^{run} (TPF)');
plot(ax5, t, STpf.clga_results.w_ter_hist(:, 6, 4), '--', 'Color', [0.84 0.34 0.10], 'LineWidth', 1.9, 'DisplayName', '\omega_{6,4}^{ter} (TPF)');
xlabel(ax5, 'Time (s)'); ylabel(ax5, 'Weight \omega_{6,4}');
title(ax5, '(e) Dual-Channel Effective Weights \omega^{run}, \omega^{ter} (6\leftarrow4)');
legend(ax5, 'Location', 'northeast', 'Box', 'off', 'FontSize', 8.5);
style_axis(ax5);

% (f) Local spacing error impact on V6: CLGA V2.5 vs NoDirGrad
ax6 = nexttile(tl, 6); hold(ax6, 'on'); grid(ax6, 'on');
P_tpf = get_pos(STpf);
ed6_clga = (P_tpf(:, 5) - P_tpf(:, 6)) - STpf.d;
yB = max(0.35, 1.25 * max(abs(ed6_clga)));
if hasNoDir
    P_nd = get_pos(SNoDir);
    ed6_nd = (P_nd(:, 5) - P_nd(:, 6)) - SNoDir.d;
    yB = max(yB, 1.20 * max(abs(ed6_nd)));
end
ylim(ax6, [-yB, yB]); xlim(ax6, [0, t(end)]);
shade_mask(ax6, t, sd64, [0.80 0.88 0.98], 0.45);
if hasNoDir
    plot(ax6, t, ed6_nd, '-.', 'Color', [0.80 0.22 0.18], 'LineWidth', 1.8, 'DisplayName', 'No-Grad Trust Heuristic');
end
plot(ax6, t, ed6_clga, '-', 'Color', [0.08 0.32 0.68], 'LineWidth', 2.1, 'DisplayName', 'Proposed CLGA V2.5');
yline(ax6, 0, '--', 'Color', [0.4 0.4 0.4], 'LineWidth', 0.9, 'HandleVisibility', 'off');
xlabel(ax6, 'Time (s)'); ylabel(ax6, 'V6 e_d (m)');
title(ax6, '(f) Receiver V6 Spacing Error Mitigation');
legend(ax6, 'Location', 'best', 'Box', 'off', 'FontSize', 8.5);
style_axis(ax6);

rec = export_pub_fig(fig, outputDir, 'Fig3_DualChannelAuth_Mechanism', ...
    'Dual-channel DPF admission, gate freeze, and KKT-gradient authorization suppression on unobservable slow drift');
end

% =========================================================================
% Figure 4: Two-Stage Exact 2D Terminal Reachability & Projection
% =========================================================================
function rec = make_fig4_terminal_projection(platoon20Dir, diagDir, outputDir)
fprintf('  [4/7] Fig4_TerminalProjection_2Stage...\n');
SOcc = load(fullfile(platoon20Dir, 'N20_TPF_Occlusion_Brake_Disturb.mat'));
SS1  = load(fullfile(diagDir, 'S1_TPF.mat'));

t = SOcc.time(:);
ctrlIdx = 2:numel(t);
% Pick vehicle with rich active terminal projection in hard braking (e.g. V10)
[~, vPick] = max(sum(SOcc.terminal_projection_used_history(ctrlIdx, :), 1));
P = get_pos(SOcc);
pAtSolve = [NaN; P(1:end-1, vPick)];
rawP = SOcc.raw_terminal_target_hist(:, vPick, 1) - pAtSolve;
appP = SOcc.applied_terminal_target_hist(:, vPick, 1) - pAtSolve;
rawV = SOcc.raw_terminal_target_hist(:, vPick, 2);
appV = SOcc.applied_terminal_target_hist(:, vPick, 2);
projAct = logical(SOcc.terminal_projection_used_history(:, vPick));

fig = figure('Visible', 'off', 'Units', 'centimeters', 'Position', [2 2 22.0 13.8], 'Color', 'w');
tl = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

% (a) Relative terminal position candidate vs projected target
ax1 = nexttile(tl, 1); hold(ax1, 'on'); grid(ax1, 'on');
valsP = [rawP(ctrlIdx); appP(ctrlIdx)];
ylim(ax1, [min(valsP)-2, max(valsP)+4]); xlim(ax1, [0, t(end)]);
shade_mask(ax1, t, projAct, [0.88 0.84 0.96], 0.50);
plot(ax1, t(ctrlIdx), rawP(ctrlIdx), '--', 'Color', [0.82 0.32 0.12], 'LineWidth', 1.8, 'DisplayName', 'Raw p_{i,T}^{raw} - p_i');
plot(ax1, t(ctrlIdx), appP(ctrlIdx), '-',  'Color', [0.08 0.32 0.68], 'LineWidth', 2.1, 'DisplayName', 'Projected p_{i,T}^* - p_i');
ylabel(ax1, 'Horizon \Delta p_T (m)');
title(ax1, sprintf('(a) V%d Terminal Position Projection (Hard Brake)', vPick));
legend(ax1, 'Location', 'northwest', 'Box', 'off', 'FontSize', 8.5);
style_axis(ax1);

% (b) Terminal velocity candidate vs projected target
ax2 = nexttile(tl, 2); hold(ax2, 'on'); grid(ax2, 'on');
valsV = [rawV(ctrlIdx); appV(ctrlIdx)];
ylim(ax2, [max(0, min(valsV)-1.5), max(valsV)+2.5]); xlim(ax2, [0, t(end)]);
shade_mask(ax2, t, projAct, [0.88 0.84 0.96], 0.50);
plot(ax2, t(ctrlIdx), rawV(ctrlIdx), '--', 'Color', [0.82 0.32 0.12], 'LineWidth', 1.8, 'DisplayName', 'Raw v_{i,T}^{raw}');
plot(ax2, t(ctrlIdx), appV(ctrlIdx), '-',  'Color', [0.08 0.32 0.68], 'LineWidth', 2.1, 'DisplayName', 'Projected v_{i,T}^*');
ylabel(ax2, 'Terminal Speed (m/s)');
title(ax2, sprintf('(b) V%d Terminal Velocity Projection', vPick));
legend(ax2, 'Location', 'northwest', 'Box', 'off', 'FontSize', 8.5);
style_axis(ax2);

% (c) Equilibrium torque residual |T_N - h(v_N)| across ALL 20 vehicles
ax3 = nexttile(tl, 3); hold(ax3, 'on'); grid(ax3, 'on');
resEqMax = max(abs(SOcc.clga_results.proj_res_eq_hist(ctrlIdx, :)), [], 2, 'omitnan');
resPosMax = max(abs(SOcc.clga_results.proj_res_pos_hist(ctrlIdx, :)), [], 2, 'omitnan');
semilogy(ax3, t(ctrlIdx), max(resEqMax, 1e-16), '-', 'Color', [0.08 0.32 0.68], 'LineWidth', 1.8, ...
    'DisplayName', 'max_i |T_N - h_i(v_N)| (N\cdotm)');
semilogy(ax3, t(ctrlIdx), max(resPosMax, 1e-16), '--', 'Color', [0.14 0.58 0.34], 'LineWidth', 1.7, ...
    'DisplayName', 'max_i |p_N - p_{i,T}^*| (m)');
yline(ax3, 1e-4, ':r', 'Tol = 10^{-4}', 'LineWidth', 1.3, ...
    'LabelHorizontalAlignment', 'right', 'LabelVerticalAlignment', 'top', 'HandleVisibility', 'off');
set(ax3, 'YScale', 'log'); ylim(ax3, [1e-16, 1e-1]); xlim(ax3, [0, t(end)]);
xlabel(ax3, 'Time (s)'); ylabel(ax3, 'Witness Residual');
title(ax3, '(c) Verified Equilibrium & Position Residuals');
legend(ax3, 'Location', 'northwest', 'Box', 'off', 'FontSize', 8.2);
style_axis(ax3);

% (d) 2D Output Projection Vectors (y_T^{raw} -> y_T^*) on S1 & Hard Braking
ax4 = nexttile(tl, 4); hold(ax4, 'on'); grid(ax4, 'on');
actIdx = find(projAct & (1:numel(t))' >= 2);
subIdx = actIdx(1:max(1, round(numel(actIdx)/18)):end);
plot(ax4, rawP(subIdx), rawV(subIdx), 'o', 'Color', [0.82 0.32 0.12], ...
    'MarkerFaceColor', [0.96 0.68 0.54], 'MarkerSize', 5.5, 'DisplayName', 'Unreachable y_{i,T}^{raw}');
plot(ax4, appP(subIdx), appV(subIdx), 's', 'Color', [0.08 0.32 0.68], ...
    'MarkerFaceColor', [0.08 0.32 0.68], 'MarkerSize', 5.5, 'DisplayName', 'Projected y_{i,T}^*');
for ii = 1:numel(subIdx)
    idx = subIdx(ii);
    plot(ax4, [rawP(idx), appP(idx)], [rawV(idx), appV(idx)], '-', ...
        'Color', [0.58 0.58 0.58], 'LineWidth', 1.0, 'HandleVisibility', 'off');
end
% Also overlay S1 V3 active projection points
PS1 = get_pos(SS1);
s1Act = find(SS1.terminal_projection_used_history(:, 3) & (1:size(PS1, 1))' > 1);
if ~isempty(s1Act)
    rPs1 = SS1.raw_terminal_target_hist(s1Act, 3, 1) - PS1(s1Act - 1, 3);
    aPs1 = SS1.applied_terminal_target_hist(s1Act, 3, 1) - PS1(s1Act - 1, 3);
    rVs1 = SS1.raw_terminal_target_hist(s1Act, 3, 2);
    aVs1 = SS1.applied_terminal_target_hist(s1Act, 3, 2);
    plot(ax4, rPs1, rVs1, '^', 'Color', [0.56 0.18 0.62], 'MarkerSize', 6, 'LineWidth', 1.4, 'DisplayName', 'S1 Bias y_{3,T}^{raw}');
    plot(ax4, aPs1, aVs1, 'd', 'Color', [0.14 0.58 0.34], 'MarkerFaceColor', [0.14 0.58 0.34], 'MarkerSize', 6, 'DisplayName', 'S1 Projected y_{3,T}^*');
    for ii = 1:numel(s1Act)
        plot(ax4, [rPs1(ii), aPs1(ii)], [rVs1(ii), aVs1(ii)], '-', 'Color', [0.56 0.18 0.62], 'LineWidth', 1.1, 'HandleVisibility', 'off');
    end
end
xlabel(ax4, 'Relative Terminal Position p_T - p_i (m)');
ylabel(ax4, 'Terminal Speed v_T (m/s)');
title(ax4, '(d) 2D Output Projection y_{i,T}^{raw} \rightarrow y_{i,T}^*');
legend(ax4, 'Location', 'southeast', 'Box', 'off', 'FontSize', 8.0);
style_axis(ax4);

rec = export_pub_fig(fig, outputDir, 'Fig4_TerminalProjection_2Stage', ...
    'Two-stage exact 2D terminal output projection, equilibrium residuals, and state-relative mapping');
end

% =========================================================================
% Figure 5: 3rd-Order Short-Horizon Safety Filter, CTH Stabilization & Envelope
% =========================================================================
function rec = make_fig5_safety_filter_and_envelope(platoon20Dir, diagDir, resRoot, outputDir)
fprintf('  [5/7] Fig5_SafetyFilter_And_Envelope...\n');
SS2Tpf  = load(fullfile(diagDir, 'S2_TPF.mat'));
SOccTpf = load(fullfile(platoon20Dir, 'N20_TPF_Occlusion_Brake_Disturb.mat'));
SOccTpl = load(fullfile(platoon20Dir, 'N20_TPLF_Occlusion_Brake_Disturb.mat'));
SFbSafe = load(fullfile(platoon20Dir, 'N20_TPF_NoAttack_FallbackOnly.mat'));

h0CrashPath = fullfile(resRoot, 'round10_final_20261202', 'r10_fallback_checks', 'N20_TPF_R10_H0_FINAL.mat');
hasH0Crash = isfile(h0CrashPath);
if hasH0Crash
    SH0Crash = load(h0CrashPath);
end

fig = figure('Visible', 'off', 'Units', 'centimeters', 'Position', [2 2 22.0 13.8], 'Color', 'w');
tl = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

% (a) Active safety filter clipping uCmd -> uApplied (S2 TPF V3)
ax1 = nexttile(tl, 1); hold(ax1, 'on'); grid(ax1, 'on');
tS2 = SS2Tpf.time(:);
cS2 = 2:numel(tS2);
uCmd3 = SS2Tpf.clga_results.uCmd_hist(cS2, 3) / 1e3;
uApp3 = SS2Tpf.clga_results.uApplied_hist(cS2, 3) / 1e3;
intMask = false(numel(tS2), 1);
intMask(cS2) = logical(SS2Tpf.clga_results.safety_intervened_hist(cS2, 3));
ylim(ax1, [min([uCmd3; uApp3])-0.6, max([uCmd3; uApp3])+0.8]); xlim(ax1, [tS2(1), tS2(end)]);
shade_mask(ax1, tS2, intMask, [0.95 0.80 0.78], 0.50);
plot(ax1, tS2(cS2), uCmd3, '--o', 'Color', [0.82 0.32 0.12], 'LineWidth', 1.8, 'MarkerSize', 4.5, 'DisplayName', 'Nominal u_3^{cmd}');
plot(ax1, tS2(cS2), uApp3, '-s',  'Color', [0.08 0.32 0.68], 'LineWidth', 2.1, 'MarkerSize', 4.8, 'DisplayName', 'Filtered u_3^A');
xlabel(ax1, 'Time (s)'); ylabel(ax1, 'Torque (kN\cdotm)');
title(ax1, '(a) Active Safety Boundary Override (S2 V3)');
legend(ax1, 'Location', 'southwest', 'Box', 'off', 'FontSize', 8.5);
style_axis(ax1);

% (b) Minimum inter-vehicle spacing across 20-vehicle stress & revocation scenarios
ax2 = nexttile(tl, 2); hold(ax2, 'on'); grid(ax2, 'on');
t20 = SOccTpf.time(:);
minGapOccTpf = compute_min_gap_series(SOccTpf);
minGapOccTpl = compute_min_gap_series(SOccTpl);
minGapFbSafe = compute_min_gap_series(SFbSafe);
topGap = max([minGapOccTpf; minGapOccTpl; minGapFbSafe]);
ylim(ax2, [0, max(27.5, topGap * 1.36)]); xlim(ax2, [0, t20(end)]);
if hasH0Crash
    minGapCrash = compute_min_gap_series(SH0Crash);
    plot(ax2, SH0Crash.time(:), minGapCrash, ':', 'Color', [0.78 0.14 0.14], 'LineWidth', 1.9, ...
        'DisplayName', 'TPF c=0, h=0 (collision)');
end
plot(ax2, t20, minGapFbSafe, '-.', 'Color', [0.14 0.58 0.34], 'LineWidth', 1.9, ...
    'DisplayName', 'TPF c=0 + Auto-CTH');
plot(ax2, t20, minGapOccTpl, '--', 'Color', [0.52 0.22 0.64], 'LineWidth', 1.9, ...
    'DisplayName', 'TPLF Brake+Occ+Dist');
plot(ax2, t20, minGapOccTpf, '-',  'Color', [0.08 0.32 0.68], 'LineWidth', 2.2, ...
    'DisplayName', 'TPF Brake+Occ+Dist');
dMin = SOccTpf.clga_options.dMin;
yline(ax2, dMin, '--r', sprintf('d_{min}=%g m', dMin), 'LineWidth', 1.3, ...
    'LabelHorizontalAlignment', 'left', 'HandleVisibility', 'off');
yline(ax2, 0.0, '-k', 'Collision=0 m', 'LineWidth', 1.0, ...
    'LabelHorizontalAlignment', 'left', 'HandleVisibility', 'off');
xlabel(ax2, 'Time (s)'); ylabel(ax2, 'Min Platoon Gap (m)');
title(ax2, '(b) 20-Veh Minimum Gap & Revocation Stabilization');
legend(ax2, 'Location', 'north', 'NumColumns', 2, 'Box', 'off', 'FontSize', 7.6);
style_axis(ax2);

% (c) 5-step predecessor position envelope coverage margin p_{act}(k+5) - p_{LB}(k+5|k)
ax3 = nexttile(tl, 3); hold(ax3, 'on'); grid(ax3, 'on');
[tCov, minMarginV0, minMarginOrd, nChecked, nViol, horizon] = compute_envelope_margins(SOccTpf);
plot(ax3, tCov, minMarginOrd, '-', 'Color', [0.08 0.32 0.68], 'LineWidth', 2.0, ...
    'DisplayName', sprintf('Min ordinary lead margin (h=%d)', horizon));
plot(ax3, tCov, minMarginV0, '--', 'Color', [0.14 0.58 0.34], 'LineWidth', 1.9, ...
    'DisplayName', sprintf('V0 leader margin (h=%d)', horizon));
yline(ax3, 0.0, '--r', sprintf('Zero margin (%d/%d violations)', nViol, nChecked), 'LineWidth', 1.3, ...
    'LabelVerticalAlignment', 'bottom', 'LabelHorizontalAlignment', 'right', 'HandleVisibility', 'off');
margins = [minMarginOrd; minMarginV0];
ylim(ax3, [min([-0.18; margins]), max([0.2; margins]) * 1.22]); xlim(ax3, [0, t20(end)]);
xlabel(ax3, 'Window Start Time (s)'); ylabel(ax3, sprintf('p_{act} - p_{LB} at h=%d (m)', horizon));
title(ax3, sprintf('(c) %d-Step Predecessor Envelope Margin', horizon));
legend(ax3, 'Location', 'northwest', 'Box', 'off', 'FontSize', 8.2);
style_axis(ax3);

% (d) Occlusion retained observation cache & safety status timeline on V8 & V16
ax4 = nexttile(tl, 4); hold(ax4, 'on'); grid(ax4, 'on');
cIdx = 2:numel(t20);
cacheLimit = SOccTpf.clga_options.safetyStaleMaxSteps;
schedule = SOccTpf.clga_options.occlusionSchedule;
age = SOccTpf.clga_results.safety_observation_age_hist(cIdx, :);
occluded = false(size(t20));
for oc = schedule(:)'
    occluded = occluded | (t20 >= oc.t_start & t20 < oc.t_end);
end
ylim(ax4, [-0.3, cacheLimit + 2.5]); xlim(ax4, [0, t20(end)]);
shade_mask(ax4, t20, occluded, [0.95 0.90 0.74], 0.45);
for v = unique([schedule.receiver])
    ageV = age(:, v);
    ageV(~isfinite(ageV)) = cacheLimit + 1;
    stairs(ax4, t20(cIdx), ageV, 'LineWidth', 1.9, 'DisplayName', sprintf('V%d age', v));
end
yline(ax4, cacheLimit, ':k', sprintf('Max cache = %d steps', cacheLimit), 'LineWidth', 1.2, ...
    'LabelHorizontalAlignment', 'right', 'HandleVisibility', 'off');
yticks(ax4, 0:(cacheLimit + 1));
yticklabels(ax4, ["0 (fresh)", string(1:cacheLimit), "No obs"]);
xlabel(ax4, 'Time (s)'); ylabel(ax4, 'Lead Obs Age (steps)');
title(ax4, '(d) Radar Occlusion and Observation Cache');
if ~isempty(schedule)
    legend(ax4, 'Location', 'north', 'Orientation', 'horizontal', 'Box', 'off', 'FontSize', 8);
end
style_axis(ax4);

if hasH0Crash
    drawnow;
    ax2.Units = 'normalized';
    pos = ax2.Position;
    inset = axes(fig, 'Position', [pos(1) + 0.55*pos(3), pos(2) + 0.10*pos(4), 0.42*pos(3), 0.33*pos(4)]);
    hold(inset, 'on'); grid(inset, 'on');
    plot(inset, SH0Crash.time(:), minGapCrash, ':', 'Color', [0.78 0.14 0.14], 'LineWidth', 1.4);
    xlim(inset, [SH0Crash.time(1), SH0Crash.time(end)]);
    ylim(inset, [min(minGapCrash) - 4, max(minGapCrash) + 4]);
    yline(inset, 0, '-k');
    title(inset, sprintf('Full h=0 trace, min %.2f m', min(minGapCrash)), 'FontSize', 7);
    inset.FontSize = 7;
end

rec = export_pub_fig(fig, outputDir, 'Fig5_SafetyFilter_And_Envelope', ...
    'Short-horizon 3rd-order safety clipping, auto-CTH revocation safety, 5-step envelope margin, and occlusion cache');
end

% =========================================================================
% Figure 6: Analytical KKT Gradient vs Closed-Loop FD & Counterfactual V_ij
% =========================================================================
function rec = make_fig6_kkt_fd_and_counterfactual(platoon20Dir, diagDir, outputDir)
fprintf('  [6/7] Fig6_KKT_vs_ClosedLoopFD...\n');
fdCsv = fullfile(diagDir, 'S1_S2_Branch_Verification.csv');
Tfd = readtable(fdCsv, 'Delimiter', ',', 'VariableNamingRule', 'preserve');
caseCol = string(Tfd.(Tfd.Properties.VariableNames{1}));
S1Tpf = load(fullfile(diagDir, 'S1_TPF.mat'));
S2Tpf = load(fullfile(diagDir, 'S2_TPF.mat'));
P20Sum = load(fullfile(platoon20Dir, 'Platoon20_Summary_ALL.mat'));

fig = figure('Visible', 'off', 'Units', 'centimeters', 'Position', [2 2 22.0 13.8], 'Color', 'w');
tl = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

% (a) Multi-epsilon relative error convergence across S1 & S2 (TPF & TPLF)
ax1 = nexttile(tl, 1); hold(ax1, 'on'); grid(ax1, 'on');
combos = { ...
    "S1", "TPF",  "(3,2)", '-o',  [0.08 0.32 0.68]; ...
    "S1", "TPF",  "(3,1)", '--s', [0.22 0.56 0.84]; ...
    "S1", "TPLF", "(3,1)", '-.^', [0.14 0.58 0.34]; ...
    "S2", "TPF",  "(3,2)", '-d',  [0.82 0.32 0.12]; ...
    "S2", "TPLF", "(3,2)", '--v', [0.56 0.22 0.64]; ...
    "S2", "TPLF", "(3,1)", ':p',  [0.76 0.52 0.04]};
for c = 1:size(combos, 1)
    m = caseCol == combos{c,1} & string(Tfd.Topology) == combos{c,2} & string(Tfd.Edge) == combos{c,3};
    sub = Tfd(m & isfinite(Tfd.RelErr), :);
    loglog(ax1, sub.Eps, max(sub.RelErr, 1e-8), combos{c,4}, 'Color', combos{c,5}, ...
        'LineWidth', 1.7, 'MarkerSize', 5.5, ...
        'DisplayName', sprintf('%s %s %s', combos{c,1}, combos{c,2}, combos{c,3}));
end
set(ax1, 'XScale', 'log', 'YScale', 'log', 'XDir', 'reverse');
ylim(ax1, [1e-7, 1e-1]);
yline(ax1, 1e-2, ':r', '1% gate', 'LineWidth', 1.1, 'HandleVisibility', 'off');
xlabel(ax1, 'Perturbation Step \epsilon (log, decreasing \rightarrow)');
ylabel(ax1, 'Relative Error |q_{KKT} - q_{FD}| / |q|');
title(ax1, '(a) Multi-Scale KKT vs Closed-Loop FD Convergence');
legend(ax1, 'Location', 'southwest', 'Box', 'off', 'FontSize', 7.6, 'NumColumns', 2);
style_axis(ax1);

% (b) Exact q_KKT vs q_FD (eps=1e-4) across all 8 S1/S2 edges
ax2 = nexttile(tl, 2); hold(ax2, 'on'); grid(ax2, 'on');
m1e4 = abs(Tfd.Eps - 1e-4) < 1e-12;
sub1e4 = Tfd(m1e4, :);
case1e4 = caseCol(m1e4);
xCats = categorical(strcat(case1e4, "-", string(sub1e4.Topology), " ", string(sub1e4.Edge)));
xCats = reordercats(xCats, cellstr(xCats));
b = bar(ax2, xCats, [sub1e4.q_KKT, sub1e4.qFD], 'grouped');
b(1).FaceColor = [0.10 0.36 0.68]; b(1).DisplayName = 'Analytical q_{KKT}';
b(2).FaceColor = [0.88 0.48 0.16]; b(2).DisplayName = 'Closed-Loop q_{FD} (\epsilon=10^{-4})';
ylabel(ax2, 'Window Gradient q_{i,j}[m]');
title(ax2, '(b) Analytical KKT vs Closed-Loop Replay FD');
legend(ax2, 'Location', 'northwest', 'Box', 'off', 'FontSize', 8.3);
style_axis(ax2);

% (c) Per-layer sensitivity error breakdown at eps=1e-4 (S1 Active Proj & S2 Active Safety)
ax3 = nexttile(tl, 3); hold(ax3, 'on'); grid(ax3, 'on');
wS1 = S1Tpf.clga_results.window_records{3}{1};
repS1 = ReplayCLGAWindow(wS1.snapshot, wS1.exogTape, wS1.cBefore, S1Tpf.clga_options, ...
    struct('computeFD', true, 'computeLayerBreakdown', true, 'fdEpsList', 1e-4));
wS2 = S2Tpf.clga_results.window_records{3}{1};
repS2 = ReplayCLGAWindow(wS2.snapshot, wS2.exogTape, wS2.cBefore, S2Tpf.clga_options, ...
    struct('computeFD', true, 'computeLayerBreakdown', true, 'fdEpsList', 1e-4));
lb1 = repS1.fdReport.perEdge(1).layerBreakdown{1};
lb2 = repS2.fdReport.perEdge(1).layerBreakdown{1};
layerNames = categorical({'Terminal Dy^*','Safety u^A','State S_x','Broadcast P_a','Step Loss D_l'});
layerNames = reordercats(layerNames, cellstr(layerNames));
valsL = max(1e-10, [ ...
    lb1.maxErrTerminal, lb2.maxErrTerminal; ...
    lb1.maxErrSafetyUApplied, lb2.maxErrSafetyUApplied; ...
    lb1.maxErrStateXNext, lb2.maxErrStateXNext; ...
    lb1.maxErrBroadcastPa, lb2.maxErrBroadcastPa; ...
    lb1.maxErrStepLoss, lb2.maxErrStepLoss]);
bL = bar(ax3, layerNames, valsL, 'grouped');
bL(1).FaceColor = [0.14 0.54 0.44]; bL(1).DisplayName = 'S1 TPF (3\leftarrow2) Active Proj';
bL(2).FaceColor = [0.58 0.26 0.64]; bL(2).DisplayName = 'S2 TPF (3\leftarrow2) Active Safety';
set(ax3, 'YScale', 'log'); ylim(ax3, [1e-10, 1e0]);
ylabel(ax3, 'Max Layer Abs Error (\epsilon=10^{-4})');
title(ax3, '(c) Module-by-Module Sensitivity Verification');
legend(ax3, 'Location', 'northeast', 'Box', 'off', 'FontSize', 8.0);
style_axis(ax3);

% (d) Offline Eq. (29) Counterfactual Single-Edge Revocation Value V_ij
ax4 = nexttile(tl, 4); hold(ax4, 'on'); grid(ax4, 'on');
cf = P20Sum.counterfactualSamples;
cfLabels = {}; cfVals = [];
for k = 1:numel(cf)
    for m = 1:size(cf(k).edgeKeys, 1)
        ek = cf(k).edgeKeys(m, :);
        cfLabels{end+1} = sprintf('%s (%d\\leftarrow%d)', char(cf(k).topology), ek(1), ek(2)); %#ok<AGROW>
        cfVals(end+1, 1) = 1e3 * cf(k).counterfactualV(m); %#ok<AGROW>
    end
end
cCat = categorical(cfLabels); cCat = reordercats(cCat, cfLabels);
bC = bar(ax4, cCat, cfVals, 0.55);
bC.FaceColor = [0.18 0.44 0.72];
yline(ax4, 0, '--k', 'LineWidth', 1.0);
ylabel(ax4, 'V_{i,j}[m] = L^{-j} - L^A (\times 10^{-3})');
title(ax4, '(d) Offline Counterfactual Value Eq. (29) (V3 Attacked Win)');
style_axis(ax4);

rec = export_pub_fig(fig, outputDir, 'Fig6_KKT_vs_ClosedLoopFD', ...
    'Multi-scale KKT vs closed-loop FD convergence, per-layer breakdown, and Eq. (29) counterfactual value');
end

% =========================================================================
% Figure 7: 15-Veh 9-Method Ablation, String Profile & 20-Veh Latency
% =========================================================================
function rec = make_fig7_ablation_platoon_timing(ablationDir, platoon20Dir, outputDir)
fprintf('  [7/7] Fig7_Ablation15_Platoon20_Timing...\n');
Tabl = readtable(fullfile(ablationDir, 'Ablation_Metrics_ALL.csv'), 'Delimiter', ',', 'VariableNamingRule', 'preserve');
ablLabels = string(Tabl.(Tabl.Properties.VariableNames{1}));

fig = figure('Visible', 'off', 'Units', 'centimeters', 'Position', [2 2 23.0 14.5], 'Color', 'w');
tl = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

% Desired short order for 15-veh methods
orderSuffix = {'Original_DMPC','Zhang_2025','Legacy_DPF','Fallback_Only', ...
               'DualChannel_Fixed','RunningOnly_Update','DualChannel_NoTermGrad', ...
               'DualChannel_NoDirGrad','DualChannel_Update'};
shortNames  = {'Orig','Zhang','LegDPF','c=0 CTH','Fixed','RunOnly','NoTermG','NoDirG','CLGA V2.5'};

edTpf = NaN(numel(orderSuffix), 1); edTpl = NaN(numel(orderSuffix), 1);
duTpf = NaN(numel(orderSuffix), 1); duTpl = NaN(numel(orderSuffix), 1);
keepM = false(numel(orderSuffix), 1);
for k = 1:numel(orderSuffix)
    i1 = find(ablLabels == "TPF_"  + orderSuffix{k}, 1);
    i2 = find(ablLabels == "TPLF_" + orderSuffix{k}, 1);
    if ~isempty(i1) && ~isempty(i2)
        keepM(k) = true;
        edTpf(k) = Tabl.Ed_RMS(i1);   edTpl(k) = Tabl.Ed_RMS(i2);
        duTpf(k) = Tabl.DeltaU_RMS(i1); duTpl(k) = Tabl.DeltaU_RMS(i2);
    end
end
shortKeep = shortNames(keepM);
edMatPlot = [edTpf(keepM), edTpl(keepM)];
duMatPlot = [duTpf(keepM), duTpl(keepM)];
xAbl = categorical(shortKeep); xAbl = reordercats(xAbl, shortKeep);

% (a)-(b) Plot the original RMS values on a logarithmic scale.
ax1 = nexttile(tl, 1);
plot_rms_bars(ax1, xAbl, edMatPlot, 'Spacing Error RMS (m)', ...
    '(a) 15-Veh Benchmark & Ablation: Spacing RMS');
ax2 = nexttile(tl, 2);
plot_rms_bars(ax2, xAbl, duMatPlot, '\Delta u RMS (N\cdotm)', ...
    '(b) 15-Veh Benchmark & Ablation: Torque Smoothness');

% (c) 20-Veh Spatial Peak Spacing Error along Vehicle Index (SlowDrift_Combined)
ax3 = nexttile(tl, 3); hold(ax3, 'on'); grid(ax3, 'on');
S20Tpf = load(fullfile(platoon20Dir, 'N20_TPF_SlowDrift_Combined.mat'));
S20Tpl = load(fullfile(platoon20Dir, 'N20_TPLF_SlowDrift_Combined.mat'));
pkTpf  = compute_per_veh_peak_ed(S20Tpf);
pkTpl  = compute_per_veh_peak_ed(S20Tpl);
vIdx = 1:20;
if isfile(fullfile(platoon20Dir, 'N20_TPF_SlowDrift_NoDirGrad.mat'))
    S20Nd = load(fullfile(platoon20Dir, 'N20_TPF_SlowDrift_NoDirGrad.mat'));
    plot(ax3, vIdx, compute_per_veh_peak_ed(S20Nd), '-.^', 'Color', [0.80 0.22 0.18], ...
        'LineWidth', 1.7, 'MarkerSize', 4.5, 'DisplayName', 'TPF No-Grad Heuristic');
end
plot(ax3, vIdx, pkTpf, '-o', 'Color', [0.08 0.32 0.68], 'LineWidth', 2.0, ...
    'MarkerSize', 4.8, 'DisplayName', 'TPF Proposed CLGA V2.5');
plot(ax3, vIdx, pkTpl, '--s', 'Color', [0.14 0.58 0.34], 'LineWidth', 1.9, ...
    'MarkerSize', 4.8, 'DisplayName', 'TPLF Proposed CLGA V2.5');
xlim(ax3, [1, 20]); xticks(ax3, [1 4 6 10 14 18 20]);
xlabel(ax3, 'Vehicle Index i'); ylabel(ax3, 'max_k |e_{d,i}(k)| (m)');
title(ax3, '(c) 20-Veh Spatial Error Propagation (SlowDrift)');
legend(ax3, 'Location', 'northwest', 'Box', 'off', 'FontSize', 8.0);
style_axis(ax3);

% (d) 20-Veh Per-Vehicle Control Step P95 Module Timing Breakdown
ax4 = nexttile(tl, 4); hold(ax4, 'on'); grid(ax4, 'on');
scenPick = {'N20_TPF_NoAttack_V25','N20_TPF_Formal_FDI_Mixed','N20_TPF_SlowDrift_Combined', ...
            'N20_TPLF_SlowDrift_Combined','N20_TPLF_Occlusion_Brake_Disturb','N20_TPF_Occlusion_Brake_Disturb'};
scenShort = {'TPF-Nom','TPF-FDI','TPF-Drift','TPLF-Drift','TPLF-Occ','TPF-Occ'};
timingFields = {'Ref_Mean_ms','Proj_Mean_ms','DMPC_Mean_ms','KKT_Mean_ms','Safety_Mean_ms','WinSettle_Mean_ms'};
timingMeans = NaN(numel(scenPick), numel(timingFields));
rawTot = NaN(numel(scenPick), 1);
for k = 1:numel(scenPick)
    r = SummarizeCLGAExperimentMetrics(fullfile(platoon20Dir, [scenPick{k}, '.mat']), scenPick{k}, NaN);
    timingMeans(k, :) = cellfun(@(f) r.(f), timingFields);
    rawTot(k) = r.VehStep_P95_ms;
end
modNames = {'Ref+DPF','TermProj','MainDMPC','KKT-Grad','Safety','Settle'};
for k = 1:numel(modNames)
    plot(ax4, (1:numel(scenPick)) + (k-3.5)*0.09, timingMeans(:, k), '.', ...
        'MarkerSize', 13, 'DisplayName', modNames{k});
end
plot(ax4, 1:numel(scenPick), rawTot, 'kd', 'MarkerFaceColor', 'k', 'DisplayName', 'Measured step P95');
set(ax4, 'YScale', 'log', 'XTick', 1:numel(scenPick), 'XTickLabel', scenShort);
xlim(ax4, [0.5, numel(scenPick) + 0.5]);
yline(ax4, S20Tpf.Ts * 1e3, '--r', sprintf('T_s = %g ms', S20Tpf.Ts * 1e3), ...
    'LabelHorizontalAlignment', 'left', 'HandleVisibility', 'off');
ylabel(ax4, 'Per-Vehicle Time (ms)');
title(ax4, '(d) Module Means and Measured Step P95');
legend(ax4, 'Location', 'southoutside', 'Box', 'off', 'NumColumns', 4, 'FontSize', 7.2);
style_axis(ax4);

rec = export_pub_fig(fig, outputDir, 'Fig7_Ablation15_Platoon20_Timing', ...
    '15-veh 9-method benchmark & ablation, 20-veh spatial error propagation, and P95 module latency');
end

% =========================================================================
% Helpers
% =========================================================================
function plot_rms_bars(ax, categories, values, yLabel, panelTitle)
hold(ax, 'on'); grid(ax, 'on');
positions = 1:numel(categories);
b = bar(ax, positions, values, 'grouped');
set(ax, 'XTick', positions, 'XTickLabel', string(categories), 'XTickLabelRotation', 20);
b(1).FaceColor = [0.08 0.32 0.68]; b(1).DisplayName = 'TPF';
b(2).FaceColor = [0.14 0.58 0.34]; b(2).DisplayName = 'TPLF';
if all(isfinite(values) & values > 0, 'all')
    base = min(values, [], 'all') / 1.35;
    set(b, 'BaseValue', base);
    set(ax, 'YScale', 'log');
    ylim(ax, [base, max(values, [], 'all') * 2.2]);
end
for k = 1:numel(b)
    text(ax, b(k).XEndPoints, b(k).YEndPoints * 1.06, compose('%.3g', values(:, k)'), ...
        'Rotation', 90, 'HorizontalAlignment', 'left', 'VerticalAlignment', 'middle', 'FontSize', 6.5);
end
xlim(ax, [0, numel(positions) + 1]);
ylabel(ax, yLabel);
title(ax, panelTitle);
legend(ax, 'Location', 'northeast', 'FontSize', 8);
style_axis(ax);
end

function chosen = resolve_best_dir(resRoot, candidates)
chosen = fullfile(resRoot, candidates{1});
for k = 1:numel(candidates)
    cand = fullfile(resRoot, candidates{k});
    if isfolder(cand) && ~isempty(dir(fullfile(cand, '*.mat')))
        chosen = cand;
        return
    end
end
end

function P = get_pos(S)
if isfield(S, 'Position')
    P = S.Position;
else
    P = S.Postion;
end
end

function minGap = compute_min_gap_series(S)
P = get_pos(S);
gaps = [S.x0(:) - P(:, 1), P(:, 1:end-1) - P(:, 2:end)];
minGap = min(gaps, [], 2);
end

function pk = compute_per_veh_peak_ed(S)
P = get_pos(S);
gaps = [S.x0(:) - P(:, 1), P(:, 1:end-1) - P(:, 2:end)];
pk = max(abs(gaps(2:end, :) - S.d), [], 1);
end

function [tCov, minMarginV0, minMarginOrd, nChecked, nViol, horizon] = compute_envelope_margins(S)
cr = S.clga_results;
pLb = cr.safety_p_lead_lb_hist;
[Num_step, Num_veh, horizon] = size(pLb);
P = get_pos(S);
kVec = (2:(Num_step - horizon + 1))';
tCov = (kVec - 1) * S.Ts;
margins = NaN(numel(kVec), Num_veh);
for idx = 1:numel(kVec)
    k = kVec(idx);
    leadActual = [S.x0(k + horizon - 1), P(k + horizon - 1, 1:end-1)];
    checked = cr.safety_status_hist(k, :) == "proven_nonempty" & ...
        isfinite(pLb(k, :, horizon)) & isfinite(leadActual);
    margins(idx, checked) = leadActual(checked) - pLb(k, checked, horizon);
end
nChecked = nnz(isfinite(margins));
nViol = nnz(margins < -1e-10);
minMarginV0 = margins(:, 1);
minMarginOrd = min(margins(:, 2:end), [], 2, 'omitnan');
end

function shade_mask(ax, t, mask, color, alphaVal)
t = t(:);
mask = logical(mask(:));
if numel(mask) ~= numel(t) || ~any(mask)
    return
end
edges = diff([false; mask; false]);
starts = find(edges == 1);
stops  = find(edges == -1) - 1;
yl = ylim(ax);
dt = median(diff(t));
for k = 1:numel(starts)
    x1 = t(starts(k));
    x2 = min(t(stops(k)) + dt, t(end));
    patch(ax, [x1 x2 x2 x1], [yl(1) yl(1) yl(2) yl(2)], color, ...
        'EdgeColor', 'none', 'FaceAlpha', alphaVal, 'HandleVisibility', 'off');
end
end

function style_axis(ax)
set(ax, 'FontName', 'Times New Roman', 'FontSize', 9.5, ...
    'LineWidth', 1.0, 'Box', 'on', 'TickDir', 'out', 'GridAlpha', 0.16, 'Layer', 'top');
ax.Title.FontWeight = 'bold';
ax.Title.FontSize = 10.0;
end

function rec = export_pub_fig(fig, outputDir, baseName, description)
set(findall(fig, '-property', 'FontName'), 'FontName', 'Times New Roman');
figPath = fullfile(outputDir, [baseName, '.fig']);
pngPath = fullfile(outputDir, [baseName, '.png']);
pdfPath = fullfile(outputDir, [baseName, '.pdf']);
savefig(fig, figPath);
exportgraphics(fig, pngPath, 'Resolution', 300);
exportgraphics(fig, pdfPath, 'ContentType', 'vector');
close(fig);
rec = struct( ...
    'FigureName', string(baseName), ...
    'Description', string(description), ...
    'FigFile', string(figPath), ...
    'PngFile', string(pngPath), ...
    'PdfFile', string(pdfPath));
end
