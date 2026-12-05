function row = SummarizeCLGAExperimentMetrics(matFile, label, wallTimeSec)
% SummarizeCLGAExperimentMetrics Extract unified Section 6 metrics from either
% a legacy Proposed MAT or a CLGA V2.5 MAT file.
%
% Reports:
%   - Platoon spacing/velocity RMS & Peak, neighbor-to-neighbor peak amplification
%   - Control input variation (Delta u) RMS & Peak, minimum spacing & collision
%   - Solver failures, fallbacks, projections, witness recovery, safety interventions,
%     safe-set nonempty rate, gradient valid rate
%   - Authorization c min/mean/max, updated window count
%   - Timing: per-veh-step median/P95/max, platoon-step median/P95/max, >Ts count,
%     KKT factorizations, extra terminal solves
%   - For labeled attack runs: FPR & FNR (positive = active attack/loss on edge;
%     alarm = lambda_run < 0.90 || gate == 0), split by observable vs unobservable.

S = load(matFile);
if isfield(S, 'Position')
    P = S.Position;
else
    P = S.Postion;
end
V = S.Velocity;
U = S.U;
Num_step = size(P, 1);
Num_veh  = size(P, 2);
Ts = S.Ts;
ctrlIdx = 2:Num_step;

% Inter-vehicle physical gaps
gaps = [S.x0(:) - P(:, 1), P(:, 1:end-1) - P(:, 2:end)];
if isfield(S, 'spacing_error')
    se = S.spacing_error;
else
    se = gaps - S.d;
end
if isfield(S, 'velocity_error')
    ve = S.velocity_error;
else
    ve = V - S.v0(:);
end
minSpacing = min(gaps, [], 'all', 'omitnan');
collision = any(gaps <= 0, 'all');

% Universal common external fixed-20m closed-loop task loss (comparable across ALL methods)
vLeadMat = [S.v0(ctrlIdx), V(ctrlIdx, 1:end-1)];
eD_ext = gaps(ctrlIdx, :) - S.d;
eV_ext = vLeadMat - V(ctrlIdx, :);
if isfield(S, 'Torque')
    du_ext = [U(2, :) - S.Torque(1, :); diff(U(ctrlIdx, :), 1, 1)];
else
    du_ext = [zeros(1, Num_veh); diff(U(ctrlIdx, :), 1, 1)];
end
commonTaskLossFix20 = mean(1.0 * (eD_ext / 20.0).^2 + 1.0 * (eV_ext / 5.0).^2 + 0.1 * (du_ext / 1000.0).^2, 'all', 'omitnan');

% Spacing & velocity RMS and Peak (platoon-wide and per-vehicle)
edRms = sqrt(mean(se(ctrlIdx, :).^2, 'all', 'omitnan'));
edPeak = max(abs(se(ctrlIdx, :)), [], 'all', 'omitnan');
evRms = sqrt(mean(ve(ctrlIdx, :).^2, 'all', 'omitnan'));
evPeak = max(abs(ve(ctrlIdx, :)), [], 'all', 'omitnan');
% A receiver is directly attacked if any of its incoming scenario edges was active.
attacked = false(1, Num_veh);
if isfield(S, 'attack_configuration') && isfield(S.attack_configuration, 'attack_edges') && ...
        ~isempty(S.attack_configuration.attack_edges) && isfield(S, 'attack_edge_history')
    receivers = S.attack_configuration.attack_edges(:, 1);
    active = any(S.attack_edge_history(ctrlIdx, :), 1);
    attacked(receivers(active)) = true;
end
edAttackedRms = sqrt(mean(eD_ext(:, attacked).^2, 'all', 'omitnan'));
edHealthyRms = sqrt(mean(eD_ext(:, ~attacked).^2, 'all', 'omitnan'));
evLocalRms = sqrt(mean(eV_ext.^2, 'all', 'omitnan'));


edPeakByVeh = max(abs(se(ctrlIdx, :)), [], 1);
evPeakByVeh = max(abs(ve(ctrlIdx, :)), [], 1);
edAmpRatios = edPeakByVeh(2:end) ./ max(edPeakByVeh(1:end-1), 1e-6);
evAmpRatios = evPeakByVeh(2:end) ./ max(evPeakByVeh(1:end-1), 1e-6);
maxEdAmp = max(edAmpRatios);
maxEvAmp = max(evAmpRatios);

