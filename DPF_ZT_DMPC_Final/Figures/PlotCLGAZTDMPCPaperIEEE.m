function out = PlotCLGAZTDMPCPaperIEEE(sourceRunId, outputRunId)
% PlotCLGAZTDMPCPaperIEEE Render the five core figures using the visual
% conventions of Figs. 3-9 and 11 in the reference paper (trans_template.pdf).
% Match the project's paper-axis typography with compact captions and legends.
%
% Outputs vector .pdf, editable .fig, and 300-DPI .png into:
%   results_clga_v25/<outputRunId>/figures/

if nargin < 1 || isempty(sourceRunId), sourceRunId = 'paper_5fig_20261205'; end
if nargin < 2 || isempty(outputRunId), outputRunId = 'paper_5fig_trans_template_20261205'; end
sourceRunId = char(sourceRunId);
outputRunId = char(outputRunId);
assert(~isempty(regexpi(outputRunId, '^paper_5fig_(?!plan_)[A-Za-z0-9_]+$', 'once')) && ...
    ~strcmpi(outputRunId, sourceRunId) && ~strcmpi(outputRunId, 'paper_5fig_20261205'), ...
    'CLGA:UnsafePaperOutput', 'Use a dedicated paper_5fig_ output identifier.');

projectRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(projectRoot, '-begin');
SetupPaths();

resRoot = fullfile(projectRoot, 'results_clga_v25');
srcDir  = fullfile(resRoot, sourceRunId);
auxDir  = fullfile(srcDir, 'aux_data');
outDir  = fullfile(resRoot, outputRunId);
figDir  = fullfile(outDir, 'figures');
if ~isfolder(figDir), mkdir(figDir); end

formalP20 = fullfile(resRoot, 'paper_unified_20261202_platoon20');
formalAbl = fullfile(resRoot, 'paper_unified_20261202_ablation15');
decS = load(fullfile(auxDir, 'ab_cd_decision.mat'));
D = decS.decision;

% Green and orange follow the proposed/comparator pairing in reference Fig. 8.
P = [31 133 87; 194 107 41; 26 82 158; 125 46 143; 105 105 105; 155 46 54] / 255;

names = [ ...
    "Fig1_Platoon20_TrackingComparison", ...
    "Fig2_ClosedLoopGradientAuthorization", ...
    "Fig3_TerminalFeasibility_And_Safety", ...
    "Fig4_ClosedLoopGradientVerification", ...
    "Fig5_CoreMechanismAblation"];

f1 = make_fig1_tracking(D, P);
export_ieee_fig(f1, figDir, names(1));

f2 = make_fig2_authorization(D, formalP20, P);
export_ieee_fig(f2, figDir, names(2));

f3 = make_fig3_terminal_safety(resRoot, formalP20, auxDir, P);
export_ieee_fig(f3, figDir, names(3));

f4 = make_fig4_gradient_verification(auxDir, P);
export_ieee_fig(f4, figDir, names(4));

f5 = make_fig5_ablation(resRoot, formalAbl, P);
export_ieee_fig(f5, figDir, names(5));

% Automated zero-trust openfig verification + terminology audit
chkTbl = verify_ieee_figures(figDir, names, D, formalAbl, auxDir);
writetable(chkTbl, fullfile(outDir, 'Figure5_IEEE_DataChecks.csv'));
assert(all(chkTbl.Passed), 'CLGA:IEEEFigureAuditFailed', 'One or more IEEE figures failed audit.');

out = struct('outputDir', outDir, 'figureDir', figDir, 'names', names, 'checks', chkTbl);
fprintf('All 5 reference-paper style figures exported and verified in:\n  %s\n', figDir);
end

%% =========================================================================
%  FIGURE 1: 20-Vehicle Platoon Tracking Comparison (C/D)
%  Reference Figs. 3, 4 and 8: a shared legend and light disturbance bands.
% =========================================================================
function fig = make_fig1_tracking(D, P)
fig = new_ieee_figure();

pos = grid_2x2(0.090, 0.030, 0.105, 0.150, 0.110, 0.128);

methodFiles = squeeze(D.files(:, 1, D.selection)); % 2x2: [TPF; TPLF] x [Fixed; CLGA]
cars = [6, 10, 14, 18];
carCols = [26 82 158; 49 103 166; 61 124 185; 73 147 197] / 255;
carSty  = {'-', '--', '-.', ':'};
subCaps = {'(a) TPF spacing error', '(b) TPF velocity error', ...
           '(c) TPLF spacing error', '(d) TPLF velocity error'};
yLbls   = {'$e_{d,i}$ (m)', '$e_{v,i}$ (m/s)', '$e_{d,i}$ (m)', '$e_{v,i}$ (m/s)'};

bandCols  = [224 194 194; 255 214 168; 219 194 211] / 255;
bandTypes = ["slow_drift", "packet_loss", "mixed"];

legH = gobjects(0);
legS = {};

for j = 1:2
    Sfull = load(methodFiles(j, 2));
    Sfix  = load(methodFiles(j, 1));
    [edF, evF] = tracking_errors(Sfull);
    [edR, evR] = tracking_errors(Sfix);
    t = Sfull.time(:); tR = Sfix.time(:);
    act = string(Sfull.attack_effective_type_history);

    Elist = {edF, evF};
    Rlist = {edR, evR};
    for k = 1:2
        n = 2*(j-1) + k;
        ax = axes(fig, 'Units', 'normalized', 'Position', pos(n, :));
        style_ieee_axes(ax, choose(j == 2, 'Time (s)', ''), yLbls{n});

        E = Elist{k}; R = Rlist{k};
        if k == 1, lim = 0.72; yT = -0.6:0.3:0.6;
        else, lim = 4.20; yT = -4:2:4;
        end
        xlim(ax, [0, t(end)]); ylim(ax, [-lim, lim]);
        ax.XTick = 0:3:18; ax.YTick = yT;

        % Disturbance shading bands
        hBands = gobjects(1, 3);
        for z = 1:3
            hBands(z) = draw_shade_band(ax, t, any(act == bandTypes(z), 2), [-lim, lim], bandCols(z, :), 0.38);
        end

        % Healthy followers (light gray)
        hFoll = gobjects(1);
        for v = setdiff(1:20, cars)
            ht = plot(ax, t, E(:, v), '-', 'Color', [184 214 240]/255, 'LineWidth', 0.75);
            if v == 1, hFoll = ht; end
        end

        % Attacked receivers V6, V10, V14, V18
        hCars = gobjects(1, 4);
        for z = 1:4
            hCars(z) = plot(ax, t, E(:, cars(z)), carSty{z}, 'Color', carCols(z, :), 'LineWidth', 1.02);
        end

        % Real closed-loop Fixed Authorization & CLGA-ZT-DMPC max-|e| envelopes
        eFix  = max(abs(R), [], 2);
        eFull = max(abs(E), [], 2);
        hFix = plot(ax, tR, eFix, '--', 'Color', P(2, :), 'LineWidth', 1.20);
        plot(ax, tR, -eFix, '--', 'Color', P(2, :), 'LineWidth', 1.20, 'HandleVisibility', 'off');
        hFull = plot(ax, t, eFull, '-', 'Color', P(1, :), 'LineWidth', 1.40);
        plot(ax, t, -eFull, '-', 'Color', P(1, :), 'LineWidth', 1.40, 'HandleVisibility', 'off');

        yline(ax, 0, '-', 'Color', [0.45 0.45 0.45], 'LineWidth', 0.55, 'HandleVisibility', 'off');
        add_panel_heading(ax, subCaps{n});

        if n == 1
            % Row 1: Methods & attack regimes; Row 2: Individual vehicle trajectories
            legH = [hFull, hFix, hBands, hCars, hFoll];
            legS = {'CLGA-ZT-DMPC', 'Fixed Auth.', 'Slow drift', 'Packet loss', 'Mixed FDI', ...
                    'V6', 'V10', 'V14', 'V18', 'Other followers'};
        end
    end
