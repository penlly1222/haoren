function [scoreTable, alarmTable, timingTable] = RecomputeRound8Audit()
% Rebuild paper audit tables from the unchanged Round 8 MAT files.
outDir = fileparts(mfilename('fullpath'));
abl = readtable(fullfile(outDir, 'Ablation15_Comparison.csv'), 'TextType', 'string');
formal = readtable(fullfile(outDir, 'Formal20_Comparison.csv'), 'TextType', 'string');

for k = 1:height(abl)
    row = abl(k, :);
    anchor = abl.Label == row.Topology + "_DualChannel_Update";
    cfg = load(archive_path(outDir, abl.MatFile(anchor)), 'clga_options');
    opts = cfg.clga_options;
    assert(opts.firstStepDeltaUPolicy == "equilibrium_init" && ...
        ~opts.lossUseCTHSpacing && all(opts.radarNoiseStd == 0) && isempty(opts.occlusionSchedule));

    path = archive_path(outDir, row.MatFile);
    S = load(path, 'Position', 'Velocity', 'Torque', 'U', 'x0', 'v0');
    N = size(S.Position, 1);
    gaps = [S.x0(1:N) - S.Position(:, 1), S.Position(:, 1:end-1) - S.Position(:, 2:end)];
    assert(all(abs(gaps(1, :) - 20) < 1e-9));
    ed = gaps(2:end, :) - 20;
    ev = [S.v0(1:N) - S.Velocity(:, 1), S.Velocity(:, 1:end-1) - S.Velocity(:, 2:end)];
    du = diff([S.Torque(1, :); S.U(2:end, :)], 1, 1);
    ld = opts.q_d * (ed / opts.d_s).^2;
    lv = opts.q_v * (ev(2:end, :) / opts.v_s).^2;
    lu = opts.q_du * (du / opts.u_s).^2;
    score = ld + lv + lu;
    assert(all(isfinite(score), 'all'));
    parity = NaN;
    if ~endsWith(row.Label, "_Legacy_DPF")
        trace = load(path, 'clga_results');
        parity = max(abs(score - trace.clga_results.task_loss_hist(2:end, :)), [], 'all');
        assert(isfinite(parity) && parity <= 1e-10);
    end
    record = struct('Label', row.Label, 'Topology', row.Topology, ...
        'VehSteps', numel(score), 'MeanTaskLoss', mean(score, 'all'), ...
        'MeanSpacingLoss', mean(ld, 'all'), 'MeanSpeedLoss', mean(lv, 'all'), ...
        'MeanTorqueChangeLoss', mean(lu, 'all'), 'MaxOnlineLossDifference', parity, ...
        'FormalSpacingRMS_m', row.Ed_RMS, 'FormalVelocityRMS_mps', row.Ev_RMS, ...
        'FormalTorqueVariationRMS_Nm', row.DeltaU_RMS, 'Collision', row.Collision, ...
        'MatFile', row.MatFile);
    scoreRows(k, 1) = record; %#ok<AGROW>
end

alarmRows = struct([]);
for k = 1:height(formal)
    row = formal(k, :);
    S = load(archive_path(outDir, row.MatFile), 'Ts', 'wall_clock_time_per_control_step', ...
        'clga_results', 'topology_edges', 'attack_configuration', 'attack_edge_history', 'lambda_run_history');
    R = S.clga_results;
    ctrl = 2:numel(S.wall_clock_time_per_control_step);
    wall = S.wall_clock_time_per_control_step(ctrl);
    dt = S.Ts;
    fd = sum(R.term_fd_time_hist(ctrl, :), 'all', 'omitnan');
    main = sum(R.proj_solve_time_hist(ctrl, :), 'all', 'omitnan');
    total = sum(wall, 'omitnan');
    stat = R.safety_status_hist(ctrl, :);
    witness = R.proj_valid_hist(ctrl, :);
    unavailable = ~witness(1:end-1, :);
    record = struct('Label', row.Label, 'Topology', row.Topology, ...
        'WholeStepTimeSum_s', total, 'MainTerminalProjection_s', main, 'TerminalDirectionalFD_s', fd, ...
        'TerminalShare_pct', 100 * (main + fd) / total, 'ExtraTerminalSolves', row.ExtraTermSolves, ...
        'VehStepP95_ms', row.VehStep_P95_ms, 'VehStepMax_ms', row.VehStep_Max_ms, ...
        'VehStepsOverTs', row.VehSteps_Over_Ts, 'PlatoonStepP95_ms', row.PlatoonStep_P95_ms, ...
        'PlatoonStepMax_ms', row.PlatoonStep_Max_ms, 'PlatoonStepsOverTs', nnz(wall > dt), ...
        'PlatoonSteps', numel(ctrl), 'SafetyProvenNonempty', nnz(stat == "proven_nonempty"), ...
        'SafetyProvenEmpty', nnz(stat == "proven_empty"), 'SafetyNoLeadObservation', nnz(stat == "unverified_no_lead_obs"), ...
        'WitnessUnavailableWithNextSample', nnz(unavailable), 'WitnessRecoveredNextSample', ...
        nnz(unavailable & witness(2:end, :)), 'MatFile', row.MatFile);
    assert(record.PlatoonStepsOverTs == row.PlatoonSteps_Over_Ts);
    timingRows(k, 1) = record; %#ok<AGROW>
    if row.AttackPos_Obs + row.AttackPos_Unobs > 0
        counted = evidence_counts(S, ctrl, row);
        if isempty(alarmRows)
            alarmRows = counted;
        else
            alarmRows = [alarmRows; counted]; %#ok<AGROW>
        end
    end
