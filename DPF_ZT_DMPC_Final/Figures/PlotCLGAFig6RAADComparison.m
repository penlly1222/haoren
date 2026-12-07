function out = PlotCLGAFig6RAADComparison(outputRunId, auditOnly)
% PlotCLGAFig6RAADComparison Draw and point-by-point audit the standalone
% IEEE double-column Fig. 6 comparing CLGA-ZT-DMPC against RAAD-DMPC
% (adapted from Gao et al., 2026) and Original DMPC on the 20-vehicle TPF
% common platform.
%
% Matches the exact visual grammar and strict verification checks of
% PlotCLGAZTDMPCPaperCompact.m (Times New Roman, normal font weight,
% borderless legends, horizontal-only subtle grid, zero insets, exact
% point-by-point .fig readback verification).

if nargin < 1 || isempty(outputRunId), outputRunId = 'paper_fig6_raad_20261206'; end
if nargin < 2, auditOnly = false; end

projectRoot = fileparts(fileparts(mfilename('fullpath')));
outDir = fullfile(projectRoot, 'results_clga_v25', outputRunId);
dataDir = fullfile(outDir, 'data');
figDir = fullfile(outDir, 'figures');
tableDir = fullfile(outDir, 'tables');
p20Dir = fullfile(projectRoot, 'results_clga_v25', 'paper_unified_20261202_platoon20');
if ~auditOnly
    if ~isfolder(figDir), mkdir(figDir); end
    if ~isfolder(tableDir), mkdir(tableDir); end
end

% Exact IEEE palette inherited from PlotCLGAZTDMPCPaperCompact.m (unified FDI / Packet loss fills)
P = [0 82 155; 200 55 45; 89 89 89; 217 217 217; 46 139 87; 31 90 153; 217 107 39] / 255;
shadeFDI = [166 94 196] / 255;
shadePL  = [245 176 36] / 255;
alphaFDI = 0.18;
alphaPL  = 0.28;

w = 17.6; h = 9.8;
figName = "Fig6_RAAD2026_MechanismComparison";
fig = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [1 1 w h], ...
    'DefaultAxesFontName', 'Times New Roman', 'DefaultTextFontName', 'Times New Roman', ...
    'DefaultLegendFontName', 'Times New Roman');
clean = onCleanup(@() close(fig));

% Crisp 2x2 layout matching Fig. 1 proportions:
%   Top row:    (a) Packet-loss link weight   | (b) Zero-delay FDI link weight
%   Bottom row: (c) Zero-delay FDI error      | (d) Cross-regime unified task loss
xy = [0.087 0.578 0.375 0.312; 0.581 0.578 0.375 0.312; ...
      0.087 0.145 0.375 0.312; 0.581 0.145 0.375 0.312];

% Load archived data
spacedDir = fullfile(projectRoot, 'results_clga_v25', 'paper_5fig_compact_20261205', 'slowdrift_spaced_t30');
L_sd = load(fullfile(spacedDir, 'N20_TPF_SlowDriftSpacedT30_GroupD_CLGADPF.mat'));
R_sd = load(fullfile(spacedDir, 'N20_TPF_SlowDriftSpacedT30_RAAD_Adapted.mat'));
assert(isequal(L_sd.time(:), R_sd.time(:)));

[L_fdi, ed_L_fdi] = tracks(fullfile(p20Dir, 'N20_TPF_Formal_FDI_Mixed.mat'));
[R_fdi, ed_R_fdi] = tracks(fullfile(dataDir, 'N20_TPF_Formal_FDI_Mixed_RAAD_Adapted.mat'));
[O_fdi, ed_O_fdi] = tracks(fullfile(dataDir, 'N20_TPF_Formal_FDI_Mixed_OriginalDMPC_Equal.mat'));
assert(isequal(L_fdi.time(:), R_fdi.time(:), O_fdi.time(:)));

tc = L_sd.time(2:end); tc = tc(:);
wr = L_sd.clga_results.w_run_hist;
wCLGA_10_9  = wr(2:end, 10, 9)  ./ max(wr(2:end, 10, 9)  + wr(2:end, 10, 8),  1e-12);
wCLGA_18_17 = wr(2:end, 18, 17) ./ max(wr(2:end, 18, 17) + wr(2:end, 18, 16), 1e-12);
wRAAD_10_9  = R_sd.attention_weight_hist(2:end, 10, 9);
wRAAD_18_17 = R_sd.attention_weight_hist(2:end, 18, 17);
plSpans  = [4.5 6.0; 18.5 19.5];
fdiSpans = [8.5 10.5; 20.5 22.0];