end

% Shared comparison and disturbance key.
axLeg = axes(fig, 'Units', 'normalized', 'Position', [0.08 0.892 0.89 0.090], 'Visible', 'off');
hold(axLeg, 'on');
proxyH = gobjects(1, numel(legH));
for i = 1:numel(legH)
    if isa(legH(i), 'matlab.graphics.primitive.Patch')
        proxyH(i) = patch(axLeg, nan, nan, legH(i).FaceColor, 'FaceAlpha', 0.55, ...
            'EdgeColor', [0.45 0.45 0.45], 'LineWidth', 0.5);
    else
        proxyH(i) = plot(axLeg, nan, nan, legH(i).LineStyle, 'Color', legH(i).Color, ...
            'LineWidth', legH(i).LineWidth);
    end
end
lg = legend(axLeg, proxyH, legS, 'Orientation', 'horizontal', 'NumColumns', 5, ...
    'Location', 'north', 'FontName', 'Times New Roman', 'FontSize', 8.4, ...
    'Box', 'on', 'EdgeColor', [0.15 0.15 0.15], 'LineWidth', 0.65, 'Color', 'w');
lg.ItemTokenSize = [16, 8];
end

%% =========================================================================
%  FIGURE 2: Closed-Loop Gradient Continuous Authorization Mechanism (V4->V6)
%  Reference Fig. 9: lightly shaded attack windows and restrained comparison
%  lines. A small inset keeps the gradient dead zone readable.
% =========================================================================
function fig = make_fig2_authorization(D, formalP20, P)
fig = new_ieee_figure();
pos = grid_2x2(0.094, 0.030, 0.112, 0.079, 0.112, 0.145);

files = squeeze(D.files(1, 1, D.selection)); % TPF SlowDrift [Fixed C; CLGA D]
Sfix  = load(files(1));
Sfull = load(files(2));
SnoG  = load(fullfile(formalP20, 'N20_TPF_SlowDrift_NoDirGrad.mat'));
c = Sfull.clga_results;
t = Sfull.time(:); ct = t(2:end);
gate = c.gate_hist(2:end, 6, 4);

% Reconstruct exact ground-truth injected slow drift on edge (6,4)
edgeIdx = find(all(Sfull.attack_configuration.attack_edges == [6, 4], 2), 1);
delta = zeros(numel(ct), 2);
driftMaskCtrl = string(Sfull.attack_effective_type_history(2:end, edgeIdx)) == "slow_drift";
for h = find(driftMaskCtrl)'
    pulse = Sfull.attack_pulse_index_history(h + 1, edgeIdx);
    pCfg = Sfull.attack_configuration.attack_pulses(edgeIdx);
    tStart = pCfg.start_time(pulse);
    delta(h, :) = Sfull.attack_data_scale_history(h + 1, edgeIdx) * ...
        Sfull.clga_options.slowDriftRate * max(0, ct(h) - tStart + Sfull.Ts);
end
driftFullMask = [false; driftMaskCtrl];
attackShade = [224 194 194]/255;

% --- (a) Ground-truth injection & reception gate ---
ax1 = axes(fig, 'Units', 'normalized', 'Position', pos(1, :));
style_ieee_axes(ax1, 'Time (s)', 'Scaled bias / gate');
xlim(ax1, [0, 18]); ylim(ax1, [-0.04, 1.24]);
ax1.XTick = 0:3:18; ax1.YTick = 0:0.25:1.0;
draw_shade_band(ax1, t, driftFullMask, [-0.04, 1.24], attackShade, 0.38);
h1 = plot(ax1, ct, delta(:, 1), '-',  'Color', P(1, :), 'LineWidth', 1.45);
h2 = plot(ax1, ct, delta(:, 2), '-.', 'Color', P(3, :), 'LineWidth', 1.30);
h3 = stairs(ax1, ct, gate, '--', 'Color', P(5, :), 'LineWidth', 1.00);
lg1 = legend(ax1, [h1, h2, h3], {'$\delta p_{6,4}$ (m)', '$\delta v_{6,4}$ (m/s)', '$g_{6,4}$'}, ...
    'Interpreter', 'latex', 'FontSize', 7.6, 'Box', 'on', 'EdgeColor', [0.2 0.2 0.2], ...
    'LineWidth', 0.6, 'Color', 'w', 'Position', [0.221, 0.675, 0.120, 0.13]);
lg1.ItemTokenSize = [13, 6];
add_panel_heading(ax1, '(a) Unobserved injection');

% --- (b) Linear closed-loop window gradient + dashed zoom-box inset on dead zone ---
wList = c.window_records{6};
nW = numel(wList);
q = NaN(nW, 1); upd = false(nW, 1); dead = false(nW, 1); frz = false(nW, 1);
tauQ = Sfull.clga_options.tauQ;
for wi = 1:nW
    w = wList{wi}; jE = find(all(w.snapshot.edgeKeys == [6, 4], 2), 1);
    st = CLGA5FigWindowStats(w, tauQ);
    q(wi) = w.q_KKT(jE); upd(wi) = st.updated(jE); dead(wi) = st.deadzone(jE); frz(wi) = st.frozen(jE);
end
m = (1:nW)';

ax2 = axes(fig, 'Units', 'normalized', 'Position', pos(2, :));
style_ieee_axes(ax2, 'Window index $m$', '$\widehat{q}_{6,4}[m]$');
xlim(ax2, [0.4, 18.6]); ylim(ax2, [-0.0055, 0.0545]);
ax2.XTick = [1, 3, 6, 9, 12, 15, 18]; ax2.YTick = [0, 0.01, 0.02, 0.03, 0.04, 0.05];

% Dead zone band & stem/line
hDZ = patch(ax2, [0.4, 18.6, 18.6, 0.4], [-tauQ, -tauQ, tauQ, tauQ], [0.80 0.88 0.96], ...
    'FaceAlpha', 0.60, 'EdgeColor', [0.40 0.58 0.78], 'LineStyle', ':', 'LineWidth', 0.6);
plot(ax2, m, q, '-', 'Color', [0.55 0.55 0.55], 'LineWidth', 0.65, 'HandleVisibility', 'off');
hUpd  = scatter(ax2, m(upd),  q(upd),  28, P(1, :), 'filled', 'MarkerEdgeColor', P(1, :), 'LineWidth', 0.8);
hDead = scatter(ax2, m(dead), q(dead), 26, 'w',     'filled', 'MarkerEdgeColor', P(5, :), 'LineWidth', 1.0);
yline(ax2, 0, '-', 'Color', [0.45 0.45 0.45], 'LineWidth', 0.5, 'HandleVisibility', 'off');

% Dashed zoom ROI around m in [0.7, 13.4], q in [-0.0024, +0.0038]
roi2 = [0.7, -0.0024, 12.7, 0.0062];
rectangle(ax2, 'Position', roi2, 'EdgeColor', P(5, :), 'LineStyle', '--', 'LineWidth', 0.65);

% Clean zero-overlap layout:
% - '0 invalid/frozen' top-left (above m=1..4, left of m=6 peak)
% - Framed legend top-right (above m=14 peak 0.0277 and m=15..18 tail)
% - Magnified inset strictly in the open center canyon between m=6 and m=14
text(ax2, 0.025, 0.955, sprintf('%d invalid/frozen', nnz(frz)), 'Units', 'normalized', 'HorizontalAlignment', 'left', ...
    'VerticalAlignment', 'top', 'FontName', 'Times New Roman', 'FontSize', 7.0, ...
    'Color', [0.22 0.22 0.22], 'BackgroundColor', 'w', 'Margin', 1.2);
lg2 = legend(ax2, [hUpd, hDead, hDZ], {sprintf('Update (%d)', nnz(upd)), ...
    sprintf('Dead-zone (%d)', nnz(dead)), '$[-\tau_q,\tau_q]$'}, ...
    'Interpreter', 'latex', 'FontSize', 6.6, 'Box', 'on', 'EdgeColor', [0.2 0.2 0.2], ...
    'LineWidth', 0.6, 'Color', 'w', 'Location', 'northeast');
