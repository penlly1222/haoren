function [position, velocity, acceleration] = RAADLeaderTrajectory(time)
% Exact piecewise integrals of the prescribed Eq. (50) acceleration.
time = time(:);
w = 0.2*pi;
elapsed = min(20,max(0,time-3));
velocity = 20+3*sin(w*elapsed);
active = time>=3 & time<=23;
acceleration = zeros(size(time));
acceleration(active) = 3*w*cos(w*elapsed(active));
position = 20*time+(3/w)*(1-cos(w*elapsed));
end
