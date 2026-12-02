function edge = TrustAdmission(Xmsg,Xmsg_prev,Xcomm,Xsafe,pos_real,vel_real,Ts,offset,trust_params,T_hist_prev, ...
    enable_terminal_specific_admission,terminal_admission_mode)
if nargin < 11 || isempty(enable_terminal_specific_admission)
    enable_terminal_specific_admission = false;
end
if ~isscalar(enable_terminal_specific_admission)
    error('ZT20:InvalidTerminalAdmissionSwitch', ...
        'enable_terminal_specific_admission must be a scalar logical.');
end
enable_terminal_specific_admission = logical(enable_terminal_specific_admission);
if nargin < 12 || isempty(terminal_admission_mode)
    if enable_terminal_specific_admission
        terminal_admission_mode = "hard_fullrisk";
    else
        terminal_admission_mode = "shared";
    end
end
terminal_admission_mode = lower(string(terminal_admission_mode));
if ~isscalar(terminal_admission_mode) || ~any(terminal_admission_mode == ["shared","hard_fullrisk","direct_evidence"])
    error('ZT20:InvalidTerminalAdmissionMode', ...
        'terminal_admission_mode must be shared, hard_fullrisk, or direct_evidence.');
end
% Trajectory risk
[R_dp,~,R_data,R_phy,T_dp,info] = TrajectoryRisk( ...
    Xmsg,Xmsg_prev,pos_real,vel_real,Ts,trust_params);
% Asymmetric historical trust, maintained separately for each directed edge
T_inst = min(max(T_dp,0),1);
if T_inst < T_hist_prev
    eta = trust_params.eta_down;
else
    eta = trust_params.eta_up;
end
T_hist = min(max((1-eta)*T_hist_prev + eta*T_inst,0),1);
T_ij = T_hist;
% Running cooperative cost uses historical trust
lambda_run = min(max(trust_params.lambda_min + (1-trust_params.lambda_min)*T_hist, ...
    trust_params.lambda_min),1);
% Terminal admission combines history with current direct evidence
R_obs = min(max(info.R_obs,0),1);
R_phy_term = min(max(R_phy,0),1);
R_term = min(max(1-(1-R_obs)*(1-R_phy_term),0),1);
T_inst_term = min(max(1-R_term,0),1);
switch terminal_admission_mode
    case "shared"
        T_term = T_hist;
    case "hard_fullrisk"
        T_term = min(T_inst,T_hist);
    case "direct_evidence"
        T_term = min(T_inst_term,T_hist);
end
lambda_term = min(max(trust_params.lambda_min + (1-trust_params.lambda_min)*T_term, ...
    trust_params.lambda_min),1);
% Safe and admitted references in receiver coordinates
Xsafe_target = [Xsafe(:,1)-offset,Xsafe(:,2)];
Xterm_adm = lambda_term*Xcomm + (1-lambda_term)*Xsafe_target;
edge = struct('R_data',R_data,'R_phy',R_phy,'R_dp',R_dp,'T_dp',T_dp, ...
    'R_obs',R_obs,'R_term',R_term,'T_inst',T_inst,'T_inst_term',T_inst_term, ...
    'T_term',T_term,'T_hist',T_hist,'T_ij',T_ij, ...
    'lambda_ij',lambda_run,'lambda_run',lambda_run,'lambda_term',lambda_term, ...
    'eps_obs',info.r_obs_p+info.r_obs_v,'eps_v',info.r_shift_v, ...
    'eps_dyn',info.r_kin,'eps_acc',info.r_acc,'risk_info',info, ...
    'Xsafe',Xsafe,'Xsafe_target',Xsafe_target,'Xterm_adm',Xterm_adm, ...
    'Xterm_adm_run',lambda_run*Xcomm + (1-lambda_run)*Xsafe_target, ...
    'Xcomm',Xcomm,'terminal_ref_error',norm(Xterm_adm(end,:)-Xcomm(end,:)), ...
    'enable_terminal_specific_admission',enable_terminal_specific_admission, ...
    'terminal_admission_mode',terminal_admission_mode);
end
