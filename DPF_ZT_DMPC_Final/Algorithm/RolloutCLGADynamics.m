function out = RolloutCLGADynamics(X0, u, Vehicle_Type, Ts, computeJac)
% RolloutCLGADynamics Shared 3rd-order vehicle rollout and exact sensitivities.
%
% Calls VehicleDynamics directly so prediction, terminal verification,
% shifted broadcast rollout, safety evaluation, and KKT differentiation all
% share identical plant equations and parameter ordering:
%   X0           : 1x3 [p, v, T]
%   u            : Npx1 control torque sequence
%   Vehicle_Type : 1x7 [Mass, R, g, f, Eta, Ca, Tao]
%   Ts           : sampling period (s)
%   computeJac   : logical (default false) to compute exact dX/du and dX/dX0
%
% Returns struct out:
%   X   : (Np+1)x3 state trajectory [p, v, T], row 1 = X0, row Np+1 = X_T
%   Y   : (Np+1)x2 output trajectory [p, v]
%   Y_T : 1x2 terminal output [p_N, v_N]
%   T_T : scalar terminal torque T_N
%   h_T : scalar equilibrium torque h(v_N)
%   e_T : scalar terminal equilibrium residual T_N - h(v_N)
%   h_vec, dh_vec, d2h : equilibrium torque and derivatives along X(:,2)
%   If computeJac == true:
%     dp_du, dv_du, dT_du : (Np+1) x Np Jacobians (row 1 is zero)
%     dp_dx0, dv_dx0, dT_dx0 : (Np+1) x 3 Jacobians (row 1 is eye(3))
%     J_term_u  : 3 x Np Jacobian of [p_N; v_N; T_N - h(v_N)] wrt u
%     J_term_x0 : 3 x 3 Jacobian of [p_N; v_N; T_N - h(v_N)] wrt X0
%     A_steps   : 3 x 3 x Np per-step state transition Jacobians
%     B_step    : 3 x 1 input Jacobian [0; 0; Ts/Tao]

if nargin < 5 || isempty(computeJac)
    computeJac = false;
end

X0 = reshape(double(X0), 1, 3);
u = double(u(:));
Np = numel(u);

Mass   = Vehicle_Type(1);
Radius = Vehicle_Type(2);
g      = Vehicle_Type(3);
f      = Vehicle_Type(4);
Eta    = Vehicle_Type(5);
Ca     = Vehicle_Type(6);
Tao    = Vehicle_Type(7);

X = zeros(Np + 1, 3);
X(1, :) = X0;
for k = 1:Np
    [X(k+1,1), X(k+1,2), X(k+1,3)] = VehicleDynamics( ...
        u(k), Ts, X(k,1), X(k,2), X(k,3), Mass, Radius, g, f, Eta, Ca, Tao);
end

v_all  = X(:, 2);
h_vec  = (Radius / Eta) * (Ca * (v_all .^ 2) + Mass * g * f);
dh_vec = 2 * (Radius * Ca / Eta) * v_all;
d2h    = 2 * (Radius * Ca / Eta);

Y_T = X(Np + 1, 1:2);
T_T = X(Np + 1, 3);
h_T = h_vec(Np + 1);
e_T = T_T - h_T;

out = struct( ...
    'X', X, ...
    'Y', X(:, 1:2), ...
    'Y_T', Y_T, ...
    'T_T', T_T, ...
    'h_T', h_T, ...
    'e_T', e_T, ...
    'h_vec', h_vec, ...
    'dh_vec', dh_vec, ...
    'd2h', d2h, ...
    'Np', Np, ...
    'Ts', Ts);

if ~computeJac
    return
end

dp_du  = zeros(Np + 1, Np);
dv_du  = zeros(Np + 1, Np);
dT_du  = zeros(Np + 1, Np);

dp_dx0 = zeros(Np + 1, 3);
dv_dx0 = zeros(Np + 1, 3);
dT_dx0 = zeros(Np + 1, 3);
dp_dx0(1, 1) = 1;
dv_dx0(1, 2) = 1;
dT_dx0(1, 3) = 1;

A_steps = zeros(3, 3, Np);
B_step  = [0; 0; Ts / Tao];
c_vt    = Ts * Eta / (Mass * Radius);
c_vv    = 2 * Ts * Ca / Mass;
c_tt    = 1 - Ts / Tao;
c_tu    = Ts / Tao;

for k = 1:Np
    a_vv = 1 - c_vv * X(k, 2);
    Ak = [1, Ts, 0;
          0, a_vv, c_vt;
          0, 0, c_tt];
    A_steps(:, :, k) = Ak;

    dp_du(k+1, :) = dp_du(k, :) + Ts * dv_du(k, :);
    dv_du(k+1, :) = a_vv * dv_du(k, :) + c_vt * dT_du(k, :);
    dT_du(k+1, :) = c_tt * dT_du(k, :);
    dT_du(k+1, k) = dT_du(k+1, k) + c_tu;

    dp_dx0(k+1, :) = dp_dx0(k, :) + Ts * dv_dx0(k, :);
    dv_dx0(k+1, :) = a_vv * dv_dx0(k, :) + c_vt * dT_dx0(k, :);
    dT_dx0(k+1, :) = c_tt * dT_dx0(k, :);
end

dh_T = dh_vec(Np + 1);
out.dp_du  = dp_du;
out.dv_du  = dv_du;
out.dT_du  = dT_du;
out.dp_dx0 = dp_dx0;
out.dv_dx0 = dv_dx0;
out.dT_dx0 = dT_dx0;
out.J_term_u  = [dp_du(Np+1, :); dv_du(Np+1, :); dT_du(Np+1, :) - dh_T * dv_du(Np+1, :)];
out.J_term_x0 = [dp_dx0(Np+1, :); dv_dx0(Np+1, :); dT_dx0(Np+1, :) - dh_T * dv_dx0(Np+1, :)];
out.A_steps = A_steps;
out.B_step  = B_step;
end
