% === GITHUB REPO FILE LOCATIONS (A4) ===
% INPUT  (selected in dialogs or passed as arguments):
%    1. Source CSVs (mm): outputs/03_displacement_csvs/
%         T01_nodes_and_displacement.csv ... T27_nodes_and_displacement.csv
%    2. Fluent node file (m): data/Meters_Moving_Wall_Mesh_STL1.txt
% OUTPUT :
%    1. Converted CSVs (m): outputs/04a_converted_csvs_m/
%         T01_nodes_and_displacement_m.csv ... T27_nodes_and_displacement_m.csv
%    2. Mapped Fluent CSVs (m): outputs/04_mapped_fluent_csv/
%         Fluent_T01_mapped_displacement_m.csv ... Fluent_T27_mapped_displacement_m.csv
%         fluent_mapping_assignment_m.csv, fluent_mapping_summary_m.csv,
%         fluent_displacement_mapping_m.mat
%    3. Optional video (if exportVideo = true): Fluent_Mapped_Motion_T1_to_T27.mp4,
%         saved in the folder you choose (suggested: outputs/04_mapped_fluent_csv/)
% NEXT   : A5 reads outputs/04_mapped_fluent_csv/

function Mapping_Displacement_to_Fluent( ...
    displacementCSVFolder, fluentNodeFile, convertedCSVFolder, ...
    outputFolder, kNeighbors, power, ...
    playbackSpeed, exportVideo, outputVideoFolder)
