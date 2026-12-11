% === GITHUB REPO FILE LOCATIONS (A3) ===
% INPUT  (selected in dialog): outputs/02_consistent_mesh_stls/
%         (T01_consistent_mesh.stl ... T27_consistent_mesh.stl from A2)
% OUTPUT (select this folder in the output dialog): outputs/03_displacement_csvs/
%            T01_nodes_and_displacement.csv ... T27_nodes_and_displacement.csv
%            stl_to_csv_manifest.csv
% NEXT   : A4 reads outputs/03_displacement_csvs/

function stlSequenceToDisplacementCSV(inputFolder, outputFolder)
%STLSEQUENCETODISPLACEMENTCSV Export a T1...T27 STL sequence to CSV files.
%
% For every timestep, this function writes a CSV containing:
%   NodeID, X, Y, Z, dX, dY, dZ
%
% dX, dY, and dZ are calculated as the coordinate difference from the
% current timestep to the next timestep:
%   dX = X(next) - X(current)
%   dY = Y(next) - Y(current)
%   dZ = Z(next) - Z(current)
%
% For T27, dX = dY = dZ = 0.
%
% Interactive use:
%   stlSequenceToDisplacementCSV
%
% MATLAB prompts for the input folder containing the STL sequence and for
% the output folder where the CSV files will be written.
%
% Programmatic use:
%   stlSequenceToDisplacementCSV( ...
%       "outputs/02_consistent_mesh_stls", ...
%       "outputs/03_displacement_csvs")
%
% Expected input naming
%   The folder must contain exactly one STL for every time index T1 to T27.
%   The file names only need to contain a recognizable token such as T1,
%   T01, T9, or T27. Examples:
%       T01_consistent_mesh.stl
%       T1.stl
%       sample_T09.stl
%       geometry-T27.stl
%
% Critical requirement
%   The STL sequence must already have identical node ordering and triangle
%   connectivity at every timestep, such as the output from
%   interpolateT1T9T27.m. STL software can sometimes reorder/deduplicate
%   vertices while importing/exporting. This function checks that the
%   read meshes have equal point counts and equal connectivity lists.
%
% Output naming
%   T01_nodes_and_displacement.csv through T27_nodes_and_displacement.csv
%
% CSV columns
%   NodeID - MATLAB point-row index (1-based)
%   X,Y,Z  - position at the current timestep
%   dX,dY,dZ - displacement from current timestep to next timestep

    if nargin < 1 || isempty(inputFolder)
        inputFolder = uigetdir(pwd, ...
            'Select the input folder containing T1 through T27 STL files');
        if isequal(inputFolder, 0)
            fprintf('Input-folder selection cancelled. No files were created.\n');
            return
        end
    end

    if nargin < 2 || isempty(outputFolder)
        outputFolder = uigetdir(pwd, ...
            'Select the output folder for node/displacement CSV files');
        if isequal(outputFolder, 0)
            fprintf('Output-folder selection cancelled. No files were created.\n');
            return
        end
    end

    inputFolder = string(inputFolder);
    outputFolder = string(outputFolder);

    if ~isfolder(inputFolder)
        error('Input folder does not exist: %s', inputFolder);
    end

    if ~isfolder(outputFolder)
        mkdir(outputFolder);
    end

    %% Find one STL file for every requested timestep.
    stlFiles = resolveTimeStepFiles(inputFolder, 27);

    %% Read all meshes before writing anything.
    % This permits structural verification throughout the full sequence.
    nTimeSteps = 27;
    pointsByTime = cell(nTimeSteps, 1);
    Fmaster = [];
    nNodes = [];

    for timeIndex = 1:nTimeSteps
        TR = stlread(stlFiles(timeIndex));
        V = TR.Points;
        F = TR.ConnectivityList;

        if timeIndex == 1
            Fmaster = F;
            nNodes = size(V, 1);
        else
            if size(V, 1) ~= nNodes
                error(['Node count mismatch at T%d. T1 contains %d nodes, ' ...
                       'but T%d contains %d nodes. The sequence does not ' ...
                       'have consistent node correspondence.'], ...
                       timeIndex, nNodes, timeIndex, size(V, 1));
            end

            if ~isequal(F, Fmaster)
                error(['Connectivity mismatch at T%d. The triangle list read ' ...
                       'from this STL is not identical to T1. Use the original ' ...
                       'MATLAB .mat sequence data if the STL reader has ' ...
                       'reordered or merged vertices.'], timeIndex);
            end
        end

        pointsByTime{timeIndex} = V;
    end

    fprintf('Verified %d STL files. Each contains %d nodes and %d triangles.\n', ...
        nTimeSteps, nNodes, size(Fmaster, 1));

    %% Build CSV tables and write them.
    nodeID = (1:nNodes)';

    for timeIndex = 1:nTimeSteps
        Vcurrent = pointsByTime{timeIndex};

        if timeIndex < nTimeSteps
            Vnext = pointsByTime{timeIndex + 1};
            displacement = Vnext - Vcurrent;
        else
            displacement = zeros(nNodes, 3);
        end

        outputTable = table( ...
            nodeID, ...
            Vcurrent(:, 1), Vcurrent(:, 2), Vcurrent(:, 3), ...
            displacement(:, 1), displacement(:, 2), displacement(:, 3), ...
            'VariableNames', {'NodeID', 'X', 'Y', 'Z', 'dX', 'dY', 'dZ'});

        csvFile = fullfile(outputFolder, ...
            sprintf('T%02d_nodes_and_displacement.csv', timeIndex));

        writetable(outputTable, csvFile);
    end

    %% Save a small manifest to document the file/time mapping.
    manifest = table((1:nTimeSteps)', stlFiles, ...
        'VariableNames', {'TimeStep', 'InputSTLFile'});
    writetable(manifest, fullfile(outputFolder, 'stl_to_csv_manifest.csv'));

    fprintf('\nCompleted successfully.\n');
    fprintf('Created %d CSV files in: %s\n', nTimeSteps, outputFolder);
    fprintf('T27 displacement values are all zero by design.\n');
