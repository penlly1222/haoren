function tbl = RunCLGAV25Platoon20Experiments(topologyFilter, run_id, skipExisting, caseFilter)
% RunCLGAV25Platoon20Experiments Section 6 N=20 extended platoon experiments
% for both TPF and TPLF topologies.
%
% Constructs a documented 20-vehicle parameter file (via BuildCLGA20VehParameters,
% preserving the original 15-vehicle MAT and assertions) and evaluates:
%   1) NoAttack_V25            : Nominal 20-veh CLGA V2.5 (enableUpdate=true)
%   2) NoAttack_FallbackOnly   : Zero-dose c=0 Fallback-only stability check (degraded_communication CTH h=0.8s)
%   3) Formal_FDI_Mixed        : Exact 5-edge repeated mixed attack from MainComparison_Manifest_20veh.mat (incl. 19<-18)
%   4) PacketLoss              : Multi-edge intermittent packet loss (observable & unobservable edges)
%   5) SlowDrift_Combined      : Slow drift on unobservable edges + packet loss + FDI (proposed KKT gradient)
%   6) SlowDrift_NoDirGrad     : Same SlowDrift_Combined under no-directional-gradient trust heuristic (Method §12.5)
%   7) Occlusion_Brake_Disturb : Radar occlusion + hard braking leader + mild plant disturbance
%
% Also runs an optional Eq. (29) counterfactual V_ij diagnostic sample on
% Formal_FDI_Mixed (offline diagnosis only; never enters online updates).

expDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(expDir);
SetupPaths();

if nargin < 1 || isempty(topologyFilter)
    topologyFilter = "ALL";
else
    topologyFilter = upper(string(topologyFilter));
end
if nargin < 2 || isempty(run_id)
    run_id = 'platoon_20veh_formal';
else
    run_id = char(run_id);
end
if nargin < 3 || isempty(skipExisting)
    skipExisting = false;
else
    skipExisting = logical(skipExisting);
end
if nargin < 4 || isempty(caseFilter)
    caseFilter = strings(0, 1);
else
    caseFilter = string(caseFilter(:));
end

outDir = fullfile(projectRoot, 'results_clga_v25', run_id);
if ~exist(outDir, 'dir')
    mkdir(outDir);
end

[param20File, paramMeta] = BuildCLGA20VehParameters(outDir);

% Load full frozen N=20 formal attack scenario (all 5 edges including 19<-18)
manifest20 = load(fullfile(projectRoot, 'Parameters', 'MainComparison_Manifest_20veh.mat'), 'scenario');
scenFormal20 = manifest20.scenario;

scenNoAttack = struct('attack_type', "none");

% Packet loss scenario covering observable & unobservable edges across 20 vehicles
scenPktLoss = struct( ...
    'attack_type', "packet_loss", ...
    'attack_edges', [4, 3; 9, 7; 14, 13; 19, 17], ...
    'attack_starts', [2.0; 4.0; 6.0; 8.0], ...
    'attack_ends', [3.2; 5.2; 7.2; 9.2], ...
    'attack_type_by_edge', ["packet_loss"; "packet_loss"; "packet_loss"; "packet_loss"], ...
    'attack_pulses', [ ...
        struct('start_time', [2.0, 10.0], 'end_time', [3.2, 11.0], 'data_scale', [1,1], 'physics_scale', [1,1], 'attack_type', ["packet_loss","packet_loss"]); ...
        struct('start_time', [4.0, 11.5], 'end_time', [5.2, 12.5], 'data_scale', [1,1], 'physics_scale', [1,1], 'attack_type', ["packet_loss","packet_loss"]); ...
        struct('start_time', [6.0, 13.0], 'end_time', [7.2, 14.0], 'data_scale', [1,1], 'physics_scale', [1,1], 'attack_type', ["packet_loss","packet_loss"]); ...
        struct('start_time', [8.0, 14.5], 'end_time', [9.2, 15.5], 'data_scale', [1,1], 'physics_scale', [1,1], 'attack_type', ["packet_loss","packet_loss"])], ...
    'half_open_attack_intervals', true);

