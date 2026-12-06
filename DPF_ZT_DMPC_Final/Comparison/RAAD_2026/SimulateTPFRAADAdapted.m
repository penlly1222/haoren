function [summary, resultPath] = SimulateTPFRAADAdapted(scenario, outputDir, runTag, parameterFile, optsIn)
% SimulateTPFRAADAdapted Common-platform mechanism-faithful adaptation of
% Gao et al. (IEEE IoT J., 2026, RAAD-DMPC) on the 20-vehicle TPF assumed-
% trajectory DMPC platform.
%
% Retains the exact 20-vehicle nonlinear dynamics, LeaderReference, shifted
% assumed-trajectory exchange (Pa, Va), Zheng TPF weights (F=10I, G=5I,
% Q1=10I, R=1), ShiftHeldPacket on packet_loss, and ApplyOriginalAttack on
% cyber-physical attacks, while replacing uniform neighbor weights 1/|N_i|
% with Gao et al. Eq. (14)-(19) communication-reliability, packet-age, and
% distance softmax attention fusion:
%   s_{ij}(k) = w1 * p_succ(d_{ij}) - w2 * tau_{ij}(k) - w3 * d_{ij}(k)
%   w_{ij}(k) = exp(s_{ij}) / sum_{l in N_i} exp(s_{il})
%
% Options (optsIn):
%   mode             : "attention" (default) or "equal" (exact Zheng reduction)
%   attentionWeights : [10, 4, 0.005] (default; tuned on NoAttack & packet loss)
%   channel          : RAADDefaultConfig().channel (23 dBm calibrated Fig. 6)
%   verbose          : false (default)

if nargin < 1 || isempty(scenario), scenario = struct('attack_type', "none"); end
if nargin < 2 || isempty(outputDir), outputDir = pwd; end
if nargin < 3 || isempty(runTag), runTag = 'N20_TPF_RAAD_Adapted'; end
if nargin < 4 || isempty(parameterFile)
    rootDir = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    parameterFile = fullfile(rootDir, 'results_clga_v25', ...
        'paper_unified_20261202_platoon20', 'PlatoonParameter_20veh_T18_Constructed.mat');
end
if nargin < 5 || isempty(optsIn), optsIn = struct(); end

