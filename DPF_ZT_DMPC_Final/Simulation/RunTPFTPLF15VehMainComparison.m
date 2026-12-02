function report = RunTPFTPLF15VehMainComparison(run_simulations)

% Formal N=15 TPF+TPLF main-comparison entry.
% No default result is overwritten: call with true only for a new result root.
if nargin < 1 || isempty(run_simulations)
    run_simulations = false;
end
run_simulations = logical(run_simulations);
expDir = fileparts(mfilename('fullpath'));
rootDir = fileparts(expDir);
SetupPaths();
resultRoot = fullfile(rootDir, 'results_main_comparison_15veh_tpf_tplf_directevidence');
parameterFile = fullfile(rootDir, 'Parameters', 'PlatoonParameter_15veh_T18.mat');
methodFile = fullfile(rootDir, 'trust_dmpc_method_updated.md');
if ~isfile(parameterFile)
    error('MainComparison15:MissingParameter', '%s', parameterFile);
end
% Use the frozen 15-vehicle input directly; no cross-version parameter audit.
P = load(parameterFile);
required = {'Num_veh','Num_step','Tim_step','Time_sim','Mass','R','g','f', ...
    'Eta','Ca','Tao','Torquebound','AccMin','AccMax'};
assert(all(isfield(P,required)), 'Formal 15-vehicle parameter fields are missing.');
assert(P.Num_veh==15 && P.Num_step==181 && abs(P.Tim_step-0.1)<1e-12 && ...
    abs(P.Time_sim-18)<1e-12, 'Formal parameters require N=15, Ts=0.1 s, T=18 s.');
assert(numel(P.Mass)==15 && numel(P.R)==15 && numel(P.Ca)==15 && ...
    numel(P.Tao)==15 && isequal(size(P.Torquebound),[15 2]), ...
    'Vehicle parameter dimensions must match the 15-vehicle testbed.');
if ~isfile(methodFile)
    warning('MainComparison15:MissingMethod', ...
        'Method document not supplied; simulation code proceeds, provenance is incomplete: %s', methodFile);
end
dirs = struct( ...
    'tpfNoAttack', fullfile(resultRoot, 'TPF', 'NoAttack'), ...
    'tpfAttack', fullfile(resultRoot, 'TPF', 'Attack'), ...
    'tplfNoAttack', fullfile(resultRoot, 'TPLF', 'NoAttack'), ...
    'tplfAttack', fullfile(resultRoot, 'TPLF', 'Attack'), ...
    'audit', fullfile(resultRoot, 'Audit'), ...
    'metrics', fullfile(resultRoot, 'Metrics'), ...
    'figures', fullfile(resultRoot, 'Figures'));
if ~exist(resultRoot, 'dir')
    mkdir(resultRoot);
end
dn = fieldnames(dirs);
for ii = 1:numel(dn)
    if ~exist(dirs.(dn{ii}), 'dir')
        mkdir(dirs.(dn{ii}));
    end
end
matPaths = { ...
    fullfile(dirs.tpfNoAttack, 'TPF_Original_NoAttack.mat'), ...
    fullfile(dirs.tpfNoAttack, 'TPF_Proposed_NoAttack.mat'), ...
    fullfile(dirs.tplfNoAttack, 'TPLF_Original_NoAttack.mat'), ...
    fullfile(dirs.tplfNoAttack, 'TPLF_Proposed_NoAttack.mat'), ...
    fullfile(dirs.tpfAttack, 'TPF_Original_Attack.mat'), ...
    fullfile(dirs.tpfAttack, 'TPF_Proposed_Attack.mat'), ...
    fullfile(dirs.tplfAttack, 'TPLF_Original_Attack.mat'), ...
    fullfile(dirs.tplfAttack, 'TPLF_Proposed_Attack.mat')};
if run_simulations && any(cellfun(@isfile, matPaths))
    error('MainComparison15:ExistingFormalResult', ...
        'N=15 formal MAT already exists; refusing to overwrite it.');
end
scenario = LoadTPFTPLF15VehMainComparisonScenario();
noAttack = scenario;
noAttack.attack_type = "none";
noAttack.attack_edges = zeros(0,2);
noAttack.attack_starts = zeros(0,1);
noAttack.attack_ends = zeros(0,1);
noAttack.attack_type_by_edge = strings(0,1);
noAttack.attack_pulses = struct([]);
noAttack.case_name = "MainComparison_15veh_NoAttack";
write_manifest_15(resultRoot, scenario, noAttack, parameterFile, methodFile);
write_snapshot_15(fullfile(resultRoot, 'FormalConfigurationSnapshot_15veh.txt'), ...
    scenario, parameterFile, methodFile, resultRoot);
