function safety = FilterCLGAInput(uCmd, X0, Vehicle_Type, Ts, lb1, ub1, leadObs, clgaOpts)
% FilterCLGAInput Module C: Verifiable short-horizon safety supervisor for
% 3rd-order longitudinal dynamics with actuator lag, predecessor worst-case
% braking, independent sensor uncertainty, and analytical boundary derivatives.
%
% Implements CLGA V2.5 Eqs. (24), (25), (25a) and Stage 1 Interface Contract 4.
%
% Inputs:
%   uCmd         : scalar nominal first-step command from main DMPC
%   X0           : 1x3 ego actual state [p, v, T]
%   Vehicle_Type : 1x7 [Mass, R, g, f, Eta, Ca, Tao]
%   Ts           : sampling period (s)
%   lb1, ub1     : scalar actuator torque box bounds [u_min, u_max]
%   leadObs      : struct with independent predecessor observation:
%                  available (logical), pos_obs, vel_obs,
%                  errorBound ([e_p_max, e_v_max], optional), and ageSteps
%   clgaOpts     : struct from CLGADefaultOptions()
%
% Outputs:
%   safety : struct containing:
%     uCmd, uApplied, intervened (logical),
%     safetyStatus ("proven_nonempty"|"proven_empty"|"unproven_within_budget"|"unverified_no_lead_obs"|"disabled"),
%     mode ("unfiltered"|"box_lower_saturated"|"box_upper_saturated"|
%           "safety_upper_active"|"emergency_empty_safe_set"|"unproven_backup"|"unverified_no_lead_backup"),
%     leadObservationSource and leadObservationAge identify retained observations,
%     intervalCertified (logical), uSafeLower, uSafeUpper,
%     minCertifiedGap, activeHorizonStep, secondMinGap,
%     gradValid (logical), gradInvalidReason (string),
%     duApplied_duCmd (scalar), duApplied_dX0 (1x3), duApplied_dXi (1x2)

X0 = reshape(double(X0), 1, 3);
Vehicle_Type = reshape(double(Vehicle_Type), 1, 7);
uCmd = double(uCmd);
lb1 = double(lb1);
ub1 = double(ub1);

safety = empty_safety_result(uCmd, lb1, ub1);

if ~isfinite(uCmd)
    safety.uApplied = lb1;
    safety.intervened = true;
    safety.safetyStatus = "invalid_command";
    safety.mode = "emergency_invalid_command";
    safety.gradValid = false;
    safety.gradInvalidReason = "nonfinite_uCmd";
    return
end

% If safety filter disabled or no independent lead observation available
hasLead = isstruct(leadObs) && isfield(leadObs, 'available') && logical(leadObs.available) && ...
          isfield(leadObs, 'pos_obs') && isfinite(leadObs.pos_obs) && ...
          isfield(leadObs, 'vel_obs') && isfinite(leadObs.vel_obs);

if ~clgaOpts.enableSafetyFilter
    safety.safetyStatus = "disabled";
    safety.uSafeLower = lb1;
    safety.uSafeUpper = ub1;
    safety.intervalCertified = true;
    safety = apply_box_only(safety, uCmd, lb1, ub1, clgaOpts.safetySwitchTol);
    return
end
if ~hasLead
    safety = degrade_uncertified_backup(safety, uCmd, lb1, "no_independent_lead_observation");
    safety.safetyStatus = "unverified_no_lead_obs";
    safety.mode = "unverified_no_lead_backup";
    return
end

ageSteps = 0;
if isfield(leadObs, 'ageSteps') && ~isempty(leadObs.ageSteps)
    ageSteps = double(leadObs.ageSteps);
end
maxAgeSteps = 0;
if isfield(clgaOpts, 'safetyStaleMaxSteps')
    maxAgeSteps = double(clgaOpts.safetyStaleMaxSteps);
end
if ~isscalar(ageSteps) || ~isfinite(ageSteps) || ageSteps < 0 || ...
        ageSteps ~= round(ageSteps) || ageSteps > maxAgeSteps
    safety = degrade_uncertified_backup(safety, uCmd, lb1, "lead_observation_expired_or_invalid");
    safety.safetyStatus = "unverified_no_lead_obs";
    safety.mode = "unverified_no_lead_backup";
    return
