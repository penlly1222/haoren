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

% Exact IEEE palette inherited from PlotCLGAZTDMPCPaperCompact.m
P = [0 82 155; 200 55 45; 89 89 89; 217 217 217; 46 139 87; 31 90 153; 217 107 39] / 255;
shadePL  = [188 214 236] / 255;
shadeFDI = [238 206 204] / 255;

w = 17.6; h = 10.2;
figName = "Fig6_RAAD2026_MechanismComparison";
fig = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [1 1 w h], ...
    'DefaultAxesFontName', 'Times New Roman', 'DefaultTextFontName', 'Times New Roman', ...
    'DefaultLegendFontName', 'Times New Roman');
clean = onCleanup(@() close(fig));

xy = [0.082 0.588 0.382 0.290; 0.580 0.588 0.382 0.290; ...
      0.082 0.140 0.382 0.290; 0.580 0.140 0.382 0.290];

% --- Load archived datasets (read-only) ---
[L_ed, ed_L_ed]   = tracks(fullfile(dataDir, 'N20_TPF_EarlyPacketLoss_CLGA.mat'));
[R_ed, ed_R_ed]   = tracks(fullfile(dataDir, 'N20_TPF_EarlyPacketLoss_RAAD_Adapted.mat'));
[O_ed, ed_O_ed]   = tracks(fullfile(dataDir, 'N20_TPF_EarlyPacketLoss_OriginalDMPC_Equal.mat'));
assert(isequal(L_ed.time(:), R_ed.time(:), O_ed.time(:)));

L_sd = load(fullfile(p20Dir, 'N20_TPF_SlowDrift_Combined.mat'));
R_sd = load(fullfile(dataDir, 'N20_TPF_SlowDrift_Combined_RAAD_Adapted.mat'));
assert(isequal(L_sd.time(:), R_sd.time(:)));

[L_fdi, ed_L_fdi] = tracks(fullfile(p20Dir, 'N20_TPF_Formal_FDI_Mixed.mat'));
[R_fdi, ed_R_fdi] = tracks(fullfile(dataDir, 'N20_TPF_Formal_FDI_Mixed_RAAD_Adapted.mat'));
[O_fdi, ed_O_fdi] = tracks(fullfile(dataDir, 'N20_TPF_Formal_FDI_Mixed_OriginalDMPC_Equal.mat'));
assert(isequal(L_fdi.time(:), R_fdi.time(:), O_fdi.time(:)));

% =========================================================================
% Panel (a): Fairness validation under pure packet loss [0.1, 2.0) s
%   Cumulative unified closed-loop task loss \bar{J}_{fix20}(t) (x 10^-3),
%   whose endpoint at t = 18 s equals J_fix20 in Panel (d).
% =========================================================================
ax1 = panel(fig, xy(1, :), 'Time (s)', '$\bar{J}_{\mathrm{fix20}}(t)$ ($\times 10^{-3}$)');
t = L_ed.time(:);
yL1 = cumulative_task_loss_x1e3(L_ed);
yR1 = cumulative_task_loss_x1e3(R_ed);
yO1 = cumulative_task_loss_x1e3(O_ed);
xlim(ax1, [0 18]); xticks(ax1, 0:3:18);
ylim(ax1, [0 4.0]); yticks(ax1, 0:1:4);
hShade = shade(ax1, [0.1 2.0], [0 4.0], P(4, :), 0.30);
hO = curve(ax1, t, yO1, P(3, :), ':',  1.20);
hR = curve(ax1, t, yR1, P(2, :), '--', 1.20);
hL = curve(ax1, t, yL1, P(1, :), '-',  1.25);
letter(ax1, 1, 0.098);

% Shared top legend for panels (a), (c), (d)
topKey = legend_key(ax1, [hL hR hO hShade], ...
    {'CLGA-ZT-DMPC', 'RAAD-DMPC (adapted)', 'Original DMPC', 'Fault/attack intervals'}, 4, 'north');
topKey.ItemTokenSize = [13 7];