% Control input variation |u(k) - u(k-1)| (for k >= 3, avoiding U(1,:)=0 artifact)
duMat = diff(U(ctrlIdx, :), 1, 1);
duRms = sqrt(mean(duMat.^2, 'all', 'omitnan'));
duPeak = max(abs(duMat), [], 'all', 'omitnan');

% Solver / fallback / projection / timing
if isfield(S, 'solver_hist') && isfield(S.solver_hist, 'solver_solution_ok')
    solverFail = sum(~S.solver_hist.solver_solution_ok(ctrlIdx, :), 'all');
elseif isfield(S, 'Exitflg')
    solverFail = sum(S.Exitflg(ctrlIdx, :) <= 0, 'all');
else
    solverFail = 0;
end
if isfield(S, 'fallback_used')
    fallbackCnt = sum(S.fallback_used(ctrlIdx, :), 'all');
elseif isfield(S, 'fallback_history')
    fallbackCnt = sum(S.fallback_history(ctrlIdx, :), 'all');
else
    fallbackCnt = 0;
end
if isfield(S, 'terminal_projection_used_history')
    projCnt = sum(S.terminal_projection_used_history(ctrlIdx, :), 'all');
else
    projCnt = 0;
end
if isfield(S, 'wall_clock_time_per_control_step')
    stepWall = S.wall_clock_time_per_control_step(ctrlIdx);
elseif isfield(S, 'solve_time_history')
    stepWall = sum(S.solve_time_history(ctrlIdx, :), 2, 'omitnan');
else
    stepWall = NaN(numel(ctrlIdx), 1);
end
stepWallMed = median(stepWall, 'omitnan');
stepWallP95 = simple_pct(stepWall, 95);
stepWallMax = max(stepWall, [], 'omitnan');
platoonStepsOverTs = sum(stepWall > Ts, 'all');

isCLGA = isfield(S, 'clga_results');
% Time-headway error uses the headway actually applied on each vehicle-step.
h_fb_used = 0.0;
v_nom_used = 20.0;
layer1KktAccepted = NaN;
layer1KktOnActive = NaN;
layer1KktMean = NaN;
activeKktMean = NaN;
activeTermFdMean = NaN;
chainBreakWindows = NaN;
timingMeans = NaN(1, 7);
rawQ = zeros(0, 1);
softQ = zeros(0, 1);
deadzoneCount = 0;
freezeDisturb = 0;
freezeBranch = 0;
hasGradientWindows = false;
tauQ = NaN;

if isCLGA && isfield(S, 'clga_options')
    if isfield(S.clga_options, 'fallbackTimeHeadway') && ~isempty(S.clga_options.fallbackTimeHeadway)
        h_fb_used = double(S.clga_options.fallbackTimeHeadway);
    end
    if isfield(S.clga_options, 'fallbackNominalSpeed') && ~isempty(S.clga_options.fallbackNominalSpeed)
        v_nom_used = double(S.clga_options.fallbackNominalSpeed);
    end
end
hEffective = h_fb_used * ones(numel(ctrlIdx), Num_veh);
if isCLGA && isfield(S.clga_results, 'h_fb_eff_hist') && ...
        isequal(size(S.clga_results.h_fb_eff_hist), size(P))
    hEffective = S.clga_results.h_fb_eff_hist(ctrlIdx, :);
elseif isCLGA && isfield(S.clga_options, 'fallbackCTHActivationMode') && ...
        string(S.clga_options.fallbackCTHActivationMode) ~= "always" && h_fb_used > 0
    % A conditional policy cannot be reconstructed without its headway history.
    hEffective(:) = NaN;
end
edCthMat = gaps(ctrlIdx, :) - (S.d + hEffective .* (V(ctrlIdx, :) - v_nom_used));
edCthRms = sqrt(mean(edCthMat.^2, 'all', 'omitnan'));
edCthPeak = max(abs(edCthMat), [], 'all', 'omitnan');