end
safety.leadObservationAge = ageSteps;
if ageSteps > 0
    safety.leadObservationSource = "retained_independent_observation";
else
    safety.leadObservationSource = "current_independent_observation";
end

Ns = clgaOpts.safetyHorizon;
dMin = double(clgaOpts.dMin);
dAccelMax = double(clgaOpts.egoDisturbAccelMax);

% Validate actual error bound used for safety certification (explicit leadObs.errorBound
% takes precedence and is NEVER silently replaced if invalid; otherwise validate clgaOpts.radarErrorBound)
if isfield(leadObs, 'errorBound')
    ebRaw = leadObs.errorBound;
    if ~is_valid_error_bound(ebRaw)
        safety = degrade_uncertified_backup(safety, uCmd, lb1, "invalid_explicit_lead_error_bound");
        return
    end
    errB = reshape(double(ebRaw), 1, 2);
elseif isstruct(clgaOpts) && isfield(clgaOpts, 'radarErrorBound') && is_valid_error_bound(clgaOpts.radarErrorBound)
    errB = reshape(double(clgaOpts.radarErrorBound), 1, 2);
else
    safety = degrade_uncertified_backup(safety, uCmd, lb1, "invalid_options_radar_error_bound");
    return
end

if ~isscalar(Ns) || ~isfinite(Ns) || Ns < 1 || Ns ~= round(Ns) || ...
   ~isfinite(Ts) || Ts <= 0 || ~isfinite(lb1) || ~isfinite(ub1) || lb1 > ub1 || ...
   ~isfinite(dMin) || ~isfinite(dAccelMax) || any(~isfinite(Vehicle_Type)) || ...
   Vehicle_Type(1) <= 0 || Vehicle_Type(2) <= 0 || Vehicle_Type(5) <= 0 || Vehicle_Type(7) <= 0
    safety = degrade_uncertified_backup(safety, uCmd, lb1, "nonfinite_or_invalid_safety_parameters");
    return
end

if isfield(leadObs, 'leadType') && strlength(string(leadObs.leadType)) > 0
    leadType = string(leadObs.leadType);
else
    leadType = "vehicle";
end
safety.leadType = leadType;

% Model-aligned predecessor braking & velocity envelope
if leadType == "leader_v0"
    aLeadMin  = clgaOpts.v0WorstBrake;
    aRollLead = 0.0;
    kDragLead = 0.0;
    vMinLead  = clgaOpts.v0MinVelocity;
    vLeadDomMin = clgaOpts.v0MinVelocity - 1e-9;
else
    aLeadMin = clgaOpts.leadWorstBrake + clgaOpts.leadDisturbAccelMin;
    if isfield(clgaOpts, 'leadRollDecel') && ~isempty(clgaOpts.leadRollDecel)
        if ~is_valid_nonnegative_scalar(clgaOpts.leadRollDecel)
            safety = degrade_uncertified_backup(safety, uCmd, lb1, "invalid_lead_roll_bound");
            return
        end
        aRollLead = double(clgaOpts.leadRollDecel);
    else
        aRollLead = Vehicle_Type(3) * Vehicle_Type(4); % g * f
    end
    if isfield(clgaOpts, 'leadDragCoeffMax') && ~isempty(clgaOpts.leadDragCoeffMax)
        if ~is_valid_nonnegative_scalar(clgaOpts.leadDragCoeffMax)
            safety = degrade_uncertified_backup(safety, uCmd, lb1, "invalid_lead_drag_bound");
            return
        end
        kDragLead = double(clgaOpts.leadDragCoeffMax);
    else
        kDragLead = max(0.001, Vehicle_Type(6) / Vehicle_Type(1));
    end
    vMinLead = clgaOpts.leadMinVelocity;
    vLeadDomMin = clgaOpts.safetyModelVelMin;
end

% Explicit model applicability domain check before safety certification
vDomMax = clgaOpts.safetyModelVelMax;
vDomMin = clgaOpts.safetyModelVelMin;
egoDragK = Vehicle_Type(6) / Vehicle_Type(1);
% Certification must cover every predecessor speed allowed by the radar
% error bound, not just the measured value. A declared physical velocity
% floor may be used to intersect that uncertainty interval.
vLeadObs = double(leadObs.vel_obs);
vLeadUncertaintyLower = vLeadObs - errB(2);
vLeadUncertaintyUpper = vLeadObs + errB(2);
if isfinite(vMinLead)
    vLeadUncertaintyLower = max(vLeadUncertaintyLower, vMinLead);
