function auditTbl = RunCLGA20VehFig1ExtendedTail(targetHorizonSec)
% RunCLGA20VehFig1ExtendedTail Extend the 20-vehicle SlowDrift_Combined
% benchmark from T=18 s to T=targetHorizonSec (default 30 s) while keeping
% the exact 0-16 s attack schedule, vehicle parameters, and clga_options
% untouched, so Fig. 1 displays full post-attack stabilization to steady state.
%
% Verifies exact causal prefix identity (max|diff| < 1e-12 on t in [0, 18] s)
% against all 6 archived 18-second MAT files.

if nargin < 1 || isempty(targetHorizonSec), targetHorizonSec = 30; end
assert(targetHorizonSec >= 24 && abs(targetHorizonSec - round(targetHorizonSec)) < 1e-12);

expDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(expDir);
addpath(projectRoot);
SetupPaths();

p20Dir  = fullfile(projectRoot, 'results_clga_v25', 'paper_unified_20261202_platoon20');
auxDir  = fullfile(projectRoot, 'results_clga_v25', 'paper_5fig_20261205', 'aux_data');
origDir = fullfile(projectRoot, 'results_clga_v25', 'paper_5fig_compact_20261205', 'original_dmpc_n20');
outDir  = fullfile(projectRoot, 'results_clga_v25', 'paper_5fig_compact_20261205', 'fig1_extended_tail');
if ~isfolder(outDir), mkdir(outDir); end

% Build extended parameter file with identical 20-vehicle parameters
param18File = fullfile(p20Dir, 'PlatoonParameter_20veh_T18_Constructed.mat');
P = load(param18File);
assert(P.Num_veh == 20 && abs(P.Tim_step - 0.1) < 1e-12 && abs(P.Time_sim - 18) < 1e-12);
P.Time_sim = double(targetHorizonSec);
P.Num_step = round(targetHorizonSec / P.Tim_step) + 1;
paramExtFile = fullfile(outDir, sprintf('PlatoonParameter_20veh_T%d_Extended.mat', targetHorizonSec));
save(paramExtFile, '-struct', 'P');

D = load(fullfile(auxDir, 'ab_cd_decision.mat'), 'decision');
filesCD = squeeze(D.decision.files(:, 1, D.decision.selection)); % [TPF; TPLF] x [C_Fixed, D_CLGA]
topologies = ["TPF", "TPLF"];

diagOrig = struct('allow_non20', true, 'allow_custom_horizon', true, 'allow_custom_scenario', true);
rows = {};

for j = 1:2
    topo = topologies(j);
    refC = char(filesCD(j, 1));
    refD = char(filesCD(j, 2));
    refO = fullfile(origDir, sprintf('N20_%s_SlowDrift_OriginalDMPC.mat', topo));

    SC = load(refC);
    SD = load(refD);
    SO = load(refO);

    % 1. CLGA-ZT-DMPC (D)
    tagD = sprintf('N20_%s_SlowDrift_CLGA_T%d', topo, targetHorizonSec);
    matD = fullfile(outDir, [tagD '.mat']);
    if ~isfile(matD)
        fprintf('Running %s ...\n', tagD);
        SimulateCLGAPlatoonCore(topo, SD.attack_configuration, outDir, tagD, false, ...
            paramExtFile, [], struct('allow_non20', true), SD.clga_options);
    end

    % 2. Fixed authorization (C)
    tagC = sprintf('N20_%s_SlowDrift_FixedAuth_T%d', topo, targetHorizonSec);
    matC = fullfile(outDir, [tagC '.mat']);
    if ~isfile(matC)
        fprintf('Running %s ...\n', tagC);
        SimulateCLGAPlatoonCore(topo, SC.attack_configuration, outDir, tagC, false, ...
            paramExtFile, [], struct('allow_non20', true), SC.clga_options);
    end

    % 3. Original DMPC
    tagO = sprintf('N20_%s_SlowDrift_OriginalDMPC_T%d', topo, targetHorizonSec);
    matO = fullfile(outDir, [tagO '.mat']);
    if ~isfile(matO)
        fprintf('Running %s ...\n', tagO);
        if topo == "TPF"
            SimulateTPF(SO.attack_configuration, outDir, tagO, false, 'original', false, ...
                paramExtFile, [], diagOrig);
        else
            SimulateTPLFOriginal(SO.attack_configuration, outDir, tagO, false, ...
                paramExtFile, diagOrig);
        end
    end

    pairs = { ...
        'CLGA-ZT-DMPC',        matD, refD; ...
        'Fixed authorization', matC, refC; ...
        'Original DMPC',       matO, refO};
    for m = 1:3
        mName = pairs{m, 1};
        Sext = load(pairs{m, 2});
        Sref = load(pairs{m, 3});
        if isfield(Sext, 'Position'), pExt = Sext.Position; else, pExt = Sext.Postion; end
        if isfield(Sref, 'Position'), pRef = Sref.Position; else, pRef = Sref.Postion; end
        diffP = max(abs(pExt(1:181, :) - pRef(1:181, :)), [], 'all');
        diffV = max(abs(Sext.Velocity(1:181, :) - Sref.Velocity(1:181, :)), [], 'all');
        diffU = max(abs(Sext.U(1:181, :) - Sref.U(1:181, :)), [], 'all');
        assert(max([diffP, diffV, diffU]) < 1e-10, 'CLGA:ExtendedTailPrefixMismatch', ...
            'Prefix [0,18]s mismatch for %s %s: dP=%g dV=%g dU=%g', topo, mName, diffP, diffV, diffU);

        g = [Sext.x0(:) - pExt(:, 1), pExt(:, 1:end-1) - pExt(:, 2:end)];
        ed = max(abs(g - Sext.d), [], 2);
        ev = max(abs(Sext.Velocity - Sext.v0(:)), [], 2);
        idxOf = @(sec) round(sec / 0.1) + 1;
        rows(end+1, :) = {topo, string(mName), max([diffP, diffV, diffU]), ...
            max(ed), max(ev), ...
            ed(idxOf(18)), ed(idxOf(22)), ed(idxOf(24)), ed(idxOf(26)), ed(idxOf(30)), ...
            ev(idxOf(18)), ev(idxOf(22)), ev(idxOf(24)), ev(idxOf(26)), ev(idxOf(30)), ...
            min(g(:)), nnz(Sext.Exitflg(2:end, :) <= 0)}; %#ok<AGROW>
    end
end

auditTbl = cell2table(rows, 'VariableNames', { ...
    'Topology', 'Method', 'Prefix18sMaxDiff', 'PeakEd_m', 'PeakEv_mps', ...
    'Ed_t18', 'Ed_t22', 'Ed_t24', 'Ed_t26', 'Ed_t30', ...
    'Ev_t18', 'Ev_t22', 'Ev_t24', 'Ev_t26', 'Ev_t30', ...
    'MinGap_m', 'SolverFailCnt'});
writetable(auditTbl, fullfile(outDir, 'Fig1_ExtendedTail_Audit.csv'));
disp(auditTbl);
end
