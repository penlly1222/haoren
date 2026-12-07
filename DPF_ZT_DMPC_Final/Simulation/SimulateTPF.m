function [summary,result_path] = SimulateTPF(scenario,output_dir,run_tag,verbose,mode,use_terminal_trust_fusion, ...
    parameter_file_override,Qs_v_override,diagnostic_override,clgaOptions)

% TPF simulation: explicit Original/Proposed mode and local predecessor graph.
% V1 uses V0; V2 combines V0 and V1; V3+ coordinate with two predecessors.
% Optional 10th argument clgaOptions activates CLGA V2.5 when mode=="proposed".
% Initialization
if nargin < 1 || isempty(scenario)
    scenario=struct('attack_type',"none");
end
if nargin < 2 || isempty(output_dir)
    output_dir=pwd;
end
if nargin < 3 || isempty(run_tag)
    run_tag="tpf20";
end
if nargin < 4
    verbose=false;
end
if nargin < 5 || isempty(mode)
    mode="proposed";
end
if nargin < 6 || isempty(use_terminal_trust_fusion)
    use_terminal_trust_fusion=true;
end
if nargin < 7
    parameter_file_override='';
end
if nargin < 8
    Qs_v_override=[];
end
if nargin < 9 || isempty(diagnostic_override)
    diagnostic_override=struct();
end
if nargin < 10
    clgaOptions=[];
end
mode=lower(string(mode));
assert(ismember(mode,["original","proposed"]),'TPF mode must be original or proposed.');
is_proposed=mode=="proposed";
clga_enabled = is_proposed && isstruct(clgaOptions) && ~isempty(fieldnames(clgaOptions)) && ...
    (~isfield(clgaOptions,'enabled') || logical(clgaOptions.enabled));
if clga_enabled
    [summary,result_path] = SimulateCLGAPlatoonCore("TPF",scenario,output_dir,run_tag, ...
        verbose,parameter_file_override,Qs_v_override,diagnostic_override,clgaOptions);
    return
end

% Formal entries select the Zheng TPF reference; optional reference modes stay explicit.
tpf_reference_mode="zheng";
exact_zheng_reproduction=false;
exp_dir=fileparts(mfilename('fullpath'));
project_root=fileparts(exp_dir);
SetupPaths();
enable_terminal_specific_admission=false;
terminal_admission_mode="shared";
save_original_failure_snapshots=false;
capture_violation_events=zeros(0,2);
allow_non20=false;
allow_custom_horizon=false;
if isstruct(diagnostic_override) && isfield(diagnostic_override,'allow_non20') && ~isempty(diagnostic_override.allow_non20)
    allow_non20=logical(diagnostic_override.allow_non20);
end
if isstruct(diagnostic_override) && isfield(diagnostic_override,'allow_custom_horizon') && ~isempty(diagnostic_override.allow_custom_horizon)
    allow_custom_horizon=logical(diagnostic_override.allow_custom_horizon);
end
if is_proposed
    if isstruct(diagnostic_override)
        if isfield(diagnostic_override,'tpf_reference_mode') && ~isempty(diagnostic_override.tpf_reference_mode)
            tpf_reference_mode=lower(string(diagnostic_override.tpf_reference_mode));
        end
        if isfield(diagnostic_override, ...
            'enable_terminal_specific_admission') && ~isempty(diagnostic_override.enable_terminal_specific_admission)
            enable_terminal_specific_admission=logical(diagnostic_override.enable_terminal_specific_admission);
        end
        if isfield(diagnostic_override,'terminal_admission_mode') && ~isempty(diagnostic_override.terminal_admission_mode)
            terminal_admission_mode=lower(string(diagnostic_override.terminal_admission_mode));
        elseif enable_terminal_specific_admission
            terminal_admission_mode="hard_fullrisk";
        end
        if isfield(diagnostic_override,'save_original_failure_snapshots') && ~isempty(diagnostic_override.save_original_failure_snapshots)
            save_original_failure_snapshots=logical(diagnostic_override.save_original_failure_snapshots);
        end
        if isfield(diagnostic_override,'exact_zheng_reproduction') && ~isempty(diagnostic_override.exact_zheng_reproduction)
            exact_zheng_reproduction=logical(diagnostic_override.exact_zheng_reproduction);
        end
    elseif islogical(diagnostic_override) || (isnumeric(diagnostic_override) && isscalar(diagnostic_override))
        enable_terminal_specific_admission=logical(diagnostic_override);
        if enable_terminal_specific_admission
            terminal_admission_mode="hard_fullrisk";
        end
    end
    if isempty(terminal_admission_mode)
        terminal_admission_mode="direct_evidence";
    end
    assert(ismember(terminal_admission_mode,["shared","hard_fullrisk","direct_evidence"]), ...
        'Invalid TPF terminal admission mode.');
elseif isstruct(diagnostic_override)
    if isfield(diagnostic_override,'tpf_reference_mode') && ~isempty(diagnostic_override.tpf_reference_mode)
        tpf_reference_mode=lower(string(diagnostic_override.tpf_reference_mode));
    end
    if isfield(diagnostic_override,'save_original_failure_snapshots') && ~isempty(diagnostic_override.save_original_failure_snapshots)
        save_original_failure_snapshots=logical(diagnostic_override.save_original_failure_snapshots);
    end
    if isfield(diagnostic_override,'exact_zheng_reproduction') && ~isempty(diagnostic_override.exact_zheng_reproduction)
        exact_zheng_reproduction=logical(diagnostic_override.exact_zheng_reproduction);
    end
end
if ~is_proposed && isstruct(diagnostic_override) && ...
        isfield(diagnostic_override,'captureViolationEvents') && ...
        ~isempty(diagnostic_override.captureViolationEvents)
    capture_violation_events=double(diagnostic_override.captureViolationEvents);
    assert(size(capture_violation_events,2)==2 && ...
        all(isfinite(capture_violation_events),'all') && ...
        all(capture_violation_events==round(capture_violation_events),'all'), ...
        'captureViolationEvents must contain integer [step,vehicle] rows.');
    save_original_failure_snapshots=true;
