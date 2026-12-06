function [X, Dp, Dv, DT] = RAADVehicleRollout(x0, u, vehicle, Ts)
% Eq. (1). When requested, Jacobian rows correspond to state sample indices.
u = u(:);
n = numel(u);
q = Ts/vehicle.tau;
cT = Ts*vehicle.etaDrive/(vehicle.mass*vehicle.radius);
cv = Ts*vehicle.drag/vehicle.mass;
cr = Ts*vehicle.g*vehicle.rolling;
X = zeros(n+1,3);
X(1,:) = x0;
derivatives = nargout > 1;
if derivatives
    Dv = zeros(n+1,n); DT = zeros(n+1,n);
end
for k=1:n
    v = X(k,2);
    torque = X(k,3);
    X(k+1,2) = v+cT*torque-cv*v^2-cr;
    X(k+1,3) = (1-q)*torque+q*u(k);
    if derivatives
        Dv(k+1,:) = (1-2*cv*v)*Dv(k,:)+cT*DT(k,:);
        DT(k+1,:) = (1-q)*DT(k,:);
        DT(k+1,k) = q;
    end
end
X(:,1) = x0(1)+Ts*[0;cumsum(X(1:end-1,2))];
if derivatives
    Dp = Ts*[zeros(1,n);cumsum(Dv(1:end-1,:),1)];
end
end