%MAPPING_DISPLACEMENT_TO_FLUENT Convert source CSV data from mm to m, then
%map T1--T27 displacement fields onto fixed Fluent nodes in meters.
%
% Input source CSV sequence, originally in millimeters:
%   T01_nodes_and_displacement.csv
%   ...
%   T27_nodes_and_displacement.csv
%
% Required input CSV columns:
%   NodeID, X, Y, Z, dX, dY, dZ
%
% Fluent source-node file, already in meters:
%   nodenumber, x-coordinate, y-coordinate, z-coordinate
%   1, 2.406305232E-02,-7.034518902E-03,-2.437142671E-02
%
% Unit convention
%   - Input source displacement CSVs: millimeters.
%   - Converted source displacement CSVs: meters.
%   - Fluent coordinates: meters; they are never scaled or modified.
%   - Mapping and all mapped-output CSV values: meters.
%
% Interactive use:
%   Mapping_Displacement_to_Fluent
%
% Programmatic use:
%   Mapping_Displacement_to_Fluent( ...
%       "outputs/03_displacement_csvs", ...
%       "data/Meters_Moving_Wall_Mesh_STL1.txt", ...
%       "outputs/04a_converted_csvs_m", ...
%       "outputs/04_mapped_fluent_csv", ...
%       4, 2, 0.25, false, "")
%
% Inputs
%   displacementCSVFolder  Input folder containing source CSVs in mm.
%   fluentNodeFile         Fluent T1 coordinate text file in m.
%   convertedCSVFolder     Folder to receive converted source CSVs in m.
%   outputFolder           Folder to receive mapped Fluent CSVs in m.
%   kNeighbors             Number of nearest source nodes. Default: 4.
%   power                  Inverse-distance weighting exponent. Default: 2.
%   playbackSpeed          Seconds per animation time step. Default: 0.25.
%   exportVideo            false = display only; true = create MP4.
%   outputVideoFolder      Optional MP4 folder. Empty prompts for a folder.
%
% Output
%   Converted source CSVs in convertedCSVFolder:
%     T01_nodes_and_displacement_m.csv
%     ...
%     T27_nodes_and_displacement_m.csv
%
%   Mapped Fluent CSVs in outputFolder:
%     Fluent_T01_mapped_displacement_m.csv
%     ...
%     Fluent_T27_mapped_displacement_m.csv
%
%   Mapping audit/output files in outputFolder:
%     fluent_mapping_assignment_m.csv
%     fluent_mapping_summary_m.csv
%     fluent_displacement_mapping_m.mat
%
%   Optional video:
%     Fluent_Mapped_Motion_T1_to_T27.mp4

    %% Select inputs interactively where omitted
    if nargin < 1 || isempty(displacementCSVFolder)
        displacementCSVFolder = uigetdir( ...
            pwd, ...
            'Select source displacement CSV folder in millimeters');

        if isequal(displacementCSVFolder, 0)
            fprintf('Source-CSV folder selection cancelled.\n');
            return
        end
    end

    if nargin < 2 || isempty(fluentNodeFile)
        [fileName, folderName] = uigetfile( ...
            {'*.txt;*.csv;*.*', 'Fluent node files (*.txt, *.csv, *.*)'}, ...
            'Select the Fluent T1 nodal-coordinate file in meters');

        if isequal(fileName, 0)
            fprintf('Fluent-node-file selection cancelled.\n');
            return
        end

        fluentNodeFile = fullfile(folderName, fileName);
    end

    if nargin < 3 || isempty(convertedCSVFolder)
        convertedCSVFolder = uigetdir( ...
            pwd, ...
            'Select folder to save converted source displacement CSVs in meters');

        if isequal(convertedCSVFolder, 0)
            fprintf('Converted-source-CSV folder selection cancelled.\n');
            return
        end
    end

    if nargin < 4 || isempty(outputFolder)
        outputFolder = uigetdir( ...
            pwd, ...
            'Select output folder for mapped Fluent displacement CSVs in meters');

        if isequal(outputFolder, 0)
            fprintf('Mapped-output-folder selection cancelled.\n');
            return
        end
    end

    if nargin < 5 || isempty(kNeighbors)
        kNeighbors = 4;
    end

    if nargin < 6 || isempty(power)
        power = 2;
    end

    if nargin < 7 || isempty(playbackSpeed)
        playbackSpeed = 0.25;
    end

    if nargin < 8 || isempty(exportVideo)
        exportVideo = true;
    end

    if nargin < 9
        outputVideoFolder = "";
    end

    displacementCSVFolder = string(displacementCSVFolder);
    fluentNodeFile = string(fluentNodeFile);
    convertedCSVFolder = string(convertedCSVFolder);
    outputFolder = string(outputFolder);
    outputVideoFolder = string(outputVideoFolder);

    validateattributes(kNeighbors, {'numeric'}, ...
        {'scalar', 'integer', 'positive', 'finite'}, ...
        mfilename, 'kNeighbors');

    validateattributes(power, {'numeric'}, ...
        {'scalar', 'positive', 'finite'}, ...
        mfilename, 'power');

    validateattributes(playbackSpeed, {'numeric'}, ...
        {'scalar', 'finite', 'positive'}, ...
        mfilename, 'playbackSpeed');

    validateattributes(exportVideo, {'logical', 'numeric'}, ...
        {'scalar'}, ...
        mfilename, 'exportVideo');

    exportVideo = logical(exportVideo);

    if ~isfolder(displacementCSVFolder)
        error('Source displacement CSV folder does not exist:\n%s', ...
            displacementCSVFolder);
    end

    if ~isfile(fluentNodeFile)
        error('Fluent node file does not exist:\n%s', fluentNodeFile);
    end

    if ~isfolder(convertedCSVFolder)
        mkdir(convertedCSVFolder);
    end

    if ~isfolder(outputFolder)
        mkdir(outputFolder);
    end

    %% Unit conversion constant: millimeters to meters
    mmToM = 1e-3;

    %% Read Fluent nodes without changing their units
    [fluentNodeID, fluentXYZ_T1] = readFluentNodeFile(fluentNodeFile);

    nFluentNodes = numel(fluentNodeID);

    fprintf('Read %d Fluent nodes. Fluent coordinates remain in meters.\n', ...
        nFluentNodes);

    %% Read source CSVs in millimeters, convert, and save converted copies
    nTimeSteps = 27;

    [sourceNodeID, sourceXYZ, sourceStepDisplacement] = ...
        readConvertAndWriteSourceCSVSequence( ...
            displacementCSVFolder, ...
            convertedCSVFolder, ...
            nTimeSteps, ...
            mmToM);

    nSourceNodes = numel(sourceNodeID);

    if kNeighbors > nSourceNodes
        error(['kNeighbors (%d) cannot exceed the number of source nodes ' ...
               '(%d).'], kNeighbors, nSourceNodes);
    end

    %% Coordinate-range validation in meters
    sourceBoundsMin = min(sourceXYZ(:, :, 1), [], 1);
    sourceBoundsMax = max(sourceXYZ(:, :, 1), [], 1);

    fluentBoundsMin = min(fluentXYZ_T1, [], 1);
    fluentBoundsMax = max(fluentXYZ_T1, [], 1);

    sourceSpan = sourceBoundsMax - sourceBoundsMin;
    fluentSpan = fluentBoundsMax - fluentBoundsMin;

    fprintf('\nT1 converted source-node bounds in meters:\n');
    fprintf('  X: [% .9g, % .9g]\n', sourceBoundsMin(1), sourceBoundsMax(1));
    fprintf('  Y: [% .9g, % .9g]\n', sourceBoundsMin(2), sourceBoundsMax(2));
    fprintf('  Z: [% .9g, % .9g]\n', sourceBoundsMin(3), sourceBoundsMax(3));

    fprintf('\nFluent-node bounds in meters:\n');
    fprintf('  X: [% .9g, % .9g]\n', fluentBoundsMin(1), fluentBoundsMax(1));
    fprintf('  Y: [% .9g, % .9g]\n', fluentBoundsMin(2), fluentBoundsMax(2));
    fprintf('  Z: [% .9g, % .9g]\n', fluentBoundsMin(3), fluentBoundsMax(3));

    relativeSpanDifference = norm(sourceSpan - fluentSpan) / ...
        max(norm(sourceSpan), eps);

    if relativeSpanDifference > 0.20
        warning(['The T1 Fluent and converted-source coordinate spans differ ' ...
                 'by %.1f%%. Confirm that both have the same orientation and ' ...
                 'T1 reference position before using mapped displacements.'], ...
                 100 * relativeSpanDifference);
    end

    %% Establish one fixed T1 source-to-Fluent mapping in meters
    sourceXYZ_T1 = sourceXYZ(:, :, 1);

    [nearestSourceIndex, nearestDistance] = knnsearch( ...
        sourceXYZ_T1, ...
        fluentXYZ_T1, ...
        'K', kNeighbors);

    distanceTolerance = max(1e-14, 1e-12 * max(sourceSpan));

    mappingWeights = zeros(nFluentNodes, kNeighbors);

    for fluentIndex = 1:nFluentNodes
        localDistances = nearestDistance(fluentIndex, :);

        exactMatchMask = localDistances <= distanceTolerance;

        if any(exactMatchMask)
            nExact = sum(exactMatchMask);
            mappingWeights(fluentIndex, exactMatchMask) = 1 / nExact;
        else
            inverseDistance = 1 ./ (localDistances .^ power);
            mappingWeights(fluentIndex, :) = ...
                inverseDistance ./ sum(inverseDistance);
        end
    end

    closestDistance = nearestDistance(:, 1);

    fprintf('\nMapping summary in meters:\n');
    fprintf('  Fluent nodes: %d\n', nFluentNodes);
    fprintf('  Source displacement nodes: %d\n', nSourceNodes);
    fprintf('  Neighbors per Fluent node: %d\n', kNeighbors);
    fprintf('  Nearest-distance min/mean/max: %.9g / %.9g / %.9g m\n', ...
        min(closestDistance), mean(closestDistance), max(closestDistance));

    %% Build cumulative source displacement relative to T1 in meters
    sourceCumulativeDisplacement = zeros(nSourceNodes, 3, nTimeSteps);

    for timeIndex = 2:nTimeSteps
        sourceCumulativeDisplacement(:, :, timeIndex) = ...
            sourceCumulativeDisplacement(:, :, timeIndex - 1) + ...
            sourceStepDisplacement(:, :, timeIndex - 1);
    end

    %% Map to Fluent nodes and write 27 mapped CSVs in meters
    fluentPositions = zeros(nFluentNodes, 3, nTimeSteps);

    for timeIndex = 1:nTimeSteps
        mappedStepDisplacement = interpolateVectorField( ...
            sourceStepDisplacement(:, :, timeIndex), ...
            nearestSourceIndex, ...
            mappingWeights);

        mappedCumulativeDisplacement = interpolateVectorField( ...
            sourceCumulativeDisplacement(:, :, timeIndex), ...
            nearestSourceIndex, ...
            mappingWeights);

        fluentXYZ_Current = fluentXYZ_T1 + mappedCumulativeDisplacement;

        fluentPositions(:, :, timeIndex) = fluentXYZ_Current;

        outputTable = table( ...
            fluentNodeID, ...
            fluentXYZ_T1(:, 1), ...
            fluentXYZ_T1(:, 2), ...
            fluentXYZ_T1(:, 3), ...
            mappedStepDisplacement(:, 1), ...
            mappedStepDisplacement(:, 2), ...
            mappedStepDisplacement(:, 3), ...
            mappedCumulativeDisplacement(:, 1), ...
            mappedCumulativeDisplacement(:, 2), ...
            mappedCumulativeDisplacement(:, 3), ...
            fluentXYZ_Current(:, 1), ...
            fluentXYZ_Current(:, 2), ...
            fluentXYZ_Current(:, 3), ...
            closestDistance, ...
            'VariableNames', { ...
                'FluentNodeID', ...
                'X_T1_m', 'Y_T1_m', 'Z_T1_m', ...
                'dX_step_m', 'dY_step_m', 'dZ_step_m', ...
                'dX_cumulative_m', 'dY_cumulative_m', 'dZ_cumulative_m', ...
                'X_current_m', 'Y_current_m', 'Z_current_m', ...
                'NearestSourceDistance_m'});

        outputFile = fullfile(outputFolder, ...
            sprintf('Fluent_T%02d_mapped_displacement_m.csv', timeIndex));

        writetable(outputTable, outputFile);
    end

    %% Save mapping assignment audit
    assignmentTable = table( ...
        fluentNodeID, ...
        nearestSourceIndex(:, 1), ...
        sourceNodeID(nearestSourceIndex(:, 1)), ...
        closestDistance, ...
        mappingWeights(:, 1), ...
        'VariableNames', { ...
            'FluentNodeID', ...
            'NearestSourceRowIndex', ...
            'NearestSourceNodeID', ...
            'NearestSourceDistance_m', ...
            'NearestSourceWeight'});

    writetable(assignmentTable, ...
        fullfile(outputFolder, 'fluent_mapping_assignment_m.csv'));

    %% Save mapping-quality summary
    coordinateUnit = "m";

    summaryTable = table( ...
        nFluentNodes, ...
        nSourceNodes, ...
        kNeighbors, ...
        power, ...
        coordinateUnit, ...
        min(closestDistance), ...
        mean(closestDistance), ...
        median(closestDistance), ...
        max(closestDistance), ...
        'VariableNames', { ...
            'NumberOfFluentNodes', ...
            'NumberOfSourceNodes', ...
            'KNeighbors', ...
            'InverseDistancePower', ...
            'CoordinateUnit', ...
            'MinimumNearestDistance_m', ...
            'MeanNearestDistance_m', ...
            'MedianNearestDistance_m', ...
            'MaximumNearestDistance_m'});

    writetable(summaryTable, ...
        fullfile(outputFolder, 'fluent_mapping_summary_m.csv'));

    %% Save full mapping data for reproducibility
    sourceInputCoordinateUnit = "mm";
    sourceConvertedCoordinateUnit = "m";
    fluentCoordinateUnit = "m";

    save(fullfile(outputFolder, 'fluent_displacement_mapping_m.mat'), ...
        'fluentNodeID', ...
        'fluentXYZ_T1', ...
        'sourceNodeID', ...
        'nearestSourceIndex', ...
        'nearestDistance', ...
        'mappingWeights', ...
        'closestDistance', ...
        'kNeighbors', ...
        'power', ...
        'sourceBoundsMin', ...
        'sourceBoundsMax', ...
        'fluentBoundsMin', ...
        'fluentBoundsMax', ...
        'mmToM', ...
        'sourceInputCoordinateUnit', ...
        'sourceConvertedCoordinateUnit', ...
        'fluentCoordinateUnit', ...
        '-v7.3');

    fprintf('\nCompleted successfully.\n');
    fprintf('Converted %d source displacement CSV files from mm to m.\n', ...
        nTimeSteps);
    fprintf('Converted-source folder: %s\n', convertedCSVFolder);
    fprintf('Created %d mapped Fluent-node CSV files in meters.\n', ...
        nTimeSteps);
    fprintf('Mapped-output folder: %s\n', outputFolder);

    %% Animate mapped Fluent-node motion, retaining meter coordinates
    animateFluentNodeMotion( ...
        fluentPositions, ...
        playbackSpeed, ...
        exportVideo, ...
        outputVideoFolder, ...
        outputFolder);
