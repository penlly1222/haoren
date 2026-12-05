function [metrics, decision] = RunCLGA5FigSupplement(run_id, skipExisting)
% Run the fixed-authorization cells and audit the complete factorial design.
if nargin < 1 || isempty(run_id), run_id = 'paper_5fig_20261205'; end
if nargin < 2, skipExisting = true; end
run_id = char(run_id);
assert(~isempty(regexp(run_id, '^paper_5fig_(?!plan_)[A-Za-z0-9_]+$', 'once')), ...
    'CLGA:UnsafePaperOutput', 'Use a new paper_5fig_ run identifier.');
root = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'results_clga_v25');
out = fullfile(root, run_id);
tableDir = fullfile(out, 'tables'); auxDir = fullfile(out, 'aux_data');
if ~isfolder(tableDir), mkdir(tableDir); end
if ~isfolder(auxDir), mkdir(auxDir); end
scenarios = ["SlowDrift_Combined", "Formal_FDI_Mixed"];
topologies = ["TPF", "TPLF"];
groups = ["A", "B", "C", "D"];
dirs = {fullfile(out, 'ab_fixed_pgo'), fullfile(root, 'package3_20261204', 'packet_gate_only'), ...
    fullfile(out, 'cd_fixed_dpf'), fullfile(root, 'paper_unified_20261202_platoon20')};
modes = ["packet_gate_only", "packet_gate_only", "dpf", "dpf"];
learns = [false, true, false, true];
for g = [1,3]
    labels = "N20_" + topologies(:) + "_" + scenarios + ".mat";
    if skipExisting && all(isfile(fullfile(dirs{g},labels)),'all')
        continue
    end
    [~, folder] = fileparts(dirs{g});
    RunCLGAV25Platoon20Experiments('ALL', fullfile(run_id, folder), skipExisting, scenarios, ...
        struct('admissionMode', modes(g), 'initialAuthorization', 0.5, 'enableUpdate', false));
end

files = strings(2, 2, 4);
rows = cell(16, 1);
idx = 0;
for g = 1:4
    for t = 1:2
        for s = 1:2
            idx = idx + 1;
            tag = "N20_" + topologies(t) + "_" + scenarios(s);
            file = fullfile(dirs{g}, tag + ".mat");
            files(t,s,g) = file;
            row = SummarizeCLGAExperimentMetrics(file, tag, NaN);
            S = load(file); c = S.clga_results; opts = S.clga_options;
            mode = "dpf";
            if isfield(opts, 'admissionMode'), mode = string(opts.admissionMode); end
            assert(mode == modes(g) && opts.enableUpdate == learns(g) && opts.initialAuthorization == 0.5, ...
                'CLGA:FactorialConfiguration', 'Wrong stored configuration in %s.', file);
            row.Group = groups(g); row.AdmissionMode = mode; row.GradientAuthorization = learns(g);
            row.Scenario = scenarios(s); row.AuthorizationPeakDeviation = 0;
            row.ControlEdgeSamples = 0; row.PacketGateViolations = 0;
            for e = 1:size(S.topology_edges, 1)
                i = S.topology_edges(e,1); j = S.topology_edges(e,2);
                auth = c.c_hist(2:end,i,j);
                assert(all(isfinite(auth)), 'Missing control-edge authorization in %s.', file);
                row.AuthorizationPeakDeviation = max(row.AuthorizationPeakDeviation, max(abs(auth-0.5)));
                row.ControlEdgeSamples = row.ControlEdgeSamples + numel(auth);
                if mode == "packet_gate_only" && g == 1
                    bad = S.lambda_run_history(2:end,i,j) ~= 1 | S.lambda_term_history(2:end,i,j) ~= 1 | ...
                        c.gate_hist(2:end,i,j) ~= double(c.packet_valid_hist(2:end,i,j));
                    row.PacketGateViolations = row.PacketGateViolations + nnz(bad);
                end
            end
            row.RealizedUpdateEdges = 0; row.UpdatedWinCnt = 0;
            row.DeadzoneHoldEdges = 0; row.FrozenOrInvalidEdges = 0;
            for v = 1:numel(c.window_records)
                for w = c.window_records{v}
                    a = CLGA5FigWindowStats(w{1}, opts.tauQ);
                    row.RealizedUpdateEdges = row.RealizedUpdateEdges + nnz(a.updated);
                    row.UpdatedWinCnt = row.UpdatedWinCnt + any(a.updated);
                    row.DeadzoneHoldEdges = row.DeadzoneHoldEdges + nnz(a.deadzone);
                    row.FrozenOrInvalidEdges = row.FrozenOrInvalidEdges + nnz(a.frozen);
                end
            end
            if ~learns(g)
                assert(row.Collision == 0 && row.SolverFail == 0 && row.FallbackCnt == 0 && ...
                    row.AuthorizationPeakDeviation == 0 && row.RealizedUpdateEdges == 0, ...
                    'CLGA:FixedControlVerification', 'Fixed run failed verification: %s.', file);
            end
            rows{idx} = row;
        end
    end
end
metrics = struct2table(vertcat(rows{:}));
A = metrics(metrics.Group == "A", :); B = metrics(metrics.Group == "B", :);
assert(sum(A.ControlEdgeSamples) == 26640 && sum(A.PacketGateViolations) == 0, ...
    'CLGA:PacketGateVerification', 'The packet-only fixed authorization audit failed.');
lossDelta = B.CommonTaskLoss_Fix20 - A.CommonTaskLoss_Fix20;
bHealthy = B.Collision == 0 & B.SolverFail == 0 & B.FallbackCnt == 0;
s = load(files(1,1,2));
if isfield(s, 'Position'), pos = s.Position; else, pos = s.Postion; end
peak = max(abs([s.x0(:)-pos(:,1), pos(:,1:end-1)-pos(:,2:end)] - s.d), [], 'all');
useAB = all(lossDelta < 0 & bHealthy) && peak <= 2.5;
selection = [3,4]; if useAB, selection = [1,2]; end
decision = struct('files', files, 'topologies', topologies, 'scenarios', scenarios, ...
    'selection', selection, 'selectedGroups', groups(selection), 'bMinusALoss', lossDelta, ...
    'bHealthy', bHealthy, 'bTpfDriftPeak', peak, 'bPass', useAB, 'metrics', metrics);
writetable(metrics, fullfile(tableDir, 'Table2_20Veh_ABCD_2x2_Matrix.csv'));
save(fullfile(auxDir, 'ab_cd_decision.mat'), 'decision');
fprintf('Selected groups %s, B peak TPF drift %.6g m.\n', strjoin(decision.selectedGroups, '/'), peak);
end
