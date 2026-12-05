function [opts, userOpts] = CLGADefaultOptions(userOpts, trust_params, topology, Num_veh)
% CLGADefaultOptions Normalize and document CLGA V2.5 configuration options.
%
% Separates CLGA V2.5 parameters from legacy TrustParameters (which already
% defines alpha/rho) and SimulateTPF local variables (such as H). Every
% parameter records whether it comes from the calibrated baseline or an
% experimental V2.5 setting so saved MAT files remain self-describing.

if nargin < 1 || isempty(userOpts)
    userOpts = struct();
end
% The second output exposes the overrides for callers that will normalize
% again with the actual topology, fleet size and calibrated trust parameters.
presetName = "";
if ischar(userOpts) || isstring(userOpts)
    if ~((ischar(userOpts) && isrow(userOpts)) || (isstring(userOpts) && isscalar(userOpts))) || ...
            ~isequal(string(userOpts), "paper_formal")
        error('CLGA:UnknownPreset', 'Unknown CLGA preset. Use paper_formal or an options struct.');
    end
    presetName = "paper_formal";
    userOpts = struct( ...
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
        'fallbackTimeHeadway', 0.8, ...
        'fallbackNominalSpeed', 20.0, ...
        'fallbackCTHActivationMode', "degraded_communication", ...
        'fallbackCTHRampTime', 0.8, ...
        'dMin', 5.0, ...
        'safetyHorizon', 5, ...
        'leadWorstBrake', -6.0, ...
        'v0WorstBrake', -6.0, ...
        'radarSeed', 202601);
end
if nargin < 2 || isempty(trust_params)
    trust_params = TrustParameters();
end
if nargin < 3 || isempty(topology)
    topology = "TPF";
else
    topology = upper(string(topology));
end
if nargin < 4 || isempty(Num_veh)
    Num_veh = 15;
end

opts = struct();
opts.enabled = true;
opts.version = "CLGA_V2.5_Stage1";

% Authorization and window update settings (Section 2, Eq. 6 & Eq. 39)
opts.initialAuthorization = 1.0;        % c_ij[0] in [0, chiCap]
opts.chiCap = 1.0;                      % upper authorization cap <= 1
opts.windowLength = 10;                 % H: nominal evaluation window length (steps)
opts.minValidSamples = 5;               % minimum valid samples required for update
opts.learningRate = 0.1;                % alpha > 0
opts.tauQ = 0.05;                       % engineering deadzone >= 0
opts.deltaMax = 0.15;                   % per-window change clip > 0
opts.enableUpdate = false;              % Stage 1 default: fixed authorization until KKT-vs-FD verified
opts.enableGradient = true;             % compute per-step directional KKT sensitivity
opts.resetWindowOnGradChainBreak = false;      % settle a broken chain before the next sample
opts.resetWindowOnModeChange = true;    % truncate/reset evaluation window on gate/obs mode transition
opts.authorizationMode = "dual_channel";% "dual_channel" (Eq. 6) or "running_only" (ablation with fixed terminal weight)
opts.authorizationUpdateRule = "kkt_gradient"; % "kkt_gradient" (Eq. 39) or "trust_heuristic" (Method §12.5 no-directional-gradient ablation)
opts.fixedTerminalAuth = 1.0;           % fixed c_ter used ONLY when authorizationMode=="running_only"
opts.disableTerminalGrad = false;       % ablation switch: omit DyStar from KKT RHS (Case 6 & Section 6)
opts.enableBoundaryReducedKKT = true;   % rank-revealing constraint reduction when active projection hits boundary LICQ

% Scenario & perturbation hooks for Section 3 & Section 6 experiments
opts.leaderProfileOverride = [];        % [] (default), "hard_braking", or struct(x0_ref,v0_ref,a0,x0,v0)
opts.plantDisturbAccel = 0.0;           % additive actual-plant acceleration disturbance (m/s^2, scalar or step vector)
opts.slowDriftRate = [0.35, 0.25];      % [pos_drift (m/s), vel_drift (m/s^2)] for "slow_drift" attack type

