%% ===== USER SETTINGS - edit these, then run the script (F5) =====
% Experiment folder: the file picker opens here
EXP_DIR = 'Z:\RawDataStore\Optimisation\MP\30112026_awakeWhiskerStim\Exp2_5sStim';

% Reference image = mean of the first N frames (shown for drawing the box
% and used as the first template). A single 2P frame is very noisy;
% averaging ~30 frames gives a clean structure to match. Use 1 for frame 1 only.
REF_N_FRAMES = 30;

% Largest movement (pixels) searched for in any direction. Bigger = slower,
% and more chance of locking onto the wrong structure.
MAX_SHIFT_PX = 20;

% Gaussian blur (pixels) applied before matching only (NOT to the saved
% data). Makes matching robust to shot noise. 0 = off.
SMOOTH_SIGMA = 1;

% false = whole-pixel shifts: saved pixel values are the raw values, just
%         moved (as ImageJ Template Matching does by default)
% true  = sub-pixel shifts: smoother alignment, but every frame is
%         interpolated (slight blur)
SUBPIXEL = false;

% 2 passes (as Suite2p does): pass 1 aligns to the reference, pass 2 aligns
% again to the mean of the pass-1 aligned movie (a cleaner template)
N_PASSES = 2;

% Optional, for re-running without the pop-ups. Leave empty to choose.
TIF_FILE     = '';   % e.g. 'Z:\...\vessel.tif'
BOX_POSITION = [];   % [x y width height] in pixels, e.g. [100 120 80 80]
%% ======================================================================

% =========================================
% Script: motionCorrectTif.m
% Created: 14/12/2026
% Purpose: Rigid (X/Y translation) motion correction of a 2P time-series
%          TIF before vessel-diameter extraction with MAPS. The user draws
%          a box over a clear structure on the reference image; every frame
%          is template-matched to that box (normalised cross-correlation, as
%          the ImageJ Template Matching plugin) and shifted so the structure
%          stays still. Pixels moved in from outside the image are black (0).
%
% HOW TO USE:
%   1. Set EXP_DIR above. Run (F5).
%   2. Pick the TIF in the file dialog.
%   3. Draw a box over a distinct structure away from the image edges
%      (e.g. a vessel branch point). Double-click inside the box to start.
%   4. Check the summary figure: the AFTER mean image should be sharper,
%      the "after" correlation higher and flatter than "before".
%
% Inputs:  one single-channel time-series TIF (e.g. from extractLeicaMPLifSequences)
% Outputs: next to the TIF:
%          <name>_motionCorrected.tif         - corrected movie, same class
%                                               and calibration as the input
%          <name>_motionCorrected_shifts.mat  - shifts per frame + settings
%          <name>_motionCorrection.png / .fig - summary figure
% Functions needed: folder motionCorrect_functions (next to this script)
% Last modified: 14/12/2026 - read-back check after saving; TIF writer fixed
%                so ImageJ no longer shows scrambled frames (see writeTifStack.m)
%                14/12/2026 - created; figure name no longer dated
% =========================================

scriptFolder = fileparts(mfilename('fullpath'));
addpath(fullfile(scriptFolder, 'motionCorrect_functions'));

%% ---- 1. choose the TIF ------------------------------------------------
if isempty(TIF_FILE)
    assert(isfolder(EXP_DIR), 'EXP_DIR not found: %s', EXP_DIR);
    [tifName, tifFolder] = uigetfile({'*.tif;*.tiff', 'TIF files'}, ...
        'Choose the TIF to motion-correct', fullfile(EXP_DIR, filesep));
    if isequal(tifName, 0), disp('No file chosen - stopped.'); return; end
    TIF_FILE = fullfile(tifFolder, tifName);
end
[tifFolder, baseName] = fileparts(TIF_FILE);
if endsWith(baseName, '_motionCorrected')
    warning('This file is already motion-corrected - correcting it again.');
end

outTif    = fullfile(tifFolder, [baseName '_motionCorrected.tif']);
outShifts = fullfile(tifFolder, [baseName '_motionCorrected_shifts.mat']);
outFig    = fullfile(tifFolder, [baseName '_motionCorrection']);   % no date in names (version control)
if isfile(outTif)
    if usejava('desktop')
        answer = questdlg(sprintf('%s already exists. Overwrite it?', [baseName '_motionCorrected.tif']), ...
            'Output exists', 'Overwrite', 'Cancel', 'Cancel');
    else
        answer = 'Cancel';
    end
    if ~strcmp(answer, 'Overwrite'), disp('Output already exists - stopped, nothing written.'); return; end
end

%% ---- 2. load ------------------------------------------------------------
fprintf('Loading %s ...\n', TIF_FILE);
tic;
[stack, tifInfo] = readTifStack(TIF_FILE);
[nRows, nCols, nFrames] = size(stack);
fprintf('  %d x %d pixels, %d frames (%s), %.1f s\n', nRows, nCols, nFrames, class(stack), toc);

% frame rate from the ImageJ calibration, if present (for the figure only)
fps = NaN;
frameIntervalMatch = regexp(tifInfo.ImageDescription, 'finterval=([\d.eE+-]+)', 'tokens', 'once');
if ~isempty(frameIntervalMatch), fps = 1 / str2double(frameIntervalMatch{1}); end