end
assert(ismember(tpf_reference_mode,["zheng","local_memory","local_edge_average","local_constant_velocity"]), ...
    'Invalid TPF reference mode.');
if tpf_reference_mode=="zheng"
    exact_zheng_reproduction=logical(exact_zheng_reproduction);
end
parameter_file=char(parameter_file_override);
if isempty(parameter_file)
    parameter_file=fullfile(project_root,'Parameters','PlatoonParameter_15veh_T18.mat');
end
assert(isfile(parameter_file),'TPF parameter file not found: %s',parameter_file);
load(parameter_file);
if ~exist('seed','var')
    seed=[];
end
if ~(exact_zheng_reproduction && tpf_reference_mode=="zheng")
    assert((Num_veh==15 || allow_non20) && abs(Tim_step-0.1)<1e-12 && (abs(Time_sim-18)<1e-12 || allow_custom_horizon), ...
        'TPF runner requires N=15, Ts=0.1 s and T=18 s unless an explicit dimension override is supplied.');
end
scenario=normalize_scenario(scenario);
Np=20;
d=20;

% Formal main-experiment leader profile, inherited exactly from TPLF/PF.
[x0_ref,v0_ref,a0,x0,v0]=LeaderReference(Num_step,Np,Tim_step);
Postion=zeros(Num_step,Num_veh);
Velocity=zeros(Num_step,Num_veh);
Torque=zeros(Num_step,Num_veh);
U=zeros(Num_step,Num_veh);
Cost=NaN(Num_step,Num_veh);
Exitflg=NaN(Num_step,Num_veh);
fallback_used=false(Num_step,Num_veh);
for veh=1:Num_veh
    Postion(1,veh)=x0(1)-veh*d;
    Velocity(1,veh)=20;
    Torque(1,veh)=(Mass(veh)*g*f+Ca(veh)*Velocity(1,veh)^2)*R(veh)/Eta;
end
F=repmat({10*eye(2)},1,Num_veh);
G=repmat({5*eye(2)},1,Num_veh);
Q=repmat({10*eye(2)},1,Num_veh);
Rcost=ones(1,Num_veh);
G{1}=zeros(2);
if tpf_reference_mode=="zheng"

    % Zheng TPF uses Q1/Q2=10I and Q3...=0.  Do not replace this
    % topology-specific source structure with a common 20-car weight.
    if Num_veh>=3
        Q(3:end)={zeros(2)};
    end
end
trust_params=TrustParameters();
Qs=trust_params.Qs;
if isempty(Qs_v_override)
    Qs_v=trust_params.Qs_v;
else
    Qs_v=double(Qs_v_override);
end
assert(isscalar(Qs_v) && isfinite(Qs_v) && Qs_v>=0,'Qs_v must be finite and nonnegative.');
if is_proposed
    lambda_min=trust_params.lambda_min;
    safe_accel_min=trust_params.safe_accel_min;
    safe_accel_max=trust_params.safe_accel_max;
else
    lambda_min=NaN;
    safe_accel_min=NaN;
    safe_accel_max=NaN;
end
sender_parameters=cell(Num_veh,1);
if is_proposed
    for sender=1:Num_veh
        sender_parameters{sender}=BindVehicleTrustParameters(trust_params, ...
            Mass(sender),R(sender),Eta,Tao(sender),Torquebound(sender,:),AccMin,AccMax);
    end
end
attack_cfg=struct('position_bias',5.0,'velocity_bias',3.0,'physics_tail_length',3, ...
    'physics_acc_excess',0.5,'data_weight',1.0,'physics_weight',1.0,'slow_drift_rate',[0.35,0.25]);

% Public edge-wise histories. Original keeps these as NaN to make the lack
% of Zero-Trust mechanics explicit in downstream audits.
H=NaN(Num_step,Num_veh,Num_veh);
lambda_history=H;
lambda_raw_history=H;
lambda_applied_history=H;
lambda_run_history=H;
lambda_term_history=H;
risk_history=H;
R_data_hist=H;
R_phy_hist=H;
R_dp_hist=H;
R_term_hist=H;
T_dp_hist=H;
T_inst_history=H;
T_inst_term_history=H;
T_hist_hist=H;
T_term_history=H;
T_ij_hist=H;
R_obs_hist=H;
R_shift_hist=H;
R_kin_hist=H;
R_acc_hist=H;
R_jerk_hist=H;
eps_obs_hist=H;
eps_v_hist=H;
eps_dyn_hist=H;
eps_acc_hist=H;
terminal_lambda_history=H;
terminal_lambda_applied_history=H;
terminal_ref_error=H;
if is_proposed
    [~,~,~,~,~,risk_info_template]=TrajectoryRisk([0 0;0 0],[],0,0,Tim_step,trust_params);
    risk_info_hist=repmat(risk_info_template,Num_step,Num_veh,Num_veh);
else
    risk_info_hist=[];
end
terminal_original_aggregate_history=NaN(Num_step,Num_veh,3);
terminal_safe_aggregate_history=NaN(Num_step,Num_veh,3);
terminal_trust_aggregate_raw_history=NaN(Num_step,Num_veh,3);
terminal_applied_history=NaN(Num_step,Num_veh,3);
terminal_projection_used_history=false(Num_step,Num_veh);
raw_terminal_target_hist=NaN(Num_step,Num_veh,3);
applied_terminal_target_hist=NaN(Num_step,Num_veh,3);
sender_actual_hist=NaN(Num_step,Num_veh,Num_veh,2);
sender_prediction_head_hist=sender_actual_hist;
log_fresh_prediction_horizon=~is_proposed && isfield(scenario,'logFreshPredictionHorizon') && logical(scenario.logFreshPredictionHorizon);
if log_fresh_prediction_horizon
    fresh_prediction_history=NaN(Num_step,size(scenario.attack_edges,1),Np+1,2);
    held_prediction_history=NaN(Num_step,size(scenario.attack_edges,1),Np+1,2);