% =========================================================================
% Panel (a): Link weight under Packet Loss (edge 10<-9) — BOTH methods drop it
% =========================================================================
ax1 = panel(fig, xy(1, :), '', 'Normalized link weight');
xlim(ax1, [0 30]); xticks(ax1, 0:5:30);
ylim(ax1, [0 0.85]); yticks(ax1, 0:0.2:0.8);
shade(ax1, plSpans, [0 0.85], shadePL, alphaPL);
curve(ax1, tc, wRAAD_10_9, P(2, :), '--', 1.25);
curve(ax1, tc, wCLGA_10_9, P(1, :), '-',  1.30);
text(ax1, 12.25, 0.72, 'Both drop bad link', 'HorizontalAlignment', 'center', ...
    'VerticalAlignment', 'middle', 'FontSize', 7.1, 'Color', [0.22 0.22 0.22]);
letter(ax1, 1, 0.056, "Packet-loss link weight (10\leftarrow9)");

% =========================================================================
% Panel (b): Link weight under Zero-Delay FDI (edge 18<-17) — RAAD is blind
% =========================================================================
ax2 = panel(fig, xy(2, :), '', 'Normalized link weight');
xlim(ax2, [0 30]); xticks(ax2, 0:5:30);
ylim(ax2, [0 0.85]); yticks(ax2, 0:0.2:0.8);
shade(ax2, fdiSpans, [0 0.85], shadeFDI, alphaFDI);
curve(ax2, tc, wRAAD_18_17, P(2, :), '--', 1.25);
curve(ax2, tc, wCLGA_18_17, P(1, :), '-',  1.30);
text(ax2, 15.0, 0.70, 'RAAD stays $\approx 0.56$ (misses FDI)', 'HorizontalAlignment', 'center', ...
    'VerticalAlignment', 'middle', 'FontSize', 7.2, 'Color', P(2, :), 'Interpreter', 'latex');
text(ax2, 15.6, 0.18, {'CLGA suppresses', 'to $\approx 0.03$'}, 'HorizontalAlignment', 'center', ...
    'VerticalAlignment', 'middle', 'FontSize', 7.0, 'Color', P(1, :), 'Interpreter', 'latex');
letter(ax2, 2, 0.056, "Zero-delay FDI link weight (18\leftarrow17)");

% =========================================================================
% Panel (c): Zero-delay 5-edge Mixed FDI tracking error (Formal_FDI_Mixed)
% =========================================================================
ax3 = panel(fig, xy(3, :), 'Time (s)', '$E_d^{\max}$ (m)');
t3 = L_fdi.time(:);
yL3 = max(abs(ed_L_fdi), [], 2);
yR3 = max(abs(ed_R_fdi), [], 2);
yO3 = max(abs(ed_O_fdi), [], 2);
fdiTypeHist = string(L_fdi.attack_effective_type_history);
assert(all(fdiTypeHist(:) == "none" | fdiTypeHist(:) == "mixed"), ...
    'CLGA:Fig6UnexpectedAttackType', 'Expected pure FDI attack types in Formal_FDI_Mixed.');
spansFdi = intervals(t3, any(fdiTypeHist ~= "none", 2));
xlim(ax3, [0 18]); xticks(ax3, 0:3:18);
ylim(ax3, [0 4.0]); yticks(ax3, 0:1:4);
hFDI = shade(ax3, spansFdi, [0 4.0], shadeFDI, alphaFDI);
hPLKey = patch(ax3, [NaN NaN NaN NaN], [NaN NaN NaN NaN], shadePL, ...
    'FaceAlpha', alphaPL, 'EdgeColor', 'none', 'HandleVisibility', 'off');
hO = curve(ax3, t3, yO3, P(3, :), ':',  1.20);
hR = curve(ax3, t3, yR3, P(2, :), '--', 1.25);
hL = curve(ax3, t3, yL3, P(1, :), '-',  1.30);
text(ax3, 17.5, 3.15, sprintf('RAAD: %.2f m', max(yR3)), 'HorizontalAlignment', 'right', ...
    'VerticalAlignment', 'middle', 'FontSize', 7.0, 'Color', P(2, :));
