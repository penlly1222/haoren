cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final');
addpath(genpath(pwd));
paramFile = fullfile(pwd, 'Parameters', 'PlatoonParameter_15veh_T18.mat');
tmpDir = tempname; mkdir(tmpDir);

% 1) S1 TPLF t=6 edge 1
scenProj = struct('attack_type', "data_bias", 'attack_edges', [3, 1], 'attack_starts', 0.4, 'attack_ends', 1.2, ...
    'attack_type_by_edge', "data_bias", 'attack_pulses', struct('start_time', 0.4, 'end_time', 1.2, 'data_scale', 12.0, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
    'half_open_attack_intervals', true);
opts = struct('enabled', true, 'enableUpdate', false, 'initialAuthorization', 0.5, 'Qfb', diag([18, 4]), 'rhoSens', 0.8, ...
    'windowLength', 6, 'minValidSamples', 3, 'Num_step_override', 9, 'resetWindowOnModeChange', false, 'projFdEps', 1e-4, ...
    'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);
[~, fP] = SimulateTPLFProposed(scenProj, tmpDir, 's1_tplf', false, true, paramFile, [], struct(), opts);
S = load(fP); wRec = S.clga_results.window_records{3}{1};
rep = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, S.clga_options, struct('computeFD', false));
st6 = rep.nominalBranch.stepRecs{6};
d5 = rep.nominalBranch.diffRecs{5};
d6 = rep.nominalBranch.diffRecs{6};
fprintf('=== S1 TPLF t=6 edge 1 ===\n');
fprintf('nom sig: %s (L1=%s L2=%s)\n', char(st6.proj.branchSignature), char(st6.proj.layer1Status), char(st6.proj.layer2Status));
fdOpts = S.clga_options; fdOpts.projectionMaxStarts = 1; fdOpts.projSkipStep1ForActiveFD = true; fdOpts.projSkipLayer2ForActiveFD = true;
dY = d6.DyBar(:, 1)'; dX = d5.sensNext.Sx(:, 1)';
for epsT = [1e-4, 5e-5]
    pP = ProjectCLGATerminal(st6.X0 + epsT*dX, st6.proj.yBar_T + epsT*dY, st6.Vehicle_Type, st6.Np, st6.Ts, st6.lb, st6.ub, st6.proj.U_wit, fdOpts);
    pM = ProjectCLGATerminal(st6.X0 - epsT*dX, st6.proj.yBar_T - epsT*dY, st6.Vehicle_Type, st6.Np, st6.Ts, st6.lb, st6.ub, st6.proj.U_wit, fdOpts);
    fprintf('  eps=%.0e dR=%s dL=%s\n', epsT, mat2str((pP.yStar_T - st6.proj.yStar_T)/epsT, 6), mat2str((st6.proj.yStar_T - pM.yStar_T)/epsT, 6));
    fprintf('    sig+: %s\n    sig-: %s\n', char(pP.branchSignature), char(pM.branchSignature));
end

% 2) S2 TPF & TPLF eps=1e-3 diff
for topo = ["TPF", "TPLF"]
    if topo == "TPF", dataScale = 0.75; dMinVal = 17.80; else, dataScale = 1.50; dMinVal = 17.55; end
    scenSafe = struct('attack_type', "data_bias", 'attack_edges', [3, 1], 'attack_starts', 0.1, 'attack_ends', 1.5, ...
        'attack_type_by_edge', "data_bias", 'attack_pulses', struct('start_time', 0.1, 'end_time', 1.5, 'data_scale', dataScale, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
        'half_open_attack_intervals', true);
    opts2 = struct('enabled', true, 'enableUpdate', false, 'initialAuthorization', 0.5, 'Qfb', diag([18, 4]), 'rhoSens', 0.8, ...
        'dMin', dMinVal, 'safetyHorizon', 8, 'leadWorstBrake', -6.0, 'windowLength', 6, 'minValidSamples', 3, 'Num_step_override', 10, ...
        'resetWindowOnModeChange', false, 'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);
    if topo == "TPF"
        [~, fS] = SimulateTPF(scenSafe, tmpDir, 's2_tpf', false, "proposed", true, paramFile, [], struct('tpf_reference_mode', "zheng"), opts2);
    else
        [~, fS] = SimulateTPLFProposed(scenSafe, tmpDir, 's2_tplf', false, true, paramFile, [], struct(), opts2);
    end
    S2 = load(fS); w2 = S2.clga_results.window_records{3}{1};
    rN = ReplayCLGAWindow(w2.snapshot, w2.exogTape, w2.cBefore, S2.clga_options, struct('computeFD', false));
    cP = w2.cBefore; cP(2) = cP(2) + 1e-3;
    cM = w2.cBefore; cM(2) = cM(2) - 1e-3;
    rP = ReplayCLGAWindow(w2.snapshot, w2.exogTape, cP, S2.clga_options, struct('computeFD', false));
    rM = ReplayCLGAWindow(w2.snapshot, w2.exogTape, cM, S2.clga_options, struct('computeFD', false));
    sN = split(rN.nominalBranch.branchSignature, ";");
    sP = split(rP.nominalBranch.branchSignature, ";");
    sM = split(rM.nominalBranch.branchSignature, ";");
    fprintf('\n=== S2 %s edge 2 eps=1e-3 DIFF ===\n', char(topo));
    for t = 1:numel(sN)
        if sN(t) ~= sP(t) || sN(t) ~= sM(t)
            fprintf('  t=%d:\n    nom: %s\n    +  : %s\n    -  : %s\n', t, char(sN(t)), char(sP(t)), char(sM(t)));
        end
    end
end
rmdir(tmpDir, 's');