end
received_message_head_hist=sender_actual_hist;
physics_envelope_hist=NaN(Num_step,Num_veh,Num_veh,3);
message_prediction_error_hist=H;
assumed_trajectory_error_hist=H;
attack_edge_history=false(Num_step,size(scenario.attack_edges,1));
attack_pulse_index_history=zeros(Num_step,size(scenario.attack_edges,1));
attack_data_scale_history=ones(Num_step,size(scenario.attack_edges,1));
attack_physics_scale_history=ones(Num_step,size(scenario.attack_edges,1));
attack_effective_type_history=repmat("none",Num_step,size(scenario.attack_edges,1));
packet_received_history=NaN(Num_step,Num_veh,Num_veh);
held_packet_used_history=false(Num_step,Num_veh,Num_veh);
packet_age_history=NaN(Num_step,Num_veh,Num_veh);
used_message_head_history=NaN(Num_step,Num_veh,Num_veh,2);
used_message_prediction_error_hist=NaN(Num_step,Num_veh,Num_veh);
T_hist_state=ones(Num_veh,Num_veh);
Xmsg_prev_state=cell(Num_veh,Num_veh);
Xhold_state=cell(Num_veh,Num_veh);
packet_age_state=zeros(Num_veh,Num_veh);
Pa=zeros(Np+1,Num_veh);
Va=zeros(Np+1,Num_veh);
ua=zeros(Np,Num_veh);
Pa_next=zeros(Np+1,Num_veh);
Va_next=zeros(Np+1,Num_veh);
for veh=1:Num_veh
    ua(:,veh)=Torque(1,veh);
    Pa(1,veh)=Postion(1,veh);
    Va(1,veh)=Velocity(1,veh);
    Ta=Torque(1,veh);
    for k=1:Np
        [Pa(k+1,veh),Va(k+1,veh),Ta]=VehicleDynamics(ua(k,veh),Tim_step,Pa(k,veh),Va(k,veh),Ta,Mass(veh),R(veh),g,f,Eta,Ca(veh),Tao(veh));
    end
end
settings=DMPCSolverSettings();
if tpf_reference_mode=="zheng" && (~is_proposed || exact_zheng_reproduction)

    % Exact source reproduction uses the source optimset, not the modern
    % validated/projection settings used by the modern Proposed path.
    options=optimset('Display','off','TolFun',1e-5,'MaxIter',2000, ...
        'LargeScale','off','RelLineSrchBnd',[], ...
        'RelLineSrchBndDuration',1);
else
    options=settings.primary_options;
end
scales=zeros(Num_veh,3);
for veh=1:Num_veh
    scales(veh,:)=[settings.terminal_projection_position_scale_factor*d,settings.terminal_projection_velocity_scale, ...
        settings.terminal_projection_torque_capacity_factor*max(abs(Torquebound(veh,:)))];
end
if is_proposed
    solver_diagnostics=repmat(BuildSolverDiagnostic(),Num_step,Num_veh);
    solver_attempt_diagnostics=cell(Num_step,Num_veh);
else
    solver_diagnostics=[];
    solver_attempt_diagnostics={};
end
wall_clock_time_per_control_step=NaN(Num_step,1);
original_failure_snapshots=cell(0,1);
topology_edges=zeros(0,2);
for receiver=2:Num_veh
    topology_edges(end+1,:)=[receiver,receiver-1];

    %#ok<AGROW>
    if receiver>=3
        topology_edges(end+1,:)=[receiver,receiver-2];
    end %#ok<AGROW>
end
if exact_zheng_reproduction && tpf_reference_mode=="zheng"
    step_end=Num_step-Np;
else
    step_end=Num_step;
end

