function [Xmsg_att,Xcomm_att,attack_meta] = ...
    ApplyAttack(Xmsg,Xcomm,attack_type,Ts,trust_params,attack_cfg)

% Frozen data/physics trajectory attack; absolute and receiver-coordinate packets.
validateattributes(Xmsg,{'numeric'},{'2d','finite'});
validateattributes(Xcomm,{'numeric'},{'2d','finite','size',size(Xmsg)});
assert(size(Xmsg,1) >= 2 && size(Xmsg,2) >= 2, ...
    'Packets must have at least two rows and two columns.');
validateattributes(Ts,{'numeric'},{'scalar','finite','positive'});
attack_type = lower(string(attack_type));
valid_types = ["none","data_bias","physics_envelope", ...
    "kinematic_mismatch","mixed"];
assert(any(attack_type == valid_types),'Unsupported RiskFusion v2 attack type.');
attack_cfg = fill_attack_defaults(attack_cfg);
Xmsg_att = Xmsg;
Xcomm_att = Xcomm;
attack_meta = struct( ...
    'attack_type',attack_type, ...
    'position_bias',attack_cfg.position_bias, ...
    'velocity_bias',attack_cfg.velocity_bias, ...
    'physics_tail_length',attack_cfg.physics_tail_length, ...
    'physics_acc_excess',attack_cfg.physics_acc_excess, ...
    'physics_attack_acceleration',trust_params.a_max+attack_cfg.physics_acc_excess, ...
    'data_weight',attack_cfg.data_weight, ...
    'physics_weight',attack_cfg.physics_weight);
switch attack_type
    case "none"
        return
    case "data_bias"
        [Xmsg_att,Xcomm_att] = apply_data_bias(Xmsg_att,Xcomm_att,Ts,attack_cfg);
    case "physics_envelope"
        Xmsg_att = apply_weighted_tail_physics_attack(Xmsg_att,Ts,trust_params,attack_cfg);
        Xcomm_att = apply_weighted_tail_physics_attack(Xcomm_att,Ts,trust_params,attack_cfg);
    case "kinematic_mismatch"
        start_idx = max(2,size(Xmsg_att,1)-attack_cfg.physics_tail_length+1);
        Xmsg_att(start_idx:end,2) = Xmsg_att(start_idx:end,2) + ...
            attack_cfg.velocity_bias;
        Xcomm_att(start_idx:end,2) = Xcomm_att(start_idx:end,2) + ...
            attack_cfg.velocity_bias;
    case "mixed"
        [Xmsg_att,Xcomm_att] = apply_data_bias(Xmsg_att,Xcomm_att,Ts,attack_cfg);
        Xmsg_att = apply_weighted_tail_physics_attack(Xmsg_att,Ts,trust_params,attack_cfg);
        Xcomm_att = apply_weighted_tail_physics_attack(Xcomm_att,Ts,trust_params,attack_cfg);
end
end

function [Xmsg,Xcomm] = apply_data_bias(Xmsg,Xcomm,Ts,cfg)
tau = (0:size(Xmsg,1)-1)'*Ts;
position_bias = cfg.data_weight*cfg.position_bias;
velocity_bias = cfg.data_weight*cfg.velocity_bias;
position_offset = position_bias + tau*velocity_bias;
velocity_offset = velocity_bias*ones(size(Xmsg,1),1);
assert(max(abs(diff(position_offset)-Ts*velocity_bias)) <= 1e-12);
Xmsg(:,1) = Xmsg(:,1)+position_offset;
Xmsg(:,2) = Xmsg(:,2)+velocity_offset;
Xcomm(:,1) = Xcomm(:,1)+position_offset;
Xcomm(:,2) = Xcomm(:,2)+velocity_offset;
end

function X_att = apply_weighted_tail_physics_attack(X,Ts,p,cfg)
weight = min(max(cfg.physics_weight,0),1);
if weight == 0
    X_att = X;
    return
end
X_bad = apply_tail_physics_attack(X,Ts,p, ...
    cfg.physics_tail_length,cfg.physics_acc_excess);
X_att = X + weight*(X_bad-X);
end

function X_att = apply_tail_physics_attack(X,Ts,p,tail_length,acc_excess)
X_att = X;
n = size(X_att,1);
tail_length = min(max(round(tail_length),1),n-2);
start_idx = n-tail_length;
attack_acceleration = p.a_max+acc_excess;
for kk = start_idx:n-1
    X_att(kk+1,2) = X_att(kk,2)+Ts*attack_acceleration;
    X_att(kk+1,1) = X_att(kk,1)+ ...
        0.5*Ts*(X_att(kk,2)+X_att(kk+1,2));
end
end

function cfg = fill_attack_defaults(cfg)
defaults = struct('position_bias',5.0,'velocity_bias',3.0, ...
    'physics_tail_length',3,'physics_acc_excess',0.5, ...
    'data_weight',1.0,'physics_weight',1.0);
names = fieldnames(defaults);
for k = 1:numel(names)
    if ~isfield(cfg,names{k}) || isempty(cfg.(names{k}))
        cfg.(names{k}) = defaults.(names{k});
    end
end
end