end


function [sourceNodeID, sourceXYZ, sourceStepDisplacement] = ...
    readConvertAndWriteSourceCSVSequence( ...
        inputFolder, convertedFolder, nTimeSteps, mmToM)
%READCONVERTANDWRITESOURCECSVSEQUENCE Read source CSVs in mm, convert all
%coordinates and displacement values to m, write converted copies, and
%return the converted values.

    requiredColumns = {'NodeID', 'X', 'Y', 'Z', 'dX', 'dY', 'dZ'};

    sourceNodeID = [];
    sourceXYZ = [];
    sourceStepDisplacement = [];

    for timeIndex = 1:nTimeSteps
        inputFile = fullfile(inputFolder, ...
            sprintf('T%02d_nodes_and_displacement.csv', timeIndex));

        if ~isfile(inputFile)
            error('Required source CSV file was not found:\n%s', inputFile);
        end

        inputTable = readtable(inputFile);

        if ~all(ismember(requiredColumns, inputTable.Properties.VariableNames))
            error(['Source CSV does not contain all required columns:\n%s\n\n' ...
                   'Required: %s'], ...
                   inputFile, strjoin(requiredColumns, ', '));
        end

        currentNodeID = inputTable.NodeID;

        currentXYZ_mm = [ ...
            inputTable.X, ...
            inputTable.Y, ...
            inputTable.Z];

        currentStepDisplacement_mm = [ ...
            inputTable.dX, ...
            inputTable.dY, ...
            inputTable.dZ];

        if any(~isfinite(currentXYZ_mm), 'all') || ...
                any(~isfinite(currentStepDisplacement_mm), 'all')
            error('Non-finite coordinate/displacement value in:\n%s', inputFile);
        end

        currentXYZ_m = currentXYZ_mm * mmToM;
        currentStepDisplacement_m = currentStepDisplacement_mm * mmToM;

        if timeIndex == 1
            sourceNodeID = currentNodeID;

            nSourceNodes = numel(sourceNodeID);

            sourceXYZ = zeros(nSourceNodes, 3, nTimeSteps);
            sourceStepDisplacement = zeros(nSourceNodes, 3, nTimeSteps);

        else
            if numel(currentNodeID) ~= nSourceNodes
                error('Node count changed in source CSV for T%d.', timeIndex);
            end

            if ~isequal(currentNodeID, sourceNodeID)
                error(['Source NodeID order changed in the CSV for T%d. ' ...
                       'The sequence does not preserve node correspondence.'], ...
                       timeIndex);
            end
        end

        sourceXYZ(:, :, timeIndex) = currentXYZ_m;
        sourceStepDisplacement(:, :, timeIndex) = currentStepDisplacement_m;

        convertedTable = table( ...
            currentNodeID, ...
            currentXYZ_m(:, 1), ...
            currentXYZ_m(:, 2), ...
            currentXYZ_m(:, 3), ...
            currentStepDisplacement_m(:, 1), ...
            currentStepDisplacement_m(:, 2), ...
            currentStepDisplacement_m(:, 3), ...
            'VariableNames', { ...
                'NodeID', ...
                'X_m', 'Y_m', 'Z_m', ...
                'dX_m', 'dY_m', 'dZ_m'});

        convertedFile = fullfile(convertedFolder, ...
            sprintf('T%02d_nodes_and_displacement_m.csv', timeIndex));

        writetable(convertedTable, convertedFile);
    end

    %% Validate source-displacement consistency after conversion
    tolerance = 1e-11;

    if max(abs(sourceStepDisplacement(:, :, nTimeSteps)), [], 'all') > tolerance
        warning(['T27 converted displacement is not all zero. The mapping will ' ...
                 'retain the supplied T27 step values, but they do not define ' ...
                 'a later time point.']);
    end

    for timeIndex = 1:(nTimeSteps - 1)
        expectedStepDisplacement = sourceXYZ(:, :, timeIndex + 1) - ...
                                   sourceXYZ(:, :, timeIndex);

        maximumDifference = max(abs( ...
            sourceStepDisplacement(:, :, timeIndex) - ...
            expectedStepDisplacement), [], 'all');

        if maximumDifference > tolerance
            warning(['Converted source T%d dX/dY/dZ differs from converted ' ...
                     'T%d coordinates minus T%d coordinates. Maximum ' ...
                     'difference: %.3g m'], ...
                     timeIndex, timeIndex + 1, timeIndex, maximumDifference);
        end
    end