lg2.ItemTokenSize = [9, 5];

% Magnified inset of dead zone & threshold crossings (m = 1..13, q in [-0.0020, +0.0034])
in2 = create_zoom_inset(fig, ax2, [0.392, 0.340, 0.258, 0.540]);
patch(in2, [0.5, 13.5, 13.5, 0.5], [-tauQ, -tauQ, tauQ, tauQ], [0.80 0.88 0.96], ...
    'FaceAlpha', 0.60, 'EdgeColor', [0.40 0.58 0.78], 'LineStyle', ':', 'LineWidth', 0.55);
plot(in2, m, q, '-', 'Color', [0.55 0.55 0.55], 'LineWidth', 0.60);
scatter(in2, m(upd),  q(upd),  18, P(1, :), 'filled', 'MarkerEdgeColor', P(1, :), 'LineWidth', 0.65);
scatter(in2, m(dead), q(dead), 17, 'w',     'filled', 'MarkerEdgeColor', P(5, :), 'LineWidth', 0.85);
yline(in2, 0, '-', 'Color', [0.45 0.45 0.45], 'LineWidth', 0.45);
xlim(in2, [0.5, 13.5]); ylim(in2, [-0.0020, 0.0034]);
in2.XTick = [1, 5, 9, 13]; in2.YTick = [-0.002, 0, 0.002];
in2.YTickLabel = {'$-2$', '$0$', '$2$'};
text(in2, 0.50, 0.96, '$\times 10^{-3}$', 'Units', 'normalized', 'Interpreter', 'latex', ...
    'HorizontalAlignment', 'center', 'VerticalAlignment', 'top', 'FontSize', 6.5, ...
    'BackgroundColor', 'w', 'Margin', 0.6);
draw_data_arrow(fig, ax2, [9.5, 0.0038], in2, [0.45, 0.0], P(5, :));
add_panel_heading(ax2, '(b) Window gradient and dead zone');

% --- (c) Realized continuous authorization (stairs) ---
ax3 = axes(fig, 'Units', 'normalized', 'Position', pos(3, :));
style_ieee_axes(ax3, 'Time (s)', '$c_{6,4}[m]$');
xlim(ax3, [0, 18]); ylim(ax3, [0, 1.12]);
ax3.XTick = 0:3:18; ax3.YTick = 0:0.25:1.0;
draw_shade_band(ax3, t, driftFullMask, [0, 1.12], attackShade, 0.38);
hc1 = stairs(ax3, ct, c.c_hist(2:end, 6, 4), '-', 'Color', P(1, :), 'LineWidth', 1.50);
hc2 = stairs(ax3, Sfix.time(2:end), Sfix.clga_results.c_hist(2:end, 6, 4), '--', 'Color', P(2, :), 'LineWidth', 1.25);
hc3 = stairs(ax3, SnoG.time(2:end), SnoG.clga_results.c_hist(2:end, 6, 4), ':',  'Color', P(5, :), 'LineWidth', 1.05);
lg3 = legend(ax3, [hc1, hc2, hc3], {'CLGA-ZT-DMPC', 'Fixed Auth.', 'No-dir.-grad.'}, ...
    'FontName', 'Times New Roman', 'FontSize', 7.2, 'Box', 'on', 'EdgeColor', [0.2 0.2 0.2], ...
    'LineWidth', 0.6, 'Color', 'w', 'Position', [0.102, 0.12, 0.154, 0.074]);
lg3.ItemTokenSize = [14, 6];
add_panel_heading(ax3, '(c) Authorization on edge 6 ← 4');

% --- (d) Receiver V6 spacing error ---
ax4 = axes(fig, 'Units', 'normalized', 'Position', pos(4, :));
style_ieee_axes(ax4, 'Time (s)', '$e_{d,6}$ (m)');
Efull = tracking_errors(Sfull); Efix = tracking_errors(Sfix); EnoG = tracking_errors(SnoG);
xlim(ax4, [0, 18]); ylim(ax4, [-0.82, 0.38]);
ax4.XTick = 0:3:18; ax4.YTick = [-0.75, -0.5, -0.25, 0, 0.25];
draw_shade_band(ax4, t, driftFullMask, [-0.82, 0.38], attackShade, 0.38);
yline(ax4, 0, '-', 'Color', [0.45 0.45 0.45], 'LineWidth', 0.5, 'HandleVisibility', 'off');
plot(ax4, SnoG.time,  EnoG(:, 6),  ':',  'Color', P(5, :), 'LineWidth', 1.05);
plot(ax4, Sfix.time,  Efix(:, 6),  '--', 'Color', P(2, :), 'LineWidth', 1.25);
plot(ax4, t,          Efull(:, 6), '-',  'Color', P(1, :), 'LineWidth', 1.50);

% Metrics callout cleanly at top-right (above 0 line around t=10..17.8)
lossVal = [mean(c.task_loss_hist(2:end, 6), 'omitnan'), mean(Sfix.clga_results.task_loss_hist(2:end, 6), 'omitnan')];
rmsVal  = [sqrt(mean(Efull(2:end, 6).^2)), sqrt(mean(Efix(2:end, 6).^2))];
text(ax4, 0.975, 0.955, sprintf('CLGA / Fixed\nLoss: %.2e / %.2e\nRMS: %.3f / %.3f m', ...
    lossVal(1), lossVal(2), rmsVal(1), rmsVal(2)), ...
    'Units', 'normalized', 'HorizontalAlignment', 'right', 'VerticalAlignment', 'top', ...
    'FontName', 'Times New Roman', 'FontSize', 6.9, 'BackgroundColor', 'w', ...
    'EdgeColor', [0.25 0.25 0.25], 'LineWidth', 0.5, 'Margin', 2.2);

add_panel_heading(ax4, '(d) V6 spacing error');
end

%% =========================================================================
%  FIGURE 3: Terminal Feasibility Correction and Safety-Filtered Execution
%  IEEE Style: Framed inside-axes legends in clean white quadrants, exact
%  72-ray boundary, 3 normalized residuals, certified safe interval, gap inset.
% =========================================================================
function fig = make_fig3_terminal_safety(resRoot, formalP20, auxDir, P)
fig = new_ieee_figure();
pos = grid_2x2(0.092, 0.030, 0.112, 0.079, 0.116, 0.145);

R = load(fullfile(auxDir, 'ReachableSet_SingleState.mat'));
Q = load(fullfile(auxDir, 'SafetyInterval_S2.mat'));
stressPath = fullfile(formalP20, 'N20_TPF_Occlusion_Brake_Disturb.mat');
S = load(stressPath); c = S.clga_results; opts = S.clga_options;

% --- (a) Fixed-state 72-ray reachable boundary & projection ---
ax1 = axes(fig, 'Units', 'normalized', 'Position', pos(1, :));
style_ieee_axes(ax1, '$p_T - p_c$ (m)', '$v_T - v_c$ (m/s)');
B = R.yBoundary - R.center; B(end+1, :) = B(1, :);
patch(ax1, B(:, 1), B(:, 2), [0.80 0.89 0.97], 'EdgeColor', 'none', 'FaceAlpha', 0.62);
hb = plot(ax1, B(:, 1), B(:, 2), '-', 'Color', P(1, :), 'LineWidth', 1.40);
aPt = R.yBar_unreach - R.center; bPt = R.yStar_proj - R.center; zPt = R.yBar_reach - R.center;
quiver(ax1, aPt(1), aPt(2), bPt(1)-aPt(1), bPt(2)-aPt(2), 0, 'Color', P(2, :), ...
    'LineWidth', 1.30, 'MaxHeadSize', 0.16);
