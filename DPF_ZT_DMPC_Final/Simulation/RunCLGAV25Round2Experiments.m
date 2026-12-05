function RunCLGAV25Round2Experiments(run_id, mode)
% RunCLGAV25Round2Experiments Executes Round 2 verification & experiment suites
% under a fresh run_id in results_clga_v25/<run_id>/.
%
% Modes:
%   "TPF"   : 15/20-veh TPF Task 1 revocation + 20-veh TPF Task 2 aligned disturbance
%             + 20-veh TPF Task 4 paired SlowDrift_Combined (Fixed vs Dynamic)
%   "TPLF"  : 15/20-veh TPLF Task 1 revocation regression + 20-veh TPLF Task 2 aligned
%             disturbance + 20-veh TPLF Task 4 paired SlowDrift_Combined (Fixed vs Dynamic)
%   "DIAG"  : Task 3 S1/S2 branch-aware FD & projection witness scope CSVs
%             + Legacy 11-field compatibility regression vs baseline_pre_change
%   "PAPER_DIAG": S1/S2 exports without requiring legacy baseline data.
%   "MERGE" : Merge TPF + TPLF CSVs, extract SlowDrift (6,4)&(14,12) edge trajectories,
%             extract Task 1 unstabilized cascade diagnostics & timing breakdown tables
%   "ALL"   : Run TPF, TPLF, DIAG, MERGE sequentially.
%   "R8_REVOKE_C0_H00"/"R8_REVOKE_C0_H08" : 20-vehicle TPF zero-dose pair.
%   "R8_REVOKE_GATE_H00"/"R8_REVOKE_GATE_H08" : TPF gate outage and reopening pair.
%   "R9_CTH_C0", "R9_CTH_RECOVERY" and "R9_CTH_STRESS" : automatic effective-weight CTH checks.
%   "R7_STEP4" : fixed snapshots and active-projection direction validation.
%   "R7_STEP5", "R7_STEP5_TPF", "R7_STEP5_TPLF" : 20-vehicle comparisons after R7_STEP4.
%   "R10_{TPF|TPLF}_{H0|C0|RECOVERY|STRESS|DYNAMIC}" : 20-vehicle paired fallback and safety checks.

if nargin < 1 || isempty(run_id)
    run_id = 'round2_20261129';
else
    run_id = char(run_id);
end
if nargin < 2 || isempty(mode)
    mode = "ALL";
else
    mode = upper(string(mode));
end

expDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(expDir);
SetupPaths();

rootOut = fullfile(projectRoot, 'results_clga_v25', run_id);
subDirs = {'revocation', 'disturb_aligned', 'slowdrift_paired', 's1_s2_branch_diag', ...
           'legacy_regression', 'cth_lifecycle', 'slowdrift_cth08', 'latency_ab', ...
           'dual_channel_diag', 'step0_manifest', 'step1_radar_bound', 'step2_disturb_replay', ...
           'step3_strict_terminal_fd', 'step4_abnormal_window_events', 'original_h0_closed_loop', ...
           'r7_step1_2_3_patches', 'r7_step4_terminal_blend', 'r7_step5_platoon_compare', 'logs'};
for k = 1:numel(subDirs)
    dPath = fullfile(rootOut, subDirs{k});
    if ~exist(dPath, 'dir')
        mkdir(dPath);
    end
end

param15File = fullfile(projectRoot, 'Parameters', 'PlatoonParameter_15veh_T18.mat');
param20File = fullfile(rootOut, 'PlatoonParameter_20veh_T18_Constructed.mat');
if ~isfile(param20File)
    [param20File, paramMeta] = BuildCLGA20VehParameters(rootOut);
else
    P20 = load(param20File, 'Num_veh', 'is_constructed_platoon', 'source_parameter_file', ...
        'source_vehicle_map', 'vehicle_16_to_20_provenance');
    paramMeta = struct('paramPath', string(param20File), 'Num_veh', P20.Num_veh, ...
        'is_constructed_platoon', P20.is_constructed_platoon, ...
        'source_parameter_file', P20.source_parameter_file, ...
        'source_vehicle_map', P20.source_vehicle_map, ...
        'vehicle_16_to_20_provenance', P20.vehicle_16_to_20_provenance);
end

if mode == "ALL" || mode == "TPF"
    run_topology_suite("TPF", rootOut, param15File, param20File, paramMeta);
end
if mode == "ALL" || mode == "TPLF"
    run_topology_suite("TPLF", rootOut, param15File, param20File, paramMeta);
end
if mode == "ALL" || mode == "DIAG" || mode == "PAPER_DIAG"
    run_s1_s2_branch_export(rootOut, param15File);
end
if mode == "ALL" || mode == "DIAG"
    run_legacy_11field_regression(rootOut, projectRoot, param15File);
end
if mode == "ALL" || mode == "MERGE"
    merge_and_analyze_round2(rootOut);
end
if mode == "R3_ALL" || mode == "R3_TPF_OCC"
    run_r3_tpf_occlusion_and_ab(rootOut, param20File, paramMeta);
end
if mode == "R3_ALL" || mode == "R3_CTH_LIFECYCLE"
    run_r3_cth_lifecycle_and_slowdrift("TPF", rootOut, param20File, paramMeta);
end
if mode == "R3_ALL" || mode == "R3_TPLF_AND_DIAG"
    run_r3_tplf_suite(rootOut, param20File, paramMeta);
    run_s1_s2_branch_export(rootOut, param15File);
    run_legacy_11field_regression(rootOut, projectRoot, param15File);
end
if mode == "R3_ALL" || mode == "R3_MERGE"
    merge_and_analyze_round3(rootOut, projectRoot);
end
if mode == "R4_ALL" || mode == "R4_TASK1"
    run_r4_task1_hard_braking(rootOut, param20File, paramMeta);
end
if mode == "R4_ALL" || mode == "R4_TASK2"
    run_r4_task2_tpf_cth_diagnosis(rootOut, projectRoot, param20File, paramMeta);
end
if mode == "R4_ALL" || mode == "R4_TASK3"
    run_r4_task3_real_packet_loss(rootOut, projectRoot, param20File, paramMeta);
end
if mode == "R4_ALL" || mode == "R4_LEGACY"
    run_legacy_11field_regression(rootOut, projectRoot, param15File);
end
if mode == "R5_ALL" || mode == "R5_TASK1"
    run_r5_task1_safety_and_packet_loss(rootOut, projectRoot, param20File, paramMeta);
end
if mode == "R5_ALL" || mode == "R5_TASK2"
    run_r5_task2_dual_channel_step32_veh3(rootOut, projectRoot);
end
if mode == "R5_ALL" || mode == "R5_TASK3"
    run_r5_task3_ramped_degraded_gate(rootOut, projectRoot, param20File, paramMeta);
end
if mode == "R5_ALL" || mode == "R5_LEGACY"
    run_legacy_11field_regression(rootOut, projectRoot, param15File);
end
if mode == "R6_ALL" || mode == "R6_STEP0"
    run_r6_step0_lock_baseline_and_config(rootOut, projectRoot, param15File, param20File, paramMeta);
end
if mode == "R6_ALL" || mode == "R6_STEP1"
    run_r6_step1_radar_error_bound(rootOut, param20File, paramMeta);
end
if mode == "R6_ALL" || mode == "R6_STEP2"
    run_r6_step2_disturbed_window_replay(rootOut, projectRoot, param20File, paramMeta);
end
if mode == "R6_ALL" || mode == "R6_STEP3"
    run_r6_step3_strict_terminal_projection_fd(rootOut, param15File);
end
if mode == "R6_ALL" || mode == "R6_STEP4"
    run_r6_step4_abnormal_window_events(rootOut, param15File);
end
if mode == "R6_ALL" || mode == "R6_STEP5"
    run_r6_step5_formal_regressions_and_closed_loop(rootOut, projectRoot, param15File, param20File, paramMeta);
end
if mode == "R7_PATCHES" || mode == "R7_ALL"
    run_r7_steps1_to_3_patch_lock(rootOut, projectRoot, param15File, param20File, paramMeta);
end
if mode == "R7_STEP4" || mode == "R7_ALL"
    step4Pass = run_r7_step4_terminal_blending_validation(rootOut, projectRoot, param15File);
    assert(step4Pass, 'CLGA:Round7Step4GateNotMet', 'Round 7 terminal blend validation did not pass.');
end
if mode == "R7_STEP5" || mode == "R7_ALL"
    run_r7_step5_platoon_compare(rootOut, param20File, "ALL");
elseif any(mode == ["R7_STEP5_TPF", "R7_STEP5_TPLF"])
    run_r7_step5_platoon_compare(rootOut, param20File, extractAfter(mode, "R7_STEP5_"));
end
if any(mode == ["R8_REVOKE_C0_H00", "R8_REVOKE_C0_H08", "R8_REVOKE_GATE_H00", "R8_REVOKE_GATE_H08", ...
        "R9_CTH_C0", "R9_CTH_RECOVERY", "R9_CTH_STRESS"])
    run_r8_tpf_revocation(rootOut, param20File, mode);
end
if startsWith(mode, "R10_")
    parts = split(mode, "_");
    assert(numel(parts) == 3 && any(parts(2) == ["TPF", "TPLF"]) && ...
        any(parts(3) == ["H0", "C0", "RECOVERY", "STRESS", "DYNAMIC"]), ...
        'CLGA:InvalidRound10Mode', 'Invalid Round 10 topology or case.');
    run_r10_fallback_case(rootOut, param20File, parts(2), parts(3));
end
end

% =========================================================================
% Per-Topology Experiment Suite (Tasks 1, 2, 4)
% =========================================================================
function run_topology_suite(topo, rootOut, param15File, param20File, paramMeta)
baseV25 = struct( ...
    'enabled', true, ...
    'enableUpdate', true, ...
    'initialAuthorization', 0.5, ...
    'chiCap', 1.0, ...
    'windowLength', 10, ...
    'minValidSamples', 5, ...
    'learningRate', 5.0, ...
    'tauQ', 1e-3, ...
    'deltaMax', 0.15, ...
    'rhoSens', 1.0, ...
    'dMin', 5.0, ...
    'safetyHorizon', 5, ...
    'leadWorstBrake', -6.0, ...
    'radarSeed', 202601);

legacyDiag = struct('enable_terminal_specific_admission', true, ...
    'terminal_admission_mode', "direct_evidence", 'allow_non20', true);
if topo == "TPF"
    legacyDiag.tpf_reference_mode = "zheng";
end

scenNoAttack = struct('attack_type', "none");

% Exact 20-veh SlowDrift_Combined scenario (identical to RunCLGAV25Platoon20Experiments)
scenSlowComb = struct( ...
    'attack_type', "mixed", ...
    'attack_edges', [6, 4; 10, 9; 14, 12; 18, 17], ...
    'attack_starts', [2.5; 4.5; 6.5; 8.5], ...
    'attack_ends', [5.5; 6.0; 9.5; 10.5], ...
    'attack_type_by_edge', ["slow_drift"; "packet_loss"; "slow_drift"; "mixed"], ...
    'attack_pulses', [ ...
        struct('start_time', [2.5, 11.0], 'end_time', [5.5, 13.5], 'data_scale', [1.0,1.0], 'physics_scale', [1.0,1.0], 'attack_type', ["slow_drift","slow_drift"]); ...
        struct('start_time', [4.5, 12.0], 'end_time', [6.0, 13.0], 'data_scale', [1.0,1.0], 'physics_scale', [1.0,1.0], 'attack_type', ["packet_loss","packet_loss"]); ...
        struct('start_time', [6.5, 13.5], 'end_time', [9.5, 16.0], 'data_scale', [1.0,1.0], 'physics_scale', [1.0,1.0], 'attack_type', ["slow_drift","slow_drift"]); ...
        struct('start_time', [8.5, 14.0], 'end_time', [10.5, 15.5], 'data_scale', [1.0,1.0], 'physics_scale', [1.0,1.0], 'attack_type', ["mixed","mixed"])], ...
    'half_open_attack_intervals', true);

% --- Suite A: Task 1 Complete Revocation (15-veh & 20-veh) ---
revDir = fullfile(rootOut, 'revocation');
revRows = [];
revCases = build_revocation_cases(topo, baseV25, param15File, param20File);
for k = 1:size(revCases, 1)
    tag = revCases{k, 1};
    pFile = revCases{k, 2};
    cOpts = revCases{k, 3};
    fprintf('\n[Task1 %s] Running %s (h_fb=%.1f, c0=%.1f, forceGate0=%d)...\n', ...
        char(topo), tag, cOpts.fallbackTimeHeadway, cOpts.initialAuthorization, cOpts.forceCloseCommGate);
    t0 = tic;
    matFile = dispatch_sim(topo, scenNoAttack, revDir, tag, pFile, legacyDiag, cOpts);
    wSec = toc(t0);
    row = SummarizeCLGAExperimentMetrics(matFile, tag, wSec);
    S = load(matFile);
    wR = S.clga_results.w_run_hist(2:end, :, :);
    wT = S.clga_results.w_ter_hist(2:end, :, :);
    row.MaxAbs_wRun = max(abs(wR(isfinite(wR))));
    row.MaxAbs_wTer = max(abs(wT(isfinite(wT))));
    row.h_fb_s = cOpts.fallbackTimeHeadway;
    row.InitAuth_c0 = cOpts.initialAuthorization;
    row.ForceGate0 = logical(cOpts.forceCloseCommGate);
    row.AllStatesFinite = all(isfinite(S.Position), 'all') && all(isfinite(S.Velocity), 'all') && all(isfinite(S.Torque), 'all');
    revRows = append_row(revRows, row);
end
revTbl = struct2table(revRows);
writetable(revTbl, fullfile(revDir, sprintf('Revocation_Metrics_%s.csv', char(topo))));
save(fullfile(revDir, sprintf('Revocation_Summary_%s.mat', char(topo))), 'revRows', 'revTbl', 'paramMeta');

% --- Suite B: Task 2 Disturbance-Aligned Occlusion_Brake_Disturb (20-veh) ---
distDir = fullfile(rootOut, 'disturb_aligned');
disturbVec = zeros(181, 1);
disturbVec(60:80) = 0.05;
optsOccAligned = baseV25;
optsOccAligned.leaderProfileOverride = "hard_braking";
optsOccAligned.occlusionSchedule = [ ...
    struct('receiver', 8, 'sender', 7, 't_start', 3.5, 't_end', 4.5); ...
    struct('receiver', 16, 'sender', 15, 't_start', 8.0, 't_end', 9.0)];
optsOccAligned.plantDisturbAccel = disturbVec;
optsOccAligned.egoDisturbAccelMax = 0.06; % Declared certified upper bound >= max(0.05)
optsOccAligned.validateDisturbanceEnvelope = true;

tagDist = sprintf('N20_%s_Occlusion_Brake_Disturb_Aligned', char(topo));
fprintf('\n[Task2 %s] Running %s (plantDisturb=0.05, declared egoDisturbAccelMax=0.06)...\n', char(topo), tagDist);
t0 = tic;
matDist = dispatch_sim(topo, scenNoAttack, distDir, tagDist, param20File, legacyDiag, optsOccAligned);
wSecDist = toc(t0);
distRow = SummarizeCLGAExperimentMetrics(matDist, tagDist, wSecDist);
distRow.PlantDisturbMax_mps2 = max(disturbVec);
distRow.DeclaredDisturbBound_mps2 = optsOccAligned.egoDisturbAccelMax;
distRow.SafetyHorizon_steps = optsOccAligned.safetyHorizon;
distTbl = struct2table(distRow);
writetable(distTbl, fullfile(distDir, sprintf('DisturbAligned_Metrics_%s.csv', char(topo))));
save(fullfile(distDir, sprintf('DisturbAligned_Summary_%s.mat', char(topo))), 'distRow', 'distTbl', 'optsOccAligned');

% --- Suite C: Task 4 Paired 20-veh SlowDrift_Combined (Fixed vs Dynamic) ---
sdDir = fullfile(rootOut, 'slowdrift_paired');
optsFixed = baseV25;
optsFixed.initialAuthorization = 0.5;
optsFixed.enableUpdate = false;

optsDyn = baseV25;
optsDyn.initialAuthorization = 0.5;
optsDyn.enableUpdate = true;

sdRows = [];
sdPairs = { ...
    sprintf('N20_%s_SlowDrift_Fixed', char(topo)),   optsFixed; ...
    sprintf('N20_%s_SlowDrift_Dynamic', char(topo)), optsDyn};
for k = 1:size(sdPairs, 1)
    tagSD = sdPairs{k, 1};
    oSD   = sdPairs{k, 2};
    fprintf('\n[Task4 %s] Running %s (c0=0.5, enableUpdate=%d)...\n', char(topo), tagSD, oSD.enableUpdate);
    t0 = tic;
    matSD = dispatch_sim(topo, scenSlowComb, sdDir, tagSD, param20File, legacyDiag, oSD);
    wSecSD = toc(t0);
    rowSD = SummarizeCLGAExperimentMetrics(matSD, tagSD, wSecSD);
    rowSD.EnableUpdate = logical(oSD.enableUpdate);
    rowSD.InitAuth_c0 = oSD.initialAuthorization;
    sdRows = append_row(sdRows, rowSD);
end
sdTbl = struct2table(sdRows);
writetable(sdTbl, fullfile(sdDir, sprintf('SlowDrift_Paired_Metrics_%s.csv', char(topo))));
save(fullfile(sdDir, sprintf('SlowDrift_Paired_Summary_%s.mat', char(topo))), 'sdRows', 'sdTbl', 'scenSlowComb', 'optsFixed', 'optsDyn');
end

function revCases = build_revocation_cases(topo, baseV25, param15File, param20File)
o_c0_h0 = baseV25; o_c0_h0.initialAuthorization = 0.0; o_c0_h0.enableUpdate = false;
o_c0_h0.fallbackTimeHeadway = 0.0; o_c0_h0.forceCloseCommGate = false;

o_c0_h08 = baseV25; o_c0_h08.initialAuthorization = 0.0; o_c0_h08.enableUpdate = false;
o_c0_h08.fallbackTimeHeadway = 0.8; o_c0_h08.fallbackNominalSpeed = 20.0; o_c0_h08.forceCloseCommGate = false;

o_g0_h08 = baseV25; o_g0_h08.initialAuthorization = 0.5; o_g0_h08.enableUpdate = false;
o_g0_h08.fallbackTimeHeadway = 0.8; o_g0_h08.fallbackNominalSpeed = 20.0; o_g0_h08.forceCloseCommGate = true;

if topo == "TPF"
    revCases = { ...
        'N15_TPF_Revoke_c0_h00',    param15File, o_c0_h0; ...
        'N15_TPF_Revoke_c0_h08',    param15File, o_c0_h08; ...
        'N15_TPF_Revoke_gate0_h08', param15File, o_g0_h08; ...
        'N20_TPF_Revoke_c0_h00',    param20File, o_c0_h0; ...
        'N20_TPF_Revoke_c0_h08',    param20File, o_c0_h08; ...
        'N20_TPF_Revoke_gate0_h08', param20File, o_g0_h08};
else
    revCases = { ...
        'N15_TPLF_Revoke_c0_h00',   param15File, o_c0_h0; ...
        'N15_TPLF_Revoke_c0_h08',   param15File, o_c0_h08; ...
        'N20_TPLF_Revoke_c0_h00',   param20File, o_c0_h0; ...
        'N20_TPLF_Revoke_c0_h08',   param20File, o_c0_h08};
end
end

function matFile = dispatch_sim(topo, scen, outDir, tag, paramFile, legacyDiag, clgaOpts)
if topo == "TPF"
    [~, matFile] = SimulateTPF(scen, outDir, tag, false, "proposed", true, paramFile, [], legacyDiag, clgaOpts);
else
    [~, matFile] = SimulateTPLFProposed(scen, outDir, tag, false, true, paramFile, [], legacyDiag, clgaOpts);
end
end

% =========================================================================
% Task 3: S1 & S2 Branch-Aware FD + Projection Witness Scope CSV Export
% =========================================================================
function run_s1_s2_branch_export(rootOut, param15File)
diagDir = fullfile(rootOut, 's1_s2_branch_diag');
fdRows = [];
projRows = [];

% S1: Active Projection (TPF & TPLF)
scenS1 = struct('attack_type', "data_bias", 'attack_edges', [3, 1], 'attack_starts', 0.4, 'attack_ends', 1.2, ...
    'attack_type_by_edge', "data_bias", ...
    'attack_pulses', struct('start_time', 0.4, 'end_time', 1.2, 'data_scale', 12.0, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
    'half_open_attack_intervals', true);
optsS1 = struct('enabled', true, 'enableUpdate', false, 'initialAuthorization', 0.5, ...
    'Qfb', diag([18, 4]), 'rhoSens', 0.8, 'windowLength', 6, 'minValidSamples', 3, ...
    'Num_step_override', 9, 'resetWindowOnModeChange', false, 'projFdEps', 1e-4, ...
    'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);

for topo = ["TPF", "TPLF"]
    ld = struct(); if topo == "TPF", ld.tpf_reference_mode = "zheng"; end
    tag = sprintf('S1_%s', char(topo));
    matF = dispatch_sim(topo, scenS1, diagDir, tag, param15File, ld, optsS1);
    [fdRows, projRows] = collect_branch_rows("S1", topo, matF, fdRows, projRows);
end

% S2: Active Safety Intervention (TPF & TPLF; dMinVal aligned with physics rolling+aero-drag envelope)
for topo = ["TPF", "TPLF"]
    ld = struct(); if topo == "TPF", ld.tpf_reference_mode = "zheng"; dataScale = 0.75; dMinVal = 17.66; else, dataScale = 1.50; dMinVal = 17.43; end
    scenS2 = struct('attack_type', "data_bias", 'attack_edges', [3, 1], 'attack_starts', 0.1, 'attack_ends', 1.5, ...
        'attack_type_by_edge', "data_bias", ...
        'attack_pulses', struct('start_time', 0.1, 'end_time', 1.5, 'data_scale', dataScale, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
        'half_open_attack_intervals', true);
    optsS2 = struct('enabled', true, 'enableUpdate', false, 'initialAuthorization', 0.5, ...
        'Qfb', diag([18, 4]), 'rhoSens', 0.8, 'dMin', dMinVal, 'safetyHorizon', 8, 'leadWorstBrake', -6.0, ...
        'windowLength', 6, 'minValidSamples', 3, 'Num_step_override', 10, 'resetWindowOnModeChange', false, ...
        'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);
    tag = sprintf('S2_%s', char(topo));
    matF = dispatch_sim(topo, scenS2, diagDir, tag, param15File, ld, optsS2);
    [fdRows, projRows] = collect_branch_rows("S2", topo, matF, fdRows, projRows);
end

fdTbl = struct2table(fdRows);
projTbl = struct2table(projRows);
writetable(fdTbl, fullfile(diagDir, 'S1_S2_Branch_Verification.csv'));
writetable(projTbl, fullfile(diagDir, 'S1_S2_Projection_Witness_Scope.csv'));
save(fullfile(diagDir, 'S1_S2_Branch_Diag.mat'), 'fdRows', 'fdTbl', 'projRows', 'projTbl');
fprintf('\n[Task3] S1/S2 branch CSVs saved to: %s\n', diagDir);
end

function [fdRows, projRows] = collect_branch_rows(caseName, topo, matF, fdRows, projRows)
S = load(matF);
wRec = S.clga_results.window_records{3}{1};
rep = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, S.clga_options, ...
    struct('computeFD', true, 'computeLayerBreakdown', true, 'fdEpsList', [1e-3, 1e-4, 1e-5]));
for m = 1:rep.nIn
    pe = rep.fdReport.perEdge(m);
    ek = pe.edgeKey;
    for ee = 1:numel(pe.eps)
        r = struct( ...
            'Case', string(caseName), 'Topology', string(topo), ...
            'Edge', sprintf('(%d,%d)', ek(1), ek(2)), ...
            'Eps', pe.eps(ee), ...
            'q_KKT', rep.q_KKT(m), ...
            'EdgeGradValid', rep.edgeGradValid(m), ...
            'WinOneSidedSign', rep.winOneSidedSign(m), ...
            'FD_Scheme', pe.scheme(ee), ...
            'BranchChanged', pe.branchChanged(ee), ...
            'BranchChangedPlus', pe.branchChangedPlus(ee), ...
            'BranchChangedMinus', pe.branchChangedMinus(ee), ...
            'SelectedSign', pe.selectedSign(ee), ...
            'qFD', pe.qFD(ee), ...
            'qFD_right', pe.qFD_right(ee), ...
            'qFD_left', pe.qFD_left(ee), ...
            'AbsErr', pe.absErr(ee), ...
            'RelErr', pe.relErr(ee), ...
            'NomSignature', string(pe.nomSignature), ...
            'PlusSignature', string(pe.plusSignatures(ee)), ...
            'MinusSignature', string(pe.minusSignatures(ee)));
        fdRows = append_row(fdRows, r);
    end
end
for h = 1:numel(rep.nominalBranch.stepRecs)
    st = rep.nominalBranch.stepRecs{h};
    pr = st.proj;
    dr = rep.nominalBranch.diffRecs{h};
    p = struct( ...
        'Case', string(caseName), 'Topology', string(topo), ...
        'WinStep', h, 'SimStep', wRec.snapshot.startStep + h - 1, ...
        'ProjectionActive', pr.projectionActive, ...
        'Branch', pr.branch, ...
        'BranchSignature', pr.branchSignature, ...
        'SafetyMode', string(st.safety.mode), ...
        'SafetyActiveHorizon', st.safety.activeHorizonStep, ...
        'Layer1Status', pr.layer1Status, ...
        'Layer1Exitflag', pr.layer1Exitflag, ...
        'Layer1Objective', pr.layer1Objective, ...
        'Layer1FirstOrderOpt', pr.layer1FirstOrderOpt, ...
        'Layer1EqRes_Nm', pr.layer1EquilibriumResidual, ...
        'Layer1BoundRes_Nm', pr.layer1BoundResidual, ...
        'Layer1SolverConverged', pr.layer1SolverConverged, ...
        'Layer1StartsEval', pr.layer1StartsEvaluated, ...
        'Layer1StartUsed', pr.layer1StartUsed, ...
        'VerificationScope', string(pr.verificationScope), ...
        'Layer2Status', pr.layer2Status, ...
        'Valid', pr.valid, ...
        'ResPos_m', pr.residuals.pos, ...
        'ResVel_mps', pr.residuals.vel, ...
        'ResEq_Nm', pr.residuals.eq, ...
        'BoxMargin_Nm', pr.boxMargin, ...
        'SigmaMin', pr.jacobianSigmaMin, ...
        'TermDiffScheme_e1', dr.termDiffScheme(1), ...
        'TermDiffScheme_e2', dr.termDiffScheme(2), ...
        'Step1_ms', 1e3 * pr.step1SolveTime, ...
        'Layer1_ms', 1e3 * pr.layer1SolveTime, ...
        'Layer2_ms', 1e3 * pr.layer2SolveTime, ...
        'TotalProj_ms', 1e3 * pr.solveTime);
    projRows = append_row(projRows, p);
end
end

% =========================================================================
% Legacy 11-Field Exact Compatibility Regression
% =========================================================================
function run_legacy_11field_regression(rootOut, projectRoot, param15File)
legDir = fullfile(rootOut, 'legacy_regression');
baseDir = fullfile(projectRoot, 'results_clga_v25', 'baseline_pre_change');
fields11 = {'Postion', 'Position', 'Velocity', 'Torque', 'U', 'Cost', 'Exitflg', ...
    'lambda_run_history', 'lambda_term_history', 'applied_terminal_target_hist', 'fallback_used'};

scen = struct('attack_type', "none");
legacyDiag = struct('enable_terminal_specific_admission', true, 'terminal_admission_mode', "direct_evidence");
tpfLegacyDiag = legacyDiag; tpfLegacyDiag.tpf_reference_mode = "zheng";
[~, fTPF]  = SimulateTPF(scen, legDir, 'TPF_Legacy_NoAttack_R2', false, "proposed", true, param15File, [], tpfLegacyDiag, []);
[~, fTPLF] = SimulateTPLFProposed(scen, legDir, 'TPLF_Legacy_NoAttack_R2', false, true, param15File, [], legacyDiag, []);

pairs = { ...
    'TPF',  fullfile(baseDir, 'TPF_Proposed_NoAttack.mat'),  fTPF; ...
    'TPLF', fullfile(baseDir, 'TPLF_Proposed_NoAttack.mat'), fTPLF};
rows = [];
for p = 1:2
    topo = pairs{p, 1};
    Sb = load(pairs{p, 2});
    Sn = load(pairs{p, 3});
    for ff = 1:numel(fields11)
        fn = fields11{ff};
        A = double(Sb.(fn));
        B = double(Sn.(fn));
        nanMatch = isequal(isnan(A), isnan(B));
        mask = isfinite(A) & isfinite(B);
        if any(mask, 'all')
            mad = max(abs(A(mask) - B(mask)), [], 'all');
        else
            mad = 0.0;
        end
        r = struct('Topology', string(topo), 'Field', string(fn), ...
            'NaNPatternMatch', nanMatch, 'MaxAbsDiff', mad, 'Pass', nanMatch && (mad <= 1e-12));
        rows = append_row(rows, r);
        assert(r.Pass, 'CLGA:LegacyRegressionFail', 'Legacy field %s (%s) mismatch: %.3e', fn, topo, mad);
    end
end
legTbl = struct2table(rows);
writetable(legTbl, fullfile(legDir, 'Legacy_11Field_Compatibility.csv'));
fprintf('\n[Legacy] 11-field compatibility PASSED (max diff = %.3e).\n', max([rows.MaxAbsDiff]));
end

% =========================================================================
% Merge TPF+TPLF Tables & Extract Edge (6,4)/(14,12) & Timing Diagnostics
% =========================================================================
function merge_and_analyze_round2(rootOut)
% 1) Merge Revocation
tRevTPF  = readtable(fullfile(rootOut, 'revocation', 'Revocation_Metrics_TPF.csv'));
tRevTPLF = readtable(fullfile(rootOut, 'revocation', 'Revocation_Metrics_TPLF.csv'));
tRevAll = [tRevTPF; tRevTPLF];
writetable(tRevAll, fullfile(rootOut, 'revocation', 'Revocation_Metrics_ALL.csv'));

% 2) Merge DisturbAligned
tDistTPF  = readtable(fullfile(rootOut, 'disturb_aligned', 'DisturbAligned_Metrics_TPF.csv'));
tDistTPLF = readtable(fullfile(rootOut, 'disturb_aligned', 'DisturbAligned_Metrics_TPLF.csv'));
tDistAll = [tDistTPF; tDistTPLF];
writetable(tDistAll, fullfile(rootOut, 'disturb_aligned', 'DisturbAligned_Metrics_ALL.csv'));

% 3) Merge SlowDrift Paired & Extract Per-Edge (6,4) and (14,12) Stats
tSdTPF  = readtable(fullfile(rootOut, 'slowdrift_paired', 'SlowDrift_Paired_Metrics_TPF.csv'));
tSdTPLF = readtable(fullfile(rootOut, 'slowdrift_paired', 'SlowDrift_Paired_Metrics_TPLF.csv'));
tSdAll = [tSdTPF; tSdTPLF];
writetable(tSdAll, fullfile(rootOut, 'slowdrift_paired', 'SlowDrift_Paired_Metrics_ALL.csv'));

