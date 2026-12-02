function Xshift = ShiftHeldPacket(Xlast,Ts)

% Shift a previously delivered assumed trajectory after one packet loss.
% This function uses only the stored packet; it never consults sender state.
validateattributes(Xlast,{'numeric'},{'2d','real','finite','nonempty'});
assert(size(Xlast,1)>=2 && size(Xlast,2)>=2, ...
    'Held packet requires at least two rows and position/velocity columns.');
validateattributes(Ts,{'numeric'},{'scalar','real','finite','positive'});
Xshift = Xlast;
Xshift(1:end-1,:) = Xlast(2:end,:);
Xshift(end,1) = Xlast(end,1) + Ts*Xlast(end,2);
Xshift(end,2) = Xlast(end,2);
end