% Communication, optimization, and receding-horizon execution
% Receding-horizon simulation
for step=2:step_end
    step_timer=tic;
    t_now=(step-1)*Tim_step;
    sched=BuildAttackSchedule(t_now,scenario);
    attack_edge_history(step,:)=sched.active(:).';
    attack_pulse_index_history(step,:)=sched.pulse_index(:).';
    attack_data_scale_history(step,:)=sched.data_scale(:).';
    attack_physics_scale_history(step,:)=sched.physics_scale(:).';
    attack_effective_type_history(step,:)=sched.effective_type(:).';
    for veh=1:Num_veh
        Vehicle_Type=[Mass(veh),R(veh),g,f,Eta,Ca(veh),Tao(veh)];
        X0=[Postion(step-1,veh),Velocity(step-1,veh),Torque(step-1,veh)];
        % Communication and trajectory verification
        Xa=[Pa(:,veh),Va(:,veh)];
        local_hold_velocity=NaN;
        if tpf_reference_mode=="zheng"

            % Keep the source Xdes path for every vehicle.  In Zheng TPF,
            % Q3+ is zero, so downstream leader tracking is removed by the
            % source weight rather than by replacing Xdes with Xa.
            Xdes=[x0_ref(step-1:step+Np-1)-veh*d,v0_ref(step-1:step+Np-1)];
        elseif veh==1
            Xdes=[x0_ref(step-1:step+Np-1)-veh*d,v0_ref(step-1:step+Np-1)];
        else

            % No global leader pinning in TPF: retain only local assumed memory.
            Xdes=Xa;
        end
        neighbors=zeros(1,0);
        Xcomm_cell=cell(1,0);
        Xsafe_cell=cell(1,0);
        lambda_vec=zeros(1,0);
        offset_vec=zeros(1,0);
        edge_eval_cell=cell(1,0);
        projection_lambda=zeros(1,0);
        projection_R_data=zeros(1,0);
        projection_R_phy=zeros(1,0);
        projection_R_dp=zeros(1,0);
        if tpf_reference_mode=="zheng"
            if veh==1
                neighbors=zeros(1,0);
            elseif veh==2
                neighbors=1;
            else
                neighbors=[veh-1,veh-2];
            end
        elseif veh>=2
            neighbors=veh-1;
            if veh>=3
                neighbors=[neighbors,veh-2];
            end
        end
        if ~isempty(neighbors)
            for mm=1:numel(neighbors)
                sender=neighbors(mm);
                offset=(veh-sender)*d;
                Xmsg_nom=[Pa(:,sender),Va(:,sender)];
                Xcomm=[Xmsg_nom(:,1)-offset,Xmsg_nom(:,2)];
                edge_idx=find(scenario.attack_edges(:,1)==veh & scenario.attack_edges(:,2)==sender,1);
                if log_fresh_prediction_horizon && ~isempty(edge_idx)
                    fresh_prediction_history(step,edge_idx,:,:)=reshape(Xmsg_nom,1,1,Np+1,2);
                end
                effectiveType="none";
                if ~isempty(edge_idx) && sched.active(edge_idx)
                    effectiveType=string(sched.effective_type(edge_idx));
                end
                isPacketLoss=effectiveType=="packet_loss";
                if isPacketLoss
                    if isempty(Xhold_state{veh,sender})
                        error('ZT20:MissingHeldPacket', ...
                            'Packet loss without prior delivery at t=%g, edge %d<-%d.',t_now,veh,sender);
                    end
                    Xused_abs=ShiftHeldPacket(Xhold_state{veh,sender},Tim_step);
                    Xhold_state{veh,sender}=Xused_abs;
                    packet_age_state(veh,sender)=packet_age_state(veh,sender)+1;
                    Xcomm=[Xused_abs(:,1)-offset,Xused_abs(:,2)];
                    Xmsg_eval=NaN(size(Xused_abs));
                    Xmsg_prev_state{veh,sender}=[];
                    packet_received_history(step,veh,sender)=0;
                    held_packet_used_history(step,veh,sender)=true;
                    packet_age_history(step,veh,sender)=packet_age_state(veh,sender);
                else
                    Xmsg_eval=Xmsg_nom;
                    if is_proposed
                        if ~isempty(edge_idx) && sched.active(edge_idx)
                            sender_attack_params=sender_parameters{sender};
                            pulse_attack_cfg=attack_cfg;
                            pulse_attack_cfg.data_weight=sched.data_scale(edge_idx);
                            pulse_attack_cfg.physics_weight=sched.physics_scale(edge_idx);
                            [Xmsg_eval,Xcomm]=ApplyAttack(Xmsg_eval,Xcomm,sched.effective_type(edge_idx),Tim_step, ...
                                sender_attack_params,pulse_attack_cfg);
                        end
                    else
                        [Xcomm,Xmsg_eval]=ApplyOriginalAttack(Xmsg_eval,Xcomm,veh,sender,sched,scenario,attack_cfg,Tim_step,t_now);
                    end
                    Xused_abs=Xmsg_eval;
                    Xhold_state{veh,sender}=Xmsg_eval;
                    packet_age_state(veh,sender)=0;
                    packet_received_history(step,veh,sender)=1;
                    packet_age_history(step,veh,sender)=0;
                end
                sender_prediction_head_hist(step,veh,sender,:)=Xmsg_nom(1,1:2);
                if log_fresh_prediction_horizon && ~isempty(edge_idx) && isPacketLoss
                    held_prediction_history(step,edge_idx,:,:)=reshape(Xused_abs,1,1,Np+1,2);
                end
                received_message_head_hist(step,veh,sender,:)=Xmsg_eval(1,1:2);
                used_message_head_history(step,veh,sender,:)=Xused_abs(1,1:2);
                if is_proposed
                    sender_trust_params=sender_parameters{sender};
                    pos_real=Postion(step-1,sender);
                    vel_real=Velocity(step-1,sender);
                    Xsafe=SafeTrajectory(pos_real,vel_real,Tim_step,Np);
                    if isPacketLoss
                        Xmsg_prev_aligned=[];
                    else
                        Xmsg_prev_aligned=AlignPreviousPacket(Xmsg_prev_state{veh,sender},pos_real,vel_real,Tim_step);
                    end
                    % Historical trust and distinct running/terminal admission
                edge=TrustAdmission(Xmsg_eval,Xmsg_prev_aligned,Xcomm,Xsafe,pos_real,vel_real,Tim_step,offset,sender_trust_params, ...
                        T_hist_state(veh,sender),enable_terminal_specific_admission,terminal_admission_mode);
                    if ~isPacketLoss
                        Xmsg_prev_state{veh,sender}=Xmsg_eval;
                    end
                    T_hist_state(veh,sender)=edge.T_hist;
                    edge_eval_cell{mm}=edge;
                    lambda_vec(mm)=edge.lambda_run;
                    projection_lambda(mm)=edge.lambda_term;
                    projection_R_data(mm)=edge.R_data;
                    projection_R_phy(mm)=edge.R_phy;
                    projection_R_dp(mm)=edge.R_dp;
                    lambda_history(step,veh,sender)=edge.lambda_run;
                    lambda_raw_history(step,veh,sender)=edge.lambda_run;
                    lambda_applied_history(step,veh,sender)=edge.lambda_run;
                    lambda_run_history(step,veh,sender)=edge.lambda_run;
                    lambda_term_history(step,veh,sender)=edge.lambda_term;
                    risk_history(step,veh,sender)=edge.R_dp;
                    R_data_hist(step,veh,sender)=edge.R_data;
                    R_phy_hist(step,veh,sender)=edge.R_phy;
                    R_dp_hist(step,veh,sender)=edge.R_dp;
                    R_term_hist(step,veh,sender)=edge.R_term;
                    T_dp_hist(step,veh,sender)=edge.T_dp;
                    T_inst_history(step,veh,sender)=edge.T_inst;
                    T_inst_term_history(step,veh,sender)=edge.T_inst_term;
                    T_hist_hist(step,veh,sender)=edge.T_hist;
                    T_term_history(step,veh,sender)=edge.T_term;
                    T_ij_hist(step,veh,sender)=edge.T_ij;
                    eps_obs_hist(step,veh,sender)=edge.eps_obs;
                    eps_v_hist(step,veh,sender)=edge.eps_v;
                    eps_dyn_hist(step,veh,sender)=edge.eps_dyn;
                    eps_acc_hist(step,veh,sender)=edge.eps_acc;
                    terminal_lambda_history(step,veh,sender)=edge.lambda_term;
                    terminal_lambda_applied_history(step,veh,sender)=edge.lambda_term;
                    terminal_ref_error(step,veh,sender)=edge.terminal_ref_error;
                    info=edge.risk_info;
                    R_obs_hist(step,veh,sender)=info.R_obs;
                    R_shift_hist(step,veh,sender)=info.R_shift;
                    R_kin_hist(step,veh,sender)=info.R_kin;
                    R_acc_hist(step,veh,sender)=info.R_acc;
                    R_jerk_hist(step,veh,sender)=info.R_jerk;
                    risk_info_hist(step,veh,sender)=info;
                    sender_actual_hist(step,veh,sender,:)=[pos_real,vel_real];
                    physics_envelope_hist(step,veh,sender,:)=[sender_trust_params.a_min,sender_trust_params.a_max, ...
                        sender_trust_params.jerk_max];
                    if ~isPacketLoss
                        message_prediction_error_hist(step,veh,sender)=norm(Xmsg_eval(1,1:2)-[pos_real,vel_real]);
                    end
                    used_message_prediction_error_hist(step,veh,sender)=norm(Xused_abs(1,1:2)-[pos_real,vel_real]);
                    assumed_trajectory_error_hist(step,veh,sender)=max(abs(Xmsg_nom-Xsafe),[],'all');
                else
                    Xsafe=[];
                end
                Xcomm_cell{mm}=Xcomm;
                Xsafe_cell{mm}=Xsafe;
                offset_vec(mm)=offset;
            end
        end
        if veh>=2 && tpf_reference_mode=="local_edge_average"

            % Local-only TPF consistency reference. Each predecessor edge
            % contributes its own receiver-coordinate trajectory; attacked
            % Proposed edges contribute the already admitted trajectory.
            % No risk values are averaged and no global leader is injected.
            Xdes=zeros(Np+1,2);
            for mm=1:numel(neighbors)
                if is_proposed
                    Xdes=Xdes+edge_eval_cell{mm}.Xterm_adm;
                else
                    Xdes=Xdes+Xcomm_cell{mm};
                end
            end
            Xdes=Xdes/numel(neighbors);
        end
        if veh>=2 && tpf_reference_mode=="local_constant_velocity"

            % Local zero-order-hold velocity reference.  The reference is
            % formed from the current received/admitted packet head on each
            % local edge, then held over the prediction horizon.  Position
            % starts at the receiver's current position, so this adds local
            % velocity consensus without imposing a global leader position.
            v_local=0;
            for mm=1:numel(neighbors)
                if is_proposed
                    v_local=v_local+edge_eval_cell{mm}.Xterm_adm(1,2);
                else
                    v_local=v_local+Xcomm_cell{mm}(1,2);
                end
            end
            v_local=v_local/numel(neighbors);
            local_hold_velocity=v_local;
            Xdes=zeros(Np+1,2);
            Xdes(:,2)=v_local;
            Xdes(1,1)=X0(1);
            for kk=1:Np
                Xdes(kk+1,1)=Xdes(kk,1)+Tim_step*v_local;
            end
        end
        if is_proposed
            mpc=struct('Np',Np,'Ts',Tim_step,'X0',X0,'vehicle',Vehicle_Type, ...
                'Q',Q{veh},'Xdes',Xdes,'R',Rcost(veh),'F',F{veh},'Xa',Xa,'G',G{veh});
            neighbor=struct('received',{Xcomm_cell},'safe',{Xsafe_cell}, ...
                'lambda_run',lambda_vec,'offset',offset_vec,'Qs',Qs,'Qs_v',Qs_v);
            edge_cost_fun=@(u) TPFDPFZTRunningCost(u,mpc,neighbor);
        else
            edge_cost_fun=@(u) TPFOriginalRunningCost(Np,Tim_step,X0,u,Vehicle_Type,Q{veh},Xdes,Rcost(veh),F{veh},Xa,G{veh},Xcomm_cell);
        end
        if veh==1
            original_pv=Xdes(end,:);
            safe_pv=original_pv;
            trust_pv=original_pv;
            selected_pv=original_pv;
            if ~is_proposed && tpf_reference_mode=="zheng"
                cost_fun=@(u) SingleNeighborRunningCost(Np,Tim_step,X0,u,Vehicle_Type,Q{veh},Xdes,Rcost(veh),F{veh},Xa,G{veh},zeros(Np+1,2));
            else
                cost_fun=edge_cost_fun;
            end
            neighbor_reference=[original_pv,(Ca(veh)*original_pv(2)^2+Mass(veh)*g*f)/Eta*R(veh)];
        elseif tpf_reference_mode=="zheng" && veh==2

            % Zheng TPF V2 retains the global leader component in both its
            % source terminal average and its Xdes/Q2 stage branch.  The
            % predecessor information is the sole edge-wise Trust input.
            original_pv=(Xcomm_cell{1}(end,:)+Xdes(end,:))/2;
            safe_pv=original_pv;
            trust_pv=original_pv;
            if is_proposed
                trust_pv=(edge_eval_cell{1}.Xterm_adm(end,:)+Xdes(end,:))/2;
                attacked=~isempty(find(sched.active & scenario.attack_edges(:,1)==veh & scenario.attack_edges(:,2)==neighbors(1),1));
                if attacked
                    safe_pv=(edge_eval_cell{1}.Xsafe_target(end,:)+Xdes(end,:))/2;
                end
            end
            if is_proposed && use_terminal_trust_fusion
                selected_pv=trust_pv;
            else
                selected_pv=original_pv;
            end
            if ~is_proposed && tpf_reference_mode=="zheng"
                cost_fun=@(u) SingleNeighborRunningCost(Np,Tim_step,X0,u,Vehicle_Type,Q{veh},Xdes,Rcost(veh),F{veh},Xa,G{veh},Xcomm_cell{1});
            else
                cost_fun=edge_cost_fun;
            end
            neighbor_reference=[original_pv,(Ca(veh)*original_pv(2)^2+Mass(veh)*f*g)/Eta*R(veh)];
        else
            denom=numel(neighbors);
            original_pv=zeros(1,2);
            safe_pv=zeros(1,2);
            trust_pv=zeros(1,2);
            for mm=1:numel(neighbors)
                original_pv=original_pv+Xcomm_cell{mm}(end,:);
                if is_proposed
                    trust_pv=trust_pv+edge_eval_cell{mm}.Xterm_adm(end,:);
                    attacked=~isempty(find(sched.active & scenario.attack_edges(:,1)==veh & scenario.attack_edges(:,2)==neighbors(mm),1));
                    if attacked
                        safe_pv=safe_pv+edge_eval_cell{mm}.Xsafe_target(end,:);
                    else
                        safe_pv=safe_pv+Xcomm_cell{mm}(end,:);
                    end
                else
                    safe_pv=safe_pv+Xcomm_cell{mm}(end,:);
                    trust_pv=safe_pv;
                end
            end
            original_pv=original_pv/denom;
            safe_pv=safe_pv/denom;
            trust_pv=trust_pv/denom;
            if is_proposed && use_terminal_trust_fusion
                selected_pv=trust_pv;
            else
                selected_pv=original_pv;
            end
            if tpf_reference_mode=="local_constant_velocity" && isfinite(local_hold_velocity)

                % Keep terminal equality consistent with the local hold
                % reference; Xdes alone is dominated by that equality.
                selected_pv=[X0(1)+Np*Tim_step*local_hold_velocity,local_hold_velocity];
            end
            if ~is_proposed && tpf_reference_mode=="zheng"
                cost_fun=@(u) TwoPredecessorRunningCost(Np,Tim_step,X0,u,Vehicle_Type,Q{veh},Xdes,Rcost(veh),F{veh},Xa,G{veh},Xcomm_cell{1}, ...
                    Xcomm_cell{2});
            else
                cost_fun=edge_cost_fun;
            end
            neighbor_reference=[original_pv,(Ca(veh)*original_pv(2)^2+Mass(veh)*g*f)/Eta*R(veh)];
        end
        torque_original=(Ca(veh)*original_pv(2)^2+Mass(veh)*f*g)/Eta*R(veh);
        torque_safe=(Ca(veh)*safe_pv(2)^2+Mass(veh)*f*g)/Eta*R(veh);
        torque_trust=(Ca(veh)*trust_pv(2)^2+Mass(veh)*f*g)/Eta*R(veh);
        terminal_original_aggregate_history(step,veh,:)=[original_pv,torque_original];
        terminal_safe_aggregate_history(step,veh,:)=[safe_pv,torque_safe];
        terminal_trust_aggregate_raw_history(step,veh,:)=[trust_pv,torque_trust];
        terminal_applied_history(step,veh,:)=[selected_pv,(Ca(veh)*selected_pv(2)^2+Mass(veh)*f*g)/Eta*R(veh)];
        Pnp=selected_pv(1);
        Vnp=selected_pv(2);
        Tnp=(Ca(veh)*Vnp^2+Mass(veh)*g*f)/Eta*R(veh);
        raw_terminal_target_hist(step,veh,:)=[Pnp,Vnp,Tnp];
        lb=Torquebound(veh,1)*ones(Np,1);
        ub=Torquebound(veh,2)*ones(Np,1);
        u0=ua(:,veh);
        % MPC optimization, validation, and terminal projection
        if is_proposed
            if isempty(projection_R_dp)
                critical_edge=1;
                projection_lambda_by_sender=1;
                projection_R_data_by_sender=0;
                projection_R_phy_by_sender=0;
                projection_R_dp_by_sender=0;
                projection_lambda=1;
                projection_R_data=0;
                projection_R_phy=0;
                projection_R_dp=0;
            else
                [~,critical_edge]=max(projection_R_dp);
                projection_lambda_by_sender=projection_lambda;
                projection_R_data_by_sender=projection_R_data;
                projection_R_phy_by_sender=projection_R_phy;
                projection_R_dp_by_sender=projection_R_dp;
                projection_lambda=projection_lambda(critical_edge);
                projection_R_data=projection_R_data(critical_edge);
                projection_R_phy=projection_R_phy(critical_edge);
                projection_R_dp=projection_R_dp(critical_edge);
            end
            % MPC optimization, validation, and terminal projection
        context=BuildTerminalProjectionContext(Np,Tim_step,X0,Vehicle_Type,[Pnp,Vnp,Tnp],step,veh,neighbors,projection_lambda, ...
            projection_R_data,projection_R_phy,projection_R_dp,t_now,scales(veh,:),u0,projection_lambda_by_sender, ...
            projection_R_data_by_sender,projection_R_phy_by_sender,projection_R_dp_by_sender,neighbor_reference);
            nonlinear_fun=@(u) TerminalCoordinationConstraints(Np,Tim_step,X0,u,Vehicle_Type,Pnp,Vnp,Tnp);
            [u,Cost(step,veh),Exitflg(step,veh),~,solver_diagnostics(step,veh),solver_attempt_diagnostics{step,veh}, ...
                active_fun]=SolveValidatedDMPC(cost_fun,u0,lb,ub,nonlinear_fun,options,step,veh,context);
            [u,solver_diagnostics(step,veh)]=SelectExecutedControl(u,u0,lb,ub,solver_diagnostics(step,veh),active_fun,cost_fun);
            applied_terminal_target_hist(step,veh,:)=solver_diagnostics(step,veh).applied_terminal_target;
            fallback_used(step,veh)=solver_diagnostics(step,veh).fallback_used;
            terminal_projection_used_history(step,veh)=solver_diagnostics(step,veh).terminal_projection_used;
        else
            nonlinear_fun=@(u) TerminalCoordinationConstraints(Np,Tim_step,X0,u,Vehicle_Type,Pnp,Vnp,Tnp);
            [u,Cost(step,veh),Exitflg(step,veh),original_solver_output]=fmincon(cost_fun,u0,[],[],[],[],lb,ub,nonlinear_fun,options);
            original_u=u;
            original_cost=Cost(step,veh);
            original_exitflag=Exitflg(step,veh);
            capture_this_event=isempty(capture_violation_events) || ...
                ismember([step,veh],capture_violation_events,'rows');
            if save_original_failure_snapshots && original_exitflag<=0 && capture_this_event
                snap=struct();
                snap.time=t_now;
                snap.step=step;
                snap.vehicle=veh;
                snap.attack_active=any(sched.active);
                snap.active_edges=scenario.attack_edges(sched.active,:);
                involved=(scenario.attack_edges(:,1)==veh) & sched.active(:);
                snap.involved_attack_edges=scenario.attack_edges(involved,:);
                snap.X0=X0;
                snap.Xdes=Xdes;
                snap.Xa=Xa;
                snap.neighbors=neighbors;
                snap.Xcomm_cell={Xcomm_cell{:}};
                snap.Pnp=Pnp;
                snap.Vnp=Vnp;
                snap.Tnp=Tnp;
                snap.u0=u0;
                snap.lb=lb;
                snap.ub=ub;
                snap.Np=Np;
                snap.Ts=Tim_step;
                snap.Vehicle_Type=Vehicle_Type;
                snap.Q=Q{veh};
                snap.R=Rcost(veh);
                snap.F=F{veh};
                snap.G=G{veh};
                snap.options=options;
                snap.cost_function='TPFOriginalRunningCost';
                snap.constraint_function='TerminalCoordinationConstraints';
                snap.original_u=original_u;
                snap.original_cost=original_cost;
                snap.original_exitflag=original_exitflag;
                snap.original_solver_output=original_solver_output;
                snap.reference_mode=tpf_reference_mode;
                snap.terminal_target_source='selected_pv';
                original_failure_snapshots{end+1,1}=snap;

                %#ok<AGROW>
            end
            if isempty(u) || any(~isfinite(u))
                u=min(max(u0,lb),ub);
                fallback_used(step,veh)=true;
            end
            applied_terminal_target_hist(step,veh,:)=[Pnp,Vnp,Tnp];
        end
        terminal_applied_history(step,veh,:)=applied_terminal_target_hist(step,veh,:);
        % Execute control, update plant, then shift the assumed trajectory
        U(step,veh)=u(1);
        [Postion(step,veh),Velocity(step,veh),Torque(step,veh)]=VehicleDynamics(U(step,veh),Tim_step,Postion(step-1,veh), ...
            Velocity(step-1,veh),Torque(step-1,veh),Mass(veh),R(veh),g,f,Eta,Ca(veh),Tao(veh));
        [Pa_next(:,veh),Va_next(:,veh),ua(:,veh)]=UpdateAssumedTrajectory(u,Postion(step,veh),Velocity(step,veh),Torque(step,veh), ...
            Np,Tim_step,Mass(veh),R(veh),g,f,Eta,Ca(veh),Tao(veh));
    end
    Pa=Pa_next;
    Va=Va_next;
    wall_clock_time_per_control_step(step)=toc(step_timer);
    if verbose
        fprintf('TPF %s step %d/%d, t=%.1f s\n',upper(char(mode)),step,Num_step-1,t_now);
    end
