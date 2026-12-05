function BuildCLGA5FigAuxData(run_id, skipExisting)
% Derive the three numerical figure inputs from immutable archives.
if nargin < 1 || isempty(run_id), run_id = 'paper_5fig_20261205'; end
if nargin < 2, skipExisting = true; end
assert(~isempty(regexp(char(run_id), '^paper_5fig_(?!plan_)[A-Za-z0-9_]+$', 'once')), ...
    'CLGA:UnsafePaperOutput', 'Use a new paper_5fig_ run identifier.');
root = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'results_clga_v25');
out = fullfile(root, run_id, 'aux_data');
assert(isfile(fullfile(out, 'ab_cd_decision.mat')), 'Run Phase 0 first.');
formal = fullfile(root, 'paper_unified_20261202_platoon20');
diagDir = fullfile(root, 'round3_20261130', 's1_s2_branch_diag');
path = fullfile(out, 'ReachableSet_SingleState.mat');
if ~skipExisting || ~isfile(path)
    data = reachable_set(fullfile(formal, 'N20_TPF_Occlusion_Brake_Disturb.mat'));
    save(path, '-struct', 'data');
end
path = fullfile(out, 'SafetyInterval_S2.mat');
if ~skipExisting || ~isfile(path)
    source = fullfile(diagDir, 'S2_TPF.mat');
    [rep,w] = replay_case(source, struct());
    stamps = [w.exogTape.time]';
    safety = cellfun(@(s) s.safety, rep.nominalBranch.stepRecs);
    data = struct('source', source, 'vehicle', 3, 'window', 1, 'time', stamps, ...
        'uSafeLower', [safety.uSafeLower]', 'uSafeUpper', [safety.uSafeUpper]', ...
        'uCmd', [safety.uCmd]', 'uApplied', [safety.uApplied]', ...
        'intervened', [safety.intervened]', 'intervalCertified', [safety.intervalCertified]');
    assert(all(data.intervalCertified) && any(data.intervened));
    save(path, '-struct', 'data');
end
path = fullfile(out, 'GradientAudit_6Mod_Branches.mat');
if ~skipExisting || ~isfile(path)
    data = gradient_audit(root, formal, diagDir);
    save(path, '-struct', 'data');
end
end

function data = reachable_set(source)
S = load(source); c = S.clga_results;
vehicles = [10, 14];
delta = (c.term_y_in_hist(:,vehicles,:) - S.applied_terminal_target_hist(:,vehicles,1:2)) ./ reshape([20,5],1,1,2);
separation = sqrt(sum(delta.^2,3));
separation(~S.terminal_projection_used_history(:,vehicles)) = -Inf;
[~, index] = max(separation(:)); [step, col] = ind2sub(size(separation),index);
vehicle = vehicles(col);
list = c.window_records{vehicle};
wi = find(cellfun(@(w) any([w.exogTape.step] == step),list),1);
w = list{wi}; h = find([w.exogTape.step] == step,1);
rep = ReplayCLGAWindow(w.snapshot,w.exogTape(1:h),w.cBefore,S.clga_options);
st = rep.nominalBranch.stepRecs{h}; snap = w.snapshot;
X0 = st.X0; Vehicle_Type = snap.Vehicle_Type; Np = snap.Np; Ts = snap.Ts;
lb = snap.lb(:); ub = snap.ub(:); u0_warm = st.u0_warm;
yBar_unreach = st.proj.yBar_T; yStar_proj = st.proj.yStar_T;
assert(st.proj.valid && st.proj.projectionActive && ...
    max(abs(yStar_proj-reshape(S.applied_terminal_target_hist(step,vehicle,1:2),1,2))) < 1e-8);

solver = optimoptions('fmincon','Algorithm','sqp','Display','off', ...
    'SpecifyObjectiveGradient',true,'SpecifyConstraintGradient',true, ...
    'MaxIterations',600,'OptimalityTolerance',1e-10,'ConstraintTolerance',1e-10,'StepTolerance',1e-12);
mid = (lb+ub)/2; width = max(ub-lb,1);
cachedU=[]; cached=struct();
[centerU,~,flag] = fmincon(@center_objective,mid,[],[],[],[],lb,ub,@equilibrium,solver);
centerRoll = RolloutCLGADynamics(X0,centerU,Vehicle_Type,Ts,true);
assert(flag>0 && abs(centerRoll.e_T)<=1e-4 && min([centerU-lb;ub-centerU])>1e-4 && rank(centerRoll.J_term_u)==3, ...
    'CLGA:ReachableCenter','Failed to find a verified interior center.');
