function [R_dp,lambda_direct,R_data,R_phy,T_dp,info] = ...
    TrajectoryRisk(Xmsg,Xmsg_prev,pos_real,vel_real,Ts,trust_params)

% Data and physics evidence for a received prediction trajectory.
trust_params = fill_defaults(trust_params);
info = empty_info();
if ~valid_packet(Xmsg) || ~isscalar(Ts) || ~isfinite(Ts) || Ts <= 0 || ...
        ~isfinite(pos_real) || ~isfinite(vel_real)
    R_data = 1;
    R_phy = 1;
    R_dp = 1;
    T_dp = 0;
    lambda_direct = clamp(trust_params.lambda_min + ...
        (1-trust_params.lambda_min)*T_dp,trust_params.lambda_min,1);
    info.missing_packet = true;
    info.R_shift_raw = 0;
    info.R_shift_effective = 0;
    info.R_data = R_data;
    info.R_phy = R_phy;
    info.R_dp = R_dp;
    info.T_dp = T_dp;
    info.T_inst = T_dp;
    return
end
Xmsg = Xmsg(:,1:2);
pos_msg = Xmsg(:,1);
vel_msg = Xmsg(:,2);
info.missing_packet = false;
info.r_obs_p = abs(pos_msg(1)-pos_real);
info.r_obs_v = abs(vel_msg(1)-vel_real);
info.shift_available = valid_packet(Xmsg_prev) && ...
    size(Xmsg_prev,1) == size(Xmsg,1);
if info.shift_available
    Xmsg_prev = Xmsg_prev(:,1:2);
    num_pairs = size(Xmsg,1)-1;
    N_data = round(trust_params.data_window_time/Ts);
    N_data = max(trust_params.data_window_min_points,N_data);
    N_data = min(num_pairs,N_data);
    if N_data >= 1
        shift_p_vec = abs(pos_msg(1:N_data)-Xmsg_prev(2:N_data+1,1));
        shift_v_vec = abs(vel_msg(1:N_data)-Xmsg_prev(2:N_data+1,2));
        info.r_shift_p = mean(shift_p_vec);
        info.r_shift_v = mean(shift_v_vec);
        info.data_window_points = N_data;
        info.data_window_time_used = N_data*Ts;
    else
        info.shift_available = false;
        info.r_shift_p = 0;
        info.r_shift_v = 0;
    end
else
    info.r_shift_p = 0;
    info.r_shift_v = 0;
end
info.R_obs_p = risk_map(info.r_obs_p,trust_params.tau_obs_p, ...
    trust_params.scale_obs_p,trust_params.risk_map_shape);
info.R_obs_v = risk_map(info.r_obs_v,trust_params.tau_obs_v, ...
    trust_params.scale_obs_v,trust_params.risk_map_shape);
info.R_shift_p = risk_map(info.r_shift_p,trust_params.tau_shift_p, ...
    trust_params.scale_shift_p,trust_params.risk_map_shape);
info.R_shift_v = risk_map(info.r_shift_v,trust_params.tau_shift_v, ...
    trust_params.scale_shift_v,trust_params.risk_map_shape);
info.R_obs = risk_union([info.R_obs_p,info.R_obs_v]);
if info.shift_available
    info.R_shift_raw = risk_union([info.R_shift_p,info.R_shift_v]);
else
    info.R_shift_raw = 0;
end
if trust_params.enable_shift_risk
    info.R_shift_effective = info.R_shift_raw;
else
    info.R_shift_effective = 0;
end

% R_shift remains the effective component for backward-compatible callers;
% the raw value is retained separately for ON/OFF diagnostics.
info.R_shift = info.R_shift_effective;
R_data = risk_union([info.R_obs,info.R_shift_effective]);
if numel(pos_msg) >= 2
    kin = abs(diff(pos_msg)-0.5*Ts*(vel_msg(1:end-1)+vel_msg(2:end)));
    a_msg = diff(vel_msg)/Ts;
    acc_violation = max(a_msg-trust_params.a_max,0) + ...
        max(trust_params.a_min-a_msg,0);
    info.r_kin = max(kin);
    info.r_acc = max(acc_violation);
    info.a_msg_max = max(a_msg);
    info.a_msg_min = min(a_msg);
else
    a_msg = zeros(0,1);
    info.r_kin = 0;
    info.r_acc = 0;
    info.a_msg_max = 0;
    info.a_msg_min = 0;
