function [weights, calibration] = RAADCalibrateWeights(outDir, resumeSaved)
% Search only the reference RAAD scenario. CV and ablations are held out.
if nargin<2, resumeSaved=false; end
cfg = RAADDefaultConfig();
candidates = [10 10 1 10 10; 100 400 .001 5 5; ...
    1e4 2e4 .01 100 100; 1e5 1e4 1e-4 10 10; 1e4 1e6 1e-4 10 10; ...
    1e4 1e7 1e-4 10 10; 1e5 1e7 1e-4 10 10; 1e5 1e8 1e-4 10 10; 1e6 1e7 1e-4 10 10];
columns = {'Qp','Qv','R','Fp','Fv'};
metrics = {'CFI','CDC','CFC','DynamicLeaderEdMax','TailLeaderEdMax','MinGap','SolverFailCnt', ...
    'Collision','NaNCount','InfCount','SolveMean_ms','SolveP95_ms','Score'};
rows = NaN(size(candidates,1),numel(metrics));
first = 1; bestScore=Inf; result = [];
lockFile = fullfile(outDir,'WeightCalibration_SelectedSeed42.mat');
if resumeSaved && isfile(lockFile)
    previous = load(lockFile,'result','calibration');
    count = height(previous.calibration);
    current = previous.result.config;
    current.vehicle = cfg.vehicle; current.weights = cfg.weights;
    assert(isequaln(current,cfg) && isequal(previous.calibration{:,columns},candidates(1:count,:)), ...
        'RAAD:CalibrationResume','The existing calibration uses a different protocol.');
    rows(1:count,:) = previous.calibration{:,metrics};
    [bestScore,selected] = min(rows(1:count,end));
    first = count+1;
    result = previous.result;
end
for j=first:size(candidates,1)
    cfg.weights = pack(candidates(j,:));
    fprintf('RAAD 8-vehicle calibration %d/%d\n',j,size(candidates,1));
    trial = SimulateRAADDMPC(cfg);
    m = RAADComputeMetrics(trial);
    score = abs(log(m.CFI/31.6))+max(0,log(m.DynamicLeaderEdMax/.35)) ...
        +100*m.Collision+100*(m.NaNCount+m.InfCount>0);
    rows(j,:) = [m.CFI m.CDC m.CFC m.DynamicLeaderEdMax m.TailLeaderEdMax m.MinGap ...
        m.SolverFailCnt m.Collision m.NaNCount m.InfCount m.SolveMean_ms m.SolveP95_ms score];
    if score<bestScore
        bestScore=score; selected=j; result=trial;
    end
    fprintf('  CFI %.5g, peak dynamic leader spacing %.5g m, min gap %.5g m, exits %d, score %.5g\n', ...
        m.CFI,m.DynamicLeaderEdMax,m.MinGap,m.SolverFailCnt,score);
end
weights = pack(candidates(selected,:));
calibration = array2table([candidates rows], 'VariableNames',[columns,metrics]);
calibration.Selected = (1:height(calibration)).'==selected;
writetable(calibration,fullfile(outDir,'MPC_WeightCalibration.csv'));
save(lockFile,'result','weights','calibration');
end

function weights = pack(row)
weights = struct('Q',diag(row(1:2)),'R',row(3),'F',diag(row(4:5)));
end
