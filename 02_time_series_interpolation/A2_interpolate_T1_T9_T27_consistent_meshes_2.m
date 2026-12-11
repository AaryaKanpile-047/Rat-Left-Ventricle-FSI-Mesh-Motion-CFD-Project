% === GITHUB REPO FILE LOCATIONS (A2) ===
% INPUT  (selected in dialogs): data/reconstructed_stl/T1.stl, T9.stl, T27.stl
%         (full LV STLs reconstructed in 3-matic from the A1 output)
% OUTPUT (select this folder in the output dialog): outputs/02_consistent_mesh_stls/
%            T01_consistent_mesh.stl ... T27_consistent_mesh.stl
%            mesh_sequence_T1_to_T27.mat
%            centered_source_T1.stl, centered_source_T9.stl, centered_source_T27.stl
% NEXT   : A3 reads outputs/02_consistent_mesh_stls/

function interpolateT1T9T27(stlT1, stlT9, stlT27, outputFolder, sphereLevel)
%INTERPOLATET1T9T27 Create T1...T27 STL meshes with one shared mesh layout.
%
% Coordinate reference:
%   1. Each source STL is centered using its vertex centroid.
%   2. The maximum-X plane of the centered T1 source mesh is used as the
%      shared reference plane.
%   3. All three source meshes are translated equally in X so that:
%
%          max(X of centered T1) = 0
%
%      Consequently, the T1 maximum-X plane is the plane X = 0 in every
%      output mesh. The other source meshes retain their relative position
%      with respect to this shared T1-based reference.
%
% Interactive use:
%   interpolateT1T9T27
%
% MATLAB opens dialogs to select source STL files for T1, T9, and T27,
% then prompts for a destination folder.
%
% Programmatic use:
%   interpolateT1T9T27("T1.stl", "T9.stl", "T27.stl", ...
%       "T1_to_T27_output", 4)
%
% Output
%   - T01_consistent_mesh.stl through T27_consistent_mesh.stl
%   - mesh_sequence_T1_to_T27.mat
%   - centered_source_T1.stl, centered_source_T9.stl,
%     centered_source_T27.stl
%
% The .mat file is the authoritative mesh-sequence data. It contains:
%   Fmaster                 One connectivity list, reused at every time point
%   Vall                    Node coordinate history, [nNodes, 3, 27]
%   unitDirections          Shared template node directions
%   sourceCentroids         Original vertex-centroid translations removed
%   xReferencePlane         Maximum X of T1 after centroid centering
%   referenceTranslation    [xReferencePlane, 0, 0] shifted from all meshes
%
% Node identity convention
%   Node i is always row i in Vall(:,:,timeIndex).
%   Triangle j is always row j in Fmaster.
%   Every generated mesh uses triangulation(Fmaster, Vall(:,:,timeIndex)).
%
% Important
%   This function does NOT rotate/register the input meshes. Ensure T1, T9,
%   and T27 have consistent orientation before running. The radial
%   reconstruction assumes closed, approximately star-shaped surfaces
%   relative to the ray origin used internally.

    %% Select input STL files if none were supplied
    if nargin < 1 || isempty(stlT1)
        stlT1 = selectSTL('Select source STL for T1');
        if isempty(stlT1)
            return
        end
    end

    if nargin < 2 || isempty(stlT9)
        stlT9 = selectSTL('Select source STL for T9');
        if isempty(stlT9)
            return
        end
    end

    if nargin < 3 || isempty(stlT27)
        stlT27 = selectSTL('Select source STL for T27');
        if isempty(stlT27)
            return
        end
    end

    %% Select output folder if none was supplied
    if nargin < 4 || isempty(outputFolder)
        outputFolder = uigetdir(pwd, ...
            'Select a folder for T1 through T27 output meshes');

        if isequal(outputFolder, 0)
            fprintf('Output-folder selection cancelled. No files were created.\n');
            return
        end
    end

    %% Set default common-template resolution
    if nargin < 5 || isempty(sphereLevel)
        sphereLevel = 4;
    end

    validateattributes(sphereLevel, {'numeric'}, ...
        {'scalar', 'finite', 'nonnegative', 'integer'}, ...
        mfilename, 'sphereLevel');

    stlT1 = string(stlT1);
    stlT9 = string(stlT9);
    stlT27 = string(stlT27);
    outputFolder = string(outputFolder);

    mustExist(stlT1, 'T1');
    mustExist(stlT9, 'T9');
    mustExist(stlT27, 'T27');

    if ~isfolder(outputFolder)
        mkdir(outputFolder);
    end

    %% Read and center the three source STL meshes
    [F1, V1centered, centroid1] = readAndCenterSTL(stlT1);
    [F9, V9centered, centroid9] = readAndCenterSTL(stlT9);
    [F27, V27centered, centroid27] = readAndCenterSTL(stlT27);

    sourceCentroids = [centroid1; centroid9; centroid27];

    %% Shift all meshes using the T1 maximum-X plane as the reference
    %
    % Before this translation, T1 is centered around X = 0. Its highest-X
    % point lies at xReferencePlane. Translating all three meshes by
    % -xReferencePlane in X makes the T1 maximum-X plane become X = 0.
    xReferencePlane = max(V1centered(:, 1));
    referenceTranslation = [xReferencePlane, 0, 0];

    V1referenced = V1centered - referenceTranslation;
    V9referenced = V9centered - referenceTranslation;
    V27referenced = V27centered - referenceTranslation;

    fprintf(['T1 maximum-X reference plane before translation: X = %.9g\n' ...
             'All source meshes translated by [%.9g, 0, 0].\n' ...
             'T1 maximum-X reference plane after translation: X = %.9g\n'], ...
             xReferencePlane, xReferencePlane, max(V1referenced(:, 1)));

    %% Save centered-and-reference-shifted source meshes
    %
    % These preserve the original source connectivity, but use the final
    % T1 maximum-X-plane coordinate reference.
    stlwrite(triangulation(F1, V1referenced), ...
        fullfile(outputFolder, 'centered_source_T1.stl'));

    stlwrite(triangulation(F9, V9referenced), ...
        fullfile(outputFolder, 'centered_source_T9.stl'));

    stlwrite(triangulation(F27, V27referenced), ...
        fullfile(outputFolder, 'centered_source_T27.stl'));

    %% Build one master template for the full T1--T27 sequence
    %
    % Important: ray casting is performed in centroid-centered coordinates,
    % not after reference translation. This keeps the ray origin inside the
    % geometry for a more robust radial reconstruction. The final global
    % reference shift is applied to every reconstructed time point later.
    [Fmaster, unitDirections] = makeIcosphere(sphereLevel);
    unitDirections = unitDirections ./ vecnorm(unitDirections, 2, 2);

    fprintf('Master template: %d nodes, %d triangles.\n', ...
        size(unitDirections, 1), size(Fmaster, 1));

    %% Reconstruct T1, T9, and T27 using shared node positions/connectivity
    fprintf('Sampling T1 using %d shared ray directions...\n', ...
        size(unitDirections, 1));
    r1 = rayMeshRadius(V1centered, F1, unitDirections);

    fprintf('Sampling T9 using %d shared ray directions...\n', ...
        size(unitDirections, 1));
    r9 = rayMeshRadius(V9centered, F9, unitDirections);

    fprintf('Sampling T27 using %d shared ray directions...\n', ...
        size(unitDirections, 1));
    r27 = rayMeshRadius(V27centered, F27, unitDirections);

    validAll = isfinite(r1) & isfinite(r9) & isfinite(r27);

    if ~any(validAll)
        error(['No common ray directions intersected all three input surfaces. ' ...
               'Check that the meshes are closed and suitable for radial interpolation.']);
    end

    if ~all(validAll)
        warning(['Some rays did not intersect every source mesh. Missing samples ' ...
                 'are filled from the nearest direction that intersected all ' ...
                 'three meshes. Inspect the output carefully.']);

        r1 = fillMissingRadii(r1, unitDirections, validAll);
        r9 = fillMissingRadii(r9, unitDirections, validAll);
        r27 = fillMissingRadii(r27, unitDirections, validAll);
    end

    %% Reconstructed endpoints in centroid-centered internal coordinates
    V_T1_internal = unitDirections .* r1;
    V_T9_internal = unitDirections .* r9;
    V_T27_internal = unitDirections .* r27;

    %% Apply the T1 maximum-X reference translation to reconstructed endpoints
    V_T1 = V_T1_internal - referenceTranslation;
    V_T9 = V_T9_internal - referenceTranslation;
    V_T27 = V_T27_internal - referenceTranslation;

    %% Create all 27 coordinate sets using the same node order and faces
    nNodes = size(unitDirections, 1);
    Vall = zeros(nNodes, 3, 27);

    % T1 to T9: eight equal intervals. T9 appears only once.
    for timeIndex = 1:9
        alpha = (timeIndex - 1) / (9 - 1);
        Vall(:, :, timeIndex) = (1 - alpha) * V_T1 + alpha * V_T9;
    end

    % T9 to T27: eighteen equal intervals. T9 is retained at index 9.
    for timeIndex = 10:27
        alpha = (timeIndex - 9) / (27 - 9);
        Vall(:, :, timeIndex) = (1 - alpha) * V_T9 + alpha * V_T27;
    end

    %% Verify shared connectivity and write all STL files
    for timeIndex = 1:27
        TRout = triangulation(Fmaster, Vall(:, :, timeIndex));

        assert(isequal(TRout.ConnectivityList, Fmaster), ...
            'Connectivity changed unexpectedly at T%d.', timeIndex);

        assert(size(TRout.Points, 1) == nNodes, ...
            'Node count changed unexpectedly at T%d.', timeIndex);

        stlwrite(TRout, fullfile(outputFolder, ...
            sprintf('T%02d_consistent_mesh.stl', timeIndex)));
    end

    %% Save authoritative node, connectivity, and reference data
    save(fullfile(outputFolder, 'mesh_sequence_T1_to_T27.mat'), ...
        'Fmaster', ...
        'Vall', ...
        'unitDirections', ...
        'sphereLevel', ...
        'sourceCentroids', ...
        'xReferencePlane', ...
        'referenceTranslation', ...
        'stlT1', ...
        'stlT9', ...
        'stlT27', ...
        '-v7.3');

    %% Figure 1: source meshes after centering and T1-plane referencing
    figure( ...
        'Name', 'Source STL Files Referenced to T1 Maximum-X Plane', ...
        'Color', 'k');

    tiledlayout(1, 3, 'Padding', 'compact', 'TileSpacing', 'compact');

    plotMesh( ...
        triangulation(F1, V1referenced), ...
        [0.20 0.55 0.85], ...
        'Source T1: maximum-X plane at X = 0');

    plotMesh( ...
        triangulation(F9, V9referenced), ...
        [0.45 0.70 0.30], ...
        'Source T9: T1-plane reference');

    plotMesh( ...
        triangulation(F27, V27referenced), ...
        [0.90 0.35 0.20], ...
        'Source T27: T1-plane reference');

    %% Figure 2: all master-template output meshes
    nColumns = 6;
    nRows = ceil(27 / nColumns);

    figure( ...
        'Name', 'Consistent Mesh Sequence: T1 through T27', ...
        'Color', 'k');

    tiledlayout(nRows, nColumns, 'Padding', 'compact', 'TileSpacing', 'compact');

    for timeIndex = 1:27
        nexttile;

        if timeIndex <= 9
            fraction = (timeIndex - 1) / 8;

            faceColor = ...
                (1 - fraction) * [0.20 0.55 0.85] + ...
                fraction * [0.45 0.70 0.30];
        else
            fraction = (timeIndex - 9) / 18;

            faceColor = ...
                (1 - fraction) * [0.45 0.70 0.30] + ...
                fraction * [0.90 0.35 0.20];
        end

        trisurf(triangulation(Fmaster, Vall(:, :, timeIndex)), ...
            'FaceColor', faceColor, ...
            'EdgeColor', 'none', ...
            'FaceAlpha', 0.90);

        axis equal off;
        view(3);
        camlight headlight;
        lighting gouraud;

        title(sprintf('T%d', timeIndex));
    end

    fprintf('\nCompleted successfully.\n');
    fprintf('Created 27 STL files with %d nodes and %d triangles each.\n', ...
        nNodes, size(Fmaster, 1));
    fprintf('All MATLAB meshes use the same node order and connectivity.\n');
    fprintf('Final reference: T1 maximum-X plane is X = 0.\n');
    fprintf('Authoritative ID/connectivity data saved in: %s\n', ...
        fullfile(outputFolder, 'mesh_sequence_T1_to_T27.mat'));
    fprintf('Output folder: %s\n', outputFolder);