center = centerRoll.Y_T;
yBar_reach = center;
rp = ProjectCLGATerminal(X0,yBar_reach,Vehicle_Type,Np,Ts,lb,ub,centerU,S.clga_options);
yStar_reach = rp.yStar_T;
assert(rp.valid && ~rp.projectionActive && max(abs(yStar_reach-yBar_reach))<=1e-4);

theta = (0:71)'*2*pi/72; scale = [20;5];
U_boundary = NaN(Np,72); yBoundary = NaN(72,2);
equilibriumResidual = NaN(72,1); boundResidual = equilibriumResidual;
rayResidual = equilibriumResidual; radialDistance = equilibriumResidual; exitflag = equilibriumResidual;
previous = centerU;
for k = 1:72
    direction = [cos(theta(k)); sin(theta(k))]; normal = [-direction(2);direction(1)];
    best = -Inf;
    starts = unique([centerU,previous,st.proj.U_wit,min(max(u0_warm(:),lb),ub)]','rows','stable')';
    for j = 1:size(starts,2)
        [u,~,ef] = fmincon(@ray_objective,starts(:,j),[],[],[],[],lb,ub,@ray_constraints,solver);
        ro = RolloutCLGADynamics(X0,u,Vehicle_Type,Ts,false);
        z = (ro.Y_T-center)'./scale;
        r = direction'*z; br = max([0;lb-u;u-ub]); rr = abs(normal'*z);
        if ef>0 && r>0 && r>best && abs(ro.e_T)<=1e-4 && br<=1e-8 && rr<=1e-8
            best = r; U_boundary(:,k)=u; yBoundary(k,:)=ro.Y_T;
            equilibriumResidual(k)=abs(ro.e_T); boundResidual(k)=br; rayResidual(k)=rr; exitflag(k)=ef;
        end
    end
    assert(isfinite(best),'CLGA:UncertifiedReachableRay','No certified positive-radius solution on ray %d.',k);
    previous = U_boundary(:,k); radialDistance(k)=best;
end
data = struct('source',source,'step',step,'vehicle',vehicle,'window',wi,'replayOffset',h, ...
    'X0',X0,'Vehicle_Type',Vehicle_Type,'Np',Np,'Ts',Ts,'lb',lb,'ub',ub,'u0_warm',u0_warm, ...
    'center',center,'centerU',centerU,'theta',theta,'scale',scale,'U_boundary',U_boundary,'yBoundary',yBoundary, ...
    'equilibriumResidual',equilibriumResidual,'boundResidual',boundResidual,'rayResidual',rayResidual, ...
    'radialDistance',radialDistance,'exitflag',exitflag,'yBar_unreach',yBar_unreach,'yStar_proj',yStar_proj, ...
    'yBar_reach',yBar_reach,'yStar_reach',yStar_reach,'reachableProjectionActive',rp.projectionActive);

    function [f,g] = center_objective(u)
        f = 0.5*sum(((u-mid)./width).^2); g = (u-mid)./width.^2;
    end
    function ro = rollout(u)
        if ~isequal(u,cachedU)
            cached = RolloutCLGADynamics(X0,u,Vehicle_Type,Ts,true); cachedU = u;
        end
        ro = cached;
    end
    function [c,eq,g,geq] = equilibrium(u)
        ro = rollout(u); c=[]; eq=ro.e_T; g=[]; geq=ro.J_term_u(3,:)';
    end
    function [f,g] = ray_objective(u)
        ro=rollout(u); f=-direction'*((ro.Y_T-center)'./scale);
        g=-(ro.J_term_u(1:2,:)./scale)'*direction;
    end
    function [c,eq,g,geq] = ray_constraints(u)
        ro=rollout(u); z=(ro.Y_T-center)'./scale; J=ro.J_term_u(1:2,:)./scale;
        c=-direction'*z; eq=[ro.e_T;normal'*z]; g=-J'*direction;
        geq=[ro.J_term_u(3,:)', J'*normal];
    end
end

