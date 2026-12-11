% === GITHUB REPO FILE LOCATIONS (A1) ===
% INPUT  : data/T27_Segmentation/Segmentation_Segment_1.stl
%          (3D Slicer slice STL. For T1 and T9, run again with the matching
%           data/T1_Segmentation/ or data/T9_Segmentation/ file.)
% OUTPUT : outputs/01_ellipse_normalized/T27/
%            Normalized_Segment01_Ellipses.stl
%            Normalized_Segment01_Ellipses_Smoothed.stl
%            Normalized_Segment01_Ellipses.csv
%            original_vs_normalized_ellipses.png
% NEXT   : load the smoothed STL in 3-matic (Wrap); save the reconstructed
%          STLs as data/reconstructed_stl/T1.stl, T9.stl, T27.stl (input to A2).
% Paths are relative to the repository root (this script sits one folder down).

%% normalize_stl_slices_to_ellipses.m
% Read a 3-D Slicer STL segmentation, voxelize it, and convert every
% nonempty top-view 2-D slice into a fitted-orientation ellipse.
%
% The output ellipse has up to 10 percent less area than the original
% voxelized slice. Each output ellipse remains centered at the centroid
% of its own original slice.
%
% Requirements:
%   - Image Processing Toolbox: regionprops, bwareafilt, padarray,
%     imgaussfilt
%   - MATLAB stlread and stlwrite
%   - The inpolyhedron function for STL voxelization
%   - The STL must be a closed/watertight triangular surface.
%
% Output:
%   - A normalized STL mesh
%   - A smoothed normalized STL mesh
%   - A CSV of slice measurements
%   - A PNG 2-D comparison figure
%   - A separate smoothed 3-D visualization figure
%
% NOTE:
% voxelSize must use the same physical unit as the STL coordinates,
% normally millimeters for STL files exported from 3D Slicer.

clear; clc; close all;

%% ========================= USER SETTINGS ==============================

% Full path to the input STL segmentation file exported from 3D Slicer.
scriptDir = fileparts(mfilename('fullpath'));
repoRoot  = fileparts(scriptDir);   % repository root folder
% INPUT  -> <repo>/data/T27_Segmentation/Segmentation_Segment_1.stl
inputFile = fullfile(repoRoot, 'data', 'T27_Segmentation', 'Segmentation_Segment_1.stl');

% Folder in which all output files will be created.
% OUTPUT -> <repo>/outputs/01_ellipse_normalized/T27/
outputFolder = fullfile(repoRoot, 'outputs', '01_ellipse_normalized', 'T27');

% Output filenames.
outputStlName         = 'Normalized_Segment01_Ellipses.stl';
outputSmoothedStlName = 'Normalized_Segment01_Ellipses_Smoothed.stl';
outputCsvName         = 'Normalized_Segment01_Ellipses.csv';
outputFigureName      = 'original_vs_normalized_ellipses.png';

% -----------------------------------------------------------------------
% VOXELIZATION SETTINGS
%
% Voxel size in the physical coordinate unit of the STL, normally mm.
% Smaller values give smoother, more accurate voxelized slices but require
% substantially more memory and time.
% -----------------------------------------------------------------------
voxelSize = 1.0;

% Extra blank voxel border around the STL bounding box before voxelization.
stlBorderVoxels = 2;

% -----------------------------------------------------------------------
% ELLIPSE NORMALIZATION SETTINGS
% -----------------------------------------------------------------------

% Keep only the largest object in each slice.
keepLargestObject = true;

% Maximum allowed ellipse-area decrease.
% 0.10 means each output ellipse targets 90% of its source slice area.
areaTolerance = 0.10;

% Extra background voxels on EVERY in-plane edge after voxelization.
% This prevents generated ellipses from being clipped at grid boundaries.
paddingPixels = 64;

% Slice number to display. [] selects the middle nonempty slice.
showSlice = [];

% -----------------------------------------------------------------------
% TOP-VIEW ORIENTATION SETTING
%
% The voxelized STL grid starts as:
% V(row = Y, column = X, slice = Z).
%
% Use 3 for XY planes, which is normally the appropriate top-view plane
% for an STL exported from 3D Slicer.
% -----------------------------------------------------------------------
topViewDimension = 2;

