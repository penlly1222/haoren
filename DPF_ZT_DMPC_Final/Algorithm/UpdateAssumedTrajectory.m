function [Pa_col,Va_col,ua_col] = UpdateAssumedTrajectory(u,pos,vel,torque,Np,Ts,Mass,Radius,g,f,Eta,Ca,Tao,vStar_T_override)
% Roll out shifted assumed trajectory from actual next state [pos,vel,torque].
% Legacy callers omit vStar_T_override (uses recomputed Temp(Np,2)).
% CLGA V2.5 explicitly passes nominal terminal velocity vStar_T (Eq. 35).
Temp = zeros(Np+1,3);
Temp(1,:) = [pos,vel,torque];
ua_col = zeros(Np,1);
ua_col(1:Np-1) = u(2:Np);
for k = 1:Np-1
    [Temp(k+1,1),Temp(k+1,2),Temp(k+1,3)] = VehicleDynamics( ...
        ua_col(k),Ts,Temp(k,1),Temp(k,2),Temp(k,3),Mass,Radius,g,f,Eta,Ca,Tao);
end
if nargin >= 14 && ~isempty(vStar_T_override)
    v_tail = vStar_T_override;
else
    v_tail = Temp(Np,2);
end
ua_col(Np) = (Ca*v_tail^2 + Mass*g*f)/Eta*Radius;
[Temp(Np+1,1),Temp(Np+1,2),Temp(Np+1,3)] = VehicleDynamics( ...
    ua_col(Np),Ts,Temp(Np,1),Temp(Np,2),Temp(Np,3),Mass,Radius,g,f,Eta,Ca,Tao);
Pa_col = Temp(:,1);
Va_col = Temp(:,2);
end