% Extract per-edge (6,4) and (14,12) stats during and after drift
edgeRows = [];
edgeDefs = { ...
    [6, 4],   [2.5, 5.5; 11.0, 13.5]; ...
    [14, 12], [6.5, 9.5; 13.5, 16.0]};
for rIdx = 1:height(tSdAll)
    lbl = string(tSdAll.Label(rIdx));
    topo = string(tSdAll.Topology(rIdx));
    matF = char(tSdAll.MatFile(rIdx));
    S = load(matF);
    tVec = (0:(S.Num_step - 1))' * S.Ts;
    ctrlMask = false(S.Num_step, 1); ctrlMask(2:end) = true;
    for ee = 1:size(edgeDefs, 1)
        ek = edgeDefs{ee, 1};
        ivs = edgeDefs{ee, 2};
        durMask = false(S.Num_step, 1);
        for pp = 1:size(ivs, 1)
            durMask = durMask | (tVec >= ivs(pp, 1) & tVec < ivs(pp, 2));
        end
        durMask = durMask & ctrlMask;
        postMask = (tVec >= max(ivs(:, 2))) & ctrlMask;
        betweenMask = (tVec >= ivs(1, 2) & tVec < ivs(2, 1)) & ctrlMask;

        cSeq = S.clga_results.c_hist(:, ek(1), ek(2));
        gSeq = S.clga_results.gate_hist(:, ek(1), ek(2));
        lSeq = S.lambda_run_history(:, ek(1), ek(2));
        alarmSeq = (lSeq < 0.90) | (gSeq == 0);

        wList = S.clga_results.window_records{ek(1)};
        nUpdEdge = 0;
        for ww = 1:numel(wList)
            idxE = find(wList{ww}.snapshot.edgeKeys(:, 2) == ek(2), 1);
            if ~isempty(idxE) && abs(wList{ww}.cAfter(idxE) - wList{ww}.cBefore(idxE)) > 1e-9
                nUpdEdge = nUpdEdge + 1;
            end
        end
        er = struct( ...
            'Label', lbl, 'Topology', topo, 'EnableUpdate', logical(tSdAll.EnableUpdate(rIdx)), ...
            'Edge', sprintf('(%d,%d)', ek(1), ek(2)), ...
            'c_Init', cSeq(2), ...
            'c_Min_During', min(cSeq(durMask)), ...
            'c_End_Pulse1', cSeq(find(tVec >= ivs(1,2), 1, 'first')), ...
            'c_End_Between', cSeq(find(betweenMask, 1, 'last')), ...
            'c_Min_After', min(cSeq(postMask)), ...
            'c_Final', cSeq(end), ...
            'GateOpenRate_During', mean(gSeq(durMask) > 0), ...
            'GateOpenRate_After', mean(gSeq(postMask) > 0), ...
            'AlarmRate_During', mean(alarmSeq(durMask)), ...
            'AlarmRate_After', mean(alarmSeq(postMask)), ...
            'LamRun_Min_During', min(lSeq(durMask)), ...
            'LamRun_Min_After', min(lSeq(postMask)), ...
            'UpdatedWinCount_Edge', nUpdEdge);
        edgeRows = append_row(edgeRows, er);
    end
end
edgeTbl = struct2table(edgeRows);
writetable(edgeTbl, fullfile(rootOut, 'slowdrift_paired', 'SlowDrift_Edge64_1412_Summary.csv'));

% 4) Unified Timing Summary CSV across ALL Round 2 20-veh & 15-veh runs
allRuns = [ ...
    tRevAll(:, {'Label','Topology','Num_veh','MinSpacing_m','Collision','ProjCnt','SafetyIntCnt', ...
                'VehStep_Med_ms','VehStep_P95_ms','VehStep_Max_ms','VehSteps_Over_Ts', ...
                'Ref_P95_ms','Proj_P95_ms','Proj_Max_ms','ProjStep1_Max_ms','ProjLayer1_Max_ms','ProjLayer2_Max_ms', ...
                'DMPC_P95_ms','Safety_P95_ms','KKT_P95_ms','KKT_Max_ms','WinSettle_P95_ms','WinSettle_Max_ms', ...
                'PlatoonStep_Med_ms','PlatoonStep_P95_ms','PlatoonStep_Max_ms','PlatoonSteps_Over_Ts'}); ...
    tDistAll(:, {'Label','Topology','Num_veh','MinSpacing_m','Collision','ProjCnt','SafetyIntCnt', ...
                'VehStep_Med_ms','VehStep_P95_ms','VehStep_Max_ms','VehSteps_Over_Ts', ...
                'Ref_P95_ms','Proj_P95_ms','Proj_Max_ms','ProjStep1_Max_ms','ProjLayer1_Max_ms','ProjLayer2_Max_ms', ...
                'DMPC_P95_ms','Safety_P95_ms','KKT_P95_ms','KKT_Max_ms','WinSettle_P95_ms','WinSettle_Max_ms', ...
                'PlatoonStep_Med_ms','PlatoonStep_P95_ms','PlatoonStep_Max_ms','PlatoonSteps_Over_Ts'}); ...
    tSdAll(:, {'Label','Topology','Num_veh','MinSpacing_m','Collision','ProjCnt','SafetyIntCnt', ...
                'VehStep_Med_ms','VehStep_P95_ms','VehStep_Max_ms','VehSteps_Over_Ts', ...
                'Ref_P95_ms','Proj_P95_ms','Proj_Max_ms','ProjStep1_Max_ms','ProjLayer1_Max_ms','ProjLayer2_Max_ms', ...
                'DMPC_P95_ms','Safety_P95_ms','KKT_P95_ms','KKT_Max_ms','WinSettle_P95_ms','WinSettle_Max_ms', ...
                'PlatoonStep_Med_ms','PlatoonStep_P95_ms','PlatoonStep_Max_ms','PlatoonSteps_Over_Ts'})];
writetable(allRuns, fullfile(rootOut, 'Round2_Timing_Breakdown_ALL.csv'));
fprintf('\n[Merge] All Round 2 unified CSVs written to: %s\n', rootOut);
end

function arr = append_row(arr, row)
if isempty(arr)
    arr = row;
else
    arr(end + 1) = row;
end
end

% =========================================================================
% Round 3 Suites: Safety Envelope Coverage, CTH+Learning Lifecycle & SlowDrift,
% and Layer-1 Multi-Start vs Warm-Start Early-Stop Latency A/B Benchmark
% =========================================================================
function [baseV25, scenSlowComb] = build_r3_common_configs()
baseV25 = struct( ...
    'enabled', true, ...
    'enableUpdate', true, ...
    'initialAuthorization', 0.5, ...
    'chiCap', 1.0, ...
    'windowLength', 10, ...
    'minValidSamples', 5, ...
    'learningRate', 5.0, ...
    'tauQ', 1e-3, ...
    'deltaMax', 0.15, ...
    'rhoSens', 1.0, ...
    'dMin', 5.0, ...
    'safetyHorizon', 5, ...
    'leadWorstBrake', -6.0, ...
    'v0WorstBrake', -6.0, ...
    'radarSeed', 202601);

scenSlowComb = struct( ...
    'attack_type', "mixed", ...
    'attack_edges', [6, 4; 10, 9; 14, 12; 18, 17], ...
    'attack_starts', [2.5; 4.5; 6.5; 8.5], ...
    'attack_ends', [5.5; 6.0; 9.5; 10.5], ...
    'attack_type_by_edge', ["slow_drift"; "packet_loss"; "slow_drift"; "mixed"], ...
    'attack_pulses', [ ...
        struct('start_time', [2.5, 11.0], 'end_time', [5.5, 13.5], 'data_scale', [1.0,1.0], 'physics_scale', [1.0,1.0], 'attack_type', ["slow_drift","slow_drift"]); ...
        struct('start_time', [4.5, 12.0], 'end_time', [6.0, 13.0], 'data_scale', [1.0,1.0], 'physics_scale', [1.0,1.0], 'attack_type', ["packet_loss","packet_loss"]); ...
        struct('start_time', [6.5, 13.5], 'end_time', [9.5, 16.0], 'data_scale', [1.0,1.0], 'physics_scale', [1.0,1.0], 'attack_type', ["slow_drift","slow_drift"]); ...
        struct('start_time', [8.5, 14.0], 'end_time', [10.5, 15.5], 'data_scale', [1.0,1.0], 'physics_scale', [1.0,1.0], 'attack_type', ["mixed","mixed"])], ...
    'half_open_attack_intervals', true);
end

function run_r3_tpf_occlusion_and_ab(rootOut, param20File, paramMeta)
[baseV25, ~] = build_r3_common_configs();
legacyDiag = struct('enable_terminal_specific_admission', true, ...
    'terminal_admission_mode', "direct_evidence", 'allow_non20', true, 'tpf_reference_mode', "zheng");
scenNoAttack = struct('attack_type', "none");

disturbVec = zeros(181, 1);
disturbVec(60:80) = 0.05;
optsOcc = baseV25;
optsOcc.leaderProfileOverride = "hard_braking";
optsOcc.occlusionSchedule = [ ...
    struct('receiver', 8, 'sender', 7, 't_start', 3.5, 't_end', 4.5); ...
    struct('receiver', 16, 'sender', 15, 't_start', 8.0, 't_end', 9.0)];
optsOcc.plantDisturbAccel = disturbVec;
optsOcc.egoDisturbAccelMax = 0.06;
optsOcc.validateDisturbanceEnvelope = true;

% 1A: Full 6-start Layer 1 (baseline)
distDir = fullfile(rootOut, 'disturb_aligned');
optsFull6 = optsOcc;
optsFull6.projectionMaxStarts = 6;
optsFull6.projectionLayer1EarlyStop = false;
tag6 = 'N20_TPF_Occlusion_Brake_Disturb_R3_Full6';
fprintf('\n[R3 Task1/4] Running %s (6 starts, earlyStop=0)...\n', tag6);
t0 = tic;
mat6 = dispatch_sim("TPF", scenNoAttack, distDir, tag6, param20File, legacyDiag, optsFull6);
row6 = SummarizeCLGAExperimentMetrics(mat6, tag6, toc(t0));
row6.PlantDisturbMax_mps2 = max(disturbVec);
row6.DeclaredDisturbBound_mps2 = optsFull6.egoDisturbAccelMax;
row6.SafetyHorizon_steps = optsFull6.safetyHorizon;
row6.Layer1EarlyStop = false;
writetable(struct2table(row6), fullfile(distDir, 'DisturbAligned_R3_TPF.csv'));

% 1B: Warm-start Early-Stop Layer 1 (controlled A/B on exact same scenario!)
abDir = fullfile(rootOut, 'latency_ab');
optsES = optsOcc;
optsES.projectionMaxStarts = 6;
optsES.projectionLayer1EarlyStop = true;
tagES = 'N20_TPF_Occlusion_Brake_Disturb_R3_EarlyStop';
fprintf('\n[R3 Task4 A/B] Running %s (6 starts, earlyStop=1)...\n', tagES);
t0 = tic;
matES = dispatch_sim("TPF", scenNoAttack, abDir, tagES, param20File, legacyDiag, optsES);
rowES = SummarizeCLGAExperimentMetrics(matES, tagES, toc(t0));
rowES.PlantDisturbMax_mps2 = max(disturbVec);
rowES.DeclaredDisturbBound_mps2 = optsES.egoDisturbAccelMax;
rowES.SafetyHorizon_steps = optsES.safetyHorizon;
rowES.Layer1EarlyStop = true;

% Compare Layer-1 objective, state/control, and gradient parity between Full6 and EarlyStop
S6 = load(mat6);
SE = load(matES);
act6 = S6.terminal_projection_used_history(2:end, :);
actE = SE.terminal_projection_used_history(2:end, :);
bothAct = act6 & actE;
obj6 = S6.clga_results.proj_layer1_obj_hist(2:end, :);
objE = SE.clga_results.proj_layer1_obj_hist(2:end, :);
if any(bothAct, 'all')
    maxObjDiff = max(abs(objE(bothAct) - obj6(bothAct)));
    meanObjDiff = mean(abs(objE(bothAct) - obj6(bothAct)));
else
    maxObjDiff = NaN; meanObjDiff = NaN;
end
maxPosDiff = max(abs(SE.Position - S6.Position), [], 'all');
maxVelDiff = max(abs(SE.Velocity - S6.Velocity), [], 'all');
maxCDiff = max(abs(SE.clga_results.c_hist(2:end,:,:) - S6.clga_results.c_hist(2:end,:,:)), [], 'all', 'omitnan');
abParity = struct( ...
    'BothActiveSteps', sum(bothAct, 'all'), ...
    'MaxLayer1ObjDiff', maxObjDiff, ...
    'MeanLayer1ObjDiff', meanObjDiff, ...
    'MaxPositionDiff_m', maxPosDiff, ...
    'MaxVelocityDiff_mps', maxVelDiff, ...
    'MaxAuthCDiff', maxCDiff, ...
    'WallTimeSpeedup', row6.WallTime_s / max(rowES.WallTime_s, eps), ...
    'ProjLayer1MeanActSpeedup', row6.ProjLayer1_MeanAct_ms / max(rowES.ProjLayer1_MeanAct_ms, eps), ...
    'PlatoonP95Speedup', row6.PlatoonStep_P95_ms / max(rowES.PlatoonStep_P95_ms, eps));
abTbl = struct2table([row6; rowES]);
writetable(abTbl, fullfile(abDir, 'Layer1_EarlyStop_AB_Metrics.csv'));
writetable(struct2table(abParity), fullfile(abDir, 'Layer1_EarlyStop_AB_Parity.csv'));
save(fullfile(abDir, 'Layer1_EarlyStop_AB_Summary.mat'), 'row6', 'rowES', 'abParity', 'paramMeta');
fprintf('\n[R3 Task4 A/B] Done: Wall %.1fs -> %.1fs (%.2fx), Layer1Mean %.1fms -> %.1fms (%.2fx), maxObjDiff=%.2e\n', ...
    row6.WallTime_s, rowES.WallTime_s, abParity.WallTimeSpeedup, ...
    row6.ProjLayer1_MeanAct_ms, rowES.ProjLayer1_MeanAct_ms, abParity.ProjLayer1MeanActSpeedup, maxObjDiff);
end

function run_r3_cth_lifecycle_and_slowdrift(topo, rootOut, param20File, paramMeta)
[baseV25, scenSlowComb] = build_r3_common_configs();
legacyDiag = struct('enable_terminal_specific_admission', true, ...
    'terminal_admission_mode', "direct_evidence", 'allow_non20', true);
if topo == "TPF"
    legacyDiag.tpf_reference_mode = "zheng";
end
scenNoAttack = struct('attack_type', "none");

% --- 2A: 20-veh TPF Unified Lifecycle (CTH h_fb=0.8 + enableUpdate=true) ---
% Phases: [0.1,4.0) normal comm + accel -> [4.0,8.0) full comm outage ->
%         [8.0,11.0) recovery -> [11.0,18.0) hard braking + recovery accel
if topo == "TPF"
    lcDir = fullfile(rootOut, 'cth_lifecycle');
    optsLC = baseV25;
    optsLC.fallbackTimeHeadway = 0.8;
    optsLC.fallbackNominalSpeed = 20.0;
    optsLC.enableUpdate = true;
    optsLC.initialAuthorization = 0.5;
    optsLC.resetWindowOnModeChange = true;
    optsLC.leaderProfileOverride = "lifecycle_brake";
    % Use [4.0, 7.6)s (36 steps, non-multiple of windowLength=10) so BOTH outage
    % (step 41) AND recovery (step 77) occur mid-window via "gate_transition_truncated"!
    optsLC.forceCloseCommGateIntervals = [4.0, 7.6];
    tagLC = 'N20_TPF_CTH08_Lifecycle_OutageRecoverBrake';
    fprintf('\n[R3 Task2] Running %s (h_fb=0.8, enableUpdate=1, outage [4.0,7.6)s, hard brake [11,13)s)...\n', tagLC);
    t0 = tic;
    matLC = dispatch_sim("TPF", scenNoAttack, lcDir, tagLC, param20File, legacyDiag, optsLC);
    rowLC = SummarizeCLGAExperimentMetrics(matLC, tagLC, toc(t0));

    % Detailed phase-by-phase verification audit
    S = load(matLC);
    tVec = (0:(S.Num_step - 1))' * S.Ts;
    outMask = (tVec >= 4.0) & (tVec < 7.6);
    wR_out = S.clga_results.w_run_hist(outMask, :, :);
    wT_out = S.clga_results.w_ter_hist(outMask, :, :);
    maxWRunOut = max(abs(wR_out(isfinite(wR_out))));
    maxWTerOut = max(abs(wT_out(isfinite(wT_out))));

    nTruncAt41 = 0; nTruncAt77 = 0; nOutFrozen = 0; maxRecWeightErr = 0.0;
    nPostRecUpdValid = 0; nPostRecUpdInvalid = 0;
    for veh = 2:S.Num_veh
        wList = S.clga_results.window_records{veh};
        starts = cellfun(@(w) w.snapshot.startStep, wList);
        reasons = string(cellfun(@(w) char(w.closeReason), wList, 'UniformOutput', false));
        i41 = find(starts == 41, 1, 'first');
        i77 = find(starts == 77, 1, 'first');
        if ~isempty(i41) && i41 >= 2 && reasons(i41 - 1) == "gate_transition_truncated"
            nTruncAt41 = nTruncAt41 + 1;
        end
        if ~isempty(i77) && i77 >= 2 && reasons(i77 - 1) == "gate_transition_truncated"
            nTruncAt77 = nTruncAt77 + 1;
            % Verify step 77 weights match lambda * gate * cBefore of new window
            nbrs = wList{i77}.snapshot.edgeKeys(:, 2)';
            c77 = wList{i77}.cBefore;
            for mm = 1:numel(nbrs)
                snd = nbrs(mm);
                eR = abs(S.clga_results.w_run_hist(77, veh, snd) - S.lambda_run_history(77, veh, snd) * S.clga_results.gate_hist(77, veh, snd) * c77(mm));
                eT = abs(S.clga_results.w_ter_hist(77, veh, snd) - S.lambda_term_history(77, veh, snd) * S.clga_results.gate_hist(77, veh, snd) * c77(mm));
                maxRecWeightErr = max([maxRecWeightErr, eR, eT]);
            end
        end
        if ~isempty(i41) && all(wList{i41}.frozenReason == "gate_closed_full_window") && max(abs(wList{i41}.cAfter - wList{i41}.cBefore)) <= 1e-12
            nOutFrozen = nOutFrozen + 1;
        end
        for ww = 1:numel(wList)
            if wList{ww}.snapshot.startStep >= 77
                updM = abs(wList{ww}.cAfter - wList{ww}.cBefore) > 1e-9;
                if any(updM)
                    for mm = find(updM)
                        if wList{ww}.edgeGradValid(mm) && wList{ww}.frozenReason(mm) == ""
                            nPostRecUpdValid = nPostRecUpdValid + 1;
                        else
                            nPostRecUpdInvalid = nPostRecUpdInvalid + 1;
                        end
                    end
                end
            end
        end
    end
    lcAudit = struct( ...
        'Label', string(tagLC), ...
        'AllStatesFinite', all(isfinite(S.Position),'all') && all(isfinite(S.Velocity),'all') && all(isfinite(S.Torque),'all'), ...
        'MinSpacing_m', rowLC.MinSpacing_m, ...
        'Collision', rowLC.Collision, ...
        'Ed_Fixed20_RMS', rowLC.Ed_RMS, ...
        'Ed_Fixed20_Peak', rowLC.Ed_Peak, ...
        'Ed_CTH08_RMS', rowLC.Ed_CTH_RMS, ...
        'Ed_CTH08_Peak', rowLC.Ed_CTH_Peak, ...
        'Ev_RMS', rowLC.Ev_RMS, ...
        'SolverFail', rowLC.SolverFail, ...
        'FallbackCnt', rowLC.FallbackCnt, ...
        'SafetyIntCnt', rowLC.SafetyIntCnt, ...
        'Outage_MaxAbs_wRun', maxWRunOut, ...
        'Outage_MaxAbs_wTer', maxWTerOut, ...
        'TruncatedAtOutageStep41_VehCnt', nTruncAt41, ...
        'TruncatedAtRecoverStep77_VehCnt', nTruncAt77, ...
        'OutageWindowsFrozen_VehCnt', nOutFrozen, ...
        'RecoverStep77_MaxWeightErr', maxRecWeightErr, ...
        'PostRecover_ValidEdgeUpdates', nPostRecUpdValid, ...
        'PostRecover_InvalidEdgeUpdates', nPostRecUpdInvalid, ...
        'EnvCov_ViolV0', rowLC.EnvCov_ViolV0, ...
        'EnvCov_ViolOrd', rowLC.EnvCov_ViolOrd);
    writetable(struct2table(rowLC), fullfile(lcDir, 'Lifecycle_CTH08_Metrics.csv'));
    writetable(struct2table(lcAudit), fullfile(lcDir, 'Lifecycle_CTH08_Audit.csv'));
    save(fullfile(lcDir, 'Lifecycle_CTH08_Summary.mat'), 'rowLC', 'lcAudit', 'optsLC', 'paramMeta');
end

% --- 2B: Paired 20-veh SlowDrift_Combined under h_fb = 0.8 s (Fixed vs Dynamic) ---
sdDir = fullfile(rootOut, 'slowdrift_cth08');
optsF = baseV25; optsF.fallbackTimeHeadway = 0.8; optsF.fallbackNominalSpeed = 20.0;
optsF.initialAuthorization = 0.5; optsF.enableUpdate = false;
optsD = optsF; optsD.enableUpdate = true;

sdRows = [];
pairs = { ...
    sprintf('N20_%s_SlowDrift_h08_Fixed', char(topo)),   optsF; ...
    sprintf('N20_%s_SlowDrift_h08_Dynamic', char(topo)), optsD};
for k = 1:2
    tagSD = pairs{k, 1}; oSD = pairs{k, 2};
    fprintf('\n[R3 Task2 %s] Running %s (h_fb=0.8, c0=0.5, enableUpdate=%d)...\n', char(topo), tagSD, oSD.enableUpdate);
    t0 = tic;
    matSD = dispatch_sim(topo, scenSlowComb, sdDir, tagSD, param20File, legacyDiag, oSD);
    rowSD = SummarizeCLGAExperimentMetrics(matSD, tagSD, toc(t0));
    rowSD.EnableUpdate = logical(oSD.enableUpdate);
    rowSD.h_fb_s = oSD.fallbackTimeHeadway;
    rowSD.InitAuth_c0 = oSD.initialAuthorization;
    sdRows = append_row(sdRows, rowSD);
end
writetable(struct2table(sdRows), fullfile(sdDir, sprintf('SlowDrift_CTH08_Metrics_%s.csv', char(topo))));
save(fullfile(sdDir, sprintf('SlowDrift_CTH08_Summary_%s.mat', char(topo))), 'sdRows', 'optsF', 'optsD', 'paramMeta');
end

function run_r3_tplf_suite(rootOut, param20File, paramMeta)
[baseV25, ~] = build_r3_common_configs();
legacyDiag = struct('enable_terminal_specific_admission', true, ...
    'terminal_admission_mode', "direct_evidence", 'allow_non20', true);
scenNoAttack = struct('attack_type', "none");

% 3A: 20-veh TPLF Occlusion_Brake_Disturb with aligned safety envelope
distDir = fullfile(rootOut, 'disturb_aligned');
disturbVec = zeros(181, 1); disturbVec(60:80) = 0.05;
optsOcc = baseV25;
optsOcc.leaderProfileOverride = "hard_braking";
optsOcc.occlusionSchedule = [ ...
    struct('receiver', 8, 'sender', 7, 't_start', 3.5, 't_end', 4.5); ...
    struct('receiver', 16, 'sender', 15, 't_start', 8.0, 't_end', 9.0)];
optsOcc.plantDisturbAccel = disturbVec;
optsOcc.egoDisturbAccelMax = 0.06;
optsOcc.validateDisturbanceEnvelope = true;
tagT = 'N20_TPLF_Occlusion_Brake_Disturb_R3';
fprintf('\n[R3 Task1 TPLF] Running %s...\n', tagT);
t0 = tic;
matT = dispatch_sim("TPLF", scenNoAttack, distDir, tagT, param20File, legacyDiag, optsOcc);
rowT = SummarizeCLGAExperimentMetrics(matT, tagT, toc(t0));
rowT.PlantDisturbMax_mps2 = max(disturbVec);
rowT.DeclaredDisturbBound_mps2 = optsOcc.egoDisturbAccelMax;
rowT.SafetyHorizon_steps = optsOcc.safetyHorizon;
rowT.Layer1EarlyStop = false;
writetable(struct2table(rowT), fullfile(distDir, 'DisturbAligned_R3_TPLF.csv'));

% 3B: Symmetric 20-veh TPLF SlowDrift_Combined under h_fb = 0.8 s
run_r3_cth_lifecycle_and_slowdrift("TPLF", rootOut, param20File, paramMeta);
end

function merge_and_analyze_round3(rootOut, projectRoot)
% 1) Merge Task 1 Disturbance-Aligned R3 (TPF Full6 + TPLF)
tDTpf  = readtable(fullfile(rootOut, 'disturb_aligned', 'DisturbAligned_R3_TPF.csv'));
tDTplf = readtable(fullfile(rootOut, 'disturb_aligned', 'DisturbAligned_R3_TPLF.csv'));
tDAll  = [tDTpf; tDTplf];
writetable(tDAll, fullfile(rootOut, 'disturb_aligned', 'DisturbAligned_R3_ALL.csv'));

% 2) Merge Task 2 SlowDrift CTH h=0.8 (TPF + TPLF) & extract edge (6,4)/(14,12) stats
tSdTpf  = readtable(fullfile(rootOut, 'slowdrift_cth08', 'SlowDrift_CTH08_Metrics_TPF.csv'));
tSdTplf = readtable(fullfile(rootOut, 'slowdrift_cth08', 'SlowDrift_CTH08_Metrics_TPLF.csv'));
tSdAll  = [tSdTpf; tSdTplf];
writetable(tSdAll, fullfile(rootOut, 'slowdrift_cth08', 'SlowDrift_CTH08_Metrics_ALL.csv'));

edgeRows = [];
edgeDefs = { [6, 4], [2.5, 5.5; 11.0, 13.5]; [14, 12], [6.5, 9.5; 13.5, 16.0] };
for rIdx = 1:height(tSdAll)
    S = load(char(tSdAll.MatFile(rIdx)));
    tVec = (0:(S.Num_step - 1))' * S.Ts;
    ctrlMask = false(S.Num_step, 1); ctrlMask(2:end) = true;
    for ee = 1:2
        ek = edgeDefs{ee, 1}; ivs = edgeDefs{ee, 2};
        durMask = ((tVec >= ivs(1,1) & tVec < ivs(1,2)) | (tVec >= ivs(2,1) & tVec < ivs(2,2))) & ctrlMask;
        postMask = (tVec >= ivs(2,2)) & ctrlMask;
        cSeq = S.clga_results.c_hist(:, ek(1), ek(2));
        gSeq = S.clga_results.gate_hist(:, ek(1), ek(2));
        lSeq = S.lambda_run_history(:, ek(1), ek(2));
        alarmSeq = (lSeq < 0.90) | (gSeq == 0);
        wList = S.clga_results.window_records{ek(1)};
        nUpdEdge = 0;
        for ww = 1:numel(wList)
            idxE = find(wList{ww}.snapshot.edgeKeys(:, 2) == ek(2), 1);
            if ~isempty(idxE) && abs(wList{ww}.cAfter(idxE) - wList{ww}.cBefore(idxE)) > 1e-9
                nUpdEdge = nUpdEdge + 1;
            end
        end
        er = struct( ...
            'Label', string(tSdAll.Label(rIdx)), 'Topology', string(tSdAll.Topology(rIdx)), ...
            'EnableUpdate', logical(tSdAll.EnableUpdate(rIdx)), 'h_fb_s', tSdAll.h_fb_s(rIdx), ...
            'Edge', sprintf('(%d,%d)', ek(1), ek(2)), ...
            'c_Init', cSeq(2), 'c_Min_During', min(cSeq(durMask)), 'c_Final', cSeq(end), ...
            'GateOpenRate_During', mean(gSeq(durMask) > 0), ...
            'AlarmRate_During', mean(alarmSeq(durMask)), 'AlarmRate_After', mean(alarmSeq(postMask)), ...
            'UpdatedWinCount_Edge', nUpdEdge);
        edgeRows = append_row(edgeRows, er);
    end
end
writetable(struct2table(edgeRows), fullfile(rootOut, 'slowdrift_cth08', 'SlowDrift_CTH08_Edge64_1412_Summary.csv'));

% 3) Unified Round 3 Timing Breakdown across ALL Round 3 20-veh runs
tLC = readtable(fullfile(rootOut, 'cth_lifecycle', 'Lifecycle_CTH08_Metrics.csv'));
tAB = readtable(fullfile(rootOut, 'latency_ab', 'Layer1_EarlyStop_AB_Metrics.csv'));
tCols = {'Label','Topology','Num_veh','MinSpacing_m','Collision','ProjCnt','SafetyIntCnt', ...
         'SolverFail','FallbackCnt','EnvCov_ViolV0','EnvCov_ViolOrd', ...
         'VehStep_Med_ms','VehStep_P95_ms','VehStep_Max_ms','VehSteps_Over_Ts', ...
         'Proj_P95_ms','Proj_Max_ms','ProjLayer1_P95_ms','ProjLayer1_Max_ms','ProjLayer1_MeanAct_ms', ...
         'ProjLayer1_ConvergedRate','ProjLayer1_MeanStarts','DMPC_P95_ms','Safety_P95_ms', ...
         'KKT_P95_ms','KKT_Max_ms','WinSettle_P95_ms','WinSettle_Max_ms', ...
         'PlatoonStep_Med_ms','PlatoonStep_P95_ms','PlatoonStep_Max_ms','PlatoonSteps_Over_Ts','WallTime_s'};
allR3 = [tAB(:, tCols); tDTplf(:, tCols); tLC(:, tCols); tSdAll(:, tCols)];
writetable(allR3, fullfile(rootOut, 'Round3_Timing_And_Coverage_ALL.csv'));
fprintf('\n[R3 Merge] All Round 3 unified CSVs written to: %s (Round 2 preserved at %s)\n', ...
    rootOut, fullfile(projectRoot, 'results_clga_v25', 'round2_20261129'));
end

% =========================================================================
% Round 4 Suites:
%   Task 1: 20-veh TPF & TPLF built-in hard braking (6-start) coverage audit
%   Task 2: TPF 0.8s CTH learning degradation diagnosis (CTH-aligned loss +
%           multi-eps FD + unified external metrics + degraded-gate CTH)
%   Task 3: Real receiver-side packet_loss [4.0, 7.6)s & recovery vs R3 forced gate
% =========================================================================
function run_r4_task1_hard_braking(rootOut, param20File, paramMeta)
[baseV25, ~] = build_r3_common_configs();
distDir = fullfile(rootOut, 'disturb_aligned');
scenNoAttack = struct('attack_type', "none");