baseCfg = RAADDefaultConfig();
modeStr = "attention";
if isfield(optsIn, 'mode') && ~isempty(optsIn.mode), modeStr = lower(string(optsIn.mode)); end
assert(ismember(modeStr, ["attention", "equal"]), 'RAAD:InvalidMode', 'mode must be attention or equal.');
attW = [10, 4, 0.005];
if isfield(optsIn, 'attentionWeights') && ~isempty(optsIn.attentionWeights)
    attW = double(optsIn.attentionWeights(:).');
end
channelCfg = baseCfg.channel;
if isfield(optsIn, 'channel') && ~isempty(optsIn.channel), channelCfg = optsIn.channel; end
verbose = isfield(optsIn, 'verbose') && logical(optsIn.verbose);

assert(isfile(parameterFile), 'RAAD:MissingParamFile', 'Parameter file not found: %s', parameterFile);
P20 = load(parameterFile);
N = P20.Num_veh;
K = P20.Num_step;
Ts = P20.Tim_step;
Np = 20;
d = 20;
g = P20.g; f = P20.f; Eta = P20.Eta;
Mass = P20.Mass(:); Rw = P20.R(:); Ca = P20.Ca(:); Tao = P20.Tao(:);
Tbound = P20.Torquebound;

[x0_ref, v0_ref, ~, x0, v0] = LeaderReference(K, Np, Ts);
time = (0:K-1)' * Ts;

Position = zeros(K, N);
Velocity = zeros(K, N);
Torque   = zeros(K, N);
U        = zeros(K, N);
Cost     = NaN(K, N);
Exitflg  = NaN(K, N);

vehicles = cell(N, 1);
for veh = 1:N
    Position(1, veh) = x0(1) - veh * d;
    Velocity(1, veh) = 20;
    Torque(1, veh) = (Mass(veh)*g*f + Ca(veh)*Velocity(1, veh)^2) * Rw(veh) / Eta;
    vehicles{veh} = struct('mass', Mass(veh), 'tau', Tao(veh), 'drag', Ca(veh), ...
        'radius', Rw(veh), 'etaDrive', Eta, 'rolling', f, 'g', g);
end

Pa = zeros(Np+1, N); Va = zeros(Np+1, N); ua = zeros(Np, N);
Pa_next = zeros(Np+1, N); Va_next = zeros(Np+1, N);
for veh = 1:N
    ua(:, veh) = Torque(1, veh);
    Xinit = RAADVehicleRollout([Position(1, veh), Velocity(1, veh), Torque(1, veh)], ua(:, veh), vehicles{veh}, Ts);
    Pa(:, veh) = Xinit(:, 1);
    Va(:, veh) = Xinit(:, 2);
end

attack_cfg = struct('position_bias', 5.0, 'velocity_bias', 3.0, 'physics_tail_length', 3, ...
    'physics_acc_excess', 0.5, 'data_weight', 1.0, 'physics_weight', 1.0, 'slow_drift_rate', [0.35, 0.25]);
hasEdges = isstruct(scenario) && isfield(scenario, 'attack_edges') && ~isempty(scenario.attack_edges);
nAttEdges = 0;
if hasEdges, nAttEdges = size(scenario.attack_edges, 1); end

attack_edge_history = false(K, nAttEdges);
attack_effective_type_history = repmat("none", K, nAttEdges);
attention_weight_hist = NaN(K, N, N);
attention_leader_weight_hist = NaN(K, N);
packet_age_hist = NaN(K, N, N);
p_succ_hist = NaN(K, N, N);
wall_clock_time_per_control_step = NaN(K, 1);

Xhold_state = cell(N, N);
packet_age_state = zeros(N, N);
for veh = 2:N
    for s = max(1, veh-2):(veh-1)
        Xhold_state{veh, s} = [Pa(:, s), Va(:, s)];
    end
end

solverOpts = optimoptions('fmincon', 'Algorithm', 'sqp', 'Display', 'off', ...
    'SpecifyObjectiveGradient', true, 'SpecifyConstraintGradient', true, ...
    'OptimalityTolerance', 1e-5, 'ConstraintTolerance', 1e-5, 'MaxIterations', 500);

Fmat = 10 * eye(2);
Gmat = 5 * eye(2);
Q1mat = 10 * eye(2);
Rcost = 1.0;

tRun = tic;
for step = 2:K
    tStep = tic;
    t_now = (step - 1) * Ts;
    sched = BuildAttackSchedule(t_now, scenario);
    if nAttEdges > 0
        attack_edge_history(step, :) = sched.active(:).';
        attack_effective_type_history(step, :) = sched.effective_type(:).';
    end
    for veh = 1:N
        vpar = vehicles{veh};
        X0 = [Position(step-1, veh), Velocity(step-1, veh), Torque(step-1, veh)];
        Xa = [Pa(:, veh), Va(:, veh)];
        Xdes = [x0_ref(step-1:step+Np-1) - veh*d, v0_ref(step-1:step+Np-1)];
        lb = Tbound(veh, 1) * ones(Np, 1);
        ub = Tbound(veh, 2) * ones(Np, 1);
        u0 = ua(:, veh);

        if veh == 1
            Q_eff = Q1mat;
            ref_cells = {};
            w_cells = [];
            Pnp = Xdes(end, 1); Vnp = Xdes(end, 2);
            attention_leader_weight_hist(step, 1) = 1.0;
        elseif veh == 2
            [Xcomm1, age1, pRx1, Xabs1] = receive_edge(veh, 1, d, Pa, Va, Xhold_state, packet_age_state, ...
                scenario, sched, attack_cfg, Ts, t_now, hasEdges);
            Xhold_state{veh, 1} = Xabs1;
            packet_age_state(veh, 1) = age1;
            pRx0 = x0_ref(step-1);
            distVec = [abs(pRx0 - X0(1)); abs(pRx1 - X0(1))];
            ageVec  = [0; age1];
            [w2, pSucc2] = compute_attention(distVec, ageVec, channelCfg, modeStr, attW);
            attention_leader_weight_hist(step, 2) = w2(1);
            attention_weight_hist(step, 2, 1) = w2(2);
            packet_age_hist(step, 2, 1) = age1;
            p_succ_hist(step, 2, 1) = pSucc2(2);
            if modeStr == "equal"
                Q_eff = Q1mat;
                ref_cells = {Xcomm1};
                w_cells = 1.0;
                Pnp = 0.5 * (Xdes(end, 1) + Xcomm1(end, 1));
                Vnp = 0.5 * (Xdes(end, 2) + Xcomm1(end, 2));
            else
                Q_eff = zeros(2);
                ref_cells = {Xdes, Xcomm1};
                w_cells = 2.0 * w2;
                Pnp = w2(1)*Xdes(end, 1) + w2(2)*Xcomm1(end, 1);
                Vnp = w2(1)*Xdes(end, 2) + w2(2)*Xcomm1(end, 2);
            end
        else
            nbrs = [veh-1, veh-2];
            Xcomm_c = cell(1, 2);
            distVec = zeros(2, 1);
            ageVec  = zeros(2, 1);
            for mm = 1:2
                s = nbrs(mm);
                off = (veh - s) * d;
                [Xcomm_m, age_m, pRx_m, Xabs_m] = receive_edge(veh, s, off, Pa, Va, Xhold_state, packet_age_state, ...
                    scenario, sched, attack_cfg, Ts, t_now, hasEdges);
                Xhold_state{veh, s} = Xabs_m;
                packet_age_state(veh, s) = age_m;
                Xcomm_c{mm} = Xcomm_m;
                distVec(mm) = abs(pRx_m - X0(1));
                ageVec(mm)  = age_m;
            end
            [w2, pSucc2] = compute_attention(distVec, ageVec, channelCfg, modeStr, attW);
            for mm = 1:2
                s = nbrs(mm);
                attention_weight_hist(step, veh, s) = w2(mm);
                packet_age_hist(step, veh, s) = ageVec(mm);
                p_succ_hist(step, veh, s) = pSucc2(mm);
            end
            Q_eff = zeros(2);
            ref_cells = Xcomm_c;
            w_cells = 2.0 * w2;
            Pnp = w2(1)*Xcomm_c{1}(end, 1) + w2(2)*Xcomm_c{2}(end, 1);
            Vnp = w2(1)*Xcomm_c{1}(end, 2) + w2(2)*Xcomm_c{2}(end, 2);
        end

        Tnp = (Ca(veh)*Vnp^2 + Mass(veh)*g*f) * Rw(veh) / Eta;
        [u, Xopt, costVal, flag] = solve_zheng_analytic(X0, u0, lb, ub, vpar, Ts, Np, ...
            Q_eff, Xdes, Rcost, Fmat, Xa, Gmat, ref_cells, w_cells, [Pnp, Vnp, Tnp], solverOpts);

        U(step, veh) = u(1);
        Cost(step, veh) = costVal;
        Exitflg(step, veh) = flag;
        Position(step, veh) = Xopt(2, 1);
        Velocity(step, veh) = Xopt(2, 2);
        Torque(step, veh)   = Xopt(2, 3);

        u_shift = [u(2:end); (Ca(veh)*Xopt(end, 2)^2 + Mass(veh)*g*f)*Rw(veh)/Eta];
        ua(:, veh) = u_shift;
        Xass = RAADVehicleRollout(Xopt(2, :), u_shift, vpar, Ts);
        Pa_next(:, veh) = Xass(:, 1);
        Va_next(:, veh) = Xass(:, 2);
    end
    Pa = Pa_next;
    Va = Va_next;
    wall_clock_time_per_control_step(step) = toc(tStep);
end
wallTime = toc(tRun);

Postion = Position; %#ok<NASGU>
topology = "TPF"; %#ok<NASGU>
if modeStr == "equal"
    method = "Original_DMPC_Equal"; %#ok<NASGU>
else
    method = "RAAD_DMPC_Adapted"; %#ok<NASGU>
end
attack_configuration = scenario; %#ok<NASGU>
raad_config = struct('mode', modeStr, 'attentionWeights', attW, 'channel', channelCfg, ...
    'parameterFile', parameterFile, 'F', Fmat, 'G', Gmat, 'Q1', Q1mat, 'R', Rcost, ...
    'solver', 'fmincon_sqp_analytic'); %#ok<NASGU>

if ~isfolder(outputDir), mkdir(outputDir); end
resultPath = fullfile(outputDir, [char(runTag) '.mat']);
save(resultPath, 'Position', 'Postion', 'Velocity', 'Torque', 'U', 'Cost', 'Exitflg', ...
    'time', 'x0', 'v0', 'd', 'Ts', 'Np', 'topology', 'method', ...
    'attack_configuration', 'attack_edge_history', 'attack_effective_type_history', ...
    'attention_weight_hist', 'attention_leader_weight_hist', 'packet_age_hist', ...
    'p_succ_hist', 'wall_clock_time_per_control_step', 'raad_config');

summary = SummarizeCLGAExperimentMetrics(resultPath, char(runTag), wallTime);
if verbose
    fprintf('RAAD-Adapted (%s) completed: %s | maxEd=%.3f m | J*1e3=%.3f | fails=%d | %.1fs\n', ...
        modeStr, resultPath, summary.Ed_Peak, 1e3*summary.CommonTaskLoss_Fix20, summary.SolverFail, wallTime);
end
end

function [Xcomm, ageOut, pRxHead, Xabs] = receive_edge(veh, sender, offset, Pa, Va, Xhold_state, packet_age_state, ...
    scenario, sched, attack_cfg, Ts, t_now, hasEdges)
Xmsg_nom = [Pa(:, sender), Va(:, sender)];
Xcomm = [Xmsg_nom(:, 1) - offset, Xmsg_nom(:, 2)];
edgeIdx = [];
if hasEdges
    edgeIdx = find(scenario.attack_edges(:, 1) == veh & scenario.attack_edges(:, 2) == sender, 1);
end
effectiveType = "none";
if ~isempty(edgeIdx) && sched.active(edgeIdx)
    effectiveType = string(sched.effective_type(edgeIdx));
end
if effectiveType == "packet_loss"
    Xabs = ShiftHeldPacket(Xhold_state{veh, sender}, Ts);
    ageOut = packet_age_state(veh, sender) + 1;
    Xcomm = [Xabs(:, 1) - offset, Xabs(:, 2)];
    pRxHead = Xabs(1, 1);
else
    if ~isempty(edgeIdx) && sched.active(edgeIdx)
        [Xcomm, Xmsg_eval] = ApplyOriginalAttack(Xmsg_nom, Xcomm, veh, sender, sched, scenario, attack_cfg, Ts, t_now);
    else
        Xmsg_eval = Xmsg_nom;
    end
    Xabs = Xmsg_eval;
    ageOut = 0;
    pRxHead = Xabs(1, 1);
end
end

function [w, pSucc] = compute_attention(distVec, ageVec, channelCfg, modeStr, attW)
pSucc = RAADChannelSuccessProb(distVec, channelCfg);
if modeStr == "equal"
    w = ones(numel(distVec), 1) / numel(distVec);
    return;
end
features = [pSucc(:), ageVec(:), distVec(:)];
scores = features * (attW(:) .* [1; -1; -1]);
w = exp(scores - max(scores));
w = w / sum(w);
end

function [u, Xopt, costVal, flag] = solve_zheng_analytic(X0, u0, lb, ub, vpar, Ts, Np, ...
    Q, Xdes, R, F, Xa, G, ref_cells, w_cells, target, opts)
bound = max(abs([lb(1), ub(1)]));
uEqFactor = vpar.radius / vpar.etaDrive;
lastZ = []; optX = []; grad = []; termJac = []; val = [];
cScale = [1; 1; 100];
objScale = 1e3;

[z, ~, flag] = fmincon(@obj, max(-1, min(1, u0 / bound)), [], [], [], [], ...
    lb / bound, ub / bound, @nonl, opts);
u = z * bound;
eval_all(z);
Xopt = optX;
costVal = val;

    function [y, gOut] = obj(zIn)
        eval_all(zIn);
        y = val / objScale;
        gOut = grad / objScale;
    end
    function [c, ceq, dc, dceq] = nonl(zIn)
        eval_all(zIn);
        c = []; dc = [];
        ceq = (optX(end, :) - target).' ./ cScale;
        dceq = termJac ./ cScale.';
    end
    function eval_all(zIn)
        if isequal(zIn, lastZ), return; end
        lastZ = zIn;
        uVec = zIn * bound;
        [optX, DP, DV, DT] = RAADVehicleRollout(X0, uVec, vpar, Ts);
        Xst = optX(1:Np, 1:2);
        vSt = optX(1:Np, 2);
        uEq = uEqFactor * (vpar.drag * vSt.^2 + vpar.mass * vpar.g * vpar.rolling);
        eff = uVec - uEq;
        dEq = 2 * uEqFactor * vpar.drag * vSt;

        val = R * dot(eff, eff);
        gState = zeros(Np, 2);
        if any(Q(:))
            dQ = Xst - Xdes(1:Np, :);
            qT = dQ * Q;
            val = val + sum(qT .* dQ, 'all');
            gState = gState + 2 * qT;
        end
        dF = Xst - Xa(1:Np, :);
        fT = dF * F;
        val = val + sum(fT .* dF, 'all');
        gState = gState + 2 * fT;
        for m = 1:numel(ref_cells)
            wm = w_cells(m);
            if wm <= 0, continue; end
            dG = Xst - ref_cells{m}(1:Np, :);
            gT = dG * (wm * G);
            val = val + sum(gT .* dG, 'all');
            gState = gState + 2 * gT;
        end
        grad = bound * (DP(1:Np, :).' * gState(:, 1) + ...
            DV(1:Np, :).' * (gState(:, 2) - 2 * R * eff .* dEq) + 2 * R * eff);
        termJac = bound * [DP(end, :).', DV(end, :).', DT(end, :).'];
    end
end