end
% Results (public MAT field names are preserved)
spacing_error=zeros(Num_step,Num_veh);
velocity_error=zeros(Num_step,Num_veh);
spacing_error(:,1)=x0-Postion(:,1)-d;
for veh=2:Num_veh
    spacing_error(:,veh)=Postion(:,veh-1)-Postion(:,veh)-d;
end
for veh=1:Num_veh
    velocity_error(:,veh)=Velocity(:,veh)-v0;
end
sim_end=Num_step;
if is_proposed
    solver_hist=UnpackSolverDiagnostics(solver_diagnostics);
else
    solver_hist=struct('solver_solution_ok',Exitflg>0,'fallback_used',fallback_used);
end
if ~exist(output_dir,'dir')
    mkdir(output_dir);
end
result_path=fullfile(output_dir,[char(run_tag) '.mat']);
topology="TPF";
method=char(upper(mode)+" TPF DMPC");
N=Num_veh;
T_end=Time_sim;
Ts=Tim_step;
Num_control_steps=Num_step-1;
time=(0:Num_step-1)'*Ts;
Position=Postion;
parameter_file=char(parameter_file);
attack_configuration=scenario;
attack_schedule=make_attack_schedule(scenario,time,attack_edge_history,attack_pulse_index_history,attack_data_scale_history, ...
    attack_physics_scale_history);