end


function selectedFile = selectSTL(dialogTitle)
%SELECTSTL Open a file picker for one STL file.

    [fileName, folderName] = uigetfile( ...
        {'*.stl', 'STL files (*.stl)'}, ...
        dialogTitle);

    if isequal(fileName, 0)
        fprintf('File selection cancelled. No files were created.\n');
        selectedFile = "";
        return
    end

    selectedFile = fullfile(folderName, fileName);
end


function mustExist(fileName, label)
%MUSTEXIST Confirm that the requested input file exists.

    if ~isfile(fileName)
        error('%s STL file was not found: %s', label, fileName);
    end
end


function [F, Vcentered, centroid] = readAndCenterSTL(fileName)
%READANDCENTERSTL Read an STL and translate its vertex centroid to origin.

    TR = stlread(fileName);

    F = TR.ConnectivityList;
    V = TR.Points;

    centroid = mean(V, 1);
    Vcentered = V - centroid;
end


function plotMesh(TR, colorValue, plotTitle)
%PLOTMESH Add one source mesh to the current tiled layout.

    nexttile;

    trisurf(TR, ...
        'FaceColor', colorValue, ...
        'EdgeColor', 'none', ...
        'FaceAlpha', 0.85);

    hold on;

    % This marker is the original centroid-based origin before the final
    % T1-plane reference shift. It will appear at X = -xReferencePlane.
    plot3(0, 0, 0, 'r.', 'MarkerSize', 22);

    axis equal off;
    view(3);
    camlight headlight;
    lighting gouraud;

    title(plotTitle);