% =========================================================================
% Panel (b): Link-level weight contrast in SlowDrift_Combined
%   10<-9: packet loss [4.5, 6.0), [12.0, 13.0) s
%   18<-17: zero-delay mixed FDI [8.5, 10.5), [14.0, 15.5) s
% =========================================================================
ax2 = panel(fig, xy(2, :), 'Time (s)', 'Normalized link weight');
tc = L_sd.time(2:end); tc = tc(:);
wr = L_sd.clga_results.w_run_hist;
wCLGA_10_9  = wr(2:end, 10, 9)  ./ max(wr(2:end, 10, 9)  + wr(2:end, 10, 8),  1e-12);
wCLGA_18_17 = wr(2:end, 18, 17) ./ max(wr(2:end, 18, 17) + wr(2:end, 18, 16), 1e-12);
wRAAD_10_9  = R_sd.attention_weight_hist(2:end, 10, 9);
wRAAD_18_17 = R_sd.attention_weight_hist(2:end, 18, 17);

plSpans  = [4.5 6.0; 12.0 13.0];
fdiSpans = [8.5 10.5; 14.0 15.5];
xlim(ax2, [0 18]); xticks(ax2, 0:3:18);
ylim(ax2, [0 1.04]); yticks(ax2, 0:0.2:0.8);
shade(ax2, plSpans,  [0 1.04], shadePL,  0.35);
shade(ax2, fdiSpans, [0 1.04], shadeFDI, 0.35);
hb1 = curve(ax2, tc, wCLGA_10_9,  P(1, :), '-',  1.15);
hb2 = curve(ax2, tc, wRAAD_10_9,  P(2, :), '--', 1.15);
hb3 = curve(ax2, tc, wCLGA_18_17, P(5, :), '-',  1.20);
hb4 = curve(ax2, tc, wRAAD_18_17, P(7, :), '-.', 1.25);

% Clean unobtrusive window tags inside shaded columns just above data band
for ii = 1:size(plSpans, 1)
    text(ax2, mean(plSpans(ii, :)), 0.610, 'PL', 'HorizontalAlignment', 'center', ...
        'VerticalAlignment', 'bottom', 'FontSize', 6.8, 'Color', [0.15 0.35 0.55]);
end
for ii = 1:size(fdiSpans, 1)
    text(ax2, mean(fdiSpans(ii, :)), 0.610, 'FDI', 'HorizontalAlignment', 'center', ...
        'VerticalAlignment', 'bottom', 'FontSize', 6.8, 'Color', [0.60 0.18 0.15]);
end
lgB = legend_key(ax2, [hb1 hb2 hb3 hb4], ...
    {'CLGA ($10{\leftarrow}9$, PL)', 'RAAD ($10{\leftarrow}9$, PL)', ...
     'CLGA ($18{\leftarrow}17$, FDI)', 'RAAD ($18{\leftarrow}17$, FDI)'}, 2, 'north');
lgB.FontSize = 6.9;
lgB.ItemTokenSize = [11 6];
letter(ax2, 2, 0.098);

% =========================================================================
% Panel (c): Zero-delay 5-edge Mixed FDI tracking error (Formal_FDI_Mixed)
% =========================================================================
ax3 = panel(fig, xy(3, :), 'Time (s)', '$E_d^{\max}$ (m)');
t3 = L_fdi.time(:);
yL3 = max(abs(ed_L_fdi), [], 2);
yR3 = max(abs(ed_R_fdi), [], 2);
yO3 = max(abs(ed_O_fdi), [], 2);
spansFdi = intervals(t3, any(string(L_fdi.attack_effective_type_history) ~= "none", 2));
xlim(ax3, [0 18]); xticks(ax3, 0:3:18);
ylim(ax3, [0 4.0]); yticks(ax3, 0:1:4);
shade(ax3, spansFdi, [0 4.0], P(4, :), 0.30);
curve(ax3, t3, yO3, P(3, :), ':',  1.20);
curve(ax3, t3, yR3, P(2, :), '--', 1.20);
curve(ax3, t3, yL3, P(1, :), '-',  1.25);
letter(ax3, 3, 0.098);