% -----------------------------------------------------------------------
% NORMALIZED ELLIPSE EDGE-SMOOTHING SETTINGS
%
% Gaussian standard deviation in voxels. Larger values smooth edges more,
% but also alter the boundary more strongly.
% -----------------------------------------------------------------------
edgeSmoothingSigma = 9;

% Threshold used after Gaussian smoothing to return to a binary mask.
% Use 0.50 initially. Decrease slightly, such as 0.45, if smoothing
% makes the ellipse visually too small.
edgeSmoothingThreshold = 0.1;

%% ======================================================================

validateattributes(voxelSize, {'numeric'}, ...
    {'scalar', 'real', 'finite', 'positive'});

validateattributes(stlBorderVoxels, {'numeric'}, ...
    {'scalar', 'integer', '>=', 0});

validateattributes(areaTolerance, {'numeric'}, ...
    {'scalar', 'real', '>=', 0, '<=', 0.10});

validateattributes(paddingPixels, {'numeric'}, ...
    {'scalar', 'integer', '>=', 0});

validateattributes(topViewDimension, {'numeric'}, ...
    {'scalar', 'integer', '>=', 1, '<=', 3});

validateattributes(edgeSmoothingSigma, {'numeric'}, ...
    {'scalar', 'real', 'finite', 'positive'});

validateattributes(edgeSmoothingThreshold, {'numeric'}, ...
    {'scalar', 'real', '>', 0, '<', 1});

%% Check input and output locations

if ~exist(inputFile, 'file')
    error('Input STL file was not found:\n%s', inputFile);
end

if ~exist(outputFolder, 'dir')
    mkdir(outputFolder);
end

outputStlFile = fullfile(outputFolder, outputStlName);
outputSmoothedStlFile = fullfile(outputFolder, outputSmoothedStlName);
outputCsvFile = fullfile(outputFolder, outputCsvName);
outputFigureFile = fullfile(outputFolder, outputFigureName);

%% Read STL mesh

TR = stlread(inputFile);

vertices = TR.Points;
faces = TR.ConnectivityList;

if isempty(vertices) || isempty(faces)
    error('The STL file did not contain valid mesh vertices and faces.');
end

fprintf('Loaded STL mesh: %d vertices, %d triangular faces\n', ...
    size(vertices, 1), size(faces, 1));

%% Create physical voxel grid surrounding the STL

minXYZ = min(vertices, [], 1);
maxXYZ = max(vertices, [], 1);

borderPhysical = stlBorderVoxels * voxelSize;

xCoordinates = (minXYZ(1) - borderPhysical):voxelSize:(maxXYZ(1) + borderPhysical);
yCoordinates = (minXYZ(2) - borderPhysical):voxelSize:(maxXYZ(2) + borderPhysical);
zCoordinates = (minXYZ(3) - borderPhysical):voxelSize:(maxXYZ(3) + borderPhysical);

nCols = numel(xCoordinates);
nRows = numel(yCoordinates);
nSlices = numel(zCoordinates);

fprintf('Voxelized STL grid: %d rows x %d columns x %d slices\n', ...
    nRows, nCols, nSlices);

%% Voxelize STL surface

[Xgrid, Ygrid, Zgrid] = meshgrid( ...
    xCoordinates, yCoordinates, zCoordinates);

queryPoints = [Xgrid(:), Ygrid(:), Zgrid(:)];

try
    insideMesh = inpolyhedron(faces, vertices, queryPoints);
catch ME
    error([ ...
        'STL voxelization requires the inpolyhedron function, which was not found ' ...
        'or could not process this mesh.\n\n' ...
        'Install inpolyhedron from MATLAB File Exchange, then rerun.\n\n' ...
        'Original error:\n%s'], ME.message);
end

% Rows correspond to Y, columns correspond to X, pages correspond to Z.
V = reshape(insideMesh, nRows, nCols, nSlices);

clear Xgrid Ygrid Zgrid queryPoints insideMesh;

if ~any(V(:))
    error('Voxelization produced no interior voxels. Verify the STL is closed/watertight.');
end

%% Reorient so top-view slices are V(:,:,k)

switch topViewDimension

    case 1
        orientationOrder = [2 3 1];
        V = permute(V, orientationOrder);

    case 2
        orientationOrder = [1 3 2];
        V = permute(V, orientationOrder);

    case 3
        orientationOrder = [1 2 3];

    otherwise
        error('topViewDimension must be 1, 2, or 3.');