attack_schedule.effective_type_history=attack_effective_type_history;
if isfield(scenario,'packet_loss_policy')
    attack_schedule.packet_loss_policy=scenario.packet_loss_policy;
end
vehicle_parameters=struct('Mass',Mass,'R',R,'Ca',Ca,'Tao',Tao,'Torquebound',Torquebound,'g',g,'f',f,'Eta',Eta,'seed',seed);
source_chain={"SimulateTPF.m","TPFDPFZTRunningCost.m","TPFOriginalRunningCost.m","VehicleDynamics.m", ...
    "TerminalCoordinationConstraints.m","SafeTrajectory.m","TrustAdmission.m","BuildAttackSchedule.m","SolveValidatedDMPC.m", ...
    "BuildTerminalProjectionContext.m"};
R_obs_history=R_obs_hist;
R_shift_history=R_shift_hist;
R_phy_history=R_phy_hist;
R_dp_history=R_dp_hist;
R_term_history=R_term_hist;
T_hist_history=T_hist_hist;
save(result_path,'Postion','Position','Velocity','Torque','U','Cost','Exitflg','fallback_used','N','T_end','time', ...
    'attack_schedule','x0','v0','a0','d','Tim_step','Ts','Time_sim','Num_step','Num_control_steps','Num_veh','Np','Pa','Va','ua', ...
    'spacing_error','velocity_error','sim_end','lambda_history','lambda_raw_history','lambda_applied_history', ...
    'lambda_run_history','lambda_term_history','risk_history','R_data_hist','R_phy_hist','R_dp_hist','R_term_hist','T_dp_hist', ...
    'T_inst_history','T_inst_term_history','T_hist_hist','T_term_history','T_ij_hist','eps_obs_hist','eps_v_hist','eps_dyn_hist', ...
    'eps_acc_hist','risk_info_hist','terminal_lambda_history','terminal_lambda_applied_history','terminal_ref_error', ...
    'terminal_original_aggregate_history','terminal_safe_aggregate_history','terminal_trust_aggregate_raw_history', ...
    'terminal_applied_history','terminal_projection_used_history','R_obs_hist','R_shift_hist','R_kin_hist','R_acc_hist', ...
    'R_jerk_hist','R_obs_history','R_shift_history','R_phy_history','R_dp_history','R_term_history','T_hist_history', ...
    'sender_actual_hist','sender_prediction_head_hist','received_message_head_hist','used_message_head_history', ...
    'physics_envelope_hist','message_prediction_error_hist','used_message_prediction_error_hist','assumed_trajectory_error_hist', ...
    'wall_clock_time_per_control_step','raw_terminal_target_hist','applied_terminal_target_hist','attack_edge_history', ...
    'attack_pulse_index_history','attack_data_scale_history','attack_physics_scale_history','attack_effective_type_history', ...
    'packet_received_history','held_packet_used_history','packet_age_history','attack_configuration','topology','method', ...
    'topology_edges','vehicle_parameters','parameter_file','source_chain','solver_hist','solver_diagnostics', ...
    'solver_attempt_diagnostics','original_failure_snapshots','settings','attack_cfg','scenario','use_terminal_trust_fusion', ...
    'enable_terminal_specific_admission','terminal_admission_mode','tpf_reference_mode','Qs','Qs_v','lambda_min');