% Explicit settings formerly supplied by the four formal wrappers.
tpfOriginal = struct('tpf_reference_mode','zheng','allow_non20',true);
tpfProposed = struct('enable_terminal_specific_admission',true, ...
    'terminal_admission_mode','direct_evidence', ...
    'tpf_reference_mode','zheng','allow_non20',true);
tplfOriginal = struct('allow_non20',true);
tplfProposed = struct('enable_terminal_specific_admission',true, ...
    'terminal_admission_mode','direct_evidence','allow_non20',true);
if run_simulations
    fprintf('\n=== N=15 No-Attack stage ===\n');
    [~,resultPath] = SimulateTPF(noAttack, dirs.tpfNoAttack, ...
        'TPF_Original_NoAttack', false, "original", false, parameterFile, 0, tpfOriginal);
    Annotate15VehResult(resultPath,"TPF","Original Zheng TPF",false,parameterFile);
    [~,resultPath] = SimulateTPF(noAttack, dirs.tpfNoAttack, ...
        'TPF_Proposed_NoAttack', false, "proposed", true, parameterFile, [], tpfProposed);
    Annotate15VehResult(resultPath,"TPF","Proposed DPF-ZT-DMPC",true,parameterFile);
    [~,resultPath] = SimulateTPLFOriginal(noAttack, dirs.tplfNoAttack, ...
        'TPLF_Original_NoAttack', false, parameterFile, tplfOriginal);
    Annotate15VehResult(resultPath,"TPLF","Original Zheng TPLF",false,parameterFile);
    [~,resultPath] = SimulateTPLFProposed(noAttack, dirs.tplfNoAttack, ...
        'TPLF_Proposed_NoAttack', false, true, parameterFile, [], tplfProposed);
    Annotate15VehResult(resultPath,"TPLF","Proposed DPF-ZT-DMPC",true,parameterFile);
    noAttackRows = summarize_cases(matPaths(1:4), ...
        ["TPF";"TPF";"TPLF";"TPLF"], ...
        ["Original";"Proposed";"Original";"Proposed"]);
    writetable(struct2table(noAttackRows), ...
        fullfile(dirs.metrics, 'MainComparison_15veh_NoAttack_Metrics.csv'));
    statePass = all([noAttackRows.nan_inf_count] == 0) && ~any([noAttackRows.collision]);
    fprintf('No-Attack finite=%d, collision-free=%d, solver-failure-free=%d\n', ...
        all([noAttackRows.nan_inf_count] == 0), ...
        ~any([noAttackRows.collision]), ...
        all([noAttackRows.solver_failure_count] == 0));
    if ~statePass
        error('MainComparison15:NoAttackFailed', ...
            'N=15 No-Attack state/collision audit failed; Attack stage was not started.');
    end
    if any([noAttackRows.solver_failure_count] ~= 0)
        fprintf(['No-Attack solver warning: non-positive Exitflag events were observed ', ...
            'and are retained without changing the Zheng Original solver path.\n']);
    end
    fprintf('N=15 No-Attack audit PASS; proceeding to Attack stage.\n');
    fprintf('\n=== N=15 repeated-Attack stage ===\n');
    [~,resultPath] = SimulateTPF(scenario, dirs.tpfAttack, ...
        'TPF_Original_Attack', false, "original", false, parameterFile, 0, tpfOriginal);
    Annotate15VehResult(resultPath,"TPF","Original Zheng TPF",false,parameterFile);
    [~,resultPath] = SimulateTPF(scenario, dirs.tpfAttack, ...
        'TPF_Proposed_Attack', false, "proposed", true, parameterFile, [], tpfProposed);
    Annotate15VehResult(resultPath,"TPF","Proposed DPF-ZT-DMPC",true,parameterFile);
    [~,resultPath] = SimulateTPLFOriginal(scenario, dirs.tplfAttack, ...
        'TPLF_Original_Attack', false, parameterFile, tplfOriginal);
    Annotate15VehResult(resultPath,"TPLF","Original Zheng TPLF",false,parameterFile);
    [~,resultPath] = SimulateTPLFProposed(scenario, dirs.tplfAttack, ...
        'TPLF_Proposed_Attack', false, true, parameterFile, [], tplfProposed);
    Annotate15VehResult(resultPath,"TPLF","Proposed DPF-ZT-DMPC",true,parameterFile);
