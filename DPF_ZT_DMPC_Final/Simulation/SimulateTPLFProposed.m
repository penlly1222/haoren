function [summary,result_path] = SimulateTPLFProposed(scenario,output_dir,run_tag,verbose,use_terminal_trust_fusion, ...
    parameter_file_override,Qs_v_override,diagnostic_override,clgaOptions)

% TPLF Proposed simulation with leader tracking and edge-wise trust admission.
% Optional 9th argument clgaOptions activates CLGA V2.5; empty retains legacy path.
% Initialization
if nargin < 1 || isempty(scenario)
    scenario=struct('attack_type',"none");
end
if nargin < 2 || isempty(output_dir)
    output_dir=pwd;
end
if nargin < 3 || isempty(run_tag)
    run_tag="tplf20";
end
if nargin < 4
    verbose=false;
end
if nargin < 5 || isempty(use_terminal_trust_fusion)
    use_terminal_trust_fusion=true;
end
if nargin < 6
    parameter_file_override='';
end
if nargin < 7
    Qs_v_override=[];
end
if nargin < 8 || isempty(diagnostic_override)
    diagnostic_override=struct();
end
if nargin < 9
    clgaOptions=[];
end
clga_enabled = isstruct(clgaOptions) && ~isempty(fieldnames(clgaOptions)) && ...
    (~isfield(clgaOptions,'enabled') || logical(clgaOptions.enabled));
if clga_enabled
    [summary,result_path] = SimulateCLGAPlatoonCore("TPLF",scenario,output_dir,run_tag, ...
        verbose,parameter_file_override,Qs_v_override,diagnostic_override,clgaOptions);
    return
end
enable_terminal_specific_admission=false;
terminal_admission_mode="";
allow_non20=false;
if isstruct(diagnostic_override) && isfield(diagnostic_override,'allow_non20') && ~isempty(diagnostic_override.allow_non20)
    allow_non20=logical(diagnostic_override.allow_non20);
end
if isstruct(diagnostic_override) && isfield(diagnostic_override,'enable_terminal_specific_admission') && ...
        ~isempty(diagnostic_override.enable_terminal_specific_admission)
    enable_terminal_specific_admission=logical(diagnostic_override.enable_terminal_specific_admission);
    if isfield(diagnostic_override,'terminal_admission_mode') && ~isempty(diagnostic_override.terminal_admission_mode)
        terminal_admission_mode=lower(string(diagnostic_override.terminal_admission_mode));
    elseif enable_terminal_specific_admission
        terminal_admission_mode="hard_fullrisk";
    end
elseif islogical(diagnostic_override) || (isnumeric(diagnostic_override) && isscalar(diagnostic_override))
    enable_terminal_specific_admission=logical(diagnostic_override);
    if enable_terminal_specific_admission
        terminal_admission_mode="hard_fullrisk";
    end
end
exp_dir=fileparts(mfilename('fullpath'));
project_root=fileparts(exp_dir);
SetupPaths();
parameter_file=char(parameter_file_override);
if isempty(parameter_file)
    parameter_file=fullfile(project_root,'Parameters','PlatoonParameter_15veh_T18.mat');
end
assert(isfile(parameter_file), 'Missing prescribed vehicle parameter MAT: %s', parameter_file);
load(parameter_file);
assert((Num_veh==15 || allow_non20) && abs(Tim_step-0.1)<1e-12 && abs(Time_sim-18)<1e-12, ...
    'TPLF runner requires N=15, Ts=0.1 s and T=18 s unless an explicit dimension override is supplied.');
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
if ~isfield(scenario,'attack_type_by_edge')
    scenario.attack_type_by_edge=[];
end
scenario.attack_type=string(scenario.attack_type);
Np=20;
Postion=zeros(Num_step,Num_veh);
Velocity=zeros(Num_step,Num_veh);
Torque=zeros(Num_step,Num_veh);
U=zeros(Num_step,Num_veh);
Cost=NaN(Num_step,Num_veh);
Exitflg=NaN(Num_step,Num_veh);
fallback_used=false(Num_step,Num_veh);
d=20;
[x0_ref,v0_ref,a0,x0,v0]=LeaderReference(Num_step,Np,Tim_step);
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
trust_params=TrustParameters();
Qs=trust_params.Qs;
if strlength(string(terminal_admission_mode))==0
    terminal_admission_mode=lower(string(trust_params.terminal_admission_mode));