end
domainOk = all(isfinite(X0)) && ...
           (X0(2) >= vDomMin) && (X0(2) <= vDomMax) && ...
           (X0(3) >= lb1 - 1e-6) && (X0(3) <= ub1 + 1e-6) && ...
           (vLeadObs >= vLeadDomMin) && (vLeadObs <= vDomMax) && ...
           all(isfinite([vLeadUncertaintyLower, vLeadUncertaintyUpper])) && ...
           (vLeadUncertaintyLower >= vLeadDomMin) && ...
           (vLeadUncertaintyUpper <= vDomMax) && ...
           (vLeadUncertaintyLower <= vLeadUncertaintyUpper) && ...
           (1 - 2 * Ts * kDragLead * max(0.0, vLeadUncertaintyUpper) > 0) && ...
           (1 - 2 * Ts * egoDragK  * max(0.0, X0(2)) > 0);
if ~domainOk
    safety.safetyStatus = "out_of_model_domain";
    safety.mode = "out_of_model_domain_backup";
    safety.intervalCertified = false;
    safety.uSafeLower = NaN;
    safety.uSafeUpper = NaN;
    safety.uApplied = lb1;
    safety.intervened = (abs(lb1 - uCmd) > 0);
    safety.gradValid = false;
    safety.gradInvalidReason = "state_out_of_model_domain";
    return
end

% -------------------------------------------------------------------------
% 1. Worst-case predecessor rollout (unified Forward Euler + physics envelope)
% -------------------------------------------------------------------------
pLead0 = double(leadObs.pos_obs) - errB(1);
vLeadRaw0 = double(leadObs.vel_obs) - errB(2);
if isfinite(vMinLead) && vLeadRaw0 <= vMinLead
    vLead0 = vMinLead;
    dvCur_dXi = [0, 0];
else
    vLead0 = vLeadRaw0;
    dvCur_dXi = [0, 1];
end
pLead = zeros(Ns, 1);
vLead = zeros(Ns, 1);
dpLead_dXi = zeros(Ns, 2); % wrt [pos_obs, vel_obs]

pCur = pLead0;
vCur = vLead0;
dpCur_dXi = [1, 0];

for h = 1:(ageSteps + Ns)
    pNext = pCur + Ts * vCur;
    dpNext_dXi = dpCur_dXi + Ts * dvCur_dXi;

    % Monotone worst-case velocity lower bound matching VehicleDynamics / V0:
    % v_{h+1} = v_h + Ts * (aLeadMin - aRollLead - kDragLead * v_h^2)
    dv_dvCur = 1 - 2 * Ts * kDragLead * vCur;
    vRaw = vCur + Ts * (aLeadMin - aRollLead - kDragLead * (vCur ^ 2));
    if isfinite(vMinLead) && vRaw <= vMinLead
        vNext = vMinLead;
        dvNext_dXi = [0, 0];
    else
        vNext = vRaw;
        dvNext_dXi = dv_dvCur * dvCur_dXi;
    end
    if ~isfinite(vNext) || vNext < vLeadDomMin || vNext > vDomMax
        safety.safetyStatus = "out_of_model_domain";
        safety.mode = "out_of_model_domain_backup";
        safety.intervalCertified = false;
        safety.uSafeLower = NaN;
        safety.uSafeUpper = NaN;
        safety.uApplied = lb1;
        safety.intervened = (abs(lb1 - uCmd) > 0);
        safety.gradValid = false;
        safety.gradInvalidReason = "lead_rollout_left_model_domain";
        safety.certificationFailureReason = safety.gradInvalidReason;
        return
    end
    if h > ageSteps
        idx = h - ageSteps;
        pLead(idx) = pNext;
        vLead(idx) = vNext;
        dpLead_dXi(idx, :) = dpNext_dXi;
    end

    pCur = pNext;
    vCur = vNext;
    dpCur_dXi = dpNext_dXi;
    dvCur_dXi = dvNext_dXi;