text(ax3, 17.5, 0.90, sprintf('CLGA: %.2f m', max(yL3)), 'HorizontalAlignment', 'right', ...
    'VerticalAlignment', 'middle', 'FontSize', 7.0, 'Color', P(1, :));
letter(ax3, 3, 0.105, "Spacing error under zero-delay FDI");
topKey = legend_key(ax3, [hL hR hO hFDI hPLKey], ...
    {'CLGA-ZT-DMPC', 'RAAD-DMPC (adapted)', 'Original DMPC', 'FDI', 'Packet loss'}, 5, 'north');
topKey.Orientation = 'horizontal';
topKey.NumColumns = 5;
topKey.ItemTokenSize = [12 7];

% =========================================================================
% Panel (d): Cross-regime unified closed-loop task loss J_fix20 (log scale)
% =========================================================================
ax4 = panel(fig, xy(4, :), 'Test regime', '$J_{\mathrm{fix20}}$ ($\times 10^{-3}$)');
T = readtable(fullfile(tableDir, 'Table_Fig6_RAAD2026_Summary.csv'), 'TextType', 'string');
scenKeys = ["NoAttack", "EarlyPacketLoss", "SlowDrift_Combined", "Formal_FDI_Mixed"];
scenLabels = {'No attack', 'Packet loss', 'Combined', 'Mixed FDI'};
methKeys = ["CLGA-ZT-DMPC", "RAAD-DMPC (adapted)", "Original DMPC"];
Ybar = zeros(4, 3);
for si = 1:4
    for mi = 1:3
        idx = T.Scenario == scenKeys(si) & T.Method == methKeys(mi);
        assert(nnz(idx) == 1, 'Missing summary row for %s / %s', scenKeys(si), methKeys(mi));
        Ybar(si, mi) = T.J_fix20_x1e3(idx);
    end
end
hBar = bar(ax4, 1:4, Ybar, 0.80, 'grouped', 'EdgeColor', [0.2 0.2 0.2], 'LineWidth', 0.55);
barColors = [P(1, :); P(2, :); P(3, :)];
for mi = 1:3
    hBar(mi).FaceColor = barColors(mi, :);
    hBar(mi).BaseValue = 0.5;
    check(hBar(mi), {'XData', 'YData'}, {1:4, Ybar(:, mi)});
end
set(ax4, 'YScale', 'log', 'YMinorTick', 'off', 'YMinorGrid', 'off');
xlim(ax4, [0.42 4.58]); xticks(ax4, 1:4); xticklabels(ax4, scenLabels);
ax4.XTickLabelRotation = 0;
ylim(ax4, [0.5 75]);
yticks(ax4, [0.5 1 2 5 10 25 50]);
yticklabels(ax4, {'0.5', '1', '2', '5', '10', '25', '50'});

% Tight, non-floating bar labels right above every bar
xNudge = [-0.045, 0.0, 0.045];
for mi = 1:3
    yv = hBar(mi).YEndPoints;
    xv = hBar(mi).XEndPoints;
    for si = 1:4
        if yv(si) >= 9.5
            lbl = sprintf('%.1f', yv(si));
        else
            lbl = sprintf('%.2f', yv(si));
        end
        dx = xNudge(mi);
        if si == 1 && mi == 2, dx = -0.025; end
        if si == 2 && mi == 1, dx = -0.080; end
        if si == 2 && mi == 2, dx = -0.015; end
        if si >= 3 && mi == 2, dx = -0.040; end
        if si >= 3 && mi == 3, dx =  0.060; end
        text(ax4, xv(si) + dx, yv(si) * 1.07, lbl, 'HorizontalAlignment', 'center', ...
            'VerticalAlignment', 'bottom', 'FontSize', 6.1, 'Color', 'k');
    end
end
plReduction   = 100 * (1 - Ybar(2, 2) / Ybar(2, 3));
combReduction = 100 * (1 - Ybar(3, 1) / Ybar(3, 2));
fdiReduction  = 100 * (1 - Ybar(4, 1) / Ybar(4, 2));
text(ax4, 2.00, 8.2,  sprintf('RAAD -%.0f%%', plReduction), ...
    'HorizontalAlignment', 'center', 'Color', P(2, :), 'FontSize', 6.6);