hu = scatter(ax1, aPt(1), aPt(2), 34, 'w', 'filled', 'MarkerEdgeColor', P(2, :), 'LineWidth', 1.3);
hp = scatter(ax1, bPt(1), bPt(2), 36, P(2, :), 'filled', 'MarkerEdgeColor', P(2, :), 'LineWidth', 1.0);
hr = scatter(ax1, zPt(1), zPt(2), 40, P(3, :), 'filled', 'Marker', 'd', 'MarkerEdgeColor', [0.05 0.30 0.20], 'LineWidth', 0.8);
xlim(ax1, [-8, 19.5]); ylim(ax1, [-6.8, 6.8]);
ax1.XTick = -5:5:15; ax1.YTick = -6:3:6;
lg1 = legend(ax1, [hb, hu, hp, hr], {'Boundary $\partial\mathcal{Y}_T(X_0)$', 'Candidate $\bar{y}_T$', ...
    'Projected $y_T^\star$', 'Reachable identity'}, ...
    'Interpreter', 'latex', 'FontSize', 7.3, 'Box', 'on', 'EdgeColor', [0.2 0.2 0.2], ...
    'LineWidth', 0.6, 'Color', 'w', 'Location', 'northeast');
lg1.ItemTokenSize = [13, 6];
add_panel_heading(ax1, sprintf('(a) Reachable region, V%d at step %d', R.vehicle, R.step));

% --- (b) Normalized terminal witness residuals ---
ax2 = axes(fig, 'Units', 'normalized', 'Position', pos(2, :));
style_ieee_axes(ax2, 'Time (s)', 'Residual / tolerance');
res = [max(abs(c.proj_res_pos_hist(2:end, :)), [], 2, 'omitnan') / opts.terminalTolPos, ...
       max(abs(c.proj_res_vel_hist(2:end, :)), [], 2, 'omitnan') / opts.terminalTolVel, ...
       max(abs(c.proj_res_eq_hist(2:end, :)),  [], 2, 'omitnan') / opts.terminalTolEq];
t = S.time(2:end);
hr1 = plot(ax2, t, res(:, 1), '-',  'Color', P(1, :), 'LineWidth', 1.20);
hr2 = plot(ax2, t, res(:, 2), '--', 'Color', P(2, :), 'LineWidth', 1.15);
hr3 = plot(ax2, t, res(:, 3), '-.', 'Color', P(3, :), 'LineWidth', 1.10);
yline(ax2, 1, '--', 'Color', P(6, :), 'LineWidth', 0.85);
ax2.YScale = 'log'; xlim(ax2, [0, 18]); ylim(ax2, [1e-12, 60]);
ax2.XTick = 0:3:18; ax2.YTick = 10.^[-12, -9, -6, -3, 0];
text(ax2, 0.97, 0.965, 'Tolerance limit $= 1$', 'Units', 'normalized', 'Interpreter', 'latex', ...
    'HorizontalAlignment', 'right', 'VerticalAlignment', 'top', 'FontSize', 7.3, ...
    'Color', P(6, :), 'BackgroundColor', 'w', 'Margin', 0.8);
lg2 = legend(ax2, [hr1, hr2, hr3], {'Position', 'Velocity', 'Torque eq.'}, ...
    'FontName', 'Times New Roman', 'FontSize', 7.5, 'Box', 'on', 'EdgeColor', [0.2 0.2 0.2], ...
    'LineWidth', 0.6, 'Color', 'w', 'Position', [0.61, 0.708, 0.126, 0.101]);
lg2.ItemTokenSize = [13, 6];
add_panel_heading(ax2, '(b) Terminal residuals');

% --- (c) S2 certified input interval, V3 ---
ax3 = axes(fig, 'Units', 'normalized', 'Position', pos(3, :));
style_ieee_axes(ax3, 'Time (s)', 'Torque (kN$\cdot$m)');
xPoly = [Q.time; flipud(Q.time)];
yPoly = [Q.uSafeLower; flipud(Q.uSafeUpper)] / 1e3;
hInt = patch(ax3, xPoly, yPoly, [0.76 0.90 0.82], 'FaceAlpha', 0.55, 'EdgeColor', 'none');
plot(ax3, Q.time, Q.uSafeLower/1e3, ':', 'Color', P(3, :), 'LineWidth', 0.85, 'HandleVisibility', 'off');
plot(ax3, Q.time, Q.uSafeUpper/1e3, ':', 'Color', P(3, :), 'LineWidth', 0.85, 'HandleVisibility', 'off');
hCmd = plot(ax3, Q.time, Q.uCmd/1e3, '--o', 'Color', P(2, :), 'LineWidth', 1.30, 'MarkerSize', 4.5, 'MarkerFaceColor', 'w');
hApp = plot(ax3, Q.time, Q.uApplied/1e3, '-s', 'Color', P(1, :), 'LineWidth', 1.50, 'MarkerSize', 4.8, 'MarkerFaceColor', P(1, :));
xlim(ax3, [0.08, 0.62]); ylim(ax3, [-4.1, 4.3]);
ax3.XTick = 0.1:0.1:0.6; ax3.YTick = -4:2:4;
lg3 = legend(ax3, [hInt, hCmd, hApp], {'Certified safe set', 'Nominal $u_3^{\mathrm{cmd}}$', 'Filtered $u_3^{\mathrm{A}}$'}, ...
    'Interpreter', 'latex', 'FontSize', 7.5, 'Box', 'on', 'EdgeColor', [0.2 0.2 0.2], ...
    'LineWidth', 0.6, 'Color', 'w', 'Position', [0.10, 0.230, 0.145, 0.104]);
lg3.ItemTokenSize = [14, 6];
add_panel_heading(ax3, '(c) Certified safety interval, V3');

% --- (d) Platoon minimum gap + framed collision inset ---
ax4 = axes(fig, 'Units', 'normalized', 'Position', pos(4, :));
style_ieee_axes(ax4, 'Time (s)', 'Minimum gap (m)');
gapFiles = [string(stressPath), string(fullfile(formalP20, 'N20_TPLF_Occlusion_Brake_Disturb.mat')), ...
            string(fullfile(formalP20, 'N20_TPF_NoAttack_FallbackOnly.mat'))];
gSty = {'-', '--', '-.'};
gWidths = [1.50, 1.30, 1.15];
hg = gobjects(1, 3);
for j = 1:3
    SJ = load(gapFiles(j));
    gSeries = min(platoon_gaps(SJ), [], 2);
    hg(j) = plot(ax4, SJ.time, gSeries, gSty{j}, 'Color', P(j, :), 'LineWidth', gWidths(j));
end
yline(ax4, opts.dMin, '--', 'Color', P(6, :), 'LineWidth', 0.85);
xlim(ax4, [0, 18]); ylim(ax4, [3.8, 22.0]);
ax4.XTick = 0:3:18; ax4.YTick = [5, 10, 15, 20];
text(ax4, 0.025, 0.105, '$d_{\min}=5\,\mathrm{m}$', 'Units', 'normalized', 'Interpreter', 'latex', ...
    'FontSize', 7.3, 'Color', P(6, :));
lg4 = legend(ax4, hg, {'TPF hard brake', 'TPLF hard brake', 'TPF degraded + auto-CTH'}, ...
    'FontName', 'Times New Roman', 'FontSize', 7.0, 'FontWeight', 'normal', ...
    'Box', 'on', 'EdgeColor', [0.2 0.2 0.2], 'LineWidth', 0.6, 'Color', 'w', ...
    'Position', [0.603, 0.208, 0.166, 0.100]);
lg4.ItemTokenSize = [11, 6];