disturbVec = zeros(181, 1);
disturbVec(60:80) = 0.05;
optsOcc = baseV25;
optsOcc.leaderProfileOverride = "hard_braking";
optsOcc.occlusionSchedule = [ ...
    struct('receiver', 8, 'sender', 7, 't_start', 3.5, 't_end', 4.5); ...
    struct('receiver', 16, 'sender', 15, 't_start', 8.0, 't_end', 9.0)];
optsOcc.plantDisturbAccel = disturbVec;
optsOcc.egoDisturbAccelMax = 0.06;
optsOcc.validateDisturbanceEnvelope = true;
optsOcc.projectionLayer1EarlyStop = false; % formal benchmark strictly 6-start

rows = [];
topos = ["TPF", "TPLF"];
for k = 1:2
    topo = topos(k);
    legacyDiag = struct('enable_terminal_specific_admission', true, ...
        'terminal_admission_mode', "direct_evidence", 'allow_non20', true);
    if topo == "TPF"
        legacyDiag.tpf_reference_mode = "zheng";
    end
    tag = sprintf('N20_%s_Occlusion_Brake_Disturb_R4', char(topo));
    fprintf('\n[R4 Task1 %s] Running %s (6-start, built-in hard_braking)...\n', char(topo), tag);
    t0 = tic;
    matPath = dispatch_sim(topo, scenNoAttack, distDir, tag, param20File, legacyDiag, optsOcc);
    row = SummarizeCLGAExperimentMetrics(matPath, tag, toc(t0));
    row.PlantDisturbMax_mps2 = max(disturbVec);
    row.DeclaredDisturbBound_mps2 = optsOcc.egoDisturbAccelMax;
    row.SafetyHorizon_steps = optsOcc.safetyHorizon;
    row.Layer1EarlyStop = false;
    assert(row.EnvCov_ViolV0 == 0 && row.EnvCov_ViolOrd == 0, ...
        'R4 Task1 coverage violation on %s: V0=%d, Ord=%d', tag, row.EnvCov_ViolV0, row.EnvCov_ViolOrd);
    rows = append_row(rows, row);
end

writetable(struct2table(rows), fullfile(distDir, 'Task1_HardBrake_R4_Summary.csv'));
save(fullfile(distDir, 'Task1_HardBrake_R4_Summary.mat'), 'rows', 'optsOcc', 'paramMeta');
fprintf('\n[R4 Task1] Completed TPF & TPLF 20-veh hard braking (both 0 V0 & 0 Ord violations).\n');
end

function run_r4_task2_tpf_cth_diagnosis(rootOut, projectRoot, param20File, paramMeta)
[baseV25, scenSlowComb] = build_r3_common_configs();
baseV25.projectionLayer1EarlyStop = false; % formal benchmark strictly 6-start
sdDir = fullfile(rootOut, 'slowdrift_cth08');
legacyDiag = struct('enable_terminal_specific_admission', true, ...
    'terminal_admission_mode', "direct_evidence", 'allow_non20', true, ...
    'tpf_reference_mode', "zheng");

% Read-only Round 2 (h=0) and Round 3 (h=0.8) TPF SlowDrift baselines
r2FixMat = fullfile(projectRoot, 'results_clga_v25', 'round2_20261129', 'slowdrift_paired', 'N20_TPF_SlowDrift_Fixed.mat');
r2DynMat = fullfile(projectRoot, 'results_clga_v25', 'round2_20261129', 'slowdrift_paired', 'N20_TPF_SlowDrift_Dynamic.mat');
r3FixMat = fullfile(projectRoot, 'results_clga_v25', 'round3_20261130', 'slowdrift_cth08', 'N20_TPF_SlowDrift_h08_Fixed.mat');
r3DynMat = fullfile(projectRoot, 'results_clga_v25', 'round3_20261130', 'slowdrift_cth08', 'N20_TPF_SlowDrift_h08_Dynamic.mat');

% Variant 1: h=0.8 s, learning loss spacing target aligned to d + h*(v_ego_next - v_nom)
optsV1 = baseV25;
optsV1.fallbackTimeHeadway = 0.8;
optsV1.fallbackNominalSpeed = 20.0;
optsV1.fallbackCTHActivationMode = "always";
optsV1.lossUseCTHSpacing = true;
optsV1.initialAuthorization = 0.5;
optsV1.enableUpdate = true;

tagV1 = 'N20_TPF_SlowDrift_h08_CTHLoss_Dynamic';
fprintf('\n[R4 Task2] Running Variant 1: %s (h=0.8, lossUseCTHSpacing=true)...\n', tagV1);
t0 = tic;
matV1 = dispatch_sim("TPF", scenSlowComb, sdDir, tagV1, param20File, legacyDiag, optsV1);
wallV1 = toc(t0);

% Multi-epsilon closed-loop FD verification on Variant 1 windows (verifying -h*Dv_ego_next)
SV1 = load(matV1);
fdRows = [];
fdTargets = [4, 2; 6, 3; 6, 4]; % [veh, winIdx]: accel/cruise & slow-drift windows
epsGrid = [1e-3, 1e-4, 1e-5];
for tt = 1:size(fdTargets, 1)
    vv = fdTargets(tt, 1); ww = fdTargets(tt, 2);
    wRec = SV1.clga_results.window_records{vv}{ww};
    rep = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, SV1.clga_options, ...
        struct('computeFD', true, 'fdEpsList', epsGrid));
    for m = 1:size(wRec.snapshot.edgeKeys, 1)
        ek = wRec.snapshot.edgeKeys(m, :);
        pe = rep.fdReport.perEdge(m);
        for ee = 1:numel(epsGrid)
            fr = struct( ...
                'Vehicle', vv, 'WindowIdx', ww, 'StartStep', wRec.snapshot.startStep, ...
                'Edge', sprintf('(%d,%d)', ek(1), ek(2)), 'Eps', epsGrid(ee), ...
                'q_KKT', rep.q_KKT(m), 'q_FD', pe.qFD(ee), ...
                'AbsErr', pe.absErr(ee), 'RelErr', pe.relErr(ee), ...
                'FD_Scheme', string(pe.scheme(ee)), ...
                'BranchChanged', logical(pe.branchChanged(ee)), ...
                'BranchChangedPlus', logical(pe.branchChangedPlus(ee)), ...
                'BranchChangedMinus', logical(pe.branchChangedMinus(ee)), ...
                'EdgeGradValid', logical(rep.edgeGradValid(m)), ...
                'LossMatchAbsDiff', abs(rep.conditionalLoss - wRec.conditionalLoss));
            fdRows = append_row(fdRows, fr);
        end
    end
end
writetable(struct2table(fdRows), fullfile(sdDir, 'Task2_CTHLoss_FD_Verification.csv'));

% Recompute unified external metrics across baselines + Variant 1
mR2Fix = compute_r4_unified_external_metrics(r2FixMat, 'N20_TPF_SlowDrift_h0_Fixed',   'round2_20261129', baseV25, scenSlowComb, NaN);
mR2Dyn = compute_r4_unified_external_metrics(r2DynMat, 'N20_TPF_SlowDrift_h0_Dynamic', 'round2_20261129', baseV25, scenSlowComb, NaN);
mR3Fix = compute_r4_unified_external_metrics(r3FixMat, 'N20_TPF_SlowDrift_h08_Fixed',  'round3_20261130', baseV25, scenSlowComb, NaN);
mR3Dyn = compute_r4_unified_external_metrics(r3DynMat, 'N20_TPF_SlowDrift_h08_Fix20Loss_Dynamic', 'round3_20261130', baseV25, scenSlowComb, NaN);
mVar1  = compute_r4_unified_external_metrics(matV1,    tagV1,                          'round4_20261130', baseV25, scenSlowComb, wallV1);

allM = [mR2Fix; mR2Dyn; mR3Fix; mR3Dyn; mVar1];

% Check contingency: if Fixed-20m task loss OR DeltaU_RMS still worsens vs h=0.8 Fixed,
% run degraded-gate-triggered CTH (online gate==0 trigger) Fixed & Dynamic pair!
needDeg = (mVar1.Ext_MeanTaskLoss_Fix20 > mR3Fix.Ext_MeanTaskLoss_Fix20 + 1e-12) || ...
          (mVar1.Ext_DeltaU_RMS > mR3Fix.Ext_DeltaU_RMS + 1e-12);
fprintf('\n[R4 Task2] Variant 1 vs h=0.8 Fixed: ExtLoss %.6g vs %.6g, DeltaU %.2f vs %.2f -> needDegradedGate=%d\n', ...
    mVar1.Ext_MeanTaskLoss_Fix20, mR3Fix.Ext_MeanTaskLoss_Fix20, mVar1.Ext_DeltaU_RMS, mR3Fix.Ext_DeltaU_RMS, needDeg);

degAuditRows = [];
if needDeg
    optsDegF = baseV25;
    optsDegF.fallbackTimeHeadway = 0.8;
    optsDegF.fallbackNominalSpeed = 20.0;
    optsDegF.fallbackCTHActivationMode = "degraded_gate";
    optsDegF.lossUseCTHSpacing = false;
    optsDegF.initialAuthorization = 0.5;
    optsDegF.enableUpdate = false;
    optsDegD = optsDegF;
    optsDegD.enableUpdate = true;

    tagDegF = 'N20_TPF_SlowDrift_h08_DegradedGate_Fixed';
    tagDegD = 'N20_TPF_SlowDrift_h08_DegradedGate_Dynamic';
    fprintf('\n[R4 Task2 Contingency] Running %s & %s (fallbackCTHActivationMode="degraded_gate")...\n', tagDegF, tagDegD);
    t0 = tic;
    matDegF = dispatch_sim("TPF", scenSlowComb, sdDir, tagDegF, param20File, legacyDiag, optsDegF);
    wallDegF = toc(t0);
    t0 = tic;
    matDegD = dispatch_sim("TPF", scenSlowComb, sdDir, tagDegD, param20File, legacyDiag, optsDegD);
    wallDegD = toc(t0);

    mDegF = compute_r4_unified_external_metrics(matDegF, tagDegF, 'round4_20261130', baseV25, scenSlowComb, wallDegF);
    mDegD = compute_r4_unified_external_metrics(matDegD, tagDegD, 'round4_20261130', baseV25, scenSlowComb, wallDegD);
    allM = [allM; mDegF; mDegD];

    % Record exact degraded-gate trigger condition & activated vehicle-steps
    degMats = {tagDegF, matDegF; tagDegD, matDegD};
    for dd = 1:2
        SD = load(degMats{dd, 2});
        actMat = logical(SD.clga_results.cth_active_hist(2:end, :));
        [rA, cA] = find(actMat);
        vehList = unique(cA)';
        stepRangeStr = "";
        if ~isempty(rA)
            stepRangeStr = sprintf('steps %d..%d (t=%.1f..%.1fs)', min(rA)+1, max(rA)+1, min(rA)*SD.Ts, max(rA)*SD.Ts);
        end
        da = struct( ...
            'Label', string(degMats{dd, 1}), ...
            'TriggerRule', "online_any_incoming_v2v_gate_closed (gate_ij == 0)", ...
            'CTH_ActiveVehSteps', sum(actMat, 'all'), ...
            'TotalVehSteps', numel(actMat), ...
            'ActiveVehicles', mat2str(vehList), ...
            'ActiveStepSpan', string(stepRangeStr));
        degAuditRows = append_row(degAuditRows, da);
    end
    writetable(struct2table(degAuditRows), fullfile(sdDir, 'Task2_DegradedGate_Activation_Audit.csv'));
end

% Compute relative deltas vs h=0.8 Fixed (and vs own matched Fixed for degraded_gate)
for i = 1:numel(allM)
    allM(i).DeltaLossFix20_vs_h08Fixed_Pct = 100 * (allM(i).Ext_MeanTaskLoss_Fix20 - mR3Fix.Ext_MeanTaskLoss_Fix20) / mR3Fix.Ext_MeanTaskLoss_Fix20;
    allM(i).DeltaDU_vs_h08Fixed_Pct        = 100 * (allM(i).Ext_DeltaU_RMS - mR3Fix.Ext_DeltaU_RMS) / mR3Fix.Ext_DeltaU_RMS;
end
writetable(struct2table(allM), fullfile(sdDir, 'Task2_TPF_CTH_Diagnosis_Comparison.csv'));
save(fullfile(sdDir, 'Task2_TPF_CTH_Diagnosis_Summary.mat'), 'allM', 'fdRows', 'degAuditRows', 'needDeg', 'paramMeta');
fprintf('\n[R4 Task2] Comparison CSV written to %s\n', fullfile(sdDir, 'Task2_TPF_CTH_Diagnosis_Comparison.csv'));
end

function m = compute_r4_unified_external_metrics(matPath, label, sourceArchive, refOpts, refScen, wallSec)
S = load(matPath);
cr = S.clga_results;
co = S.clga_options;
Num_step = S.Num_step;
Num_veh  = S.Num_veh;
ctrlIdx  = 2:Num_step;

% Programmatic config & evaluation sample parity verification
cfgOk = (Num_veh == 20) && (Num_step == 181) && (abs(S.Ts - 0.1) < 1e-12) && (abs(S.d - 20.0) < 1e-12) && ...
        (co.radarSeed == refOpts.radarSeed) && (abs(co.initialAuthorization - 0.5) < 1e-12) && ...
        (abs(co.learningRate - refOpts.learningRate) < 1e-12) && (abs(co.tauQ - refOpts.tauQ) < 1e-12) && ...
        (abs(co.deltaMax - refOpts.deltaMax) < 1e-12) && ...
        (abs(co.q_d - 1.0) < 1e-12) && (abs(co.q_v - 1.0) < 1e-12) && (abs(co.q_du - 0.1) < 1e-12) && ...
        (abs(co.d_s - 20.0) < 1e-12) && (abs(co.v_s - 5.0) < 1e-12) && (abs(co.u_s - 1000.0) < 1e-12) && ...
        isequal(S.scenario.attack_edges, refScen.attack_edges);
evalCnt = sum(logical(cr.task_loss_valid_hist(ctrlIdx, :)), 'all');
assert(cfgOk && evalCnt == numel(ctrlIdx) * Num_veh, ...
    'Config/sample parity mismatch on %s (cfgOk=%d, evalCnt=%d).', label, cfgOk, evalCnt);

% Unified external metrics recomputed identically from trajectory MAT
gaps  = [S.x0(ctrlIdx) - S.Position(ctrlIdx, 1), S.Position(ctrlIdx, 1:end-1) - S.Position(ctrlIdx, 2:end)];
vLead = [S.v0(ctrlIdx), S.Velocity(ctrlIdx, 1:end-1)];
vEgo  = S.Velocity(ctrlIdx, :);
e_d_fix20 = gaps - S.d;
e_d_cth08 = gaps - (S.d + 0.8 * (vEgo - 20.0));
e_v_rel   = vLead - vEgo;
du_all    = [S.U(2, :) - S.Torque(1, :); diff(S.U(ctrlIdx, :), 1, 1)]; % matches equilibrium_init step 2
du_ctrl   = diff(S.U(ctrlIdx, :), 1, 1);                                % matches SummarizeCLGAExperimentMetrics

loss_pos_fix20 = mean(co.q_d  * (e_d_fix20 / co.d_s).^2, 'all');
loss_pos_cth08 = mean(co.q_d  * (e_d_cth08 / co.d_s).^2, 'all');
loss_vel_rel   = mean(co.q_v  * (e_v_rel   / co.v_s).^2, 'all');
loss_du        = mean(co.q_du * (du_all    / co.u_s).^2, 'all');
ext_loss_fix20 = loss_pos_fix20 + loss_vel_rel + loss_du;
own_loss       = mean(cr.task_loss_hist(ctrlIdx, :), 'all', 'omitnan');

lossUseCth = isfield(co, 'lossUseCTHSpacing') && logical(co.lossUseCTHSpacing);
if ~lossUseCth
    assert(abs(ext_loss_fix20 - own_loss) < 1e-11, ...
        'External Fix20 loss (%.12g) != MAT task_loss_hist (%.12g) on %s', ext_loss_fix20, own_loss, label);
else
    assert(abs((loss_pos_cth08 + loss_vel_rel + loss_du) - own_loss) < 1e-11, ...
        'External CTH08 loss != MAT task_loss_hist on %s', label);
end

h_fb_val = 0.0;
if isfield(co, 'fallbackTimeHeadway') && ~isempty(co.fallbackTimeHeadway)
    h_fb_val = double(co.fallbackTimeHeadway);
end
cthMode = "always";
if isfield(co, 'fallbackCTHActivationMode') && ~isempty(co.fallbackCTHActivationMode)
    cthMode = string(co.fallbackCTHActivationMode);
end
if isfield(cr, 'cth_active_hist') && ~isempty(cr.cth_active_hist)
    cthActSteps = sum(logical(cr.cth_active_hist(ctrlIdx, :)), 'all');
elseif h_fb_val > 0
    cthActSteps = numel(ctrlIdx) * Num_veh;
else
    cthActSteps = 0;
end

% Extract (6,4) and (14,12) edge authorization stats & updated window count
tVec = (0:(Num_step - 1))' * S.Ts;
ctrlMask = false(Num_step, 1); ctrlMask(2:end) = true;
dur64   = ((tVec >= 2.5 & tVec < 5.5)  | (tVec >= 11.0 & tVec < 13.5)) & ctrlMask;
dur1412 = ((tVec >= 6.5 & tVec < 9.5)  | (tVec >= 13.5 & tVec < 16.0)) & ctrlMask;
c64     = cr.c_hist(:, 6, 4);
c1412   = cr.c_hist(:, 14, 12);
updWins = 0;
for vv = 1:Num_veh
    wl = cr.window_records{vv};
    for ww = 1:numel(wl)
        if any(abs(wl{ww}.cAfter - wl{ww}.cBefore) > 1e-9)
            updWins = updWins + 1;
        end
    end
end

m = struct( ...
    'Label', string(label), ...
    'SourceArchive', string(sourceArchive), ...
    'h_fb_s', h_fb_val, ...
    'CTH_ActMode', cthMode, ...
    'LossUseCTH', lossUseCth, ...
    'EnableUpdate', logical(co.enableUpdate), ...
    'ConfigVerified', cfgOk, ...
    'EvalSampleCount', evalCnt, ...
    'CTH_ActiveVehSteps', cthActSteps, ...
    'Ext_MeanTaskLoss_Fix20', ext_loss_fix20, ...
    'Ext_Loss_Pos_Fix20', loss_pos_fix20, ...
    'Ext_Loss_VelRel', loss_vel_rel, ...
    'Ext_Loss_DeltaU', loss_du, ...
    'Own_MeanLearningLoss', own_loss, ...
    'Own_Loss_Pos_CTH08', loss_pos_cth08, ...
    'Ext_Ed_Fix20_RMS', sqrt(mean(e_d_fix20.^2, 'all')), ...
    'Ext_Ed_CTH08_RMS', sqrt(mean(e_d_cth08.^2, 'all')), ...
    'Ext_EvRel_RMS', sqrt(mean(e_v_rel.^2, 'all')), ...
    'Ext_DeltaU_RMS', sqrt(mean(du_ctrl.^2, 'all')), ...
    'Ext_DeltaU_AllSteps_RMS', sqrt(mean(du_all.^2, 'all')), ...
    'Edge64_cMinDuring', min(c64(dur64)), ...
    'Edge64_cFinal', c64(end), ...
    'Edge1412_cMinDuring', min(c1412(dur1412)), ...
    'Edge1412_cFinal', c1412(end), ...
    'UpdatedWinCnt', updWins, ...
    'MinSpacing_m', min(gaps, [], 'all'), ...
    'Collision', any(gaps <= 0, 'all'), ...
    'SolverFail', sum(~S.solver_hist.solver_solution_ok(ctrlIdx, :), 'all'), ...
    'FallbackCnt', sum(S.fallback_used(ctrlIdx, :), 'all'), ...
    'DeltaLossFix20_vs_h08Fixed_Pct', NaN, ...
    'DeltaDU_vs_h08Fixed_Pct', NaN, ...
    'WallTime_s', wallSec, ...
    'MatFile', string(matPath));
end

function run_r4_task3_real_packet_loss(rootOut, projectRoot, param20File, paramMeta)
[baseV25, ~] = build_r3_common_configs();
lcDir = fullfile(rootOut, 'cth_lifecycle');
legacyDiag = struct('enable_terminal_specific_admission', true, ...
    'terminal_admission_mode', "direct_evidence", 'allow_non20', true, ...
    'tpf_reference_mode', "zheng");

% Build real receiver-side packet_loss scenario on ALL 37 actual 20-veh TPF V2V edges over [4.0, 7.6) s
tpfEdges = [2, 1];
for vv = 3:20
    tpfEdges = [tpfEdges; vv, vv - 1; vv, vv - 2]; %#ok<AGROW>
end
nE = size(tpfEdges, 1); % 37 edges
pTemplate = struct('start_time', 4.0, 'end_time', 7.6, 'data_scale', 1.0, ...
    'physics_scale', 1.0, 'attack_type', "packet_loss");
scenPL = struct( ...
    'attack_type', "packet_loss", ...
    'attack_edges', tpfEdges, ...
    'attack_starts', repmat(4.0, nE, 1), ...
    'attack_ends', repmat(7.6, nE, 1), ...
    'attack_type_by_edge', repmat("packet_loss", nE, 1), ...
    'attack_pulses', repmat(pTemplate, nE, 1), ...
    'half_open_attack_intervals', true);

optsPL = baseV25;
optsPL.fallbackTimeHeadway = 0.8;
optsPL.fallbackNominalSpeed = 20.0;
optsPL.fallbackCTHActivationMode = "always";
optsPL.lossUseCTHSpacing = false;
optsPL.enableUpdate = true;
optsPL.initialAuthorization = 0.5;
optsPL.resetWindowOnModeChange = true;
optsPL.leaderProfileOverride = "lifecycle_brake";
optsPL.forceCloseCommGate = false;
optsPL.forceCloseCommGateIntervals = zeros(0, 2);
optsPL.projectionLayer1EarlyStop = false; % formal benchmark strictly 6-start

tagPL = 'N20_TPF_CTH08_Lifecycle_RealPacketLoss';
fprintf('\n[R4 Task3] Running %s (real packet_loss on %d TPF edges, [4.0, 7.6)s, forceClose OFF)...\n', tagPL, nE);
t0 = tic;
matPL = dispatch_sim("TPF", scenPL, lcDir, tagPL, param20File, legacyDiag, optsPL);
wallPL = toc(t0);
rowPL = SummarizeCLGAExperimentMetrics(matPL, tagPL, wallPL);

% Detailed receiver-side packet_loss, cache-isolation, recovery & window audit
S = load(matPL);
cr = S.clga_results;
tVec = (0:(S.Num_step - 1))' * S.Ts;
preSteps = find(tVec > 0 & tVec < 4.0);      % steps 2..40 (39 steps)
outSteps = find(tVec >= 4.0 & tVec < 7.6);   % steps 41..76 (36 steps)
recSteps = find(tVec >= 7.6);                % steps 77..181 (105 steps)

% Extract edge-step tensors over all 37 topology edges
rxPre = zeros(numel(preSteps), nE); rxOut = zeros(numel(outSteps), nE); rxRec = zeros(numel(recSteps), nE);
ageOut = zeros(numel(outSteps), nE); ageRecFirst = zeros(1, nE);
ldsOut = zeros(numel(outSteps), nE); ldsRecFirst = zeros(1, nE);
gapRecFirst = zeros(1, nE);
gPre = zeros(numel(preSteps), nE); gOut = zeros(numel(outSteps), nE); gRec = zeros(numel(recSteps), nE);
wRPre = zeros(numel(preSteps), nE); wROut = zeros(numel(outSteps), nE); wRRec = zeros(numel(recSteps), nE);
wTPre = zeros(numel(preSteps), nE); wTOut = zeros(numel(outSteps), nE); wTRec = zeros(numel(recSteps), nE);
thPre = zeros(numel(preSteps), nE); thOut = zeros(numel(outSteps), nE); thRec = zeros(numel(recSteps), nE);
cacheNeverFusedOk = true;
obsFirstRecEvid = strings(0, 1); unobsFirstRecEvid = strings(0, 1);
obsSecondRecEvid = strings(0, 1); unobsSecondRecEvid = strings(0, 1);
firstRxStepByEdge = NaN(1, nE);
firstGateOpenStepByEdge = NaN(1, nE);

for ee = 1:nE
    i = tpfEdges(ee, 1); j = tpfEdges(ee, 2);
    rxPre(:, ee)  = S.packet_received_history(preSteps, i, j);
    rxOut(:, ee)  = S.packet_received_history(outSteps, i, j);
    rxRec(:, ee)  = S.packet_received_history(recSteps, i, j);
    ageOut(:, ee) = S.packet_age_history(outSteps, i, j);
    ldsOut(:, ee) = cr.last_delivery_step_hist(outSteps, i, j);
    ageRecFirst(ee) = S.packet_age_history(recSteps(1), i, j);
    ldsRecFirst(ee) = cr.last_delivery_step_hist(recSteps(1), i, j);
    gapRecFirst(ee) = cr.prev_packet_step_gap_hist(recSteps(1), i, j);

    gPre(:, ee)  = cr.gate_hist(preSteps, i, j);
    gOut(:, ee)  = cr.gate_hist(outSteps, i, j);
    gRec(:, ee)  = cr.gate_hist(recSteps, i, j);
    wRPre(:, ee) = cr.w_run_hist(preSteps, i, j);
    wROut(:, ee) = cr.w_run_hist(outSteps, i, j);
    wRRec(:, ee) = cr.w_run_hist(recSteps, i, j);
    wTPre(:, ee) = cr.w_ter_hist(preSteps, i, j);
    wTOut(:, ee) = cr.w_ter_hist(outSteps, i, j);
    wTRec(:, ee) = cr.w_ter_hist(recSteps, i, j);
    thPre(:, ee) = S.T_hist_hist(preSteps, i, j);
    thOut(:, ee) = S.T_hist_hist(outSteps, i, j);
    thRec(:, ee) = S.T_hist_hist(recSteps, i, j);

    pvOut = cr.packet_valid_hist(outSteps, i, j);
    csOut = cr.comm_source_hist(outSteps, i, j);
    evOut = cr.evidence_status_hist(outSteps, i, j);
    if any(pvOut) || any(csOut ~= "unavailable") || any(evOut ~= "packet_invalid")
        cacheNeverFusedOk = false;
    end

    iRx = find(S.packet_received_history(recSteps, i, j) > 0, 1, 'first');
    if ~isempty(iRx), firstRxStepByEdge(ee) = recSteps(iRx); end
    iGo = find(cr.gate_hist(recSteps, i, j) > 0, 1, 'first');
    if ~isempty(iGo), firstGateOpenStepByEdge(ee) = recSteps(iGo); end

    if j == i - 1
        obsFirstRecEvid(end+1, 1)  = cr.evidence_status_hist(recSteps(1), i, j); %#ok<AGROW>
        obsSecondRecEvid(end+1, 1) = cr.evidence_status_hist(recSteps(2), i, j); %#ok<AGROW>
    else
        unobsFirstRecEvid(end+1, 1)  = cr.evidence_status_hist(recSteps(1), i, j); %#ok<AGROW>
        unobsSecondRecEvid(end+1, 1) = cr.evidence_status_hist(recSteps(2), i, j); %#ok<AGROW>
    end
end

