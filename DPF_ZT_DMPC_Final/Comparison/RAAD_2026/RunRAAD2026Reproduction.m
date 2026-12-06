function out = RunRAAD2026Reproduction(recalibrate)
% Run all four isolated experiments. Matching cached simulations are reused.
if nargin==0, recalibrate=false; end
validateattributes(recalibrate,{'logical'},{'scalar'});
project = fileparts(fileparts(fileparts(mfilename('fullpath'))));
outDir = fullfile(project,'results_clga_v25','raad_2026_repro');
if ~isfolder(outDir), mkdir(outDir); end
cfg = RAADDefaultConfig();
lockFile = fullfile(outDir,'WeightCalibration_SelectedSeed42.mat');
if recalibrate || ~isfile(lockFile)
    RAADCalibrateWeights(outDir);
end
lock = load(lockFile,'weights','result','calibration');
assert(isequal(cfg.weights,lock.weights), 'RAAD:WeightLock', ...
    'The calibration winner differs from the weights locked in RAADDefaultConfig.');
pilotConfig = lock.result.config;
pilotConfig.vehicle = cfg.vehicle;
assert(isequaln(cfg,pilotConfig),'RAAD:CalibrationConfig','The seed-42 calibration used a different experiment protocol.');

seeds = [11 22 33 42 55];
methods = ["RAAD-DMPC","CV-DMPC"];
T3 = table();
paperThree = [31.60 .37 1.04;32.65 1.80 1.41];
for j=1:numel(seeds)
    runCfg = cfg; runCfg.seed = seeds(j);
    if seeds(j)==cfg.seed
        raad = lock.result;
    else
        raad = run_saved(runCfg,sprintf('RAAD_Seed%d',seeds(j)),outDir);
    end
    runCfg.mode = "equal";
    cv = run_saved(runCfg,sprintf('CV_Seed%d',seeds(j)),outDir);
    assert_paired(raad,cv);
    a = metric_row(raad);
    b = metric_row(cv);
    pair = [a;b];
    pair = addvars(pair,repmat("seed",2,1),repmat(seeds(j),2,1),methods.', ...
        'Before',1,'NewVariableNames',{'RowType','Seed','Method'});
    fields = {'CFI','CDC','CFC'};
    improves = 100*(1-a{1,fields}./b{1,fields});
    pair.CFI_Improvement_pct = [improves(1);NaN];
    pair.CDC_Improvement_pct = [improves(2);NaN];
    pair.CFC_Improvement_pct = [improves(3);NaN];
    % Published absolute values are from Fig. 11. Table III gives reductions.
    pair.PaperCFI = paperThree(:,1); pair.PaperCDC = paperThree(:,2); pair.PaperCFC = paperThree(:,3);
    T3 = [T3;pair]; %#ok<AGROW>
    if seeds(j)==cfg.seed
        mainRAAD = raad;
        mainCV = cv;
    end
end
seedRows = T3;
for method=methods
    sample = seedRows(seedRows.Method==method,:);
    columns = 4:width(sample);
    data = zeros(height(sample),numel(columns));
    for k=1:numel(columns), data(:,k) = double(sample{:,columns(k)}); end
    stats = [mean(data,1);std(data,0,1)];
    summary = array2table(stats,'VariableNames',sample.Properties.VariableNames(columns));
    summary = addvars(summary,["mean";"std"],[NaN;NaN],repmat(method,2,1), ...
        'Before',1,'NewVariableNames',{'RowType','Seed','Method'});
    T3 = [T3;summary]; %#ok<AGROW>
end
writetable(T3,fullfile(outDir,'Repro_Table3_RAAD_vs_CV.csv'));