% Observability, sensor quality, and Running/Fallback weights (Eqs. 2, 4-10)
opts.rhoSens = 1.0;                     % offline-calibrated independent sensor quality in [0, 1]
opts.Qfb = diag([trust_params.Qs, trust_params.Qs_v]); % zero-change baseline control; overrideable
opts.fallbackTimeHeadway = 0.0;         % explicit experimental CTH local stabilization h_fb (s); 0 = constant spacing
opts.fallbackNominalSpeed = 20.0;       % nominal cruise speed v_nom (m/s) where CTH spacing equals d
opts.fallbackCTHActivationMode = "always"; % "always", "degraded_gate", or "degraded_communication"
opts.fallbackCTHEnterWeight = 0.02;      % enter when the largest effective channel weight is at or below this
opts.fallbackCTHRecoverWeight = 0.10;    % leave only at or above this weight
opts.fallbackCTHRampTime = 0.0;         % s, explicit ramp transition time for degraded_gate CTH (0 = hard switch)
opts.forceCloseCommGate = false;        % explicit test option: force g_ij(k) = 0 on all ordinary V2V edges
opts.forceCloseCommGateIntervals = zeros(0, 2); % optional Mx2 [t_start, t_end) intervals forcing g_ij(k)=0
opts.radarNoiseStd = [0.0, 0.0];        % [sigma_p (m), sigma_v (m/s)]
opts.radarNoiseMode = "unbounded_gaussian"; % "unbounded_gaussian" (default), "clipped_gaussian", or "uniform_bounded"
opts.radarNoiseClip = [Inf, Inf];       % [clip_p (m), clip_v (m/s)] half-width / clip limit for bounded sim noise
opts.radarErrorBound = [0.0, 0.0];      % [e_p_max (m), e_v_max (m/s)] declared bound used by safety filter
opts.radarSeed = 202601;                % deterministic RNG seed for radar noise generation
opts.observablePolicy = "immediate_predecessor"; % j == i-1 observable unless occluded
opts.occlusionSchedule = struct([]);    % optional array of struct('receiver',i,'sender',j,'t_start',a,'t_end',b)
opts.v0AvailableSchedule = struct([]);  % optional overrides for V0 availability
if topology == "TPF"
    % Zheng TPF explicitly declares V1 and V2 as receiving trusted V0; V3+ have Q=0 and no V0 pinning.
    opts.trustedLeaderVehicles = intersect([1, 2], 1:Num_veh);
else
    % TPLF explicitly declares all vehicles as having a trusted V0 channel by default.
    opts.trustedLeaderVehicles = 1:Num_veh;
end
opts.v0LossFallbackPolicy = "local_assumed"; % "local_assumed" or "constant_velocity_ego"

% DPF gating & unobservable-edge evidence policy (Section 1A & 3A)
opts.admissionMode = "dpf";                    % "dpf" or "packet_gate_only"
opts.unobservableDpfPolicy = "overlap_physics"; % uses cross-packet time-shift overlap + sender physics envelope
opts.unobservableFirstPacketGate = true;        % gate for first valid unobservable packet before overlap exists
opts.enableHysteresisGate = false;              % optional trust-threshold hysteresis gate
opts.gateOffTrustThreshold = 0.15;              % T_hist below which gate closes (if hysteresis enabled)
opts.gateOnTrustThreshold = 0.35;               % T_hist above which gate reopens (if hysteresis enabled)

