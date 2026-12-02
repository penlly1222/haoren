function tbl = RunCLGAV25Ablation(topologyFilter, run_id)
% RunCLGAV25Ablation Section 6 formal ablation suite under identical vehicle
% parameters (PlatoonParameter_15veh_T18.mat) and frozen 15-veh repeated-attack
% scenario (LoadTPFTPLF15VehMainComparisonScenario).
%
% Variants compared per topology (TPF / TPLF):
%   1) Legacy_DPF            : Original Proposed DPF-ZT-DMPC (clgaOptions=[])
%   2) Fallback_Only         : CLGA V2.5 with c=0, enableUpdate=false
%   3) DualChannel_Fixed     : CLGA V2.5 with c=0.5, enableUpdate=false (merged fixed-dose / update-off)
%   4) RunningOnly_Update    : CLGA V2.5 authorizationMode="running_only", fixedTerminalAuth=1.0, enableUpdate=true
%   5) DualChannel_Update    : CLGA V2.5 full dual-channel gradient update, enableUpdate=true
%   6) DualChannel_NoTermGrad: CLGA V2.5 dual-channel update omitting terminal KKT direction (disableTerminalGrad=true)
%
% Pass topologyFilter = "TPF", "TPLF", or "ALL" (default "ALL").

expDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(expDir);
SetupPaths();

if nargin < 1 || isempty(topologyFilter)
    topologyFilter = "ALL";
else
    topologyFilter = upper(string(topologyFilter));
end
if nargin < 2 || isempty(run_id)
    run_id = 'ablation_15veh_formal';
else
    run_id = char(run_id);
end

outDir = fullfile(projectRoot, 'results_clga_v25', run_id);
if ~exist(outDir, 'dir')
    mkdir(outDir);
end

parameterFile = fullfile(projectRoot, 'Parameters', 'PlatoonParameter_15veh_T18.mat');
scenario = LoadTPFTPLF15VehMainComparisonScenario();

legacyDiag = struct('enable_terminal_specific_admission', true, ...
                    'terminal_admission_mode', "direct_evidence");
tpfLegacyDiag = legacyDiag;
tpfLegacyDiag.tpf_reference_mode = "zheng";

% Common CLGA V2.5 formal ablation hyperparameters (saved in every MAT)
baseV25 = struct( ...
    'enabled', true, ...
    'initialAuthorization', 0.5, ...
    'chiCap', 1.0, ...
    'windowLength', 10, ...
    'minValidSamples', 5, ...
    'learningRate', 5.0, ...
    'tauQ', 1e-3, ...
    'deltaMax', 0.15, ...
    'rhoSens', 1.0, ...
    'dMin', 5.0, ...
    'safetyHorizon', 5, ...
    'leadWorstBrake', -6.0, ...
    'radarSeed', 202601);

variants = { ...
    'Legacy_DPF',             []; ...
    'Fallback_Only',          merge_opts(baseV25, struct('initialAuthorization', 0.0, 'enableUpdate', false, 'enableGradient', false)); ...
    'DualChannel_Fixed',      merge_opts(baseV25, struct('initialAuthorization', 0.5, 'enableUpdate', false)); ...
    'RunningOnly_Update',     merge_opts(baseV25, struct('authorizationMode', "running_only", 'fixedTerminalAuth', 1.0, 'enableUpdate', true)); ...
    'DualChannel_Update',     merge_opts(baseV25, struct('authorizationMode', "dual_channel", 'enableUpdate', true)); ...
    'DualChannel_NoTermGrad', merge_opts(baseV25, struct('authorizationMode', "dual_channel", 'disableTerminalGrad', true, 'enableUpdate', true))};

if topologyFilter == "ALL"
    topos = ["TPF", "TPLF"];
else
    topos = topologyFilter;
end

rows = [];
for tt = 1:numel(topos)
    topo = topos(tt);
    for vv = 1:size(variants, 1)
        vName = variants{vv, 1};
        vOpts = variants{vv, 2};
        tag = sprintf('%s_%s', char(topo), vName);
        fprintf('\n--- Running Ablation: %s ---\n', tag);
        tStart = tic;
        if topo == "TPF"
            [~, matFile] = SimulateTPF(scenario, outDir, tag, false, "proposed", true, ...
                parameterFile, [], tpfLegacyDiag, vOpts);
        else
            [~, matFile] = SimulateTPLFProposed(scenario, outDir, tag, false, true, ...
                parameterFile, [], legacyDiag, vOpts);
        end
        wSec = toc(tStart);
        row = SummarizeCLGAExperimentMetrics(matFile, tag, wSec);
        if isempty(rows)
            rows = row;
        else
            rows(end + 1) = row; %#ok<AGROW>
        end
    end
end

tbl = struct2table(rows);
csvFile = fullfile(outDir, sprintf('Ablation_Metrics_%s.csv', char(topologyFilter)));
matOut  = fullfile(outDir, sprintf('Ablation_Summary_%s.mat', char(topologyFilter)));
writetable(tbl, csvFile);
save(matOut, 'rows', 'tbl', 'baseV25', 'scenario', 'parameterFile');
fprintf('\nAblation (%s) saved to: %s\n', char(topologyFilter), csvFile);
end

function out = merge_opts(a, b)
out = a;
fn = fieldnames(b);
for k = 1:numel(fn)
    out.(fn{k}) = b.(fn{k});
end
end
