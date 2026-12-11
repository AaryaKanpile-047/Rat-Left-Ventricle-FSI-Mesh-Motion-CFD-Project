% === GITHUB REPO FILE LOCATIONS (A5) ===
% INPUT  : outputs/04_mapped_fluent_csv/
%            Fluent_T01_mapped_displacement_m.csv ... Fluent_T27_mapped_displacement_m.csv
% OUTPUT : outputs/04_mapped_fluent_csv/scaled_displacement_trajectory_matrix_01to27.dat
%          (28 rows x 3903 columns: 1 node-ID header row + T01-T27; 1301 nodes)
% SUBSTITUTE TRAJECTORY MATRIX (kept in case the UDF does not work with the A5 output):
%            outputs/04_mapped_fluent_csv/Trajectory_Matrix_RBF_Substitute_T01_to_T27.dat
%            Same layout as the A5 output. (Not written by A5; stored alongside it.)
% ACKNOWLEDGMENT: the substitute trajectory matrix Trajectory_Matrix_RBF_Substitute_T01_to_T27.dat
% and the code that generated it are owned by M.D. Ajwad Mohimin,
% PhD Student, Biomedical Department, Texas A&M University (TAMU).
% NEXT   : the trajectory matrix is read by 06_fluent_udf/Move_By_File_Membrane.c
%          as Trajectory_Matrix.dat in the Fluent working directory.

%% User settings

scriptDir = fileparts(mfilename('fullpath'));
repoRoot  = fileparts(scriptDir);   % repository root folder
% INPUT  -> <repo>/outputs/04_mapped_fluent_csv/Fluent_T01..T27_mapped_displacement_m.csv
% OUTPUT -> same folder: scaled_displacement_trajectory_matrix_01to27.dat
% SUBSTITUTE (backup) matrix kept in the same folder: Trajectory_Matrix_RBF_Substitute_T01_to_T27.dat
dataFolder = fullfile(repoRoot, 'outputs', '04_mapped_fluent_csv');

% Mapped Fluent output filenames are expected to follow:
% Fluent_T01_mapped_displacement_m.csv
% ...
% Fluent_T27_mapped_displacement_m.csv
filePattern = fullfile(dataFolder, 'Fluent_T*_mapped_displacement_m.csv');

%% List all matching CSV files and sort them

files = dir(filePattern);

% Sort filenames so that T01, T02, ..., T27 are processed in order.
[~, idx] = sort({files.name});
files = files(idx);

numTimesteps = numel(files);

if numTimesteps ~= 27
    warning('Found %d files, not 27. Check folder and pattern.', ...
        numTimesteps);
end

if numTimesteps == 0
    error('No mapped Fluent CSV files were found using:\n%s', filePattern);
end

%% Read first file to determine number of Fluent nodes

firstFile = fullfile(files(1).folder, files(1).name);
T = readtable(firstFile);

% Read mapped Fluent current-position columns in meters.
x = T.X_current_m;
y = T.Y_current_m;
z = T.Z_current_m;

numNodes = numel(x);

%% Preallocate trajectory matrix
%
% Rows = timesteps.
% Columns = x1,y1,z1,x2,y2,z2,...,xn,yn,zn.
% Coordinate values are in meters.

trajectory = zeros(numTimesteps, 3 * numNodes);

%% Fill trajectory matrix

for t = 1:numTimesteps

    thisFile = fullfile(files(t).folder, files(t).name);
    T = readtable(thisFile);

    % Read mapped Fluent current positions in meters.
    x = T.X_current_m;
    y = T.Y_current_m;
    z = T.Z_current_m;

    % Check every timestep has the same number of Fluent nodes.
    if numel(x) ~= numNodes
        error('File %s has %d nodes, expected %d.', ...
            files(t).name, numel(x), numNodes);
    end

    % Build one row:
    % x1,y1,z1,x2,y2,z2,...,xn,yn,zn
    row = zeros(1, 3 * numNodes);

    for j = 1:numNodes
        idxBase = 3 * (j - 1);

        row(idxBase + 1) = x(j);
        row(idxBase + 2) = y(j);
        row(idxBase + 3) = z(j);
    end

    trajectory(t, :) = row;
end

%% Create numeric header row:
%
% 1,1,1,2,2,2,...,numNodes,numNodes,numNodes
%
% This assumes FluentNodeID values are sequential from 1 to numNodes,
% as in your Fluent coordinate file.

nodeHeader = repelem(1:numNodes, 3);

%% Combine header and trajectory
%
% First row = node ID header.
% Remaining rows = positions for T1 through T27.

outputMatrix = [nodeHeader; trajectory];

%% Save output as a space-delimited DAT file

datFile = fullfile( ...
    dataFolder, ...
    'scaled_displacement_trajectory_matrix_01to27.dat');

writematrix(outputMatrix, datFile, 'Delimiter', ' ');

disp(['Trajectory matrix saved to: ', char(datFile)]);

disp([ ...
    'Matrix size (including header row): ', ...
    num2str(size(outputMatrix, 1)), ...
    ' x ', ...
    num2str(size(outputMatrix, 2))]);

disp('Coordinate units in the DAT file are meters.');