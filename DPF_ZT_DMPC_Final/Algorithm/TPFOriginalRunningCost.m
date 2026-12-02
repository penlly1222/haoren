function Cost = TPFOriginalRunningCost(Np, Tim_step, X0, u, Vehicle_Type, Q, Xdes, R, F, Xa, G, Xcomm_cell)

% Baseline TPF cost: local two-predecessor information only.
% No risk, trust, Xsafe, or admission term is used in this function.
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
Cost = Cost + local_predecessor_cost(X0(1:2),Xcomm_cell,G,1);
for kk = 1:Np-1
    Cost = Cost + local_stage_cost(Xp(kk,:),u(kk+1),Udes(kk),Xdes(kk+1,:),Xa(kk+1,:),Q,R,F);
    Cost = Cost + local_predecessor_cost(Xp(kk,:),Xcomm_cell,G,kk+1);
end
end

function value = local_stage_cost(x,u,u_ref,xdes,xa,Q,R,F)
value = (x-xdes)*Q*(x-xdes)' + (u-u_ref)*R*(u-u_ref)' + (x-xa)*F*(x-xa)';
end

function value = local_predecessor_cost(x,Xcomm_cell,G,row)
value = 0;
for mm = 1:numel(Xcomm_cell)
    e = x - Xcomm_cell{mm}(row,:);
    value = value + e*G*e';
end
end
