function [x_ref,v_ref,a0,x0,v0] = LeaderReference(Num_step,Np,Ts)

% Frozen leader profile, including the MPC prediction tail.
n = Num_step + Np;
a_ref = zeros(n,1);
v_ref = zeros(n,1);
x_ref = zeros(n,1);
v_ref(1) = 20;
a_ref(1/Ts+1:2/Ts) = 2;
for k = 2:n
    v_ref(k) = v_ref(k-1) + a_ref(k)*Ts;
    x_ref(k) = x_ref(k-1) + v_ref(k)*Ts;
end
a0 = a_ref(1:Num_step);
x0 = x_ref(1:Num_step);
v0 = v_ref(1:Num_step);
end