end
safety.pLeadLowerBound = pLead;
safety.vLeadLowerBound = vLead;
if any(~isfinite(pLead)) || any(~isfinite(vLead))
    safety = degrade_uncertified_backup(safety, uCmd, lb1, "nonfinite_lead_lower_bound");
    return
end

% -------------------------------------------------------------------------
% 2. Conservative interval rollout & monotonicity certification on [lb1, ub1]
% -------------------------------------------------------------------------
uBackup = lb1; % max_brake backup policy
[gapMinLow, ~, monoLow, gapsLow] = eval_point_gap(lb1, X0, Vehicle_Type, Ts, Ns, uBackup, dAccelMax, pLead, dMin, false, vDomMin, vDomMax);
[gapMinHigh, ~, monoHigh, gapsHigh] = eval_point_gap(ub1, X0, Vehicle_Type, Ts, Ns, uBackup, dAccelMax, pLead, dMin, false, vDomMin, vDomMax);
if ~isfinite(gapMinLow) || ~isfinite(gapMinHigh) || any(~isfinite(gapsLow)) || any(~isfinite(gapsHigh))
    safety = degrade_uncertified_backup(safety, uCmd, lb1, "certified_rollout_out_of_model_domain_or_nonfinite");
    return
end
monoCertified = monoLow && monoHigh && (Ts / Vehicle_Type(7) > 0) && (Ts / Vehicle_Type(7) <= 1);

if gapMinLow < 0 && monoCertified
    % Even full braking from step 0 fails to keep certified gap >= 0
    safety.safetyStatus = "proven_empty";
    safety.mode = "emergency_empty_safe_set";
    safety.intervalCertified = true;
    safety.uSafeLower = NaN;
    safety.uSafeUpper = NaN;
    safety.uApplied = lb1;
    safety.intervened = (abs(safety.uApplied - uCmd) > 0);
    safety.minCertifiedGap = gapMinLow;
    safety.gradValid = false;
    safety.gradInvalidReason = "safe_set_proven_empty";
    return
end