end

% Voxel spacing in the processing dimension order.
originalVoxelSpacing = [voxelSize voxelSize voxelSize];
voxelSpacing = originalVoxelSpacing(orientationOrder);

[nRowsOriginal, nColsOriginal, nSlices] = size(V);

fprintf('Processing orientation: topViewDimension = %d\n', ...
    topViewDimension);

fprintf('Original processing volume: %d rows x %d columns x %d slices\n', ...
    nRowsOriginal, nColsOriginal, nSlices);

%% Pad each top-view slice with zero-valued background

V = padarray(V, [paddingPixels paddingPixels 0], 0, 'both');

[nRows, nCols, nSlices] = size(V);

fprintf('Padded processing volume: %d rows x %d columns x %d slices\n', ...
    nRows, nCols, nSlices);

fprintf('Added %d background voxels to each edge of every top-view slice.\n', ...
    paddingPixels);

%% Create binary foreground mask

BWoriginal = logical(V);

% Preallocate normalized ellipse volume.
BWellipse = false(nRows, nCols, nSlices);

% Store measurements for every slice.
sliceNumber             = (1:nSlices).';
originalAreaPixels      = nan(nSlices, 1);
targetEllipseAreaPixels = nan(nSlices, 1);
actualEllipseAreaPixels = nan(nSlices, 1);
centroidX               = nan(nSlices, 1);
centroidY               = nan(nSlices, 1);
semiMajorAxisPixels     = nan(nSlices, 1);
semiMinorAxisPixels     = nan(nSlices, 1);
orientationDegrees      = nan(nSlices, 1);

emptySliceNumbers = [];

[X, Y] = meshgrid(1:nCols, 1:nRows);

%% Process every voxelized STL slice

for k = 1:nSlices

    currentMask = BWoriginal(:, :, k);

    if keepLargestObject && any(currentMask(:))
        currentMask = bwareafilt(currentMask, 1);
    end

    BWoriginal(:, :, k) = currentMask;

    if ~any(currentMask(:))
        emptySliceNumbers(end + 1) = k;
        continue;
    end

    props = regionprops(currentMask, ...
        'Area', ...
        'Centroid', ...
        'MajorAxisLength', ...
        'MinorAxisLength', ...
        'Orientation');

    Aoriginal = props.Area;

    % Use this slice's own centroid as its ellipse center.
    centerX = props.Centroid(1);
    centerY = props.Centroid(2);

    % Target output area is 10% less when areaTolerance = 0.10.
    Atarget = Aoriginal * (1 - areaTolerance);

    % Convert full axis lengths reported by regionprops to semi-axis values.
    aOriginal = props.MajorAxisLength / 2;
    bOriginal = props.MinorAxisLength / 2;

    % Preserve fitted aspect ratio while scaling to target area.
    scaleFactor = sqrt(Atarget / (pi * aOriginal * bOriginal));

    semiMajorAxis = aOriginal * scaleFactor;
    semiMinorAxis = bOriginal * scaleFactor;

    theta = props.Orientation * pi / 180;

    % Use the individual slice centroid, not a common center.
    Xrot =  (X - centerX) * cos(theta) + ...
            (Y - centerY) * sin(theta);

    Yrot = -(X - centerX) * sin(theta) + ...
            (Y - centerY) * cos(theta);

    ellipseMask = (Xrot.^2 / semiMajorAxis^2) + ...
                  (Yrot.^2 / semiMinorAxis^2) <= 1;

    BWellipse(:, :, k) = ellipseMask;

    originalAreaPixels(k) = Aoriginal;
    targetEllipseAreaPixels(k) = Atarget;
    actualEllipseAreaPixels(k) = nnz(ellipseMask);
    centroidX(k) = centerX;
    centroidY(k) = centerY;
    semiMajorAxisPixels(k) = semiMajorAxis;
    semiMinorAxisPixels(k) = semiMinorAxis;
    orientationDegrees(k) = props.Orientation;

end

%% Smooth normalized ellipse edges slice by slice
%
% This does not modify BWoriginal or BWellipse. It creates a separate
% smoothed normalized volume for its own visualization and STL output.

BWellipseSmoothed = false(nRows, nCols, nSlices);