end
if ~all(cellfun(@isfile, matPaths))
    error('MainComparison15:Incomplete', ...
        'N=15 formal result set is incomplete. Run with true first.');
end

% The optional postprocessing audit has been omitted from this delivery.
% Retain the simulation outputs and the entry-point return contract.
report = struct();
report.result_root = string(resultRoot);
report.result_files = string(matPaths);
report.status = "completed";
fprintf('\nN=15 formal TPF+TPLF main comparison completed.\n');
fprintf('Result root: %s\n', resultRoot);
end

function write_manifest_15(resultRoot, scenario, noAttack, parameterFile, methodFile)
manifestFile = fullfile(resultRoot, 'MainComparison_Manifest_15veh.mat');
N=15;
Num_veh=15;
Ts=0.1;
Np=20;
T_end=18;
d=20;
formal_topology_pair=["TPF","TPLF"];
formal_terminal_admission_mode="direct_evidence";
formal_vehicle_semantics="V0 external leader/reference; V1:V15 controlled";
formal_experiment_id="MainComparison_15veh_TPF_TPLF_DirectEvidence";
save(manifestFile, 'scenario', 'noAttack', 'parameterFile', 'methodFile', ...
    'N', 'Num_veh', 'Ts', 'Np', 'T_end', 'd', 'formal_topology_pair', ...
    'formal_terminal_admission_mode', 'formal_vehicle_semantics', ...
    'formal_experiment_id');
end

function write_snapshot_15(fileName, scenario, parameterFile, methodFile, resultRoot)
fid=fopen(fileName,'w');
if fid<0
    error('MainComparison15:Snapshot', 'Cannot write %s', fileName);
end
c=onCleanup(@()fclose(fid));

%#ok<NASGU>
fprintf(fid,'Formal N=15 TPF+TPLF Direct-Evidence configuration\n');
fprintf(fid,'Result root = %s\nN = 15\nTs = 0.1\nNp = 20\nT = 18\nd = 20\n',resultRoot);
fprintf(fid,'V0 = external leader/reference\nV1:V15 = controlled vehicles\n');
fprintf(fid,'Formal topology pair = TPF + TPLF\nFormal terminal admission = direct_evidence (Proposed only)\n');
fprintf(fid,'Original terminal admission applicable = false\nProposed terminal admission applicable = true\n');
fprintf(fid,'Parameter file = %s\nMethod document = %s\n',parameterFile,methodFile);
fprintf(fid,'Global/envelope metadata (not complete pulse schedule):\n');
[ws,we,ss,se]=local_wave_bounds(scenario);
fprintf(fid,'  Wave I envelope = [%g, %g] s\n  Wave II envelope = [%g, %g] s\n',ws,we,ss,se);
fprintf(fid,'Repeated attack pulses from frozen N=20 manifest prefix:\n');
for ee=1:size(scenario.attack_edges,1)
    p=scenario.attack_pulses(ee);
    fprintf(fid,'Edge %d<-%d, type=%s:\n',scenario.attack_edges(ee,1),scenario.attack_edges(ee,2),string(scenario.attack_type_by_edge(ee)));
    fprintf(fid,'  Pulse I = [%g, %g] s\n  Pulse II = [%g, %g] s\n',p.start_time(1),p.end_time(1),p.start_time(2),p.end_time(2));
    if isfield(p,'data_scale')
        fprintf(fid,'  data_scale = %s\n',mat2str(p.data_scale));
    end
    if isfield(p,'physics_scale')
        fprintf(fid,'  physics_scale = %s\n',mat2str(p.physics_scale));
    end
    if isfield(p,'attack_type')
        fprintf(fid,'  pulse_type = %s\n',strjoin(string(p.attack_type),', '));
    end
end
end

