cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final');
addpath(genpath(pwd));
paramFile = fullfile(pwd, 'Parameters', 'PlatoonParameter_15veh_T18.mat');
tmpDir = tempname; mkdir(tmpDir);

% 1) Check S2 with physics-aligned drag+roll dMinVal
for topo = ["TPF", "TPLF"]
    if topo == "TPF", dataScale = 0.75; dMinVal = 17.66; else, dataScale = 1.50; dMinVal = 17.43; end
    scenSafe = struct('attack_type', "data_bias", 'attack_edges', [3, 1], 'attack_starts', 0.1, 'attack_ends', 1.5, ...
        'attack_type_by_edge', "data_bias", 'attack_pulses', struct('start_time', 0.1, 'end_time', 1.5, 'data_scale', dataScale, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
        'half_open_attack_intervals', true);
    opts = struct('enabled', true, 'enableUpdate', false, 'initialAuthorization', 0.5, 'Qfb', diag([18, 4]), 'rhoSens', 0.8, ...
        'dMin', dMinVal, 'safetyHorizon', 8, 'leadWorstBrake', -6.0, 'windowLength', 6, 'minValidSamples', 3, 'Num_step_override', 10, ...
        'resetWindowOnModeChange', false, 'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);
    if topo == "TPF"
        [~, fS] = SimulateTPF(scenSafe, tmpDir, 's2_tpf', false, "proposed", true, paramFile, [], struct('tpf_reference_mode', "zheng"), opts);
    else
        [~, fS] = SimulateTPLFProposed(scenSafe, tmpDir, 's2_tplf', false, true, paramFile, [], struct(), opts);
    end
    S = load(fS); wRec = S.clga_results.window_records{3}{1};
    s0 = wRec.snapshot.startStep; s1 = s0 + wRec.windowLengthActual - 1;
    modesV3 = S.clga_results.safety_mode_hist(s0:s1, 3);
    hActV3  = S.clga_results.safety_active_horizon_hist(s0:s1, 3);
    rep = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, S.clga_options, struct('computeFD', true, 'fdEpsList', [1e-3, 1e-4, 1e-5]));
    fprintf('S2 %s: modes=%s, hAct=%s, valid=[%d %d], qKKT=[%.4f %.4f]\n', ...
        char(topo), strjoin(modesV3', ','), mat2str(hActV3'), rep.edgeGradValid(1), rep.edgeGradValid(2), rep.q_KKT(1), rep.q_KKT(2));
    idxAct = find(modesV3 == "safety_upper_active", 1, 'first');
    if ~isempty(idxAct)
        fprintf('  idxAct=%d, max|DuApplied|=%.4g, sig=%s\n', idxAct, max(abs(rep.nominalBranch.diffRecs{idxAct}.DuApplied)), char(rep.nominalBranch.branchSignature));
    end
    for m = 1:2
        pe = rep.fdReport.perEdge(m);
        for ee = 1:3
            fprintf('  m=%d eps=%.0e scheme=%-28s absErr=%.3e\n', m, pe.eps(ee), char(pe.scheme(ee)), pe.absErr(ee));
        end
    end
end

% 2) Check real window settlement & replay for one-sided conflict vs compatible update (S1 at c0=1.0 and c0=0.0)
scenS1 = struct('attack_type', "data_bias", 'attack_edges', [3, 1], 'attack_starts', 0.4, 'attack_ends', 1.2, ...
    'attack_type_by_edge', "data_bias", 'attack_pulses', struct('start_time', 0.4, 'end_time', 1.2, 'data_scale', 12.0, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
    'half_open_attack_intervals', true);
for c0 = [1.0, 0.0]
    opts1 = struct('enabled', true, 'enableUpdate', true, 'initialAuthorization', c0, 'chiCap', 1.0, ...
        'Qfb', diag([18, 4]), 'rhoSens', 0.8, 'windowLength', 6, 'minValidSamples', 3, ...
        'learningRate', 50.0, 'tauQ', 1e-4, 'deltaMax', 0.15, ...
        'Num_step_override', 9, 'resetWindowOnModeChange', false, 'projFdEps', 1e-4, ...
        'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);
    [~, f1] = SimulateTPF(scenS1, tmpDir, sprintf('s1_c%.0f', 10*c0), false, "proposed", true, paramFile, [], struct('tpf_reference_mode', "zheng"), opts1);
    S1 = load(f1); w = S1.clga_results.window_records{3}{1};
    rep = ReplayCLGAWindow(w.snapshot, w.exogTape, w.cBefore, S1.clga_options, struct('computeFD', false, 'applyUpdate', true));
    fprintf('\nS1 TPF c0=%.1f:\n', c0);
    fprintf('  settle: sign=[%d %d], q=[%.5f %.5f], cBefore=[%.4f %.4f], cAfter=[%.4f %.4f], frozen=[%s, %s]\n', ...
        w.winOneSidedSign(1), w.winOneSidedSign(2), w.q_KKT(1), w.q_KKT(2), ...
        w.cBefore(1), w.cBefore(2), w.cAfter(1), w.cAfter(2), char(w.frozenReason(1)), char(w.frozenReason(2)));
    fprintf('  replay: sign=[%d %d], q=[%.5f %.5f], cAfter=[%.4f %.4f], frozen=[%s, %s]\n', ...
        rep.winOneSidedSign(1), rep.winOneSidedSign(2), rep.q_KKT(1), rep.q_KKT(2), ...
        rep.cAfter(1), rep.cAfter(2), char(rep.updateInfo.frozenReason(1)), char(rep.updateInfo.frozenReason(2)));
end
rmdir(tmpDir, 's');