%% ---- 3. reference image + box ---------------------------------------------
refImage = mean(double(stack(:, :, 1:min(REF_N_FRAMES, nFrames))), 3);
if isempty(BOX_POSITION)
    BOX_POSITION = drawAlignBox(refImage, [baseName '.tif']);
end
boxPos = round(BOX_POSITION);
assert(boxPos(1) >= 1 && boxPos(2) >= 1 && boxPos(1) + boxPos(3) - 1 <= nCols && ...
       boxPos(2) + boxPos(4) - 1 <= nRows, 'BOX_POSITION lies outside the image.');
fprintf('  Alignment box [x y w h] = [%d %d %d %d]\n', boxPos);
boxRows = boxPos(2):boxPos(2) + boxPos(4) - 1;
boxCols = boxPos(1):boxPos(1) + boxPos(3) - 1;

%% ---- 4. estimate shifts (N_PASSES) -------------------------------------
templateImage = refImage;
for iPass = 1:N_PASSES
    tic;
    template = templateImage(boxRows, boxCols);
    if SMOOTH_SIGMA > 0, template = imgaussfilt(template, SMOOTH_SIGMA); end
    [shiftY, shiftX, peakCorr] = estimateShifts(stack, template, boxPos, ...
        MAX_SHIFT_PX, SMOOTH_SIGMA, SUBPIXEL);
    fprintf('  Pass %d/%d: shifts X %+.1f to %+.1f px, Y %+.1f to %+.1f px (%.1f s)\n', ...
        iPass, N_PASSES, min(shiftX), max(shiftX), min(shiftY), max(shiftY), toc);
    if iPass < N_PASSES
        % next template = mean of the movie aligned with this pass's shifts
        templateImage = mean(double(applyShifts(stack, shiftY, shiftX)), 3);
    end
end

%% ---- 5. apply + check ---------------------------------------------------
corrected = applyShifts(stack, shiftY, shiftX);
finalTemplate = templateImage(boxRows, boxCols);
corrBefore = boxCorrelation(stack, boxPos, finalTemplate);
corrAfter  = boxCorrelation(corrected, boxPos, finalTemplate);
fprintf('  Median correlation with template: before %.3f, after %.3f\n', ...
    median(corrBefore, 'omitnan'), median(corrAfter, 'omitnan'));

atLimit = abs(shiftX) >= MAX_SHIFT_PX - 0.5 | abs(shiftY) >= MAX_SHIFT_PX - 0.5;
if any(atLimit)
    warning(['%d frame(s) hit the search limit (MAX_SHIFT_PX = %d) - movement may be larger ', ...
             'than searched, or the box matched the wrong structure. Check the figure.'], ...
             sum(atLimit), MAX_SHIFT_PX);
end
lowMatch = corrAfter < 0.5;
if mean(lowMatch) > 0.05
    warning(['%.0f%% of frames still correlate < 0.5 with the template after correction ', ...
             '(z-motion, dark frames, or a poor box). Check the figure.'], 100 * mean(lowMatch));
end

%% ---- 6. save ------------------------------------------------------------
tic;
writeTifStack(outTif, corrected, tifInfo);
fprintf('  Saved %s (%.1f s)\n', outTif, toc);

% read-back check: first, middle and last frame must come back identical
checkFrames = unique([1, round(nFrames / 2), nFrames]);
for iCheck = checkFrames
    if ~isequal(imread(outTif, iCheck), corrected(:, :, iCheck))
        error('Read-back check FAILED: frame %d of %s differs from what was written.', iCheck, outTif);
    end
end
fprintf('  Read-back check passed (frames %s)\n', mat2str(checkFrames));

motionCorrection = struct( ...
    'sourceTif', TIF_FILE, 'outputTif', outTif, ...
    'created', datestr(now, 'yyyy-mm-dd HH:MM'), ... %#ok<TNOW1,DATST>
    'boxPos_xywh', boxPos, 'shiftY_px', shiftY, 'shiftX_px', shiftX, ...
    'peakCorr', peakCorr, 'corrBefore', corrBefore, 'corrAfter', corrAfter, ...
    'refNFrames', REF_N_FRAMES, 'maxShiftPx', MAX_SHIFT_PX, 'smoothSigma', SMOOTH_SIGMA, ...
    'subpixel', SUBPIXEL, 'nPasses', N_PASSES, 'fps', fps, ...
    'note', 'shift = how far the content moved; the correction moved each frame back by -shift.'); %#ok<NASGU>
save(outShifts, 'motionCorrection');
fprintf('  Saved %s\n', outShifts);

mc = struct('refImage', refImage, 'meanBefore', mean(double(stack), 3), ...
    'meanAfter', mean(double(corrected), 3), 'boxPos', boxPos, ...
    'shiftY', shiftY, 'shiftX', shiftX, 'corrBefore', corrBefore, ...
    'corrAfter', corrAfter, 'fps', fps, 'maxShiftPx', MAX_SHIFT_PX);
hFig = plotMotionCorrection(mc, [baseName '.tif'], outFig);
fprintf('  Saved %s.png / .fig\nDone.\n', outFig);