gradientEnabled = NaN;
gradEdgeValidRate = NaN;
gradEdgeEvaluated = NaN;
gradEdgeValid = NaN;
if isCLGA
    cr = S.clga_results;
    witnessValidRate = mean(cr.proj_valid_hist(ctrlIdx, :), 'all');
    safetyIntCnt = sum(cr.safety_intervened_hist(ctrlIdx, :), 'all');
    stMat = cr.safety_status_hist(ctrlIdx, :);
    safeCntNonEmpty  = sum(stMat == "proven_nonempty", 'all');
    safeCntEmpty     = sum(stMat == "proven_empty", 'all');
    safeCntNoLeadObs = sum(stMat == "unverified_no_lead_obs", 'all');
    safeCntNoLeadObsV0  = sum(stMat(:, 1) == "unverified_no_lead_obs", 'all');
    safeCntNoLeadObsOrd = sum(stMat(:, 2:end) == "unverified_no_lead_obs", 'all');
    if isfield(cr, 'safety_observation_source_hist')
        safetySource = cr.safety_observation_source_hist(ctrlIdx, :);
        safeCntRetainedLeadObs = sum(safetySource == "retained_independent_observation", 'all');
    else
        safeCntRetainedLeadObs = NaN;
    end
    safeCntOutDomain = sum(stMat == "out_of_model_domain", 'all');
    safeCntUnproven  = sum(stMat == "unproven_within_budget", 'all');
    if isfield(cr, 'cth_active_hist') && ~isempty(cr.cth_active_hist)
        cthActiveVehSteps = sum(logical(cr.cth_active_hist(ctrlIdx, :)), 'all');
    elseif h_fb_used > 0
        cthActiveVehSteps = numel(ctrlIdx) * Num_veh;
    else
        cthActiveVehSteps = 0;
    end
    safeNonEmptyRate = mean(stMat == "proven_nonempty", 'all');
    gradValidRate = mean(cr.grad_valid_hist(ctrlIdx, :), 'all');
    if isfield(S, 'clga_options') && isfield(S.clga_options, 'enableGradient')
        gradientEnabled = double(logical(S.clga_options.enableGradient));
        if gradientEnabled == 0
            gradValidRate = NaN;
            gradEdgeEvaluated = 0;
            gradEdgeValid = 0;
        elseif isfield(cr, 'edge_grad_valid_hist') && isfield(S, 'topology_edges')
            gradEdgeValid = 0;
            for e = 1:size(S.topology_edges, 1)
                receiver = S.topology_edges(e, 1);
                sender = S.topology_edges(e, 2);
                gradEdgeValid = gradEdgeValid + sum(cr.edge_grad_valid_hist(ctrlIdx, receiver, sender), 'all');
            end
            gradEdgeEvaluated = numel(ctrlIdx) * size(S.topology_edges, 1);
            if gradEdgeEvaluated > 0
                gradEdgeValidRate = gradEdgeValid / gradEdgeEvaluated;
            end
        end
    end
    kktFactTotal = sum(cr.kkt_factorization_hist(ctrlIdx, :), 'all');
    extraTermTotal = sum(cr.extra_terminal_solves_hist(ctrlIdx, :), 'all');
    if isfield(cr, 'per_veh_complete_step_time_hist')
        vehTimes = cr.per_veh_complete_step_time_hist(ctrlIdx, :);
    else
        vehTimes = cr.per_veh_step_time_hist(ctrlIdx, :);
        for field = {'kkt_step_time_hist', 'window_settle_time_hist'}
            if isfield(cr, field{1})
                phaseTimes = cr.(field{1})(ctrlIdx, :);
                phaseTimes(~isfinite(phaseTimes)) = 0;
                vehTimes = vehTimes + phaseTimes;
            end
        end
    end
    vehMed = median(vehTimes, 'all', 'omitnan');
    vehP95 = simple_pct(vehTimes(:), 95);
    vehMax = max(vehTimes, [], 'all', 'omitnan');
    vehExceedTs = sum(vehTimes > Ts, 'all');
    meanTaskLoss = mean(cr.task_loss_hist(ctrlIdx, :), 'all', 'omitnan');

    timingMeans = summarize_timing_means(cr, ctrlIdx, vehTimes);

    refP95    = get_field_pct(cr, 'ref_time_hist', ctrlIdx, 95);
    projP95   = get_field_pct(cr, 'proj_solve_time_hist', ctrlIdx, 95);
    projMax   = get_field_max(cr, 'proj_solve_time_hist', ctrlIdx);
    projS1Max = get_field_max(cr, 'proj_step1_time_hist', ctrlIdx);
    projL1P95 = get_field_pct(cr, 'proj_layer1_time_hist', ctrlIdx, 95);
    projL1Max = get_field_max(cr, 'proj_layer1_time_hist', ctrlIdx);
    projL2Max = get_field_max(cr, 'proj_layer2_time_hist', ctrlIdx);
    dmpcP95   = get_field_pct(cr, 'dmpc_solve_time_hist', ctrlIdx, 95);
    safeP95   = get_field_pct(cr, 'safety_time_hist', ctrlIdx, 95);
    kktP95    = get_field_pct(cr, 'kkt_step_time_hist', ctrlIdx, 95);
    kktMax    = get_field_max(cr, 'kkt_step_time_hist', ctrlIdx);
    winSetP95 = get_field_pct(cr, 'window_settle_time_hist', ctrlIdx, 95);
    winSetMax = get_field_max(cr, 'window_settle_time_hist', ctrlIdx);

    actProjMask = S.terminal_projection_used_history(ctrlIdx, :);
    if isfield(cr, 'proj_layer1_kkt_status_hist')
        kktStatus = cr.proj_layer1_kkt_status_hist(ctrlIdx, :);
        layer1KktAccepted = nnz(actProjMask & kktStatus == "accepted");
        kktMeasured = actProjMask & kktStatus ~= "" & kktStatus ~= "not_requested";
        layer1KktOnActive = nnz(kktMeasured);
        if any(kktMeasured, 'all') && isfield(cr, 'proj_layer1_sensitivity_time_hist')
            elapsed = cr.proj_layer1_sensitivity_time_hist(ctrlIdx, :);
            layer1KktMean = mean(elapsed(kktMeasured), 'omitnan');
        end
    end
    if isfield(cr, 'kkt_step_time_hist')
        elapsed = cr.kkt_step_time_hist(ctrlIdx, :);
        activeKktMean = mean(elapsed(actProjMask), 'omitnan');
    end
    if isfield(cr, 'term_fd_time_hist')
        elapsed = cr.term_fd_time_hist(ctrlIdx, :);
        activeTermFdMean = mean(elapsed(actProjMask), 'omitnan');
    end

    if any(actProjMask, 'all') && isfield(cr, 'proj_layer1_time_hist')
        l1Sub = cr.proj_layer1_time_hist(ctrlIdx, :);
        projL1MeanAct = mean(l1Sub(actProjMask), 'omitnan');
    else
        projL1MeanAct = 0.0;
    end
    if any(actProjMask, 'all') && isfield(cr, 'proj_layer1_exitflag_hist')
        efSub = cr.proj_layer1_exitflag_hist(ctrlIdx, :);
        projL1ConvRate = mean(efSub(actProjMask) > 0, 'omitnan');
    else
        projL1ConvRate = NaN;
    end
    if any(actProjMask, 'all') && isfield(cr, 'proj_layer1_starts_eval_hist')
        stSub = cr.proj_layer1_starts_eval_hist(ctrlIdx, :);
        projL1MeanStarts = mean(stSub(actProjMask), 'omitnan');
    else
        projL1MeanStarts = NaN;
    end

    % Window-by-window safety predecessor position envelope coverage check
    cov = audit_safety_envelope_coverage(S, cr);

    cVals = cr.c_hist(ctrlIdx, :, :);
    cVals = cVals(isfinite(cVals));
    if isempty(cVals)
        cMin = NaN; cMean = NaN; cMax = NaN;
    else
        cMin = min(cVals); cMean = mean(cVals); cMax = max(cVals);
    end
    if isfield(S, 'clga_options') && isfield(S.clga_options, 'tauQ')
        tauQ = S.clga_options.tauQ;
    end
    updWinCnt = 0;
    chainBreakWindows = 0;
    totalWinCnt = 0;
    for vv = 1:Num_veh
        wList = cr.window_records{vv};
        for ww = 1:numel(wList)
            totalWinCnt = totalWinCnt + 1;
            w = wList{ww};
            if isfield(w, 'closeReason') && w.closeReason == "grad_chain_broken_truncated"
                chainBreakWindows = chainBreakWindows + 1;
            end
            if gradientEnabled && all(isfield(w, {'q_KKT', 'edgeGradValid', 'invalidReason'}))
                hasGradientWindows = true;
                valid = w.edgeGradValid & isfinite(w.q_KKT);
                q = abs(w.q_KKT(valid));
                rawQ = [rawQ; q(:)]; %#ok<AGROW>
                if isfinite(tauQ)
                    softQ = [softQ; max(q(:) - tauQ, 0)]; %#ok<AGROW>
                    deadzoneCount = deadzoneCount + nnz(q <= tauQ);
                end
                reason = string(w.invalidReason(~w.edgeGradValid));
                freezeDisturb = freezeDisturb + nnz(reason == "prediction_residual_above_tauPred");
                freezeBranch = freezeBranch + nnz(reason == "terminal_branch_switch_unverified" | ...
                    reason == "terminal_kink_direction_ambiguous");
            end
            if any(abs(wList{ww}.cAfter - wList{ww}.cBefore) > 1e-9)
                updWinCnt = updWinCnt + 1;
            end
        end
    end