if log_fresh_prediction_horizon
    save(result_path,'fresh_prediction_history','held_prediction_history','-append');
end
ctrl_idx=2:Num_step;
summary=struct('topology',topology,'mode',mode,'scenario',scenario.attack_type,'result_path',string(result_path),'Num_veh', ...
    Num_veh,'Ts',Ts,'Time_sim',Time_sim,'Num_control_steps',Num_step-1,'solver_failure_count', ...
    sum(~solver_hist.solver_solution_ok(ctrl_idx,:),'all'),'fallback_count',sum(fallback_used(ctrl_idx,:),'all'), ...
    'mean_solve_time',NaN,'max_solve_time',NaN);
if is_proposed && isfield(solver_hist,'solve_time')
    summary.mean_solve_time=mean(solver_hist.solve_time(ctrl_idx,:),'all','omitnan');
    summary.max_solve_time=max(solver_hist.solve_time(ctrl_idx,:),[],'all');
end
fprintf('TPF %s completed: %s; solver failures = %d; fallbacks = %d\n',upper(char(mode)),result_path,summary.solver_failure_count, ...
    summary.fallback_count);
end

function scenario=normalize_scenario(scenario)
if ~isfield(scenario,'attack_type')
    scenario.attack_type="none";
end
if ~isfield(scenario,'attack_edges')
    scenario.attack_edges=zeros(0,2);
