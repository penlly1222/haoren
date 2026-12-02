cd('C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final');
addpath(genpath(pwd));
tmpDir = tempname; mkdir(tmpDir);
[param20File, ~] = BuildCLGA20VehParameters(tmpDir);
baseOpts = struct('enabled', true, 'enableUpdate', false, 'initialAuthorization', 0.0, ...
    'chiCap', 1.0, 'windowLength', 10, 'minValidSamples', 5, 'learningRate', 5.0, ...
    'tauQ', 1e-3, 'deltaMax', 0.15, 'rhoSens', 1.0, 'dMin', 5.0, ...
    'safetyHorizon', 5, 'leadWorstBrake', -6.0, 'radarSeed', 202601);
legacyDiag = struct('enable_terminal_specific_admission', true, ...
    'terminal_admission_mode', "direct_evidence", 'allow_non20', true, 'tpf_reference_mode', "zheng");
scen = struct('attack_type', "none");

for hVal = [0.3, 0.5, 0.8]
    opts = baseOpts; opts.fallbackTimeHeadway = hVal; opts.fallbackNominalSpeed = 20.0;
    [~, f] = SimulateTPF(scen, tmpDir, sprintf('h%.1f', hVal), false, "proposed", true, param20File, [], legacyDiag, opts);
    S = load(f);
    gaps = [S.x0(:) - S.Position(:, 1), S.Position(:, 1:end-1) - S.Position(:, 2:end)];
    % CTH spacing error e_d_cth = (p_{i-1} - p_i) - (d + h*(v_i - 20))
    ed_cth = gaps(2:end, :) - (S.d + hVal * (S.Velocity(2:end, :) - 20.0));
    peakEdNom = max(abs(S.spacing_error(2:end, :)), [], 1);
    peakEdCth = max(abs(ed_cth), [], 1);
    peakEv    = max(abs(S.velocity_error(2:end, :)), [], 1);
    minGapVeh = min(gaps(2:end, :), [], 1);
    fprintf('\n=== h_fb = %.1f (MinGap=%.3f m, V3..V20 MaxEvAmp=%.3f, V3..V20 MaxEdCthAmp=%.3f) ===\n', ...
        hVal, min(minGapVeh), max(peakEv(4:end)./max(peakEv(3:end-1),1e-6)), ...
        max(peakEdCth(4:end)./max(peakEdCth(3:end-1),1e-6)));
    fprintf('Veh:    '); fprintf('%5d ', 1:20); fprintf('\n');
    fprintf('MinGap: '); fprintf('%5.2f ', minGapVeh); fprintf('\n');
    fprintf('PkEdNm: '); fprintf('%5.2f ', peakEdNom); fprintf('\n');
    fprintf('PkEdCt: '); fprintf('%5.2f ', peakEdCth); fprintf('\n');
    fprintf('PkEv:   '); fprintf('%5.2f ', peakEv); fprintf('\n');
end
rmdir(tmpDir, 's');