end
if ~isscalar(terminal_admission_mode) || ~any(terminal_admission_mode==["shared","hard_fullrisk","direct_evidence"])
    error('TPLFRunner:InvalidTerminalAdmissionMode', ...
        'terminal_admission_mode must be shared, hard_fullrisk, or direct_evidence.');
end
if isempty(Qs_v_override)
    Qs_v=trust_params.Qs_v;
else
    Qs_v=double(Qs_v_override);
end
if ~isscalar(Qs_v) || ~isfinite(Qs_v) || Qs_v < 0
    error('TPLFRunner:InvalidQsV','Qs_v must be a finite nonnegative scalar.');
end
lambda_min=trust_params.lambda_min;
safe_accel_min=trust_params.safe_accel_min;
safe_accel_max=trust_params.safe_accel_max;
sender_parameters=cell(Num_veh,1);
if Num_veh>=15
    for sender=1:Num_veh
        sender_parameters{sender}=BindVehicleTrustParameters(trust_params, ...
            Mass(sender),R(sender),Eta,Tao(sender),Torquebound(sender,:),AccMin,AccMax);
    end
end
attack_cfg=struct('position_bias',5.0,'velocity_bias',3.0, ...
    'physics_tail_length',3,'physics_acc_excess',0.5,'data_weight',1.0,'physics_weight',1.0);
lambda_history=NaN(Num_step,Num_veh,Num_veh);
lambda_raw_history=lambda_history;
lambda_applied_history=lambda_history;
lambda_run_history=lambda_history;
lambda_term_history=lambda_history;
T_inst_history=lambda_history;
T_inst_term_history=lambda_history;
T_term_history=lambda_history;
risk_history=lambda_history;
R_data_hist=lambda_history;
R_phy_hist=lambda_history;
R_dp_hist=lambda_history;
T_dp_hist=lambda_history;
T_hist_hist=lambda_history;
T_ij_hist=lambda_history;
eps_obs_hist=lambda_history;
eps_v_hist=lambda_history;
eps_dyn_hist=lambda_history;
eps_acc_hist=lambda_history;
terminal_lambda_history=lambda_history;
terminal_lambda_applied_history=lambda_history;
terminal_ref_error=lambda_history;
terminal_original_aggregate_history=NaN(Num_step,Num_veh,3);
terminal_safe_aggregate_history=NaN(Num_step,Num_veh,3);
terminal_trust_aggregate_raw_history=NaN(Num_step,Num_veh,3);
terminal_applied_history=NaN(Num_step,Num_veh,3);

% Edge-level terminal endpoints use explicit (step,receiver,sender,state)
% indexing.  The state dimension is the existing [position,velocity]
% endpoint; non-edges remain NaN and topology_edges identifies valid pairs.
terminal_comm_edge_hist=NaN(Num_step,Num_veh,Num_veh,2);
terminal_safe_edge_hist=NaN(Num_step,Num_veh,Num_veh,2);
terminal_admitted_edge_hist=NaN(Num_step,Num_veh,Num_veh,2);
terminal_projection_used_history=false(Num_step,Num_veh);
R_obs_hist=lambda_history;
R_shift_hist=lambda_history;
R_kin_hist=lambda_history;
R_term_hist=lambda_history;
R_acc_hist=lambda_history;
R_jerk_hist=lambda_history;
sender_actual_hist=NaN(Num_step,Num_veh,Num_veh,2);
sender_prediction_head_hist=sender_actual_hist;
received_message_head_hist=sender_actual_hist;
physics_envelope_hist=NaN(Num_step,Num_veh,Num_veh,3);
message_prediction_error_hist=NaN(Num_step,Num_veh,Num_veh);
assumed_trajectory_error_hist=message_prediction_error_hist;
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
[~,~,~,~,~,risk_info_template]=TrajectoryRisk([0 0;0 0],[],0,0,Tim_step,trust_params);
risk_info_hist=repmat(risk_info_template,Num_step,Num_veh,Num_veh);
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
        [Pa(k+1,veh),Va(k+1,veh),Ta]=VehicleDynamics(ua(k,veh),Tim_step,Pa(k,veh),Va(k,veh),Ta, ...
            Mass(veh),R(veh),g,f,Eta,Ca(veh),Tao(veh));
    end