expectedOutDrops = numel(outSteps) * nE; % 36 * 37 = 1332
actualOutDelivered = sum(rxOut > 0, 'all');
actualOutDropped   = sum(rxOut == 0, 'all');
ageStrictlyIncOk   = isequal(ageOut, repmat((1:numel(outSteps))', 1, nE));
ldsFrozenAt40Ok    = all(ldsOut == preSteps(end), 'all');

% Window audit across all 19 followers (veh = 2..20)
nPreWins = 0; nOutWins = 0; nRecWins = 0;
nOutWinsFrozen = 0; nOutEdgesFrozen = 0;
nTrunc41 = 0; nTrunc77 = 0;
firstValidLearnWinStart = Inf; firstValidLearnWinEnd = NaN; firstValidLearnWinVeh = NaN;
firstValidLearnWinUpdEdges = 0;
nPostRecValidUpdEdges = 0; nPostRecInvalidUpdEdges = 0;
nPostRecUpdatedWins = 0;
for veh = 2:S.Num_veh
    wl = cr.window_records{veh};
    starts = cellfun(@(w) w.snapshot.startStep, wl);
    reasons = string(cellfun(@(w) char(w.closeReason), wl, 'UniformOutput', false));
    i41 = find(starts == outSteps(1), 1, 'first');
    i77 = find(starts == recSteps(1), 1, 'first');
    if ~isempty(i41) && i41 >= 2 && reasons(i41 - 1) == "gate_transition_truncated"
        nTrunc41 = nTrunc41 + 1;
    end
    if ~isempty(i77) && i77 >= 2 && reasons(i77 - 1) == "gate_transition_truncated"
        nTrunc77 = nTrunc77 + 1;
    end
    for ww = 1:numel(wl)
        w = wl{ww};
        s0 = w.snapshot.startStep;
        s1 = s0 + w.windowLengthActual - 1;
        if s0 < outSteps(1)
            nPreWins = nPreWins + 1;
        elseif s0 < recSteps(1)
            nOutWins = nOutWins + 1;
            if all(w.frozenReason == "gate_closed_full_window") && max(abs(w.cAfter - w.cBefore)) <= 1e-12
                nOutWinsFrozen = nOutWinsFrozen + 1;
                nOutEdgesFrozen = nOutEdgesFrozen + numel(w.cBefore);
            end
        else
            nRecWins = nRecWins + 1;
            updM = abs(w.cAfter - w.cBefore) > 1e-9;
            if w.validSampleCount >= S.clga_options.minValidSamples && all(w.gateOpenCount > 0) && any(w.edgeGradValid)
                if s0 < firstValidLearnWinStart || (s0 == firstValidLearnWinStart && sum(updM) > firstValidLearnWinUpdEdges)
                    firstValidLearnWinStart = s0;
                    firstValidLearnWinEnd   = s1;
                    firstValidLearnWinVeh   = veh;
                    firstValidLearnWinUpdEdges = sum(updM);
                end
            end
            if any(updM)
                nPostRecUpdatedWins = nPostRecUpdatedWins + 1;
                for mm = find(updM)
                    if w.edgeGradValid(mm) && w.frozenReason(mm) == ""
                        nPostRecValidUpdEdges = nPostRecValidUpdEdges + 1;
                    else
                        nPostRecInvalidUpdEdges = nPostRecInvalidUpdEdges + 1;
                    end
                end
            end
        end
    end
end

% Assert key Task 3 invariants
assert(actualOutDelivered == 0 && actualOutDropped == expectedOutDrops, ...
    'Task3 outage drop mismatch: delivered=%d, dropped=%d, expected=%d', actualOutDelivered, actualOutDropped, expectedOutDrops);
assert(ageStrictlyIncOk && ldsFrozenAt40Ok && cacheNeverFusedOk, ...
    'Task3 packet age / last_delivery_step / cache isolation failed.');

% Export Phase Summary CSV (pre / outage / recovery)
phaseRows = [ ...
    struct('Phase', "PreOutage_[0.1,4.0)s", 'Steps', sprintf('%d..%d', preSteps(1), preSteps(end)), ...
        'StepCount', numel(preSteps), 'ExpectedEdgeSteps', numel(preSteps)*nE, ...
        'DeliveredPackets', sum(rxPre>0,'all'), 'DroppedPackets', sum(rxPre==0,'all'), ...
        'PacketAge_Min', min(S.packet_age_history(preSteps, 2:end, :),[],'all','omitnan'), ...
        'PacketAge_Max', max(S.packet_age_history(preSteps, 2:end, :),[],'all','omitnan'), ...
        'GateOpenRate', mean(gPre>0,'all'), 'Mean_wRun', mean(wRPre,'all'), 'Max_wRun', max(wRPre,[],'all'), ...
        'Mean_wTer', mean(wTPre,'all'), 'Max_wTer', max(wTPre,[],'all'), ...
        'Mean_T_hist', mean(thPre,'all'), 'Min_T_hist', min(thPre,[],'all'), ...
        'WindowCount_Followers', nPreWins); ...
    struct('Phase', "Outage_[4.0,7.6)s", 'Steps', sprintf('%d..%d', outSteps(1), outSteps(end)), ...
        'StepCount', numel(outSteps), 'ExpectedEdgeSteps', expectedOutDrops, ...
        'DeliveredPackets', actualOutDelivered, 'DroppedPackets', actualOutDropped, ...
        'PacketAge_Min', min(ageOut,[],'all'), 'PacketAge_Max', max(ageOut,[],'all'), ...
        'GateOpenRate', mean(gOut>0,'all'), 'Mean_wRun', mean(wROut,'all'), 'Max_wRun', max(wROut,[],'all'), ...
        'Mean_wTer', mean(wTOut,'all'), 'Max_wTer', max(wTOut,[],'all'), ...
        'Mean_T_hist', mean(thOut,'all'), 'Min_T_hist', min(thOut,[],'all'), ...
        'WindowCount_Followers', nOutWins); ...
    struct('Phase', "Recovery_[7.6,18.0]s", 'Steps', sprintf('%d..%d', recSteps(1), recSteps(end)), ...
        'StepCount', numel(recSteps), 'ExpectedEdgeSteps', numel(recSteps)*nE, ...
        'DeliveredPackets', sum(rxRec>0,'all'), 'DroppedPackets', sum(rxRec==0,'all'), ...
        'PacketAge_Min', min(S.packet_age_history(recSteps, 2:end, :),[],'all','omitnan'), ...
        'PacketAge_Max', max(S.packet_age_history(recSteps, 2:end, :),[],'all','omitnan'), ...
        'GateOpenRate', mean(gRec>0,'all'), 'Mean_wRun', mean(wRRec,'all'), 'Max_wRun', max(wRRec,[],'all'), ...
        'Mean_wTer', mean(wTRec,'all'), 'Max_wTer', max(wTRec,[],'all'), ...
        'Mean_T_hist', mean(thRec,'all'), 'Min_T_hist', min(thRec,[],'all'), ...
        'WindowCount_Followers', nRecWins)];
writetable(struct2table(phaseRows), fullfile(lcDir, 'Task3_RealPacketLoss_PhaseSummary.csv'));

% Export Detailed Recovery & Window Audit CSV
recAudit = struct( ...
    'Label', string(tagPL), ...
    'TopologyEdgeCount', nE, ...
    'OutageStepCount', numel(outSteps), ...
    'ExpectedDroppedEdgeSteps', expectedOutDrops, ...
    'ActualDeliveredInOutage', actualOutDelivered, ...
    'ActualDroppedInOutage', actualOutDropped, ...
    'PacketAgeStrictlyInc_1_to_36', ageStrictlyIncOk, ...
    'LastDeliveryStepFrozenAt40', ldsFrozenAt40Ok, ...
    'OldCacheNeverFusedAsFresh', cacheNeverFusedOk, ...
    'FirstRecoveryPacketStep', min(firstRxStepByEdge), ...
    'FirstRecoveryPacketTime_s', (min(firstRxStepByEdge) - 1) * S.Ts, ...
    'RecoveryStepGap_Min', min(gapRecFirst), ...
    'RecoveryStepGap_Max', max(gapRecFirst), ...
    'RecoveryStepLastDeliveryStep', min(ldsRecFirst), ...
    'GateReopenStep_All37Edges', max(firstGateOpenStepByEdge), ...
    'GateReopenTime_s', (max(firstGateOpenStepByEdge) - 1) * S.Ts, ...
    'ObsEdge_Step77_Evidence', obsFirstRecEvid(1), ...
    'UnobsEdge_Step77_Evidence', unobsFirstRecEvid(1), ...
    'UnobsEdge_Step78_Evidence', unobsSecondRecEvid(1), ...
    'TruncatedAtOutageStep41_VehCnt', nTrunc41, ...
    'TruncatedAtRecoverStep77_VehCnt', nTrunc77, ...
    'OutageWindowsFrozen_Cnt', nOutWinsFrozen, ...
    'OutageWindowsTotal_Cnt', nOutWins, ...
    'FirstValidLearnWin_StartStep', firstValidLearnWinStart, ...
    'FirstValidLearnWin_StartTime_s', (firstValidLearnWinStart - 1) * S.Ts, ...
    'FirstValidLearnWin_EndStep', firstValidLearnWinEnd, ...
    'FirstValidLearnWin_EndTime_s', (firstValidLearnWinEnd - 1) * S.Ts, ...
    'FirstValidLearnWin_SampleVeh', firstValidLearnWinVeh, ...
    'PostRecover_UpdatedWins', nPostRecUpdatedWins, ...
    'PostRecover_ValidEdgeUpdates', nPostRecValidUpdEdges, ...
    'PostRecover_InvalidEdgeUpdates', nPostRecInvalidUpdEdges);
writetable(struct2table(recAudit), fullfile(lcDir, 'Task3_RealPacketLoss_WindowAndRecoveryAudit.csv'));

% Side-by-side comparison vs Round 3 Forced-Gate-Close read-only baseline
r3LcMat = fullfile(projectRoot, 'results_clga_v25', 'round3_20261130', 'cth_lifecycle', ...
    'N20_TPF_CTH08_Lifecycle_OutageRecoverBrake.mat');
rowR3 = SummarizeCLGAExperimentMetrics(r3LcMat, 'R3_ForcedGateClose_CTH08', NaN);
SR3 = load(r3LcMat);
rxOutR3 = zeros(numel(outSteps), nE);
thOutR3 = zeros(numel(outSteps), nE);
thRec1R3 = zeros(1, nE);
for ee = 1:nE
    i = tpfEdges(ee, 1); j = tpfEdges(ee, 2);
    rxOutR3(:, ee) = SR3.packet_received_history(outSteps, i, j);
    thOutR3(:, ee) = SR3.T_hist_hist(outSteps, i, j);
    thRec1R3(ee)   = SR3.T_hist_hist(recSteps(1), i, j);
end

compRows = [ ...
    struct('Mode', "R3_ForcedGateClose", 'Label', rowR3.Label, ...
        'OutageMechanism', "forceCloseCommGateIntervals=[4.0,7.6)", ...
        'Outage_DeliveredPkts', sum(rxOutR3>0,'all'), 'Outage_DroppedPkts', sum(rxOutR3==0,'all'), ...
        'Outage_MaxPacketAge', max(SR3.packet_age_history(outSteps, 2:end, :),[],'all','omitnan'), ...
        'Outage_Min_T_hist', min(thOutR3,[],'all'), 'RecoverStep77_Mean_T_hist', mean(thRec1R3), ...
        'Outage_Max_wRun', max(abs(SR3.clga_results.w_run_hist(outSteps, 2:end, :)),[],'all','omitnan'), ...
        'Outage_Max_wTer', max(abs(SR3.clga_results.w_ter_hist(outSteps, 2:end, :)),[],'all','omitnan'), ...
        'MinSpacing_m', rowR3.MinSpacing_m, 'Collision', rowR3.Collision, ...
        'Ed_Fixed20_RMS', rowR3.Ed_RMS, 'Ed_CTH08_RMS', rowR3.Ed_CTH_RMS, ...
        'Ev_RMS', rowR3.Ev_RMS, 'DeltaU_RMS', rowR3.DeltaU_RMS, ...
        'SolverFail', rowR3.SolverFail, 'FallbackCnt', rowR3.FallbackCnt, 'SafetyIntCnt', rowR3.SafetyIntCnt, ...
        'EnvCov_ViolV0', rowR3.EnvCov_ViolV0, 'EnvCov_ViolOrd', rowR3.EnvCov_ViolOrd, ...
        'UpdatedWinCnt', rowR3.UpdatedWinCnt, 'TotalWinCnt', rowR3.TotalWinCnt, ...
        'c_Min', rowR3.c_Min, 'c_Mean', rowR3.c_Mean, 'c_Max', rowR3.c_Max, 'MatFile', string(r3LcMat)); ...
    struct('Mode', "R4_RealPacketLoss", 'Label', rowPL.Label, ...
        'OutageMechanism', "packet_loss_all_37_TPF_edges_[4.0,7.6)", ...
        'Outage_DeliveredPkts', actualOutDelivered, 'Outage_DroppedPkts', actualOutDropped, ...
        'Outage_MaxPacketAge', max(ageOut,[],'all'), ...
        'Outage_Min_T_hist', min(thOut,[],'all'), 'RecoverStep77_Mean_T_hist', mean(thRec(1, :)), ...
        'Outage_Max_wRun', max(abs(wROut),[],'all'), ...
        'Outage_Max_wTer', max(abs(wTOut),[],'all'), ...
        'MinSpacing_m', rowPL.MinSpacing_m, 'Collision', rowPL.Collision, ...
        'Ed_Fixed20_RMS', rowPL.Ed_RMS, 'Ed_CTH08_RMS', rowPL.Ed_CTH_RMS, ...
        'Ev_RMS', rowPL.Ev_RMS, 'DeltaU_RMS', rowPL.DeltaU_RMS, ...
        'SolverFail', rowPL.SolverFail, 'FallbackCnt', rowPL.FallbackCnt, 'SafetyIntCnt', rowPL.SafetyIntCnt, ...
        'EnvCov_ViolV0', rowPL.EnvCov_ViolV0, 'EnvCov_ViolOrd', rowPL.EnvCov_ViolOrd, ...
        'UpdatedWinCnt', rowPL.UpdatedWinCnt, 'TotalWinCnt', rowPL.TotalWinCnt, ...
        'c_Min', rowPL.c_Min, 'c_Mean', rowPL.c_Mean, 'c_Max', rowPL.c_Max, 'MatFile', string(matPL))];
writetable(struct2table(compRows), fullfile(lcDir, 'Task3_RealPacketLoss_vs_R3ForcedGate.csv'));
save(fullfile(lcDir, 'Task3_RealPacketLoss_Summary.mat'), 'rowPL', 'phaseRows', 'recAudit', 'compRows', 'optsPL', 'paramMeta');
fprintf('\n[R4 Task3] Real packet_loss audit complete: dropped=%d/%d, MinSpacing=%.3fm, ViolV0=%d, ViolOrd=%d.\n', ...
    actualOutDropped, expectedOutDrops, rowPL.MinSpacing_m, rowPL.EnvCov_ViolV0, rowPL.EnvCov_ViolOrd);
end

% =========================================================================
% Round 5 Suites:
%   Task 1: Built-in hard_braking (TPF & TPLF, 6-start) + TPF real packet_loss
%           recovery under decoupled enableSafetyFilter V0 position validation
%   Task 2: Single-step dual-channel (Running vs Terminal) diagnostic on
%           R4 N20_TPF_SlowDrift_h08_CTHLoss_Dynamic step 32 Veh 3 snapshot
%   Task 3: Gate-triggered ramped CTH (fallbackCTHRampTime=0.8s) Fixed/Dynamic
%           paired study on 20-veh TPF SlowDrift_Combined + Veh 10 transition audit
% =========================================================================
function run_r5_task1_safety_and_packet_loss(rootOut, projectRoot, param20File, paramMeta)
[baseV25, ~] = build_r3_common_configs();
distDir = fullfile(rootOut, 'disturb_aligned');
lcDir   = fullfile(rootOut, 'cth_lifecycle');
scenNoAttack = struct('attack_type', "none");

% 1A) 20-veh TPF & TPLF built-in hard_braking + occlusion + disturbance (6-start, earlyStop=false)
disturbVec = zeros(181, 1);
disturbVec(60:80) = 0.05;
optsOcc = baseV25;
optsOcc.leaderProfileOverride = "hard_braking";
optsOcc.occlusionSchedule = [ ...
    struct('receiver', 8, 'sender', 7, 't_start', 3.5, 't_end', 4.5); ...
    struct('receiver', 16, 'sender', 15, 't_start', 8.0, 't_end', 9.0)];
optsOcc.plantDisturbAccel = disturbVec;
optsOcc.egoDisturbAccelMax = 0.06;
optsOcc.validateDisturbanceEnvelope = true;
optsOcc.projectionMaxStarts = 6;
optsOcc.projectionLayer1EarlyStop = false;

rows = [];
topos = ["TPF", "TPLF"];
for k = 1:2
    topo = topos(k);
    legacyDiag = struct('enable_terminal_specific_admission', true, ...
        'terminal_admission_mode', "direct_evidence", 'allow_non20', true);
    if topo == "TPF"
        legacyDiag.tpf_reference_mode = "zheng";
    end
    tag = sprintf('N20_%s_Occlusion_Brake_Disturb_R5', char(topo));
    fprintf('\n[R5 Task1 %s] Running %s (6-start, earlyStop=0, built-in hard_braking)...\n', char(topo), tag);
    t0 = tic;
    matPath = dispatch_sim(topo, scenNoAttack, distDir, tag, param20File, legacyDiag, optsOcc);
    row = SummarizeCLGAExperimentMetrics(matPath, tag, toc(t0));
    row.ScenarioGroup = "HardBrake_Occlusion_Disturb";
    row.Layer1EarlyStop = false;
    assert(row.EnvCov_ViolV0 == 0 && row.EnvCov_ViolOrd == 0, ...
        'R5 Task1 coverage violation on %s: V0=%d, Ord=%d', tag, row.EnvCov_ViolV0, row.EnvCov_ViolOrd);
    rows = append_row(rows, row);
end

% 1B) 20-veh TPF real receiver-side packet_loss [4.0, 7.6)s lifecycle (6-start, earlyStop=false)
tpfEdges = [2, 1];
for vv = 3:20
    tpfEdges = [tpfEdges; vv, vv - 1; vv, vv - 2]; %#ok<AGROW>
end
nE = size(tpfEdges, 1);
pTemplate = struct('start_time', 4.0, 'end_time', 7.6, 'data_scale', 1.0, ...
    'physics_scale', 1.0, 'attack_type', "packet_loss");
scenPL = struct( ...
    'attack_type', "packet_loss", ...
    'attack_edges', tpfEdges, ...
    'attack_starts', repmat(4.0, nE, 1), ...
    'attack_ends', repmat(7.6, nE, 1), ...
    'attack_type_by_edge', repmat("packet_loss", nE, 1), ...
    'attack_pulses', repmat(pTemplate, nE, 1), ...
    'half_open_attack_intervals', true);

optsPL = baseV25;
optsPL.fallbackTimeHeadway = 0.8;
optsPL.fallbackNominalSpeed = 20.0;
optsPL.fallbackCTHActivationMode = "always";
optsPL.fallbackCTHRampTime = 0.0;
optsPL.lossUseCTHSpacing = false;
optsPL.enableUpdate = true;
optsPL.initialAuthorization = 0.5;
optsPL.resetWindowOnModeChange = true;
optsPL.leaderProfileOverride = "lifecycle_brake";
optsPL.forceCloseCommGate = false;
optsPL.forceCloseCommGateIntervals = zeros(0, 2);
optsPL.projectionMaxStarts = 6;
optsPL.projectionLayer1EarlyStop = false;

legacyDiagTPF = struct('enable_terminal_specific_admission', true, ...
    'terminal_admission_mode', "direct_evidence", 'allow_non20', true, 'tpf_reference_mode', "zheng");
tagPL = 'N20_TPF_CTH08_Lifecycle_RealPacketLoss_R5';
fprintf('\n[R5 Task1 PL] Running %s (6-start, real packet_loss [4.0,7.6)s on %d TPF edges)...\n', tagPL, nE);
t0 = tic;
matPL = dispatch_sim("TPF", scenPL, lcDir, tagPL, param20File, legacyDiagTPF, optsPL);
rowPL = SummarizeCLGAExperimentMetrics(matPL, tagPL, toc(t0));
rowPL.ScenarioGroup = "Lifecycle_RealPacketLoss";
rowPL.Layer1EarlyStop = false;
assert(rowPL.EnvCov_ViolV0 == 0 && rowPL.EnvCov_ViolOrd == 0, ...
    'R5 Task1 packet_loss coverage violation: V0=%d, Ord=%d', rowPL.EnvCov_ViolV0, rowPL.EnvCov_ViolOrd);
rows = append_row(rows, rowPL);

% Verify packet_loss outage delivery=0 & dropped=1332
SPL = load(matPL);
tVec = (0:(SPL.Num_step - 1))' * SPL.Ts;
outSteps = find(tVec >= 4.0 & tVec < 7.6);
rxOut = zeros(numel(outSteps), nE);
for ee = 1:nE
    rxOut(:, ee) = SPL.packet_received_history(outSteps, tpfEdges(ee, 1), tpfEdges(ee, 2));
end
assert(sum(rxOut > 0, 'all') == 0 && sum(rxOut == 0, 'all') == numel(outSteps) * nE, ...
    'R5 Task1 real packet_loss outage delivery mismatch.');

writetable(struct2table(rows), fullfile(distDir, 'Task1_SafetyAndPacketLoss_R5_Summary.csv'));
save(fullfile(distDir, 'Task1_SafetyAndPacketLoss_R5_Summary.mat'), 'rows', 'optsOcc', 'optsPL', 'paramMeta');
fprintf('\n[R5 Task1] All 3 cases completed with 0 V0 & 0 Ord safety-envelope violations.\n');
end

function run_r5_task2_dual_channel_step32_veh3(rootOut, projectRoot)
diagDir = fullfile(rootOut, 'dual_channel_diag');
srcMat = fullfile(projectRoot, 'results_clga_v25', 'round4_20261130', 'slowdrift_cth08', ...
    'N20_TPF_SlowDrift_h08_CTHLoss_Dynamic.mat');
assert(isfile(srcMat), 'Missing read-only Round 4 MAT: %s', srcMat);
S = load(srcMat);

% Locate Veh 3 window starting at step 32 (W4) and its preceding window (W3)
wList3 = S.clga_results.window_records{3};
starts3 = cellfun(@(w) w.snapshot.startStep, wList3);
idx32 = find(starts3 == 32, 1, 'first');
assert(~isempty(idx32) && idx32 >= 2, 'Could not find step-32 window and predecessor window for Veh 3.');
wPrev = wList3{idx32 - 1};
wCur  = wList3{idx32};
snap  = wCur.snapshot;
ex    = wCur.exogTape(1);
assert(ex.step == 32 && snap.receiver == 3, 'Snapshot/exogTape mismatch for Veh 3 step 32.');

% Align c_old (from previous window) and c_new (from step-32 window) strictly by edgeKey
ekCur  = snap.edgeKeys;
ekPrev = wPrev.snapshot.edgeKeys;
nIn = size(ekCur, 1);
c_old = zeros(1, nIn);
c_new = reshape(double(wCur.cBefore), 1, nIn);
c_prevAfter = zeros(1, nIn);
for m = 1:nIn
    idxP = find(ekPrev(:, 1) == ekCur(m, 1) & ekPrev(:, 2) == ekCur(m, 2), 1, 'first');
    assert(~isempty(idxP), 'Edge (%d,%d) missing from previous window.', ekCur(m, 1), ekCur(m, 2));
    c_old(m)       = double(wPrev.cBefore(idxP));
    c_prevAfter(m) = double(wPrev.cAfter(idxP));
end
assert(max(abs(c_new - c_prevAfter)) < 1e-12, 'c_new must match previous window cAfter.');

% Regenerate exact frozen 1D radar observations & safety lead obs from snap.X0
obsRecords    = r5_regen_edge_obs(ex.obsMeta, snap.X0);
leadSafetyObs = r5_regen_lead_safety_obs(ex.leadSafetyMeta, snap.X0);

vehicleCtxBase = struct( ...
    'receiver', snap.receiver, ...
    'step', ex.step, ...
    'time', ex.time, ...
    'Np', snap.Np, ...
    'Ts', snap.Ts, ...
    'X0', snap.X0, ...
    'Vehicle_Type', snap.Vehicle_Type, ...
    'Xa', snap.Xa, ...
    'Q', snap.Q, ...
    'R', snap.R, ...
    'F', snap.F, ...
    'G', snap.G);
if isfield(ex, 'Xdes') && ~isempty(ex.Xdes), vehicleCtxBase.Xdes = ex.Xdes; end
if isfield(ex, 'xdesSource') && ~isempty(ex.xdesSource), vehicleCtxBase.xdesSource = ex.xdesSource; end

caseDefs = { ...
    "Baseline",     c_old, c_old; ...
    "RunningOnly",  c_new, c_old; ...
    "TerminalOnly", c_old, c_new; ...
    "DualChannel",  c_new, c_new};

detailRows = [];
summaryRows = [];
for hVal = [0.0, 0.8]
    optsH = S.clga_options;
    optsH.fallbackTimeHeadway = hVal;
    optsH.fallbackNominalSpeed = 20.0;
    optsH.fallbackCTHActivationMode = "always";
    optsH.fallbackCTHRampTime = 0.0;
    optsH.projectionMaxStarts = 6;
    optsH.projectionLayer1EarlyStop = false;

    uCmdArr = zeros(1, 4);
    uAppArr = zeros(1, 4);
    projBranchArr = strings(1, 4);
    safeModeArr   = strings(1, 4);
    actSetArr     = strings(1, 4);

    for cc = 1:4
        cName = caseDefs{cc, 1};
        cRun  = caseDefs{cc, 2};
        cTer  = caseDefs{cc, 3};

        vCtx = vehicleCtxBase;
        vCtx.h_fb_prev = hVal;
        vCtx.diagnosticChannelAuthOverride = struct('edgeKeys', ekCur, 'c_run', cRun, 'c_ter', cTer);

        st = StepCLGAVehicle(vCtx, ex.rxRecords, obsRecords, ex.trustedRefs, ...
            cRun, snap.trustState, snap.u0_warm, snap.lb, snap.ub, ...
            leadSafetyObs, snap.uApplied_prev, optsH);

        actLb = find((st.Ustar - snap.lb) <= optsH.kktActiveTol);
        actUb = find((snap.ub - st.Ustar) <= optsH.kktActiveTol);
        uCmdArr(cc) = st.uCmd;
        uAppArr(cc) = st.uApplied;
        projBranchArr(cc) = string(st.proj.branchSignature);
        safeModeArr(cc)   = string(st.safety.mode);
        actSetArr(cc)     = "LB:" + mat2str(actLb') + "|UB:" + mat2str(actUb');

        if cc == 1
            baseUCmd = st.uCmd;
            baseUApp = st.uApplied;
        end
        r = struct( ...
            'h_fb_s', hVal, ...
            'Case', cName, ...
            'EdgeKeys', string(mat2str(ekCur)), ...
            'c_run_e1', cRun(1), 'c_run_e2', cRun(2), ...
            'c_ter_e1', cTer(1), 'c_ter_e2', cTer(2), ...
            'wRun_e1', st.ref.wRun(1), 'wRun_e2', st.ref.wRun(2), ...
            'wTer_e1', st.ref.wTer(1), 'wTer_e2', st.ref.wTer(2), ...
            'wFb_e1', (1 - st.ref.wRun(1)) * st.ref.rhoSens(1), ...
            'uCmd_Nm', st.uCmd, ...
            'uApplied_Nm', st.uApplied, ...
            'Delta_uCmd_vs_Base_Nm', st.uCmd - baseUCmd, ...
            'Delta_uApplied_vs_Base_Nm', st.uApplied - baseUApp, ...
            'yBar_T_p_m', st.ref.yBar_T(1), 'yBar_T_v_mps', st.ref.yBar_T(2), ...
            'yStar_T_p_m', st.proj.yStar_T(1), 'yStar_T_v_mps', st.proj.yStar_T(2), ...
            'ProjActive', logical(st.proj.projectionActive), ...
            'ProjBranch', string(st.proj.branchSignature), ...
            'SafetyStatus', string(st.safety.safetyStatus), ...
            'SafetyMode', string(st.safety.mode), ...
            'SafetyIntervened', logical(st.safety.intervened), ...
            'ActiveBoxConstraints', actSetArr(cc), ...
            'MainSolveOk', logical(st.solveOk), ...
            'FallbackUsed', logical(st.solverRec.fallback_used), ...
            'MoveSource', string(st.moveSource), ...
            'RunningCost', st.Cost);
        detailRows = append_row(detailRows, r);

        if abs(hVal - 0.8) < 1e-12 && cc == 4
            archMatchCmd = abs(st.uCmd - S.clga_results.uCmd_hist(32, 3));
            archMatchApp = abs(st.uApplied - S.U(32, 3));
            assert(archMatchCmd < 1e-6 && archMatchApp < 1e-6, ...
                'h=0.8 DualChannel failed to reproduce R4 step-32 Veh-3 archive (cmdDiff=%.3e, appDiff=%.3e).', ...
                archMatchCmd, archMatchApp);
        end
    end

    dRun  = uCmdArr(2) - uCmdArr(1);
    dTer  = uCmdArr(3) - uCmdArr(1);
    dDual = uCmdArr(4) - uCmdArr(1);
    nonAdd = dDual - (dRun + dTer);
    sr = struct( ...
        'h_fb_s', hVal, ...
        'Base_uCmd_Nm', uCmdArr(1), ...
        'Delta_RunningOnly_Nm', dRun, ...
        'Delta_TerminalOnly_Nm', dTer, ...
        'Delta_DualChannel_Nm', dDual, ...
        'Sum_RunPlusTer_Nm', dRun + dTer, ...
        'NonAdditivity_Nm', nonAdd, ...
        'RunShareOfDual_Pct', 100 * dRun / dDual, ...
        'TerShareOfDual_Pct', 100 * dTer / dDual, ...
        'AnyProjBranchSwitch', numel(unique(projBranchArr)) > 1, ...
        'AnySafetyModeSwitch', numel(unique(safeModeArr)) > 1, ...
        'AnyActiveBoxSwitch',  numel(unique(actSetArr)) > 1);
    summaryRows = append_row(summaryRows, sr);
    fprintf(['[R5 Task2 h=%.1fs] Base=%.4f | dRun=%+.4f (%.1f%%) | dTer=%+.4f (%.1f%%) | ' ...
             'dDual=%+.4f | nonAdd=%+.4e N*m\n'], ...
        hVal, sr.Base_uCmd_Nm, dRun, sr.RunShareOfDual_Pct, dTer, sr.TerShareOfDual_Pct, dDual, nonAdd);
end

writetable(struct2table(detailRows),  fullfile(diagDir, 'Task2_DualChannel_Step32_Veh3_Detail.csv'));
writetable(struct2table(summaryRows), fullfile(diagDir, 'Task2_DualChannel_Step32_Veh3_Summary.csv'));
save(fullfile(diagDir, 'Task2_DualChannel_Step32_Veh3.mat'), ...
    'detailRows', 'summaryRows', 'c_old', 'c_new', 'ekCur', 'srcMat');
end

function run_r5_task3_ramped_degraded_gate(rootOut, projectRoot, param20File, paramMeta)
[baseV25, scenSlowComb] = build_r3_common_configs();
baseV25.projectionMaxStarts = 6;
baseV25.projectionLayer1EarlyStop = false;
sdDir = fullfile(rootOut, 'slowdrift_cth08');
legacyDiag = struct('enable_terminal_specific_admission', true, ...
    'terminal_admission_mode', "direct_evidence", 'allow_non20', true, ...
    'tpf_reference_mode', "zheng");

% Candidate: degraded_gate + fallbackCTHRampTime = 0.8 s (max +-0.1 s/step at Ts=0.1 s), Fix20 learning loss
optsRampF = baseV25;
optsRampF.fallbackTimeHeadway = 0.8;
optsRampF.fallbackNominalSpeed = 20.0;
optsRampF.fallbackCTHActivationMode = "degraded_gate";
optsRampF.fallbackCTHRampTime = 0.8;
optsRampF.lossUseCTHSpacing = false;
optsRampF.initialAuthorization = 0.5;
optsRampF.enableUpdate = false;

optsRampD = optsRampF;
optsRampD.enableUpdate = true;

tagRF = 'N20_TPF_SlowDrift_h08_DegradedGate_Ramp08_Fixed';
tagRD = 'N20_TPF_SlowDrift_h08_DegradedGate_Ramp08_Dynamic';
fprintf('\n[R5 Task3] Running %s & %s (degraded_gate, rampTime=0.8s, 6-start)...\n', tagRF, tagRD);
t0 = tic;
matRF = dispatch_sim("TPF", scenSlowComb, sdDir, tagRF, param20File, legacyDiag, optsRampF);
wallRF = toc(t0);
t0 = tic;
matRD = dispatch_sim("TPF", scenSlowComb, sdDir, tagRD, param20File, legacyDiag, optsRampD);
wallRD = toc(t0);

% 1) Verify online-vs-replay headway, loss, KKT gradient & multi-eps FD on Veh 10 ramping windows
SRD = load(matRD);
wList10 = SRD.clga_results.window_records{10};
starts10 = cellfun(@(w) w.snapshot.startStep, wList10);
rampWinStarts = [46, 61, 121, 131]; % ramp-up 1, ramp-down 1, ramp-up 2, ramp-down 2
epsGrid = [1e-3, 1e-4];
repRows = [];
for ss = rampWinStarts
    wIdx = find(starts10 == ss, 1, 'first');
    assert(~isempty(wIdx), 'Expected Veh 10 window opening at step %d.', ss);
    wRec = wList10{wIdx};
    sEnd = ss + wRec.windowLengthActual - 1;
    rep = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, SRD.clga_options, ...
        struct('computeFD', true, 'fdEpsList', epsGrid));
    hEffOnl = SRD.clga_results.h_fb_eff_hist(ss:sEnd, 10)';
    hTgtOnl = SRD.clga_results.h_fb_target_hist(ss:sEnd, 10)';
    hEffDiff = max(abs(rep.nominalBranch.h_fb_eff_hist - hEffOnl));
    hTgtDiff = max(abs(rep.nominalBranch.h_fb_target_hist - hTgtOnl));
    lossDiff = abs(rep.conditionalLoss - wRec.conditionalLoss);
    assert(hEffDiff < 1e-14 && hTgtDiff < 1e-14 && lossDiff < 1e-11, ...
        'Ramp replay mismatch at Veh 10 startStep=%d (hEff=%.2e, hTgt=%.2e, loss=%.2e).', ss, hEffDiff, hTgtDiff, lossDiff);

    for m = 1:size(wRec.snapshot.edgeKeys, 1)
        ek = wRec.snapshot.edgeKeys(m, :);
        pe = rep.fdReport.perEdge(m);
        qDiff = abs(rep.q_KKT(m) - wRec.q_KKT(m));
        if wRec.edgeGradValid(m)
            assert(qDiff < 1e-11, 'Online vs replay q_KKT mismatch on (%d,%d) step %d.', ek(1), ek(2), ss);
        end
        for ee = 1:numel(epsGrid)
            rr = struct( ...
                'Vehicle', 10, 'WindowIdx', wIdx, 'StartStep', ss, 'EndStep', sEnd, ...
                'h_fb_prev', wRec.snapshot.h_fb_prev, ...
                'h_fb_eff_seq', string(mat2str(round(hEffOnl, 3))), ...
                'h_fb_target_seq', string(mat2str(round(hTgtOnl, 3))), ...
                'MaxHeadwayEffDiff', hEffDiff, 'MaxHeadwayTgtDiff', hTgtDiff, ...
                'LossMatchAbsDiff', lossDiff, ...
                'Edge', sprintf('(%d,%d)', ek(1), ek(2)), ...
                'GateOpenCount', wRec.gateOpenCount(m), ...
                'EdgeGradValid', logical(rep.edgeGradValid(m)), ...
                'OnlineVsReplay_qKKT_Diff', qDiff, ...
                'Eps', epsGrid(ee), 'q_KKT', rep.q_KKT(m), 'q_FD', pe.qFD(ee), ...
                'FD_AbsErr', pe.absErr(ee), 'FD_RelErr', pe.relErr(ee), ...
                'FD_Scheme', string(pe.scheme(ee)), 'BranchChanged', logical(pe.branchChanged(ee)));
            repRows = append_row(repRows, rr);
        end
    end