else
    witnessValidRate = NaN;
    safetyIntCnt = 0;
    safeCntNonEmpty = 0;
    safeCntEmpty = 0;
    safeCntNoLeadObs = 0;
    safeCntNoLeadObsV0 = 0;
    safeCntNoLeadObsOrd = 0;
    safeCntRetainedLeadObs = NaN;
    safeCntOutDomain = 0;
    safeCntUnproven = 0;
    cthActiveVehSteps = 0;
    safeNonEmptyRate = NaN;
    gradValidRate = NaN;
    kktFactTotal = 0;
    extraTermTotal = 0;
    if isfield(S, 'solver_hist') && isfield(S.solver_hist, 'solve_time')
        vehTimes = S.solver_hist.solve_time(ctrlIdx, :);
    elseif isfield(S, 'solve_time_history')
        vehTimes = S.solve_time_history(ctrlIdx, :);
    else
        vehTimes = NaN(numel(ctrlIdx), Num_veh);
    end
    vehMed = median(vehTimes, 'all', 'omitnan');
    vehP95 = simple_pct(vehTimes(:), 95);
    vehMax = max(vehTimes, [], 'all', 'omitnan');
    vehExceedTs = sum(vehTimes > Ts, 'all');
    meanTaskLoss = NaN;
    refP95 = NaN; projP95 = NaN; projMax = NaN;
    projS1Max = NaN; projL1P95 = NaN; projL1Max = NaN; projL1MeanAct = NaN;
    projL1ConvRate = NaN; projL1MeanStarts = NaN; projL2Max = NaN;
    dmpcP95 = vehP95; safeP95 = NaN;
    kktP95 = NaN; kktMax = NaN; winSetP95 = NaN; winSetMax = NaN;
    cov = struct('checkedV0', 0, 'violV0', 0, 'maxDefV0', 0, 'firstFailV0', "", ...
                 'checkedOrd', 0, 'violOrd', 0, 'maxDefOrd', 0, 'firstFailOrd', "");
    cMin = NaN; cMean = NaN; cMax = NaN;
    updWinCnt = 0; totalWinCnt = 0;