% Terminal projection (Module B, Eqs. 16-21)
opts.W_T = diag([1 / (20^2), 1 / (5^2)]);       % positive definite 2x2 output projection weight on [p, v]
opts.R_U = [];                                  % positive definite Np x Np witness weight (default eye(Np))
opts.terminalTolPos = 1e-4;                     % m
opts.terminalTolVel = 1e-4;                     % m/s
opts.terminalTolEq = 1e-4;                      % N*m equilibrium torque residual |T_N - h(v_N)|
opts.terminalTolBound = 1e-8;                   % N*m input box residual
opts.terminalTolDyn = 1e-10;                    % rollout verification consistency tolerance
opts.interiorBoxMargin = 1e-4;                  % strict interior margin for Eq. (21)
opts.interiorRankTol = 1e-6;                    % minimum singular value for full row rank 3 of d(p_T,v_T,e_T)/dU
opts.projFdEps = 1e-4;                          % step size for Eq. (20a) active-projection directional FD
opts.projFdEpsList = [1e-3, 1e-4, 1e-5];        % multi-step convergence check grid
opts.runSecondaryWitnessOnFeasible = false;     % when Step 1 already solved min ||U-Uref||_RU s.t. feasible, skip redundant solve
opts.fallbackTerminalStrategy = "equilibrium_cruise"; % "equilibrium_cruise" or "none" when |A_i^T| == 0
opts.projectionMaxStarts = 6;                   % deterministic multi-start cap
opts.projectionWarmStartWitness = false;       % prefer the shifted prior terminal witness
opts.projectionLayer1EarlyStop = false;         % optional: stop Layer-1 SQP after first converged feasible start
opts.terminalDiffMode = "strict_forward_consistent"; % strict FD, fast FD, or safeguarded analytical_layer1_kkt
opts.terminalBlendAlpha = 1.0;                  % explicit terminal candidate blend y_in = alpha*y_raw + (1-alpha)*Xa(end,:); 1.0 = original

% Main DMPC solver settings for CLGA V2.5 (Module C, Eq. 23)
opts.useAnalyticalGradients = true;             % pass exact analytical objective/constraint gradients to fmincon
opts.mainOptimalityTol = 1e-8;
opts.mainConstraintTol = 1e-8;
opts.mainStepTol = 1e-10;

% Short-horizon safety filter (Module C, Eqs. 24-25a)
opts.enableSafetyFilter = true;
opts.dMin = 5.0;                                % m, certified minimum inter-vehicle gap
opts.safetyHorizon = 5;                         % N_s >= 3 to reflect 3rd-order torque->vel->pos lag
opts.safetyStaleMaxSteps = 5;                   % maximum age of a retained independent observation
opts.leadWorstBrake = -6.0;                     % m/s^2, ordinary predecessor torque-deceleration lower bound (AccMin)
opts.v0WorstBrake = -6.0;                       % m/s^2, kinematic leader V0 deceleration lower bound
opts.v0MinVelocity = 0.0;                       % m/s, kinematic leader V0 velocity floor
opts.leadRollDecel = [];                        % m/s^2, rolling resistance g*f (auto-filled from fleet model; default 0.098)
opts.leadDragCoeffMax = [];                     % 1/m, fleet max Ca/Mass (auto-filled from fleet model; default 0.001)
opts.leadDisturbAccelMin = 0.0;                 % m/s^2, worst-case negative predecessor disturbance (<= 0)
opts.leadMinVelocity = -Inf;                    % m/s, ordinary predecessor velocity lower bound (-Inf matches unclamped VehicleDynamics)
opts.safetyModelVelMin = -15.0;                 % m/s, declared model validity domain lower velocity bound
opts.safetyModelVelMax = 50.0;                  % m/s, declared model validity domain upper velocity bound
opts.egoDisturbAccelMax = 0.0;                  % m/s^2, declared worst-case forward acceleration disturbance bound
opts.validateDisturbanceEnvelope = true;        % verify plant disturbance & design braking bounds lie in declared envelope
opts.backupPolicy = "max_brake";                % u_bk = u_min for h >= 1
opts.safetyGridIntervals = 16;                  % initial interval partition count for certified rollout
opts.safetyBisectionIters = 32;                 % bisection iterations for safety boundary certification
opts.safetySwitchTol = 1e-5;                    % non-smooth switching boundary band
opts.safetyActiveHorizonTol = 1e-5;             % margin for unique active horizon step h*
opts.v1LeadSafetyEnabled = true;                % allow V1 safety check against observed V0 when available