end

scoreTable = struct2table(scoreRows);
alarmTable = struct2table(alarmRows);
timingTable = struct2table(timingRows);
assert(height(scoreTable) == 12 && height(timingTable) == 12);
writetable(scoreTable, fullfile(outDir, 'Ablation15_CommonScore.csv'));
writetable(alarmTable, fullfile(outDir, 'Formal20_DetectionEvidence.csv'));
writetable(timingTable, fullfile(outDir, 'Formal20_TimingAudit.csv'));
fprintf('AUDIT_OK scores=%d evidence_rows=%d timing=%d\n', height(scoreTable), height(alarmTable), height(timingTable));
end

function path = archive_path(outDir, original)
% Use the current result root so moving the archive on Windows is supported.
s = replace(string(original), char(92), "/");
[~, resultName] = fileparts(outDir);
rel = extractAfter(s, "/" + resultName + "/");
assert(isscalar(rel) && strlength(rel) > 0 && ~ismissing(rel), 'Invalid archive path.');
path = fullfile(outDir, rel);
assert(isfile(path), 'Missing archived input %s.', path);
end

function rows = evidence_counts(S, ctrl, scenario)
E = S.topology_edges;
A = S.attack_configuration.attack_edges;
R = S.clga_results;
pos = false(numel(ctrl), size(E, 1));
obs = pos;
alarm = pos;
closed = pos;
status = strings(size(pos));
for e = 1:size(E, 1)
    i = E(e, 1);
    j = E(e, 2);
    m = A(:, 1) == i & A(:, 2) == j;
    pos(:, e) = any(logical(S.attack_edge_history(ctrl, m)), 2);
    obs(:, e) = logical(R.obs_available_hist(ctrl, i, j));
    closed(:, e) = R.gate_hist(ctrl, i, j) == 0;
    alarm(:, e) = S.lambda_run_history(ctrl, i, j) < 0.90 | closed(:, e);
    status(:, e) = R.evidence_status_hist(ctrl, i, j);
end
assert(nnz(pos & obs) == scenario.AttackPos_Obs && nnz(pos & ~obs) == scenario.AttackPos_Unobs);
assert(abs(nnz(~alarm & pos) / nnz(pos) - scenario.Det_FNR) < 1e-12);
assert(abs(nnz(alarm & ~pos) / nnz(~pos) - scenario.Det_FPR) < 1e-12);
rows = struct([]);
for state = reshape(unique(status), 1, [])
    m = status == state;
    for isObserved = [true, false]
        mask = m & (obs == isObserved);
        if ~any(mask, 'all'), continue; end
        p = nnz(mask & pos);
        n = nnz(mask & ~pos);
        fn = nnz(mask & pos & ~alarm);
        fp = nnz(mask & ~pos & alarm);
        record = struct('Label', scenario.Label, 'Topology', scenario.Topology, ...
            'EvidenceStatus', state, 'Observed', isObserved, 'EdgeSteps', p + n, ...
            'GateClosed', nnz(mask & closed), 'AttackPositive', p, 'AttackNegative', n, ...
            'FalseNegative', fn, 'FalsePositive', fp, ...
            'FNR', fn / p, 'FPR', fp / n);
        if isempty(rows)
            rows = record;
        else
            rows(end + 1, 1) = record; %#ok<AGROW>
        end
    end
end
end

