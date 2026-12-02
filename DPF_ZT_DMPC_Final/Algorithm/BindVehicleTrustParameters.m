function p = BindVehicleTrustParameters(base,Mass,Radius,Eta,Tao,Torquebound,AccMin,AccMax)

% Bind physical-envelope checks to the authenticated vehicle model.
p=base;
p.a_min=AccMin;
p.a_max=AccMax;

% Maximum discrete jerk permitted by the torque actuator model.
p.jerk_max=max(base.jerk_max,Eta/(Mass*Radius*Tao)*(Torquebound(2)-Torquebound(1)));
p.physical_envelope=struct('a_min',p.a_min,'a_max',p.a_max,'jerk_max',p.jerk_max, ...
    'mass',Mass,'radius',Radius,'actuator_lag',Tao,'torque_bounds',Torquebound);
end