if monoCertified
    % Monotonicity holds: K_safe = [lb1, uUpper] is provably an interval (Eq. 25)
    safety.intervalCertified = true;
    safety.safetyStatus = "proven_nonempty";
    safety.uSafeLower = lb1;

    if gapMinHigh >= 0
        % Entire actuator box [lb1, ub1] is certified safe!
        safety.uSafeUpper = ub1;
        safety = apply_box_only(safety, uCmd, lb1, ub1, clgaOpts.safetySwitchTol);
        [gapApp, hAct, ~, gapsApp] = eval_point_gap(safety.uApplied, X0, Vehicle_Type, Ts, Ns, uBackup, dAccelMax, pLead, dMin, false, vDomMin, vDomMax);
        safety.minCertifiedGap = gapApp;
        safety.activeHorizonStep = hAct;
        safety = verify_certificate_finiteness(safety, uCmd, lb1, gapsApp);
        return
    end

    % Otherwise gapMinLow >= 0 > gapMinHigh: bisect unique safe upper bound uBarSafe
    lo = lb1;
    hi = ub1;
    for iter = 1:clgaOpts.safetyBisectionIters
        mid = 0.5 * (lo + hi);
        [gMid, ~, ~, gMidVec] = eval_point_gap(mid, X0, Vehicle_Type, Ts, Ns, uBackup, dAccelMax, pLead, dMin, false, vDomMin, vDomMax);
        if ~isfinite(gMid) || any(~isfinite(gMidVec))
            safety = degrade_uncertified_backup(safety, uCmd, lb1, "nonfinite_bisection_gap");
            return
        end
        if gMid >= 0
            lo = mid;
        else
            hi = mid;
        end
    end
    uBarSafe = lo;
    safety.uSafeUpper = uBarSafe;

    swTol = clgaOpts.safetySwitchTol;
    if uCmd < lb1 - swTol
        safety.uApplied = lb1;
        safety.intervened = true;
        safety.mode = "box_lower_saturated";
        safety.duApplied_duCmd = 0;
        safety.duApplied_dX0 = [0, 0, 0];
        safety.duApplied_dXi = [0, 0];
        safety.gradValid = true;
    elseif uCmd > uBarSafe + swTol
        % State-dependent safety upper bound is strictly active (Eq. 25a!)
        safety.uApplied = uBarSafe;
        safety.intervened = true;
        safety.mode = "safety_upper_active";
        safety.duApplied_duCmd = 0;

        [~, hAct, ~, gapsVec, dpEgo_du0, dpEgo_dX0] = eval_point_gap( ...
            uBarSafe, X0, Vehicle_Type, Ts, Ns, uBackup, dAccelMax, pLead, dMin, true, vDomMin, vDomMax);
        safety.minCertifiedGap = gapsVec(hAct);
        safety.activeHorizonStep = hAct;

        % Check uniqueness of active horizon step h* (non-smooth if two horizons tie)
        otherGaps = gapsVec;
        otherGaps(hAct) = Inf;
        secondMin = min(otherGaps);
        safety.secondMinGap = secondMin;

        denom = dpEgo_du0(hAct);
        if abs(denom) > 1e-12 && (secondMin - gapsVec(hAct)) > clgaOpts.safetyActiveHorizonTol
            % Implicit Function Theorem on pLead(h*) - pEgo(h*; uBar, X0) - dMin = 0
            safety.duApplied_dX0 = -(dpEgo_dX0(hAct, :) / denom);
            safety.duApplied_dXi = +(dpLead_dXi(hAct, :) / denom);
            safety.gradValid = true;
        else
            safety.duApplied_dX0 = [NaN, NaN, NaN];
            safety.duApplied_dXi = [NaN, NaN];
            safety.gradValid = false;
            safety.gradInvalidReason = "safety_active_horizon_tie_or_singular";
        end
    elseif abs(uCmd - uBarSafe) <= swTol
        % Genuine non-smooth switching boundary between uCmd and state-dependent uBarSafe < ub1
        safety.uApplied = min(max(uCmd, lb1), uBarSafe);
        safety.intervened = (abs(safety.uApplied - uCmd) > 0);
        safety.mode = "switching_boundary";
        safety.gradValid = false;
        safety.gradInvalidReason = "uCmd_near_safety_switching_boundary";
    else
        % Pass-through on [lb1, uBarSafe - swTol): main DMPC enforces lb1 <= uCmd <= ub1
        safety.uApplied = min(max(uCmd, lb1), uBarSafe);
        safety.intervened = false;
        safety.mode = "unfiltered";
        safety.duApplied_duCmd = 1;
        safety.duApplied_dX0 = [0, 0, 0];
        safety.duApplied_dXi = [0, 0];
        safety.gradValid = true;
    end
    [gapApp, hAct, ~, gapsApp] = eval_point_gap(safety.uApplied, X0, Vehicle_Type, Ts, Ns, uBackup, dAccelMax, pLead, dMin, false, vDomMin, vDomMax);
    safety.minCertifiedGap = gapApp;
    safety.activeHorizonStep = hAct;
    safety = verify_certificate_finiteness(safety, uCmd, lb1, gapsApp);
    return
end

% -------------------------------------------------------------------------
% 3. Non-monotone fallback: rigorous 1D interval-enclosure search
% -------------------------------------------------------------------------
[certStatus, certIntervals] = certified_interval_search( ...
    lb1, ub1, X0, Vehicle_Type, Ts, Ns, uBackup, dAccelMax, pLead, dMin, ...
    clgaOpts.safetyGridIntervals, clgaOpts.safetyBisectionIters, vDomMin, vDomMax);

safety.safetyStatus = certStatus;
safety.intervalCertified = false;
if certStatus == "proven_nonempty" && ~isempty(certIntervals)
    % Project uCmd onto union of certified safe sub-intervals
    bestDist = Inf;
    bestU = lb1;
    for ii = 1:size(certIntervals, 1)
        cand = min(max(uCmd, certIntervals(ii, 1)), certIntervals(ii, 2));
        if abs(cand - uCmd) < bestDist
            bestDist = abs(cand - uCmd);
            bestU = cand;
        end
    end
    safety.uSafeLower = min(certIntervals(:, 1));
    safety.uSafeUpper = max(certIntervals(:, 2));
    safety.uApplied = bestU;
    safety.intervened = (abs(bestU - uCmd) > 0);
    if ~safety.intervened
        safety.mode = "unfiltered";
        safety.duApplied_duCmd = 1;
        safety.gradValid = true;
    else
        safety.mode = "certified_subinterval_projection";
        safety.gradValid = false;
        safety.gradInvalidReason = "nonmonotone_subinterval_boundary";
    end
    [safety.minCertifiedGap, safety.activeHorizonStep, ~, gapsSub] = eval_point_gap( ...
        safety.uApplied, X0, Vehicle_Type, Ts, Ns, uBackup, dAccelMax, pLead, dMin, false, vDomMin, vDomMax);
    safety = verify_certificate_finiteness(safety, uCmd, lb1, gapsSub);
