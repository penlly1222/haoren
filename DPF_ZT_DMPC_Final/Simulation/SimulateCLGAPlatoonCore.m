function [summary, result_path] = SimulateCLGAPlatoonCore( ...
    topology, scenario, output_dir, run_tag, verbose, ...
    parameter_file_override, Qs_v_override, diagnostic_override, clgaOptions)
% SimulateCLGAPlatoonCore Shared CLGA V2.5 platoon simulation runner for
% both TPF and TPLF topologies (dispatched from SimulateTPF / SimulateTPLFProposed).
%
% Implements synchronized packet buffering, explicit reception & 1D radar
% observation adapters (no truth leakage into controller), Modules A-C via
% StepCLGAVehicle, post-commit independent k+1 evaluation, Module E via
% DifferentiateCLGAStep, and per-vehicle window open/accumulate/settle
% lifecycle compatible with ReplayCLGAWindow.
%
% Preserves public MAT fields (Position/Postion, Velocity, Torque, U, Cost,
% Exitflg, spacing_error, velocity_error, lambda_run_history, etc.) while
% recording dedicated V2.5 fields (method, source_chain, clga_options,
% clga_results, window_records).

topology = upper(string(topology));
assert(ismember(topology, ["TPF", "TPLF"]), 'CLGA:InvalidTopology', ...
    'Topology must be TPF or TPLF.');

exp_dir = fileparts(mfilename('fullpath'));
project_root = fileparts(exp_dir);
SetupPaths();

% Load vehicle/scenario parameters (supports any Nveh, not restricted to 15)
parameter_file = char(parameter_file_override);
if isempty(parameter_file)
    parameter_file = fullfile(project_root, 'Parameters', 'PlatoonParameter_15veh_T18.mat');
end
assert(isfile(parameter_file), 'CLGA:MissingParameterFile', ...
    'Parameter file not found: %s', parameter_file);