% Framed inset for c=0, h_fb=0 collision baseline (lower-right clean region)
pCrash = fullfile(resRoot, 'round10_final_20261202', 'r10_fallback_checks', 'N20_TPF_R10_H0_FINAL.mat');
SH0 = load(pCrash); gH0 = min(platoon_gaps(SH0), [], 2);
in4 = create_zoom_inset(fig, ax4, [0.585, 0.17, 0.390, 0.36]);
plot(in4, SH0.time, gH0, '-', 'Color', P(6, :), 'LineWidth', 0.95);
yline(in4, 0, '--', 'Color', [0.35 0.35 0.35], 'LineWidth', 0.7);
xlim(in4, [0, 18]); ylim(in4, [-52, 26]);
in4.XTick = [0, 9, 18]; in4.YTick = [-40, 0, 20];
text(in4, 0.04, 0.10, sprintf('$c=0, h_{\\mathrm{fb}}=0$\nmin %.2f m', min(gH0)), ...
    'Units', 'normalized', 'Interpreter', 'latex', 'VerticalAlignment', 'bottom', ...
    'FontSize', 6.4, 'Color', P(6, :), 'BackgroundColor', 'w', 'Margin', 0.8);
add_panel_heading(ax4, '(d) Minimum gap');
end

%% =========================================================================
%  FIGURE 4: Numerical Verification of Closed-Loop Directional Sensitivities
%  Keep the near-zero gradient inset and the invalid-branch marker distinct.
% =========================================================================
function fig = make_fig4_gradient_verification(auxDir, P)
fig = new_ieee_figure();
pos = grid_2x2(0.094, 0.030, 0.112, 0.105, 0.121, 0.145);

A = load(fullfile(auxDir, 'GradientAudit_6Mod_Branches.mat'));
T = A.fd; F = A.refinement;

% --- (a) KKT-FD consistency across perturbation scales ---
ax1 = axes(fig, 'Units', 'normalized', 'Position', pos(1, :));
style_ieee_axes(ax1, 'Perturbation step $\epsilon$', 'Relative error $E_q$');
ax1.XScale = 'log'; ax1.YScale = 'log'; ax1.XDir = 'reverse';
set(ax1, 'XMinorTick', 'off', 'YMinorTick', 'off');
xlim(ax1, [7e-6, 1.5e-3]); ylim(ax1, [4e-9, 0.22]);
ax1.XTick = [1e-5, 1e-4, 1e-3]; ax1.YTick = 10.^[-7, -5, -3, -1];

% Status band for branch-switched invalid sample
patch(ax1, [1.5e-3, 7e-6, 7e-6, 1.5e-3], [0.032, 0.032, 0.185, 0.185], ...
    [0.97 0.88 0.89], 'EdgeColor', [0.85 0.65 0.67], 'LineStyle', ':', 'LineWidth', 0.55);
yline(ax1, 0.01, '--', 'Color', P(6, :), 'LineWidth', 0.85);
text(ax1, 1.28e-3, 0.0155, '1\%', 'Interpreter', 'latex', 'HorizontalAlignment', 'left', ...
    'FontSize', 7.0, 'Color', P(6, :));

gKeys = T.Case + " " + T.Topology + " " + T.Edge;
series = unique(gKeys, 'stable');
cols8 = [P(1, :); P(2, :); P(3, :); P(4, :); 0.55 0.28 0.18; 0.14 0.54 0.72; 0.45 0.56 0.18; 0.68 0.22 0.48];
mkrs8 = {'o', 's', '^', 'd', 'v', '>', '<', 'p'};
hc = gobjects(1, 8);
for j = 1:8
    mask = gKeys == series(j);
    hc(j) = plot(ax1, T.Eps(mask), T.StrictRelErrVsFD(mask), ['-', mkrs8{j}], ...
        'Color', cols8(j, :), 'LineWidth', 0.90, 'MarkerSize', 4.2, 'MarkerFaceColor', 'w');
end
bad = T.FDScheme == "both_sides_branch_switched";
scatter(ax1, T.Eps(bad), 0.078, 36, P(6, :), 'x', 'LineWidth', 1.5);
text(ax1, 7.6e-4, 0.078, 'S2 TPF (3$\leftarrow$1): branch switch (invalid)', ...
    'Interpreter', 'latex', 'FontSize', 6.9, 'Color', P(6, :));

sRef = abs(F.Eps - 7.8125e-5) < 1e-12;
scatter(ax1, F.Eps(sRef), F.RelativeError(sRef), 34, [0.10 0.10 0.10], 'filled', 'o');
mid = abs(T.Eps - 1e-4) < 1e-12;
text(ax1, 1.05e-4, 4.2e-4, sprintf('Refined: %.4f\\%%', 100*F.RelativeError(sRef)), ...
    'Interpreter', 'latex', 'FontSize', 6.8, 'HorizontalAlignment', 'center', ...
    'Color', [0.10 0.10 0.10], 'BackgroundColor', 'w', 'Margin', 0.8);

% Compact 4-col framed legend strictly inside ax1 lower empty band
shortLbls = strrep(strrep(series, ' [3 2]', '(3,2)'), ' [3 1]', '(3,1)');
lg1 = legend(ax1, hc, cellstr(shortLbls), 'NumColumns', 4, 'FontName', 'Times New Roman', ...
    'FontSize', 5.6, 'Box', 'on', 'EdgeColor', [0.2 0.2 0.2], 'LineWidth', 0.55, 'Color', 'w', ...
    'Location', 'south');
lg1.ItemTokenSize = [7, 4];
add_panel_heading(ax1, '(a) KKT-FD Consistency Across Perturbation Scales');
ax1.Title.String = {'KKT-FD Consistency', 'Across Perturbation Scales'};

% --- (b) Equal-axis parity scatter and near-zero inset ---
ax2 = axes(fig, 'Units', 'normalized', 'Position', pos(2, :));
style_ieee_axes(ax2, '$q_{\mathrm{KKT}}$', '$q_{\mathrm{FD}}$ ($\epsilon=10^{-4}$)');
x = T.StrictKKT(mid); y = T.ClosedLoopFD(mid);
rngB = [-0.30, 4.05];
plot(ax2, rngB, rngB, '--', 'Color', [0.45 0.45 0.45], 'LineWidth', 0.75);
scatter(ax2, x, y, 36, P(1, :), 'filled', 'MarkerEdgeColor', [0.05 0.15 0.35], 'LineWidth', 0.65);
xlim(ax2, rngB); ylim(ax2, rngB);
ax2.XTick = 0:1:4; ax2.YTick = 0:1:4;
text(ax2, 0.04, 0.93, sprintf('8 edges at $\\epsilon=10^{-4}$\nMax rel. err.: %.3f\\%%', 100*max(T.StrictRelErrVsFD(mid))), ...
    'Units', 'normalized', 'Interpreter', 'latex', 'VerticalAlignment', 'top', ...
    'FontSize', 7.3, 'BackgroundColor', 'w', 'EdgeColor', [0.25 0.25 0.25], 'LineWidth', 0.55, 'Margin', 2.0);

% Dashed zoom box around near-zero negative cluster + arrow to lower-right inset
rectangle(ax2, 'Position', [-0.14, -0.14, 0.28, 0.28], 'EdgeColor', P(5, :), 'LineStyle', '--', 'LineWidth', 0.65);
in2 = create_zoom_inset(fig, ax2, [0.495, 0.115, 0.455, 0.395]);
sm = [-0.046, 0.006];
plot(in2, sm, sm, '--', 'Color', [0.45 0.45 0.45], 'LineWidth', 0.60);
vSm = x >= sm(1) & x <= sm(2);
scatter(in2, x(vSm), y(vSm), 24, P(1, :), 'filled', 'MarkerEdgeColor', [0.05 0.15 0.35], 'LineWidth', 0.55);
xlim(in2, sm); ylim(in2, sm);
in2.XTick = [-0.04, -0.02, 0]; in2.YTick = [-0.04, -0.02, 0];
text(in2, 0.05, 0.94, 'Near-zero cluster', 'Units', 'normalized', 'VerticalAlignment', 'top', ...
    'FontName', 'Times New Roman', 'FontSize', 6.5, 'Color', [0.2 0.2 0.2]);
draw_data_arrow(fig, ax2, [0.14, 0.0], in2, [0.0, 0.35], P(5, :));
add_panel_heading(ax2, '(b) Directional gradient agreement');