for k = 1:nSlices

    if ~any(BWellipse(:, :, k), 'all')
        continue;
    end

    % Smooth only the binary ellipse slice, then threshold back to a mask.
    smoothedSlice = imgaussfilt( ...
        double(BWellipse(:, :, k)), ...
        edgeSmoothingSigma);

    BWellipseSmoothed(:, :, k) = ...
        smoothedSlice >= edgeSmoothingThreshold;

end

%% Report processed planes

nonEmptySlices = find(~isnan(originalAreaPixels));

if isempty(nonEmptySlices)
    error('No nonempty slices were found after STL voxelization.');
end

fprintf('Number of top-view planes processed: %d\n', nSlices);
fprintf('Number of nonempty voxelized planes: %d\n', numel(nonEmptySlices));
fprintf('Number of empty background planes: %d\n', numel(emptySliceNumbers));

fprintf('First nonempty slice: %d\n', nonEmptySlices(1));
fprintf('Last nonempty slice: %d\n', nonEmptySlices(end));

%% Save measurements to CSV

sliceMeasurements = table( ...
    sliceNumber, ...
    originalAreaPixels, ...
    targetEllipseAreaPixels, ...
    actualEllipseAreaPixels, ...
    centroidX, ...
    centroidY, ...
    semiMajorAxisPixels, ...
    semiMinorAxisPixels, ...
    orientationDegrees, ...
    'VariableNames', { ...
    'Slice', ...
    'OriginalArea_pixels', ...
    'TargetEllipseArea_pixels', ...
    'ActualEllipseArea_pixels', ...
    'CentroidX_pixels', ...
    'CentroidY_pixels', ...
    'SemiMajorAxis_pixels', ...
    'SemiMinorAxis_pixels', ...
    'Orientation_degrees'});

writetable(sliceMeasurements, outputCsvFile);

fprintf('Measurement CSV written to:\n%s\n', outputCsvFile);

%% Convert ellipse volume back to STL coordinates and write normalized STL

% Remove padding before converting the normalized binary volume to mesh.
BWellipseUnpadded = BWellipse( ...
    paddingPixels + 1 : paddingPixels + nRowsOriginal, ...
    paddingPixels + 1 : paddingPixels + nColsOriginal, ...
    :);

% Restore original voxel-grid orientation.
BWellipseToWrite = ipermute(BWellipseUnpadded, orientationOrder);

% Build surface using the physical STL-grid coordinates.
[Xwrite, Ywrite, Zwrite] = meshgrid( ...
    xCoordinates, yCoordinates, zCoordinates);

normalizedSurface = isosurface( ...
    Xwrite, Ywrite, Zwrite, BWellipseToWrite, 0.5);

if isempty(normalizedSurface.vertices)
    error('No surface was generated from the normalized ellipse volume.');
end

TRnormalized = triangulation( ...
    normalizedSurface.faces, normalizedSurface.vertices);

try
    stlwrite(TRnormalized, outputStlFile);
    fprintf('Normalized STL written to:\n%s\n', outputStlFile);
catch ME
    warning([ ...
        'The normalized mesh was generated but could not be written with stlwrite.\n' ...
        'Error message:\n%s\n' ...
        'The mesh is available as TRnormalized in the MATLAB workspace.'], ...
        ME.message);
end

%% Convert smoothed ellipse volume back to STL coordinates and write smoothed STL
%
% This is the only added output section. It uses BWellipseSmoothed rather
% than BWellipse, removes the same padding, restores the original grid
% orientation, and writes the resulting mesh to a second STL file.

BWellipseSmoothedUnpadded = BWellipseSmoothed( ...
    paddingPixels + 1 : paddingPixels + nRowsOriginal, ...
    paddingPixels + 1 : paddingPixels + nColsOriginal, ...
    :);

BWellipseSmoothedToWrite = ipermute( ...
    BWellipseSmoothedUnpadded, orientationOrder);

smoothedNormalizedSurface = isosurface( ...
    Xwrite, Ywrite, Zwrite, BWellipseSmoothedToWrite, 0.5);

if isempty(smoothedNormalizedSurface.vertices)
    error('No surface was generated from the smoothed normalized ellipse volume.');
end

TRnormalizedSmoothed = triangulation( ...
    smoothedNormalizedSurface.faces, ...
    smoothedNormalizedSurface.vertices);

