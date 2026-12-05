function tbl = RunCLGAV25Ablation(topologyFilter, run_id, skipExisting, tauQ)
% RunCLGAV25Ablation Section 6 & Method §12.5 formal 15-vehicle ablation and
% external baseline comparison under identical vehicle parameters
% (PlatoonParameter_15veh_T18.mat) and frozen repeated-attack scenario
% (LoadTPFTPLF15VehMainComparisonScenario).
%
% Methods & variants compared per topology (TPF / TPLF):
%   1) Original_DMPC         : Unprotected original DMPC baseline
%   2) Zhang_2025            : Literature trust-guided DMPC baseline [Zhang et al.]
%   3) Legacy_DPF            : Original Proposed DPF-ZT-DMPC (clgaOptions=[])
%   4) Fallback_Only         : CLGA V2.5 c=0, enableUpdate=false (with degraded_communication CTH h=0.8s)
%   5) DualChannel_Fixed     : CLGA V2.5 c=0.5, enableUpdate=false (fixed-dose / update-off)
%   6) RunningOnly_Update    : CLGA V2.5 authorizationMode="running_only", fixedTerminalAuth=1.0
%   7) DualChannel_NoTermGrad: CLGA V2.5 dual-channel omitting terminal KKT direction (disableTerminalGrad=true)
%   8) DualChannel_NoDirGrad : CLGA V2.5 no-directional-gradient trust heuristic update (Method §12.5)
%   9) DualChannel_Update    : Full proposed CLGA V2.5 dual-channel closed-loop KKT gradient update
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
if nargin < 3 || isempty(skipExisting)
    skipExisting = false;
else
    skipExisting = logical(skipExisting);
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
tpfOrigDiag = struct('tpf_reference_mode', "zheng");

% Unified CLGA V2.5 formal hyperparameters (including verified Round 10 degraded-comm CTH)
[~, baseV25] = CLGADefaultOptions("paper_formal");

variants = { ...
    'Original_DMPC',          "original_dmpc"; ...
    'Zhang_2025',             "zhang_2025"; ...
    'Legacy_DPF',             []; ...
    'Fallback_Only',          merge_opts(baseV25, struct('initialAuthorization', 0.0, 'enableUpdate', false, 'enableGradient', false)); ...
    'DualChannel_Fixed',      merge_opts(baseV25, struct('initialAuthorization', 0.5, 'enableUpdate', false)); ...
    'RunningOnly_Update',     merge_opts(baseV25, struct('authorizationMode', "running_only", 'fixedTerminalAuth', 1.0, 'enableUpdate', true)); ...
    'DualChannel_NoTermGrad', merge_opts(baseV25, struct('authorizationMode', "dual_channel", 'disableTerminalGrad', true, 'enableUpdate', true)); ...
    'DualChannel_NoDirGrad',  merge_opts(baseV25, struct('authorizationMode', "dual_channel", 'authorizationUpdateRule', "trust_heuristic", 'enableGradient', false, 'enableUpdate', true)); ...
    'DualChannel_Update',     merge_opts(baseV25, struct('authorizationMode', "dual_channel", 'enableUpdate', true))};

if nargin >= 4 && ~isempty(tauQ)
    validateattributes(tauQ, {'numeric'}, {'real', 'scalar', 'finite', 'nonnegative'});
    variants = variants(ismember(variants(:, 1), ...
        {'RunningOnly_Update', 'DualChannel_NoTermGrad', 'DualChannel_Update'}), :);
    for k = 1:size(variants, 1)
        variants{k, 2}.tauQ = tauQ;
    end
end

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
        if nargin >= 4 && ~isempty(tauQ)
            tag = sprintf('%s_tauQ_%s', tag, char(string(tauQ)));
        end
        expectedMat = fullfile(outDir, [tag, '.mat']);
        if skipExisting && isfile(expectedMat)
            fprintf('\n--- Reusing existing Ablation MAT: %s ---\n', tag);
            matFile = expectedMat;
            wSec = NaN;
        else
            fprintf('\n--- Running Ablation: %s ---\n', tag);
            tStart = tic;
            if isstring(vOpts) && vOpts == "original_dmpc"
                if topo == "TPF"
                    [~, matFile] = SimulateTPF(scenario, outDir, tag, false, "original", true, ...
                        parameterFile, [], tpfOrigDiag);
                else
                    [~, matFile] = SimulateTPLFOriginal(scenario, outDir, tag, false, ...
                        parameterFile, struct());
                end
            elseif isstring(vOpts) && vOpts == "zhang_2025"
                if isfile(expectedMat)
                    delete(expectedMat);
                end
                scenZ = scenario;
                scenZ.case_name = string(tag);
                [~, matFile] = SimulateZhang(topo, scenZ, outDir, tag, false, parameterFile);
            else
                if topo == "TPF"
                    [~, matFile] = SimulateTPF(scenario, outDir, tag, false, "proposed", true, ...
                        parameterFile, [], tpfLegacyDiag, vOpts);
                else
                    [~, matFile] = SimulateTPLFProposed(scenario, outDir, tag, false, true, ...
                        parameterFile, [], legacyDiag, vOpts);
                end
            end
            wSec = toc(tStart);
        end
        row = SummarizeCLGAExperimentMetrics(matFile, tag, wSec);
        if isempty(rows)
            rows = row;
        else
            rows(end + 1) = row; %#ok<AGROW>
        end
    end
end

tbl = struct2table(rows);
summarySuffix = char(topologyFilter);
if nargin >= 4 && ~isempty(tauQ)
    summarySuffix = sprintf('%s_tauQ_%s', summarySuffix, char(string(tauQ)));
end
csvFile = fullfile(outDir, sprintf('Ablation_Metrics_%s.csv', summarySuffix));
matOut  = fullfile(outDir, sprintf('Ablation_Summary_%s.mat', summarySuffix));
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