% --- (c) Six-module normalized sensitivity error ---
ax3 = axes(fig, 'Units', 'normalized', 'Position', pos(3, :));
style_ieee_axes(ax3, 'Propagation module', 'Normalized error');
hBar3 = bar(ax3, 1:6, A.relativeError, 0.72, 'grouped');
hBar3(1).FaceColor = P(1, :); hBar3(1).EdgeColor = [0.15 0.15 0.15]; hBar3(1).LineWidth = 0.65;
hBar3(2).FaceColor = P(3, :); hBar3(2).EdgeColor = [0.15 0.15 0.15]; hBar3(2).LineWidth = 0.65;
ax3.YScale = 'log';
ax3.YMinorTick = 'off';
xlim(ax3, [0.4, 6.6]); ylim(ax3, [1e-11, 8e-3]);
set(hBar3, 'BaseValue', 1e-11);
ax3.XTick = 1:6;
ax3.TickLabelInterpreter = 'latex';
ax3.XTickLabel = {'$Dy^\star$', '$DU^\star$', '$Du^{\mathrm{A}}$', '$S_x$', '$S_a$', '$D\ell$'};
ax3.YTick = 10.^[-11, -9, -7, -5, -3];
lg3 = legend(ax3, hBar3, {'S1 active projection', 'S2 active safety'}, ...
    'FontName', 'Times New Roman', 'FontSize', 7.5, 'Box', 'on', 'EdgeColor', [0.2 0.2 0.2], ...
    'LineWidth', 0.6, 'Color', 'w', 'Location', 'northwest', 'NumColumns', 2);
lg3.ItemTokenSize = [13, 6];
add_panel_heading(ax3, '(c) Six-module sensitivity error');

% --- (d) Exclusive branch breakdown & edge-gradient validity ---
ax4 = axes(fig, 'Units', 'normalized', 'Position', pos(4, :));
style_ieee_axes(ax4, '20-vehicle scenario', 'Control edge samples (\%)');
hSt = bar(ax4, 1:4, A.branchPercent, 0.56, 'stacked');
bCols = [P(1, :); P(3, :); P(4, :); P(2, :); 0.66 0.66 0.66];
bLbls = {'Interior identity', 'Analytical Layer 1', 'Strict FD fallback', 'Active safety', 'Invalid / frozen'};
for j = 1:5
    hSt(j).FaceColor = bCols(j, :); hSt(j).EdgeColor = [0.15 0.15 0.15]; hSt(j).LineWidth = 0.6;
end
xlim(ax4, [0.4, 4.6]); ylim(ax4, [0, 165]);
ax4.XTick = 1:4; ax4.XTickLabel = {'TPF nom.', 'TPF drift', 'TPLF brake', 'TPF brake'};
ax4.XTickLabelRotation = 0;
ax4.YTick = 0:25:100;
for j = 1:4
    text(ax4, j, 102.0, sprintf('%.1f\\%%', 100 - A.branchPercent(j, 5)), ...
        'Interpreter', 'latex', 'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', ...
        'FontSize', 7.5, 'Color', [0.1 0.1 0.1]);
end
lg4 = legend(ax4, hSt, bLbls, 'NumColumns', 2, 'FontName', 'Times New Roman', ...
    'FontSize', 7.0, 'Box', 'on', 'EdgeColor', [0.2 0.2 0.2], 'LineWidth', 0.55, 'Color', 'w', ...
    'Location', 'north');
lg4.ItemTokenSize = [11, 5];
add_panel_heading(ax4, '(d) DMPC KKT and guarded branches');
end

%% =========================================================================
%  FIGURE 5: Core Mechanism Ablation (Dual-Channel & Terminal Sensitivity)
%  Shared topology legend and direct value labels.
% =========================================================================
function fig = make_fig5_ablation(resRoot, formalAbl, P)
fig = new_ieee_figure();
pos = grid_2x2(0.092, 0.030, 0.140, 0.126, 0.112, 0.150);

core = ["DualChannel_Fixed", "RunningOnly_Update", "DualChannel_NoTermGrad", "DualChannel_Update"];
topos = ["TPF", "TPLF"];
lossM = zeros(4, 2); edM = zeros(4, 2); duM = zeros(4, 2); gradM = zeros(4, 2); updM = zeros(4, 2);
for tj = 1:2
    for mi = 1:4
        fp = fullfile(formalAbl, topos(tj) + "_" + core(mi) + ".mat");
        M = SummarizeCLGAExperimentMetrics(fp, core(mi), NaN);
        lossM(mi, tj) = M.CommonTaskLoss_Fix20;
        edM(mi, tj)   = M.Ed_RMS;
        duM(mi, tj)   = M.DeltaU_RMS;
        gradM(mi, tj) = M.Grad_MaxAbsQ;
        S = load(fp, 'clga_results', 'clga_options');
        uw = 0;
        for v = 1:numel(S.clga_results.window_records)
            for w = S.clga_results.window_records{v}
                st = CLGA5FigWindowStats(w{1}, S.clga_options.tauQ);
                uw = uw + double(any(st.updated));
            end
        end
        updM(mi, tj) = uw;
    end
end

% Deadzone sensitivity check from canonical master CSV
tauTbl = readtable(fullfile(resRoot, 'paper_unified_20261202', 'TauQ_Sensitivity_Comparison.csv'), 'TextType', 'string');
tauSub = tauTbl((contains(tauTbl.Label, "RunningOnly") | contains(tauTbl.Label, "NoTermGrad")) & ismember(tauTbl.TauQ, [0, 1e-5]), :);
tau1e5Upd = 0; tau0Drift = 0;
for k = 1:height(tauSub)
    S = load(tauSub.MatFile(k), 'clga_results', 'clga_options');
    if S.clga_options.tauQ == 0
        tau0Drift = max(tau0Drift, max(abs(S.clga_results.c_hist(2:end, :, :) - S.clga_options.initialAuthorization), [], 'all', 'omitnan'));
    else
        for v = 1:numel(S.clga_results.window_records)
            for w = S.clga_results.window_records{v}
                st = CLGA5FigWindowStats(w{1}, S.clga_options.tauQ);
                tau1e5Upd = tau1e5Upd + double(any(st.updated));
            end
        end
    end
end

xLbls   = {'Fixed', 'Running-only', 'No term. grad.', 'CLGA-ZT-DMPC'};
subCaps = {'(a) Unified closed-loop task loss', '(b) Spacing error RMS', ...
           '(c) Control variation RMS', '(d) Peak window gradient and updates'};
yLbls   = {'$J_{\mathrm{fix20}}\ (\times 10^{-3})$', 'RMS $e_d$ (m)', ...
           'RMS $\Delta u$ (N$\cdot$m)', '$\max |\widehat{q}_{ij}[m]|$'};
mats    = {lossM * 1e3, edM, duM, gradM};