end
if ~isfield(scenario,'attack_starts')
    scenario.attack_starts=zeros(0,1);
end
if ~isfield(scenario,'attack_ends')
    scenario.attack_ends=zeros(0,1);
end
if ~isfield(scenario,'attack_type_by_edge') || isempty(scenario.attack_type_by_edge)
    scenario.attack_type_by_edge=repmat(string(scenario.attack_type),size(scenario.attack_edges,1),1);
end
scenario.attack_type=string(scenario.attack_type);
scenario.attack_edges=double(scenario.attack_edges);
scenario.attack_starts=double(scenario.attack_starts(:));
scenario.attack_ends=double(scenario.attack_ends(:));
scenario.attack_type_by_edge=string(scenario.attack_type_by_edge(:));
if ~isfield(scenario,'attack_pulses')
    scenario.attack_pulses=struct([]);
end
if ~isfield(scenario,'half_open_attack_intervals')
    scenario.half_open_attack_intervals=true;
end
end

function schedule=make_attack_schedule(scenario,time,active,pulseIndex,dataScale,physicsScale)
schedule=struct('edges',scenario.attack_edges,'attack_type',scenario.attack_type_by_edge,'start_time',scenario.attack_starts(:), ...
    'end_time',scenario.attack_ends(:),'time',time,'active',active,'pulse_index',pulseIndex,'data_scale',dataScale, ...
    'physics_scale',physicsScale,'pulses',scenario.attack_pulses);
end