end
settings=DMPCSolverSettings();
options=settings.primary_options;
scales=zeros(Num_veh,3);
for veh=1:Num_veh
    scales(veh,:)=[settings.terminal_projection_position_scale_factor*d, ...
        settings.terminal_projection_velocity_scale, ...
        settings.terminal_projection_torque_capacity_factor*max(abs(Torquebound(veh,:)))];
end
solver_diagnostics=repmat(BuildSolverDiagnostic(),Num_step,Num_veh);
solver_attempt_diagnostics=cell(Num_step,Num_veh);
raw_terminal_target_hist=NaN(Num_step,Num_veh,3);
applied_terminal_target_hist=NaN(Num_step,Num_veh,3);
wall_clock_time_per_control_step=NaN(Num_step,1);
topology_edges=zeros(0,2);
for receiver=2:Num_veh
    topology_edges=[topology_edges; receiver,receiver-1];

    %#ok<AGROW>
    if receiver>=3
        topology_edges=[topology_edges; receiver,receiver-2];
    end %#ok<AGROW>
end

% Communication, optimization, and receding-horizon execution
% Receding-horizon simulation
for step=2:Num_step
    step_timer=tic;
    t_now=(step-1)*Tim_step;
    sched=BuildAttackSchedule(t_now,scenario);
    attack_edge_history(step,:)=sched.active(:)';
    attack_pulse_index_history(step,:)=sched.pulse_index(:)';
    attack_data_scale_history(step,:)=sched.data_scale(:)';
    attack_physics_scale_history(step,:)=sched.physics_scale(:)';
    attack_effective_type_history(step,:)=sched.effective_type(:)';
    for veh=1:Num_veh
        Vehicle_Type=[Mass(veh),R(veh),g,f,Eta,Ca(veh),Tao(veh)];
        X0=[Postion(step-1,veh),Velocity(step-1,veh),Torque(step-1,veh)];
        % Communication and trajectory verification
        Xa=[Pa(:,veh),Va(:,veh)];
        Xdes=[x0_ref(step-1:step+Np-1)-veh*d,v0_ref(step-1:step+Np-1)];
        neighbors=zeros(0,1);
        Xcomm_cell=cell(1,0);
        Xsafe_cell=cell(1,0);
        lambda_vec=zeros(1,0);
        offset_vec=zeros(1,0);
        edge_eval_cell=cell(1,0);
        projection_lambda=zeros(1,0);
        projection_R_data=zeros(1,0);
        projection_R_phy=zeros(1,0);
        projection_R_dp=zeros(1,0);
        if veh>=2
            neighbors=veh-1;
            if veh>=3
                neighbors=[neighbors,veh-2];
            end
            for mm=1:numel(neighbors)
                sender=neighbors(mm);
                offset=(veh-sender)*d;
                Xmsg_nom=[Pa(:,sender),Va(:,sender)];
                Xcomm=[Xmsg_nom(:,1)-offset,Xmsg_nom(:,2)];
                if Num_veh>=15
                    sender_trust_params=sender_parameters{sender};
                else
                    sender_trust_params=trust_params;
                end
                edge_idx=find(scenario.attack_edges(:,1)==veh & scenario.attack_edges(:,2)==sender,1);
                isPacketLoss=~isempty(edge_idx) && sched.active(edge_idx) && ...
                    string(sched.effective_type(edge_idx))=="packet_loss";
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
                    if ~isempty(edge_idx) && sched.active(edge_idx)
                        pulse_attack_cfg=attack_cfg;
                        pulse_attack_cfg.data_weight=sched.data_scale(edge_idx);
                        pulse_attack_cfg.physics_weight=sched.physics_scale(edge_idx);
                        [Xmsg_eval,Xcomm]=ApplyAttack(Xmsg_eval,Xcomm, ...
                            sched.effective_type(edge_idx),Tim_step,sender_trust_params,pulse_attack_cfg);
                    end
                    Xused_abs=Xmsg_eval;
                    Xhold_state{veh,sender}=Xmsg_eval;
                    packet_age_state(veh,sender)=0;
                    packet_received_history(step,veh,sender)=1;
                    packet_age_history(step,veh,sender)=0;
                end
                pos_real=Postion(step-1,sender);
                vel_real=Velocity(step-1,sender);
                Xsafe=SafeTrajectory(pos_real,vel_real,Tim_step,Np);

                % Formal N=15 and N=20 paths use the same cross-packet
                % alignment.  The older N=7 identity path retained its
                % historical unaligned packet convention and is unchanged.
                if isPacketLoss
                    Xmsg_prev_aligned=[];
                elseif Num_veh>=15
                    Xmsg_prev_aligned=AlignPreviousPacket(Xmsg_prev_state{veh,sender},pos_real,vel_real,Tim_step);
                else
                    Xmsg_prev_aligned=Xmsg_prev_state{veh,sender};
                end
                % Historical trust and distinct running/terminal admission
                edge=TrustAdmission(Xmsg_eval,Xmsg_prev_aligned,Xcomm,Xsafe,pos_real,vel_real,Tim_step,offset,sender_trust_params,T_hist_state(veh,sender), ...
                    enable_terminal_specific_admission,terminal_admission_mode);
                if ~isPacketLoss
                    Xmsg_prev_state{veh,sender}=Xmsg_eval;
                end
                T_hist_state(veh,sender)=edge.T_hist;
                Xcomm_cell{mm}=Xcomm;
                Xsafe_cell{mm}=Xsafe;
                edge_eval_cell{mm}=edge;
                lambda_vec(mm)=edge.lambda_run;
                offset_vec(mm)=offset;
                projection_lambda(mm)=edge.lambda_term;
                projection_R_data(mm)=edge.R_data;
                projection_R_phy(mm)=edge.R_phy;
                projection_R_dp(mm)=edge.R_dp;
                lambda_history(step,veh,sender)=edge.lambda_run;
                lambda_raw_history(step,veh,sender)=edge.lambda_run;
                lambda_applied_history(step,veh,sender)=edge.lambda_run;
                lambda_run_history(step,veh,sender)=edge.lambda_run;
                lambda_term_history(step,veh,sender)=edge.lambda_term;
                terminal_lambda_history(step,veh,sender)=edge.lambda_term;
                terminal_lambda_applied_history(step,veh,sender)=edge.lambda_term;
                T_inst_history(step,veh,sender)=edge.T_inst;
                T_inst_term_history(step,veh,sender)=edge.T_inst_term;
                T_term_history(step,veh,sender)=edge.T_term;
                R_term_hist(step,veh,sender)=edge.R_term;
                risk_history(step,veh,sender)=edge.R_dp;
                R_data_hist(step,veh,sender)=edge.R_data;
                R_phy_hist(step,veh,sender)=edge.R_phy;
                R_dp_hist(step,veh,sender)=edge.R_dp;
                T_dp_hist(step,veh,sender)=edge.T_dp;
                T_hist_hist(step,veh,sender)=edge.T_hist;
                T_ij_hist(step,veh,sender)=edge.T_ij;
                eps_obs_hist(step,veh,sender)=edge.eps_obs;
                eps_v_hist(step,veh,sender)=edge.eps_v;
                eps_dyn_hist(step,veh,sender)=edge.eps_dyn;
                eps_acc_hist(step,veh,sender)=edge.eps_acc;
                risk_info_hist(step,veh,sender)=edge.risk_info;
                terminal_ref_error(step,veh,sender)=edge.terminal_ref_error;
                info=edge.risk_info;
                R_obs_hist(step,veh,sender)=info.R_obs;
                R_shift_hist(step,veh,sender)=info.R_shift;
                R_kin_hist(step,veh,sender)=info.R_kin;
                R_acc_hist(step,veh,sender)=info.R_acc;
                R_jerk_hist(step,veh,sender)=info.R_jerk;
                sender_actual_hist(step,veh,sender,:)=[pos_real,vel_real];
                sender_prediction_head_hist(step,veh,sender,:)=Xmsg_nom(1,1:2);
                received_message_head_hist(step,veh,sender,:)=Xmsg_eval(1,1:2);
                used_message_head_history(step,veh,sender,:)=Xused_abs(1,1:2);
                physics_envelope_hist(step,veh,sender,:)=[sender_trust_params.a_min,sender_trust_params.a_max,sender_trust_params.jerk_max];
                if ~isPacketLoss
                    message_prediction_error_hist(step,veh,sender)=norm(Xmsg_eval(1,1:2)-[pos_real,vel_real]);
                end
                used_message_prediction_error_hist(step,veh,sender)=norm(Xused_abs(1,1:2)-[pos_real,vel_real]);
                assumed_trajectory_error_hist(step,veh,sender)=max(abs(Xmsg_nom-Xsafe),[],'all');
                terminal_comm_edge_hist(step,veh,sender,:)=Xcomm(end,1:2);
                terminal_safe_edge_hist(step,veh,sender,:)=edge.Xsafe_target(end,1:2);

                % Record the exact admitted endpoint used below in terminal
                % aggregation; do not reconstruct it in the logging path.
                terminal_admitted_edge_hist(step,veh,sender,:)=edge.Xterm_adm(end,1:2);
            end
        end
        if veh==1
            Xcomm=zeros(Np+1,2);
            original_pv=Xdes(end,:);
            safe_pv=original_pv;
            trust_pv=original_pv;
            selected_pv=original_pv;
            neighbor_reference=[original_pv, (Ca(veh)*original_pv(2)^2+Mass(veh)*g*f)/Eta*R(veh)];
            cost_fun=@(u) SingleNeighborRunningCost(Np,Tim_step,X0,u,Vehicle_Type,Q{veh},Xdes,Rcost(veh),F{veh},Xa,G{veh},Xcomm);
        else
            denom=numel(neighbors)+1;
            original_pv=Xdes(end,:);
            safe_pv=original_pv;
            trust_pv=original_pv;
            for mm=1:numel(neighbors)
                original_pv=original_pv+Xcomm_cell{mm}(end,:);
                trust_pv=trust_pv+edge_eval_cell{mm}.Xterm_adm(end,:);
                attacked=any(sched.active & scenario.attack_edges(:,1)==veh & scenario.attack_edges(:,2)==neighbors(mm));

                % The old N=7 TPLF chain recorded the safe aggregate for its
                % configured representative edge even while the attack was
                % inactive. Retain that record-only convention for identity
                % comparison; formal N=15/N=20 use active-window logic.
                if Num_veh==7 && ~isempty(scenario.attack_edges)
                    attacked = attacked || (veh==scenario.attack_edges(1,1) && neighbors(mm)==scenario.attack_edges(1,2));
                end
                if attacked
                    safe_pv=safe_pv+edge_eval_cell{mm}.Xsafe_target(end,:);
                else
                    safe_pv=safe_pv+Xcomm_cell{mm}(end,:);
                end
            end
            original_pv=original_pv/denom;
            safe_pv=safe_pv/denom;
            trust_pv=trust_pv/denom;
            if use_terminal_trust_fusion
                selected_pv=trust_pv;
            else
                selected_pv=original_pv;
            end
            neighbor_reference=[original_pv,(Ca(veh)*original_pv(2)^2+Mass(veh)*g*f)/Eta*R(veh)];
            mpc=struct('Np',Np,'Ts',Tim_step,'X0',X0,'vehicle',Vehicle_Type, ...
                'Q',Q{veh},'Xdes',Xdes,'R',Rcost(veh),'F',F{veh},'Xa',Xa,'G',G{veh});
            neighbor=struct('received',{Xcomm_cell},'safe',{Xsafe_cell}, ...
                'lambda_run',lambda_vec,'offset',offset_vec,'Qs',Qs,'Qs_v',Qs_v);
            cost_fun=@(u) TPLFDPFZTRunningCost(u,mpc,neighbor);
        end
        torque_original=(Ca(veh)*original_pv(2)^2+Mass(veh)*f*g)/Eta*R(veh);
        torque_safe=(Ca(veh)*safe_pv(2)^2+Mass(veh)*f*g)/Eta*R(veh);
        torque_trust=(Ca(veh)*trust_pv(2)^2+Mass(veh)*f*g)/Eta*R(veh);
        torque_selected=(Ca(veh)*selected_pv(2)^2+Mass(veh)*f*g)/Eta*R(veh);
        terminal_original_aggregate_history(step,veh,:)=[original_pv,torque_original];
        terminal_safe_aggregate_history(step,veh,:)=[safe_pv,torque_safe];
        terminal_trust_aggregate_raw_history(step,veh,:)=[trust_pv,torque_trust];
        terminal_applied_history(step,veh,:)=[selected_pv,torque_selected];
        Pnp=selected_pv(1);
        Vnp=selected_pv(2);
        Tnp=(Ca(veh)*Vnp^2+Mass(veh)*g*f)/Eta*R(veh);
        raw_terminal_target_hist(step,veh,:)=[Pnp,Vnp,Tnp];
        lb=Torquebound(veh,1)*ones(Np,1);
        ub=Torquebound(veh,2)*ones(Np,1);
        u0=ua(:,veh);
        if veh==1
            projection_lambda=1;
            projection_R_data=0;
            projection_R_phy=0;
            projection_R_dp=0;
            projection_lambda_by_sender=1;
            projection_R_data_by_sender=0;
            projection_R_phy_by_sender=0;
            projection_R_dp_by_sender=0;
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
        context=BuildTerminalProjectionContext(Np,Tim_step,X0,Vehicle_Type,[Pnp,Vnp,Tnp],step,veh, ...
            neighbors,projection_lambda,projection_R_data,projection_R_phy,projection_R_dp,t_now,scales(veh,:),u0, ...
            projection_lambda_by_sender,projection_R_data_by_sender,projection_R_phy_by_sender,projection_R_dp_by_sender,neighbor_reference);
        nonlinear_fun=@(u) TerminalCoordinationConstraints(Np,Tim_step,X0,u,Vehicle_Type,Pnp,Vnp,Tnp);
        [u,Cost(step,veh),Exitflg(step,veh),~,solver_diagnostics(step,veh),solver_attempt_diagnostics{step,veh},active_fun]= ...
            SolveValidatedDMPC(cost_fun,u0,lb,ub,nonlinear_fun,options,step,veh,context);
        [u,solver_diagnostics(step,veh)]=SelectExecutedControl(u,u0,lb,ub,solver_diagnostics(step,veh),active_fun,cost_fun);
        applied_terminal_target_hist(step,veh,:)=solver_diagnostics(step,veh).applied_terminal_target;
        fallback_used(step,veh)=solver_diagnostics(step,veh).fallback_used;
        terminal_applied_history(step,veh,:)=solver_diagnostics(step,veh).applied_terminal_target;
        terminal_projection_used_history(step,veh)=solver_diagnostics(step,veh).terminal_projection_used;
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
        fprintf('TPLF20 step %d/%d, t=%.1f s\n',step,Num_step-1,t_now);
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
solver_hist=UnpackSolverDiagnostics(solver_diagnostics);
if ~exist(output_dir,'dir')
    mkdir(output_dir);
