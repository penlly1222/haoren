function [fused, weights, features, adjusted] = RAADAttentionFusion(receiver, senders, egoPosition, packets, cfg)
% One row per packet: [position, velocity, age in samples, success probability].
senders = senders(:);
validateattributes(packets,{'double'},{'real','finite','ncols',4,'nonempty'});
assert(size(packets,1)==numel(senders) && all(packets(:,3)>=0 & packets(:,3)==fix(packets(:,3))) && ...
    all(packets(:,4)>=0 & packets(:,4)<=1), 'RAAD:Packet','Invalid packet bank.');
features = [packets(:,4),packets(:,3),abs(packets(:,1)-egoPosition)];
switch string(cfg.mode)
    case "attention"
        scores = features*(cfg.attentionWeights(:).*[1;-1;-1]);
        weights = exp(scores-max(scores));
        weights = weights/sum(weights);
    case "equal"
        weights = ones(numel(senders),1)/numel(senders);
    otherwise
        error('RAAD:FusionMode','Unknown fusion mode %s.',cfg.mode);
end
lead = abs(receiver-senders)*cfg.dDes;
position = packets(:,1)-lead+packets(:,2).*((packets(:,3)+(0:cfg.Np))*cfg.Ts);
adjusted = cat(3,position,repmat(packets(:,2),1,cfg.Np+1));
fused = [(weights.'*position).',repmat(weights.'*packets(:,2),cfg.Np+1,1)];
end