text(ax4, 3.00, 14.5, sprintf('CLGA -%.0f%%', combReduction), ...
    'HorizontalAlignment', 'center', 'Color', P(1, :), 'FontSize', 6.6);
text(ax4, 3.92, 46.5, sprintf('CLGA -%.0f%%', fdiReduction), ...
    'HorizontalAlignment', 'center', 'Color', P(1, :), 'FontSize', 6.6);
letter(ax4, 4, 0.105, "Overall task loss across 4 regimes");

% Final global typography & legend alignment
center_key(topKey, 0.948);
assert(topKey.Position(1) > 0 && sum(topKey.Position([1 3])) < 1 && sum(topKey.Position([2 4])) < 1 ...
    && topKey.Position(2) > xy(1, 2) + xy(1, 4) + 0.008);
set(findall(fig, '-property', 'FontWeight'), 'FontWeight', 'normal');
expected = getappdata(fig, 'CompactExpected');
rmappdata(fig, 'CompactExpected');
drawnow;

base = fullfile(figDir, figName);
if ~auditOnly
    args = {'Units', 'centimeters', 'Width', w, 'Height', h, 'Padding', 'figure', 'BackgroundColor', 'white'};
    savefig(fig, base + ".fig");
    exportgraphics(fig, base + ".pdf", 'ContentType', 'vector', args{:});
    exportgraphics(fig, base + ".png", 'Resolution', 300, args{:});
end

row = verify_figure(base + ".fig", figName, 4, expected);
checks = cell2table(row, 'VariableNames', {'Name', 'Panels', 'Insets', 'CheckedPoints', 'MaxAbsDiff', ...
    'ForbiddenTerms', 'NonTimesAxes', 'BoldObjects', 'BoxedLegends', 'VerticalGridAxes', 'OtherStyleFailures', 'Passed'});
if ~auditOnly
    writetable(checks, fullfile(tableDir, 'Figure6_RAAD2026_DataChecks.csv'));
end
assert(checks.Passed, 'CLGA:Fig6AuditFailed', 'Fig. 6 data/style audit failed.');
assert(checks.MaxAbsDiff == 0, 'CLGA:Fig6ReadbackMismatch', 'Fig. 6 readback error nonzero: %g', checks.MaxAbsDiff);
out = struct('figureBase', base, 'checks', checks, 'Ybar', Ybar);
end

function a = panel(f, pos, x, y)
a = axes(f, 'Units', 'normalized', 'Position', pos, 'Tag', 'CompactDataPanel', ...
    'FontName', 'Times New Roman', 'FontWeight', 'normal', 'FontSize', 8, ...
    'Box', 'on', 'LineWidth', 0.70, 'TickDir', 'in', 'TickLength', [0.014 0.02], 'Layer', 'top', ...
    'XColor', 'k', 'YColor', 'k', 'XGrid', 'off', 'YGrid', 'on', 'GridAlpha', 0.20, ...
    'GridColor', [0.78 0.78 0.78], 'GridLineStyle', '-', 'XMinorGrid', 'off', 'YMinorGrid', 'off', ...
    'TickLabelInterpreter', 'latex', 'NextPlot', 'add');
xlabel(a, x, 'Interpreter', 'latex', 'FontSize', 8.5);
ylabel(a, y, 'Interpreter', 'latex', 'FontSize', 8.5);
end

function letter(ax, k, drop, subtitle)
text(ax, 0.5, -drop / ax.Position(4), sprintf('(%c) %s', 'a' + k - 1, subtitle), 'Units', 'normalized', ...
    'HorizontalAlignment', 'center', 'VerticalAlignment', 'top', 'Clipping', 'off', ...
    'FontSize', 8.5, 'Tag', 'CompactPanelLetter');
end

function lg = legend_key(a, h, names, cols, place)
lg = legend(a, h, names, 'FontName', 'Times New Roman', 'FontSize', 7.8, 'Interpreter', 'latex', ...
    'Box', 'off', 'NumColumns', cols, 'Location', place, 'AutoUpdate', 'off');
lg.ItemTokenSize = [14 7];
end

function center_key(lg, y)
drawnow;
p = lg.Position; p(1) = (1 - p(3)) / 2; p(2) = y - p(4) / 2; lg.Position = p;
end