end
writetable(struct2table(repRows), fullfile(sdDir, 'Task3_Ramp08_Replay_And_FD_Audit.csv'));

% 2) Unified 5-way external metrics + safety coverage comparison
r3FixMat = fullfile(projectRoot, 'results_clga_v25', 'round3_20261130', 'slowdrift_cth08', 'N20_TPF_SlowDrift_h08_Fixed.mat');
r4HDFMat = fullfile(projectRoot, 'results_clga_v25', 'round4_20261130', 'slowdrift_cth08', 'N20_TPF_SlowDrift_h08_DegradedGate_Fixed.mat');
r4HDDMat = fullfile(projectRoot, 'results_clga_v25', 'round4_20261130', 'slowdrift_cth08', 'N20_TPF_SlowDrift_h08_DegradedGate_Dynamic.mat');

groups = { ...
    'R3_h08_Always_Fixed',              'round3_20261130', r3FixMat, NaN; ...
    'R4_h08_DegradedGate_Hard_Fixed',   'round4_20261130', r4HDFMat, NaN; ...
    'R4_h08_DegradedGate_Hard_Dynamic', 'round4_20261130', r4HDDMat, NaN; ...
    'R5_h08_DegradedGate_Ramp08_Fixed', 'round5_20261130', matRF,    wallRF; ...
    'R5_h08_DegradedGate_Ramp08_Dynamic','round5_20261130',matRD,    wallRD};

allM = [];
transRows = [];
intervals = { ...
    "Int1_RampUp_45_60",    45,  60; ...
    "Int2_RampDown_60_75",  60,  75; ...
    "Int3_RampUp_120_130", 120, 130; ...
    "Int4_RampDown_130_145",130, 145; ...
    "FullRun_Veh10_2_181",   2, 181};

stepProfileSteps = [44:75, 119:145];
stepProfileTbl = table(stepProfileSteps(:), (stepProfileSteps(:) - 1) * 0.1, ...
    'VariableNames', {'Step', 'Time_s'});

for g = 1:size(groups, 1)
    lbl = groups{g, 1}; srcArch = groups{g, 2}; mp = groups{g, 3}; wSec = groups{g, 4};
    m = compute_r4_unified_external_metrics(mp, lbl, srcArch, baseV25, scenSlowComb, wSec);
    rowFull = SummarizeCLGAExperimentMetrics(mp, lbl, wSec);
    Sg = load(mp);
    duAll = [Sg.U(2, :) - Sg.Torque(1, :); diff(Sg.U(2:end, :), 1, 1)]; % (Num_step-1) x 20, row r => step r+1
    duV10 = abs(duAll(:, 10));
    rampT = 0.0;
    if isfield(Sg.clga_options, 'fallbackCTHRampTime'), rampT = double(Sg.clga_options.fallbackCTHRampTime); end
    m.RampTime_s        = rampT;
    m.EnvCov_CheckedV0  = rowFull.EnvCov_CheckedV0;
    m.EnvCov_ViolV0     = rowFull.EnvCov_ViolV0;
    m.EnvCov_CheckedOrd = rowFull.EnvCov_CheckedOrd;
    m.EnvCov_ViolOrd    = rowFull.EnvCov_ViolOrd;
    m.SafetyIntCnt      = rowFull.SafetyIntCnt;
    m.MaxAbsDeltaU_All_Nm   = max(abs(duAll), [], 'all');
    m.Veh10_DeltaU_RMS_Nm   = sqrt(mean(duV10.^2));
    m.Veh10_MaxAbsDeltaU_Nm = max(duV10);
    m.DeltaLossFix20_vs_RampFixed_Pct = NaN;
    m.DeltaDU_vs_RampFixed_Pct        = NaN;
    allM = append_row(allM, m);

    % Extract Veh 10 transition intervals (mapping simulation step s -> duAll row s-1)
    if isfield(Sg.clga_results, 'h_fb_eff_hist')
        hEffV10 = Sg.clga_results.h_fb_eff_hist(:, 10);
        hTgtV10 = Sg.clga_results.h_fb_target_hist(:, 10);
    elseif isfield(Sg.clga_results, 'cth_active_hist')
        hEffV10 = double(Sg.clga_results.cth_active_hist(:, 10)) * 0.8;
        hTgtV10 = hEffV10;
    else
        hEffV10 = repmat(double(Sg.clga_options.fallbackTimeHeadway), Sg.Num_step, 1);
        hTgtV10 = hEffV10;
    end
    for iv = 1:size(intervals, 1)
        sA = intervals{iv, 2}; sB = intervals{iv, 3};
        subDU = duV10((sA - 1):(sB - 1));
        [pkVal, pkRel] = max(subDU);
        pkStep = sA + pkRel - 1;
        tr = struct( ...
            'Label', string(lbl), 'Interval', intervals{iv, 1}, ...
            'StartStep', sA, 'EndStep', sB, ...
            'Veh10_PeakAbsDeltaU_Nm', pkVal, ...
            'PeakStep', pkStep, 'PeakTime_s', (pkStep - 1) * Sg.Ts, ...
            'Veh10_RMSDeltaU_Nm', sqrt(mean(subDU.^2)), ...
            'hEff_Min', min(hEffV10(sA:sB)), 'hEff_Max', max(hEffV10(sA:sB)), ...
            'hTgt_Min', min(hTgtV10(sA:sB)), 'hTgt_Max', max(hTgtV10(sA:sB)));
        transRows = append_row(transRows, tr);
    end
    % Also append full-platoon (all 20 vehicles, steps 2..181) row
    [pkAll, linAll] = max(abs(duAll(:)));
    [pkRowA, pkVehA] = ind2sub(size(duAll), linAll);
    trAll = struct( ...
        'Label', string(lbl), 'Interval', "FullRun_All20Veh_2_181", ...
        'StartStep', 2, 'EndStep', 181, ...
        'Veh10_PeakAbsDeltaU_Nm', pkAll, ...
        'PeakStep', pkRowA + 1, 'PeakTime_s', pkRowA * Sg.Ts, ...
        'Veh10_RMSDeltaU_Nm', sqrt(mean(duAll(:).^2)), ...
        'hEff_Min', min(hEffV10(2:181)), 'hEff_Max', max(hEffV10(2:181)), ...
        'hTgt_Min', min(hTgtV10(2:181)), 'hTgt_Max', max(hTgtV10(2:181)));
    transRows = append_row(transRows, trAll);

    % Step-by-step Veh 10 profile columns
    shortCol = sprintf('G%d_%s', g, regexprep(lbl, '[^A-Za-z0-9]', '_'));
    if numel(shortCol) > 45, shortCol = shortCol(1:45); end
    stepProfileTbl.([shortCol '_AbsDU']) = duV10(stepProfileSteps - 1);
    if g == 5
        stepProfileTbl.Ramp08Dyn_Gate109 = Sg.clga_results.gate_hist(stepProfileSteps, 10, 9);
        stepProfileTbl.Ramp08Dyn_hTgt    = hTgtV10(stepProfileSteps);
        stepProfileTbl.Ramp08Dyn_hEff    = hEffV10(stepProfileSteps);
    end
end

refAlwaysFix = allM(1);
refRampFix   = allM(4);
for i = 1:numel(allM)
    allM(i).DeltaLossFix20_vs_h08Fixed_Pct  = 100 * (allM(i).Ext_MeanTaskLoss_Fix20 - refAlwaysFix.Ext_MeanTaskLoss_Fix20) / refAlwaysFix.Ext_MeanTaskLoss_Fix20;
    allM(i).DeltaDU_vs_h08Fixed_Pct         = 100 * (allM(i).Ext_DeltaU_RMS - refAlwaysFix.Ext_DeltaU_RMS) / refAlwaysFix.Ext_DeltaU_RMS;
    allM(i).DeltaLossFix20_vs_RampFixed_Pct = 100 * (allM(i).Ext_MeanTaskLoss_Fix20 - refRampFix.Ext_MeanTaskLoss_Fix20) / refRampFix.Ext_MeanTaskLoss_Fix20;
    allM(i).DeltaDU_vs_RampFixed_Pct        = 100 * (allM(i).Ext_DeltaU_RMS - refRampFix.Ext_DeltaU_RMS) / refRampFix.Ext_DeltaU_RMS;
end

writetable(struct2table(allM),      fullfile(sdDir, 'Task3_Ramp08_Unified_Comparison.csv'));
writetable(struct2table(transRows), fullfile(sdDir, 'Task3_Veh10_Transition_DeltaU_Audit.csv'));
writetable(stepProfileTbl,          fullfile(sdDir, 'Task3_Veh10_StepByStep_Profile.csv'));
save(fullfile(sdDir, 'Task3_Ramp08_Summary.mat'), 'allM', 'transRows', 'repRows', 'optsRampF', 'optsRampD', 'paramMeta');
fprintf('\n[R5 Task3] Ramp08 Fixed/Dynamic & Veh-10 transition audits written to %s\n', sdDir);
end

function obsRecords = r5_regen_edge_obs(obsMeta, X_ego)
nIn = numel(obsMeta);
obsRecords = repmat(struct( ...
    'edgeKey', [NaN, NaN], 'obsAvailable', false, ...
    'pos_obs', NaN, 'vel_obs', NaN, ...
    'delta_p_radar', NaN, 'delta_v_radar', NaN, ...
    'timestamp', NaN, 'source', "none", ...
    'uncertainty', [0, 0], 'rhoSens', 1.0), 1, nIn);
for m = 1:nIn
    om = obsMeta(m);
    obsRecords(m).edgeKey = om.edgeKey;
    obsRecords(m).obsAvailable = logical(om.obsAvailable);
    obsRecords(m).timestamp = om.timestamp;
    obsRecords(m).source = om.source;
    obsRecords(m).uncertainty = om.uncertainty;
    if isfield(om, 'rhoSens') && ~isempty(om.rhoSens), obsRecords(m).rhoSens = om.rhoSens; end
    if obsRecords(m).obsAvailable
        dp = om.p_true - X_ego(1) + om.w_p;
        dv = om.v_true - X_ego(2) + om.w_v;
        obsRecords(m).delta_p_radar = dp;
        obsRecords(m).delta_v_radar = dv;
        obsRecords(m).pos_obs = X_ego(1) + dp;
        obsRecords(m).vel_obs = X_ego(2) + dv;
    end
end
end

function leadObs = r5_regen_lead_safety_obs(meta, X_ego)
leadType = "vehicle";
if isstruct(meta) && isfield(meta, 'leadType') && strlength(string(meta.leadType)) > 0
    leadType = string(meta.leadType);
end
if ~isstruct(meta) || ~isfield(meta, 'available') || ~logical(meta.available)
    leadObs = struct('available', false, 'pos_obs', NaN, 'vel_obs', NaN, ...
        'delta_p_radar', NaN, 'delta_v_radar', NaN, 'errorBound', [0, 0], 'leadType', leadType);
    return
end
dp = meta.p_true - X_ego(1) + meta.w_p;
dv = meta.v_true - X_ego(2) + meta.w_v;
leadObs = struct('available', true, 'pos_obs', X_ego(1) + dp, 'vel_obs', X_ego(2) + dv, ...
    'delta_p_radar', dp, 'delta_v_radar', dv, 'errorBound', meta.errorBound, 'leadType', leadType);
end

% =========================================================================
% Round 6: Original-Formula Consistency Fixes & Phased Acceptance (Steps 0-5)
% =========================================================================
function [origCfg, scenSlowComb, scenNoAttack] = build_r6_original_formula_config()
origCfg = struct( ...
    'enabled', true, ...
    'enableUpdate', false, ...
    'authorizationMode', "dual_channel", ...
    'initialAuthorization', 0.5, ...
    'chiCap', 1.0, ...
    'fallbackTimeHeadway', 0.0, ...
    'fallbackNominalSpeed', 20.0, ...
    'fallbackCTHActivationMode', "always", ...
    'fallbackCTHRampTime', 0.0, ...
    'lossUseCTHSpacing', false, ...
    'disableTerminalGrad', false, ...
    'projectionMaxStarts', 6, ...
    'projectionLayer1EarlyStop', false, ...
    'terminalDiffMode', "strict_forward_consistent", ...
    'enableSafetyFilter', true, ...
    'dMin', 5.0, ...
    'safetyHorizon', 5, ...
    'leadWorstBrake', -6.0, ...
    'v0WorstBrake', -6.0, ...
    'v0MinVelocity', 0.0, ...
    'validateDisturbanceEnvelope', true, ...
    'windowLength', 10, ...
    'minValidSamples', 5, ...
    'learningRate', 5.0, ...
    'tauQ', 1e-3, ...
    'deltaMax', 0.15, ...
    'rhoSens', 1.0, ...
    'radarSeed', 202601, ...
    'radarNoiseMode', "unbounded_gaussian", ...
    'radarNoiseStd', [0.0, 0.0], ...
    'radarNoiseClip', [Inf, Inf], ...
    'radarErrorBound', [0.0, 0.0], ...
    'enableHysteresisGate', false, ...
    'gateOffTrustThreshold', 0.15, ...
    'gateOnTrustThreshold', 0.35, ...
    'resetWindowOnModeChange', true, ...
    'enableAbnormalTrackingEvent', true, ...
    'abnormalSpacingThreshold', 5.0, ...
    'abnormalRelVelThreshold', 3.0, ...
    'abnormalSpacingRecoverThreshold', 4.0, ...
    'abnormalRelVelRecoverThreshold', 2.4);

[~, scenSlowComb] = build_r3_common_configs();
scenNoAttack = struct('attack_type', "none");
end

function run_r6_step0_lock_baseline_and_config(rootOut, projectRoot, param15File, param20File, paramMeta)
outDir = fullfile(rootOut, 'step0_manifest');
[origCfg, scenSlowComb, scenNoAttack] = build_r6_original_formula_config();
effOptsFixed = CLGADefaultOptions(origCfg, TrustParameters(), "TPF", 20);
dynIn = origCfg; dynIn.enableUpdate = true;
effOptsDyn   = CLGADefaultOptions(dynIn, TrustParameters(), "TPF", 20);

% Verify Fixed vs Dynamic toggle ONLY enableUpdate
fnAll = fieldnames(effOptsFixed);
diffFields = strings(0, 1);
for k = 1:numel(fnAll)
    fn = fnAll{k};
    if fn == "provenance", continue; end
    if ~isequaln(effOptsFixed.(fn), effOptsDyn.(fn))
        diffFields(end+1, 1) = string(fn); %#ok<AGROW>
    end
end
assert(isequal(diffFields, "enableUpdate"), ...
    'Step 0 violation: Fixed vs Dynamic must differ ONLY in enableUpdate.');

vMat = ver('matlab');
vOpt = ver('optim');
P15 = load(param15File);
P20 = load(param20File);

dVal20 = 20.0;
if isfield(P20, 'd'), dVal20 = P20.d; end

cfgRows = [ ...
    struct('Category', "Environment", 'Key', "MATLAB_Version", 'Value', sprintf('%s %s', vMat.Version, vMat.Release)); ...
    struct('Category', "Environment", 'Key', "Optimization_Toolbox", 'Value', sprintf('%s %s', vOpt.Version, vOpt.Release)); ...
    struct('Category', "Parameters",  'Key', "Param15_File", 'Value', string(param15File)); ...
    struct('Category', "Parameters",  'Key', "Param20_File", 'Value', string(param20File)); ...
    struct('Category', "Horizon_Grid",'Key', "Ts_Np_NumStep", 'Value', sprintf('Ts=%.2f s, Np=%d, Num_step=%d (d=%.1f m)', P20.Tim_step, 20, P20.Num_step, dVal20)); ...
    struct('Category', "Seeds",       'Key', "ParamSeed_RadarSeed", 'Value', sprintf('param.seed=%d, radarSeed=%d', P20.seed, effOptsFixed.radarSeed)); ...
    struct('Category', "OriginalFormula", 'Key', "fallbackTimeHeadway", 'Value', sprintf('%.2f', effOptsFixed.fallbackTimeHeadway)); ...
    struct('Category', "OriginalFormula", 'Key', "authorizationMode", 'Value', effOptsFixed.authorizationMode); ...
    struct('Category', "OriginalFormula", 'Key', "lossUseCTHSpacing", 'Value', string(effOptsFixed.lossUseCTHSpacing)); ...
    struct('Category', "OriginalFormula", 'Key', "disableTerminalGrad", 'Value', string(effOptsFixed.disableTerminalGrad)); ...
    struct('Category', "Projection",  'Key', "projectionMaxStarts_earlyStop_diffMode", 'Value', ...
        sprintf('maxStarts=%d, earlyStop=%d, terminalDiffMode=%s', effOptsFixed.projectionMaxStarts, effOptsFixed.projectionLayer1EarlyStop, effOptsFixed.terminalDiffMode)); ...
    struct('Category', "Safety",      'Key', "enableSafetyFilter_dMin_Ns", 'Value', ...
        sprintf('enabled=%d, dMin=%.1f m, Ns=%d, leadWorstBrake=%.1f, v0WorstBrake=%.1f', effOptsFixed.enableSafetyFilter, effOptsFixed.dMin, effOptsFixed.safetyHorizon, effOptsFixed.leadWorstBrake, effOptsFixed.v0WorstBrake)); ...
    struct('Category', "Learning",    'Key', "Win_MinValid_LR_TauQ_DeltaMax_ChiCap", 'Value', ...
        sprintf('W=%d, minValid=%d, lr=%.2f, tauQ=%.1e, deltaMax=%.2f, chiCap=%.1f, c0=%.2f', effOptsFixed.windowLength, effOptsFixed.minValidSamples, effOptsFixed.learningRate, effOptsFixed.tauQ, effOptsFixed.deltaMax, effOptsFixed.chiCap, effOptsFixed.initialAuthorization)); ...
    struct('Category', "FixedVsDynamic", 'Key', "DifferingFields", 'Value', strjoin(diffFields, ",")); ...
    struct('Category', "HysteresisGate", 'Key', "enableHysteresisGate_Off_On", 'Value', ...
        sprintf('enabled=%d, off=%.2f, on=%.2f', effOptsFixed.enableHysteresisGate, effOptsFixed.gateOffTrustThreshold, effOptsFixed.gateOnTrustThreshold)); ...
    struct('Category', "AbnormalTrackingEvent", 'Key', "enable_Enter_Recover", 'Value', ...
        sprintf('enabled=%d, enter=[%.2f m, %.2f m/s], recover=[%.2f m, %.2f m/s]', effOptsFixed.enableAbnormalTrackingEvent, effOptsFixed.abnormalSpacingThreshold, effOptsFixed.abnormalRelVelThreshold, effOptsFixed.abnormalSpacingRecoverThreshold, effOptsFixed.abnormalRelVelRecoverThreshold))];
writetable(struct2table(cfgRows), fullfile(outDir, 'Step0_Effective_Config.csv'));

baseSpecs = { ...
    "R5_TPLF_HardBrake_DisturbReplay", fullfile(projectRoot, 'results_clga_v25', 'round5_20261130', 'disturb_aligned', 'N20_TPLF_Occlusion_Brake_Disturb_R5.mat'), 20; ...
    "R5_TPF_Legacy_11Field",           fullfile(projectRoot, 'results_clga_v25', 'round5_20261130', 'legacy_regression', 'TPF_Legacy_NoAttack_R2.mat'), 15; ...
    "R5_TPLF_Legacy_11Field",          fullfile(projectRoot, 'results_clga_v25', 'round5_20261130', 'legacy_regression', 'TPLF_Legacy_NoAttack_R2.mat'), 15; ...
    "PreChange_TPF_Legacy_11Field",    fullfile(projectRoot, 'results_clga_v25', 'baseline_pre_change', 'TPF_Proposed_NoAttack.mat'), 15; ...
    "PreChange_TPLF_Legacy_11Field",   fullfile(projectRoot, 'results_clga_v25', 'baseline_pre_change', 'TPLF_Proposed_NoAttack.mat'), 15; ...
    "R2_TPF_Revoke_c0_h00",            fullfile(projectRoot, 'results_clga_v25', 'round2_20261129', 'revocation', 'N20_TPF_Revoke_c0_h00.mat'), 20; ...
    "R2_TPLF_Revoke_c0_h00",           fullfile(projectRoot, 'results_clga_v25', 'round2_20261129', 'revocation', 'N20_TPLF_Revoke_c0_h00.mat'), 20};

baseRows = [];
for b = 1:size(baseSpecs, 1)
    role = baseSpecs{b, 1};
    mp   = baseSpecs{b, 2};
    expN = baseSpecs{b, 3};
    assert(isfile(mp), 'Step 0 missing read-only baseline MAT: %s', mp);
    Sb = load(mp);
    Pref = P20; if expN == 15, Pref = P15; end
    pSeed = NaN;
    if isfield(Sb, 'vehicle_parameters') && isfield(Sb.vehicle_parameters, 'seed')
        pSeed = Sb.vehicle_parameters.seed;
    end
    rSeed = NaN; hFb = NaN;
    if isfield(Sb, 'clga_options')
        if isfield(Sb.clga_options, 'radarSeed'), rSeed = Sb.clga_options.radarSeed; end
        if isfield(Sb.clga_options, 'fallbackTimeHeadway'), hFb = Sb.clga_options.fallbackTimeHeadway; end
    end
    massParity = isfield(Sb, 'vehicle_parameters') && max(abs(Sb.vehicle_parameters.Mass(:) - Pref.Mass(:))) <= 1e-12;
    assert(Sb.Num_veh == expN && abs(Sb.Ts - Pref.Tim_step) <= 1e-12 && massParity, ...
        'Step 0 baseline parameter mismatch on %s', mp);
    br = struct( ...
        'BaselineRole', role, ...
        'Topology', string(Sb.topology), ...
        'Num_veh', Sb.Num_veh, ...
        'Num_step', Sb.Num_step, ...
        'Ts', Sb.Ts, ...
        'ParamSeed', pSeed, ...
        'RadarSeed', rSeed, ...
        'FallbackHeadway_s', hFb, ...
        'ParamMassExactMatch', massParity, ...
        'MatFile', string(mp));
    baseRows = append_row(baseRows, br);
end
writetable(struct2table(baseRows), fullfile(outDir, 'Step0_ReadOnly_Baselines.csv'));
save(fullfile(outDir, 'Step0_Manifest.mat'), 'origCfg', 'effOptsFixed', 'effOptsDyn', ...
    'diffFields', 'cfgRows', 'baseRows', 'scenSlowComb', 'scenNoAttack', 'paramMeta', 'vMat', 'vOpt');
fprintf('\n[R6 Step0] Locked effective config & verified 7 read-only baseline MATs in %s\n', outDir);
end

function run_r6_step1_radar_error_bound(rootOut, param20File, paramMeta)
outDir = fullfile(rootOut, 'step1_radar_bound');
[origCfg, ~, scenNoAttack] = build_r6_original_formula_config();

% 1A: Reproduce known counterexample (pos noise std = 0.2 m, pos error bound = 0 m) -> intercepted pre-loop
ceRows = [];
for topo = ["TPF", "TPLF"]
    ld = struct('allow_non20', true);
    if topo == "TPF", ld.tpf_reference_mode = "zheng"; end
    optsBad = origCfg;
    optsBad.radarNoiseMode = "unbounded_gaussian";
    optsBad.radarNoiseStd  = [0.2, 0.0];
    optsBad.radarErrorBound = [0.0, 0.0];
    optsBad.enableSafetyFilter = true;
    intercepted = false; errId = ""; errMsg = "";
    vehHit = NaN; stepHit = NaN; tHit = NaN; compHit = ""; actVal = NaN; declBnd = NaN;
    try
        dispatch_sim(topo, scenNoAttack, outDir, sprintf('N20_%s_Counterexample_UnboundedRadar', char(topo)), param20File, ld, optsBad);
    catch ME
        intercepted = strcmp(ME.identifier, 'CLGA:RadarNoiseExceedsSafetyBound');
        errId = string(ME.identifier);
        errMsg = string(ME.message);
        tok = regexp(ME.message, 'veh=(\d+), step=(\d+) \(t=([0-9.]+)s\), component=([a-z]+), actual=([-0-9.]+).*declaredBound=([0-9.]+)', 'tokens', 'once');
        if ~isempty(tok)
            vehHit  = str2double(tok{1});
            stepHit = str2double(tok{2});
            tHit    = str2double(tok{3});
            compHit = string(tok{4});
            actVal  = str2double(tok{5});
            declBnd = str2double(tok{6});
        end
    end
    assert(intercepted, 'Step 1 counterexample was NOT intercepted for %s!', char(topo));
    ceRows = append_row(ceRows, struct( ...
        'Topology', topo, 'RadarSeed', optsBad.radarSeed, ...
        'NoiseMode', optsBad.radarNoiseMode, ...
        'NoiseStd_Pos_m', optsBad.radarNoiseStd(1), 'DeclaredBound_Pos_m', optsBad.radarErrorBound(1), ...
        'InterceptedPreLoop', intercepted, 'ErrorID', errId, ...
        'FirstViolVeh', vehHit, 'FirstViolStep', stepHit, 'FirstViolTime_s', tHit, ...
        'Component', compHit, 'ActualError_m', actVal, 'DeclaredBoundReported_m', declBnd, ...
        'FullMessage', errMsg));
end
writetable(struct2table(ceRows), fullfile(outDir, 'Step1_Counterexample_Interception.csv'));

% 1B & 1C: Valid bounded nonzero radar noise + Zero-noise baseline under hard_braking (with occlusion to also verify no-obs counts)
covRows = [];
occSched = [ ...
    struct('receiver', 8,  'sender', 7,  't_start', 3.5, 't_end', 4.5); ...
    struct('receiver', 16, 'sender', 15, 't_start', 8.0, 't_end', 9.0)];
for topo = ["TPF", "TPLF"]
    ld = struct('allow_non20', true);
    if topo == "TPF", ld.tpf_reference_mode = "zheng"; end

    % Case B: Valid bounded nonzero noise (clipped_gaussian, std=[0.05,0.02], clip=[0.12,0.05], bound=[0.15,0.06])
    % Forward trajectory, 6-start projection, radar noise, and safety filter are independent of KKT sensitivity when enableUpdate=false
    optsBnd = origCfg;
    optsBnd.enableUpdate   = false;
    optsBnd.enableGradient = false;
    optsBnd.leaderProfileOverride = "hard_braking";
    optsBnd.occlusionSchedule = occSched;
    optsBnd.radarNoiseMode  = "clipped_gaussian";
    optsBnd.radarNoiseStd   = [0.05, 0.02];
    optsBnd.radarNoiseClip  = [0.12, 0.05];
    optsBnd.radarErrorBound = [0.15, 0.06];
    tagB = sprintf('N20_%s_BoundedRadarNoise_HardBrake_R6', char(topo));
    t0 = tic;
    matB = dispatch_sim(topo, scenNoAttack, outDir, tagB, param20File, ld, optsBnd);
    rowB = SummarizeCLGAExperimentMetrics(matB, tagB, toc(t0));
    SB = load(matB);
    rnaB = SB.clga_results.radar_noise_audit;
    assert(rowB.EnvCov_CheckedV0 > 0 && rowB.EnvCov_CheckedOrd > 0, 'Step 1B must have verifiable safety windows.');
    assert(rowB.EnvCov_ViolV0 == 0 && rowB.EnvCov_ViolOrd == 0, 'Step 1B safety lower-bound violation!');

    % Case C1: Zero-noise baseline with same declared bound [0.15, 0.06]
    optsZDecl = optsBnd;
    optsZDecl.radarNoiseMode = "unbounded_gaussian";
    optsZDecl.radarNoiseStd  = [0.0, 0.0];
    optsZDecl.radarNoiseClip = [Inf, Inf];
    tagZD = sprintf('N20_%s_ZeroNoise_WithDeclBound_HardBrake_R6', char(topo));
    t0 = tic;
    matZD = dispatch_sim(topo, scenNoAttack, outDir, tagZD, param20File, ld, optsZDecl);
    rowZD = SummarizeCLGAExperimentMetrics(matZD, tagZD, toc(t0));
    SZD = load(matZD);
    rnaZD = SZD.clga_results.radar_noise_audit;

    % Case C2: Pure zero-noise, zero-bound baseline [0, 0]
    optsZ0 = optsZDecl;
    optsZ0.radarErrorBound = [0.0, 0.0];
    tagZ0 = sprintf('N20_%s_ZeroNoise_ZeroBound_HardBrake_R6', char(topo));
    t0 = tic;
    matZ0 = dispatch_sim(topo, scenNoAttack, outDir, tagZ0, param20File, ld, optsZ0);
    rowZ0 = SummarizeCLGAExperimentMetrics(matZ0, tagZ0, toc(t0));
    SZ0 = load(matZ0);
    rnaZ0 = SZ0.clga_results.radar_noise_audit;

    % Verify declared bound shifts pLeadLowerBound conservatively even when injected noise is 0
    lbDiffStep2 = squeeze(SZ0.clga_results.safety_p_lead_lb_hist(2, 2, :) - SZD.clga_results.safety_p_lead_lb_hist(2, 2, :));
    assert(all(lbDiffStep2 > 0.149), 'Zero-noise controller must still apply declared radarErrorBound.');

    runs = { ...
        "BoundedNonzero_ClippedGaussian", optsBnd,   rnaB,  rowB,  matB,  NaN; ...
        "ZeroNoise_WithDeclaredBound",    optsZDecl, rnaZD, rowZD, matZD, min(lbDiffStep2); ...
        "ZeroNoise_ZeroBound_Baseline",   optsZ0,    rnaZ0, rowZ0, matZ0, 0.0};
    for rr = 1:size(runs, 1)
        rn = runs{rr, 3}; rw = runs{rr, 4};
        covRows = append_row(covRows, struct( ...
            'CaseType', runs{rr, 1}, 'Topology', topo, 'Label', rw.Label, ...
            'NoiseMode', string(rn.mode), 'RadarSeed', rn.seed, ...
            'NoiseStd_Pos_m', rn.radarNoiseStd(1), 'NoiseStd_Vel_mps', rn.radarNoiseStd(2), ...
            'NoiseClip_Pos_m', rn.radarNoiseClip(1), 'NoiseClip_Vel_mps', rn.radarNoiseClip(2), ...
            'DeclBound_Pos_m', rn.declaredErrorBound(1), 'DeclBound_Vel_mps', rn.declaredErrorBound(2), ...
            'MaxInjAbsPosErr_m', rn.maxInjectedAbsPosErr_m, 'MaxInjAbsVelErr_mps', rn.maxInjectedAbsVelErr_mps, ...
            'CheckedSafetyObsInputs', rn.checkedSafetyObsCount, ...
            'V0_CheckedHorizons', rw.EnvCov_CheckedV0, 'V0_Violations', rw.EnvCov_ViolV0, ...
            'V0_NoObsSteps', rw.SafeCnt_NoLeadObs_V0, ...
            'Ord_CheckedHorizons', rw.EnvCov_CheckedOrd, 'Ord_Violations', rw.EnvCov_ViolOrd, ...
            'Ord_NoObsSteps', rw.SafeCnt_NoLeadObs_Ord, ...
            'MinLowerBoundShiftVsZeroBnd_m', runs{rr, 6}, ...
            'MinSpacing_m', rw.MinSpacing_m, 'Collision', rw.Collision, ...
            'SolverFail', rw.SolverFail, 'FallbackCnt', rw.FallbackCnt, 'SafetyIntCnt', rw.SafetyIntCnt, ...
            'MatFile', string(runs{rr, 5})));
    end