for j = 1:4
    ax = axes(fig, 'Units', 'normalized', 'Position', pos(j, :));
    style_ieee_axes(ax, '', yLbls{j});
    Y = mats{j};

    if j < 4
        limits = [1.88, 0.138, 154];
        ylim(ax, [0, limits(j)]);
    else
        ax.YScale = 'log';
        ax.YMinorTick = 'off';
        ylim(ax, [1e-8, 1.8]);
    end

    hb = bar(ax, 1:4, Y, 0.72, 'grouped');
    hb(1).FaceColor = P(3, :); hb(1).EdgeColor = [0.15 0.15 0.15]; hb(1).LineWidth = 0.65;
    hb(2).FaceColor = P(2, :); hb(2).EdgeColor = [0.15 0.15 0.15]; hb(2).LineWidth = 0.65;
    if j == 4, set(hb, 'BaseValue', 1e-8); end

    xlim(ax, [0.45, 4.55]); ax.XTick = 1:4; ax.XTickLabel = xLbls; ax.XTickLabelRotation = 20;

    if j == 1
        ax.YTick = [0, 0.5, 1.0, 1.5];
        for k = 1:2
            for m = 1:4
                text(ax, hb(k).XEndPoints(m), hb(k).YEndPoints(m) + 0.035, sprintf('%.3f', Y(m, k)), ...
                    'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', ...
                    'FontName', 'Times New Roman', 'FontSize', 6.8);
            end
        end
    elseif j == 2
        ax.YTick = [0, 0.03, 0.06, 0.09, 0.12];
        for k = 1:2
            for m = 1:4
                text(ax, hb(k).XEndPoints(m), hb(k).YEndPoints(m) + 0.0025, sprintf('%.3f', Y(m, k)), ...
                    'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', ...
                    'FontName', 'Times New Roman', 'FontSize', 6.8);
            end
        end
    elseif j == 3
        ax.YTick = [0, 50, 100, 150];
        for k = 1:2
            for m = 1:4
                text(ax, hb(k).XEndPoints(m), hb(k).YEndPoints(m) + 2.6, sprintf('%.1f', Y(m, k)), ...
                    'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', ...
                    'FontName', 'Times New Roman', 'FontSize', 6.8);
            end
        end
    else
        ax.YTick = 10.^[-8, -6, -4, -2, 0];
        for k = 1:2
            for m = 1:4
                lblStr = sprintf('%d', updM(m, k));
                if m == 1, lblStr = '0*'; end
                text(ax, hb(k).XEndPoints(m), max(hb(k).YEndPoints(m), 1.2e-8) * 1.45, lblStr, ...
                    'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', ...
                    'FontName', 'Times New Roman', 'FontSize', 7.2, ...
                    'FontWeight', choose(m == 4, 'bold', 'normal'), ...
                    'Tag', sprintf('UpdateCount_%d_%d', m, k));
            end
        end
        sci = compose('%.2e', tau0Drift); parts = split(sci, 'e');
        noteLines = { ...
            'Bar labels: updated windows (*off)', ...
            sprintf('$\\tau_q=10^{-5}$: %d ablation updates', tau1e5Upd), ...
            sprintf('$\\tau_q=0$: max drift $%s\\times 10^{%d}$', char(parts(1)), str2double(parts(2)))};
        text(ax, 0.50, 0.94, noteLines, 'Units', 'normalized', 'Interpreter', 'latex', ...
            'HorizontalAlignment', 'center', 'VerticalAlignment', 'top', 'FontSize', 6.7, ...
            'BackgroundColor', 'w', 'EdgeColor', [0.25 0.25 0.25], 'LineWidth', 0.55, 'Margin', 2.0);
    end
    add_panel_heading(ax, subCaps{j});
end

% Shared key uses the fills shown in each panel.
axLeg = axes(fig, 'Units', 'normalized', 'Position', [0.22 0.928 0.56 0.06], 'Visible', 'off');
hold(axLeg, 'on');
p1 = patch(axLeg, nan, nan, P(3, :), 'EdgeColor', [0.15 0.15 0.15], 'LineWidth', 0.65);
p2 = patch(axLeg, nan, nan, P(2, :), 'EdgeColor', [0.15 0.15 0.15], 'LineWidth', 0.65);
lg = legend(axLeg, [p1, p2], {'TPF', 'TPLF'}, ...
    'Orientation', 'horizontal', 'NumColumns', 2, 'Location', 'north', ...
    'FontName', 'Times New Roman', 'FontSize', 8.2, 'Box', 'on', ...
    'EdgeColor', [0.15 0.15 0.15], 'LineWidth', 0.65, 'Color', 'w');
lg.ItemTokenSize = [14, 8];
end

%% =========================================================================
%  Automated Zero-Trust openfig & Terminology Audit
% =========================================================================
function tbl = verify_ieee_figures(figDir, names, D, formalAbl, auxDir)
rows = {};
for k = 1:5
    fp = fullfile(figDir, names(k) + ".fig");
    f = openfig(fp, 'invisible');
    cObj = onCleanup(@() close(f));

    % Terminology & font check across all visible objects
    forb = 0; nonTimes = 0;
    allH = reshape(findall(f), 1, []);
    for h = allH
        if isa(h, 'matlab.graphics.axis.Axes') && ~strcmpi(h.FontName, 'Times New Roman')
            nonTimes = nonTimes + 1;
        end
        for prop = {'String', 'XTickLabel', 'YTickLabel', 'DisplayName'}
            if isprop(h, prop{1})
                v = h.(prop{1});
                if ischar(v) || isstring(v) || iscellstr(v)
                    s = lower(string(v));
                    forb = forb + nnz(contains(s, "v2.5") | contains(s, "legacy") | contains(s, "round10"));
                end
            end
        end
    end

    maxDiff = 0; pts = 0;
    if k == 1
        mf = squeeze(D.files(:, 1, D.selection));
        axAll = findall(f, 'Type', 'axes');
        for j = 1:2
            Sf = load(mf(j, 2)); Sr = load(mf(j, 1));
            [edF, evF] = tracking_errors(Sf); [edR, evR] = tracking_errors(Sr);
            Eset = {max(abs(edF),[],2), max(abs(evF),[],2)};
            Rset = {max(abs(edR),[],2), max(abs(evR),[],2)};
            for q = 1:2
                % Locate matching axes by curve match
                dMinF = Inf; dMinR = Inf;
                for a = axAll(:)'
                    lns = findall(a, 'Type', 'line');
                    for l = lns(:)'
                        yd = double(l.YData(:));
                        if numel(yd) == 181 && all(yd >= -1e-12)
                            dMinF = min(dMinF, max(abs(yd - Eset{q})));
                            dMinR = min(dMinR, max(abs(yd - Rset{q})));
                        end
                    end
                end
                maxDiff = max([maxDiff, dMinF, dMinR]);
                pts = pts + 362;
            end
        end
    elseif k == 2
        Sf = load(D.files(1, 1, D.selection(2)));
        w6 = Sf.clga_results.window_records{6};
        qRaw = zeros(18, 1);
        for wi = 1:18
            jE = find(all(w6{wi}.snapshot.edgeKeys == [6, 4], 2), 1);
            qRaw(wi) = w6{wi}.q_KKT(jE);
        end
        lns = findall(f, 'Type', 'line');
        dQ = Inf;
        for l = lns(:)'
            if numel(l.YData) == 18
                dQ = min(dQ, max(abs(double(l.YData(:)) - qRaw)));
            end
        end
        maxDiff = max(maxDiff, dQ); pts = 18;
    elseif k == 3
        R = load(fullfile(auxDir, 'ReachableSet_SingleState.mat'));
        bnd = [R.yBoundary - R.center; R.yBoundary(1, :) - R.center];
        lns = findall(f, 'Type', 'line');
        dB = Inf;
        for l = lns(:)'
            if numel(l.XData) == 73
                dB = min(dB, max(max(abs(double(l.XData(:)) - bnd(:,1))), max(abs(double(l.YData(:)) - bnd(:,2)))));
            end
        end
        maxDiff = max(maxDiff, dB); pts = 73;
    elseif k == 4
        A = load(fullfile(auxDir, 'GradientAudit_6Mod_Branches.mat'));
        bObjs = findall(f, 'Type', 'bar');
        % Find 6-module bars & 5-stack branch bars (check BOTH S1 and S2 columns)
        dMod1 = Inf; dMod2 = Inf; dSum = Inf;
        for b = bObjs(:)'
            if numel(b.YData) == 6
                dMod1 = min(dMod1, max(abs(double(b.YData(:)) - A.relativeError(:,1))));
                dMod2 = min(dMod2, max(abs(double(b.YData(:)) - A.relativeError(:,2))));
            end
        end
        dMod = max(dMod1, dMod2);
        % Stack check
        stBars = bObjs(arrayfun(@(b) numel(b.YData) == 4, bObjs));
        if numel(stBars) == 5
            stM = zeros(4, 5);
            for j = 1:5, stM(:, j) = double(stBars(j).YData(:)); end
            dSum = max(abs(sum(stM, 2) - 100));
        end
        maxDiff = max([maxDiff, dMod, dSum]); pts = 32;
    elseif k == 5
        core = ["DualChannel_Fixed", "RunningOnly_Update", "DualChannel_NoTermGrad", "DualChannel_Update"];
        rawLoss = zeros(4, 2);
        for tj = 1:2
            topos = ["TPF", "TPLF"];
            for mi = 1:4
                M = SummarizeCLGAExperimentMetrics(fullfile(formalAbl, topos(tj)+"_"+core(mi)+".mat"), core(mi), NaN);
                rawLoss(mi, tj) = M.CommonTaskLoss_Fix20 * 1e3;
            end
        end
        bObjs = findall(f, 'Type', 'bar');
        dL1 = Inf; dL2 = Inf;
        for b = bObjs(:)'
            if numel(b.YData) == 4
                dL1 = min(dL1, max(abs(double(b.YData(:)) - rawLoss(:,1))));
                dL2 = min(dL2, max(abs(double(b.YData(:)) - rawLoss(:,2))));
            end
        end
        maxDiff = max([maxDiff, dL1, dL2]); pts = 8;
    end
    passed = isfinite(maxDiff) && maxDiff < 1e-12 && forb == 0 && nonTimes == 0;
    rows(end+1, :) = {k, names(k), pts, maxDiff, forb, nonTimes, passed}; %#ok<AGROW>
    clear cObj;