end

% Labeled attack detection metrics (positive = active attack/loss on edge (i,j) at step k;
% alarm = lambda_run < 0.90 || gate == 0)
[fprAll, fnrAll, fnrObs, fnrUnobs, nPosObs, nPosUnobs] = compute_detection_rates(S, ctrlIdx, isCLGA);

if ~hasGradientWindows
    freezeDisturb = NaN;
    freezeBranch = NaN;
end
maxRawQ = NaN;
maxSoftQ = NaN;
deadzoneRate = NaN;
if ~isempty(rawQ)
    maxRawQ = max(rawQ);
end
if ~isempty(softQ)
    maxSoftQ = max(softQ);
    deadzoneRate = deadzoneCount / numel(softQ);
end

row = struct( ...
    'Label', string(label), ...
    'Topology', string(S.topology), ...
    'Method', string(S.method), ...
    'Num_veh', Num_veh, ...
    'WallTime_s', wallTimeSec, ...
    'Ed_RMS_AttackedVeh', edAttackedRms, ...
    'Ed_RMS_HealthyVeh', edHealthyRms, ...
    'Ev_Local_RMS', evLocalRms, ...
    'AttackedVehCount', nnz(attacked), ...
    'HealthyVehCount', nnz(~attacked), ...
    'Ed_RMS', edRms, ...
    'Ed_Peak', edPeak, ...
    'Ed_CTH_RMS', edCthRms, ...
    'Ed_CTH_Peak', edCthPeak, ...
    'Ev_RMS', evRms, ...
    'Ev_Peak', evPeak, ...
    'Max_Ed_Amp', maxEdAmp, ...
    'Max_Ev_Amp', maxEvAmp, ...
    'DeltaU_RMS', duRms, ...
    'DeltaU_Peak', duPeak, ...
    'MinSpacing_m', minSpacing, ...
    'Collision', collision, ...
    'MeanTaskLoss', meanTaskLoss, ...
    'CommonTaskLoss_Fix20', commonTaskLossFix20, ...
    'SolverFail', solverFail, ...
    'FallbackCnt', fallbackCnt, ...
    'ProjCnt', projCnt, ...
    'WitnessValidRate', witnessValidRate, ...
    'SafetyIntCnt', safetyIntCnt, ...
    'SafeNonEmptyRate', safeNonEmptyRate, ...
    'SafeCnt_ProvenNonEmpty', safeCntNonEmpty, ...
    'SafeCnt_ProvenEmpty', safeCntEmpty, ...
    'SafeCnt_NoLeadObs', safeCntNoLeadObs, ...
    'SafeCnt_NoLeadObs_V0', safeCntNoLeadObsV0, ...
    'SafeCnt_NoLeadObs_Ord', safeCntNoLeadObsOrd, ...
    'SafeCnt_RetainedLeadObs', safeCntRetainedLeadObs, ...
    'SafeCnt_OutOfModelDomain', safeCntOutDomain, ...
    'SafeCnt_UnprovenBudget', safeCntUnproven, ...
    'CTH_ActiveVehSteps', cthActiveVehSteps, ...
    'EnvCov_CheckedV0', cov.checkedV0, ...
    'EnvCov_ViolV0', cov.violV0, ...
    'EnvCov_MaxDefV0_m', cov.maxDefV0, ...
    'EnvCov_FirstFailV0', string(cov.firstFailV0), ...
    'EnvCov_CheckedOrd', cov.checkedOrd, ...
    'EnvCov_ViolOrd', cov.violOrd, ...
    'EnvCov_MaxDefOrd_m', cov.maxDefOrd, ...
    'EnvCov_FirstFailOrd', string(cov.firstFailOrd), ...
    'GradientEnabled', gradientEnabled, ...
    'GradValidRate', gradValidRate, ...
    'GradEdgeValidRate', gradEdgeValidRate, ...
    'GradEdgeValidCount', gradEdgeValid, ...
    'GradEdgeEvaluatedCount', gradEdgeEvaluated, ...
    'c_Min', cMin, ...
    'c_Mean', cMean, ...
    'c_Max', cMax, ...
    'TauQ', tauQ, ...
    'Grad_MaxAbsQ', maxRawQ, ...
    'Grad_P95AbsQ', simple_pct(rawQ, 95), ...
    'Grad_MaxAbsQSoft', maxSoftQ, ...
    'DeadzoneWinEdgeRate', deadzoneRate, ...
    'DeadzoneWinEdgeCount', deadzoneCount, ...
    'ValidGradWinEdgeCount', numel(rawQ), ...
    'FreezeCnt_DisturbTauPred', freezeDisturb, ...
    'FreezeCnt_BranchSwitch', freezeBranch, ...
    'UpdatedWinCnt', updWinCnt, ...
    'TotalWinCnt', totalWinCnt, ...
    'VehStep_Med_ms', 1e3 * vehMed, ...
    'Ref_Mean_ms', 1e3 * timingMeans(1), ...
    'Proj_Mean_ms', 1e3 * timingMeans(2), ...
    'DMPC_Mean_ms', 1e3 * timingMeans(3), ...
    'Safety_Mean_ms', 1e3 * timingMeans(4), ...
    'KKT_Mean_ms', 1e3 * timingMeans(5), ...
    'WinSettle_Mean_ms', 1e3 * timingMeans(6), ...
    'VehStep_Mean_ms', 1e3 * timingMeans(7), ...
    'VehStep_P95_ms', 1e3 * vehP95, ...
    'VehStep_Max_ms', 1e3 * vehMax, ...
    'VehSteps_Over_Ts', vehExceedTs, ...
    'Ref_P95_ms', 1e3 * refP95, ...
    'Proj_P95_ms', 1e3 * projP95, ...
    'Proj_Max_ms', 1e3 * projMax, ...
    'ProjStep1_Max_ms', 1e3 * projS1Max, ...
    'ProjLayer1_P95_ms', 1e3 * projL1P95, ...
    'ProjLayer1_Max_ms', 1e3 * projL1Max, ...
    'ProjLayer1_MeanAct_ms', 1e3 * projL1MeanAct, ...
    'ProjLayer1_ConvergedRate', projL1ConvRate, ...
    'ProjLayer1_MeanStarts', projL1MeanStarts, ...
    'ProjLayer2_Max_ms', 1e3 * projL2Max, ...
    'DMPC_P95_ms', 1e3 * dmpcP95, ...
    'Safety_P95_ms', 1e3 * safeP95, ...
    'KKT_P95_ms', 1e3 * kktP95, ...
    'ProjLayer1KktAcceptedCount', layer1KktAccepted, ...
    'ProjLayer1KktAttemptCount', layer1KktOnActive, ...
    'ProjLayer1KktMean_ms', 1e3 * layer1KktMean, ...
    'ProjectedStep_KKT_Mean_ms', 1e3 * activeKktMean, ...
    'ProjectedStep_TermFD_Mean_ms', 1e3 * activeTermFdMean, ...
    'GradChainBreakWindows', chainBreakWindows, ...
    'KKT_Max_ms', 1e3 * kktMax, ...
    'WinSettle_P95_ms', 1e3 * winSetP95, ...
    'WinSettle_Max_ms', 1e3 * winSetMax, ...
    'PlatoonStep_Med_ms', 1e3 * stepWallMed, ...
    'PlatoonStep_P95_ms', 1e3 * stepWallP95, ...
    'PlatoonStep_Max_ms', 1e3 * stepWallMax, ...
    'PlatoonSteps_Over_Ts', platoonStepsOverTs, ...
    'KKT_Factorizations', kktFactTotal, ...
    'ExtraTermSolves', extraTermTotal, ...
    'Det_FPR', fprAll, ...
    'Det_FNR', fnrAll, ...
    'Det_FNR_Obs', fnrObs, ...
    'Det_FNR_Unobs', fnrUnobs, ...
    'AttackPos_Obs', nPosObs, ...
    'AttackPos_Unobs', nPosUnobs, ...
    'MatFile', string(matFile));
