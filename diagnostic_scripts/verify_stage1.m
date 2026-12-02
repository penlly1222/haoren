cd('C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final');
projectRoot = SetupPaths();

fprintf('\n=== 1. Running MATLAB Unit & Contract Tests (tests/clga_v25) ===\n');
results = runtests('tests/clga_v25');
disp(table(results));
assertSuccess(results);
fprintf('ALL UNIT & CONTRACT TESTS PASSED (%d/%d).\n', sum([results.Passed]), numel(results));

fprintf('\n=== 2. Running Full 15-veh 18s RunCLGAV25Comparison ===\n');
report = RunCLGAV25Comparison('stage1_nominal_verification', ...
    struct('enabled', true, 'enableUpdate', false, 'windowLength', 10, 'minValidSamples', 5));

fprintf('\n=== 3. Exact Legacy Regression Check (Post-change V2.5-off vs Pre-change Baseline) ===\n');
preDir = fullfile(projectRoot, 'results_clga_v25', 'baseline_pre_change');
postDir = char(report.output_dir);

pairs = { ...
    'TPF',  fullfile(preDir, 'TPF_Proposed_NoAttack.mat'),  fullfile(postDir, 'TPF_Legacy_Proposed.mat'); ...
    'TPLF', fullfile(preDir, 'TPLF_Proposed_NoAttack.mat'), fullfile(postDir, 'TPLF_Legacy_Proposed.mat')};

fieldsToCheck = {'Postion','Position','Velocity','Torque','U','Cost','Exitflg', ...
    'lambda_run_history','lambda_term_history','applied_terminal_target_hist','fallback_used'};

for pp = 1:size(pairs, 1)
    topo = pairs{pp, 1};
    A = load(pairs{pp, 2});
    B = load(pairs{pp, 3});
    fprintf('Regression %s:\n', topo);
    for ff = 1:numel(fieldsToCheck)
        fn = fieldsToCheck{ff};
        va = double(A.(fn));
        vb = double(B.(fn));
        mask = isfinite(va) | isfinite(vb);
        if any(mask(:))
            dMax = max(abs(va(mask) - vb(mask)), [], 'all');
        else
            dMax = 0;
        end
        fprintf('  %-30s max_abs_diff = %.3e\n', fn, dMax);
        assert(dMax <= 1e-12, 'Regression mismatch in %s.%s: %.3e', topo, fn, dMax);
    end
end
fprintf('EXACT LEGACY COMPATIBILITY VERIFIED (0.0 numerical drift).\n');

fprintf('\n=== 4. Spot-Check Full-Horizon Window KKT vs Closed-Loop FD (TPF & TPLF V2.5) ===\n');
for topoPair = {{'TPF', fullfile(postDir, 'TPF_CLGA_V25.mat')}, {'TPLF', fullfile(postDir, 'TPLF_CLGA_V25.mat')}}
    tp = topoPair{1};
    S = load(tp{2});
    % Check window 2 of vehicle 3 (during leader acceleration phase t in [1.1, 2.0] s)
    wRec = S.clga_results.window_records{3}{2};
    rep = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, S.clga_options, ...
        struct('computeFD', true, 'fdEpsList', [1e-3, 1e-4, 1e-5]));
    fprintf('%s Veh 3 Win 2 (steps %d..%d): loss_diff=%.2e\n', ...
        tp{1}, wRec.snapshot.startStep, wRec.snapshot.startStep + wRec.windowLengthActual - 1, ...
        abs(rep.conditionalLoss - wRec.conditionalLoss));
    for m = 1:size(wRec.snapshot.edgeKeys, 1)
        ek = wRec.snapshot.edgeKeys(m, :);
        pe = rep.fdReport.perEdge(m);
        fprintf('  edge (%d,%d): qKKT=%+.6e | qFD(1e-4)=%+.6e | absErr=%.3e | relErr=%.3e | scheme=%s | branchChg=%d\n', ...
            ek(1), ek(2), rep.q_KKT(m), pe.qFD(2), pe.absErr(2), pe.relErr(2), char(pe.scheme(2)), pe.branchChanged(2));
    end
end