% Combined slow-drift (unobservable edges 6<-4, 14<-12) + packet loss (10<-9) + FDI mixed (18<-17)
scenSlowComb = struct( ...
    'attack_type', "mixed", ...
    'attack_edges', [6, 4; 10, 9; 14, 12; 18, 17], ...
    'attack_starts', [2.5; 4.5; 6.5; 8.5], ...
    'attack_ends', [5.5; 6.0; 9.5; 10.5], ...
    'attack_type_by_edge', ["slow_drift"; "packet_loss"; "slow_drift"; "mixed"], ...
    'attack_pulses', [ ...
        struct('start_time', [2.5, 11.0], 'end_time', [5.5, 13.5], 'data_scale', [1.0,1.0], 'physics_scale', [1.0,1.0], 'attack_type', ["slow_drift","slow_drift"]); ...
        struct('start_time', [4.5, 12.0], 'end_time', [6.0, 13.0], 'data_scale', [1.0,1.0], 'physics_scale', [1.0,1.0], 'attack_type', ["packet_loss","packet_loss"]); ...
        struct('start_time', [6.5, 13.5], 'end_time', [9.5, 16.0], 'data_scale', [1.0,1.0], 'physics_scale', [1.0,1.0], 'attack_type', ["slow_drift","slow_drift"]); ...
        struct('start_time', [8.5, 14.0], 'end_time', [10.5, 15.5], 'data_scale', [1.0,1.0], 'physics_scale', [1.0,1.0], 'attack_type', ["mixed","mixed"])], ...
    'half_open_attack_intervals', true);

% Base CLGA V2.5 formal config (including verified Round 10 degraded-comm CTH)
baseV25 = struct( ...
    'enabled', true, ...
    'enableUpdate', true, ...
    'initialAuthorization', 0.5, ...
    'chiCap', 1.0, ...
    'windowLength', 10, ...
    'minValidSamples', 5, ...
    'learningRate', 5.0, ...
    'tauQ', 1e-3, ...
    'deltaMax', 0.15, ...
    'rhoSens', 1.0, ...
    'fallbackTimeHeadway', 0.8, ...
    'fallbackNominalSpeed', 20.0, ...
    'fallbackCTHActivationMode', "degraded_communication", ...
    'fallbackCTHRampTime', 0.8, ...
    'dMin', 5.0, ...
    'safetyHorizon', 5, ...
    'leadWorstBrake', -6.0, ...
    'v0WorstBrake', -6.0, ...
    'radarSeed', 202601);

% Occlusion + hard braking + mild plant disturbance (on steps 60..80)
disturbVec = zeros(181, 1);
disturbVec(60:80) = 0.05;
optsOccBrake = baseV25;
optsOccBrake.leaderProfileOverride = "hard_braking";
optsOccBrake.occlusionSchedule = [ ...
    struct('receiver', 8, 'sender', 7, 't_start', 3.5, 't_end', 4.5); ...
    struct('receiver', 16, 'sender', 15, 't_start', 8.0, 't_end', 9.0)];
optsOccBrake.plantDisturbAccel = disturbVec;
optsOccBrake.egoDisturbAccelMax = 0.06;

optsFallback = baseV25;
optsFallback.initialAuthorization = 0.0;
optsFallback.enableUpdate = false;
optsFallback.enableGradient = false;

optsNoDirGrad = baseV25;
optsNoDirGrad.authorizationUpdateRule = "trust_heuristic";
optsNoDirGrad.enableGradient = false;
optsNoDirGrad.enableUpdate = true;