end


function animateFluentNodeMotion(positions, playbackSpeed, ...
    exportVideo, outputVideoFolder, defaultFolder)
%ANIMATEFLUENTNODEMOTION Animate mapped Fluent nodes in meters.
%
% positions: [nNodes x 3 x nTimeSteps], with coordinates in meters.

    nNodes = size(positions, 1);
    nTimeSteps = size(positions, 3);

    %% Set fixed coordinate limits over the complete sequence
    allCoordinates = reshape(permute(positions, [1 3 2]), [], 3);

    xyzMin = min(allCoordinates, [], 1);
    xyzMax = max(allCoordinates, [], 1);
    xyzRange = xyzMax - xyzMin;

    padding = max(0.05 * max(xyzRange), eps);

    xLimits = [xyzMin(1) - padding, xyzMax(1) + padding];
    yLimits = [xyzMin(2) - padding, xyzMax(2) + padding];
    zLimits = [xyzMin(3) - padding, xyzMax(3) + padding];

    %% Optional MP4 setup
    saveVideo = false;

    if exportVideo
        if strlength(outputVideoFolder) == 0
            outputVideoFolder = uigetdir( ...
                defaultFolder, ...
                'Select folder to save Fluent_Mapped_Motion_T1_to_T27.mp4');

            if isequal(outputVideoFolder, 0)
                warning([ ...
                    'Video-folder selection cancelled. ' ...
                    'Animation will display without video export.']);

                outputVideoFolder = "";
            end

            outputVideoFolder = string(outputVideoFolder);
        end

        if strlength(outputVideoFolder) > 0
            if ~isfolder(outputVideoFolder)
                mkdir(outputVideoFolder);
            end

            videoPath = fullfile( ...
                outputVideoFolder, ...
                'Fluent_Mapped_Motion_T1_to_T27.mp4');

            videoObj = VideoWriter(videoPath, 'MPEG-4');
            videoObj.FrameRate = max(1, round(1 / playbackSpeed));

            open(videoObj);

            saveVideo = true;
        end
    end

    %% Figure 1: animation of mapped Fluent node positions
    animationFigure = figure( ...
        'Name', 'Mapped Fluent Node Motion Animation: T1 to T27', ...
        'Color', 'k', ...
        'Position', [100 100 900 700]);

    animationAxes = axes(animationFigure);

    initialXYZ = positions(:, :, 1);

    pointPlot = scatter3( ...
        animationAxes, ...
        initialXYZ(:, 1), ...
        initialXYZ(:, 2), ...
        initialXYZ(:, 3), ...
        12, ...
        'filled', ...
        'MarkerFaceColor', [0.20 0.55 0.85], ...
        'MarkerFaceAlpha', 0.80, ...
        'MarkerEdgeColor', 'none');

    axis(animationAxes, 'equal');

    xlim(animationAxes, xLimits);
    ylim(animationAxes, yLimits);
    zlim(animationAxes, zLimits);

    grid(animationAxes, 'on');

    xlabel(animationAxes, 'X (m)');
    ylabel(animationAxes, 'Y (m)');
    zlabel(animationAxes, 'Z (m)');

    view(animationAxes, 3);
    rotate3d(animationAxes, 'on');

    for timeIndex = 1:nTimeSteps
        currentXYZ = positions(:, :, timeIndex);

        progress = (timeIndex - 1) / max(nTimeSteps - 1, 1);

        pointColor = ...
            (1 - progress) * [0.20 0.55 0.85] + ...
            progress * [0.90 0.35 0.20];

        set(pointPlot, ...
            'XData', currentXYZ(:, 1), ...
            'YData', currentXYZ(:, 2), ...
            'ZData', currentXYZ(:, 3), ...
            'MarkerFaceColor', pointColor);

        title(animationAxes, sprintf( ...
            'Mapped Fluent Node Points — T%d of T%d (%d Nodes)', ...
            timeIndex, nTimeSteps, nNodes));

        drawnow;

        if saveVideo
            frame = getframe(animationFigure);
            writeVideo(videoObj, frame);
        end

        pause(playbackSpeed);
    end

    if saveVideo
        close(videoObj);
        fprintf('Video saved as:\n%s\n', videoPath);
    end

    %% Figure 2: T1, T9, T27 overlay
    overlayTimes = [1 9 27];

    overlayColors = [ ...
        0.20 0.55 0.85;
        0.40 0.70 0.25;
        0.90 0.35 0.20];

    figure( ...
        'Name', 'Mapped Fluent Node Overlay: T1, T9, T27', ...
        'Color', 'k');

    overlayAxes = axes;
    hold(overlayAxes, 'on');

    for k = 1:numel(overlayTimes)
        timeIndex = overlayTimes(k);

        scatter3( ...
            overlayAxes, ...
            positions(:, 1, timeIndex), ...
            positions(:, 2, timeIndex), ...
            positions(:, 3, timeIndex), ...
            10, ...
            'filled', ...
            'MarkerFaceColor', overlayColors(k, :), ...
            'MarkerFaceAlpha', 0.35, ...
            'MarkerEdgeColor', 'none');
    end

    axis(overlayAxes, 'equal');

    xlim(overlayAxes, xLimits);
    ylim(overlayAxes, yLimits);
    zlim(overlayAxes, zLimits);

    grid(overlayAxes, 'on');

    xlabel(overlayAxes, 'X (m)');
    ylabel(overlayAxes, 'Y (m)');
    zlabel(overlayAxes, 'Z (m)');

    view(overlayAxes, 3);
    rotate3d(overlayAxes, 'on');

    title(overlayAxes, 'Mapped Fluent Node Overlay: T1, T9, and T27');

    legend(overlayAxes, {'T1', 'T9', 'T27'}, 'Location', 'best');

    %% Figure 3: separate scatter plots for T1, T9, T27
    figure( ...
        'Name', 'Mapped Fluent Node Scatter Plots: T1, T9, T27', ...
        'Color', 'k');

    tiledlayout(1, numel(overlayTimes), ...
        'Padding', 'compact', ...
        'TileSpacing', 'compact');

    for k = 1:numel(overlayTimes)
        timeIndex = overlayTimes(k);
        currentXYZ = positions(:, :, timeIndex);

        progress = (timeIndex - 1) / max(nTimeSteps - 1, 1);

        pointColor = ...
            (1 - progress) * [0.20 0.55 0.85] + ...
            progress * [0.90 0.35 0.20];

        nexttile;

        scatter3( ...
            currentXYZ(:, 1), ...
            currentXYZ(:, 2), ...
            currentXYZ(:, 3), ...
            12, ...
            'filled', ...
            'MarkerFaceColor', pointColor, ...
            'MarkerFaceAlpha', 0.75, ...
            'MarkerEdgeColor', 'none');

        axis equal;

        xlim(xLimits);
        ylim(yLimits);
        zlim(zLimits);

        grid on;

        xlabel('X (m)');
        ylabel('Y (m)');
        zlabel('Z (m)');

        view(3);
        rotate3d on;

        title(sprintf('Fluent Node Locations at T%d', timeIndex));
    end

    fprintf('Animated %d mapped Fluent nodes across T1 through T%d.\n', ...
        nNodes, nTimeSteps);