function data = gradient_audit(root, formal, diagDir)
diagSource = fullfile(root,'package2_20261204','S1_S2_Analytical_ClosedLoopFD.csv');
refineSource = fullfile(root,'package2_20261204','S1_TPLF_Edge31_FD_Refinement.csv');
fd=readtable(diagSource,'TextType','string');
refinement=readtable(refineSource,'TextType','string');
assert(height(fd)==24 && nnz(fd.FDScheme=="both_sides_branch_switched")==1);
assert(any(abs(refinement.Eps-7.8125e-5)<1e-12 & isfinite(refinement.RelativeError)));
moduleFields = {'maxErrTerminal','maxErrMainUstar','maxErrSafetyUApplied', ...
    'maxErrStateXNext','maxErrBroadcastPa','maxErrStepLoss'};
absoluteError=NaN(6,2); denominator=absoluteError;
layerSources = [string(fullfile(diagDir,'S1_TPF.mat')),string(fullfile(diagDir,'S2_TPF.mat'))];
for j=1:2
    rep = replay_case(layerSources(j),struct('computeFD',true,'computeLayerBreakdown',true,'fdEpsList',1e-4));
    e = find(arrayfun(@(p) isequal(p.edgeKey,[3,2]),rep.fdReport.perEdge),1);
    sub = rep.fdReport.perEdge(e).layerBreakdown{1};
    absoluteError(:,j)=cellfun(@(f) sub.(f),moduleFields)';
    magnitude = NaN(numel(rep.nominalBranch.diffRecs),6);
    for h=1:size(magnitude,1)
        D=rep.nominalBranch.diffRecs{h};
        magnitude(h,:)=[norm(D.DyStar(:,e),inf), norm(D.DUstar(:,e),inf), abs(D.DuApplied(e)), ...
            norm(D.sensNext.Sx(:,e),inf), norm(D.sensNext.Sa_p(:,e),inf), abs(D.D_ell(e))];
    end
    denominator(:,j)=max(1e-12,max(magnitude,[],1,'omitnan'))';
end
relativeError=absoluteError./denominator;
branchSources=[string(fullfile(formal,'N20_TPF_NoAttack_V25.mat')), ...
    string(fullfile(formal,'N20_TPF_SlowDrift_Combined.mat')), ...
    string(fullfile(formal,'N20_TPLF_Occlusion_Brake_Disturb.mat')), ...
    string(fullfile(root,'package2_20261204','analytical','N20_TPF_Occlusion_Brake_Disturb.mat'))];
branchCounts=zeros(4,5);
for j=1:4
    S=load(branchSources(j)); c=S.clga_results;
    for e=1:size(S.topology_edges,1)
        v=S.topology_edges(e,1); sender=S.topology_edges(e,2);
        valid=c.edge_grad_valid_hist(2:end,v,sender);
        interior=c.proj_branch_hist(2:end,v)=="interior_identity";
        safety=c.safety_mode_hist(2:end,v)=="safety_upper_active";
        analytical=false(size(valid));
        if isfield(c,'proj_layer1_kkt_status_hist')
            analytical=c.proj_layer1_kkt_status_hist(2:end,v)=="accepted";
        end
        % Exclusive priority: invalid, active safety, analytical projection,
        % interior identity, and the remaining valid terminal boundary FD.
        regular=valid & ~safety;
        branchCounts(j,:)=branchCounts(j,:)+[nnz(regular & interior),nnz(regular & ~interior & analytical), ...
            nnz(regular & ~interior & ~analytical),nnz(valid & safety),nnz(~valid)];
    end
end
assert(all(sum(branchCounts,2)==6660));
branchPercent=100*branchCounts./sum(branchCounts,2);
assert(all(abs(sum(branchPercent,2)-100)<1e-12));
data=struct('fd',fd,'refinement',refinement,'diagSource',diagSource,'refineSource',refineSource, ...
    'layerSources',layerSources,'moduleFields',{moduleFields},'absoluteError',absoluteError, ...
    'denominator',denominator,'relativeError',relativeError,'branchSources',branchSources, ...
    'branchCounts',branchCounts,'branchPercent',branchPercent);
end

function [rep,w] = replay_case(path, replayOptions)
S=load(path,'clga_options','clga_results'); w=S.clga_results.window_records{3}{1};
rep=ReplayCLGAWindow(w.snapshot,w.exogTape,w.cBefore,S.clga_options,replayOptions);
end