end


function radii = rayMeshRadius(V, F, directions)
%RAYMESHRADIUS Find nearest positive origin-ray intersections using the
%Moller-Trumbore ray-triangle intersection algorithm.

    nRays = size(directions, 1);
    nTriangles = size(F, 1);

    radii = nan(nRays, 1);

    v0 = V(F(:, 1), :);
    v1 = V(F(:, 2), :);
    v2 = V(F(:, 3), :);

    edge1 = v1 - v0;
    edge2 = v2 - v0;

    tolerance = 1e-10;
    rayBlockSize = 250;

    for firstRay = 1:rayBlockSize:nRays
        lastRay = min(firstRay + rayBlockSize - 1, nRays);

        rayIndices = firstRay:lastRay;
        blockDirections = directions(rayIndices, :);
        blockRadii = inf(numel(rayIndices), 1);

        for r = 1:numel(rayIndices)
            direction = blockDirections(r, :);

            h = cross(repmat(direction, nTriangles, 1), edge2, 2);
            a = sum(edge1 .* h, 2);

            validA = abs(a) > tolerance;

            f = zeros(nTriangles, 1);
            f(validA) = 1 ./ a(validA);

            s = -v0;
            u = f .* sum(s .* h, 2);

            q = cross(s, edge1, 2);
            v = f .* sum(repmat(direction, nTriangles, 1) .* q, 2);

            t = f .* sum(edge2 .* q, 2);

            isHit = validA & ...
                    u >= -tolerance & ...
                    u <= 1 + tolerance & ...
                    v >= -tolerance & ...
                    (u + v) <= 1 + tolerance & ...
                    t > tolerance;

            if any(isHit)
                blockRadii(r) = min(t(isHit));
            end
        end

        radii(rayIndices) = blockRadii;
    end

    radii(~isfinite(radii)) = nan;