end


function [fluentNodeID, fluentXYZ] = readFluentNodeFile(fileName)
%READFLUENTNODEFILE Read Fluent-style node coordinates without unit scaling.
%
% The coordinates remain in the unit stored in the file, which for this
% workflow is meters.

    fileText = fileread(fileName);
    fileLines = regexp(fileText, '\r\n|\n|\r', 'split');

    data = nan(numel(fileLines), 4);
    isDataLine = false(numel(fileLines), 1);

    for lineIndex = 1:numel(fileLines)
        currentLine = strtrim(fileLines{lineIndex});

        if isempty(currentLine)
            continue
        end

        lineValues = sscanf(strrep(currentLine, ',', ' '), '%f').';

        if numel(lineValues) >= 4
            data(lineIndex, :) = lineValues(1:4);
            isDataLine(lineIndex) = true;
        end
    end

    data = data(isDataLine, :);

    if isempty(data)
        error('Could not find numeric node-coordinate rows in:\n%s', fileName);
    end

    fluentNodeID = data(:, 1);
    fluentXYZ = data(:, 2:4);

    if any(~isfinite(fluentNodeID)) || any(~isfinite(fluentXYZ), 'all')
        error('The Fluent node file contains non-finite node IDs or coordinates.');
    end

    if numel(unique(fluentNodeID)) ~= numel(fluentNodeID)
        error('The Fluent node file contains duplicate node IDs.');
    end

    fprintf('Read %d Fluent nodes from: %s\n', ...
        numel(fluentNodeID), fileName);
end


function mappedVector = interpolateVectorField( ...
    sourceVector, neighborIndices, weights)
%INTERPOLATEVECTORFIELD Map an N-by-3 source vector field to target nodes.

    nTargetNodes = size(neighborIndices, 1);
    mappedVector = zeros(nTargetNodes, 3);

    for coordinateIndex = 1:3
        neighborValues = reshape( ...
            sourceVector(neighborIndices(:), coordinateIndex), ...
            size(neighborIndices));

        mappedVector(:, coordinateIndex) = sum( ...
            weights .* neighborValues, 2);
    end
end