% =========================================================================
% Panel (d): Cross-regime unified closed-loop task loss J_fix20 (log scale)
% =========================================================================
ax4 = panel(fig, xy(4, :), 'Test regime', '$J_{\mathrm{fix20}}$ ($\times 10^{-3}$)');
T = readtable(fullfile(tableDir, 'Table_Fig6_RAAD2026_Summary.csv'), 'TextType', 'string');
scenKeys = ["NoAttack", "EarlyPacketLoss", "SlowDrift_Combined", "Formal_FDI_Mixed"];
scenLabels = {'No attack', 'Early PL', 'Combined', 'Mixed FDI'};
methKeys = ["CLGA-ZT-DMPC", "RAAD-DMPC (adapted)", "Original DMPC"];
Ybar = zeros(4, 3);
for si = 1:4
    for mi = 1:3
        idx = T.Scenario == scenKeys(si) & T.Method == methKeys(mi);
        assert(nnz(idx) == 1, 'Missing summary row for %s / %s', scenKeys(si), methKeys(mi));
        Ybar(si, mi) = T.J_fix20_x1e3(idx);
    end
end
assert(max(abs([yL1(end), yR1(end), yO1(end)] - Ybar(2, :))) < 1e-12, ...
    'CLGA:Fig6CumLossMismatch', 'Panel (a) terminal cumulative loss must exactly match Panel (d).');
hBar = bar(ax4, 1:4, Ybar, 0.84, 'grouped', 'EdgeColor', [0.2 0.2 0.2], 'LineWidth', 0.55);
barColors = [P(1, :); P(2, :); P(3, :)];
for mi = 1:3
    hBar(mi).FaceColor = barColors(mi, :);
    hBar(mi).BaseValue = 0.5;
    check(hBar(mi), {'XData', 'YData'}, {1:4, Ybar(:, mi)});
end
set(ax4, 'YScale', 'log', 'YMinorTick', 'off', 'YMinorGrid', 'off');
xlim(ax4, [0.42 4.58]); xticks(ax4, 1:4); xticklabels(ax4, scenLabels);
ax4.XTickLabelRotation = 0;
ylim(ax4, [0.5 72]);
yticks(ax4, [0.5 1 2 5 10 25 50]);
yticklabels(ax4, {'0.5', '1', '2', '5', '10', '25', '50'});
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
        % Slight vertical lift on middle bar when adjacent bar has nearly identical height
        yMult = 1.09;
        if mi == 2
            nearLeft  = abs(log10(yv(si) / hBar(1).YEndPoints(si))) < 0.09;
            nearRight = abs(log10(yv(si) / hBar(3).YEndPoints(si))) < 0.09;
            if nearLeft || nearRight
                yMult = 1.38;
            end
        end
        text(ax4, xv(si) + xNudge(mi), yv(si) * yMult, lbl, 'HorizontalAlignment', 'center', ...
            'VerticalAlignment', 'bottom', 'FontSize', 5.9, 'Color', 'k');
    end
end
letter(ax4, 4, 0.098);

% Final global typography & legend alignment
center_key(topKey, 0.946);
assert(topKey.Position(1) > 0 && sum(topKey.Position([1 3])) < 1 && sum(topKey.Position([2 4])) < 1);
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

function letter(ax, k, drop)
text(ax, 0.5, -drop / ax.Position(4), sprintf('(%c)', 'a' + k - 1), 'Units', 'normalized', ...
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

function cLoss = cumulative_task_loss_x1e3(S)
% Exact cumulative contribution to CommonTaskLoss_Fix20 (x 10^-3),
% matching SummarizeCLGAExperimentMetrics.m so cLoss(end) == 1e3*CommonTaskLoss_Fix20.
if isfield(S, 'Position'), p = S.Position; else, p = S.Postion; end
v = S.Velocity;
idx = 2:size(p, 1);
gaps = [S.x0(:) - p(:, 1), p(:, 1:end-1) - p(:, 2:end)];
eD = gaps(idx, :) - S.d;
eV = [S.v0(idx), v(idx, 1:end-1)] - v(idx, :);
du = [S.U(2, :) - S.Torque(1, :); diff(S.U(idx, :), 1, 1)];
stepMean = mean((eD / 20.0).^2 + (eV / 5.0).^2 + 0.1 * (du / 1000.0).^2, 2, 'omitnan');
cLoss = [0; 1e3 * cumsum(stepMean) / numel(idx)];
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