end
writetable(struct2table(covRows), fullfile(outDir, 'Step1_RadarNoise_SafetyCoverage_Audit.csv'));
save(fullfile(outDir, 'Step1_Summary.mat'), 'ceRows', 'covRows', 'paramMeta');
fprintf('\n[R6 Step1] Counterexamples intercepted & bounded radar noise coverage verified (0 violations) in %s\n', outDir);
end

function run_r6_step2_disturbed_window_replay(rootOut, projectRoot, param20File, paramMeta)
outDir = fullfile(rootOut, 'step2_disturb_replay');
r5Mat = fullfile(projectRoot, 'results_clga_v25', 'round5_20261130', 'disturb_aligned', ...
    'N20_TPLF_Occlusion_Brake_Disturb_R5.mat');
SR5 = load(r5Mat);

% 2A: Re-test R5 TPLF, Veh 2, step 62 (Window 7: steps 62..71, h=1 => step 62, actual disturb = 0.05 m/s^2)
w7 = SR5.clga_results.window_records{2}{7};
assert(w7.snapshot.startStep == 62, 'Expected R5 TPLF Veh 2 W07 to start at step 62.');
repBefore = ReplayCLGAWindow(w7.snapshot, w7.exogTape, w7.cBefore, SR5.clga_options, ...
    struct('computeFD', false, 'forceUnknownDisturbance', true));
repAfter  = ReplayCLGAWindow(w7.snapshot, w7.exogTape, w7.cBefore, SR5.clga_options, ...
    struct('computeFD', false));

stBef62 = repBefore.nominalBranch.stepRecs{1};
dBef62  = repBefore.nominalBranch.diffRecs{1};
stAft62 = repAfter.nominalBranch.stepRecs{1};
dAft62  = repAfter.nominalBranch.diffRecs{1};

onUApp62  = SR5.clga_results.uApplied_hist(62, 2);
onUCmd62  = SR5.clga_results.uCmd_hist(62, 2);
onPos62   = SR5.Postion(62, 2);
onVel62   = SR5.Velocity(62, 2);
onTor62   = SR5.Torque(62, 2);
onYStar62 = squeeze(SR5.applied_terminal_target_hist(62, 2, 1:2))';
onLoss62  = SR5.clga_results.task_loss_hist(62, 2);
onRPred62 = SR5.clga_results.r_pred_hist(62, 2);
onGVal62  = logical(SR5.clga_results.grad_valid_hist(62, 2));

step62Rows = [ ...
    struct('Mode', "Online_Recorded_R5", 'DisturbUsed_mps2', SR5.clga_options.plantDisturbAccel(62), ...
        'DisturbSource', "online_clgaOpts_step62", 'VerificationStatus', "online_truth", ...
        'uCmd_Nm', onUCmd62, 'uApplied_Nm', onUApp62, ...
        'pNext_m', onPos62, 'vNext_mps', onVel62, 'TNext_Nm', onTor62, ...
        'yStarT_pos_m', onYStar62(1), 'yStarT_vel_mps', onYStar62(2), ...
        'StepLoss_ell', onLoss62, 'r_pred_mps', onRPred62, 'GradValid', onGVal62, ...
        'AbsDiff_uApplied', 0.0, 'AbsDiff_pNext', 0.0, 'AbsDiff_vNext', 0.0, ...
        'AbsDiff_yStarT_norm', 0.0, 'AbsDiff_StepLoss', 0.0, 'AbsDiff_rPred', 0.0); ...
    struct('Mode', "BeforeFix_ZeroDisturbReplay", 'DisturbUsed_mps2', repBefore.nominalBranch.plantDisturbHist(1), ...
        'DisturbSource', repBefore.nominalBranch.plantDisturbSourceHist(1), ...
        'VerificationStatus', repBefore.disturbanceVerificationStatus, ...
        'uCmd_Nm', stBef62.uCmd, 'uApplied_Nm', stBef62.uApplied, ...
        'pNext_m', stBef62.X_next(1), 'vNext_mps', stBef62.X_next(2), 'TNext_Nm', stBef62.X_next(3), ...
        'yStarT_pos_m', stBef62.proj.yStar_T(1), 'yStarT_vel_mps', stBef62.proj.yStar_T(2), ...
        'StepLoss_ell', dBef62.ell, 'r_pred_mps', dBef62.r_pred, 'GradValid', all(dBef62.edgeGradValid), ...
        'AbsDiff_uApplied', abs(stBef62.uApplied - onUApp62), ...
        'AbsDiff_pNext', abs(stBef62.X_next(1) - onPos62), ...
        'AbsDiff_vNext', abs(stBef62.X_next(2) - onVel62), ...
        'AbsDiff_yStarT_norm', norm(stBef62.proj.yStar_T - onYStar62), ...
        'AbsDiff_StepLoss', abs(dBef62.ell - onLoss62), ...
        'AbsDiff_rPred', abs(dBef62.r_pred - onRPred62)); ...
    struct('Mode', "AfterFix_LegacyRecoveredReplay", 'DisturbUsed_mps2', repAfter.nominalBranch.plantDisturbHist(1), ...
        'DisturbSource', repAfter.nominalBranch.plantDisturbSourceHist(1), ...
        'VerificationStatus', repAfter.disturbanceVerificationStatus, ...
        'uCmd_Nm', stAft62.uCmd, 'uApplied_Nm', stAft62.uApplied, ...
        'pNext_m', stAft62.X_next(1), 'vNext_mps', stAft62.X_next(2), 'TNext_Nm', stAft62.X_next(3), ...
        'yStarT_pos_m', stAft62.proj.yStar_T(1), 'yStarT_vel_mps', stAft62.proj.yStar_T(2), ...
        'StepLoss_ell', dAft62.ell, 'r_pred_mps', dAft62.r_pred, 'GradValid', all(dAft62.edgeGradValid), ...
        'AbsDiff_uApplied', abs(stAft62.uApplied - onUApp62), ...
        'AbsDiff_pNext', abs(stAft62.X_next(1) - onPos62), ...
        'AbsDiff_vNext', abs(stAft62.X_next(2) - onVel62), ...
        'AbsDiff_yStarT_norm', norm(stAft62.proj.yStar_T - onYStar62), ...
        'AbsDiff_StepLoss', abs(dAft62.ell - onLoss62), ...
        'AbsDiff_rPred', abs(dAft62.r_pred - onRPred62))];

assert(abs(step62Rows(3).AbsDiff_vNext) <= 1e-12 && abs(step62Rows(3).r_pred_mps - 0.005) <= 1e-12 && ...
       step62Rows(3).GradValid == false, 'Step 2 step-62 after-fix verification failed!');

% 2B: Fresh Round 6 online TPLF disturbed run (recording per-step scalar directly in exogTape)
[origCfg, ~, scenNoAttack] = build_r6_original_formula_config();
disturbVec = zeros(181, 1);
disturbVec(60:80) = 0.05;
optsR6Dist = origCfg;
optsR6Dist.enableUpdate = true;
optsR6Dist.leaderProfileOverride = "hard_braking";
optsR6Dist.occlusionSchedule = [ ...
    struct('receiver', 8,  'sender', 7,  't_start', 3.5, 't_end', 4.5); ...
    struct('receiver', 16, 'sender', 15, 't_start', 8.0, 't_end', 9.0)];
optsR6Dist.plantDisturbAccel  = disturbVec;
optsR6Dist.egoDisturbAccelMax = 0.06;
optsR6Dist.validateDisturbanceEnvelope = true;
ld = struct('enable_terminal_specific_admission', true, 'terminal_admission_mode', "direct_evidence", 'allow_non20', true);
tagR6D = 'N20_TPLF_Occlusion_Brake_Disturb_R6';
matR6D = dispatch_sim("TPLF", scenNoAttack, outDir, tagR6D, param20File, ld, optsR6Dist);
SR6 = load(matR6D);