cases = { ...
    'NoAttack_V25',            scenNoAttack, baseV25; ...
    'NoAttack_FallbackOnly',   scenNoAttack, optsFallback; ...
    'Formal_FDI_Mixed',        scenFormal20, baseV25; ...
    'PacketLoss',              scenPktLoss,  baseV25; ...
    'SlowDrift_Combined',      scenSlowComb, baseV25; ...
    'SlowDrift_NoDirGrad',     scenSlowComb, optsNoDirGrad; ...
    'Occlusion_Brake_Disturb', scenNoAttack, optsOccBrake};

if topologyFilter == "ALL"
    topos = ["TPF", "TPLF"];
else
    topos = topologyFilter;
end

legacyDiag = struct('enable_terminal_specific_admission', true, ...
                    'terminal_admission_mode', "direct_evidence", 'allow_non20', true);
tpfLegacyDiag = legacyDiag;
tpfLegacyDiag.tpf_reference_mode = "zheng";

rows = [];
counterfactualSamples = struct([]);

for tt = 1:numel(topos)
    topo = topos(tt);
    for cc = 1:size(cases, 1)
        cName = cases{cc, 1};
        if ~isempty(caseFilter) && ~any(strcmpi(string(cName), caseFilter))
            continue
        end
        cScen = cases{cc, 2};
        cOpts = cases{cc, 3};
        tag = sprintf('N20_%s_%s', char(topo), cName);
        expectedMat = fullfile(outDir, [tag, '.mat']);
        if skipExisting && isfile(expectedMat)
            fprintf('\n--- Reusing existing N=20 MAT: %s ---\n', tag);
            matFile = expectedMat;
            wSec = NaN;
        else
            fprintf('\n--- Running N=20 Experiment: %s ---\n', tag);
            tStart = tic;
            if topo == "TPF"
                [~, matFile] = SimulateTPF(cScen, outDir, tag, false, "proposed", true, ...
                    param20File, [], tpfLegacyDiag, cOpts);
            else
                [~, matFile] = SimulateTPLFProposed(cScen, outDir, tag, false, true, ...
                    param20File, [], legacyDiag, cOpts);
            end
            wSec = toc(tStart);
        end
        row = SummarizeCLGAExperimentMetrics(matFile, tag, wSec);
        if isempty(rows)
            rows = row;
        else
            rows(end + 1) = row; %#ok<AGROW>
        end

        % Optional Eq. (29) offline counterfactual V_ij sample on Formal_FDI_Mixed (Veh 3 attacked window)
        if strcmp(cName, 'Formal_FDI_Mixed')
            S = load(matFile);
            wList = S.clga_results.window_records{3};
            % Pick window overlapping [2.8, 3.7] s (e.g. window 4)
            wIdx = min(4, numel(wList));
            wRec = wList{wIdx};
            repV = ReplayCLGAWindow(wRec.snapshot, wRec.exogTape, wRec.cBefore, S.clga_options, ...
                struct('computeFD', false, 'computeCounterfactualV', true));
            cf = struct( ...
                'topology', topo, 'vehicle', 3, 'windowIndex', wIdx, ...
                'startStep', wRec.snapshot.startStep, 'edgeKeys', wRec.snapshot.edgeKeys, ...
                'cBefore', wRec.cBefore, 'conditionalLoss', repV.conditionalLoss, ...
                'counterfactualV', repV.counterfactualV);
            if isempty(counterfactualSamples)
                counterfactualSamples = cf;
            else
                counterfactualSamples(end + 1) = cf; %#ok<AGROW>
            end
        end
    end
end

tbl = struct2table(rows);
if isempty(caseFilter)
    csvFile = fullfile(outDir, sprintf('Platoon20_Metrics_%s.csv', char(topologyFilter)));
    matOut  = fullfile(outDir, sprintf('Platoon20_Summary_%s.mat', char(topologyFilter)));
    writetable(tbl, csvFile);
    save(matOut, 'rows', 'tbl', 'paramMeta', 'counterfactualSamples');
    fprintf('\nN=20 Experiments (%s) saved to: %s\n', char(topologyFilter), csvFile);
end
end
