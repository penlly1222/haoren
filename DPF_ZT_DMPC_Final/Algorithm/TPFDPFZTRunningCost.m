function Cost = TPFDPFZTRunningCost(u,mpc,neighbor)

% Local MPC data and edge-wise running admission.
Np = mpc.Np;
Tim_step = mpc.Ts;
X0 = mpc.X0;
Vehicle_Type = mpc.vehicle;
Q = mpc.Q;
Xdes = mpc.Xdes;
R = mpc.R;
F = mpc.F;
Xa = mpc.Xa;
G = mpc.G;
Xcomm_cell = neighbor.received;
Xsafe_cell = neighbor.safe;
lambda_vec = neighbor.lambda_run;
offset_vec = neighbor.offset;
Qs = neighbor.Qs;
Qs_v = neighbor.Qs_v;
Pp = zeros(Np,1);
Vp = zeros(Np,1);
Tp = zeros(Np,1);
Mass = Vehicle_Type(1);
Radius = Vehicle_Type(2);
g = Vehicle_Type(3);
f = Vehicle_Type(4);
Eta = Vehicle_Type(5);
Ca = Vehicle_Type(6);
Tao = Vehicle_Type(7);
[Pp(1),Vp(1),Tp(1)] = VehicleDynamics(u(1),Tim_step,X0(1),X0(2),X0(3),Mass,Radius,g,f,Eta,Ca,Tao);
for kk = 1:Np-1
    [Pp(kk+1),Vp(kk+1),Tp(kk+1)] = VehicleDynamics(u(kk+1),Tim_step,Pp(kk),Vp(kk),Tp(kk),Mass,Radius,g,f,Eta,Ca,Tao);
end
Xp = [Pp,Vp];
Udes = Radius/Eta*(Ca*Vp.^2 + Mass*g*f);
U0 = Radius/Eta*(Ca*X0(2).^2 + Mass*g*f);
Cost = local_stage_cost(X0(1:2),u(1),U0,Xdes(1,:),Xa(1,:),Q,R,F);
Cost = Cost + local_neighbor_cost(X0(1:2),Xcomm_cell,lambda_vec,Qs,offset_vec,Xsafe_cell,Qs_v,G);
for kk = 1:Np-1
    Cost = Cost + local_stage_cost(Xp(kk,:),u(kk+1),Udes(kk),Xdes(kk+1,:),Xa(kk+1,:),Q,R,F);
    Cost = Cost + local_neighbor_cost(Xp(kk,:),Xcomm_cell,lambda_vec,Qs,offset_vec,Xsafe_cell,Qs_v,G,kk+1);
end
end

function value = local_stage_cost(x,u,u_ref,xdes,xa,Q,R,F)
value = (x-xdes)*Q*(x-xdes)' + (u-u_ref)*R*(u-u_ref)' + (x-xa)*F*(x-xa)';
end

function value = local_neighbor_cost(x,Xcomm_cell,lambda_vec,Qs,offset_vec,Xsafe_cell,Qs_v,G,row)
if nargin < 9 || isempty(row)
    row = 1;
end
value = 0;
for mm = 1:numel(Xcomm_cell)
    lambda_m = lambda_vec(mm);
    Xcomm_m = Xcomm_cell{mm};
    Xsafe_m = Xsafe_cell{mm};
    offset_m = offset_vec(mm);
    e_comm = x - Xcomm_m(row,:);
    spacing_err_safe = Xsafe_m(row,1) - x(1) - offset_m;
    rel_v = x(2) - Xsafe_m(row,2);
    value = value + lambda_m*e_comm*G*e_comm' + ...
        (1-lambda_m)*(Qs*spacing_err_safe^2 + Qs_v*rel_v^2);
end
end