% Closed-loop task loss and replay (Module D, Eqs. 27-28, 38a)
opts.q_d = 1.0;
opts.q_v = 1.0;
opts.q_du = 0.1;
opts.d_s = 20.0;                                % m, spacing error normalization scale
opts.v_s = 5.0;                                 % m/s, velocity error normalization scale
opts.u_s = 1000.0;                              % N*m, torque change normalization scale
opts.lossUseCTHSpacing = false;                 % explicit experimental option: align learning-loss spacing target to d + h_fb*(v_ego_next - v_nom)
opts.firstStepDeltaUPolicy = "equilibrium_init"; % "equilibrium_init" (u_prev=h(v0)) or "missing"
opts.fdEpsList = [1e-3, 1e-4, 1e-5];            % multi-epsilon FD verification grid
opts.enableAbnormalTrackingEvent = true;        % post-commit abnormal car-following window truncation (Method §9.3)
opts.abnormalSpacingThreshold = 5.0;            % m, pre-declared |e_d_ind| entry threshold
opts.abnormalRelVelThreshold = 3.0;             % m/s, pre-declared |e_v_ind| entry threshold
opts.abnormalSpacingRecoverThreshold = 4.0;     % m, pre-declared |e_d_ind| recovery threshold (<= entry)
opts.abnormalRelVelRecoverThreshold = 2.4;      % m/s, pre-declared |e_v_ind| recovery threshold (<= entry)

% Directional KKT differentiation & validity screening (Module E, Eqs. 31-40)
opts.kktActiveTol = 1e-5;
opts.kktMultiplierTol = 1e-6;
opts.kktCondTol = 1e12;
opts.tauKKT = 1e-3;                             % Eq. (40) KKT residual screen
opts.tauPred = 1e-6;                            % Eq. (40) 1-step dynamics mismatch screen
opts.tauLinRes = 1e-4;                          % Eq. (33) linear solve residual screen
opts.hessianMode = "exact";                     % "exact" analytical Lagrangian Hessian or "fd_grad"
opts.branchSwitchMultiStepRatio = 0.5;          % secondary step ratio for verifying one-sided FD on branch switches
opts.branchSwitchAbsTol = 1e-4;                 % absolute tolerance for multi-step one-sided stability check
opts.branchSwitchRelTol = 1e-2;                 % relative tolerance for multi-step one-sided stability check

% Apply user overrides
if isstruct(userOpts)
    fnames = fieldnames(userOpts);
    for k = 1:numel(fnames)
        fn = fnames{k};
        opts.(fn) = userOpts.(fn);
    end
end

% Retain the origin of an automatically supplied zero across normalization.
opts.plantDisturbAccelFromDefault = ~isfield(userOpts, 'plantDisturbAccel') || ...
    (isfield(userOpts, 'plantDisturbAccelFromDefault') && ...
     isequal(userOpts.plantDisturbAccelFromDefault, true) && isequal(opts.plantDisturbAccel, 0.0));

% Validate core invariants
opts.enabled = logical(opts.enabled);
opts.enableUpdate = logical(opts.enableUpdate);
opts.enableGradient = logical(opts.enableGradient);
opts.enableSafetyFilter = logical(opts.enableSafetyFilter);
opts.lossUseCTHSpacing = logical(opts.lossUseCTHSpacing);
opts.fallbackCTHActivationMode = lower(string(opts.fallbackCTHActivationMode));
assert(any(opts.fallbackCTHActivationMode == ["always", "degraded_gate", "degraded_communication"]), ...
    'CLGA:InvalidCTHActivationMode', 'Invalid fallbackCTHActivationMode.');
