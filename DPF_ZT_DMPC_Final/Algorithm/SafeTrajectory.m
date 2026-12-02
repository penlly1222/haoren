function Xsafe = SafeTrajectory(pos_real,vel_real,Ts,Np)

% Constant-velocity safe reference from the currently observed sender state.
Xsafe = zeros(Np+1,2);
for k = 0:Np
    tau = k*Ts;
    Xsafe(k+1,1) = pos_real + tau*vel_real;
    Xsafe(k+1,2) = vel_real;
end
end