% Add R6 online exogTape row to step62Rows as well
w7R6 = SR6.clga_results.window_records{2}{7};
repR6_62 = ReplayCLGAWindow(w7R6.snapshot, w7R6.exogTape, w7R6.cBefore, SR6.clga_options, struct('computeFD', false));
stR6_62  = repR6_62.nominalBranch.stepRecs{1};
dR6_62   = repR6_62.nominalBranch.diffRecs{1};
step62Rows = append_row(step62Rows, struct( ...
    'Mode', "AfterFix_R6_OnlineExogTapeReplay", 'DisturbUsed_mps2', repR6_62.nominalBranch.plantDisturbHist(1), ...
    'DisturbSource', repR6_62.nominalBranch.plantDisturbSourceHist(1), ...
    'VerificationStatus', repR6_62.disturbanceVerificationStatus, ...
    'uCmd_Nm', stR6_62.uCmd, 'uApplied_Nm', stR6_62.uApplied, ...
    'pNext_m', stR6_62.X_next(1), 'vNext_mps', stR6_62.X_next(2), 'TNext_Nm', stR6_62.X_next(3), ...
    'yStarT_pos_m', stR6_62.proj.yStar_T(1), 'yStarT_vel_mps', stR6_62.proj.yStar_T(2), ...
    'StepLoss_ell', dR6_62.ell, 'r_pred_mps', dR6_62.r_pred, 'GradValid', all(dR6_62.edgeGradValid), ...
    'AbsDiff_uApplied', abs(stR6_62.uApplied - SR6.clga_results.uApplied_hist(62, 2)), ...
    'AbsDiff_pNext', abs(stR6_62.X_next(1) - SR6.Postion(62, 2)), ...
    'AbsDiff_vNext', abs(stR6_62.X_next(2) - SR6.Velocity(62, 2)), ...
    'AbsDiff_yStarT_norm', norm(stR6_62.proj.yStar_T - squeeze(SR6.applied_terminal_target_hist(62, 2, 1:2))'), ...
    'AbsDiff_StepLoss', abs(dR6_62.ell - SR6.clga_results.task_loss_hist(62, 2)), ...
    'AbsDiff_rPred', abs(dR6_62.r_pred - SR6.clga_results.r_pred_hist(62, 2))));
writetable(struct2table(step62Rows), fullfile(outDir, 'Step2_Veh2_Step62_BeforeAfter.csv'));

% 2C: Full-window audit across zero-disturbance (W02: 12..21), disturbance entry (W06: 52..61),
%     active step-62 window (W07: 62..71), disturbance exit (W08: 72..81), plus unknown-disturbance fallback
winSpecs = { ...
    "R5_LegacyArchive", SR5, 2, 2, "ZeroDisturb_W02_12_21",  false; ...
    "R5_LegacyArchive", SR5, 2, 6, "DisturbEntry_W06_52_61", false; ...
    "R5_LegacyArchive", SR5, 2, 7, "DisturbActive_W07_62_71",false; ...
    "R5_LegacyArchive", SR5, 2, 8, "DisturbExit_W08_72_81",  false; ...
    "R5_LegacyStrippedUnknown", SR5, 2, 7, "UnknownDisturb_PendingCheck", true; ...
    "R6_OnlineExogTape", SR6, 2, 2, "ZeroDisturb_W02_12_21",  false; ...
    "R6_OnlineExogTape", SR6, 2, 6, "DisturbEntry_W06_52_61", false; ...
    "R6_OnlineExogTape", SR6, 2, 7, "DisturbActive_W07_62_71",false; ...
    "R6_OnlineExogTape", SR6, 2, 8, "DisturbExit_W08_72_81",  false};

winAuditRows = [];
for i = 1:size(winSpecs, 1)
    archName = winSpecs{i, 1};
    Suse     = winSpecs{i, 2};
    veh      = winSpecs{i, 3};
    wIdx     = winSpecs{i, 4};
    wRole    = winSpecs{i, 5};
    stripUnk = winSpecs{i, 6};
    w = Suse.clga_results.window_records{veh}{wIdx};
    s0 = w.snapshot.startStep;
    s1 = s0 + w.windowLengthActual - 1;
    sRange = s0:s1;
    optsUse = Suse.clga_options;
    if stripUnk
        optsUse = rmfield(optsUse, 'plantDisturbAccel');
    end
    doFD = (wIdx == 2); % also run multi-eps FD on zero-disturbance window W02
    rep = ReplayCLGAWindow(w.snapshot, w.exogTape, w.cBefore, optsUse, ...
        struct('computeFD', doFD, 'fdEpsList', [1e-3, 1e-4, 1e-5]));

    rPredRep = cellfun(@(d) d.r_pred, rep.nominalBranch.diffRecs);
    yStarRep = cell2mat(cellfun(@(s) s.proj.yStar_T(:)', rep.nominalBranch.stepRecs(:), 'UniformOutput', false));
    yStarOn  = squeeze(Suse.applied_terminal_target_hist(sRange, veh, 1:2));
    onStepGradMask = logical(Suse.clga_results.grad_valid_hist(sRange, veh))';
    repStepGradMask = all(rep.nominalBranch.edgeGradValidMat, 2)';

    fdRel1e4 = NaN;
    if doFD && rep.fdReport.computed
        fdRel1e4 = max(arrayfun(@(pe) pe.relErr(2), rep.fdReport.perEdge));
    end

    wr = struct( ...
        'Archive', archName, 'WindowRole', wRole, 'Veh', veh, 'WinIdx', wIdx, ...
        'StartStep', s0, 'EndStep', s1, ...
        'DisturbMin_mps2', min(rep.nominalBranch.plantDisturbHist), ...
        'DisturbMax_mps2', max(rep.nominalBranch.plantDisturbHist), ...
        'RecoverySource', strjoin(rep.disturbanceRecoverySources, "+"), ...
        'VerificationStatus', rep.disturbanceVerificationStatus, ...
        'MaxDiff_uApplied_Nm', max(abs(rep.nominalBranch.uApplied_hist - Suse.clga_results.uApplied_hist(sRange, veh)')), ...
        'MaxDiff_Pos_m', max(abs(rep.nominalBranch.X_hist(2:end, 1) - Suse.Postion(sRange, veh))), ...
        'MaxDiff_Vel_mps', max(abs(rep.nominalBranch.X_hist(2:end, 2) - Suse.Velocity(sRange, veh))), ...
        'MaxDiff_yStarT_m', max(vecnorm(yStarRep - yStarOn, 2, 2)), ...
        'MaxDiff_StepLoss', max(abs(rep.nominalBranch.ell_hist - Suse.clga_results.task_loss_hist(sRange, veh)')), ...
        'Diff_CondLoss', abs(rep.conditionalLoss - w.conditionalLoss), ...
        'MaxDiff_rPred_mps', max(abs(rPredRep - Suse.clga_results.r_pred_hist(sRange, veh)')), ...
        'OnlineRPredMax_mps', max(Suse.clga_results.r_pred_hist(sRange, veh)), ...
        'ReplayRPredMax_mps', max(rPredRep), ...
        'StepGradMaskExactMatch', isequal(repStepGradMask, onStepGradMask), ...
        'WinEdgeGradValidExactMatch', isequal(rep.edgeGradValid, w.edgeGradValid), ...
        'OnlineWinGradValid_AllEdges', all(w.edgeGradValid), ...
        'ReplayWinGradValid_AllEdges', all(rep.edgeGradValid), ...
        'FD_MaxRelErr_1e4', fdRel1e4);
    if ~stripUnk
        assert(wr.MaxDiff_uApplied_Nm <= 1e-12 && wr.MaxDiff_Pos_m <= 1e-12 && ...
               wr.MaxDiff_Vel_mps <= 1e-12 && wr.Diff_CondLoss <= 1e-12 && ...
               wr.MaxDiff_rPred_mps <= 1e-12 && wr.StepGradMaskExactMatch && wr.WinEdgeGradValidExactMatch, ...
               'Step 2 window replay parity failed on %s %s!', archName, wRole);
    else
        assert(wr.VerificationStatus == "pending_verification_unknown_disturbance", ...
            'Expected pending_verification_unknown_disturbance when disturbance record is missing.');
    end
    winAuditRows = append_row(winAuditRows, wr);
end
writetable(struct2table(winAuditRows), fullfile(outDir, 'Step2_DisturbedWindow_FullAudit.csv'));
save(fullfile(outDir, 'Step2_Summary.mat'), 'step62Rows', 'winAuditRows', 'r5Mat', 'matR6D', 'paramMeta');
fprintf('\n[R6 Step2] Step-62 before/after & full disturbed window replay audit saved to %s\n', outDir);
end

function run_r6_step3_strict_terminal_projection_fd(rootOut, param15File)
outDir = fullfile(rootOut, 'step3_strict_terminal_fd');
epsGrid = [1e-3, 1e-4, 1e-5];

perScaleRows = [];
stepScopeRows = [];
strictVsFastRows = [];
boundaryFreezeRows = [];
denomRows = [];

for topo = ["TPF", "TPLF"]
    ld = struct();
    if topo == "TPF", ld.tpf_reference_mode = "zheng"; end

    baseOpts = struct( ...
        'enabled', true, 'enableUpdate', false, 'initialAuthorization', 0.5, ...
        'Qfb', diag([18, 4]), 'rhoSens', 0.8, ...
        'windowLength', 6, 'minValidSamples', 3, 'Num_step_override', 9, ...
        'resetWindowOnModeChange', false, 'projFdEps', 1e-4, ...
        'projectionMaxStarts', 6, 'projectionLayer1EarlyStop', false, ...
        'terminalDiffMode', "strict_forward_consistent", ...
        'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);

    % Regime 1: Reachable Interior throughout window (data_scale = 0.25 on [3,1])
    scenInt = struct('attack_type', "data_bias", 'attack_edges', [3, 1], ...
        'attack_starts', 0.1, 'attack_ends', 1.2, 'attack_type_by_edge', "data_bias", ...
        'attack_pulses', struct('start_time', 0.1, 'end_time', 1.2, 'data_scale', 0.25, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
        'half_open_attack_intervals', true);
    matInt = dispatch_sim(topo, scenInt, outDir, sprintf('Step3_Interior_%s', char(topo)), param15File, ld, baseOpts);

    % Regime 2: Active Projection (S1 benchmark: steps 2..4 interior + steps 5..7 active projection)
    scenAct = struct('attack_type', "data_bias", 'attack_edges', [3, 1], ...
        'attack_starts', 0.4, 'attack_ends', 1.2, 'attack_type_by_edge', "data_bias", ...
        'attack_pulses', struct('start_time', 0.4, 'end_time', 1.2, 'data_scale', 12.0, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
        'half_open_attack_intervals', true);
    matAct = dispatch_sim(topo, scenAct, outDir, sprintf('Step3_ActiveProj_S1_%s', char(topo)), param15File, ld, baseOpts);

    % Regime 3: Boundary Switching (bisect data_scale on [3,1] for 4-step window so step 2 sits at P0<->P1 boundary)
    optsBnd = baseOpts;
    optsBnd.windowLength = 4;
    optsBnd.minValidSamples = 2;
    optsBnd.Num_step_override = 6;
    scaleBnd = find_p0_p1_boundary_scale(topo, param15File, ld, optsBnd);
    scenBnd = struct('attack_type', "data_bias", 'attack_edges', [3, 1], ...
        'attack_starts', 0.1, 'attack_ends', 1.0, 'attack_type_by_edge', "data_bias", ...
        'attack_pulses', struct('start_time', 0.1, 'end_time', 1.0, 'data_scale', scaleBnd, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
        'half_open_attack_intervals', true);
    matBnd = dispatch_sim(topo, scenBnd, outDir, sprintf('Step3_BoundarySwitch_%s', char(topo)), param15File, ld, optsBnd);

    caseList = { ...
        "Interior_P0",       matInt, false; ...
        "ActiveProj_S1",     matAct, true; ...
        "BoundarySwitch_P0P1", matBnd, true};

    for cc = 1:size(caseList, 1)
        cName = caseList{cc, 1};
        mp    = caseList{cc, 2};
        doCompareFast = caseList{cc, 3};
        S = load(mp);
        gvs = S.clga_results.grad_validity_summary;
        denomRows = append_row(denomRows, struct( ...
            'Case', cName, 'Topology', topo, ...
            'AllVehStepsValid', gvs.allVehStepsValid, 'AllVehStepsDenom', gvs.allVehStepsDenom, ...
            'AllVehGradValidRate', gvs.allVehStepsValid / max(1, gvs.allVehStepsDenom), ...
            'FollowerStepsValid', gvs.followerVehStepsValid, 'FollowerStepsDenom', gvs.followerVehStepsDenom, ...
            'FollowerGradValidRate', gvs.followerVehStepsValid / max(1, gvs.followerVehStepsDenom), ...
            'EdgeStepsValid', gvs.edgeStepsValid, 'EdgeStepsDenom', gvs.edgeStepsDenom, ...
            'EdgeGradValidRate', gvs.edgeGradValidRate));

        wRec = S.clga_results.window_records{3}{1};
        tStrict = tic;
        repStrict = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, S.clga_options, ...
            struct('computeFD', true, 'fdEpsList', epsGrid, 'applyUpdate', true));
        strictWall_s = toc(tStrict);

        % Collect per-step projection scope & witness status rows
        for h = 1:numel(repStrict.nominalBranch.stepRecs)
            st = repStrict.nominalBranch.stepRecs{h};
            pr = st.proj;
            dr = repStrict.nominalBranch.diffRecs{h};
            stepScopeRows = append_row(stepScopeRows, struct( ...
                'Case', cName, 'Topology', topo, 'WinStep', h, 'SimStep', wRec.snapshot.startStep + h - 1, ...
                'CandidateReachable', pr.candidateReachable, ...
                'WitnessFeasible', pr.witnessFeasible, ...
                'LocallyConverged', pr.locallyConverged, ...
                'GlobalOptimalityBasis', pr.globalOptimalityBasis, ...
                'VerificationScope', pr.verificationScope, ...
                'ProjectionActive', pr.projectionActive, ...
                'Branch', pr.branch, 'BranchSignature', pr.branchSignature, ...
                'Layer1StartsEval', pr.layer1StartsEvaluated, 'Layer1StartUsed', pr.layer1StartUsed, ...
                'Layer1Exitflag', pr.layer1Exitflag, 'Layer1Objective', pr.layer1Objective, ...
                'ResPos_m', pr.residuals.pos, 'ResVel_mps', pr.residuals.vel, 'ResEq_Nm', pr.residuals.eq, ...
                'u0WarmSource_e1', dr.termProjDiag(1).u0WarmSource, ...
                'TermDiffScheme_e1', dr.termDiffScheme(1), 'TermDiffScheme_e2', dr.termDiffScheme(2), ...
                'StepGradValid_All', all(dr.edgeGradValid), ...
                'InvalidReason_e1', dr.invalidReason(1), 'InvalidReason_e2', dr.invalidReason(2), ...
                'ProjSolveTime_ms', 1e3 * pr.solveTime, 'TermFdTime_ms', 1e3 * dr.termFdTime_s));
        end

        % Collect per-scale closed-loop FD vs strict q_KKT rows
        stLastNom = repStrict.nominalBranch.stepRecs{end};
        for m = 1:repStrict.nIn
            pe = repStrict.fdReport.perEdge(m);
            ek = pe.edgeKey;
            for ee = 1:numel(epsGrid)
                perScaleRows = append_row(perScaleRows, struct( ...
                    'Case', cName, 'Topology', topo, 'Edge', sprintf('(%d,%d)', ek(1), ek(2)), ...
                    'Eps', pe.eps(ee), ...
                    'Nom_yStarT_pos_m', stLastNom.proj.yStar_T(1), 'Nom_yStarT_vel_mps', stLastNom.proj.yStar_T(2), ...
                    'Plus_yStarT_pos_m', pe.plusYStarLast(ee, 1), 'Plus_yStarT_vel_mps', pe.plusYStarLast(ee, 2), ...
                    'Minus_yStarT_pos_m', pe.minusYStarLast(ee, 1), 'Minus_yStarT_vel_mps', pe.minusYStarLast(ee, 2), ...
                    'Nom_ResPos_m', stLastNom.proj.residuals.pos, 'Nom_ResVel_mps', stLastNom.proj.residuals.vel, ...
                    'Nom_ResEq_Nm', stLastNom.proj.residuals.eq, ...
                    'Plus_MaxResPos_m', pe.plusMaxPosRes(ee), 'Plus_MaxResEq_Nm', pe.plusMaxEqRes(ee), ...
                    'Minus_MaxResPos_m', pe.minusMaxPosRes(ee), 'Minus_MaxResEq_Nm', pe.minusMaxEqRes(ee), ...
                    'BranchChanged', pe.branchChanged(ee), ...
                    'BranchChangedPlus', pe.branchChangedPlus(ee), 'BranchChangedMinus', pe.branchChangedMinus(ee), ...
                    'FD_Scheme', pe.scheme(ee), 'SelectedSign', pe.selectedSign(ee), ...
                    'EdgeGradValid', repStrict.edgeGradValid(m), ...
                    'WinOneSidedSign', repStrict.winOneSidedSign(m), ...
                    'q_KKT', repStrict.q_KKT(m), 'q_FD', pe.qFD(ee), ...
                    'q_FD_right', pe.qFD_right(ee), 'q_FD_left', pe.qFD_left(ee), ...
                    'AbsErr', pe.absErr(ee), 'RelErr', pe.relErr(ee), ...
                    'FDBranchSolveTime_s', pe.fdSolveTime_s(ee), ...
                    'NomSignature', string(pe.nomSignature), ...
                    'PlusSignature', string(pe.plusSignatures(ee)), ...
                    'MinusSignature', string(pe.minusSignatures(ee))));
            end
        end

        % Compare strict 6-start path vs optional legacy fast_single_start path
        if doCompareFast
            optsFast = S.clga_options;
            optsFast.terminalDiffMode = "fast_single_start";
            repFastOnly = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, optsFast, struct('computeFD', false));
            repStrOnly  = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, S.clga_options, struct('computeFD', false));
            tStrFd = sum(cellfun(@(d) d.termFdTime_s, repStrOnly.nominalBranch.diffRecs));
            tFstFd = sum(cellfun(@(d) d.termFdTime_s, repFastOnly.nominalBranch.diffRecs));
            nSolStr = sum(cellfun(@(d) d.extraTerminalSolves, repStrOnly.nominalBranch.diffRecs));
            nSolFst = sum(cellfun(@(d) d.extraTerminalSolves, repFastOnly.nominalBranch.diffRecs));
            maxDyDiff = 0.0;
            for hh = 1:numel(repStrOnly.nominalBranch.diffRecs)
                ds1 = repStrOnly.nominalBranch.diffRecs{hh}.DyStar;
                ds2 = repFastOnly.nominalBranch.diffRecs{hh}.DyStar;
                if all(isfinite(ds1(:))) && all(isfinite(ds2(:)))
                    maxDyDiff = max(maxDyDiff, max(abs(ds1(:) - ds2(:))));
                end
            end
            for m = 1:repStrict.nIn
                ek = wRec.snapshot.edgeKeys(m, :);
                strictVsFastRows = append_row(strictVsFastRows, struct( ...
                    'Case', cName, 'Topology', topo, 'Edge', sprintf('(%d,%d)', ek(1), ek(2)), ...
                    'Strict_u0WarmSource', repStrOnly.nominalBranch.diffRecs{end}.termProjDiag(m).u0WarmSource, ...
                    'Fast_u0WarmSource', repFastOnly.nominalBranch.diffRecs{end}.termProjDiag(m).u0WarmSource, ...
                    'Strict_MaxStarts', S.clga_options.projectionMaxStarts, 'Fast_MaxStarts', 1, ...
                    'Strict_ExtraSolves', nSolStr, 'Fast_ExtraSolves', nSolFst, ...
                    'Strict_TermFdTime_ms', 1e3 * tStrFd, 'Fast_TermFdTime_ms', 1e3 * tFstFd, ...
                    'Strict_qKKT', repStrOnly.q_KKT(m), 'Fast_qKKT', repFastOnly.q_KKT(m), ...
                    'AbsDiff_qKKT', abs(repStrOnly.q_KKT(m) - repFastOnly.q_KKT(m)), ...
                    'MaxStepAbsDiff_DyStar', maxDyDiff, ...
                    'ClosedLoop_qFD_1e4', repStrict.fdReport.perEdge(m).qFD(2), ...
                    'Strict_AbsErr_vs_FD1e4', abs(repStrOnly.q_KKT(m) - repStrict.fdReport.perEdge(m).qFD(2)), ...
                    'Fast_AbsErr_vs_FD1e4', abs(repFastOnly.q_KKT(m) - repStrict.fdReport.perEdge(m).qFD(2)), ...
                    'StrictWindowReplayWall_s', strictWall_s));
            end
        end

        % Boundary one-sided compatibility & explicit freeze audit on BoundarySwitch_P0P1
        if cName == "BoundarySwitch_P0P1"
            optsUpd = S.clga_options;
            optsUpd.enableUpdate = true;
            optsUpd.learningRate = 10.0;
            optsUpd.tauQ = 1e-6;
            repBndUpd = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, optsUpd, ...
                struct('computeFD', false, 'applyUpdate', true));
            for m = 1:repBndUpd.nIn
                ek = wRec.snapshot.edgeKeys(m, :);
                boundaryFreezeRows = append_row(boundaryFreezeRows, struct( ...
                    'Topology', topo, 'AuditSubcase', "OnlineBoundaryWindow_ActualDirection", ...
                    'Edge', sprintf('(%d,%d)', ek(1), ek(2)), ...
                    'Step1Scheme', repBndUpd.nominalBranch.diffRecs{1}.termDiffScheme(m), ...
                    'EdgeGradValid', repBndUpd.edgeGradValid(m), ...
                    'WinOneSidedSign', repBndUpd.winOneSidedSign(m), ...
                    'q_KKT', repBndUpd.q_KKT(m), ...
                    'cBefore', repBndUpd.cBefore(m), 'cAfter', repBndUpd.cAfter(m), ...
                    'DeltaC', repBndUpd.updateInfo.delta(m), ...
                    'FrozenReason', repBndUpd.updateInfo.frozenReason(m)));
            end

            % Also verify explicit freeze when one-sided direction opposes update step or when two-step slope fails stability
            optsTightFreeze = optsUpd;
            optsTightFreeze.branchSwitchAbsTol = 0.0;
            optsTightFreeze.branchSwitchRelTol = 0.0; % forces unverified switch freeze if slope changes at all across scales
            repUnver = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, optsTightFreeze, ...
                struct('computeFD', false, 'applyUpdate', true));
            boundaryFreezeRows = append_row(boundaryFreezeRows, struct( ...
                'Topology', topo, 'AuditSubcase', "UnverifiedBoundarySlope_ZeroTolFreeze", ...
                'Edge', "(3,1)", ...
                'Step1Scheme', repUnver.nominalBranch.diffRecs{1}.termDiffScheme(2), ...
                'EdgeGradValid', repUnver.edgeGradValid(2), ...
                'WinOneSidedSign', repUnver.winOneSidedSign(2), ...
                'q_KKT', repUnver.q_KKT(2), ...
                'cBefore', repUnver.cBefore(2), 'cAfter', repUnver.cAfter(2), ...
                'DeltaC', repUnver.updateInfo.delta(2), ...
                'FrozenReason', repUnver.updateInfo.frozenReason(2)));
        end
    end
end

writetable(struct2table(perScaleRows),       fullfile(outDir, 'Step3_PerScale_TerminalFD_Audit.csv'));
writetable(struct2table(stepScopeRows),      fullfile(outDir, 'Step3_StepProjectionScope_Audit.csv'));
writetable(struct2table(strictVsFastRows),   fullfile(outDir, 'Step3_StrictVsFast_Comparison.csv'));
writetable(struct2table(boundaryFreezeRows), fullfile(outDir, 'Step3_BoundarySwitch_And_Freeze_Audit.csv'));
writetable(struct2table(denomRows),          fullfile(outDir, 'Step3_GradValidityDenominators.csv'));
save(fullfile(outDir, 'Step3_Summary.mat'), 'perScaleRows', 'stepScopeRows', 'strictVsFastRows', 'boundaryFreezeRows', 'denomRows');
fprintf('\n[R6 Step3] Strict 6-start Eq. (20a) terminal FD & scope audits saved to %s\n', outDir);
end

function scaleBnd = find_p0_p1_boundary_scale(topo, param15File, ld, optsBnd)
% Deterministic bisection on data_scale so step 2 of Veh 3 lies within ~2e-6 inside P0 at the P0<->P1 boundary
tmpDir = tempname; mkdir(tmpDir);
cleanupObj = onCleanup(@() rmdir(tmpDir, 's')); %#ok<NASGU>
optsOne = optsBnd;
optsOne.Num_step_override = 3;
optsOne.windowLength = 2;
optsOne.enableGradient = false;
sLo = 0.25; sHi = 35.0;
for it = 1:22
    sMid = 0.5 * (sLo + sHi);
    scenM = struct('attack_type', "data_bias", 'attack_edges', [3, 1], ...
        'attack_starts', 0.1, 'attack_ends', 1.0, 'attack_type_by_edge', "data_bias", ...
        'attack_pulses', struct('start_time', 0.1, 'end_time', 1.0, 'data_scale', sMid, 'physics_scale', 1.0, 'attack_type', "data_bias"), ...
        'half_open_attack_intervals', true);
    mPath = dispatch_sim(topo, scenM, tmpDir, sprintf('bis_%s_%d', char(topo), it), param15File, ld, optsOne);
    Sm = load(mPath, 'terminal_projection_used_history');
    if ~Sm.terminal_projection_used_history(2, 3)
        sLo = sMid;
    else
        sHi = sMid;
    end
end
scaleBnd = sLo;
end

function run_r6_step4_abnormal_window_events(rootOut, param15File)
outDir = fullfile(rootOut, 'step4_abnormal_window_events');
% Controlled closed-loop event verification covering:
%   1) Normal full window ("window_complete")
%   2) Post-commit abnormal entry truncation ("abnormal_tracking_truncated", retaining trigger step loss, single settlement)
%   3) Sustained abnormality (no repeated truncation while abnormal_state stays true)
%   4) Short-window freeze (< minValidSamples -> cAfter == cBefore, frozenReason="insufficient_valid_samples")
%   5) Adjacent abnormal event and gate transition ("packet_loss" right next to abnormal event)
Nst = 26; Np = 20; Ts = 0.1; nTot = Nst + Np;
a_ref = zeros(nTot, 1);
a_ref(10:17) = 3.0;
a_ref(18:24) = -3.0;
v_ref = zeros(nTot, 1); x_ref = zeros(nTot, 1); v_ref(1) = 20.0;
for k = 2:nTot
    x_ref(k) = x_ref(k - 1) + v_ref(k - 1) * Ts;
    v_ref(k) = max(2.0, v_ref(k - 1) + a_ref(k) * Ts);
end
prof = struct('x0_ref', x_ref, 'v0_ref', v_ref, 'a0', a_ref(1:Nst), 'x0', x_ref(1:Nst), 'v0', v_ref(1:Nst));

scenAdj = struct('attack_type', "packet_loss", 'attack_edges', [3, 2], ...
    'attack_starts', 1.2, 'attack_ends', 1.6, 'attack_type_by_edge', "packet_loss", ...
    'attack_pulses', struct('start_time', 1.2, 'end_time', 1.6, 'data_scale', 1.0, 'physics_scale', 1.0, 'attack_type', "packet_loss"), ...
    'half_open_attack_intervals', true);

optsAbn = struct( ...
    'enabled', true, 'enableSafetyFilter', true, 'enableUpdate', true, ...
    'initialAuthorization', 0.5, 'windowLength', 5, 'minValidSamples', 3, ...
    'learningRate', 10.0, 'tauQ', 1e-6, 'deltaMax', 0.15, 'chiCap', 1.0, ...
    'Num_step_override', Nst, 'leaderProfileOverride', prof, ...
    'projectionMaxStarts', 6, 'projectionLayer1EarlyStop', false, ...
    'terminalDiffMode', "strict_forward_consistent", ...
    'resetWindowOnModeChange', true, ...
    'enableAbnormalTrackingEvent', true, ...
    'abnormalSpacingThreshold', 0.105, 'abnormalSpacingRecoverThreshold', 0.070, ...
    'abnormalRelVelThreshold', 0.80, 'abnormalRelVelRecoverThreshold', 0.50);

evRows = [];
for topo = ["TPF", "TPLF"]
    ld = struct();
    if topo == "TPF", ld.tpf_reference_mode = "zheng"; end
    matA = dispatch_sim(topo, scenAdj, outDir, sprintf('Step4_AbnormalEvents_%s', char(topo)), param15File, ld, optsAbn);
    SA = load(matA);

    for veh = 1:4
        wList = SA.clga_results.window_records{veh};
        prevEnd = 1;
        for iw = 1:numel(wList)
            w = wList{iw};
            assert(w.startStep == prevEnd + 1, 'Non-contiguous or double-settled window on %s veh %d!', char(topo), veh);
            prevEnd = w.endStep;
            newWinStart = NaN;
            nextAuthMatch = true;
            if iw < numel(wList)
                newWinStart = wList{iw + 1}.startStep;
                nbrs = w.snapshot.edgeKeys(:, 2)';
                if ~isempty(nbrs)
                    cOnlineNext = arrayfun(@(s) SA.clga_results.c_hist(newWinStart, veh, s), nbrs);
                    nextAuthMatch = max(abs(cOnlineNext - w.cAfter)) <= 1e-12;
                end
            end
            repW = ReplayCLGAWindow(w.snapshot, w.exogTape, w.cBefore, SA.clga_options, ...
                struct('computeFD', false, 'applyUpdate', true, 'validSampleMask', w.validSampleMask));
            repDiff = max([abs(repW.conditionalLoss - w.conditionalLoss), max(abs(repW.cAfter - w.cAfter))]);
            if isempty(repDiff) || isnan(repDiff), repDiff = 0.0; end

            cBefStr = mat2str(round(w.cBefore, 6));
            cAftStr = mat2str(round(w.cAfter, 6));
            frzStr  = strjoin(w.frozenReason, "|");
            evRows = append_row(evRows, struct( ...
                'Topology', topo, 'Veh', veh, 'WinIdx', iw, ...
                'TriggerTime_s', w.triggerTime_s, ...
                'OldWinStartStep', w.startStep, ...
                'OldWinEndStep', w.endStep, ...
                'NewWinStartStep', newWinStart, ...
                'NextAuthApplyStep', w.nextAuthApplyStep, ...
                'WinLenActual', w.windowLengthActual, ...
                'ValidSampleCount', w.validSampleCount, ...
                'MinValidSamplesReq', SA.clga_options.minValidSamples, ...
                'CloseReason', w.closeReason, ...
                'TriggeredByAbnormalEntry', w.triggeredByAbnormalEntry, ...
                'EndStepIndEd_m', SA.clga_results.eval_ind_ed_hist(w.endStep, veh), ...
                'EndStepIndEv_mps', SA.clga_results.eval_ind_ev_hist(w.endStep, veh), ...
                'EndStepActualLoss', SA.clga_results.task_loss_hist(w.endStep, veh), ...
                'cBefore', string(cBefStr), ...
                'cAfter', string(cAftStr), ...
                'MaxAbsDeltaC', max([0, abs(w.cAfter - w.cBefore)]), ...
                'FrozenReason', frzStr, ...
                'OnlineNextStepAuthExactMatch', nextAuthMatch, ...
                'ReplayParityMaxDiff', repDiff));
            assert(nextAuthMatch && repDiff <= 1e-12, 'Step 4 boundary or replay mismatch!');
        end
        assert(prevEnd == Nst, 'Step 4 windows did not cover full horizon!');
    end
end
writetable(struct2table(evRows), fullfile(outDir, 'Step4_WindowEvents_BoundaryAudit.csv'));
save(fullfile(outDir, 'Step4_Summary.mat'), 'evRows', 'optsAbn', 'prof', 'scenAdj');
fprintf('\n[R6 Step4] Abnormal car-following window event boundary audit saved to %s\n', outDir);
end

function run_r6_step5_formal_regressions_and_closed_loop(rootOut, projectRoot, param15File, param20File, paramMeta)
% 5A: Legacy 11-field compatibility against BOTH baseline_pre_change AND round5_20261130
run_legacy_11field_regression(rootOut, projectRoot, param15File);
legDir = fullfile(rootOut, 'legacy_regression');
r5LegDir = fullfile(projectRoot, 'results_clga_v25', 'round5_20261130', 'legacy_regression');
fields11 = {'Postion', 'Position', 'Velocity', 'Torque', 'U', 'Cost', 'Exitflg', ...
    'lambda_run_history', 'lambda_term_history', 'applied_terminal_target_hist', 'fallback_used'};
r5Pairs = { ...
    'TPF',  fullfile(r5LegDir, 'TPF_Legacy_NoAttack_R2.mat'),  fullfile(legDir, 'TPF_Legacy_NoAttack_R2.mat'); ...
    'TPLF', fullfile(r5LegDir, 'TPLF_Legacy_NoAttack_R2.mat'), fullfile(legDir, 'TPLF_Legacy_NoAttack_R2.mat')};
tBase = readtable(fullfile(legDir, 'Legacy_11Field_Compatibility.csv'));
tBase.BaselineSource = repmat("baseline_pre_change", height(tBase), 1);
r5Rows = [];
for p = 1:2
    Sb = load(r5Pairs{p, 2});
    Sn = load(r5Pairs{p, 3});
    for ff = 1:numel(fields11)
        fn = fields11{ff};
        A = double(Sb.(fn)); B = double(Sn.(fn));
        nanMatch = isequal(isnan(A), isnan(B));
        mask = isfinite(A) & isfinite(B);
        mad = 0.0;
        if any(mask, 'all'), mad = max(abs(A(mask) - B(mask)), [], 'all'); end
        pass = nanMatch && (mad <= 1e-12);
        assert(pass, 'Step 5 legacy mismatch vs R5 on %s %s!', r5Pairs{p, 1}, fn);
        r5Rows = append_row(r5Rows, struct('Topology', string(r5Pairs{p, 1}), 'Field', string(fn), ...
            'NaNPatternMatch', nanMatch, 'MaxAbsDiff', mad, 'Pass', pass, 'BaselineSource', "round5_20261130"));
    end
end
tLegAll = [tBase; struct2table(r5Rows)];
writetable(tLegAll, fullfile(legDir, 'Legacy_11Field_Compatibility_PreChange_And_R5.csv'));

% 5B: Original-formula (h=0, 6-start, earlyStop=false, strict Eq. 20a) 20-veh closed-loop suite
clDir = fullfile(rootOut, 'original_h0_closed_loop');
[origCfg, scenSlowComb, scenNoAttack] = build_r6_original_formula_config();

allRows = [];
edgeRows = [];
failRows = [];

for topo = ["TPF", "TPLF"]
    ld = struct('enable_terminal_specific_admission', true, ...
        'terminal_admission_mode', "direct_evidence", 'allow_non20', true);
    if topo == "TPF", ld.tpf_reference_mode = "zheng"; end

    % 1) SlowDrift_Combined Fixed (enableUpdate=false) vs Dynamic (enableUpdate=true)
    optsFixed = origCfg;
    optsFixed.enableUpdate = false;
    optsFixed.initialAuthorization = 0.5;
    optsDyn   = optsFixed;
    optsDyn.enableUpdate = true;

    tagFix = sprintf('N20_%s_OrigH0_SlowDrift_Fixed', char(topo));
    fprintf('\n[R6 Step5] Running %s...\n', tagFix);
    t0 = tic;
    matFix = dispatch_sim(topo, scenSlowComb, clDir, tagFix, param20File, ld, optsFixed);
    rowFix = augment_r6_closedloop_row(SummarizeCLGAExperimentMetrics(matFix, tagFix, toc(t0)), matFix, "SlowDrift_Fixed_c05");

    tagDyn = sprintf('N20_%s_OrigH0_SlowDrift_Dynamic', char(topo));
    fprintf('\n[R6 Step5] Running %s...\n', tagDyn);
    t0 = tic;
    matDyn = dispatch_sim(topo, scenSlowComb, clDir, tagDyn, param20File, ld, optsDyn);
    rowDyn = augment_r6_closedloop_row(SummarizeCLGAExperimentMetrics(matDyn, tagDyn, toc(t0)), matDyn, "SlowDrift_Dynamic_c05");

    allRows = append_row(allRows, rowFix);
    allRows = append_row(allRows, rowDyn);

    % Extract SlowDrift (6,4) & (14,12) edge authorization & tracking audit
    edgeRows = collect_r6_slowdrift_edges(topo, "Fixed", matFix, edgeRows);
    edgeRows = collect_r6_slowdrift_edges(topo, "Dynamic", matDyn, edgeRows);

    % 2) Fallback-only (h=0, c=0, NoAttack) + comparison vs R2 read-only baseline
    optsFB0 = origCfg;
    optsFB0.enableUpdate = false;
    optsFB0.initialAuthorization = 0.0;
    tagFB0 = sprintf('N20_%s_OrigH0_FallbackOnly_c0', char(topo));
    fprintf('\n[R6 Step5] Running %s (h=0, c=0 Fallback-only)...\n', tagFB0);
    t0 = tic;
    matFB0 = dispatch_sim(topo, scenNoAttack, clDir, tagFB0, param20File, ld, optsFB0);
    rowFB0 = augment_r6_closedloop_row(SummarizeCLGAExperimentMetrics(matFB0, tagFB0, toc(t0)), matFB0, "FallbackOnly_NoAttack_c0_h0");
    allRows = append_row(allRows, rowFB0);

    r2Mat = fullfile(projectRoot, 'results_clga_v25', 'round2_20261129', 'revocation', ...
        sprintf('N20_%s_Revoke_c0_h00.mat', char(topo)));
    rowR2 = augment_r6_closedloop_row(SummarizeCLGAExperimentMetrics(r2Mat, sprintf('R2_Baseline_N20_%s_Revoke_c0_h00', char(topo)), NaN), ...
        r2Mat, "R2_ReadOnlyBaseline_c0_h0");
    allRows = append_row(allRows, rowR2);

    failRows = append_row(failRows, extract_first_failure_record(tagFB0, matFB0));
    failRows = append_row(failRows, extract_first_failure_record(sprintf('R2_Baseline_N20_%s_Revoke_c0_h00', char(topo)), r2Mat));
end

writetable(struct2table(allRows),  fullfile(clDir, 'Step5_OriginalFormula_ClosedLoop_Metrics.csv'));
writetable(struct2table(edgeRows), fullfile(clDir, 'Step5_SlowDrift_OrigH0_Edge64_1412.csv'));
writetable(struct2table(failRows), fullfile(clDir, 'Step5_FallbackOnly_c0_h0_FirstFailureAudit.csv'));
save(fullfile(clDir, 'Step5_Summary.mat'), 'allRows', 'edgeRows', 'failRows', 'origCfg', 'paramMeta');
fprintf('\n[R6 Step5] Original-formula closed-loop & Fallback-only audits saved to %s\n', clDir);
end

function row = augment_r6_closedloop_row(row, matFile, roleTag)
S = load(matFile);
cr = S.clga_results;
abnWinCnt = 0;
shortFrzCnt = 0;
for vv = 1:S.Num_veh
    wl = cr.window_records{vv};
    for ww = 1:numel(wl)
        if wl{ww}.closeReason == "abnormal_tracking_truncated"
            abnWinCnt = abnWinCnt + 1;
        end
        if any(wl{ww}.frozenReason == "insufficient_valid_samples")
            shortFrzCnt = shortFrzCnt + 1;
        end
    end
end
edgeValidRate = NaN; edgeDenom = NaN;
if isfield(cr, 'grad_validity_summary')
    edgeValidRate = cr.grad_validity_summary.edgeGradValidRate;
    edgeDenom     = cr.grad_validity_summary.edgeStepsDenom;
end
row.Role = string(roleTag);
row.AbnormalTruncWinCnt = abnWinCnt;
row.ShortFrozenWinCnt   = shortFrzCnt;
row.EdgeGradValidRate   = edgeValidRate;
row.EdgeStepsDenom      = edgeDenom;
row.MatFile             = string(matFile);
end

function edgeRows = collect_r6_slowdrift_edges(topo, modeTag, matF, edgeRows)
S = load(matF);
tVec = (0:(S.Num_step - 1))' * S.Ts;
ctrlMask = false(S.Num_step, 1); ctrlMask(2:end) = true;
edgeDefs = { ...
    [6, 4],   [2.5, 5.5; 11.0, 13.5]; ...
    [14, 12], [6.5, 9.5; 13.5, 16.0]};
for ee = 1:size(edgeDefs, 1)
    ek = edgeDefs{ee, 1};
    ivs = edgeDefs{ee, 2};
    durMask = false(S.Num_step, 1);
    for pp = 1:size(ivs, 1)
        durMask = durMask | (tVec >= ivs(pp, 1) & tVec < ivs(pp, 2));
    end
    durMask = durMask & ctrlMask;
    postMask = (tVec >= max(ivs(:, 2))) & ctrlMask;
    cVec = S.clga_results.c_hist(:, ek(1), ek(2));
    edgeRows = append_row(edgeRows, struct( ...
        'Topology', topo, 'Mode', modeTag, 'Edge', sprintf('(%d,%d)', ek(1), ek(2)), ...
        'c_Init', cVec(2), 'c_Min', min(cVec(ctrlMask)), 'c_Final', cVec(end), ...
        'c_Mean_DuringDrift', mean(cVec(durMask)), 'c_Mean_PostDrift', mean(cVec(postMask)), ...
        'Veh_Ed_RMS_m', sqrt(mean(S.spacing_error(ctrlMask, ek(1)).^2)), ...
        'Veh_Ev_RMS_mps', sqrt(mean(S.velocity_error(ctrlMask, ek(1)).^2))));
end
end

function rec = extract_first_failure_record(label, matFile)
S = load(matFile);
P = S.Position;
gaps = [S.x0(:) - P(:, 1), P(:, 1:end-1) - P(:, 2:end)];
ctrlSteps = 2:S.Num_step;

[kSafeE, vSafeE] = find_first_2d(S.clga_results.safety_status_hist(ctrlSteps, :) == "proven_empty", ctrlSteps);
[kDMin,  vDMin]  = find_first_2d(gaps(ctrlSteps, :) < S.clga_options.dMin, ctrlSteps);
[kSolvF, vSolvF] = find_first_2d(~S.solver_hist.solver_solution_ok(ctrlSteps, :), ctrlSteps);
[kFallb, vFallb] = find_first_2d(logical(S.fallback_used(ctrlSteps, :)), ctrlSteps);
[kColl,  vColl]  = find_first_2d(gaps(ctrlSteps, :) <= 0, ctrlSteps);

[minGap, linIdx] = min(gaps(:));
[kMinGap, vMinGap] = ind2sub(size(gaps), linIdx);

rec = struct( ...
    'Label', string(label), 'Topology', string(S.topology), ...
    'Collision', any(gaps <= 0, 'all'), ...
    'MinSpacing_m', minGap, 'MinSpacingStep', kMinGap, 'MinSpacingVeh', vMinGap, ...
    'FirstProvenEmpty_Step', kSafeE, 'FirstProvenEmpty_Time_s', (kSafeE - 1) * S.Ts, 'FirstProvenEmpty_Veh', vSafeE, ...
    'FirstBelowDMin_Step', kDMin, 'FirstBelowDMin_Time_s', (kDMin - 1) * S.Ts, 'FirstBelowDMin_Veh', vDMin, ...
    'FirstSolverFail_Step', kSolvF, 'FirstSolverFail_Time_s', (kSolvF - 1) * S.Ts, 'FirstSolverFail_Veh', vSolvF, ...
    'FirstFallback_Step', kFallb, 'FirstFallback_Time_s', (kFallb - 1) * S.Ts, 'FirstFallback_Veh', vFallb, ...
    'FirstCollision_Step', kColl, 'FirstCollision_Time_s', (kColl - 1) * S.Ts, 'FirstCollision_Veh', vColl, ...
    'TotalSolverFail', sum(~S.solver_hist.solver_solution_ok(ctrlSteps, :), 'all'), ...
    'TotalFallback', sum(S.fallback_used(ctrlSteps, :), 'all'), ...
    'TotalProvenEmpty', sum(S.clga_results.safety_status_hist(ctrlSteps, :) == "proven_empty", 'all'), ...
    'MatFile', string(matFile));
end

function run_r8_tpf_revocation(rootOut, paramFile, mode)
[opts, ~, scenario] = build_r6_original_formula_config();
opts.terminalBlendAlpha = 1.0;
opts.enableGradient = false;  % Fixed authorization in both matched arms
opts.fallbackTimeHeadway = 0.8 * double(endsWith(mode, "_H08"));
isGateCase = contains(mode, "_GATE_") || mode == "R9_CTH_RECOVERY";
if isGateCase
    opts.forceCloseCommGateIntervals = [4.0, 8.0];
else
    opts.initialAuthorization = 0.0;
end
if startsWith(mode, "R9_CTH_")
    opts.fallbackTimeHeadway = 0.8;
    opts.fallbackCTHActivationMode = "degraded_communication";
    if isGateCase
        opts.fallbackCTHRampTime = 0.8;
    end
    if mode == "R9_CTH_STRESS"
        opts.leaderProfileOverride = "hard_braking";
        opts.occlusionSchedule = struct('receiver', 8, 'sender', 7, 't_start', 3.5, 't_end', 4.5);
        opts.plantDisturbAccel = zeros(181, 1);
        opts.plantDisturbAccel(60:80) = 0.05;
        opts.egoDisturbAccelMax = 0.05;
    end
end

outDir = fullfile(rootOut, 'revocation');
tag = "N20_TPF_" + mode;
diag = struct('enable_terminal_specific_admission', true, ...
    'terminal_admission_mode', "direct_evidence", 'allow_non20', true, 'tpf_reference_mode', "zheng");
timer = tic;
matFile = dispatch_sim("TPF", scenario, outDir, char(tag), paramFile, diag, opts);
metrics = SummarizeCLGAExperimentMetrics(matFile, tag, toc(timer));
failure = extract_first_failure_record(tag, matFile);
S = load(matFile, 'Ts', 'Num_step', 'clga_results');
cr = S.clga_results;
ctrl = 2:S.Num_step;
t = (ctrl - 1) * S.Ts;
gates = cr.gate_hist(ctrl, :, :);
wRun = cr.w_run_hist(ctrl, :, :);
wTer = cr.w_ter_hist(ctrl, :, :);
metrics.Headway_s = opts.fallbackTimeHeadway;
metrics.HeadwayActivationMode = opts.fallbackCTHActivationMode;
metrics.InitialAuthorization = opts.initialAuthorization;
metrics.Mechanism = "zero_dose";
metrics.OpenGateSamplesDuringOutage = NaN;
metrics.OpenGateSamplesAfterOutage = NaN;
metrics.MinSpacingAfterOutage_m = NaN;
if isGateCase
    iv = opts.forceCloseCommGateIntervals;
    outage = t >= iv(1) & t < iv(2);
    after = t >= iv(2);
    metrics.Mechanism = "timed_gate_outage";
    metrics.OpenGateSamplesDuringOutage = nnz(gates(outage, :, :) == 1);
    metrics.OpenGateSamplesAfterOutage = nnz(gates(after, :, :) == 1);
    P = load(matFile, 'x0', 'Position');
    pos = P.Position(ctrl(after), :);
    leaderPos = P.x0(ctrl(after));
    metrics.MinSpacingAfterOutage_m = min(-diff([leaderPos(:), pos], 1, 2), [], 'all');
else
    outage = true(size(t));
end
hTarget = cr.h_fb_target_hist(ctrl, 2:end);
hApplied = cr.h_fb_eff_hist(ctrl, 2:end);
metrics.CTHTargetActiveVehSteps = nnz(hTarget > 0);
metrics.MinEffectiveHeadwayDuringRevocation_s = min(hApplied(outage, :), [], 'all');
metrics.MaxEffectiveHeadwayAtEnd_s = max(hApplied(end, :), [], 'all');
metrics.MaxRunningWeightRevoked = max(abs(wRun(outage, :, :)), [], 'all', 'omitnan');
metrics.MaxTerminalWeightRevoked = max(abs(wTer(outage, :, :)), [], 'all', 'omitnan');
writetable(struct2table(metrics), fullfile(outDir, tag + "_Metrics.csv"));
writetable(struct2table(failure), fullfile(outDir, tag + "_FirstFailure.csv"));
fprintf('[%s] collision=%d minimumSpacing=%.4f fallback=%d\n', ...
    mode, failure.Collision, failure.MinSpacing_m, failure.TotalFallback);
end

function run_r10_fallback_case(rootOut, paramFile, topology, caseName)
[opts, ~, scenario] = build_r6_original_formula_config();
opts.enableGradient = false;
opts.enableUpdate = false;
opts.terminalBlendAlpha = 1;
opts.initialAuthorization = 0;
if caseName ~= "H0"
    opts.fallbackTimeHeadway = 0.8;
    opts.fallbackCTHActivationMode = "degraded_communication";
end
if caseName == "RECOVERY"
    opts.initialAuthorization = 0.5;
    opts.forceCloseCommGateIntervals = [4, 8];
    opts.fallbackCTHRampTime = 0.8;
elseif any(caseName == ["STRESS", "DYNAMIC"])
    opts.leaderProfileOverride = "hard_braking";
    opts.occlusionSchedule = struct('receiver', 8, 'sender', 7, 't_start', 3.5, 't_end', 4.5);
    opts.plantDisturbAccel = zeros(181, 1);
    opts.plantDisturbAccel(60:80) = 0.05;
    opts.egoDisturbAccelMax = 0.05;
    if caseName == "DYNAMIC"
        opts.initialAuthorization = 0.5;
        opts.enableGradient = true;
        opts.enableUpdate = true;
    end
end
outDir = fullfile(rootOut, 'r10_fallback_checks');
if ~isfolder(outDir), mkdir(outDir); end
tag = "N20_" + topology + "_R10_" + caseName;
diag = struct('enable_terminal_specific_admission', true, ...
    'terminal_admission_mode', "direct_evidence", 'allow_non20', true, 'tpf_reference_mode', "zheng");
timer = tic;
matFile = dispatch_sim(topology, scenario, outDir, char(tag), paramFile, diag, opts);
metrics = SummarizeCLGAExperimentMetrics(matFile, tag, toc(timer));
metrics.Case = caseName;
metrics.GradientEnabled = opts.enableGradient;
metrics.UpdateEnabled = opts.enableUpdate;
metrics.Headway_s = opts.fallbackTimeHeadway;
metrics.HeadwayActivationMode = opts.fallbackCTHActivationMode;
failure = extract_first_failure_record(tag, matFile);
writetable(struct2table(metrics), fullfile(outDir, tag + "_Metrics.csv"));
writetable(struct2table(failure), fullfile(outDir, tag + "_FirstFailure.csv"));
fprintf('[%s] collision=%d minimumSpacing=%.4f fallback=%d\n', ...
    tag, failure.Collision, failure.MinSpacing_m, failure.TotalFallback);
end

function [kFirst, vFirst] = find_first_2d(maskSub, stepVec)
kFirst = NaN; vFirst = NaN;
for r = 1:size(maskSub, 1)
    vIdx = find(maskSub(r, :), 1, 'first');
    if ~isempty(vIdx)
        kFirst = stepVec(r);
        vFirst = vIdx;
        return
    end
end
end

% =========================================================================
% Round 7 Phase A (Steps 1-3): Patch Counterexamples, Positive Cases & Lock
% =========================================================================
function run_r7_steps1_to_3_patch_lock(rootOut, projectRoot, param15File, param20File, paramMeta)
outDir = fullfile(rootOut, 'r7_step1_2_3_patches');

% --- Step 1A: Simulation entrypoint & standalone FilterCLGAInput counterexamples ---
badSpecs = { ...
    "[NaN,0]",   [NaN, 0]; ...
    "[Inf,0]",   [Inf, 0]; ...
    "[0,NaN]",   [0, NaN]; ...
    "[-0.05,0]", [-0.05, 0]; ...
    "scalar_0.1", 0.1};

P15 = load(param15File);
step1InvalidRows = [];

% Record exact reproduced 15-veh 8-step (105 control veh-steps) counterexample before vs after fix:
%   1) Simulation entrypoint (validateDisturbanceEnvelope = true & false)
for vde = [true, false]
    for b = 1:size(badSpecs, 1)
        bLabel = badSpecs{b, 1};
        bVal   = badSpecs{b, 2};
        optsBad = struct('enabled', true, 'enableSafetyFilter', true, ...
            'validateDisturbanceEnvelope', vde, ...
            'radarSeed', 202601, 'radarNoiseStd', [0.2, 0.0], ...
            'radarErrorBound', bVal, 'Num_step_override', 8);
        intercepted = false; errId = ""; errMsg = "";
        try
            SimulateTPF(struct('attack_type', "none"), outDir, 'r7_should_not_run', ...
                false, "proposed", true, param15File, [], struct('tpf_reference_mode', "zheng"), optsBad);
        catch ME
            intercepted = strcmp(ME.identifier, 'CLGA:InvalidRadarErrorBound');
            errId  = string(ME.identifier);
            errMsg = string(ME.message);
        end
        assert(intercepted, 'Step 1 sim entrypoint failed to intercept %s (vde=%d)!', bLabel, vde);
        step1InvalidRows = append_row(step1InvalidRows, struct( ...
            'CallPath', sprintf('SimEntrypoint_vde%d', vde), ...
            'InputErrorBound', bLabel, ...
            'CheckedVehSteps', 105, ...
            'BeforeFix_ProvenNonEmptyCnt', ternary_num(b == 1, 105, NaN), ...
            'AfterFix_InterceptedPreLoop', intercepted, ...
            'ErrorID', errId, ...
            'AfterFix_ProvenNonEmptyCnt', 0, ...
            'AfterFix_SafetyStatus', "blocked_pre_loop", ...
            'AfterFix_Mode', "blocked_pre_loop", ...
            'AfterFix_CertFailReason', errMsg));
    end