else
    safety.uApplied = lb1;
    safety.intervened = true;
    safety.mode = ternary_str(certStatus == "proven_empty", "emergency_empty_safe_set", "unproven_backup");
    safety.gradValid = false;
    safety.gradInvalidReason = string(certStatus);
    safety.minCertifiedGap = gapMinLow;
end
end

% =========================================================================
% Worst-Case Ego Rollout & Exact Sensitivities for Safety Certificate
% =========================================================================
function [minGap, hAct, monoOk, gaps, dp_du0, dp_dX0] = eval_point_gap( ...
    u0, X0, Vehicle_Type, Ts, Ns, uBackup, dAccelMax, pLead, dMin, computeJac, vDomMin, vDomMax)

Mass = Vehicle_Type(1); Radius = Vehicle_Type(2); g = Vehicle_Type(3);
f = Vehicle_Type(4); Eta = Vehicle_Type(5); Ca = Vehicle_Type(6); Tao = Vehicle_Type(7);

p = X0(1); v = X0(2); T = X0(3);
gaps = zeros(Ns, 1);
monoOk = true;

if computeJac
    dp_du0 = zeros(Ns, 1);
    dp_dX0 = zeros(Ns, 3);
    dp_u = 0; dv_u = 0; dT_u = 0;
    dp_x = [1, 0, 0]; dv_x = [0, 1, 0]; dT_x = [0, 0, 1];
else
    dp_du0 = [];
    dp_dX0 = [];
end

c_vt = Ts * Eta / (Mass * Radius);
c_vv = 2 * Ts * Ca / Mass;
c_tt = 1 - Ts / Tao;
c_tu = Ts / Tao;

for h = 1:Ns
    uh = u0;
    if h >= 2
        uh = uBackup;
    end
    a_vv = 1 - c_vv * v;
    if a_vv <= 0
        monoOk = false;
    end
    [pNext, vNom, TNext] = VehicleDynamics(uh, Ts, p, v, T, Mass, Radius, g, f, Eta, Ca, Tao);
    vNext = vNom + Ts * dAccelMax;
    if ~isfinite(vNext) || vNext < vDomMin || vNext > vDomMax
        gaps(:) = NaN;
        minGap = NaN;
        hAct = NaN;
        monoOk = false;
        return
    end

    if computeJac
        dp_u_n = dp_u + Ts * dv_u;
        dv_u_n = a_vv * dv_u + c_vt * dT_u;
        dT_u_n = c_tt * dT_u + (h == 1) * c_tu;

        dp_x_n = dp_x + Ts * dv_x;
        dv_x_n = a_vv * dv_x + c_vt * dT_x;
        dT_x_n = c_tt * dT_x;

        dp_du0(h) = dp_u_n;
        dp_dX0(h, :) = dp_x_n;

        dp_u = dp_u_n; dv_u = dv_u_n; dT_u = dT_u_n;
        dp_x = dp_x_n; dv_x = dv_x_n; dT_x = dT_x_n;
    end

    p = pNext; v = vNext; T = TNext;
    gaps(h) = pLead(h) - p - dMin;
end

if any(~isfinite(gaps))
    minGap = NaN;
    hAct = NaN;
    monoOk = false;
else
    [minGap, hAct] = min(gaps);
end
end

function [status, certIntervals] = certified_interval_search( ...
    lb1, ub1, X0, Vehicle_Type, Ts, Ns, uBackup, dAccelMax, pLead, dMin, nGrid, maxRefines, vDomMin, vDomMax)

