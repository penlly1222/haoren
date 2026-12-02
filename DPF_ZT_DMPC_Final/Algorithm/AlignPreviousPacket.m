function Xprev_aligned = AlignPreviousPacket(Xprev,pos_real,vel_real,Ts)

% Align the previous packet to the sender state actually reached by the plant.
% This removes nominal receding-horizon execution innovation from the data
% continuity test while retaining current-packet attack residuals.
Xprev_aligned=Xprev;
if isempty(Xprev) || size(Xprev,1)<2 || size(Xprev,2)<2 || ~all(isfinite(Xprev(:,1:2)),'all')
    return
end
delta=[pos_real,vel_real]-Xprev(2,1:2);
h=(0:size(Xprev,1)-2)';
Xprev_aligned(2:end,1)=Xprev(2:end,1)+delta(1)+h*Ts*delta(2);
Xprev_aligned(2:end,2)=Xprev(2:end,2)+delta(2);
end