end
tbl = cell2table(rows, 'VariableNames', {'Figure', 'Name', 'CheckedPoints', 'MaxAbsDiff', 'ForbiddenTerms', 'NonTimesAxes', 'Passed'});
end

%% =========================================================================
%  Style & Geometry Helpers
% =========================================================================
function fig = new_ieee_figure()
fig = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [1, 1, 18, 12]);
set(fig, 'DefaultAxesFontName', 'Times New Roman', 'DefaultAxesFontSize', 9.5, ...
         'DefaultTextFontName', 'Times New Roman', 'DefaultLegendFontName', 'Times New Roman');
end

function pos = grid_2x2(left, right, bottom, top, hGap, vGap)
w = (1 - left - right - hGap) / 2;
h = (1 - bottom - top - vGap) / 2;
pos = [ ...
    left,          bottom + h + vGap, w, h; ...
    left + w + hGap, bottom + h + vGap, w, h; ...
    left,          bottom,            w, h; ...
    left + w + hGap, bottom,            w, h];
end

function style_ieee_axes(ax, xLbl, yLbl)
hold(ax, 'on'); grid(ax, 'on');
% Match the 15-vehicle reference axes after scaling to the plotting width.
set(ax, 'FontName', 'Times New Roman', 'FontSize', 9.5, 'FontWeight', 'bold', 'LineWidth', 0.85, ...
    'XColor', [0.20 0.20 0.20], 'YColor', [0.20 0.20 0.20], ...
    'TickDir', 'out', 'TickLength', [0.010, 0.018], 'Box', 'off', 'Layer', 'bottom', ...
    'GridLineStyle', '-', 'GridColor', [0.62 0.62 0.62], 'GridAlpha', 0.20, ...
    'XMinorTick', 'off', 'YMinorTick', 'off', 'XMinorGrid', 'off', 'YMinorGrid', 'off', ...
    'TickLabelInterpreter', 'tex', 'Tag', 'PaperPanel');
if ~isempty(xLbl)
    xlabel(ax, xLbl, 'Interpreter', 'latex', 'FontSize', 10.5, 'FontWeight', 'bold', 'Color', 'k');
end
if ~isempty(yLbl)
    ylabel(ax, yLbl, 'Interpreter', 'latex', 'FontSize', 10.5, 'FontWeight', 'bold', 'Color', 'k');
end
end

function add_panel_heading(ax, caption)
text(ax, 0, 1.025, caption(1:3), 'Units', 'normalized', ...
    'VerticalAlignment', 'bottom', 'FontSize', 9, 'FontWeight', 'bold', 'Clipping', 'off');
title(ax, strtrim(caption(4:end)), 'Interpreter', 'none', 'FontWeight', 'bold', 'FontSize', 10);
end

function inAx = create_zoom_inset(fig, parent, frac)
p = parent.Position;
rect = [p(1) + frac(1)*p(3), p(2) + frac(2)*p(4), frac(3)*p(3), frac(4)*p(4)];
inAx = axes(fig, 'Units', 'normalized', 'Position', rect, 'Color', 'w', ...
    'FontName', 'Times New Roman', 'FontSize', 6.5, 'LineWidth', 0.55, ...
    'TickDir', 'out', 'TickLength', [0.018, 0.018], 'Box', 'on', 'Layer', 'bottom', ...
    'GridLineStyle', '-', 'GridColor', [0.78 0.78 0.78], 'GridAlpha', 0.35, ...
    'TickLabelInterpreter', 'latex', 'Tag', 'IEEEZoomInset');
hold(inAx, 'on'); grid(inAx, 'on');
end

function draw_data_arrow(fig, parentAx, dataStart, insetAx, insetFracEnd, col)
p = parentAx.Position; xl = parentAx.XLim; yl = parentAx.YLim;
x0 = min(max(p(1) + ((dataStart(1) - xl(1)) / (xl(2) - xl(1))) * p(3), 0.002), 0.998);
y0 = min(max(p(2) + ((dataStart(2) - yl(1)) / (yl(2) - yl(1))) * p(4), 0.002), 0.998);
ip = insetAx.Position;
x1 = min(max(ip(1) + insetFracEnd(1) * ip(3), 0.002), 0.998);
y1 = min(max(ip(2) + insetFracEnd(2) * ip(4), 0.002), 0.998);
annotation(fig, 'arrow', [x0, x1], [y0, y1], 'Color', col, 'LineWidth', 0.95, ...
    'HeadLength', 5.5, 'HeadWidth', 4.5, 'HeadStyle', 'vback2');
end

function h = draw_shade_band(ax, t, mask, yLim, col, alphaVal)
change = diff([false; mask(:); false]);
st = find(change == 1); en = find(change == -1) - 1;
dt = t(2) - t(1);
h = gobjects(1);
for j = 1:numel(st)
    a = t(st(j)); b = min(t(en(j)) + dt, t(end));
    hp = patch(ax, [a, b, b, a], yLim([1, 1, 2, 2]), col, 'FaceAlpha', alphaVal, ...
        'EdgeColor', 'none', 'HandleVisibility', 'off');
    if j == 1, h = hp; end
end
if ~isgraphics(h)
    h = patch(ax, nan, nan, col, 'FaceAlpha', alphaVal, 'EdgeColor', 'none');
end
end

function export_ieee_fig(fig, figDir, name)
for key = reshape(findall(fig, 'Type', 'legend'), 1, [])
    key.LineWidth = 0.50;
    key.EdgeColor = [0.30 0.30 0.30];
end
drawnow;
fig.Units = 'centimeters';
w = fig.Position(3); h = fig.Position(4);
savefig(fig, fullfile(figDir, name + ".fig"));
opts = {'Units', 'centimeters', 'Width', w, 'Height', h, 'Padding', 'figure', 'BackgroundColor', 'white'};
exportgraphics(fig, fullfile(figDir, name + ".png"), 'Resolution', 300, opts{:});
exportgraphics(fig, fullfile(figDir, name + ".pdf"), 'ContentType', 'vector', opts{:});
close(fig);
end

function [ed, ev] = tracking_errors(S)
ed = platoon_gaps(S) - S.d;
ev = S.Velocity - S.v0(:);
end

function gaps = platoon_gaps(S)
if isfield(S, 'Position'), p = S.Position; else, p = S.Postion; end
gaps = [S.x0(:) - p(:, 1), p(:, 1:end-1) - p(:, 2:end)];
end

function s = choose(flag, a, b)
if flag, s = a; else, s = b; end
end
