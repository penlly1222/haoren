function [paramPath, meta] = BuildCLGA20VehParameters(outputDir)
% BuildCLGA20VehParameters Construct a documented N=20 heterogeneous platoon
% parameter file from the frozen 15-vehicle testbed (PlatoonParameter_15veh_T18.mat).
%
% Vehicles 1..15 are copied verbatim; vehicles 16..20 reuse vehicles 1..5
% cyclically, with explicit per-vehicle provenance mapping saved in the MAT
% file (per Section 6 requirements). The original 15-vehicle MAT is untouched.

expDir = fileparts(mfilename('fullpath'));
projectRoot = fileparts(expDir);
srcFile = fullfile(projectRoot, 'Parameters', 'PlatoonParameter_15veh_T18.mat');
assert(isfile(srcFile), 'CLGA20:MissingSourceParam', 'Source MAT not found: %s', srcFile);

if nargin < 1 || isempty(outputDir)
    outputDir = fullfile(projectRoot, 'results_clga_v25', 'platoon_20veh');
end
if ~exist(outputDir, 'dir')
    mkdir(outputDir);
end

P15 = load(srcFile);
assert(P15.Num_veh == 15, 'CLGA20:UnexpectedBaseSize', 'Expected 15-veh base parameter file.');

source_vehicle_map = [1:15, 1:5];
Num_veh = 20;
Num_step = P15.Num_step;
Tim_step = P15.Tim_step;
Time_sim = P15.Time_sim;
g = P15.g;
f = P15.f;
Eta = P15.Eta;
AccMin = P15.AccMin;
AccMax = P15.AccMax;
seed = P15.seed;

Mass = P15.Mass(source_vehicle_map);
R    = P15.R(source_vehicle_map);
Ca   = P15.Ca(source_vehicle_map);
Tao  = P15.Tao(source_vehicle_map);
Torquebound = P15.Torquebound(source_vehicle_map, :);

% Strict Section 6 shape assertions
assert(numel(Mass) == Num_veh && numel(R) == Num_veh && ...
       numel(Ca) == Num_veh && numel(Tao) == Num_veh && ...
       isequal(size(Torquebound), [Num_veh, 2]), ...
       'CLGA20:ShapeAssertionFailed', 'Constructed 20-veh parameter shapes are invalid.');

is_constructed_platoon = true;
source_parameter_file = string(srcFile);
vehicle_16_to_20_provenance = "cyclic_reuse_of_vehicles_1_to_5_from_PlatoonParameter_15veh_T18.mat";

paramPath = fullfile(outputDir, 'PlatoonParameter_20veh_T18_Constructed.mat');
if ~isfile(paramPath)
    tmpPath = [paramPath, '.', char(java.util.UUID.randomUUID()), '.tmp.mat'];
    save(tmpPath, 'Num_veh', 'Num_step', 'Tim_step', 'Time_sim', ...
        'Mass', 'R', 'g', 'f', 'Eta', 'Ca', 'Tao', 'Torquebound', 'AccMin', 'AccMax', 'seed', ...
        'is_constructed_platoon', 'source_parameter_file', 'source_vehicle_map', 'vehicle_16_to_20_provenance');
    if ~isfile(paramPath)
        movefile(tmpPath, paramPath, 'f');
    elseif isfile(tmpPath)
        delete(tmpPath);
    end
end

meta = struct( ...
    'paramPath', string(paramPath), ...
    'Num_veh', Num_veh, ...
    'is_constructed_platoon', is_constructed_platoon, ...
    'source_parameter_file', source_parameter_file, ...
    'source_vehicle_map', source_vehicle_map, ...
    'vehicle_16_to_20_provenance', vehicle_16_to_20_provenance);
end
