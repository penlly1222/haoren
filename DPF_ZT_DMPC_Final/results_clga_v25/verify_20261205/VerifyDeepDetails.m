function VerifyDeepDetails()
projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(projectRoot, '-begin');
SetupPaths();

resRoot = fullfile(projectRoot, 'results_clga_v25');
p20Dir = fullfile(resRoot, 'paper_unified_20261202_platoon20');
pkg2Dir = fullfile(resRoot, 'package2_20261204');
outDir = fileparts(mfilename('fullpath'));

%% 1) Exact 12 fixed-state snapshots using exact stepRec u0_warm from window_records
SBase = load(fullfile(p20Dir, 'N20_TPF_Occlusion_Brake_Disturb.mat'));
tblSnapCsv = readtable(fullfile(pkg2Dir, 'Stress_Projection_Snapshots.csv'), 'TextType', 'string');
optsFull = SBase.clga_options;
optsFull.terminalDiffMode = "analytical_layer1_kkt";
optsFull.projectionLayer1EarlyStop = false;
optsFull.projectionWarmStartWitness = false;
optsEarly = optsFull;
optsEarly.projectionLayer1EarlyStop = true;

maxDiffExact = 0;
maxDiffWitness = 0;
for si = 1:height(tblSnapCsv)
    stStep = tblSnapCsv.Step(si);
    stVeh  = tblSnapCsv.Vehicle(si);
    % Find exact window containing stStep and replay nominal branch (no diff) to get exact X0, yIn, u0_warm
    wList = SBase.clga_results.window_records{stVeh};
    wMatch = [];
    for wi = 1:numel(wList)
        if stStep >= wList{wi}.startStep && stStep <= wList{wi}.endStep
            wMatch = wList{wi};
            break;
        end
    end
    snap = wMatch.snapshot;
    % Replay nominal branch without FD or diff just to recover exact X0, y_in, u0_warm at stStep
    optsNoDiff = SBase.clga_options;
    optsNoDiff.enableGradient = false;
    rep = ReplayCLGAWindow(snap, wMatch.exogTape, wMatch.cBefore, optsNoDiff, struct('computeFD', false, 'applyUpdate', false));
    hIdx = find([wMatch.exogTape.step] == stStep, 1);
    stRec = rep.nominalBranch.stepRecs{hIdx};
    X0 = stRec.X0;
    yIn = stRec.termBlend.y_in;
    uWarm = stRec.u0_warm;

    pFull  = ProjectCLGATerminal(X0, yIn, snap.Vehicle_Type, snap.Np, snap.Ts, snap.lb, snap.ub, uWarm, optsFull);
    pEarly = ProjectCLGATerminal(X0, yIn, snap.Vehicle_Type, snap.Np, snap.Ts, snap.lb, snap.ub, uWarm, optsEarly);
    dComp = max(abs(pFull.yStar_T - pEarly.yStar_T));
    err = abs(dComp - tblSnapCsv.MaxTargetComponentDelta(si));
    maxDiffExact = max(maxDiffExact, err);

    % Also check if Early used shifted prior witness seed (if hIdx > 1)
    if hIdx > 1 && isfield(rep.nominalBranch.stepRecs{hIdx - 1}, 'proj') && rep.nominalBranch.stepRecs{hIdx - 1}.proj.valid
        prPrev = rep.nominalBranch.stepRecs{hIdx - 1}.proj;
        uWitSeed = [prPrev.U_wit(2:end); prPrev.TStar_eq];
        pEarlyW = ProjectCLGATerminal(X0, yIn, snap.Vehicle_Type, snap.Np, snap.Ts, snap.lb, snap.ub, uWitSeed, optsEarly);
        dCompW = max(abs(pFull.yStar_T - pEarlyW.yStar_T));
        errW = abs(dCompW - tblSnapCsv.MaxTargetComponentDelta(si));
    else
        dCompW = dComp; errW = err;
    end
    maxDiffWitness = max(maxDiffWitness, errW);
    fprintf('Snap %2d (k=%3d, v=%2d): csv=%.8g | u0_warm=%.8g (err=%.2e) | witSeed=%.8g (err=%.2e) | witOK=(%d,%d)\n', ...
        si, stStep, stVeh, tblSnapCsv.MaxTargetComponentDelta(si), dComp, err, dCompW, errW, ...
        pFull.witnessFeasible, pEarly.witnessFeasible);
end
fprintf('Snapshots maxDiff(u0_warm)=%.3e, maxDiff(witSeed)=%.3e\n', maxDiffExact, maxDiffWitness);

%% 2) Check the 3 chain-break windows without NextStartStep
tblCb = readtable(fullfile(pkg2Dir, 'Stress_ChainBreak_Windows.csv'), 'TextType', 'string');
nanNext = isnan(tblCb.NextStartStep);
fprintf('ChainBreak NaN NextStartStep count=%d, their Vehicles=[%s], EndSteps=[%s]\n', ...
    sum(nanNext), num2str(tblCb.Vehicle(nanNext)'), num2str(tblCb.EndStep(nanNext)'));

%% 3) Print audit.p3_2.maxDiff from saved mat
A = load(fullfile(outDir, 'Audit_Packages123_Results.mat'));
fprintf('audit.p3_2.maxDiff = %.3e\n', A.audit.p3_2.maxDiff);
end
