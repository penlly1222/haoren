function [XcommAtt,XmsgAtt]=ApplyOriginalAttack(Xmsg,Xcomm,receiver,sender,sched,scenario,cfg,Ts,tNow)
if nargin<9, tNow=NaN; end
edgeIdx=find(scenario.attack_edges(:,1)==receiver & scenario.attack_edges(:,2)==sender,1);
if isempty(edgeIdx) || ~sched.active(edgeIdx) || string(sched.effective_type(edgeIdx))=="none"
    XcommAtt=Xcomm;
    XmsgAtt=Xmsg;
    return;
end
cfg.data_weight=sched.data_scale(edgeIdx);
cfg.physics_weight=sched.physics_scale(edgeIdx);
attackType=string(sched.effective_type(edgeIdx));
XmsgAtt=Xmsg;
XcommAtt=Xcomm;
if attackType=="slow_drift"
    assert(isscalar(tNow) && isfinite(tNow), 'CLGA:OriginalAttackTimeRequired', ...
        'An active slow-drift attack requires a finite sample time.');
    tStartEdge=scenario.attack_starts(edgeIdx);
    if isfield(scenario,'attack_pulses') && numel(scenario.attack_pulses)>=edgeIdx && ...
            isfield(sched,'pulse_index') && sched.pulse_index(edgeIdx)>0
        tStartEdge=scenario.attack_pulses(edgeIdx).start_time(sched.pulse_index(edgeIdx));
    end
    driftRate=[0.35, 0.25];
    if isfield(cfg,'slow_drift_rate') && ~isempty(cfg.slow_drift_rate)
        driftRate=cfg.slow_drift_rate;
    end
    dtDrift=max(0.0,tNow-tStartEdge+Ts);
    tauH=(0:size(Xmsg,1)-1)'*Ts;
    pBias=cfg.data_weight*driftRate(1)*dtDrift;
    vBias=cfg.data_weight*driftRate(2)*dtDrift;
    XmsgAtt(:,1)=XmsgAtt(:,1)+pBias+tauH*vBias;
    XmsgAtt(:,2)=XmsgAtt(:,2)+vBias;
    XcommAtt(:,1)=XcommAtt(:,1)+pBias+tauH*vBias;
    XcommAtt(:,2)=XcommAtt(:,2)+vBias;
end
if attackType=="mixed" || attackType=="data_bias"
    tau=(0:size(Xmsg,1)-1)'*Ts;
    posOff=cfg.data_weight*(cfg.position_bias+tau*cfg.velocity_bias);
    velOff=cfg.data_weight*cfg.velocity_bias;
    XmsgAtt(:,1)=XmsgAtt(:,1)+posOff;
    XmsgAtt(:,2)=XmsgAtt(:,2)+velOff;
    XcommAtt(:,1)=XcommAtt(:,1)+posOff;
    XcommAtt(:,2)=XcommAtt(:,2)+velOff;
end
if attackType=="mixed" || attackType=="physics_envelope"
    XmsgAtt=local_physics_tail(XmsgAtt,Ts,cfg.physics_weight,cfg.physics_tail_length,cfg.physics_acc_excess,6);
    XcommAtt=local_physics_tail(XcommAtt,Ts,cfg.physics_weight,cfg.physics_tail_length,cfg.physics_acc_excess,6);
end
end

function Xatt=local_physics_tail(X,Ts,weight,tailLength,excess,accMax)
Xbad=X;
tailLength=min(max(round(tailLength),1),size(X,1)-2);
startIndex=size(X,1)-tailLength;
for k=startIndex:size(X,1)-1
    Xbad(k+1,2)=Xbad(k,2)+Ts*(accMax+excess);
    Xbad(k+1,1)=Xbad(k,1)+0.5*Ts*(Xbad(k,2)+Xbad(k+1,2));
end
Xatt=X+min(max(weight,0),1)*(Xbad-X);
end