end


function radiiFilled = fillMissingRadii(radii, directions, validMask)
%FILLMISSINGRADII Fill missing radial samples with nearest valid-direction
%values on the unit sphere.

    radiiFilled = radii;

    validDirections = directions(validMask, :);
    validRadii = radii(validMask);

    missingIndices = find(~validMask);

    for k = 1:numel(missingIndices)
        idx = missingIndices(k);

        [~, nearestIndex] = max(validDirections * directions(idx, :)');

        radiiFilled(idx) = validRadii(nearestIndex);
    end
end


function [F, V] = makeIcosphere(subdivisionLevel)
%MAKEICOSPHERE Create a triangular unit icosphere template.

    phi = (1 + sqrt(5)) / 2;

    V = [ ...
        -1,  phi,  0;
         1,  phi,  0;
        -1, -phi,  0;
         1, -phi,  0;
         0, -1,  phi;
         0,  1,  phi;
         0, -1, -phi;
         0,  1, -phi;
         phi,  0, -1;
         phi,  0,  1;
        -phi,  0, -1;
        -phi,  0,  1];

    F = [ ...
         1, 12,  6;
         1,  6,  2;
         1,  2,  8;
         1,  8, 11;
         1, 11, 12;
         2,  6, 10;
         6, 12,  5;
        12, 11,  3;
        11,  8,  7;
         8,  2,  9;
         4, 10,  5;
         4,  5,  3;
         4,  3,  7;
         4,  7,  9;
         4,  9, 10;
         5, 10,  6;
         3,  5, 12;
         7,  3, 11;
         9,  7,  8;
        10,  9,  2];

    V = V ./ vecnorm(V, 2, 2);

    for level = 1:subdivisionLevel
        edgeMap = containers.Map( ...
            'KeyType', 'char', ...
            'ValueType', 'double');

        newFaces = zeros(4 * size(F, 1), 3);
        faceCounter = 1;

        for i = 1:size(F, 1)
            a = F(i, 1);
            b = F(i, 2);
            c = F(i, 3);

            ab = midpointIndex(a, b);
            bc = midpointIndex(b, c);
            ca = midpointIndex(c, a);

            newFaces(faceCounter, :) = [a, ab, ca];
            newFaces(faceCounter + 1, :) = [b, bc, ab];
            newFaces(faceCounter + 2, :) = [c, ca, bc];
            newFaces(faceCounter + 3, :) = [ab, bc, ca];

            faceCounter = faceCounter + 4;
        end

        F = newFaces;
    end

    function midpoint = midpointIndex(i, j)
        key = sprintf('%d_%d', min(i, j), max(i, j));

        if isKey(edgeMap, key)
            midpoint = edgeMap(key);
            return
        end

        midpointPosition = (V(i, :) + V(j, :)) / 2;
        midpointPosition = midpointPosition / norm(midpointPosition);

        V(end + 1, :) = midpointPosition;

        midpoint = size(V, 1);

        edgeMap(key) = midpoint;
    end
end