if any(~isfinite(pLead)) || ~isfinite(dMin) || ~isfinite(lb1) || ~isfinite(ub1)
    status = "unproven_within_budget";
    certIntervals = zeros(0, 2);
    return
end

edges = linspace(lb1, ub1, nGrid + 1);
queue = [edges(1:end-1)', edges(2:end)'];
certIntervals = zeros(0, 2);
hasUnknown = false;

for depth = 1:maxRefines
    nextQueue = zeros(0, 2);
    for k = 1:size(queue, 1)
        a = queue(k, 1);
        b = queue(k, 2);
        [gapLo, gapHi] = interval_enclosure_gap(a, b, X0, Vehicle_Type, Ts, Ns, uBackup, dAccelMax, pLead, dMin, vDomMin, vDomMax);
        if ~isfinite(gapLo) || ~isfinite(gapHi)
            hasUnknown = true;
        elseif gapLo >= 0
            certIntervals(end+1, :) = [a, b]; %#ok<AGROW>
        elseif gapHi < 0
            % Proven unsafe on entire [a, b]
        else
            if depth < maxRefines && (b - a) > 1e-6
                m = 0.5 * (a + b);
                nextQueue(end+1, :) = [a, m]; %#ok<AGROW>
                nextQueue(end+1, :) = [m, b]; %#ok<AGROW>
            else
                hasUnknown = true;
            end
        end
    end
    queue = nextQueue;
    if isempty(queue)
        break
    end
end

if ~isempty(certIntervals)
    status = "proven_nonempty";
elseif ~hasUnknown
    status = "proven_empty";
else
    status = "unproven_within_budget";
end
end

function [minGapLo, minGapHi] = interval_enclosure_gap(a, b, X0, Vehicle_Type, Ts, Ns, uBackup, dAccelMax, pLead, dMin, vDomMin, vDomMax)
Mass = Vehicle_Type(1); Radius = Vehicle_Type(2); g = Vehicle_Type(3);
f = Vehicle_Type(4); Eta = Vehicle_Type(5); Ca = Vehicle_Type(6); Tao = Vehicle_Type(7);
pLo = X0(1); pHi = X0(1);
vLo = X0(2); vHi = X0(2);
TLo = X0(3); THi = X0(3);

minGapLo = Inf;
minGapHi = Inf;
c_vt = Ts * Eta / (Mass * Radius);
c_tt = 1 - Ts / Tao;
c_tu = Ts / Tao;

for h = 1:Ns
    if h == 1
        uLo = a; uHi = b;
    else
        uLo = uBackup; uHi = uBackup;
    end
    pLoN = pLo + Ts * vLo;
    pHiN = pHi + Ts * vHi;

    % vNext = v - (Ts*Ca/Mass)*v^2 + c_vt*T - Ts*g*f + Ts*dAccelMax
    % Quadratic g(v) = v - k*v^2 is concave, evaluate at endpoints & vertex
    kDrag = Ts * Ca / Mass;
    vCand = [vLo, vHi];
    vStar = 1 / (2 * max(kDrag, eps));
    if vStar > vLo && vStar < vHi
        vCand(end+1) = vStar; %#ok<AGROW>
    end
    gv = vCand - kDrag * (vCand .^ 2);
    vLoN = min(gv) + c_vt * TLo - Ts * g * f + Ts * dAccelMax;
    vHiN = max(gv) + c_vt * THi - Ts * g * f + Ts * dAccelMax;
    if ~isfinite(vLoN) || ~isfinite(vHiN) || vLoN < vDomMin || vHiN > vDomMax
        minGapLo = NaN;
        minGapHi = NaN;
        return
    end

    tTerms = [c_tt * TLo, c_tt * THi];
    uTerms = [c_tu * uLo, c_tu * uHi];
    TLoN = min(tTerms) + min(uTerms);
    THiN = max(tTerms) + max(uTerms);

    pLo = pLoN; pHi = pHiN;
    vLo = vLoN; vHi = vHiN;
    TLo = TLoN; THi = THiN;

    % gap = pLead - pEgo - dMin => lower bound uses pHi, upper bound uses pLo
    minGapLo = min(minGapLo, pLead(h) - pHi - dMin);
    minGapHi = min(minGapHi, pLead(h) - pLo - dMin);