P = load(parameter_file);
Num_veh  = double(P.Num_veh);
Num_step = double(P.Num_step);
Tim_step = double(P.Tim_step);
Time_sim = double(P.Time_sim);
Mass     = double(P.Mass(:)');
R_wheel  = double(P.R(:)');
g        = double(P.g);
f        = double(P.f);
Eta      = double(P.Eta);
Ca       = double(P.Ca(:)');
Tao      = double(P.Tao(:)');
Torquebound = double(P.Torquebound);
AccMin   = double(P.AccMin);
AccMax   = double(P.AccMax);
if isfield(P, 'seed')
    seed = P.seed;
else
    seed = [];
end
assert(numel(Mass) == Num_veh && numel(R_wheel) == Num_veh && ...
       numel(Ca) == Num_veh && numel(Tao) == Num_veh && ...
       isequal(size(Torquebound), [Num_veh, 2]), ...
       'CLGA:ParameterDimensionMismatch', ...
       'Mass/R/Ca/Tao length and Torquebound shape must match Num_veh=%d.', Num_veh);

scenario = normalize_clga_scenario(scenario);
Np = 20;
d  = 20;
if isstruct(clgaOptions) && isfield(clgaOptions, 'Np') && ~isempty(clgaOptions.Np)
    Np = double(clgaOptions.Np);
end
if isstruct(clgaOptions) && isfield(clgaOptions, 'd') && ~isempty(clgaOptions.d)
    d = double(clgaOptions.d);
end
if isstruct(clgaOptions) && isfield(clgaOptions, 'Num_step_override') && ~isempty(clgaOptions.Num_step_override)
    Num_step = min(Num_step, double(clgaOptions.Num_step_override));
    Time_sim = (Num_step - 1) * Tim_step;
end

% Calibrated TrustParameters + CLGA V2.5 options (kept cleanly separated)
trust_params = TrustParameters();
Qs = trust_params.Qs;
if isempty(Qs_v_override)
    Qs_v = trust_params.Qs_v;
else
    Qs_v = double(Qs_v_override);
    trust_params.Qs_v = Qs_v;
end
clgaOpts = CLGADefaultOptions(clgaOptions, trust_params, topology, Num_veh);

% Auto-populate fleet physics-derived predecessor safety envelope if not overridden
if ~isfield(clgaOpts, 'leadRollDecel') || isempty(clgaOpts.leadRollDecel)
    clgaOpts.leadRollDecel = g * f;
end
if ~isfield(clgaOpts, 'leadDragCoeffMax') || isempty(clgaOpts.leadDragCoeffMax)
    clgaOpts.leadDragCoeffMax = max(Ca(:) ./ Mass(:));
end

% Vehicle-bound sender trust parameters (applied uniformly for ANY Num_veh)
sender_parameters = cell(Num_veh, 1);
for sender = 1:Num_veh
    sender_parameters{sender} = BindVehicleTrustParameters(trust_params, ...
        Mass(sender), R_wheel(sender), Eta, Tao(sender), Torquebound(sender, :), AccMin, AccMax);
end

% Weights: Zheng TPF uses Q1/Q2=10I, Q3+=0; TPLF uses Q_i=10I for all i.
F_mat = repmat({10 * eye(2)}, 1, Num_veh);
G_mat = repmat({5  * eye(2)}, 1, Num_veh);
Q_mat = repmat({10 * eye(2)}, 1, Num_veh);
Rcost = ones(1, Num_veh);
G_mat{1} = zeros(2);
if topology == "TPF" && Num_veh >= 3
    Q_mat(3:end) = {zeros(2)};
end

% Leader profile V0 (supports override presets for hard braking / lifecycle scenarios)
[x0_ref, v0_ref, a0, x0, v0] = build_leader_profile(Num_step, Np, Tim_step, clgaOpts.leaderProfileOverride);

% Always validate leader trajectory dimensions & finiteness before entering closed loop
if numel(x0) < Num_step || numel(v0) < Num_step || numel(x0) ~= numel(v0) || ...
   numel(x0_ref) < Num_step + Np || numel(v0_ref) < Num_step + Np || numel(a0) < Num_step
    error('CLGA:InvalidLeaderProfileLength', ...
        ['Leader profile length mismatch: got numel(x0)=%d, numel(v0)=%d, numel(a0)=%d, ', ...
         'numel(x0_ref)=%d, numel(v0_ref)=%d; expected >= Num_step=%d (and ref >= Num_step+Np=%d).'], ...
        numel(x0), numel(v0), numel(a0), numel(x0_ref), numel(v0_ref), Num_step, Num_step + Np);
end
x0Chk = reshape(double(x0(1:Num_step)), [], 1);
v0Chk = reshape(double(v0(1:Num_step)), [], 1);
if any(~isfinite(x0Chk)) || any(~isfinite(v0Chk)) || any(~isfinite(x0_ref(1:Num_step+Np))) || ...
   any(~isfinite(v0_ref(1:Num_step+Np))) || any(~isfinite(a0(1:Num_step)))
    badIdx = find(~isfinite(x0Chk) | ~isfinite(v0Chk), 1, 'first');
    if isempty(badIdx), badIdx = 0; end
    error('CLGA:InvalidLeaderProfileValues', ...
        'Leader profile contains non-finite values (first invalid step in x0/v0: k=%d).', badIdx);
end

% Safety-filter V0 trajectory envelope validation:
% ALWAYS enforced before entering the closed loop whenever enableSafetyFilter=true
% (independent of optional validateDisturbanceEnvelope). Preserves caller x0/v0 verbatim.
if clgaOpts.enableSafetyFilter || clgaOpts.validateDisturbanceEnvelope
    v0Decels = diff(v0Chk) / Tim_step;
    firstBrakeViol = find(v0Decels < clgaOpts.v0WorstBrake - 1e-9, 1, 'first');
    if ~isempty(firstBrakeViol)
        [minV0Decel, worstBrakeStep] = min(v0Decels);
        error('CLGA:V0BrakeExceedsSafetyBound', ...
            ['V0 decel violates declared v0WorstBrake (%.6g m/s^2): first violation at k=%d (t=%.3fs -> %.3fs) ', ...
             'a0=%.6g m/s^2 (deficit=%.6g m/s^2; worst=%.6g m/s^2 at k=%d).'], ...
            clgaOpts.v0WorstBrake, firstBrakeViol, (firstBrakeViol - 1) * Tim_step, firstBrakeViol * Tim_step, ...
            v0Decels(firstBrakeViol), clgaOpts.v0WorstBrake - v0Decels(firstBrakeViol), minV0Decel, worstBrakeStep);
    end
    firstSpeedViol = find(v0Chk < clgaOpts.v0MinVelocity - 1e-9, 1, 'first');
    if ~isempty(firstSpeedViol)
        [minV0Val, worstSpeedStep] = min(v0Chk);
        error('CLGA:V0SpeedBelowSafetyBound', ...
            ['V0 speed violates declared v0MinVelocity (%.6g m/s): first violation at k=%d (t=%.3fs) ', ...
             'v0=%.6g m/s (deficit=%.6g m/s; worst=%.6g m/s at k=%d).'], ...
            clgaOpts.v0MinVelocity, firstSpeedViol, (firstSpeedViol - 1) * Tim_step, ...
            v0Chk(firstSpeedViol), clgaOpts.v0MinVelocity - v0Chk(firstSpeedViol), minV0Val, worstSpeedStep);
    end
    % One-step actual position lower-bound check matching FilterCLGAInput Forward-Euler V0 rollout:
    % x0(k+1) - x0(k) >= Ts * v0(k) - tol  (preserves caller-provided x0 untouched)
    dx0Actual = diff(x0Chk);
    dx0LowerBound = Tim_step * v0Chk(1:end-1);
    posDeficit = dx0LowerBound - dx0Actual;
    posTol = 1e-9;
    firstPosViol = find(posDeficit > posTol, 1, 'first');
    if ~isempty(firstPosViol)
        [maxPosDef, worstPosStep] = max(posDeficit);
        error('CLGA:V0PositionUpdateBelowSafetyBound', ...
            ['Leader x0 violates safety one-step position bound x0(k+1)-x0(k) >= Ts*v0(k)-tol: ', ...
             'first violation at k=%d (t=%.3fs -> %.3fs), actual dx=%.6f m < Ts*v0(k)=%.6f m ', ...
             '(deficit=%.6f m; worst deficit=%.6f m at k=%d).'], ...
            firstPosViol, (firstPosViol - 1) * Tim_step, firstPosViol * Tim_step, ...
            dx0Actual(firstPosViol), dx0LowerBound(firstPosViol), ...
            posDeficit(firstPosViol), maxPosDef, worstPosStep);
    end
end

% The simulated plant is known here: a safety certificate must never be
% issued under bounds contradicted by the configured disturbance or fleet.
% Validation remains optional only when the safety filter itself is disabled.
if clgaOpts.enableSafetyFilter || clgaOpts.validateDisturbanceEnvelope
    % VehicleDynamics has no velocity clamp. A finite predecessor floor
    % would otherwise be treated as a physical guarantee by the filter.
    if clgaOpts.enableSafetyFilter
        assert(isnumeric(clgaOpts.leadMinVelocity) && isreal(clgaOpts.leadMinVelocity) && ...
            isscalar(clgaOpts.leadMinVelocity) && isinf(clgaOpts.leadMinVelocity) && ...
            clgaOpts.leadMinVelocity < 0, 'CLGA:UnverifiedFleetVelocityFloor', ...
            'The simulated VehicleDynamics has no finite predecessor velocity floor.');
    end
    maxInjDisturb = max(double(clgaOpts.plantDisturbAccel(:)));
    minInjDisturb = min(double(clgaOpts.plantDisturbAccel(:)));
    assert(maxInjDisturb <= clgaOpts.egoDisturbAccelMax + 1e-12, ...
        'CLGA:DisturbanceExceedsSafetyBound', ...
        'Injected plantDisturbAccel (%.6g m/s^2) exceeds declared safety egoDisturbAccelMax (%.6g m/s^2).', ...
        maxInjDisturb, clgaOpts.egoDisturbAccelMax);
    assert(minInjDisturb >= clgaOpts.leadDisturbAccelMin - 1e-12, ...
        'CLGA:NegDisturbanceExceedsSafetyBound', ...
        'Injected plantDisturbAccel min (%.6g m/s^2) below declared leadDisturbAccelMin (%.6g m/s^2).', ...
        minInjDisturb, clgaOpts.leadDisturbAccelMin);
    minTorqueDecel = min(Eta .* Torquebound(:, 1) ./ (Mass(:) .* R_wheel(:)));
    assert(minTorqueDecel >= clgaOpts.leadWorstBrake - 1e-9, ...
        'CLGA:FleetBrakeExceedsSafetyBound', ...
        'Fleet worst torque decel (%.6g m/s^2) below declared leadWorstBrake (%.6g m/s^2).', ...
        minTorqueDecel, clgaOpts.leadWorstBrake);
    assert(clgaOpts.leadRollDecel >= g * f - 1e-12, ...
        'CLGA:FleetRollExceedsSafetyBound', ...
        'Fleet rolling deceleration (%.6g m/s^2) exceeds declared leadRollDecel (%.6g m/s^2).', ...
        g * f, clgaOpts.leadRollDecel);
    maxDrag = max(Ca(:) ./ Mass(:));
    assert(clgaOpts.leadDragCoeffMax >= maxDrag - 1e-12, ...
        'CLGA:FleetDragExceedsSafetyBound', ...
        'Fleet maximum drag coefficient (%.6g 1/m) exceeds declared leadDragCoeffMax (%.6g 1/m).', ...
        maxDrag, clgaOpts.leadDragCoeffMax);
end

% Plant & public MAT histories
Postion  = zeros(Num_step, Num_veh);
Velocity = zeros(Num_step, Num_veh);
Torque   = zeros(Num_step, Num_veh);
U        = zeros(Num_step, Num_veh); % Actual executed torque command uApplied
Cost     = NaN(Num_step, Num_veh);
Exitflg  = NaN(Num_step, Num_veh);
fallback_used = false(Num_step, Num_veh);

for veh = 1:Num_veh
    Postion(1, veh)  = x0(1) - veh * d;
    Velocity(1, veh) = 20;
    Torque(1, veh)   = (Mass(veh) * g * f + Ca(veh) * Velocity(1, veh)^2) * R_wheel(veh) / Eta;
end

% Initial assumed trajectories & synchronized broadcast availability buffer
Pa = zeros(Np + 1, Num_veh);
Va = zeros(Np + 1, Num_veh);
ua = zeros(Np, Num_veh);
Pa_next = zeros(Np + 1, Num_veh);
Va_next = zeros(Np + 1, Num_veh);
broadcastValidBuf = true(1, Num_veh);
broadcastValidNext = true(1, Num_veh);

for veh = 1:Num_veh
    ua(:, veh) = Torque(1, veh);
    Pa(1, veh) = Postion(1, veh);
    Va(1, veh) = Velocity(1, veh);
    Ta = Torque(1, veh);
    for k = 1:Np
        [Pa(k+1, veh), Va(k+1, veh), Ta] = VehicleDynamics( ...
            ua(k, veh), Tim_step, Pa(k, veh), Va(k, veh), Ta, ...
            Mass(veh), R_wheel(veh), g, f, Eta, Ca(veh), Tao(veh));
    end
end

% Topology edges (receiver, sender)
neighborsByVeh = cell(Num_veh, 1);
topology_edges = zeros(0, 2);
for veh = 1:Num_veh
    if veh == 1
        neighborsByVeh{veh} = zeros(1, 0);
    elseif veh == 2
        neighborsByVeh{veh} = 1;
        topology_edges(end+1, :) = [2, 1]; %#ok<AGROW>
    else
        neighborsByVeh{veh} = [veh - 1, veh - 2];
        topology_edges(end+1, :) = [veh, veh - 1]; %#ok<AGROW>
        topology_edges(end+1, :) = [veh, veh - 2]; %#ok<AGROW>
    end
end

% Pre-generate deterministic 1D radar noise realizations (Num_step x Num_veh x 2)
% Noise is tied to (step, receiver) for independent observation of immediate predecessor.
rngStream = RandStream('mt19937ar', 'Seed', clgaOpts.radarSeed);
noiseClip = abs(reshape(double(clgaOpts.radarNoiseClip), 1, 2));
if clgaOpts.radarNoiseMode == "uniform_bounded"
    hwP = noiseClip(1); if ~isfinite(hwP), hwP = abs(double(clgaOpts.radarNoiseStd(1))); end
    hwV = noiseClip(2); if ~isfinite(hwV), hwV = abs(double(clgaOpts.radarNoiseStd(2))); end
    radarNoiseP = hwP * (2 * rand(rngStream, Num_step, Num_veh) - 1);
    radarNoiseV = hwV * (2 * rand(rngStream, Num_step, Num_veh) - 1);
else
    radarNoiseP = clgaOpts.radarNoiseStd(1) * randn(rngStream, Num_step, Num_veh);
    radarNoiseV = clgaOpts.radarNoiseStd(2) * randn(rngStream, Num_step, Num_veh);
    if clgaOpts.radarNoiseMode == "clipped_gaussian"
        if isfinite(noiseClip(1))
            radarNoiseP = min(max(radarNoiseP, -noiseClip(1)), noiseClip(1));
        end
        if isfinite(noiseClip(2))
            radarNoiseV = min(max(radarNoiseV, -noiseClip(2)), noiseClip(2));
        end
    end
end

% Step 1: Pre-loop validation of declared radarErrorBound & actual safety radar noise
% Always validate radarErrorBound finiteness/nonnegativity BEFORE noise comparisons
% (enforced even when validateDisturbanceEnvelope=false).
if ~isnumeric(clgaOpts.radarErrorBound) || ~isreal(clgaOpts.radarErrorBound) || ...
   numel(clgaOpts.radarErrorBound) ~= 2 || any(~isfinite(double(clgaOpts.radarErrorBound(:)))) || ...
   any(double(clgaOpts.radarErrorBound(:)) < 0)
    error('CLGA:InvalidRadarErrorBound', ...
        'Declared radarErrorBound must be two finite, nonnegative real numbers [e_p_max, e_v_max].');
end
errBoundDecl = reshape(double(clgaOpts.radarErrorBound), 1, 2);
checkedSafetyObsCnt = 0;
maxInjAbsPosErr = 0.0;
maxInjAbsVelErr = 0.0;
for stepChk = 2:Num_step
    tChk = (stepChk - 1) * Tim_step;
    rowChk = stepChk - 1;
    for vehChk = 1:Num_veh
        if vehChk == 1
            safeObsAvail = clgaOpts.v1LeadSafetyEnabled && is_v0_available(1, tChk, clgaOpts);
        else
            safeObsAvail = is_edge_observable(vehChk, vehChk - 1, tChk, clgaOpts);
        end
        if safeObsAvail
            wpChk = radarNoiseP(rowChk, vehChk);
            wvChk = radarNoiseV(rowChk, vehChk);
            checkedSafetyObsCnt = checkedSafetyObsCnt + 1;
            maxInjAbsPosErr = max(maxInjAbsPosErr, abs(wpChk));
            maxInjAbsVelErr = max(maxInjAbsVelErr, abs(wvChk));
            if clgaOpts.enableSafetyFilter
                if ~(isfinite(wpChk) && isfinite(errBoundDecl(1)) && abs(wpChk) <= errBoundDecl(1) + 1e-12)
                    error('CLGA:RadarNoiseExceedsSafetyBound', ...
                        ['Safety radar noise exceeds declared bound before closed loop: ', ...
                         'veh=%d, step=%d (t=%.3fs), component=position, actual=%.6f m (|w_p|=%.6f m), declaredBound=%.6f m.'], ...
                        vehChk, stepChk, tChk, wpChk, abs(wpChk), errBoundDecl(1));
                end
                if ~(isfinite(wvChk) && isfinite(errBoundDecl(2)) && abs(wvChk) <= errBoundDecl(2) + 1e-12)
                    error('CLGA:RadarNoiseExceedsSafetyBound', ...
                        ['Safety radar noise exceeds declared bound before closed loop: ', ...
                         'veh=%d, step=%d (t=%.3fs), component=velocity, actual=%.6f m/s (|w_v|=%.6f m/s), declaredBound=%.6f m/s.'], ...
                        vehChk, stepChk, tChk, wvChk, abs(wvChk), errBoundDecl(2));
                end
            end
        end
    end
end
radar_noise_audit = struct( ...
    'mode', clgaOpts.radarNoiseMode, ...
    'seed', clgaOpts.radarSeed, ...
    'radarNoiseStd', reshape(double(clgaOpts.radarNoiseStd), 1, 2), ...
    'radarNoiseClip', noiseClip, ...
    'declaredErrorBound', errBoundDecl, ...
    'checkedSafetyObsCount', checkedSafetyObsCnt, ...
    'maxInjectedAbsPosErr_m', maxInjAbsPosErr, ...
    'maxInjectedAbsVelErr_mps', maxInjAbsVelErr);

% Attack configuration (same baseline attack amplitudes)
attack_cfg = struct('position_bias', 5.0, 'velocity_bias', 3.0, ...
    'physics_tail_length', 3, 'physics_acc_excess', 0.5, ...
    'data_weight', 1.0, 'physics_weight', 1.0);
nAttEdges = size(scenario.attack_edges, 1);
attack_edge_history = false(Num_step, nAttEdges);
attack_pulse_index_history = zeros(Num_step, nAttEdges);
attack_data_scale_history = ones(Num_step, nAttEdges);
attack_physics_scale_history = ones(Num_step, nAttEdges);
attack_effective_type_history = repmat("none", Num_step, nAttEdges);

% Legacy-compatible edge histories (NaN on non-edges)
H3 = NaN(Num_step, Num_veh, Num_veh);
lambda_history = H3;
lambda_run_history = H3;
lambda_term_history = H3;
risk_history = H3;
R_data_hist = H3;
R_phy_hist = H3;
R_dp_hist = H3;
R_term_hist = H3;
T_hist_hist = H3;
packet_received_history = H3;
packet_age_history = H3;
raw_terminal_target_hist = NaN(Num_step, Num_veh, 3);
applied_terminal_target_hist = NaN(Num_step, Num_veh, 3);
terminal_projection_used_history = false(Num_step, Num_veh);
solver_diagnostics = repmat(BuildSolverDiagnostic(), Num_step, Num_veh);
solver_attempt_diagnostics = cell(Num_step, Num_veh);
wall_clock_time_per_control_step = NaN(Num_step, 1);

% CLGA V2.5 dedicated histories
Ustar_hist = NaN(Num_step, Num_veh, Np);
uCmd_hist = NaN(Num_step, Num_veh);
uApplied_hist = NaN(Num_step, Num_veh);
c_hist = H3;
chi_ctrl_hist = H3;
w_run_hist = H3;
w_ter_hist = H3;
gate_hist = H3;
obs_available_hist = false(Num_step, Num_veh, Num_veh);
packet_valid_hist = false(Num_step, Num_veh, Num_veh);
evidence_status_hist = repmat("", Num_step, Num_veh, Num_veh);
comm_source_hist = repmat("", Num_step, Num_veh, Num_veh);
last_delivery_step_hist = NaN(Num_step, Num_veh, Num_veh);
prev_packet_step_gap_hist = NaN(Num_step, Num_veh, Num_veh);
cth_active_hist = false(Num_step, Num_veh);
h_fb_target_hist = NaN(Num_step, Num_veh);
h_fb_eff_hist = NaN(Num_step, Num_veh);

anchor_count_hist = NaN(Num_step, Num_veh);
anchor_status_hist = repmat("", Num_step, Num_veh);
proj_branch_hist = repmat("", Num_step, Num_veh);
proj_res_pos_hist = NaN(Num_step, Num_veh);
proj_res_vel_hist = NaN(Num_step, Num_veh);
proj_res_eq_hist = NaN(Num_step, Num_veh);
proj_solve_time_hist = NaN(Num_step, Num_veh);
proj_layer1_exitflag_hist = NaN(Num_step, Num_veh);
proj_layer1_obj_hist = NaN(Num_step, Num_veh);
proj_layer1_starts_eval_hist = zeros(Num_step, Num_veh);
proj_verification_scope_hist = repmat("", Num_step, Num_veh);
proj_cand_reachable_hist = false(Num_step, Num_veh);
proj_witness_feasible_hist = false(Num_step, Num_veh);
proj_local_converged_hist = false(Num_step, Num_veh);
proj_global_basis_hist = repmat("", Num_step, Num_veh);
term_fd_time_hist = zeros(Num_step, Num_veh);
term_alpha_eff_hist = NaN(Num_step, Num_veh);
term_blend_applied_hist = false(Num_step, Num_veh);
term_y_shift_hist = NaN(Num_step, Num_veh, 2);
term_y_in_hist = NaN(Num_step, Num_veh, 2);
abnormal_tracking_hist = false(Num_step, Num_veh);
abnormal_entered_hist = false(Num_step, Num_veh);
abnormal_recovered_hist = false(Num_step, Num_veh);
eval_ind_ed_hist = NaN(Num_step, Num_veh);
eval_ind_ev_hist = NaN(Num_step, Num_veh);

safety_status_hist = repmat("", Num_step, Num_veh);
safety_mode_hist = repmat("", Num_step, Num_veh);
safety_observation_source_hist = repmat("", Num_step, Num_veh);
safety_observation_age_hist = NaN(Num_step, Num_veh);
safety_intervened_hist = false(Num_step, Num_veh);
safety_min_gap_hist = NaN(Num_step, Num_veh);
safety_active_horizon_hist = NaN(Num_step, Num_veh);
safety_p_lead_lb_hist = NaN(Num_step, Num_veh, clgaOpts.safetyHorizon);

plan_valid_hist = false(Num_step, Num_veh);
move_source_hist = repmat("", Num_step, Num_veh);
broadcast_valid_hist = false(Num_step, Num_veh);

eval_e_d_hist = NaN(Num_step, Num_veh);
eval_e_v_hist = NaN(Num_step, Num_veh);
task_loss_hist = NaN(Num_step, Num_veh);
task_loss_valid_hist = false(Num_step, Num_veh);
r_kkt_hist = NaN(Num_step, Num_veh);
r_pred_hist = NaN(Num_step, Num_veh);
grad_valid_hist = false(Num_step, Num_veh);
edge_grad_valid_hist = false(Num_step, Num_veh, Num_veh);
lambda_multipliers_hist = cell(Num_step, Num_veh);
kkt_factorization_hist = zeros(Num_step, Num_veh);
extra_terminal_solves_hist = zeros(Num_step, Num_veh);
proj_valid_hist = false(Num_step, Num_veh);
per_veh_step_time_hist = NaN(Num_step, Num_veh);
ref_time_hist = NaN(Num_step, Num_veh);
proj_step1_time_hist = NaN(Num_step, Num_veh);
proj_layer1_time_hist = NaN(Num_step, Num_veh);
proj_layer2_time_hist = NaN(Num_step, Num_veh);
dmpc_solve_time_hist = NaN(Num_step, Num_veh);
safety_time_hist = NaN(Num_step, Num_veh);
kkt_step_time_hist = NaN(Num_step, Num_veh);
window_settle_time_hist = zeros(Num_step, Num_veh);

% Per-edge communication & trust states
T_hist_state = ones(Num_veh, Num_veh);
gate_prev_state = true(Num_veh, Num_veh);
Xmsg_prev_state = cell(Num_veh, Num_veh);
last_delivery_step = zeros(Num_veh, Num_veh);

% Initial per-edge authorization c_state{veh} (1 x nIn)
c_state = cell(Num_veh, 1);
for veh = 1:Num_veh
    nIn = numel(neighborsByVeh{veh});
    if isscalar(clgaOpts.initialAuthorization)
        c_state{veh} = clgaOpts.initialAuthorization * ones(1, nIn);
    else
        c_state{veh} = reshape(double(clgaOpts.initialAuthorization(1:nIn)), 1, nIn);
    end
end

% Previous applied input & fallback headway memory for step 2
uApplied_prev_state = zeros(1, Num_veh);
for veh = 1:Num_veh
    if clgaOpts.firstStepDeltaUPolicy == "equilibrium_init"
        uApplied_prev_state(veh) = Torque(1, veh);
    else
        uApplied_prev_state(veh) = NaN;
    end
end
cth_degraded_prev = false(1, Num_veh);
if clgaOpts.fallbackCTHActivationMode ~= "always"
    h_fb_prev_state = zeros(1, Num_veh);
else
    h_fb_prev_state = clgaOpts.fallbackTimeHeadway * ones(1, Num_veh);
end
abnormal_state = false(1, Num_veh);
lead_observation_cache = cell(1, Num_veh);

% Per-vehicle window state and archived window records
winState = cell(Num_veh, 1);
window_records = cell(Num_veh, 1);
for veh = 1:Num_veh
    window_records{veh} = {};
    winState{veh} = [];
end

% =========================================================================
% Main Receding-Horizon Loop (Section 4 per-step schedule order)
% =========================================================================
for step = 2:Num_step
    step_timer = tic;
    t_now = (step - 1) * Tim_step;
    sched = BuildAttackSchedule(t_now, scenario);
    if nAttEdges > 0
        attack_edge_history(step, :) = sched.active(:)';
        attack_pulse_index_history(step, :) = sched.pulse_index(:)';
        attack_data_scale_history(step, :) = sched.data_scale(:)';
        attack_physics_scale_history(step, :) = sched.physics_scale(:)';
        attack_effective_type_history(step, :) = sched.effective_type(:)';
    end

    stepOutputs = cell(1, Num_veh);
    exogSteps   = cell(1, Num_veh);

    % --- Phase 1: Per-vehicle reception, control A-C, and plant update ---
    for veh = 1:Num_veh
        Vehicle_Type = [Mass(veh), R_wheel(veh), g, f, Eta, Ca(veh), Tao(veh)];
        X0 = [Postion(step - 1, veh), Velocity(step - 1, veh), Torque(step - 1, veh)];
        Xa = [Pa(:, veh), Va(:, veh)];
        lb = Torquebound(veh, 1) * ones(Np, 1);
        ub = Torquebound(veh, 2) * ones(Np, 1);
        u0 = ua(:, veh);
        nbrs = neighborsByVeh{veh};
        nIn = numel(nbrs);

        % Build explicit communication reception records & 1D radar obs records
        [rxRecords, obsRecords, obsMeta] = build_step_inputs_for_vehicle( ...
            veh, nbrs, step, t_now, Np, Tim_step, d, ...
            Pa, Va, broadcastValidBuf, Postion(step - 1, :), Velocity(step - 1, :), ...
            radarNoiseP(step - 1, veh), radarNoiseV(step - 1, veh), ...
            Xmsg_prev_state, last_delivery_step, sender_parameters, ...
            scenario, sched, attack_cfg, clgaOpts);

        % Single-pass DPF evaluation BEFORE window-boundary check so ACTUAL gate
        % transitions (including hysteresis close/reopen under steady packets) trigger
        % settlement/reopening while T_hist advances strictly ONCE per step.
        trustIn = struct('T_hist', T_hist_state(veh, nbrs), ...
                         'gateState', gate_prev_state(veh, nbrs));
        tPreDpf = tic;
        [edgeDPF, trustAfterDPF] = EvaluateCLGAEdgeDPF(rxRecords, obsRecords, Np, Tim_step, trustIn, clgaOpts);
        preDpfTime = toc(tPreDpf);
        preEvalDPF = struct('edgeDPF', edgeDPF, 'trustStateOut', trustAfterDPF);

        actualGateVec = zeros(1, nIn);
        actualObsVec  = false(1, nIn);
        modeBits = strings(1, nIn);
        for mm = 1:nIn
            actualGateVec(mm) = double(edgeDPF(mm).dpf.gate);
            actualObsVec(mm)  = logical(edgeDPF(mm).obsValid);
            modeBits(mm) = string(actualGateVec(mm)) + ":" + string(double(actualObsVec(mm)));
        end
        % Trusted external leader source P_i (explicitly declared by topology/config)
        v0Avail = is_v0_available(veh, t_now, clgaOpts);
        actualModeSig = strjoin([modeBits, "trusted_v0:" + string(double(v0Avail))], ",");
        if v0Avail
            XrefV0 = [x0_ref(step - 1 : step + Np - 1) - veh * d, v0_ref(step - 1 : step + Np - 1)];
            trustedRefs = struct('sourceId', "V0_trusted", 'available', true, ...
                                 'Xref', XrefV0, 'yRef_T', XrefV0(end, 1:2));
        else
            trustedRefs = struct('sourceId', {}, 'available', {}, 'Xref', {}, 'yRef_T', {});
        end

        % Independent safety lead observation (predecessor veh-1, or V0 for veh==1)
        [leadSafetyObs, leadSafetyMeta, lead_observation_cache{veh}] = build_lead_safety_obs( ...
            veh, step - 1, t_now, x0, v0, Postion, Velocity, ...
            radarNoiseP(step - 1, veh), radarNoiseV(step - 1, veh), ...
            lead_observation_cache{veh}, clgaOpts);

        % Check window open / actual-gate & obs mode-boundary truncation BEFORE step control
        if isempty(winState{veh})
            winState{veh} = open_window(veh, step, X0, Xa, u0, uApplied_prev_state(veh), ...
                trustIn.T_hist, trustIn.gateState, ...
                [repmat(veh, nIn, 1), nbrs(:)], c_state{veh}, ...
                Vehicle_Type, Np, Tim_step, Q_mat{veh}, Rcost(veh), F_mat{veh}, G_mat{veh}, ...
                lb, ub, actualModeSig, actualGateVec, actualObsVec, v0Avail, h_fb_prev_state(veh), cth_degraded_prev(veh));
        elseif clgaOpts.resetWindowOnModeChange && (winState{veh}.modeSig ~= actualModeSig) && winState{veh}.count > 0
            gateChanged = ~isequal(winState{veh}.gateSig, actualGateVec);
            obsChanged  = ~isequal(winState{veh}.obsSig,  actualObsVec);
            trustedChanged = winState{veh}.trustedSig ~= v0Avail;
            changedSources = strings(1, 0);
            if gateChanged, changedSources(end + 1) = "gate"; end
            if obsChanged, changedSources(end + 1) = "obs"; end
            if trustedChanged, changedSources(end + 1) = "trusted_source"; end
            truncReason = strjoin(changedSources, "_and_") + "_transition_truncated";
            tSettle = tic;
            [c_state{veh}, wRec] = settle_window(winState{veh}, truncReason, clgaOpts, Num_step, false);
            window_settle_time_hist(step, veh) = window_settle_time_hist(step, veh) + toc(tSettle);
            window_records{veh}{end + 1} = wRec; %#ok<AGROW>
            winState{veh} = open_window(veh, step, X0, Xa, u0, uApplied_prev_state(veh), ...
                trustIn.T_hist, trustIn.gateState, ...
                [repmat(veh, nIn, 1), nbrs(:)], c_state{veh}, ...
                Vehicle_Type, Np, Tim_step, Q_mat{veh}, Rcost(veh), F_mat{veh}, G_mat{veh}, ...
                lb, ub, actualModeSig, actualGateVec, actualObsVec, v0Avail, h_fb_prev_state(veh), cth_degraded_prev(veh));
        end

        vehicleCtx = struct( ...
            'receiver', veh, ...
            'step', step, ...
            'time', t_now, ...
            'Np', Np, ...
            'Ts', Tim_step, ...
            'X0', X0, ...
            'Vehicle_Type', Vehicle_Type, ...
            'Xa', Xa, ...
            'Q', Q_mat{veh}, ...
            'R', Rcost(veh), ...
            'F', F_mat{veh}, ...
            'G', G_mat{veh}, ...
            'h_fb_prev', h_fb_prev_state(veh), ...
            'cth_degraded_prev', cth_degraded_prev(veh));

        vehTimer = tic;
        % Unified CLGA V2.5 step (Modules A, B, C) reusing preEvalDPF (single T_hist advance)
        if isscalar(clgaOpts.plantDisturbAccel)
            plantDisturbStep = double(clgaOpts.plantDisturbAccel);
        elseif numel(clgaOpts.plantDisturbAccel) >= step
            plantDisturbStep = double(clgaOpts.plantDisturbAccel(step));
        else
            plantDisturbStep = 0.0;
        end
        vehicleCtx.plantDisturbAccel = plantDisturbStep;
        st = StepCLGAVehicle(vehicleCtx, rxRecords, obsRecords, trustedRefs, ...
            winState{veh}.c_latched, trustIn, u0, lb, ub, ...
            leadSafetyObs, uApplied_prev_state(veh), clgaOpts, preEvalDPF);
        per_veh_step_time_hist(step, veh) = preDpfTime + toc(vehTimer);
        ref_time_hist(step, veh)         = preDpfTime + st.timing.refTime;
        proj_step1_time_hist(step, veh)  = st.timing.projStep1Time;
        proj_layer1_time_hist(step, veh) = st.timing.projLayer1Time;
        proj_layer2_time_hist(step, veh) = st.timing.projLayer2Time;
        dmpc_solve_time_hist(step, veh)  = st.timing.dmpcTime;
        safety_time_hist(step, veh)      = st.timing.safetyTime;
        proj_valid_hist(step, veh) = st.proj.valid;

        % Commit plant state and next-step assumed buffer
        U(step, veh)        = st.uApplied;
        Postion(step, veh)  = st.X_next(1);
        Velocity(step, veh) = st.X_next(2);
        Torque(step, veh)   = st.X_next(3);
        Pa_next(:, veh)     = st.Pa_next;
        Va_next(:, veh)     = st.Va_next;
        ua(:, veh)          = st.ua_next;
        broadcastValidNext(veh) = st.broadcastValid;

        % Update per-edge trust and previous-packet memory
        for mm = 1:nIn
            sender = nbrs(mm);
            T_hist_state(veh, sender)    = st.trustStateOut.T_hist(mm);
            gate_prev_state(veh, sender) = st.trustStateOut.gateState(mm);
            if st.edgeInputs(mm).packetValid
                Xmsg_prev_state{veh, sender} = rxRecords(mm).Xmsg_abs;
                last_delivery_step(veh, sender) = step;
            end
        end

        % Log step histories
        Cost(step, veh)    = st.Cost;
        Exitflg(step, veh) = st.Exitflg;
        fallback_used(step, veh) = st.solverRec.fallback_used;
        solver_diagnostics(step, veh) = st.solverRec;
        solver_attempt_diagnostics{step, veh} = st.attemptRecs;
        lambda_multipliers_hist{step, veh} = st.lambda;

        if all(isfinite(st.ref.yBar_T))
            hRaw = (R_wheel(veh) / Eta) * (Ca(veh) * st.ref.yBar_T(2)^2 + Mass(veh) * g * f);
            raw_terminal_target_hist(step, veh, :) = [st.ref.yBar_T, hRaw];
        end
        term_alpha_eff_hist(step, veh) = st.termBlend.alpha_eff;
        term_blend_applied_hist(step, veh) = st.termBlend.blendApplied;
        term_y_shift_hist(step, veh, :) = st.termBlend.y_shift;
        term_y_in_hist(step, veh, :) = st.termBlend.y_in;
        if st.proj.valid
            applied_terminal_target_hist(step, veh, :) = [st.proj.yStar_T, st.proj.TStar_eq];
        end
        terminal_projection_used_history(step, veh) = st.proj.projectionActive;

        Ustar_hist(step, veh, :) = st.Ustar(:);
        uCmd_hist(step, veh)     = st.uCmd;
        uApplied_hist(step, veh) = st.uApplied;
        anchor_count_hist(step, veh)  = st.ref.anchorCount;
        anchor_status_hist(step, veh) = st.ref.anchorStatus;
        cth_active_hist(step, veh)    = logical(st.ref.cthActive);
        h_fb_target_hist(step, veh)   = st.ref.h_fb_target;
        h_fb_eff_hist(step, veh)      = st.ref.h_fb_eff;
        h_fb_prev_state(veh)          = st.ref.h_fb_eff;
        cth_degraded_prev(veh)        = st.ref.cthTargetActive;
        proj_branch_hist(step, veh)   = st.proj.branch;
        proj_res_pos_hist(step, veh)  = st.proj.residuals.pos;
        proj_res_vel_hist(step, veh)  = st.proj.residuals.vel;
        proj_res_eq_hist(step, veh)   = st.proj.residuals.eq;
        proj_solve_time_hist(step, veh) = st.proj.solveTime;
        proj_layer1_exitflag_hist(step, veh) = st.proj.layer1Exitflag;
        proj_layer1_obj_hist(step, veh)      = st.proj.layer1Objective;
        proj_layer1_starts_eval_hist(step, veh) = st.proj.layer1StartsEvaluated;
        proj_verification_scope_hist(step, veh) = st.proj.verificationScope;
        proj_cand_reachable_hist(step, veh)   = st.proj.candidateReachable;
        proj_witness_feasible_hist(step, veh) = st.proj.witnessFeasible;
        proj_local_converged_hist(step, veh)  = st.proj.locallyConverged;
        proj_global_basis_hist(step, veh)     = st.proj.globalOptimalityBasis;
        safety_status_hist(step, veh)     = st.safety.safetyStatus;
        safety_mode_hist(step, veh)       = st.safety.mode;
        safety_observation_source_hist(step, veh) = st.safety.leadObservationSource;
        safety_observation_age_hist(step, veh) = st.safety.leadObservationAge;
        safety_intervened_hist(step, veh) = st.safety.intervened;
        safety_min_gap_hist(step, veh)    = st.safety.minCertifiedGap;
        safety_active_horizon_hist(step, veh) = st.safety.activeHorizonStep;
        if ~isempty(st.safety.pLeadLowerBound) && numel(st.safety.pLeadLowerBound) == clgaOpts.safetyHorizon
            safety_p_lead_lb_hist(step, veh, :) = st.safety.pLeadLowerBound(:);
        end
        plan_valid_hist(step, veh)      = st.planValid;
        move_source_hist(step, veh)     = st.moveSource;
        broadcast_valid_hist(step, veh) = st.broadcastValid;

        for mm = 1:nIn
            sender = nbrs(mm);
            ei = st.edgeInputs(mm);
            lambda_history(step, veh, sender)      = ei.lambdaRun;
            lambda_run_history(step, veh, sender)  = ei.lambdaRun;
            lambda_term_history(step, veh, sender) = ei.lambdaTer;
            risk_history(step, veh, sender)        = ei.dpf.R_dp;
            R_data_hist(step, veh, sender)         = ei.dpf.R_data;
            R_phy_hist(step, veh, sender)          = ei.dpf.R_phy;
            R_dp_hist(step, veh, sender)           = ei.dpf.R_dp;
            R_term_hist(step, veh, sender)         = ei.dpf.R_term;
            T_hist_hist(step, veh, sender)         = ei.dpf.T_hist;
            packet_received_history(step, veh, sender) = double(ei.packetReceived);
            packet_age_history(step, veh, sender)  = ei.packetAge;

            c_hist(step, veh, sender)        = ei.c;
            chi_ctrl_hist(step, veh, sender) = ei.chiCtrl;
            w_run_hist(step, veh, sender)    = ei.wRun;
            w_ter_hist(step, veh, sender)    = ei.wTer;
            gate_hist(step, veh, sender)     = ei.gate;
            obs_available_hist(step, veh, sender)   = ei.obsAvailable;
            packet_valid_hist(step, veh, sender)    = ei.packetValid;
            evidence_status_hist(step, veh, sender) = ei.evidenceStatus;
            comm_source_hist(step, veh, sender)     = ei.commSource;
            last_delivery_step_hist(step, veh, sender)   = last_delivery_step(veh, sender);
            prev_packet_step_gap_hist(step, veh, sender) = rxRecords(mm).prevPacketStepGap;
        end

        stepOutputs{veh} = st;
        exogSteps{veh} = struct( ...
            'step', step, ...
            'time', t_now, ...
            'rxRecords', rxRecords, ...
            'obsMeta', obsMeta, ...
            'trustedRefs', trustedRefs, ...
            'Xdes', [], ...
            'xdesSource', "", ...
            'leadSafetyMeta', leadSafetyMeta, ...
            'evalNextMeta', struct(), ...
            'plantDisturbAccel', plantDisturbStep, ...
            'plantDisturbSource', "online_exog_tape");
    end

    % Synchronized swap of broadcast buffers
    Pa = Pa_next;
    Va = Va_next;
    broadcastValidBuf = broadcastValidNext;

    % --- Phase 2: Post-commit k+1 independent evaluation & Module E differentiation ---
    for veh = 1:Num_veh
        st = stepOutputs{veh};
        nbrs = neighborsByVeh{veh};
        nIn = numel(nbrs);

        % Form k+1 independent lead evaluation reference AFTER all vehicles committed row `step`
        deltaUValid = isfinite(st.uApplied_prev);
        if step == 2 && clgaOpts.firstStepDeltaUPolicy == "missing"
            deltaUValid = false;
        end
        [evalObsNext, evalNextMeta] = build_eval_obs_next( ...
            veh, step, t_now + Tim_step, d, x0, v0, Postion, Velocity, ...
            radarNoiseP(step, veh), radarNoiseV(step, veh), deltaUValid, clgaOpts);
        exogSteps{veh}.evalNextMeta = evalNextMeta;

        % Run Module E (DifferentiateCLGAStep) on this step's record
        if clgaOpts.enableGradient
            kktTimer = tic;
            dOut = DifferentiateCLGAStep(st, winState{veh}.sens, evalObsNext, clgaOpts);
            kkt_step_time_hist(step, veh) = toc(kktTimer);
            winState{veh}.sens = dOut.sensNext;

            eval_e_d_hist(step, veh)        = dOut.ellParts.e_d;
            eval_e_v_hist(step, veh)        = dOut.ellParts.e_v;
            task_loss_hist(step, veh)       = dOut.ell;
            task_loss_valid_hist(step, veh) = dOut.lossEvalValid;
            r_kkt_hist(step, veh)           = dOut.r_KKT;
            r_pred_hist(step, veh)          = dOut.r_pred;
            grad_valid_hist(step, veh)      = dOut.stepGradValid;
            kkt_factorization_hist(step, veh) = dOut.kktFactorizations;
            extra_terminal_solves_hist(step, veh) = dOut.extraTerminalSolves;
            term_fd_time_hist(step, veh)      = dOut.termFdTime_s;
            for mm = 1:nIn
                edge_grad_valid_hist(step, veh, nbrs(mm)) = dOut.edgeGradValid(mm);
            end
        else
            dOut = [];
            if evalObsNext.valid
                h_loss = 0.0;
                v_nom_loss = 20.0;
                if isfield(clgaOpts, 'lossUseCTHSpacing') && logical(clgaOpts.lossUseCTHSpacing)
                    h_loss = double(clgaOpts.fallbackTimeHeadway);
                    v_nom_loss = double(clgaOpts.fallbackNominalSpeed);
                end
                d_eff = evalObsNext.d_ref + h_loss * (st.X_next(2) - v_nom_loss);
                e_d = evalObsNext.p_ind - st.X_next(1) - d_eff;
                e_v = evalObsNext.v_ind - st.X_next(2);
                eval_e_d_hist(step, veh) = e_d;
                eval_e_v_hist(step, veh) = e_v;
                duTerm = 0;
                if deltaUValid
                    duTerm = clgaOpts.q_du * ((st.uApplied - st.uApplied_prev) / clgaOpts.u_s)^2;
                end
                task_loss_hist(step, veh) = clgaOpts.q_d * (e_d / clgaOpts.d_s)^2 + ...
                                            clgaOpts.q_v * (e_v / clgaOpts.v_s)^2 + duTerm;
                task_loss_valid_hist(step, veh) = true;
            end
        end

        % Append sample to current window
        winState{veh}.count = winState{veh}.count + 1;
        idxW = winState{veh}.count;
        winState{veh}.exogTape(idxW) = exogSteps{veh};
        winState{veh}.ell_hist(idxW) = task_loss_hist(step, veh);
        winState{veh}.lossValid(idxW) = task_loss_valid_hist(step, veh);
        if nIn > 0
            winState{veh}.gateMat(idxW, :) = st.ref.gate;
            winState{veh}.THistMat(idxW, :) = st.trustStateOut.T_hist;
        end
        if ~isempty(dOut) && nIn > 0
            winState{veh}.D_ell_mat(idxW, :) = dOut.D_ell;
            winState{veh}.edgeGradValidMat(idxW, :) = dOut.edgeGradValid;
            winState{veh}.invalidReasonMat(idxW, :) = dOut.invalidReason;
            winState{veh}.oneSidedSignMat(idxW, :) = dOut.termOneSidedSign;
        end

        % Advance previous applied input memory
        uApplied_prev_state(veh) = st.uApplied;

        % Step 4: Post-commit independent abnormal car-following tracking event check
        enteredAbnormal = false;
        recoveredAbnormal = false;
        if evalObsNext.valid
            e_d_ind = evalObsNext.p_ind - st.X_next(1) - evalObsNext.d_ref;
            e_v_ind = evalObsNext.v_ind - st.X_next(2);
            eval_ind_ed_hist(step, veh) = e_d_ind;
            eval_ind_ev_hist(step, veh) = e_v_ind;
            if clgaOpts.enableAbnormalTrackingEvent
                exceedEnter = (abs(e_d_ind) > clgaOpts.abnormalSpacingThreshold) || ...
                              (abs(e_v_ind) > clgaOpts.abnormalRelVelThreshold);
                withinRecover = (abs(e_d_ind) <= clgaOpts.abnormalSpacingRecoverThreshold) && ...
                                (abs(e_v_ind) <= clgaOpts.abnormalRelVelRecoverThreshold);
                if ~abnormal_state(veh)
                    abnormal_state(veh) = exceedEnter;
                    enteredAbnormal = exceedEnter;
                else
                    if withinRecover
                        abnormal_state(veh) = false;
                        recoveredAbnormal = true;
                    end
                end
            end
        end
        abnormal_tracking_hist(step, veh)  = abnormal_state(veh);
        abnormal_entered_hist(step, veh)   = enteredAbnormal;
        abnormal_recovered_hist(step, veh) = recoveredAbnormal;

        % Settle window ONCE if abnormal entry triggered, nominal windowLength reached, or simulation ended
        triggerAbnormalTrunc = clgaOpts.enableAbnormalTrackingEvent && clgaOpts.resetWindowOnModeChange && enteredAbnormal;
        if triggerAbnormalTrunc || winState{veh}.count >= clgaOpts.windowLength || step == Num_step
            if triggerAbnormalTrunc
                reason = "abnormal_tracking_truncated";
            elseif step == Num_step && winState{veh}.count < clgaOpts.windowLength
                reason = "simulation_end";
            else
                reason = "window_complete";
            end
            tSettle = tic;
            [c_state{veh}, wRec] = settle_window(winState{veh}, reason, clgaOpts, Num_step, triggerAbnormalTrunc);
            window_settle_time_hist(step, veh) = window_settle_time_hist(step, veh) + toc(tSettle);
            window_records{veh}{end + 1} = wRec; %#ok<AGROW>
            winState{veh} = [];
        end
    end

    wall_clock_time_per_control_step(step) = toc(step_timer);
    if verbose
        fprintf('CLGA V2.5 %s step %d/%d, t=%.1f s\n', char(topology), step, Num_step, t_now);
    end
end

% =========================================================================
% Offline Platoon Metrics & MAT Serialization (preserving legacy contracts)
% =========================================================================
spacing_error = zeros(Num_step, Num_veh);
velocity_error = zeros(Num_step, Num_veh);
spacing_error(:, 1) = x0 - Postion(:, 1) - d;
for veh = 2:Num_veh
    spacing_error(:, veh) = Postion(:, veh - 1) - Postion(:, veh) - d;
end
for veh = 1:Num_veh
    velocity_error(:, veh) = Velocity(:, veh) - v0;
end

sim_end = Num_step;
solver_hist = UnpackSolverDiagnostics(solver_diagnostics);
if ~exist(output_dir, 'dir')
    mkdir(output_dir);
end
result_path = fullfile(output_dir, [char(run_tag), '.mat']);

method = "CLGA V2.5 " + topology + " DMPC";
N = Num_veh;
T_end = Time_sim;
Ts = Tim_step;
Num_control_steps = Num_step - 1;
time = (0:Num_step - 1)' * Ts;
Position = Postion;
attack_configuration = scenario;
attack_schedule = struct( ...
    'edges', scenario.attack_edges, ...
    'attack_type', scenario.attack_type_by_edge, ...
    'start_time', scenario.attack_starts(:), ...
    'end_time', scenario.attack_ends(:), ...
    'time', time, ...
    'active', attack_edge_history, ...
    'pulse_index', attack_pulse_index_history, ...
    'data_scale', attack_data_scale_history, ...
    'physics_scale', attack_physics_scale_history, ...
    'effective_type_history', attack_effective_type_history, ...
    'pulses', scenario.attack_pulses);

vehicle_parameters = struct('Mass', Mass, 'R', R_wheel, 'Ca', Ca, 'Tao', Tao, ...
    'Torquebound', Torquebound, 'g', g, 'f', f, 'Eta', Eta, 'seed', seed);
entryFile = "SimulateTPF.m";
if topology == "TPLF"
    entryFile = "SimulateTPLFProposed.m";
end
source_chain = {char(entryFile), 'SimulateCLGAPlatoonCore.m', 'CLGADefaultOptions.m', ...
    'RolloutCLGADynamics.m', 'BuildCLGAReferences.m', 'ProjectCLGATerminal.m', ...
    'FilterCLGAInput.m', 'StepCLGAVehicle.m', 'DifferentiateCLGAStep.m', ...
    'ReplayCLGAWindow.m', 'SolveValidatedDMPC.m', 'UpdateAssumedTrajectory.m', ...
    'VehicleDynamics.m', 'BindVehicleTrustParameters.m', 'TrustParameters.m'};

ctrlRows = 2:Num_step;
nTopoEdges = size(topology_edges, 1);
validEdgeStepCnt = 0;
for eeV = 1:nTopoEdges
    validEdgeStepCnt = validEdgeStepCnt + sum(edge_grad_valid_hist(ctrlRows, topology_edges(eeV, 1), topology_edges(eeV, 2)));
end
totalEdgeStepDenom = numel(ctrlRows) * nTopoEdges;
if totalEdgeStepDenom > 0
    edgeGradValidRate = validEdgeStepCnt / totalEdgeStepDenom;
else
    edgeGradValidRate = NaN;
end
grad_validity_summary = struct( ...
    'allVehStepsValid', sum(grad_valid_hist(ctrlRows, :), 'all'), ...
    'allVehStepsDenom', numel(ctrlRows) * Num_veh, ...
    'followerVehStepsValid', sum(grad_valid_hist(ctrlRows, 2:end), 'all'), ...
    'followerVehStepsDenom', numel(ctrlRows) * max(0, Num_veh - 1), ...
    'edgeStepsValid', validEdgeStepCnt, ...
    'edgeStepsDenom', totalEdgeStepDenom, ...
    'edgeGradValidRate', edgeGradValidRate);

clga_options = clgaOpts;
% Include online gradient propagation and window settlement in per-vehicle latency.
kktTimes = kkt_step_time_hist;
kktTimes(~isfinite(kktTimes)) = 0;
per_veh_complete_step_time_hist = per_veh_step_time_hist + kktTimes + window_settle_time_hist;
clga_results = struct( ...
    'Ustar_hist', Ustar_hist, ...
    'uCmd_hist', uCmd_hist, ...
    'uApplied_hist', uApplied_hist, ...
    'c_hist', c_hist, ...
    'chi_ctrl_hist', chi_ctrl_hist, ...
    'w_run_hist', w_run_hist, ...
    'w_ter_hist', w_ter_hist, ...
    'gate_hist', gate_hist, ...
    'obs_available_hist', obs_available_hist, ...
    'packet_valid_hist', packet_valid_hist, ...
    'evidence_status_hist', evidence_status_hist, ...
    'comm_source_hist', comm_source_hist, ...
    'last_delivery_step_hist', last_delivery_step_hist, ...
    'prev_packet_step_gap_hist', prev_packet_step_gap_hist, ...
    'cth_active_hist', cth_active_hist, ...
    'h_fb_target_hist', h_fb_target_hist, ...
    'h_fb_eff_hist', h_fb_eff_hist, ...
    'anchor_count_hist', anchor_count_hist, ...
    'anchor_status_hist', anchor_status_hist, ...
    'proj_branch_hist', proj_branch_hist, ...
    'proj_res_pos_hist', proj_res_pos_hist, ...
    'proj_res_vel_hist', proj_res_vel_hist, ...
    'proj_res_eq_hist', proj_res_eq_hist, ...
    'proj_solve_time_hist', proj_solve_time_hist, ...
    'proj_layer1_exitflag_hist', proj_layer1_exitflag_hist, ...
    'proj_layer1_obj_hist', proj_layer1_obj_hist, ...
    'proj_layer1_starts_eval_hist', proj_layer1_starts_eval_hist, ...
    'proj_verification_scope_hist', proj_verification_scope_hist, ...
    'proj_cand_reachable_hist', proj_cand_reachable_hist, ...
    'proj_witness_feasible_hist', proj_witness_feasible_hist, ...
    'proj_local_converged_hist', proj_local_converged_hist, ...
    'proj_global_basis_hist', proj_global_basis_hist, ...
    'term_fd_time_hist', term_fd_time_hist, ...
    'term_alpha_eff_hist', term_alpha_eff_hist, ...
    'term_blend_applied_hist', term_blend_applied_hist, ...
    'term_y_shift_hist', term_y_shift_hist, ...
    'term_y_in_hist', term_y_in_hist, ...
    'safety_status_hist', safety_status_hist, ...
    'safety_mode_hist', safety_mode_hist, ...
    'safety_observation_source_hist', safety_observation_source_hist, ...
    'safety_observation_age_hist', safety_observation_age_hist, ...
    'safety_intervened_hist', safety_intervened_hist, ...
    'safety_min_gap_hist', safety_min_gap_hist, ...
    'safety_active_horizon_hist', safety_active_horizon_hist, ...
    'safety_p_lead_lb_hist', safety_p_lead_lb_hist, ...
    'plan_valid_hist', plan_valid_hist, ...
    'move_source_hist', move_source_hist, ...
    'broadcast_valid_hist', broadcast_valid_hist, ...
    'eval_e_d_hist', eval_e_d_hist, ...
    'eval_e_v_hist', eval_e_v_hist, ...
    'eval_ind_ed_hist', eval_ind_ed_hist, ...
    'eval_ind_ev_hist', eval_ind_ev_hist, ...
    'abnormal_tracking_hist', abnormal_tracking_hist, ...
    'abnormal_entered_hist', abnormal_entered_hist, ...
    'abnormal_recovered_hist', abnormal_recovered_hist, ...
    'task_loss_hist', task_loss_hist, ...
    'task_loss_valid_hist', task_loss_valid_hist, ...
    'r_kkt_hist', r_kkt_hist, ...
    'r_pred_hist', r_pred_hist, ...
    'grad_valid_hist', grad_valid_hist, ...
    'edge_grad_valid_hist', edge_grad_valid_hist, ...
    'grad_validity_summary', grad_validity_summary, ...
    'radar_noise_audit', radar_noise_audit, ...
    'kkt_factorization_hist', kkt_factorization_hist, ...
    'extra_terminal_solves_hist', extra_terminal_solves_hist, ...
    'proj_valid_hist', proj_valid_hist, ...
    'per_veh_step_time_hist', per_veh_step_time_hist, ...
    'per_veh_complete_step_time_hist', per_veh_complete_step_time_hist, ...
    'ref_time_hist', ref_time_hist, ...
    'proj_step1_time_hist', proj_step1_time_hist, ...
    'proj_layer1_time_hist', proj_layer1_time_hist, ...
    'proj_layer2_time_hist', proj_layer2_time_hist, ...
    'dmpc_solve_time_hist', dmpc_solve_time_hist, ...
    'safety_time_hist', safety_time_hist, ...
    'kkt_step_time_hist', kkt_step_time_hist, ...
    'window_settle_time_hist', window_settle_time_hist, ...
    'lambda_multipliers_hist', {lambda_multipliers_hist}, ...
    'window_records', {window_records});

settings = DMPCSolverSettings();
lambda_min = trust_params.lambda_min;
save(result_path, ...
    'Postion', 'Position', 'Velocity', 'Torque', 'U', 'Cost', 'Exitflg', 'fallback_used', ...
    'N', 'T_end', 'time', 'attack_schedule', 'x0', 'v0', 'a0', 'd', 'Tim_step', 'Ts', ...
    'Time_sim', 'Num_step', 'Num_control_steps', 'Num_veh', 'Np', 'Pa', 'Va', 'ua', ...
    'spacing_error', 'velocity_error', 'sim_end', ...
    'lambda_history', 'lambda_run_history', 'lambda_term_history', ...
    'risk_history', 'R_data_hist', 'R_phy_hist', 'R_dp_hist', 'R_term_hist', 'T_hist_hist', ...
    'packet_received_history', 'packet_age_history', ...
    'raw_terminal_target_hist', 'applied_terminal_target_hist', ...
    'terminal_projection_used_history', 'wall_clock_time_per_control_step', ...
    'attack_edge_history', 'attack_pulse_index_history', 'attack_data_scale_history', ...
    'attack_physics_scale_history', 'attack_effective_type_history', ...
    'attack_configuration', 'topology', 'method', 'topology_edges', ...
    'vehicle_parameters', 'parameter_file', 'source_chain', ...
    'solver_hist', 'solver_diagnostics', 'solver_attempt_diagnostics', ...
    'settings', 'trust_params', 'Qs', 'Qs_v', 'lambda_min', 'scenario', ...
    'diagnostic_override', 'clga_options', 'clga_results');

ctrl_idx = 2:Num_step;
summary = struct( ...
    'topology', topology, ...
    'mode', "clga_v25", ...
    'method', method, ...
    'scenario', scenario.attack_type, ...
    'result_path', string(result_path), ...
    'Num_veh', Num_veh, ...
    'Ts', Ts, ...
    'Time_sim', Time_sim, ...
    'Num_control_steps', Num_control_steps, ...
    'solver_failure_count', sum(~solver_hist.solver_solution_ok(ctrl_idx, :), 'all'), ...
    'fallback_count', sum(fallback_used(ctrl_idx, :), 'all'), ...
    'projection_count', sum(terminal_projection_used_history(ctrl_idx, :), 'all'), ...
    'terminal_witness_valid_rate', mean(proj_valid_hist(ctrl_idx, :), 'all'), ...
    'safety_intervention_count', sum(safety_intervened_hist(ctrl_idx, :), 'all'), ...
    'safe_set_nonempty_rate', mean(safety_status_hist(ctrl_idx, :) == "proven_nonempty", 'all'), ...
    'grad_valid_rate', mean(grad_valid_hist(ctrl_idx, :), 'all'), ...
    'kkt_factorization_total', sum(kkt_factorization_hist(ctrl_idx, :), 'all'), ...
    'extra_terminal_solves_total', sum(extra_terminal_solves_hist(ctrl_idx, :), 'all'), ...
    'mean_solve_time', mean(solver_hist.solve_time(ctrl_idx, :), 'all', 'omitnan'), ...
    'max_solve_time', max(solver_hist.solve_time(ctrl_idx, :), [], 'all'), ...
    'median_veh_step_time', median(per_veh_complete_step_time_hist(ctrl_idx, :), 'all', 'omitnan'), ...
    'p95_veh_step_time', simple_percentile(reshape(per_veh_complete_step_time_hist(ctrl_idx, :), [], 1), 95), ...
    'max_veh_step_time', max(per_veh_complete_step_time_hist(ctrl_idx, :), [], 'all'), ...
    'veh_steps_exceed_Ts', sum(per_veh_complete_step_time_hist(ctrl_idx, :) > Ts, 'all'), ...
    'mean_step_wall_time', mean(wall_clock_time_per_control_step(ctrl_idx), 'omitnan'), ...
    'max_step_wall_time', max(wall_clock_time_per_control_step(ctrl_idx)));
fprintf('CLGA V2.5 %s completed: %s; failures=%d; fallbacks=%d; proj=%d; safety_int=%d\n', ...
    char(topology), result_path, summary.solver_failure_count, summary.fallback_count, ...
    summary.projection_count, summary.safety_intervention_count);
end

% =========================================================================
% Reception, Sensor Generation, and Window Lifecycle Helpers
% =========================================================================
function [rxRecords, obsRecords, obsMeta, modeSig] = build_step_inputs_for_vehicle( ...
    veh, nbrs, step, t_now, Np, Ts, d, ...
    Pa, Va, broadcastValidBuf, posPrevRow, velPrevRow, ...
    w_p, w_v, Xmsg_prev_state, last_delivery_step, sender_parameters, ...
    scenario, sched, attack_cfg, clgaOpts)

nIn = numel(nbrs);
rxRecords = repmat(struct( ...
    'edgeKey', [NaN, NaN], 'timestamp', t_now, 'packetReceived', false, ...
    'packetAge', Inf, 'Xmsg_abs', NaN(Np+1, 2), 'Xmsg_prev_abs', [], ...
    'prevPacketStepGap', 1, 'offset', 0, 'senderTrustParams', struct()), 1, nIn);
obsRecords = repmat(struct( ...
    'edgeKey', [NaN, NaN], 'obsAvailable', false, 'pos_obs', NaN, 'vel_obs', NaN, ...
    'delta_p_radar', NaN, 'delta_v_radar', NaN, 'timestamp', t_now, ...
    'source', "none", 'uncertainty', [0, 0], 'rhoSens', clgaOpts.rhoSens), 1, nIn);
obsMeta = repmat(struct( ...
    'edgeKey', [NaN, NaN], 'obsAvailable', false, 'p_true', NaN, 'v_true', NaN, ...
    'w_p', 0, 'w_v', 0, 'timestamp', t_now, 'source', "none", ...
    'uncertainty', [0, 0], 'rhoSens', clgaOpts.rhoSens), 1, nIn);

modeBits = strings(1, nIn);
egoPos = posPrevRow(veh);
egoVel = velPrevRow(veh);

for mm = 1:nIn
    sender = nbrs(mm);
    offset = (veh - sender) * d;
    edge_idx = find(scenario.attack_edges(:, 1) == veh & scenario.attack_edges(:, 2) == sender, 1);
    effType = "none";
    if ~isempty(edge_idx) && sched.active(edge_idx)
        effType = lower(string(sched.effective_type(edge_idx)));
    end
    isPktLoss = (effType == "packet_loss") || ~broadcastValidBuf(sender);

    rx = rxRecords(mm);
    rx.edgeKey = [veh, sender];
    rx.offset = offset;
    rx.senderTrustParams = sender_parameters{sender};
    rx.Xmsg_prev_abs = Xmsg_prev_state{veh, sender};
    if last_delivery_step(veh, sender) > 0
        rx.prevPacketStepGap = max(1, step - last_delivery_step(veh, sender));
    else
        rx.prevPacketStepGap = 1;
    end

    if isPktLoss
        rx.packetReceived = false;
        if last_delivery_step(veh, sender) > 0
            rx.packetAge = step - last_delivery_step(veh, sender);
        else
            rx.packetAge = Inf;
        end
        rx.Xmsg_abs = NaN(Np + 1, 2);
    else
        Xmsg_nom = [Pa(:, sender), Va(:, sender)];
        Xcomm_nom = [Xmsg_nom(:, 1) - offset, Xmsg_nom(:, 2)];
        Xmsg_rx = Xmsg_nom;
        if ~isempty(edge_idx) && sched.active(edge_idx) && effType ~= "none"
            if effType == "slow_drift"
                tStartEdge = scenario.attack_starts(edge_idx);
                if isfield(scenario, 'attack_pulses') && numel(scenario.attack_pulses) >= edge_idx && sched.pulse_index(edge_idx) > 0
                    tStartEdge = scenario.attack_pulses(edge_idx).start_time(sched.pulse_index(edge_idx));
                end
                dtDrift = max(0.0, t_now - tStartEdge + Ts);
                tauH = (0:Np)' * Ts;
                scaleD = sched.data_scale(edge_idx);
                pBias = scaleD * clgaOpts.slowDriftRate(1) * dtDrift;
                vBias = scaleD * clgaOpts.slowDriftRate(2) * dtDrift;
                Xmsg_rx(:, 1) = Xmsg_rx(:, 1) + pBias + tauH * vBias;
                Xmsg_rx(:, 2) = Xmsg_rx(:, 2) + vBias;
            else
                pulse_cfg = attack_cfg;
                pulse_cfg.data_weight = sched.data_scale(edge_idx);
                pulse_cfg.physics_weight = sched.physics_scale(edge_idx);
                [Xmsg_rx, ~] = ApplyAttack(Xmsg_nom, Xcomm_nom, effType, Ts, ...
                    sender_parameters{sender}, pulse_cfg);
            end
        end
        rx.packetReceived = true;
        rx.packetAge = 0;
        rx.Xmsg_abs = Xmsg_rx;
    end
    rxRecords(mm) = rx;

    % Independent radar sensor generation (ONLY for observable immediate predecessor)
    obsAvail = is_edge_observable(veh, sender, t_now, clgaOpts);
    om = obsMeta(mm);
    om.edgeKey = [veh, sender];
    om.obsAvailable = obsAvail;
    om.uncertainty = clgaOpts.radarErrorBound;
    if obsAvail
        pTrue = posPrevRow(sender);
        vTrue = velPrevRow(sender);
        om.p_true = pTrue;
        om.v_true = vTrue;
        om.w_p = w_p;
        om.w_v = w_v;
        om.source = "radar_1d";

        dp_rad = pTrue - egoPos + w_p;
        dv_rad = vTrue - egoVel + w_v;
        obsRecords(mm).edgeKey = [veh, sender];
        obsRecords(mm).obsAvailable = true;
        obsRecords(mm).delta_p_radar = dp_rad;
        obsRecords(mm).delta_v_radar = dv_rad;
        obsRecords(mm).pos_obs = egoPos + dp_rad;
        obsRecords(mm).vel_obs = egoVel + dv_rad;
        obsRecords(mm).source = "radar_1d";
        obsRecords(mm).uncertainty = clgaOpts.radarErrorBound;
    else
        obsRecords(mm).edgeKey = [veh, sender];
        obsRecords(mm).obsAvailable = false;
        obsRecords(mm).source = "none";
    end
    obsMeta(mm) = om;

    modeBits(mm) = string(double(rx.packetReceived)) + ":" + string(double(obsAvail));
end

modeSig = strjoin(modeBits, ",");
end

function tf = is_edge_observable(receiver, sender, t_now, clgaOpts)
if clgaOpts.observablePolicy == "immediate_predecessor"
    tf = (sender == receiver - 1);
elseif clgaOpts.observablePolicy == "none"
    tf = false;
elseif clgaOpts.observablePolicy == "all"
    tf = true;
else
    tf = (sender == receiver - 1);
end
% Check occlusion schedule
if tf && ~isempty(clgaOpts.occlusionSchedule)
    for k = 1:numel(clgaOpts.occlusionSchedule)
        oc = clgaOpts.occlusionSchedule(k);
        if oc.receiver == receiver && oc.sender == sender && ...
           t_now >= oc.t_start && t_now < oc.t_end
            tf = false;
            return
        end
    end
end
end

function tf = is_v0_available(veh, t_now, clgaOpts)
tf = any(clgaOpts.trustedLeaderVehicles == veh);
if tf && ~isempty(clgaOpts.v0AvailableSchedule)
    for k = 1:numel(clgaOpts.v0AvailableSchedule)
        ev = clgaOpts.v0AvailableSchedule(k);
        if (ev.vehicle == veh || ev.vehicle == 0) && t_now >= ev.t_start && t_now < ev.t_end
            tf = logical(ev.available);
            return
        end
    end
end
end

function [leadObs, meta, cache] = build_lead_safety_obs( ...
    veh, rowIdx, t_now, x0, v0, Postion, Velocity, w_p, w_v, cache, clgaOpts)

egoPos = Postion(rowIdx, veh);
egoVel = Velocity(rowIdx, veh);

if veh == 1
    avail = clgaOpts.v1LeadSafetyEnabled && is_v0_available(1, t_now, clgaOpts);
    pTrue = x0(rowIdx);
    vTrue = v0(rowIdx);
    leadType = "leader_v0";
else
    avail = is_edge_observable(veh, veh - 1, t_now, clgaOpts);
    pTrue = Postion(rowIdx, veh - 1);
    vTrue = Velocity(rowIdx, veh - 1);
    leadType = "vehicle";
end

if avail
    dp_rad = pTrue - egoPos + w_p;
    dv_rad = vTrue - egoVel + w_v;
    leadObs = struct('available', true, 'pos_obs', egoPos + dp_rad, 'vel_obs', egoVel + dv_rad, ...
                     'delta_p_radar', dp_rad, 'delta_v_radar', dv_rad, ...
                     'errorBound', clgaOpts.radarErrorBound, 'leadType', leadType, 'ageSteps', 0);
    meta = struct('available', true, 'p_true', pTrue, 'v_true', vTrue, ...
                  'w_p', w_p, 'w_v', w_v, 'errorBound', clgaOpts.radarErrorBound, ...
                  'leadType', leadType, 'ageSteps', 0);
    cache = struct('rowIdx', rowIdx, 'pos_obs', leadObs.pos_obs, 'vel_obs', leadObs.vel_obs, ...
                   'errorBound', leadObs.errorBound, 'leadType', leadType);
elseif ~isempty(cache) && rowIdx - cache.rowIdx <= clgaOpts.safetyStaleMaxSteps
    % Retain only an earlier independent measurement. The filter propagates
    % its uncertainty and worst-case braking across the elapsed steps.
    ageSteps = rowIdx - cache.rowIdx;
    leadObs = struct('available', true, 'pos_obs', cache.pos_obs, 'vel_obs', cache.vel_obs, ...
                     'delta_p_radar', NaN, 'delta_v_radar', NaN, ...
                     'errorBound', cache.errorBound, 'leadType', cache.leadType, 'ageSteps', ageSteps);
    meta = struct('available', true, 'p_true', cache.pos_obs, 'v_true', cache.vel_obs, ...
                  'w_p', 0, 'w_v', 0, 'errorBound', cache.errorBound, ...
                  'leadType', cache.leadType, 'ageSteps', ageSteps);
else
    leadObs = struct('available', false, 'pos_obs', NaN, 'vel_obs', NaN, ...
                     'errorBound', clgaOpts.radarErrorBound, 'leadType', leadType, 'ageSteps', NaN);
    meta = struct('available', false, 'p_true', NaN, 'v_true', NaN, ...
                  'w_p', 0, 'w_v', 0, 'errorBound', clgaOpts.radarErrorBound, ...
                  'leadType', leadType, 'ageSteps', NaN);
end
end

function [evalObs, meta] = build_eval_obs_next( ...
    veh, rowNext, t_next, d, x0, v0, Postion, Velocity, w_p, w_v, deltaUValid, clgaOpts)

egoPos = Postion(rowNext, veh);
egoVel = Velocity(rowNext, veh);

if veh == 1
    avail = is_v0_available(1, t_next, clgaOpts);
    pTrue = x0(rowNext);
    vTrue = v0(rowNext);
else
    avail = is_edge_observable(veh, veh - 1, t_next, clgaOpts);
    pTrue = Postion(rowNext, veh - 1);
    vTrue = Velocity(rowNext, veh - 1);
end

if avail
    dp_rad = pTrue - egoPos + w_p;
    dv_rad = vTrue - egoVel + w_v;
    evalObs = struct('valid', true, 'p_ind', egoPos + dp_rad, 'v_ind', egoVel + dv_rad, ...
                     'delta_p_radar', dp_rad, 'delta_v_radar', dv_rad, ...
                     'd_ref', d, 'deltaUValid', deltaUValid);
    meta = struct('valid', true, 'p_true_next', pTrue, 'v_true_next', vTrue, ...
                  'w_p_next', w_p, 'w_v_next', w_v, 'd_ref', d, 'deltaUValid', deltaUValid);
else
    evalObs = struct('valid', false, 'p_ind', NaN, 'v_ind', NaN, ...
                     'delta_p_radar', NaN, 'delta_v_radar', NaN, ...
                     'd_ref', d, 'deltaUValid', deltaUValid);
    meta = struct('valid', false, 'p_true_next', NaN, 'v_true_next', NaN, ...
                  'w_p_next', 0, 'w_v_next', 0, 'd_ref', d, 'deltaUValid', deltaUValid);
end
end

function ws = open_window(veh, startStep, X0, Xa, u0, uPrev, T_hist, gateState, ...
    edgeKeys, c_latched, Vehicle_Type, Np, Ts, Q, R, F, G, lb, ub, modeSig, gateSig, obsSig, trustedSig, h_fb_prev, cth_degraded_prev)
nIn = size(edgeKeys, 1);
snap = struct( ...
    'receiver', veh, ...
    'startStep', startStep, ...
    'Np', Np, 'Ts', Ts, ...
    'Vehicle_Type', Vehicle_Type, ...
    'Q', Q, 'R', R, 'F', F, 'G', G, ...
    'lb', lb, 'ub', ub, ...
    'X0', X0, 'Xa', Xa, 'u0_warm', u0, ...
    'uApplied_prev', uPrev, ...
    'h_fb_prev', double(h_fb_prev), ...
    'cth_degraded_prev', cth_degraded_prev, ...
    'trustState', struct('T_hist', T_hist, 'gateState', gateState), ...
    'edgeKeys', edgeKeys);
sens0 = struct( ...
    'Sx', zeros(3, nIn), ...
    'Sa_p', zeros(Np + 1, nIn), ...
    'Sa_v', zeros(Np + 1, nIn), ...
    'Su_prev', zeros(1, nIn), ...
    'edgeChainValid', true(1, nIn));
ws = struct( ...
    'snapshot', snap, ...
    'c_latched', c_latched, ...
    'modeSig', modeSig, ...
    'gateSig', gateSig, ...
    'obsSig', obsSig, ...
    'trustedSig', logical(trustedSig), ...
    'sens', sens0, ...
    'count', 0, ...
    'exogTape', struct('step',{},'time',{},'rxRecords',{},'obsMeta',{}, ...
                       'trustedRefs',{},'Xdes',{},'xdesSource',{}, ...
                       'leadSafetyMeta',{},'evalNextMeta',{}, ...
                       'plantDisturbAccel',{},'plantDisturbSource',{}), ...
    'ell_hist', zeros(1, 0), ...
    'lossValid', false(1, 0), ...
    'gateMat', zeros(0, nIn), ...
    'THistMat', zeros(0, nIn), ...
    'D_ell_mat', zeros(0, nIn), ...
    'edgeGradValidMat', false(0, nIn), ...
    'invalidReasonMat', repmat("", 0, nIn), ...
    'oneSidedSignMat', zeros(0, nIn));
end

function [cNext, wRec] = settle_window(ws, closeReason, clgaOpts, Num_step, triggeredByAbnormal)
if nargin < 4 || isempty(Num_step), Num_step = Inf; end
if nargin < 5 || isempty(triggeredByAbnormal), triggeredByAbnormal = false; end
nIn = size(ws.snapshot.edgeKeys, 1);
cBefore = ws.c_latched;
validMask = ws.lossValid;
validCount = sum(validMask);

if validCount > 0
    L_win = mean(ws.ell_hist(validMask));
else
    L_win = NaN;
end

gateOpenCount = zeros(1, nIn);
if nIn > 0 && validCount > 0 && size(ws.gateMat, 1) >= numel(validMask)
    gateOpenCount = sum(ws.gateMat(validMask, :) > 0, 1);
end

winOneSidedSign = zeros(1, nIn);
if nIn > 0 && validCount > 0 && size(ws.oneSidedSignMat, 1) >= numel(validMask)
    sSub = ws.oneSidedSignMat(validMask, :);
    for m = 1:nIn
        nz = sSub(sSub(:, m) ~= 0, m);
        if ~isempty(nz)
            if all(nz > 0)
                winOneSidedSign(m) = +1;
            elseif all(nz < 0)
                winOneSidedSign(m) = -1;
            else
                winOneSidedSign(m) = NaN;
            end
        end
    end
end

q_KKT = NaN(1, nIn);
edgeValid = false(1, nIn);
invalidReason = repmat("", 1, nIn);
for m = 1:nIn
    if validCount == 0 || ~clgaOpts.enableGradient
        invalidReason(m) = "gradient_unavailable";
        continue
    end
    if all(ws.edgeGradValidMat(validMask, m))
        q_KKT(m) = mean(ws.D_ell_mat(validMask, m));
        edgeValid(m) = isfinite(q_KKT(m));
    else
        edgeValid(m) = false;
        idxBad = find(validMask & ~ws.edgeGradValidMat(:, m)', 1, 'first');
        invalidReason(m) = ws.invalidReasonMat(idxBad, m);
    end
end

cNext = cBefore;
delta = zeros(1, nIn);
qSoft = zeros(1, nIn);
updatedMask = false(1, nIn);
frozenReason = repmat("", 1, nIn);
if ~clgaOpts.enableUpdate
    frozenReason(:) = "update_disabled";
elseif validCount < clgaOpts.minValidSamples
    frozenReason(:) = "insufficient_valid_samples";
elseif isfield(clgaOpts, 'authorizationUpdateRule') && string(clgaOpts.authorizationUpdateRule) == "trust_heuristic"
    for m = 1:nIn
        if gateOpenCount(m) == 0
            frozenReason(m) = "gate_closed_full_window";
            continue
        end
        tMean = mean(ws.THistMat(validMask, m), 'omitnan');
        if ~isfinite(tMean)
            frozenReason(m) = "trust_history_unavailable";
            continue
        end
        rawStep = min(max(clgaOpts.chiCap * tMean, 0.0), clgaOpts.chiCap) - cBefore(m);
        delta(m) = min(max(rawStep, -clgaOpts.deltaMax), clgaOpts.deltaMax);
        cNext(m) = min(max(cBefore(m) + delta(m), 0.0), clgaOpts.chiCap);
        updatedMask(m) = abs(cNext(m) - cBefore(m)) > 1e-12;
    end
else
    for m = 1:nIn
        if gateOpenCount(m) == 0
            frozenReason(m) = "gate_closed_full_window";
            continue
        end
        if ~edgeValid(m) || ~isfinite(q_KKT(m))
            frozenReason(m) = "edge_gradient_invalid";
            continue
        end
        qm = q_KKT(m);
        qSoft(m) = sign(qm) * max(abs(qm) - clgaOpts.tauQ, 0.0);
        rawStep = -clgaOpts.learningRate * qSoft(m);
        if isnan(winOneSidedSign(m))
            qSoft(m) = 0;
            frozenReason(m) = "conflicting_onesided_directions";
            continue
        elseif winOneSidedSign(m) > 0 && rawStep < 0
            qSoft(m) = 0;
            frozenReason(m) = "onesided_right_inconsistent_with_decrease";
            continue
        elseif winOneSidedSign(m) < 0 && rawStep > 0
            qSoft(m) = 0;
            frozenReason(m) = "onesided_left_inconsistent_with_increase";
            continue
        end
        delta(m) = min(max(rawStep, -clgaOpts.deltaMax), clgaOpts.deltaMax);
        cNext(m) = min(max(cBefore(m) + delta(m), 0.0), clgaOpts.chiCap);
        updatedMask(m) = true;
    end
end

startStep = ws.snapshot.startStep;
endStep   = startStep + ws.count - 1;
if endStep < Num_step
    nextApplyStep = endStep + 1;
else
    nextApplyStep = NaN;
end

wRec = struct( ...
    'snapshot', ws.snapshot, ...
    'exogTape', ws.exogTape, ...
    'startStep', startStep, ...
    'endStep', endStep, ...
    'nextAuthApplyStep', nextApplyStep, ...
    'triggerTime_s', (endStep - 1) * ws.snapshot.Ts, ...
    'triggeredByAbnormalEntry', logical(triggeredByAbnormal), ...
    'closeReason', string(closeReason), ...
    'modeSig', ws.modeSig, ...
    'windowLengthActual', ws.count, ...
    'validSampleMask', validMask, ...
    'validSampleCount', validCount, ...
    'gateOpenCount', gateOpenCount, ...
    'winOneSidedSign', winOneSidedSign, ...
    'conditionalLoss', L_win, ...
    'q_KKT', q_KKT, ...
    'edgeGradValid', edgeValid, ...
    'invalidReason', invalidReason, ...
    'cBefore', cBefore, ...
    'cAfter', cNext, ...
    'qSoft', qSoft, ...
    'delta', delta, ...
    'updatedEdgeMask', updatedMask, ...
    'frozenReason', frozenReason);
end

function [x_ref, v_ref, a0, x0, v0] = build_leader_profile(Num_step, Np, Ts, override)
if isempty(override)
    [x_ref, v_ref, a0, x0, v0] = LeaderReference(Num_step, Np, Ts);
    return
end
if isstruct(override)
    reqFields = {'x0_ref', 'v0_ref', 'a0', 'x0', 'v0'};
    for ff = 1:numel(reqFields)
        if ~isfield(override, reqFields{ff}) || isempty(override.(reqFields{ff}))
            error('CLGA:InvalidLeaderProfileFields', ...
                'Custom leaderProfileOverride struct missing required field "%s".', reqFields{ff});
        end
    end
    x_ref = override.x0_ref(:); v_ref = override.v0_ref(:);
    a0 = override.a0(:); x0 = override.x0(:); v0 = override.v0(:);
    return
end
preset = lower(string(override));
n = Num_step + Np;
a_ref = zeros(n, 1);
v_ref = zeros(n, 1);
x_ref = zeros(n, 1);
v_ref(1) = 20;
if preset == "hard_braking"
    % Mild accel [1,2)s then hard braking [-4.5 m/s^2] at [3,5)s and recovery [7,9)s
    i1 = round(1/Ts) + 1; i2 = min(n, round(2/Ts));
    i3 = round(3/Ts) + 1; i4 = min(n, round(5/Ts));
    i5 = round(7/Ts) + 1; i6 = min(n, round(9/Ts));
    if i1 <= i2, a_ref(i1:i2) = 1.5; end
    if i3 <= i4, a_ref(i3:i4) = -4.5; end
    if i5 <= i6, a_ref(i5:i6) = 2.0; end
elseif preset == "sharp_brake_short"
    % Immediate strong braking starting at t=0.4s to stress short-horizon safety & terminal projection
    i1 = round(0.4/Ts) + 1; i2 = min(n, round(2.2/Ts));
    if i1 <= i2, a_ref(i1:i2) = -5.5; end
elseif preset == "lifecycle_brake"
    % Unified CTH+learning lifecycle: accel [1,2)s, cruise [2,11)s (outage [4,8)s + recover [8,11)s),
    % hard braking [-4.5 m/s^2] on [11,13)s, recovery accel [+2.0 m/s^2] on [14.5,16.5)s
    i1 = round(1/Ts) + 1;    i2 = min(n, round(2/Ts));
    i3 = round(11/Ts) + 1;   i4 = min(n, round(13/Ts));
    i5 = round(14.5/Ts) + 1; i6 = min(n, round(16.5/Ts));
    if i1 <= i2, a_ref(i1:i2) = 1.5; end
    if i3 <= i4, a_ref(i3:i4) = -4.5; end
    if i5 <= i6, a_ref(i5:i6) = 2.0; end
else
    [x_ref, v_ref, a0, x0, v0] = LeaderReference(Num_step, Np, Ts);
    return
end
% Unified Forward Euler position discretization matching VehicleDynamics and FilterCLGAInput
for k = 2:n
    x_ref(k) = x_ref(k - 1) + v_ref(k - 1) * Ts;
    v_ref(k) = max(2.0, v_ref(k - 1) + a_ref(k) * Ts);
end
a0 = a_ref(1:Num_step);
x0 = x_ref(1:Num_step);
v0 = v_ref(1:Num_step);
end

function val = simple_percentile(x, pct)
x = sort(x(isfinite(x)));
if isempty(x)
    val = NaN;
    return
end
idx = max(1, min(numel(x), ceil((pct / 100) * numel(x))));
val = x(idx);
end

function scenario = normalize_clga_scenario(scenario)
if nargin < 1 || isempty(scenario)
    scenario = struct('attack_type', "none");
end
if ~isfield(scenario, 'attack_type')
    scenario.attack_type = "none";
end
if ~isfield(scenario, 'attack_edges')
    scenario.attack_edges = zeros(0, 2);
end
if ~isfield(scenario, 'attack_starts')
    scenario.attack_starts = zeros(0, 1);
end
if ~isfield(scenario, 'attack_ends')
    scenario.attack_ends = zeros(0, 1);
end
if ~isfield(scenario, 'attack_type_by_edge') || isempty(scenario.attack_type_by_edge)
    scenario.attack_type_by_edge = repmat(string(scenario.attack_type), size(scenario.attack_edges, 1), 1);
end
scenario.attack_type = string(scenario.attack_type);
scenario.attack_edges = double(scenario.attack_edges);
scenario.attack_starts = double(scenario.attack_starts(:));
scenario.attack_ends = double(scenario.attack_ends(:));
scenario.attack_type_by_edge = string(scenario.attack_type_by_edge(:));
if ~isfield(scenario, 'attack_pulses')
    scenario.attack_pulses = struct([]);
end
if ~isfield(scenario, 'half_open_attack_intervals')
    scenario.half_open_attack_intervals = true;
end
end
