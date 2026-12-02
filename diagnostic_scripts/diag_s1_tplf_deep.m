cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final');
addpath(genpath(pwd));
paramFile = fullfile(pwd, 'Parameters', 'PlatoonParameter_15veh_T18.mat');
tmpDir = tempname; mkdir(tmpDir);

scenProj = struct( ...
    'attack_type', "data_bias", 'attack_edges', [3, 1], 'attack_starts', 0.4, 'attack_ends', 1.2, ...
    'attack_type_by_edge', "data_bias", ...
    'attack_pulses', struct('start_time', 0.4, 'end_time', 1.2, 'data_scale', 12.0, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
    'half_open_attack_intervals', true);
opts = struct( ...
    'enabled', true, 'enableUpdate', false, ...
    'initialAuthorization', 0.5, 'Qfb', diag([18, 4]), 'rhoSens', 0.8, ...
    'windowLength', 6, 'minValidSamples', 3, 'Num_step_override', 9, ...
    'resetWindowOnModeChange', false, 'projFdEps', 1e-4, ...
    'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);

[~, fP] = SimulateTPLFProposed(scenProj, tmpDir, 's1_tplf', false, true, paramFile, [], struct(), opts);
S = load(fP);
wRec = S.clga_results.window_records{3}{1};
rep = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, S.clga_options, struct('computeFD', false));

% Inspect t=4 terminal FD in DifferentiateCLGAStep directly
st4 = rep.nominalBranch.stepRecs{4};
d3  = rep.nominalBranch.diffRecs{3};
fprintf('=== S1 TPLF t=4 Nominal Projection ===\n');
fprintf('  branch=%s, P=%d, L1=%s, L2=%s, sig=%s\n', ...
    char(st4.proj.branch), st4.proj.projectionActive, char(st4.proj.layer1Status), char(st4.proj.layer2Status), char(st4.proj.branchSignature));
fprintf('  yBar_T = [%.8f, %.8f], yStar_T = [%.8f, %.8f]\n', st4.proj.yBar_T(1), st4.proj.yBar_T(2), st4.proj.yStar_T(1), st4.proj.yStar_T(2));
fprintf('  U_wit(14:20) = %s\n', mat2str(st4.proj.U_wit(14:20)', 6));
fprintf('  lb(1)=%.3f, ub(1)=%.3f\n', st4.lb(1), st4.ub(1));

% Test pPlus / pMinus with skipLayer2 = true vs false
fdOpts = S.clga_options;
fdOpts.projectionMaxStarts = 1; fdOpts.projSkipStep1ForActiveFD = true; fdOpts.projSkipLayer2ForActiveFD = true;
for m = 1:2
    dY = rep.nominalBranch.diffRecs{4}.DyBar(:, m)';
    dX = d3.sensNext.Sx(:, m)';
    for epsT = [1e-4, 5e-5, 1e-5]
        pP = ProjectCLGATerminal(st4.X0 + epsT*dX, st4.proj.yBar_T + epsT*dY, st4.Vehicle_Type, st4.Np, st4.Ts, st4.lb, st4.ub, st4.proj.U_wit, fdOpts);
        pM = ProjectCLGATerminal(st4.X0 - epsT*dX, st4.proj.yBar_T - epsT*dY, st4.Vehicle_Type, st4.Np, st4.Ts, st4.lb, st4.ub, st4.proj.U_wit, fdOpts);
        dR = (pP.yStar_T - st4.proj.yStar_T) / epsT;
        dL = (st4.proj.yStar_T - pM.yStar_T) / epsT;
        dC = (pP.yStar_T - pM.yStar_T) / (2*epsT);
        fprintf('  m=%d eps=%.0e | sig+=%s | sig-=%s\n', m, epsT, char(pP.branchSignature), char(pM.branchSignature));
        fprintf('             | dR=[%.6f,%.6f] dL=[%.6f,%.6f] dC=[%.6f,%.6f]\n', dR(1), dR(2), dL(1), dL(2), dC(1), dC(2));
    end
end

% Also check which step & signature part changed in ReplayCLGAWindow for edge 2 at eps=1e-3, 1e-4, 1e-5
fprintf('\n=== S1 TPLF ReplayCLGAWindow step-by-step signatures for edge 2 ===\n');
nomSig = split(rep.nominalBranch.branchSignature, ";");
for epsV = [1e-3, 1e-4, 1e-5]
    cP = wRec.cBefore; cP(2) = cP(2) + epsV;
    cM = wRec.cBefore; cM(2) = cM(2) - epsV;
    rP = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, cP, S.clga_options, struct('computeFD', false));
    rM = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, cM, S.clga_options, struct('computeFD', false));
    sP = split(rP.nominalBranch.branchSignature, ";");
    sM = split(rM.nominalBranch.branchSignature, ";");
    fprintf('eps=%.0e:\n', epsV);
    for t = 1:numel(nomSig)
        if nomSig(t) ~= sP(t) || nomSig(t) ~= sM(t)
            fprintf('  t=%d DIFF:\n    nom: %s\n    +  : %s\n    -  : %s\n', t, char(nomSig(t)), char(sP(t)), char(sM(t)));
        end
    end
end
rmdir(tmpDir, 's');