end

function [fprAll, fnrAll, fnrObs, fnrUnobs, nPosObs, nPosUnobs] = compute_detection_rates(S, ctrlIdx, isCLGA)
fprAll = NaN; fnrAll = NaN; fnrObs = NaN; fnrUnobs = NaN;
nPosObs = 0; nPosUnobs = 0;
if ~isfield(S, 'topology_edges') || isempty(S.topology_edges)
    return
end
edges = S.topology_edges;
nE = size(edges, 1);
nS = numel(ctrlIdx);
gtAttack = false(nS, nE);
if isfield(S, 'attack_configuration') && isfield(S.attack_configuration, 'attack_edges') && ~isempty(S.attack_configuration.attack_edges)
    aEdges = S.attack_configuration.attack_edges;
    aHist  = S.attack_edge_history(ctrlIdx, :);
    for ee = 1:size(aEdges, 1)
        idx = find(edges(:, 1) == aEdges(ee, 1) & edges(:, 2) == aEdges(ee, 2), 1);
        if ~isempty(idx)
            gtAttack(:, idx) = gtAttack(:, idx) | logical(aHist(:, ee));
        end
    end
end
if ~any(gtAttack, 'all')
    return
end

alarm = false(nS, nE);
isObs = false(nS, nE);
for ee = 1:nE
    i = edges(ee, 1); j = edges(ee, 2);
    if isCLGA
        lamR = S.lambda_run_history(ctrlIdx, i, j);
        gVal = S.clga_results.gate_hist(ctrlIdx, i, j);
        isObs(:, ee) = logical(S.clga_results.obs_available_hist(ctrlIdx, i, j));
        alarm(:, ee) = (lamR < 0.90) | (gVal == 0);
    elseif isfield(S, 'lambda_run_history')
        lamR = S.lambda_run_history(ctrlIdx, i, j);
        isObs(:, ee) = (j == i - 1);
        pktRx = S.packet_received_history(ctrlIdx, i, j);
        alarm(:, ee) = (lamR < 0.90) | (pktRx == 0);
    elseif isfield(S, 'gamma_total_history')
        gam = S.gamma_total_history(ctrlIdx, i, j);
        isObs(:, ee) = (j == i - 1);
        alarm(:, ee) = (gam < 0.90);
    else
        return
    end