names = ["Proposed","Reliability-agnostic","Delay-agnostic","Normalized"];
attentionSets = [250 17 2;0 17 2;250 0 2;100 10 1];
paperFour = [31.60 .37 1.04;150.8 .95 1.88;95.4 .72 1.51;45.2 .51 1.23];
T4 = table();
for j=1:4
    if j==1
        a = mainRAAD;
    else
        runCfg = cfg; runCfg.attentionWeights = attentionSets(j,:);
        a = run_saved(runCfg,"Ablation_"+names(j),outDir);
    end
    assert_paired(mainRAAD,a);
    entry = addvars(metric_row(a),names(j),attentionSets(j,1),attentionSets(j,2),attentionSets(j,3), ...
        'Before',1,'NewVariableNames',{'Case','Alpha','Beta','Gamma'});
    T4 = [T4;entry]; %#ok<AGROW>
end
T4.PaperCFI = paperFour(:,1); T4.PaperCDC = paperFour(:,2); T4.PaperCFC = paperFour(:,3);
writetable(T4,fullfile(outDir,'Repro_Table4_AttentionAblation.csv'));

runCfg = cfg; runCfg.nFollowers=30; runCfg.maxDelay=cfg.Np-1;
scale = run_saved(runCfg,'Scalability30_Seed42',outDir);
TS = addvars(metric_row(scale),runCfg.nFollowers,runCfg.mPF,runCfg.maxDelay,runCfg.seed, ...
    'Before',1,'NewVariableNames',{'Followers','Predecessors','MaxDelay','Seed'});
TS.Veh30BoundedTail = TS.TailLastVehEdMax<=0.5 && TS.TailLastVehEvMax<=0.6;
TS.ScalabilityAcceptance = ~TS.Collision && TS.NaNCount==0 && TS.InfCount==0 && TS.Veh30BoundedTail;
writetable(TS,fullfile(outDir,'Repro_Scalability30_Summary.csv'));

channel = RAADPlotReproduction(outDir,cfg,mainRAAD,mainCV,scale);
tests = runtests(fullfile(project,'tests','raad_2026','TestRAADDMPCReproduction.m'));
testTable = table(tests);
writetable(testTable,fullfile(outDir,'RegressionTests_RAAD2026.csv'));
RAADWriteReproductionReport(outDir,project,cfg,channel,T3,T4,TS,lock.calibration,testTable,mainRAAD,scale);
assertSuccess(tests);
out = struct('outputDir',outDir,'channel',channel,'comparison',T3,'ablation',T4, ...
    'scalability',TS,'tests',testTable);
fprintf('RAAD reproduction finished: %s\n',outDir);
end

function metrics = metric_row(run)
metrics = struct2table(RAADComputeMetrics(run),'AsArray',true);
metrics.Collision = double(metrics.Collision);
metrics.DelayNonzeroCount = nnz(run.delay_steps_hist>0);
metrics.StateSamples = numel(run.time);
metrics.ControlSolves = numel(run.Exitflg);
metrics.WallTime_s = run.wall_time_s;
end

function assert_paired(a,b)
assert(isequal(a.time,b.time) && isequal(a.config.weights,b.config.weights));
assert(isequal(a.topology_edges,b.topology_edges) && ...
    isequal(a.delay_steps_hist,b.delay_steps_hist) && isequal(a.received_age_hist,b.received_age_hist), ...
    'RAAD:DelayPair','A paired comparison has different realized edge delays.');
end

function result = run_saved(cfg,name,outDir)
file = fullfile(outDir,string(name)+".mat");
if isfile(file)
    cached = load(file,'inputConfig','result');
    if isfield(cached,'inputConfig') && isequaln(cached.inputConfig,cfg)
        result = cached.result;
        return
    end
end
fprintf('Running %s (%d followers)\n',name,cfg.nFollowers);
result = SimulateRAADDMPC(cfg);
inputConfig = cfg; %#ok<NASGU>
save(file,'inputConfig','result');
metrics = RAADComputeMetrics(result);
fprintf('  CFI %.5g, CDC %.5g, CFC %.5g, min gap %.5g m, nonpositive exits %d, %.1f s\n', ...
    metrics.CFI,metrics.CDC,metrics.CFC,metrics.MinGap,metrics.SolverFailCnt,result.wall_time_s);
end