end
result_path=fullfile(output_dir,[char(run_tag) '.mat']);
topology="TPLF";
method="Proposed DPF-ZT-DMPC";
Ts=Tim_step;
Num_control_steps=Num_step-1;
attack_configuration=scenario;
R_obs_history=R_obs_hist;
R_shift_history=R_shift_hist;
R_phy_history=R_phy_hist;
R_dp_history=R_dp_hist;
R_term_history=R_term_hist;
T_hist_history=T_hist_hist;

% Explicit public aliases required by the distributed-five-edge experiment.
N=Num_veh;
T_end=Time_sim;
time=(0:Num_step-1)'*Ts;
Position=Postion;
attack_schedule=struct('edges',scenario.attack_edges,'attack_type',scenario.attack_type_by_edge, ...
    'start_time',scenario.attack_starts(:),'end_time',scenario.attack_ends(:), ...
    'time',time,'active',attack_edge_history, ...
    'pulse_index',attack_pulse_index_history, ...
    'data_scale',attack_data_scale_history, ...
    'physics_scale',attack_physics_scale_history, ...
    'effective_type_history',attack_effective_type_history);
if isfield(scenario,'packet_loss_policy')
    attack_schedule.packet_loss_policy=scenario.packet_loss_policy;
end
if isfield(scenario,'attack_pulses')
    attack_schedule.pulses=scenario.attack_pulses;