end


function stlFiles = resolveTimeStepFiles(inputFolder, nTimeSteps)
%RESOLVETIMESTEPFILES Locate exactly one .stl file for T1...Tn.

    directoryListing = dir(fullfile(inputFolder, '*'));
    directoryListing = directoryListing(~[directoryListing.isdir]);

    names = string({directoryListing.name});
    lowerNames = lower(names);
    stlMask = endsWith(lowerNames, '.stl');

    names = names(stlMask);

    if isempty(names)
        error('No STL files were found in the input folder: %s', inputFolder);
    end

    stlFiles = strings(nTimeSteps, 1);

    for timeIndex = 1:nTimeSteps
        % Match T1 or T01 as a separate token, rather than matching T1 in T10.
        % The filename must contain T followed by optional zero(s), then the
        % time number, and then either end-of-name or a non-digit character.
        pattern = "(^|[^a-z0-9])t0*" + string(timeIndex) + "([^0-9]|$)";
        matchingNames = names(~cellfun('isempty', regexp(cellstr(lower(names)), ...
            char(pattern), 'once')));

        if isempty(matchingNames)
            error(['Could not find an STL file for T%d in: %s\n' ...
                   'Expected a filename containing T%d or T%02d, for example ' ...
                   'T%02d_consistent_mesh.stl.'], ...
                   timeIndex, inputFolder, timeIndex, timeIndex, timeIndex);
        end

        if numel(matchingNames) > 1
            error(['More than one STL file appears to match T%d:\n%s\n' ...
                   'Keep exactly one STL per timestep in the input folder, ' ...
                   'or rename files to make the timestep unambiguous.'], ...
                   timeIndex, strjoin(matchingNames, newline));
        end

        stlFiles(timeIndex) = fullfile(inputFolder, matchingNames);
    end
end