function h = curve(a, x, y, color, lineStyle, width)
h = plot(a, x, y, lineStyle, 'Color', color, 'LineWidth', width);
check(h, {'XData', 'YData'}, {x, y});
end

function h = shade(a, spans, lim, color, alpha)
for i = 1:size(spans, 1)
    x = spans(i, [1 2 2 1]); y = lim([1 1 2 2]);
    hp = patch(a, x, y, color, 'FaceAlpha', alpha, 'EdgeColor', 'none', 'HandleVisibility', 'off');
    check(hp, {'XData', 'YData'}, {x, y});
    if i == 1, h = hp; end
end
end

function spans = intervals(t, mask)
t = t(:); change = diff([false; mask(:); false]);
ends = find(change == -1);
next = [t; t(end) + median(diff(t))];
spans = [t(change(1:end-1) == 1), min(next(ends), t(end))];
end

function [S, ed, ev, gaps] = tracks(path)
S = load(path);
if isfield(S, 'Position'), p = S.Position; else, p = S.Postion; end
gaps = [S.x0(:) - p(:, 1), p(:, 1:end-1) - p(:, 2:end)];
ed = gaps - S.d; ev = S.Velocity - S.v0(:);
end

function check(h, properties, source)
fig = ancestor(h, 'figure');
expected = getappdata(fig, 'CompactExpected');
key = sprintf('CompactDatum_%03d', numel(expected) + 1);
h.Tag = key;
record = struct('Tag', key, 'Properties', {properties}, 'Source', {source});
if isempty(expected), expected = record; else, expected(end+1) = record; end
setappdata(fig, 'CompactExpected', expected);
end

function row = verify_figure(file, name, count, expected)
fig = openfig(file, 'new', 'invisible'); clean = onCleanup(@() close(fig));
ax = findall(fig, 'Type', 'axes', 'Tag', 'CompactDataPanel');
other = numel(findall(fig, 'Type', 'axes')) - numel(ax);
letters = findall(fig, 'Type', 'text', 'Tag', 'CompactPanelLetter');
badTerms = 0; bold = 0; bad = double(numel(letters) ~= count); worst = 0; number = 0;
for h = reshape(findall(fig), 1, [])
    if isprop(h, 'FontWeight'), bold = bold + strcmpi(h.FontWeight, 'bold'); end
    for prop = {'String', 'DisplayName', 'XTickLabel', 'YTickLabel'}
        if ~isprop(h, prop{1}), continue; end
        v = h.(prop{1});
        if ischar(v) || isstring(v) || iscellstr(v)
            badTerms = badTerms + nnz(contains(lower(string(v)), ["v2.5", "legacy", "round10"]));
        end
    end
end
for a = reshape(ax, 1, [])
    bad = bad + ~(strcmp(a.Box, 'on') && abs(a.LineWidth - 0.70) < 1e-12 && a.FontSize == 8 ...
        && strcmp(a.TickDir, 'in') && strcmp(a.YGrid, 'on') && abs(a.GridAlpha - 0.20) < 1e-12 ...
        && isempty(a.Title.String) && a.XLabel.FontSize == 8.5 && a.YLabel.FontSize == 8.5);
end
wrongFonts = nnz(~strcmpi({ax.FontName}, 'Times New Roman'));
lg = findall(fig, 'Type', 'legend'); boxes = nnz(strcmp({lg.Box}, 'on'));
vertical = nnz(strcmp({ax.XGrid}, 'on'));
for e = expected
    h = findall(fig, 'Tag', e.Tag); assert(isscalar(h), 'Missing or duplicate data tag %s.', e.Tag);
    for p = 1:numel(e.Properties)
        v = h.(e.Properties{p}); s = e.Source{p};
        if ~isequaln(v(:), s(:))
            assert(numel(v) == numel(s) && isequal(isnan(v(:)), isnan(s(:))));
            valid = isfinite(v(:)) & isfinite(s(:));
            if ~isequaln(v(~valid), s(~valid)), worst = Inf; end
            delta = abs(v(valid) - s(valid)); worst = max([worst; delta(:)]);
        end
    end
    number = number + numel(e.Source{end});
end
passed = numel(ax) == count && other == 0 && worst < 1e-12 && ~any([badTerms, bold, bad, wrongFonts, boxes, vertical]);
row = {name, numel(ax), other, number, worst, badTerms, wrongFonts, bold, boxes, vertical, bad, passed};
end