opts.admissionMode = lower(string(opts.admissionMode));
assert(isscalar(opts.admissionMode) && any(opts.admissionMode == ["dpf", "packet_gate_only"]), ...
    'CLGA:InvalidAdmissionMode', 'Unknown admissionMode.');
opts.authorizationUpdateRule = lower(string(opts.authorizationUpdateRule));
assert(any(opts.authorizationUpdateRule == ["kkt_gradient", "trust_heuristic"]), ...
    'CLGA:InvalidAuthUpdateRule', 'authorizationUpdateRule must be "kkt_gradient" or "trust_heuristic".');
validateattributes(opts.fallbackCTHEnterWeight, {'numeric'}, {'real', 'scalar', 'finite', '>=', 0, '<', 1});
validateattributes(opts.fallbackCTHRecoverWeight, {'numeric'}, ...
    {'real', 'scalar', 'finite', '>', opts.fallbackCTHEnterWeight, '<=', 1});
opts.radarNoiseMode = lower(string(opts.radarNoiseMode));
assert(any(opts.radarNoiseMode == ["unbounded_gaussian", "clipped_gaussian", "uniform_bounded"]), ...
    'CLGA:InvalidRadarNoiseMode', 'radarNoiseMode must be "unbounded_gaussian", "clipped_gaussian", or "uniform_bounded".');
assert(isnumeric(opts.radarErrorBound) && isreal(opts.radarErrorBound) && ...
       numel(opts.radarErrorBound) == 2 && all(isfinite(double(opts.radarErrorBound(:)))) && ...
       all(double(opts.radarErrorBound(:)) >= 0), ...
       'CLGA:InvalidRadarErrorBound', ...
       'radarErrorBound must be two finite, nonnegative real numbers [e_p_max, e_v_max].');
opts.radarErrorBound = reshape(double(opts.radarErrorBound), 1, 2);
assert(isnumeric(opts.radarNoiseStd) && isreal(opts.radarNoiseStd) && ...
       numel(opts.radarNoiseStd) == 2 && all(isfinite(double(opts.radarNoiseStd(:)))) && ...
       all(double(opts.radarNoiseStd(:)) >= 0), ...
       'CLGA:InvalidRadarNoiseStd', ...
       'radarNoiseStd must be two finite, nonnegative real numbers [sigma_p, sigma_v].');
opts.radarNoiseStd = reshape(double(opts.radarNoiseStd), 1, 2);
opts.terminalDiffMode = lower(string(opts.terminalDiffMode));
assert(isscalar(opts.terminalDiffMode) && any(opts.terminalDiffMode == ...
    ["strict_forward_consistent", "fast_single_start", "analytical_layer1_kkt"]), ...
    'CLGA:InvalidTerminalDiffMode', 'Unknown terminalDiffMode.');
validateattributes(opts.resetWindowOnGradChainBreak, {'logical','numeric'}, {'scalar','binary'});
opts.resetWindowOnGradChainBreak = logical(opts.resetWindowOnGradChainBreak);
assert(isnumeric(opts.terminalBlendAlpha) && isreal(opts.terminalBlendAlpha) && ...
       isscalar(opts.terminalBlendAlpha) && isfinite(double(opts.terminalBlendAlpha)) && ...
       double(opts.terminalBlendAlpha) >= 0.0 && double(opts.terminalBlendAlpha) <= 1.0, ...
       'CLGA:InvalidTerminalBlendAlpha', 'terminalBlendAlpha must be a finite real scalar in [0, 1].');
opts.terminalBlendAlpha = double(opts.terminalBlendAlpha);
opts.enableAbnormalTrackingEvent = logical(opts.enableAbnormalTrackingEvent);
assert(opts.abnormalSpacingThreshold > 0 && isfinite(opts.abnormalSpacingThreshold) && ...
       opts.abnormalRelVelThreshold > 0 && isfinite(opts.abnormalRelVelThreshold) && ...
       opts.abnormalSpacingRecoverThreshold >= 0 && opts.abnormalSpacingRecoverThreshold <= opts.abnormalSpacingThreshold && ...
       opts.abnormalRelVelRecoverThreshold >= 0 && opts.abnormalRelVelRecoverThreshold <= opts.abnormalRelVelThreshold, ...
       'CLGA:InvalidAbnormalThresholds', 'Abnormal tracking entry/recovery thresholds must be finite, positive, and recover <= entry.');
