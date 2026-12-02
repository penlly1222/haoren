function context = BuildTerminalProjectionContext(Np,Ts,X0,Vehicle_Type,target,step,receiver,senders,lambda,R_data,R_phy,R_dp,time_now, ...
    scales,previous_u,lambda_by_sender,R_data_by_sender,R_phy_by_sender,R_dp_by_sender,neighbor_reference)
if nargin < 16 || isempty(lambda_by_sender)
    lambda_by_sender = lambda;
end
if nargin < 17 || isempty(R_data_by_sender)
    R_data_by_sender = R_data;
end
if nargin < 18 || isempty(R_phy_by_sender)
    R_phy_by_sender = R_phy;
end
if nargin < 19 || isempty(R_dp_by_sender)
    R_dp_by_sender = R_dp;
end
if nargin < 20 || isempty(neighbor_reference)
    neighbor_reference = target;
end
context = struct('enabled',true,'raw_target',reshape(target,1,[]), ...
    'rollout_terminal',@(u) RolloutTerminalState(u,Ts,X0,Vehicle_Type), ...
    'constraint_factory',@(target_in) BuildTerminalConstraint(target_in,Np,Ts,X0,Vehicle_Type), ...
    'receiver',receiver,'sender',senders,'time',time_now, ...
    'lambda',lambda,'R_data',R_data,'R_phy',R_phy,'R_dp',R_dp, ...
    'lambda_by_sender',lambda_by_sender,'R_data_by_sender',R_data_by_sender, ...
    'R_phy_by_sender',R_phy_by_sender,'R_dp_by_sender',R_dp_by_sender, ...
    'scales',reshape(scales,1,[]),'previous_valid_sequence',previous_u, ...
    'neighbor_reference',reshape(neighbor_reference,1,[]));
end

function target = RolloutTerminalState(u,Ts,X0,Vehicle_Type)
Mass=Vehicle_Type(1);
Radius=Vehicle_Type(2);
g=Vehicle_Type(3);
f=Vehicle_Type(4);
Eta=Vehicle_Type(5);
Ca=Vehicle_Type(6);
Tao=Vehicle_Type(7);
[p,v,t] = VehicleDynamics(u(1),Ts,X0(1),X0(2),X0(3),Mass,Radius,g,f,Eta,Ca,Tao);
for k=2:numel(u)
    [p,v,t] = VehicleDynamics(u(k),Ts,p,v,t,Mass,Radius,g,f,Eta,Ca,Tao);
end
target = [p,v,t];
end

function fun = BuildTerminalConstraint(target,Np,Ts,X0,Vehicle_Type)
target = reshape(target,1,[]);
fun = @(u) TerminalCoordinationConstraints(Np,Ts,X0,u,Vehicle_Type,target(1),target(2),target(3));
end