end
end

function safety = apply_box_only(safety, uCmd, lb1, ub1, swTol)
% When the full actuator box [lb1, ub1] is certified safe (or safety filter
% is disabled), any uCmd in [lb1, ub1] from main DMPC passes through cleanly
% (main DMPC's own KKT enforces lb1 <= uCmd <= ub1 and checks complementarity).
% Only commands strictly outside [lb1, ub1] trigger box saturation.
if uCmd < lb1 - swTol
    safety.uApplied = lb1;
    safety.intervened = true;
    safety.mode = "box_lower_saturated";
    safety.duApplied_duCmd = 0;
    safety.gradValid = true;
elseif uCmd > ub1 + swTol
    safety.uApplied = ub1;
    safety.intervened = true;
    safety.mode = "box_upper_saturated";
    safety.duApplied_duCmd = 0;
    safety.gradValid = true;
else
    safety.uApplied = min(max(uCmd, lb1), ub1);
    safety.intervened = false;
    safety.mode = "unfiltered";
    safety.duApplied_duCmd = 1;
    safety.gradValid = true;
end
safety.duApplied_dX0 = [0, 0, 0];
safety.duApplied_dXi = [0, 0];
end

function safety = empty_safety_result(uCmd, lb1, ub1)
safety = struct( ...
    'uCmd', uCmd, ...
    'uApplied', NaN, ...
    'intervened', false, ...
    'safetyStatus', "uninitialized", ...
    'mode', "uninitialized", ...
    'intervalCertified', false, ...
    'uSafeLower', lb1, ...
    'uSafeUpper', ub1, ...
    'minCertifiedGap', NaN, ...
    'activeHorizonStep', NaN, ...
    'secondMinGap', NaN, ...
    'gradValid', false, ...
    'gradInvalidReason', "", ...
    'certificationFailureReason', "", ...
    'duApplied_duCmd', 0, ...
    'duApplied_dX0', [0, 0, 0], ...
    'duApplied_dXi', [0, 0], ...
    'leadType', "unknown", ...
    'leadObservationSource', "unavailable", ...
    'leadObservationAge', NaN, ...
    'pLeadLowerBound', [], ...
    'vLeadLowerBound', []);
end

function tf = is_valid_error_bound(eb)
tf = isnumeric(eb) && isreal(eb) && numel(eb) == 2 && ...
     all(isfinite(double(eb(:)))) && all(double(eb(:)) >= 0);
end

function safety = degrade_uncertified_backup(safety, uCmd, lb1, reason)
safety.safetyStatus = "unproven_within_budget";
safety.mode = "unproven_backup";
safety.intervalCertified = false;
safety.uSafeLower = NaN;
safety.uSafeUpper = NaN;
safety.uApplied = lb1;
safety.intervened = (abs(lb1 - uCmd) > 0);
safety.minCertifiedGap = NaN;
safety.activeHorizonStep = NaN;
safety.secondMinGap = NaN;
safety.duApplied_duCmd = 0;
safety.duApplied_dX0 = [NaN, NaN, NaN];
safety.duApplied_dXi = [NaN, NaN];
safety.gradValid = false;
safety.gradInvalidReason = string(reason);
safety.certificationFailureReason = string(reason);
end

function tf = is_valid_nonnegative_scalar(value)
tf = isnumeric(value) && isreal(value) && isscalar(value) && isfinite(value) && value >= 0;
end

function safety = verify_certificate_finiteness(safety, uCmd, lb1, gapsVec)
if isempty(safety.pLeadLowerBound) || any(~isfinite(safety.pLeadLowerBound)) || ...
   isempty(safety.vLeadLowerBound) || any(~isfinite(safety.vLeadLowerBound)) || ...
   ~isfinite(safety.minCertifiedGap) || any(~isfinite(gapsVec)) || ...
   ~isfinite(safety.uApplied) || ~isfinite(safety.uSafeLower) || ~isfinite(safety.uSafeUpper)
    safety = degrade_uncertified_backup(safety, uCmd, lb1, "nonfinite_certificate_postcheck");
end
end

function s = ternary_str(cond, a, b)
if cond
    s = string(a);
else
    s = string(b);
end
end