try
    stlwrite(TRnormalizedSmoothed, outputSmoothedStlFile);
    fprintf('Smoothed normalized STL written to:\n%s\n', ...
        outputSmoothedStlFile);
catch ME
    warning([ ...
        'The smoothed normalized mesh was generated but could not be written ' ...
        'with stlwrite.\nError message:\n%s\nThe mesh is available as ' ...
        'TRnormalizedSmoothed in the MATLAB workspace.'], ...
        ME.message);
end

clear Xwrite Ywrite Zwrite;

%% Select a nonempty slice to display

if isempty(showSlice)
    showSlice = nonEmptySlices(round(numel(nonEmptySlices) / 2));
end

if showSlice < 1 || showSlice > nSlices || showSlice ~= floor(showSlice)
    error('showSlice must be an integer between 1 and %d.', nSlices);
end

if isnan(originalAreaPixels(showSlice))
    error(['Selected showSlice %d is empty. Choose a nonempty slice between ' ...
        '%d and %d, or leave showSlice = [].'], ...
        showSlice, nonEmptySlices(1), nonEmptySlices(end));
end

%% Display original and normalized 2-D slices

fig2D = figure( ...
    'Color', 'k', ...
    'Name', 'Original and Slice-wise Ellipse-Normalized STL');

tiledlayout(1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

nexttile;

imagesc(BWoriginal(:, :, showSlice));
axis image ij off;

colormap(gca, [0 0 0; 1 1 1]);
caxis([0 1]);

set(gca, 'Color', 'k', 'XColor', 'w', 'YColor', 'w');

title(sprintf('Original STL top-view slice %d', showSlice), ...
    'Color', 'w');

hold on;

plot(centroidX(showSlice), centroidY(showSlice), ...
    'r+', 'MarkerSize', 12, 'LineWidth', 2);

hold off;

nexttile;

imagesc(BWellipse(:, :, showSlice));
axis image ij off;

colormap(gca, [0 0 0; 1 1 1]);
caxis([0 1]);

set(gca, 'Color', 'k', 'XColor', 'w', 'YColor', 'w');

title(sprintf('Centroid-centered ellipse, slice %d', showSlice), ...
    'Color', 'w');

hold on;

plot(centroidX(showSlice), centroidY(showSlice), ...
    'r+', 'MarkerSize', 12, 'LineWidth', 2);

hold off;

sgtitle(sprintf( ...
    'STL-based ellipse normalization, area decrease = %.0f%%', ...
    100 * areaTolerance), ...
    'Color', 'w');

saveas(fig2D, outputFigureFile);

fprintf('2-D comparison image written to:\n%s\n', outputFigureFile);

%% Build physical coordinates for padded 3-D visualization

xPhysical = ((0:nCols-1) - paddingPixels) * voxelSpacing(2) + xCoordinates(1);
yPhysical = ((0:nRows-1) - paddingPixels) * voxelSpacing(1) + yCoordinates(1);
zPhysical =  (0:nSlices-1) * voxelSpacing(3) + zCoordinates(1);

[Xphysical, Yphysical, Zphysical] = meshgrid( ...
    xPhysical, yPhysical, zPhysical);

%% Display voxelized original STL in a separate rotatable 3-D figure

figOriginal3D = figure( ...
    'Color', 'k', ...
    'Name', 'Voxelized Original STL Volume');

axOriginal3D = axes( ...
    'Parent', figOriginal3D, ...
    'Color', 'k', ...
    'XColor', 'w', ...
    'YColor', 'w', ...
    'ZColor', 'w');

originalSurface = isosurface( ...
    Xphysical, Yphysical, Zphysical, BWoriginal, 0.5);

pOriginal = patch( ...
    'Parent', axOriginal3D, ...
    'Faces', originalSurface.faces, ...
    'Vertices', originalSurface.vertices);

set(pOriginal, ...
    'FaceColor', [0.20 0.55 0.30], ...
    'EdgeColor', 'none', ...
    'FaceAlpha', 0.90);

axis(axOriginal3D, 'equal');
axis(axOriginal3D, 'tight');
axis(axOriginal3D, 'vis3d');

set(axOriginal3D, ...
    'GridColor', [0.55 0.55 0.55], ...
    'GridAlpha', 0.35);

grid(axOriginal3D, 'on');
box(axOriginal3D, 'on');

xlabel(axOriginal3D, 'X (STL units)', 'Color', 'w');
ylabel(axOriginal3D, 'Y (STL units)', 'Color', 'w');
zlabel(axOriginal3D, 'Z (STL units)', 'Color', 'w');

title(axOriginal3D, ...
    'Original STL After Voxelization', ...
    'Color', 'w');

view(axOriginal3D, 3);
camlight(axOriginal3D, 'headlight');
lighting(axOriginal3D, 'gouraud');

rotate3d(figOriginal3D, 'on');

%% Display normalized ellipse STL volume in a separate rotatable 3-D figure

figNormalized3D = figure( ...
    'Color', 'k', ...
    'Name', 'Ellipse-Normalized STL Volume');

axNormalized3D = axes( ...
    'Parent', figNormalized3D, ...
    'Color', 'k', ...
    'XColor', 'w', ...
    'YColor', 'w', ...
    'ZColor', 'w');

ellipseSurface = isosurface( ...
    Xphysical, Yphysical, Zphysical, BWellipse, 0.5);

pNormalized = patch( ...
    'Parent', axNormalized3D, ...
    'Faces', ellipseSurface.faces, ...
    'Vertices', ellipseSurface.vertices);

set(pNormalized, ...
    'FaceColor', [0.15 0.45 0.85], ...
    'EdgeColor', 'none', ...
    'FaceAlpha', 0.90);

axis(axNormalized3D, 'equal');
axis(axNormalized3D, 'tight');
axis(axNormalized3D, 'vis3d');

set(axNormalized3D, ...
    'GridColor', [0.55 0.55 0.55], ...
    'GridAlpha', 0.35);

grid(axNormalized3D, 'on');
box(axNormalized3D, 'on');

xlabel(axNormalized3D, 'X (STL units)', 'Color', 'w');
ylabel(axNormalized3D, 'Y (STL units)', 'Color', 'w');
zlabel(axNormalized3D, 'Z (STL units)', 'Color', 'w');

title(axNormalized3D, ...
    'Normalized STL: Centroid-Centered Elliptical Slices', ...
    'Color', 'w');

view(axNormalized3D, 3);
camlight(axNormalized3D, 'headlight');
lighting(axNormalized3D, 'gouraud');

rotate3d(figNormalized3D, 'on');

%% Display smoothed normalized ellipse geometry in a separate 3-D figure

figSmoothed3D = figure( ...
    'Color', 'k', ...
    'Name', 'Smoothed Ellipse-Normalized STL Volume');

axSmoothed3D = axes( ...
    'Parent', figSmoothed3D, ...
    'Color', 'k', ...
    'XColor', 'w', ...
    'YColor', 'w', ...
    'ZColor', 'w');

smoothedEllipseSurface = isosurface( ...
    Xphysical, Yphysical, Zphysical, BWellipseSmoothed, 0.5);

pSmoothed = patch( ...
    'Parent', axSmoothed3D, ...
    'Faces', smoothedEllipseSurface.faces, ...
    'Vertices', smoothedEllipseSurface.vertices);

set(pSmoothed, ...
    'FaceColor', [0.85 0.35 0.15], ...
    'EdgeColor', 'none', ...
    'FaceAlpha', 0.90);

axis(axSmoothed3D, 'equal');
axis(axSmoothed3D, 'tight');
axis(axSmoothed3D, 'vis3d');

set(axSmoothed3D, ...
    'GridColor', [0.55 0.55 0.55], ...
    'GridAlpha', 0.35);

grid(axSmoothed3D, 'on');
box(axSmoothed3D, 'on');

xlabel(axSmoothed3D, 'X (STL units)', 'Color', 'w');
ylabel(axSmoothed3D, 'Y (STL units)', 'Color', 'w');
zlabel(axSmoothed3D, 'Z (STL units)', 'Color', 'w');

title(axSmoothed3D, ...
    'Smoothed Normalized STL: Slice-by-Slice Ellipse Edges', ...
    'Color', 'w');

view(axSmoothed3D, 3);
camlight(axSmoothed3D, 'headlight');
lighting(axSmoothed3D, 'gouraud');

rotate3d(figSmoothed3D, 'on');

%% Display measurement table in MATLAB Command Window

disp(sliceMeasurements);