end

negMask = ~gtAttack;
posMask = gtAttack;
fprAll = sum(alarm & negMask, 'all') / max(1, sum(negMask, 'all'));
fnrAll = sum(~alarm & posMask, 'all') / max(1, sum(posMask, 'all'));

posObs = posMask & isObs;
posUnobs = posMask & ~isObs;
nPosObs = sum(posObs, 'all');
nPosUnobs = sum(posUnobs, 'all');
if nPosObs > 0
    fnrObs = sum(~alarm & posObs, 'all') / nPosObs;
end
if nPosUnobs > 0
    fnrUnobs = sum(~alarm & posUnobs, 'all') / nPosUnobs;
end
end

function means = summarize_timing_means(cr, rows, total)
fields = {'ref_time_hist', 'proj_solve_time_hist', 'dmpc_solve_time_hist', ...
    'safety_time_hist', 'kkt_step_time_hist', 'window_settle_time_hist'};
means = [NaN(1, numel(fields)), mean(total, 'all', 'omitnan')];
samples = isfinite(total);
if ~any(samples, 'all')
    return
end
for k = 1:numel(fields)
    if isfield(cr, fields{k})
        elapsed = cr.(fields{k})(rows, :);
        means(k) = mean(elapsed(samples));
    end
end
end

function v = simple_pct(x, pct)
x = sort(x(isfinite(x)));
if isempty(x)
    v = NaN;
    return