assert(opts.chiCap > 0 && opts.chiCap <= 1, 'CLGA:InvalidChiCap', 'chiCap must be in (0, 1].');
assert(all(opts.initialAuthorization >= 0 & opts.initialAuthorization <= opts.chiCap), ...
    'CLGA:InvalidInitAuth', 'initialAuthorization must lie in [0, chiCap].');
assert(opts.windowLength >= 1 && opts.windowLength == round(opts.windowLength), ...
    'CLGA:InvalidWindowLength', 'windowLength must be a positive integer.');
assert(opts.minValidSamples >= 1 && opts.minValidSamples <= opts.windowLength, ...
    'CLGA:InvalidMinValid', 'minValidSamples must be in [1, windowLength].');
assert(opts.learningRate > 0 && opts.tauQ >= 0 && opts.deltaMax > 0, ...
    'CLGA:InvalidUpdateParams', 'learningRate>0, tauQ>=0, deltaMax>0 required.');
assert(opts.rhoSens >= 0 && opts.rhoSens <= 1, ...
    'CLGA:InvalidRhoSens', 'rhoSens must lie in [0, 1].');
assert(isequal(size(opts.W_T), [2, 2]) && all(eig(0.5*(opts.W_T + opts.W_T')) > 0), ...
    'CLGA:InvalidWT', 'W_T must be a 2x2 positive definite matrix.');
assert(isequal(size(opts.Qfb), [2, 2]) && all(eig(0.5*(opts.Qfb + opts.Qfb')) >= -1e-12), ...
    'CLGA:InvalidQfb', 'Qfb must be a 2x2 positive semidefinite matrix.');
assert(opts.safetyHorizon >= 3, 'CLGA:InvalidSafetyHorizon', ...
    'safetyHorizon must be >= 3 to account for 3rd-order torque->velocity->position lag.');
validateattributes(opts.safetyStaleMaxSteps, {'numeric'}, ...
    {'real', 'scalar', 'finite', 'integer', 'nonnegative'});
assert(opts.fallbackTimeHeadway >= 0 && isfinite(opts.fallbackTimeHeadway), ...
    'CLGA:InvalidFallbackHeadway', 'fallbackTimeHeadway must be finite and nonnegative.');
assert(opts.fallbackCTHRampTime >= 0 && isfinite(opts.fallbackCTHRampTime), ...
    'CLGA:InvalidFallbackRampTime', 'fallbackCTHRampTime must be finite and nonnegative.');
assert(opts.egoDisturbAccelMax >= 0 && isfinite(opts.egoDisturbAccelMax), ...
    'CLGA:InvalidDisturbBound', 'egoDisturbAccelMax must be finite and nonnegative.');
assert(isfinite(opts.leadWorstBrake) && isfinite(opts.v0WorstBrake) && ...
    isfinite(opts.leadDisturbAccelMin) && ...
    opts.leadWorstBrake <= 0 && opts.v0WorstBrake <= 0 && opts.leadDisturbAccelMin <= 0, ...
    'CLGA:InvalidBrakeBound', 'leadWorstBrake, v0WorstBrake, and leadDisturbAccelMin must be <= 0.');
for field = {'leadRollDecel', 'leadDragCoeffMax'}
    value = opts.(field{1});
    assert(isempty(value) || (isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0), 'CLGA:InvalidLeadResistanceBound', ...
        '%s must be empty or a finite nonnegative scalar.', field{1});
end
assert(isnumeric(opts.leadMinVelocity) && isreal(opts.leadMinVelocity) && ...
    isscalar(opts.leadMinVelocity) && isinf(opts.leadMinVelocity) && opts.leadMinVelocity < 0, ...
    'CLGA:UnverifiedFleetVelocityFloor', ...
    'VehicleDynamics has no ordinary-vehicle velocity clamp; use v0MinVelocity for the leader.');
assert(isfinite(opts.safetyModelVelMin) && isfinite(opts.safetyModelVelMax) && ...
    opts.safetyModelVelMax > opts.safetyModelVelMin, ...
    'CLGA:InvalidModelVelDomain', 'safetyModelVelMax must exceed safetyModelVelMin.');

% Record post-calibration TrustParameters and explicit provenance metadata
opts.trust_params_loaded = trust_params;
qfbIsDefault = ~isfield(userOpts, 'Qfb');
opts.provenance = struct( ...
    'preset', presetName, ...
    'trust_params_source', "TrustParameters() overlaid with RiskFusion_v2_Calibration.mat", ...
    'Qfb_source', ternary_str(qfbIsDefault, "baseline_diag(Qs,Qs_v)_from_calibrated_TrustParameters", "user_experimental_override"), ...
    'fallbackTimeHeadway_s', opts.fallbackTimeHeadway, ...
    'fallbackNominalSpeed_mps', opts.fallbackNominalSpeed, ...
    'fallbackCTHActivationMode', opts.fallbackCTHActivationMode, ...
    'fallbackCTHEnterWeight', opts.fallbackCTHEnterWeight, ...
    'fallbackCTHRecoverWeight', opts.fallbackCTHRecoverWeight, ...
    'fallbackCTHRampTime_s', opts.fallbackCTHRampTime, ...
    'lossUseCTHSpacing', opts.lossUseCTHSpacing, ...
    'declaredEgoDisturbAccelMax_mps2', opts.egoDisturbAccelMax, ...
    'radarNoiseMode', opts.radarNoiseMode, ...
    'declaredRadarErrorBound', reshape(double(opts.radarErrorBound), 1, 2), ...
    'safetyStaleMaxSteps', opts.safetyStaleMaxSteps, ...
    'admissionMode', opts.admissionMode, ...
    'terminalDiffMode', opts.terminalDiffMode, ...
    'projectionWarmStartWitness', logical(opts.projectionWarmStartWitness), ...
    'resetWindowOnGradChainBreak', opts.resetWindowOnGradChainBreak, ...
    'terminalBlendAlpha', opts.terminalBlendAlpha, ...
    'enableHysteresisGate', logical(opts.enableHysteresisGate), ...
    'gateThresholds', [opts.gateOffTrustThreshold, opts.gateOnTrustThreshold], ...
    'enableAbnormalTrackingEvent', opts.enableAbnormalTrackingEvent, ...
    'abnormalEntryThresholds', [opts.abnormalSpacingThreshold, opts.abnormalRelVelThreshold], ...
    'abnormalRecoverThresholds', [opts.abnormalSpacingRecoverThreshold, opts.abnormalRelVelRecoverThreshold], ...
    'window_and_learning_source', "experimental_setting_V2.5", ...
    'W_T_and_scales_source', "experimental_setting_matching_legacy_d_and_v_scales", ...
    'safety_parameters_source', "experimental_setting_AccMin_matched", ...
    'loss_weights_source', "experimental_setting_V2.5", ...
    'tolerances_source', "experimental_setting_V2.5", ...
    'authorizationMode', string(opts.authorizationMode), ...
    'authorizationUpdateRule', string(opts.authorizationUpdateRule), ...
    'fixedTerminalAuth', opts.fixedTerminalAuth, ...
    'disableTerminalGrad', logical(opts.disableTerminalGrad), ...
    'topology', topology, ...
    'Num_veh', Num_veh);
end

function s = ternary_str(cond, a, b)
if cond
    s = string(a);
else
    s = string(b);
end
end