end

%   2) Direct standalone FilterCLGAInput calls across all 105 (7 steps x 15 veh) states
baseOpts = CLGADefaultOptions(struct('enabled', true, 'enableSafetyFilter', true, 'radarErrorBound', [0.1, 0.05]));
for modeIdx = 1:2 % 1 = explicit leadObs.errorBound invalid; 2 = omitted leadObs.errorBound + corrupted clgaOpts.radarErrorBound
    for b = 1:2 % [NaN,0] and [Inf,0]
        bLabel = badSpecs{b, 1};
        bVal   = badSpecs{b, 2};
        cntNonEmpty = 0;
        cntUnproven = 0;
        lastStatus = ""; lastMode = ""; lastReason = "";
        for stepK = 2:8
            for veh = 1:15
                VT = [P15.Mass(veh), P15.R(veh), P15.g, P15.f, P15.Eta, P15.Ca(veh), P15.Tao(veh)];
                lb1 = P15.Torquebound(veh, 1); ub1 = P15.Torquebound(veh, 2);
                hEq = (VT(2) / VT(5)) * (VT(6) * 20.0^2 + VT(1) * VT(3) * VT(4));
                X0 = [-veh * 20.0 + (stepK - 2) * 2.0, 20.0, hEq];
                lType = "vehicle"; if veh == 1, lType = "leader_v0"; end
                if modeIdx == 1
                    leadIn = struct('available', true, 'pos_obs', X0(1) + 20.0, 'vel_obs', 20.0, ...
                        'errorBound', bVal, 'leadType', lType);
                    optsIn = baseOpts;
                    callTag = "Standalone_FilterCLGAInput_ExplicitLeadBound";
                else
                    leadIn = struct('available', true, 'pos_obs', X0(1) + 20.0, 'vel_obs', 20.0, 'leadType', lType);
                    optsIn = baseOpts;
                    optsIn.radarErrorBound = bVal;
                    callTag = "Standalone_FilterCLGAInput_CorruptedOptsBound";
                end
                sf = FilterCLGAInput(hEq, X0, VT, 0.1, lb1, ub1, leadIn, optsIn);
                if sf.safetyStatus == "proven_nonempty", cntNonEmpty = cntNonEmpty + 1; end
                if sf.safetyStatus == "unproven_within_budget", cntUnproven = cntUnproven + 1; end
                lastStatus = sf.safetyStatus;
                lastMode   = sf.mode;
                lastReason = sf.certificationFailureReason;
            end
        end
        assert(cntNonEmpty == 0 && cntUnproven == 105, 'Standalone FilterCLGAInput leaked proven_nonempty on %s!', bLabel);
        step1InvalidRows = append_row(step1InvalidRows, struct( ...
            'CallPath', callTag, ...
            'InputErrorBound', bLabel, ...
            'CheckedVehSteps', 105, ...
            'BeforeFix_ProvenNonEmptyCnt', ternary_num(b == 1, 105, NaN), ...
            'AfterFix_InterceptedPreLoop', false, ...
            'ErrorID', "", ...
            'AfterFix_ProvenNonEmptyCnt', cntNonEmpty, ...
            'AfterFix_SafetyStatus', lastStatus, ...
            'AfterFix_Mode', lastMode, ...
            'AfterFix_CertFailReason', lastReason));
    end
end
writetable(struct2table(step1InvalidRows), fullfile(outDir, 'Step1_InvalidRadarBound_Audit.csv'));

% --- Step 1B: Valid zero-bound & valid nonzero bounded-noise full-horizon coverage ---
occSched = [ ...
    struct('receiver', 8,  'sender', 7,  't_start', 3.5, 't_end', 4.5); ...
    struct('receiver', 16, 'sender', 15, 't_start', 8.0, 't_end', 9.0)];
occSched15 = struct('receiver', 8, 'sender', 7, 't_start', 3.5, 't_end', 4.5);
[origCfg, ~, scenNoAttack] = build_r6_original_formula_config();
origCfg.enableUpdate = false;
origCfg.enableGradient = false;

validSpecs = { ...
    "ValidZeroBound_N15_TPF_HardBrake",     "TPF",  param15File, 60,  occSched15, "unbounded_gaussian", [0.0, 0.0],   [Inf, Inf],   [0.0, 0.0]; ...
    "ValidBoundedNoise_N15_TPF_HardBrake",  "TPF",  param15File, 60,  occSched15, "clipped_gaussian",   [0.05, 0.02], [0.12, 0.05], [0.15, 0.06]; ...
    "ValidZeroBound_N20_TPLF_HardBrake",    "TPLF", param20File, 181, occSched,   "unbounded_gaussian", [0.0, 0.0],   [Inf, Inf],   [0.0, 0.0]; ...
    "ValidBoundedNoise_N20_TPLF_HardBrake", "TPLF", param20File, 181, occSched,   "clipped_gaussian",   [0.05, 0.02], [0.12, 0.05], [0.15, 0.06]};

step1ValidRows = [];
for v = 1:size(validSpecs, 1)
    lbl   = validSpecs{v, 1};
    topo  = validSpecs{v, 2};
    pFile = validSpecs{v, 3};
    nSt   = validSpecs{v, 4};
    occS  = validSpecs{v, 5};
    nMode = validSpecs{v, 6};
    nStd  = validSpecs{v, 7};
    nClip = validSpecs{v, 8};
    eBnd  = validSpecs{v, 9};

    oV = origCfg;
    oV.leaderProfileOverride = "hard_braking";
    oV.Num_step_override = nSt;
    oV.occlusionSchedule = occS;
    oV.radarNoiseMode  = nMode;
    oV.radarNoiseStd   = nStd;
    oV.radarNoiseClip  = nClip;
    oV.radarErrorBound = eBnd;

    ld = struct('allow_non20', true);
    if topo == "TPF", ld.tpf_reference_mode = "zheng"; end
    t0 = tic;
    mPath = dispatch_sim(topo, scenNoAttack, outDir, char(lbl), pFile, ld, oV);
    rw = SummarizeCLGAExperimentMetrics(mPath, char(lbl), toc(t0));
    Sv = load(mPath);
    rn = Sv.clga_results.radar_noise_audit;
    assert(rw.EnvCov_CheckedV0 > 0 && rw.EnvCov_CheckedOrd > 0 && ...
           rw.EnvCov_ViolV0 == 0 && rw.EnvCov_ViolOrd == 0, ...
           'Step 1 valid coverage failed on %s!', lbl);
    step1ValidRows = append_row(step1ValidRows, struct( ...
        'Label', lbl, 'Topology', topo, 'Num_veh', Sv.Num_veh, 'Num_step', Sv.Num_step, ...
        'NoiseMode', string(rn.mode), 'RadarSeed', rn.seed, ...
        'NoiseStd_Pos_m', rn.radarNoiseStd(1), 'NoiseStd_Vel_mps', rn.radarNoiseStd(2), ...
        'DeclBound_Pos_m', rn.declaredErrorBound(1), 'DeclBound_Vel_mps', rn.declaredErrorBound(2), ...
        'MaxInjAbsPosErr_m', rn.maxInjectedAbsPosErr_m, 'MaxInjAbsVelErr_mps', rn.maxInjectedAbsVelErr_mps, ...
        'SafeCnt_ProvenNonEmpty', rw.SafeCnt_ProvenNonEmpty, ...
        'SafeCnt_UnprovenBudget', rw.SafeCnt_UnprovenBudget, ...
        'V0_CheckedHorizons', rw.EnvCov_CheckedV0, 'V0_Violations', rw.EnvCov_ViolV0, 'V0_NoObsSteps', rw.SafeCnt_NoLeadObs_V0, ...
        'Ord_CheckedHorizons', rw.EnvCov_CheckedOrd, 'Ord_Violations', rw.EnvCov_ViolOrd, 'Ord_NoObsSteps', rw.SafeCnt_NoLeadObs_Ord, ...
        'MinSpacing_m', rw.MinSpacing_m, 'Collision', rw.Collision, 'MatFile', string(mPath)));
end
writetable(struct2table(step1ValidRows), fullfile(outDir, 'Step1_ValidRadarNoise_CoverageAudit.csv'));

% --- Step 2: Missing disturbance freeze & 3-source classification + Step 62 check ---
r6DynMat = fullfile(projectRoot, 'results_clga_v25', 'round6_20261201', ...
    'original_h0_closed_loop', 'N20_TPF_OrigH0_SlowDrift_Dynamic.mat');
r5DistMat = fullfile(projectRoot, 'results_clga_v25', 'round5_20261130', ...
    'disturb_aligned', 'N20_TPLF_Occlusion_Brake_Disturb_R5.mat');
r6DistMat = fullfile(projectRoot, 'results_clga_v25', 'round6_20261201', ...
    'step2_disturb_replay', 'N20_TPLF_Occlusion_Brake_Disturb_R6.mat');

SR6Dyn  = load(r6DynMat);
SR5Dist = load(r5DistMat);
SR6Dist = load(r6DistMat);

w3_1 = SR6Dyn.clga_results.window_records{3}{1};
ex3Stripped   = rmfield(w3_1.exogTape, {'plantDisturbAccel', 'plantDisturbSource'});
opts3Stripped = rmfield(SR6Dyn.clga_options, 'plantDisturbAccel');

rep2_CE      = ReplayCLGAWindow(w3_1.snapshot, ex3Stripped, w3_1.cBefore, opts3Stripped, struct('applyUpdate', true));
rep2_NoCfgEmpty = ReplayCLGAWindow(w3_1.snapshot, ex3Stripped, w3_1.cBefore, [], struct('applyUpdate', true));
rep2_NoCfgPart  = ReplayCLGAWindow(w3_1.snapshot, ex3Stripped, w3_1.cBefore, struct('enableUpdate', true), struct('applyUpdate', true));
rep2_ZeroCfg = ReplayCLGAWindow(w3_1.snapshot, ex3Stripped, w3_1.cBefore, SR6Dyn.clga_options, struct('applyUpdate', true));
rep2_R6Direct= ReplayCLGAWindow(w3_1.snapshot, w3_1.exogTape, w3_1.cBefore, opts3Stripped, struct('applyUpdate', true));

wR5_2 = SR5Dist.clga_results.window_records{2}{2}; % W02 (12..21, zero disturb in vector)
wR5_7 = SR5Dist.clga_results.window_records{2}{7}; % W07 (62..71, 0.05 m/s^2 disturb in vector)
wR6_7 = SR6Dist.clga_results.window_records{2}{7}; % W07 (62..71, 0.05 m/s^2 in exogTape)
rep2_R5W2 = ReplayCLGAWindow(wR5_2.snapshot, wR5_2.exogTape, wR5_2.cBefore, SR5Dist.clga_options, struct('applyUpdate', true));
rep2_R5W7 = ReplayCLGAWindow(wR5_7.snapshot, wR5_7.exogTape, wR5_7.cBefore, SR5Dist.clga_options, struct('applyUpdate', true));
rep2_R6W7 = ReplayCLGAWindow(wR6_7.snapshot, wR6_7.exogTape, wR6_7.cBefore, rmfield(SR6Dist.clga_options, 'plantDisturbAccel'), struct('applyUpdate', true));

repCases = { ...
    "1_Counterexample_R6_Veh3Win1_Stripped",           rep2_CE,         "[0.493121 0.499379]"; ...
    "2a_OldArchiveMissing_CallerOmittedEmptyOpts",     rep2_NoCfgEmpty, "[0.493121 0.499379]"; ...
    "2b_OldArchiveMissing_CallerPartialOptsNoDisturb", rep2_NoCfgPart,  "[0.493121 0.499379]"; ...
    "3_ExplicitZeroDisturb_SavedConfigScalar",         rep2_ZeroCfg,    "[0.493121 0.499379]"; ...
    "4_R6NewArchive_DirectPerStepExogTape_Veh3Win1",   rep2_R6Direct,   "[0.493121 0.499379]"; ...
    "5a_R5LegacyArchive_ConfigVector_W02_Zero",        rep2_R5W2,       mat2str(round(wR5_2.cAfter, 6)); ...
    "5b_R5LegacyArchive_ConfigVector_W07_Step62",      rep2_R5W7,       mat2str(round(wR5_7.cAfter, 6)); ...
    "6_R6NewArchive_DirectPerStepExogTape_W07_Step62", rep2_R6W7,       mat2str(round(wR6_7.cAfter, 6))};

step2Rows = [];
for k = 1:size(repCases, 1)
    cName = repCases{k, 1};
    rp    = repCases{k, 2};
    befStr = repCases{k, 3};
    step2Rows = append_row(step2Rows, struct( ...
        'Case', cName, ...
        'DisturbanceVerificationStatus', rp.disturbanceVerificationStatus, ...
        'SourceCategory', strjoin(rp.disturbanceSourceCategories, "+"), ...
        'RecoverySource', strjoin(rp.disturbanceRecoverySources, "+"), ...
        'DiagnosticCondLoss', rp.conditionalLoss, ...
        'EdgeGradValid', string(mat2str(double(rp.edgeGradValid))), ...
        'cBefore', string(mat2str(round(rp.cBefore, 6))), ...
        'BeforeFix_cAfter', string(befStr), ...
        'AfterFix_cAfter', string(mat2str(round(rp.cAfter, 6))), ...
        'MaxAbsAuthChange', max(abs(rp.cAfter - rp.cBefore)), ...
        'UpdatedEdgeCount', rp.updateInfo.updatedEdgeCount, ...
        'FrozenReason', strjoin(rp.updateInfo.frozenReason, "|")));
end
assert(rep2_CE.disturbanceVerificationStatus == "pending_verification_unknown_disturbance" && ...
       all(~rep2_CE.edgeGradValid) && max(abs(rep2_CE.cAfter - rep2_CE.cBefore)) == 0 && ...
       rep2_CE.updateInfo.updatedEdgeCount == 0, 'Step 2 counterexample freeze failed!');
writetable(struct2table(step2Rows), fullfile(outDir, 'Step2_DisturbanceProvenance_And_FreezeAudit.csv'));

% Re-verify TPLF Veh 2 Step 62 field-by-field across R5 (config recovery) & R6 (exogTape)
step62CheckRows = [];
for sIdx = 1:2
    if sIdx == 1
        aTag = "R5_LegacyConfigVectorRecovery"; Suse = SR5Dist; rp = rep2_R5W7;
    else
        aTag = "R6_DirectExogTapeScalar";       Suse = SR6Dist; rp = rep2_R6W7;
    end
    st1 = rp.nominalBranch.stepRecs{1};
    df1 = rp.nominalBranch.diffRecs{1};
    onYStar = squeeze(Suse.applied_terminal_target_hist(62, 2, 1:2))';
    row62 = struct( ...
        'ArchiveCase', aTag, ...
        'SourceCategory', strjoin(rp.disturbanceSourceCategories, "+"), ...
        'RecoverySource', strjoin(rp.disturbanceRecoverySources, "+"), ...
        'Disturb_mps2', rp.nominalBranch.plantDisturbHist(1), ...
        'Online_uApplied_Nm', Suse.clga_results.uApplied_hist(62, 2), ...
        'Replay_uApplied_Nm', st1.uApplied, ...
        'AbsDiff_uApplied', abs(st1.uApplied - Suse.clga_results.uApplied_hist(62, 2)), ...
        'Online_pNext_m', Suse.Postion(62, 2), 'Replay_pNext_m', st1.X_next(1), ...
        'Online_vNext_mps', Suse.Velocity(62, 2), 'Replay_vNext_mps', st1.X_next(2), ...
        'AbsDiff_vNext', abs(st1.X_next(2) - Suse.Velocity(62, 2)), ...
        'Online_yStarT_p', onYStar(1), 'Replay_yStarT_p', st1.proj.yStar_T(1), ...
        'Online_yStarT_v', onYStar(2), 'Replay_yStarT_v', st1.proj.yStar_T(2), ...
        'AbsDiff_yStarT_norm', norm(st1.proj.yStar_T - onYStar), ...
        'Online_Loss', Suse.clga_results.task_loss_hist(62, 2), 'Replay_Loss', df1.ell, ...
        'AbsDiff_Loss', abs(df1.ell - Suse.clga_results.task_loss_hist(62, 2)), ...
        'Online_rPred_mps', Suse.clga_results.r_pred_hist(62, 2), 'Replay_rPred_mps', df1.r_pred, ...
        'Online_GradValid', logical(Suse.clga_results.grad_valid_hist(62, 2)), ...
        'Replay_GradValid', all(df1.edgeGradValid));
    assert(row62.AbsDiff_uApplied <= 1e-12 && row62.AbsDiff_vNext <= 1e-12 && ...
           row62.AbsDiff_yStarT_norm <= 1e-12 && row62.AbsDiff_Loss <= 1e-12 && ...
           abs(row62.Replay_rPred_mps - 0.005) <= 1e-12 && ~row62.Online_GradValid && ~row62.Replay_GradValid, ...
           'Step 2 Step-62 check failed on %s!', aTag);
    step62CheckRows = append_row(step62CheckRows, row62);
end
writetable(struct2table(step62CheckRows), fullfile(outDir, 'Step2_Veh2_Step62_KnownDisturbCheck.csv'));

% --- Step 3: Legacy 11-field compatibility vs baseline_pre_change & round6_20261201 + R6 baseline lock ---
run_legacy_11field_regression(rootOut, projectRoot, param15File);
legDir = fullfile(rootOut, 'legacy_regression');
r6LegDir = fullfile(projectRoot, 'results_clga_v25', 'round6_20261201', 'legacy_regression');
fields11 = {'Postion', 'Position', 'Velocity', 'Torque', 'U', 'Cost', 'Exitflg', ...
    'lambda_run_history', 'lambda_term_history', 'applied_terminal_target_hist', 'fallback_used'};
r6Pairs = { ...
    'TPF',  fullfile(r6LegDir, 'TPF_Legacy_NoAttack_R2.mat'),  fullfile(legDir, 'TPF_Legacy_NoAttack_R2.mat'); ...
    'TPLF', fullfile(r6LegDir, 'TPLF_Legacy_NoAttack_R2.mat'), fullfile(legDir, 'TPLF_Legacy_NoAttack_R2.mat')};
tBase = readtable(fullfile(legDir, 'Legacy_11Field_Compatibility.csv'));
tBase.BaselineSource = repmat("baseline_pre_change", height(tBase), 1);
r6LegRows = [];
for p = 1:2
    Sb = load(r6Pairs{p, 2}); Sn = load(r6Pairs{p, 3});
    for ff = 1:numel(fields11)
        fn = fields11{ff};
        A = double(Sb.(fn)); B = double(Sn.(fn));
        nanMatch = isequal(isnan(A), isnan(B));
        mask = isfinite(A) & isfinite(B);
        mad = 0.0; if any(mask, 'all'), mad = max(abs(A(mask) - B(mask)), [], 'all'); end
        pass = nanMatch && (mad <= 1e-12);
        assert(pass, 'Step 3 legacy 11-field mismatch vs R6 on %s %s!', r6Pairs{p, 1}, fn);
        r6LegRows = append_row(r6LegRows, struct('Topology', string(r6Pairs{p, 1}), 'Field', string(fn), ...
            'NaNPatternMatch', nanMatch, 'MaxAbsDiff', mad, 'Pass', pass, 'BaselineSource', "round6_20261201"));
    end
end
writetable([tBase; struct2table(r6LegRows)], fullfile(legDir, 'Legacy_11Field_Compatibility_PreChange_And_R6.csv'));

% Record Step 3 code SHA-256 manifest & verify Round 6 read-only h=0 baseline files
r6AuditCsv = fullfile(projectRoot, 'results_clga_v25', 'round6_20261201', ...
    'original_h0_closed_loop', 'Step5_FallbackOnly_c0_h0_FirstFailureAudit.csv');
assert(isfile(r6AuditCsv), 'Missing R6 fallback-only audit CSV!');
tR6Fail = readtable(r6AuditCsv);

trackedFiles = { ...
    fullfile(projectRoot, 'Algorithm', 'CLGADefaultOptions.m'); ...
    fullfile(projectRoot, 'Algorithm', 'FilterCLGAInput.m'); ...
    fullfile(projectRoot, 'Algorithm', 'ReplayCLGAWindow.m'); ...
    fullfile(projectRoot, 'Simulation', 'SimulateCLGAPlatoonCore.m'); ...
    fullfile(projectRoot, 'tests', 'clga_v25', 'TestCLGAV25Round2Regressions.m'); ...
    fullfile(projectRoot, 'Simulation', 'RunCLGAV25Round2Experiments.m')};
codeRows = [];
for cf = 1:numel(trackedFiles)
    fp = trackedFiles{cf};
    dInfo = dir(fp);
    codeRows = append_row(codeRows, struct( ...
        'Stage', "Step3_PatchLock", ...
        'FilePath', string(fp), ...
        'Bytes', dInfo.bytes, ...
        'LastModified', string(dInfo.date), ...
        'SHA256', compute_file_sha256(fp)));
end
writetable(struct2table(codeRows), fullfile(outDir, 'Step3_CodeVersion_Manifest.csv'));
save(fullfile(outDir, 'Step3_PatchLock_Summary.mat'), ...
    'step1InvalidRows', 'step1ValidRows', 'step2Rows', 'step62CheckRows', 'codeRows', 'tR6Fail', 'paramMeta');
fprintf('\n[R7 Steps 1-3] Both security/replay patches & 44/44 legacy checks PASSED and locked in %s\n', outDir);
end

function pass = run_r7_step4_terminal_blending_validation(rootOut, projectRoot, param15File)
outDir = fullfile(rootOut, 'r7_step4_terminal_blend');
fixtureFile = fullfile(projectRoot, 'tests', 'clga_v25', 'fixtures', 'CLGAV25_RegressionWindows.mat');
fixture = load(fixtureFile, 'blendSamples');
snapshotRows = [];
for i = 1:numel(fixture.blendSamples)
    sample = fixture.blendSamples{i};
    archived = fullfile(projectRoot, 'results_clga_v25', sample.source);
    veh = sample.vehicle; step = sample.step;
    w = sample.window;
    idx = find([w.exogTape.step] == step, 1);
    assert(~isempty(idx), 'CLGA:TerminalBlendArchiveStepMissing', ...
        'Vehicle %d step %d is absent from the replay fixture.', veh, step);
    ex = w.exogTape(idx);
    original = ReplayCLGAWindow(w.snapshot, w.exogTape(1:idx), w.cBefore, sample.options);
    nominal = original.nominalBranch.stepRecs{idx};
    snap = w.snapshot;
    snap.startStep = step;
    snap.X0 = nominal.X0;
    snap.Xa = nominal.costSpec.Xa;
    snap.u0_warm = nominal.u0_warm;
    snap.uApplied_prev = nominal.uApplied_prev;
    if idx > 1
        prev = original.nominalBranch.stepRecs{idx-1};
        snap.trustState = prev.trustStateOut;
        snap.h_fb_prev = prev.ref.h_fb_eff;
        snap.cth_degraded_prev = prev.ref.cthTargetActive;
    end
    for alpha = [1, 0.5]
        opts = sample.options;
        opts.terminalBlendAlpha = alpha;
        branch = ReplayCLGAWindow(snap, ex, w.cBefore, opts);
        st = branch.nominalBranch.stepRecs{1};
        row = struct('SourceMat', string(archived), 'FixtureMat', string(fixtureFile), ...
            'Vehicle', veh, 'Step', step, 'Alpha', alpha, ...
            'AlphaEffective', st.termBlend.alpha_eff, 'BlendApplied', st.termBlend.blendApplied, ...
            'RawP_m', st.termBlend.y_raw(1), 'RawV_mps', st.termBlend.y_raw(2), ...
            'ShiftP_m', st.termBlend.y_shift(1), 'ShiftV_mps', st.termBlend.y_shift(2), ...
            'CandidateP_m', st.termBlend.y_in(1), 'CandidateV_mps', st.termBlend.y_in(2), ...
            'TerminalP_m', st.proj.yStar_T(1), 'TerminalV_mps', st.proj.yStar_T(2), ...
            'WitnessValid', st.proj.valid, 'ProjectionActive', st.proj.projectionActive, ...
            'TerminalEqResidual', st.proj.residuals.eq, 'SolveOK', st.solveOk, ...
            'SafetyStatus', st.safety.safetyStatus, 'UApplied_Nm', st.uApplied, 'ArchiveU_Nm', sample.archiveU, ...
            'DisturbanceVerified', branch.disturbanceVerified);
        snapshotRows = append_row(snapshotRows, row);
    end
end
snapshotTable = struct2table(snapshotRows);
writetable(snapshotTable, fullfile(outDir, 'FixedSnapshots_32_96.csv'));

% Establish nonzero shifted memory before the active terminal projection pulse.
scenario = struct('attack_type', "data_bias", 'attack_edges', [3 1], ...
    'attack_starts', 0.1, 'attack_ends', 1.2, 'attack_type_by_edge', "data_bias", ...
    'attack_pulses', struct('start_time', [0.1 0.4], 'end_time', [0.4 1.2], ...
        'data_scale', [0.4 16.0], 'physics_scale', [1 1], 'attack_type', ["data_bias" "data_bias"]), ...
    'half_open_attack_intervals', true);
opts = struct('enabled', true, 'enableUpdate', false, 'initialAuthorization', 0.5, ...
    'terminalBlendAlpha', 0.5, 'fallbackTimeHeadway', 0.8, 'Qfb', diag([18 4]), ...
    'rhoSens', 0.8, 'windowLength', 6, 'minValidSamples', 3, 'Num_step_override', 9, ...
    'resetWindowOnModeChange', false, 'projFdEps', 1e-4, 'projectionMaxStarts', 6, ...
    'projectionLayer1EarlyStop', false, 'terminalDiffMode', "strict_forward_consistent", ...
    'mainOptimalityTol', 1e-9, 'mainConstraintTol', 1e-9);
mat = dispatch_sim("TPF", scenario, outDir, 'TPF_Blend_ActiveFD', param15File, struct('tpf_reference_mode',"zheng"), opts);
S = load(mat, 'clga_options', 'clga_results', 'U');
w = S.clga_results.window_records{3}{1};
r = ReplayCLGAWindow(w.snapshot, w.exogTape, w.cBefore, S.clga_options, ...
    struct('computeFD',true,'computeLayerBreakdown',true,'fdEpsList',[1e-3 1e-4 1e-5]));
steps = [w.exogTape.step];
replayError = max(abs(r.nominalBranch.uApplied_hist - S.U(steps,3)'), [], 'all');
shiftNorm = cellfun(@(d) norm(d.DyShift, 'fro'), r.nominalBranch.diffRecs);
active = cellfun(@(st) st.proj.projectionActive, r.nominalBranch.stepRecs);
writetable(table(steps(:), active(:), shiftNorm(:), ...
    'VariableNames', {'Step','ProjectionActive','ShiftedEndpointDirectionNorm'}), ...
    fullfile(outDir, 'ActiveProjectionMemory.csv'));
fdRows = [];
for m = 1:r.nIn
    e = r.fdReport.perEdge(m);
    for j = 1:numel(e.eps)
        row = struct('Receiver',e.edgeKey(1),'Sender',e.edgeKey(2),'Epsilon',e.eps(j), ...
            'Scheme',e.scheme(j),'KKT',r.q_KKT(m),'FD',e.qFD(j),'AbsError',e.absErr(j), ...
            'BranchChanged',e.branchChanged(j),'GradientValid',r.edgeGradValid(m));
        fdRows = append_row(fdRows,row);
    end
end
fdTable = struct2table(fdRows);
writetable(fdTable, fullfile(outDir, 'ActiveProjectionWindowFD.csv'));
middle = fdTable.Epsilon == 1e-4;
pass = all(snapshotTable.WitnessValid & snapshotTable.SolveOK & snapshotTable.DisturbanceVerified) && ...
    all(snapshotTable.BlendApplied(snapshotTable.Alpha == 0.5)) && ...
    all(~snapshotTable.BlendApplied(snapshotTable.Alpha == 1.0)) && ...
    replayError <= 1e-12 && r.disturbanceVerified && any(active & shiftNorm > 1e-6) && ...
    all(r.edgeGradValid) && all(fdTable.AbsError(middle) <= 5e-4);
save(fullfile(outDir, 'Step4_Summary.mat'), 'pass', 'snapshotTable', 'fdTable', ...
    'steps', 'shiftNorm', 'active', 'replayError');
fprintf('[R7_STEP4] snapshot rows=%d active nonzero steps=%d max middle FD error=%.6g pass=%d\n', ...
    height(snapshotTable), nnz(active & shiftNorm > 1e-6), max(fdTable.AbsError(middle)), pass);
end

function run_r7_step5_platoon_compare(rootOut, param20File, topoFilter)
gateFile = fullfile(rootOut, 'r7_step4_terminal_blend', 'Step4_Summary.mat');
assert(isfile(gateFile), 'CLGA:Round7Step4Required', 'Run a passing R7_STEP4 under this run ID first.');
gate = load(gateFile, 'pass');
assert(gate.pass, 'CLGA:Round7Step4GateNotMet', 'Terminal blend validation did not pass.');
outDir = fullfile(rootOut, 'r7_step5_platoon_compare');
[base, scenario] = build_r6_original_formula_config();
base.fallbackTimeHeadway = 0.8;
for topo = ["TPF", "TPLF"]
    if topoFilter ~= "ALL" && topoFilter ~= topo, continue; end
    diag = struct('enable_terminal_specific_admission', true, ...
        'terminal_admission_mode', "direct_evidence", 'allow_non20', true, 'tpf_reference_mode', "zheng");
    rows = [];
    for alpha = [1, 0.5]
        for update = [false, true]
            opts = base;
            opts.terminalBlendAlpha = alpha;
            opts.enableUpdate = update;
            tag = sprintf('N20_%s_Blend_A%02d_Update%d', char(topo), round(10*alpha), update);
            timer = tic;
            file = dispatch_sim(topo, scenario, outDir, tag, param20File, diag, opts);
            row = augment_r6_closedloop_row(SummarizeCLGAExperimentMetrics(file, tag, toc(timer)), file, "BlendComparison");
            row.BlendAlpha = alpha;
            row.EnableUpdate = update;
            rows = append_row(rows,row);
        end
    end
    writetable(struct2table(rows), fullfile(outDir, "TerminalBlend_Comparison_" + topo + ".csv"));
end
end

function hStr = compute_file_sha256(fp)
md = java.security.MessageDigest.getInstance('SHA-256');
fid = fopen(fp, 'rb');
raw = fread(fid, Inf, '*uint8');
fclose(fid);
md.update(raw);
dig = typecast(md.digest(), 'uint8');
hStr = lower(string(reshape(dec2hex(dig, 2)', 1, [])));
end

function v = ternary_num(cond, a, b)
if cond, v = a; else, v = b; end
end