function rows=summarize_cases(paths,topologies,methods)
rows=repmat(metric_template(),numel(paths),1);
for ii=1:numel(paths)
    S=load(paths{ii});
    r=metric_template();
    r.Case=topologies(ii)+" "+methods(ii);
    r.Path=string(paths{ii});
    r.N=getv(S,'Num_veh',getv(S,'N',NaN));
    r.Ts=getv(S,'Ts',NaN);
    r.Np=getv(S,'Np',NaN);
    r.T=getv(S,'Time_sim',getv(S,'T_end',NaN));
    P=getv(S,'Position',getv(S,'Postion',[]));
    V=getv(S,'Velocity',[]);
    if isempty(P)||isempty(V)
        error('MainComparison15:Trajectory', 'Missing trajectory in %s',paths{ii});
    end
    se=getv(S,'spacing_error',[]);
    ve=getv(S,'velocity_error',[]);
    if isempty(se)
        se=derive_spacing(S,P);
    end;
    if isempty(ve)
        ve=derive_velocity(S,V);
    end
    r.Ed_max=max(abs(se),[],'all','omitnan');
    r.Ed_mean=mean(abs(se),'all','omitnan');
    r.Ev_max=max(abs(ve),[],'all','omitnan');
    r.Ev_mean=mean(abs(ve),'all','omitnan');
    r.Delta_v_max=max(max(V,[],2)-min(V,[],2));
    r.sigma_v_max=max(std(V,0,2));
    x0=getv(S,'x0',zeros(size(P,1),1));
    d=getv(S,'d',20);
    gaps=[x0(:)-P(:,1),P(:,1:end-1)-P(:,2:end)];
    r.minimum_spacing_full=min(gaps,[],'all','omitnan');
    r.collision=any(gaps<=0,'all');
    flags=getv(S,'Exitflg',[]);
    flags=flags(2:end,:);
    f=flags(isfinite(flags));
    r.solver_positive_count=sum(f>0);
    r.solver_zero_count=sum(f==0);
    r.solver_minus2_count=sum(f==-2);
    r.solver_negative_other_count=sum(f<0 & f~=-2);
    r.solver_nonfinite_count=sum(~isfinite(flags),'all');
    r.solver_failure_count=r.solver_zero_count+r.solver_minus2_count+r.solver_negative_other_count+r.solver_nonfinite_count;
    r.fallback_count=sum(getv(S,'fallback_used',false),'all');
    Tq=getv(S,'Torque',[]);
    Ux=getv(S,'U',[]);
    r.nan_inf_count=sum(~isfinite([P(:);V(:);Tq(:);Ux(:)]));
    if isfield(S,'terminal_admission_mode')
        r.terminal_admission_mode=string(S.terminal_admission_mode);
    elseif methods(ii)=="Original"
        r.terminal_admission_mode="N/A";
    else
        r.terminal_admission_mode="direct_evidence";
    end
    r.terminal_admission_applicable=methods(ii)=="Proposed";
    rows(ii)=r;
end
end

function r=metric_template()
r=struct('Case',"",'Path',"",'N',NaN,'Ts',NaN,'Np',NaN,'T',NaN,'Ed_max',NaN,'Ed_mean',NaN,...
    'Ev_max',NaN,'Ev_mean',NaN,'Delta_v_max',NaN,'sigma_v_max',NaN,'minimum_spacing_full',NaN,...
    'collision',false,'solver_positive_count',NaN,'solver_zero_count',NaN,'solver_minus2_count',NaN,...
    'solver_negative_other_count',NaN,'solver_nonfinite_count',NaN,'solver_failure_count',NaN,...
    'fallback_count',NaN,'nan_inf_count',NaN,'terminal_admission_mode',"",'terminal_admission_applicable',false);
end

function x=getv(S,n,d)
if isfield(S,n)
    x=S.(n);
else
    x=d;
end
end

function e=derive_spacing(S,P)
x0=getv(S,'x0',zeros(size(P,1),1));
d=getv(S,'d',20);
e=[x0(:)-P(:,1),P(:,1:end-1)-P(:,2:end)]-d;
end

function e=derive_velocity(S,V)
e=V-getv(S,'v0',zeros(size(V,1),1));
end

function [w1s,w1e,w2s,w2e]=local_wave_bounds(scenario)
starts=zeros(numel(scenario.attack_pulses),2);
ends=starts;
for ii=1:numel(scenario.attack_pulses)
    starts(ii,:)=scenario.attack_pulses(ii).start_time(:)';
    ends(ii,:)=scenario.attack_pulses(ii).end_time(:)';
end
w1s=min(starts(:,1));
w1e=max(ends(:,1));
w2s=min(starts(:,2));
w2e=max(ends(:,2));
end