end
idx = max(1, min(numel(x), ceil((pct / 100) * numel(x))));
v = x(idx);
end

function v = get_field_pct(cr, fieldName, ctrlIdx, pct)
if isfield(cr, fieldName)
    arr = cr.(fieldName);
    v = simple_pct(reshape(arr(ctrlIdx, :), [], 1), pct);
else
    v = NaN;
end
end

function v = get_field_max(cr, fieldName, ctrlIdx)
if isfield(cr, fieldName)
    arr = cr.(fieldName);
    v = max(arr(ctrlIdx, :), [], 'all', 'omitnan');
else
    v = NaN;
end
end

function cov = audit_safety_envelope_coverage(S, cr)
cov = struct('checkedV0', 0, 'violV0', 0, 'maxDefV0', 0.0, 'firstFailV0', "", ...
             'checkedOrd', 0, 'violOrd', 0, 'maxDefOrd', 0.0, 'firstFailOrd', "");
if ~isfield(cr, 'safety_p_lead_lb_hist') || isempty(cr.safety_p_lead_lb_hist)
    return
end
pLbHist = cr.safety_p_lead_lb_hist;
[Num_step, Num_veh, Ns] = size(pLbHist);
for k = 2:(Num_step - Ns + 1)
    for v = 1:Num_veh
        if cr.safety_status_hist(k, v) ~= "proven_nonempty"
            continue
        end
        pLb = reshape(pLbHist(k, v, :), Ns, 1);
        if any(~isfinite(pLb))
            continue
        end
        if v == 1
            pAct = reshape(S.x0(k : k + Ns - 1), Ns, 1);
            cov.checkedV0 = cov.checkedV0 + 1;
            [def, hMax] = max(pLb - pAct);
            if def > 1e-10
                cov.violV0 = cov.violV0 + 1;
                if def > cov.maxDefV0
                    cov.maxDefV0 = def;
                end
                if strlength(cov.firstFailV0) == 0
                    cov.firstFailV0 = sprintf('step=%d(t=%.1fs),veh=%d,h=%d,def=%.4fm', ...
                        k, (k-1)*S.Ts, v, hMax, def);
                end
            end
        else
            pAct = reshape(S.Position(k : k + Ns - 1, v - 1), Ns, 1);
            cov.checkedOrd = cov.checkedOrd + 1;
            [def, hMax] = max(pLb - pAct);
            if def > 1e-10
                cov.violOrd = cov.violOrd + 1;
                if def > cov.maxDefOrd
                    cov.maxDefOrd = def;
                end
                if strlength(cov.firstFailOrd) == 0
                    cov.firstFailOrd = sprintf('step=%d(t=%.1fs),veh=%d,h=%d,def=%.4fm', ...
                        k, (k-1)*S.Ts, v, hMax, def);
                end
            end
        end
    end
end
end