end
if numel(a_msg) >= 2
    jerk_msg = diff(a_msg)/Ts;
    info.r_jerk = max(max(abs(jerk_msg)-trust_params.jerk_max,0));
    info.jerk_msg_max = max(abs(jerk_msg));
else
    info.r_jerk = 0;
    info.jerk_msg_max = 0;
end
info.R_kin = risk_map(info.r_kin,trust_params.tau_kin, ...
    trust_params.scale_kin,trust_params.risk_map_shape);
info.R_acc = risk_map(info.r_acc,trust_params.tau_acc, ...
    trust_params.scale_acc,trust_params.risk_map_shape);
info.R_jerk = risk_map(info.r_jerk,trust_params.tau_jerk, ...
    trust_params.scale_jerk,trust_params.risk_map_shape);

% Data evidence is current/near-term cross-packet consistency. In contrast,
% physical evidence scans the complete prediction horizon for any local
% kinematic, acceleration-envelope, or jerk-envelope violation.
R_phy = risk_union([info.R_kin,info.R_acc,info.R_jerk]);
R_dp = risk_union([R_data,R_phy]);
assert(R_dp >= max(R_data,R_phy)-1e-12);
assert(abs(R_dp-(1-(1-R_data)*(1-R_phy))) <= 1e-12);

% T_dp is retained as a compatibility field and now denotes instantaneous
% trust. The stateful asymmetric update is performed independently per edge
% by the PF/TPLF controllers.
T_dp = clamp(1-R_dp,0,1);
lambda_direct = clamp(trust_params.lambda_min + ...
    (1-trust_params.lambda_min)*T_dp,trust_params.lambda_min,1);
info.R_data = R_data;
info.R_phy = R_phy;
info.R_dp = R_dp;
info.T_dp = T_dp;
info.T_inst = T_dp;
end

function y = risk_map(r,tau,scale,shape)

% Log compression prevents calibrated residual ratios spanning several
% decades from collapsing to the same risk, while preserving monotonicity.
normalized = max(0,r-tau)/max(scale,eps);
q = log1p(normalized);
y = q/(max(shape,eps)+q);
y = clamp(y,0,1);
end

function value = risk_union(parts)
value = 1-prod(1-clamp(parts,0,1));
value = clamp(value,0,1);
end

function tf = valid_packet(X)
tf = isnumeric(X) && ismatrix(X) && size(X,1) >= 2 && size(X,2) >= 2 && ...
    all(isfinite(X(:,1:2)),'all');
end

function value = clamp(value,lower,upper)
value = min(max(value,lower),upper);
end

function p = fill_defaults(p)
defaults = struct( ...
    'tau_obs_p',0.05,'scale_obs_p',0.25, ...
    'tau_obs_v',0.05,'scale_obs_v',0.25, ...
    'tau_shift_p',0.05,'scale_shift_p',0.20, ...
    'tau_shift_v',0.03,'scale_shift_v',0.15, ...
    'data_window_time',0.5,'data_window_min_points',3, ...
    'risk_map_shape',2.5, ...
    'tau_kin',1e-3,'scale_kin',0.02, ...
    'a_min',-3,'a_max',2,'tau_acc',0,'scale_acc',0.5, ...
    'jerk_max',4,'tau_jerk',0,'scale_jerk',1, ...
    'eta_down',0.35,'eta_up',0.08,'lambda_min',0.05, ...
    'rho',0.3,'alpha',1,'beta',4,'T_min',0.05, ...
    'enable_shift_risk',true);
names = fieldnames(defaults);
for k = 1:numel(names)
    if ~isfield(p,names{k}) || isempty(p.(names{k}))
        p.(names{k}) = defaults.(names{k});
    end
end
end

function info = empty_info()
info = struct( ...
    'missing_packet',false,'shift_available',false, ...
    'data_window_points',0,'data_window_time_used',0, ...
    'r_obs_p',0,'r_obs_v',0,'r_shift_p',0,'r_shift_v',0, ...
    'r_kin',0,'r_acc',0,'r_jerk',0, ...
    'R_obs_p',0,'R_obs_v',0,'R_shift_p',0,'R_shift_v',0, ...
    'R_obs',0,'R_shift',0,'R_shift_raw',0,'R_shift_effective',0, ...
    'R_kin',0,'R_acc',0,'R_jerk',0, ...
    'R_data',0,'R_phy',0,'R_dp',0,'T_dp',1,'T_inst',1, ...
    'a_msg_max',0,'a_msg_min',0,'jerk_msg_max',0);
end