end
vehicle_parameters=struct('Mass',Mass,'R',R,'Ca',Ca,'Tao',Tao,'Torquebound',Torquebound,'g',g,'f',f,'Eta',Eta,'seed',seed);
source_chain={"TrajectoryRisk.m","ApplyAttack.m", ...
    "TrustParameters.m","TrustAdmission.m", ...
    "TPLFDPFZTRunningCost.m","SolveValidatedDMPC.m", ...
    "SelectExecutedControl.m","BuildTerminalProjectionContext.m", ...
    "BuildAttackSchedule.m","SafeTrajectory.m", ...
    "UpdateAssumedTrajectory.m","AlignPreviousPacket.m","BindVehicleTrustParameters.m", ...
    "PlatoonParameter_15veh_T18.mat"};
save(result_path,'Postion','Position','Velocity','Torque','U','Cost','Exitflg','fallback_used', ...
    'N','T_end','time','attack_schedule','x0','v0','a0','d','Tim_step','Ts','Time_sim','Num_step','Num_control_steps','Num_veh','Np', ...
    'spacing_error','velocity_error','sim_end','lambda_history','lambda_raw_history','lambda_applied_history','lambda_run_history','lambda_term_history','risk_history','R_data_hist','R_phy_hist','R_dp_hist','R_term_hist','T_dp_hist','T_inst_history','T_inst_term_history','T_hist_hist','T_term_history','T_ij_hist', ...
    'eps_obs_hist','eps_v_hist','eps_dyn_hist','eps_acc_hist','risk_info_hist','terminal_lambda_history','terminal_lambda_applied_history','terminal_ref_error', ...
    'terminal_original_aggregate_history','terminal_safe_aggregate_history','terminal_trust_aggregate_raw_history','terminal_applied_history','terminal_projection_used_history', ...
    'terminal_comm_edge_hist','terminal_safe_edge_hist','terminal_admitted_edge_hist', ...
    'R_obs_hist','R_shift_hist','R_kin_hist','R_acc_hist','R_jerk_hist', ...
    'R_obs_history','R_shift_history','R_phy_history','R_dp_history','R_term_history','T_hist_history', ...
    'sender_actual_hist','sender_prediction_head_hist','received_message_head_hist','used_message_head_history','physics_envelope_hist', ...
    'message_prediction_error_hist','used_message_prediction_error_hist','assumed_trajectory_error_hist', ...
    'wall_clock_time_per_control_step', ...
    'raw_terminal_target_hist','applied_terminal_target_hist','attack_edge_history', ...
    'attack_pulse_index_history','attack_data_scale_history','attack_physics_scale_history', ...
    'attack_effective_type_history','packet_received_history','held_packet_used_history','packet_age_history', ...
    'attack_configuration','topology','method','topology_edges','trust_params','lambda_min','Qs','Qs_v','enable_terminal_specific_admission','terminal_admission_mode', ...
    'safe_accel_min','safe_accel_max','attack_cfg','scenario','use_terminal_trust_fusion','solver_diagnostics','solver_attempt_diagnostics','solver_hist','settings','vehicle_parameters','seed','source_chain','parameter_file');
ctrl_idx=2:Num_step;
summary=struct('topology',topology,'scenario',scenario.attack_type,'result_path',string(result_path),'Num_veh',Num_veh,'Ts',Ts,'Time_sim',Time_sim,'Num_control_steps',Num_control_steps, ...
    'solver_failure_count',sum(~solver_hist.solver_solution_ok(ctrl_idx,:),'all'),'fallback_count',sum(fallback_used(ctrl_idx,:), ...
        'all'),'mean_solve_time',mean(solver_hist.solve_time(ctrl_idx,:),'all', ...
        'omitnan'),'max_solve_time',max(solver_hist.solve_time(ctrl_idx,:),[],'all'));
end
