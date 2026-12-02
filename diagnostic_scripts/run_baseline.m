cd('C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final');
projectRoot = SetupPaths();
parameterFile = fullfile(projectRoot,'Parameters','PlatoonParameter_15veh_T18.mat');
baselineDir = fullfile(projectRoot,'results_clga_v25','baseline_pre_change');
if ~exist(baselineDir,'dir')
    mkdir(baselineDir);
end
nominal = struct('attack_type',"none");
opts = struct('enable_terminal_specific_admission',true, ...
              'terminal_admission_mode',"direct_evidence");
tpfOpts = opts;
tpfOpts.tpf_reference_mode = "zheng";

t0 = tic;
[summaryTPF,fileTPF] = SimulateTPF(nominal,baselineDir, ...
    'TPF_Proposed_NoAttack',false,"proposed",true,parameterFile,[],tpfOpts);
tTPF = toc(t0);

t1 = tic;
[summaryTPLF,fileTPLF] = SimulateTPLFProposed(nominal,baselineDir, ...
    'TPLF_Proposed_NoAttack',false,true,parameterFile,[],opts);
tTPLF = toc(t1);

fprintf('BASELINE_TPF_WALL=%.4f s\n', tTPF);
disp(summaryTPF);
fprintf('BASELINE_TPLF_WALL=%.4f s\n', tTPLF);
disp(summaryTPLF);

S1 = load(fileTPF);
S2 = load(fileTPLF);
fprintf('TPF step2 U(2,1:5)=%s\n', mat2str(S1.U(2,1:5),8));
fprintf('TPF step2 Cost(2,1:5)=%s\n', mat2str(S1.Cost(2,1:5),8));
fprintf('TPF step2 term(2,1,:)=%s term(2,2,:)=%s term(2,3,:)=%s\n', ...
    mat2str(squeeze(S1.applied_terminal_target_hist(2,1,:))',8), ...
    mat2str(squeeze(S1.applied_terminal_target_hist(2,2,:))',8), ...
    mat2str(squeeze(S1.applied_terminal_target_hist(2,3,:))',8));
fprintf('TPF max|e_d|=%.6f max|e_v|=%.6f proj_count=%d fallback=%d fail=%d\n', ...
    max(abs(S1.spacing_error),[],'all'), max(abs(S1.velocity_error),[],'all'), ...
    sum(S1.terminal_projection_used_history,'all'), summaryTPF.fallback_count, summaryTPF.solver_failure_count);
fprintf('TPLF step2 U(2,1:5)=%s\n', mat2str(S2.U(2,1:5),8));
fprintf('TPLF step2 Cost(2,1:5)=%s\n', mat2str(S2.Cost(2,1:5),8));
fprintf('TPLF step2 term(2,1,:)=%s term(2,2,:)=%s term(2,3,:)=%s\n', ...
    mat2str(squeeze(S2.applied_terminal_target_hist(2,1,:))',8), ...
    mat2str(squeeze(S2.applied_terminal_target_hist(2,2,:))',8), ...
    mat2str(squeeze(S2.applied_terminal_target_hist(2,3,:))',8));
fprintf('TPLF max|e_d|=%.6f max|e_v|=%.6f proj_count=%d fallback=%d fail=%d\n', ...
    max(abs(S2.spacing_error),[],'all'), max(abs(S2.velocity_error),[],'all'), ...
    sum(S2.terminal_projection_used_history,'all'), summaryTPLF.fallback_count, summaryTPLF.solver_failure_count);

% Also dump vehicle parameter summary from PlatoonParameter_15veh_T18.mat
P = load(parameterFile);
fprintf('Mass=%s\n', mat2str(P.Mass(:)',6));
fprintf('R=%s\n', mat2str(P.R(:)',6));
fprintf('Ca=%s\n', mat2str(P.Ca(:)',6));
fprintf('Tao=%s\n', mat2str(P.Tao(:)',6));
fprintf('Torquebound_min=%s\n', mat2str(P.Torquebound(:,1)',6));
fprintf('Torquebound_max=%s\n', mat2str(P.Torquebound(:,2)',6));
