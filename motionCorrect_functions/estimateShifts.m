function [shiftY, shiftX, peakCorr] = estimateShifts(stack, template, boxPos, maxShiftPx, smoothSigma, subpixel)
% =========================================
% Function: estimateShifts.m
% Created: 14/12/2026
% Purpose: Template matching (as in the ImageJ "Template Matching" plugin):
%          for every frame, find where the template (the user's box from
%          the reference image) best matches within +/- maxShiftPx of its
%          original position, using normalised cross-correlation (NCC).
%
%          Speed: NCC is computed for a chunk of frames at once - the
%          numerator with 2-D FFTs on the whole chunk, the denominator with
%          integral images (running sums). This gives exactly the same
%          result as calling normxcorr2 frame by frame, ~10x faster.
%
% Inputs:  stack       - rows x cols x nFrames image stack
%          template    - boxH x boxW reference patch (double)
%          boxPos      - [x y w h] of the box in pixels (x,y = top-left, 1-based)
%          maxShiftPx  - largest movement searched for, in pixels
%          smoothSigma - Gaussian blur (pixels) applied to the search area
%                        before matching; reduces the effect of shot noise.
%                        0 = none
%          subpixel    - true = refine the peak to sub-pixel precision
%                        (parabola fit); false = whole pixels
% Outputs: shiftY, shiftX - 1 x nFrames, how far the box content MOVED in
%                           each frame relative to the template (pixels;
%                           +Y = down, +X = right). Correction = move back.
%          peakCorr       - 1 x nFrames, the correlation at the best match
%                           (1 = perfect; low values = frame unlike the
%                           template, e.g. z-motion or a dark frame;
%                           NaN = blank frame, shift left at 0)
% Last modified: 14/12/2026 - per-frame normxcorr2 replaced by chunked
%                FFT + integral-image NCC (same result, ~10x faster)
% =========================================

% ---- input validation ---------------------------------------------------
assert(isnumeric(stack) && ndims(stack) <= 3, 'stack must be rows x cols x nFrames.');
assert(isnumeric(boxPos) && numel(boxPos) == 4, 'boxPos must be [x y w h].');
assert(isscalar(maxShiftPx) && maxShiftPx >= 1, 'maxShiftPx must be >= 1.');
assert(isscalar(smoothSigma) && smoothSigma >= 0, 'smoothSigma must be >= 0.');
assert(std(template(:)) > 0, 'The template is flat - draw the box over a visible structure.');

CHUNK_FRAMES = 500;   % frames processed together (memory vs speed)

[nRows, nCols, nFrames] = size(stack);
boxX = round(boxPos(1)); boxY = round(boxPos(2));
[boxH, boxW] = size(template);

% search area = box enlarged by maxShiftPx on every side, clipped to the image
searchY1 = max(1, boxY - maxShiftPx);  searchY2 = min(nRows, boxY + boxH - 1 + maxShiftPx);
searchX1 = max(1, boxX - maxShiftPx);  searchX2 = min(nCols, boxX + boxW - 1 + maxShiftPx);
searchH = searchY2 - searchY1 + 1;      searchW = searchX2 - searchX1 + 1;
nPosY = searchH - boxH + 1;             nPosX = searchW - boxW + 1;   % valid placements
nPixTemplate = boxH * boxW;

% zero-mean template, and its FFT padded to the search-area size (reused for every chunk)
templateZM = double(template) - mean(template(:));
templateNorm = sqrt(sum(templateZM(:) .^ 2));
templateFFTconj = conj(fft2(templateZM, searchH, searchW));

shiftY   = zeros(1, nFrames);
shiftX   = zeros(1, nFrames);
peakCorr = nan(1, nFrames);

for chunkStart = 1:CHUNK_FRAMES:nFrames
    frameIdx = chunkStart : min(chunkStart + CHUNK_FRAMES - 1, nFrames);
    nChunk = numel(frameIdx);

    searchArea = double(stack(searchY1:searchY2, searchX1:searchX2, frameIdx));
    if smoothSigma > 0
        searchArea = imgaussfilt(searchArea, smoothSigma);   % filters each frame (2-D) separately
    end

    % numerator: sum over the box of template_zeroMean .* image, at every
    % placement. Circular FFT correlation has no wrap-around for the valid
    % placements kept below, because the template is padded at its end.
    numerator = real(ifft2(fft2(searchArea) .* templateFFTconj));
    numerator = numerator(1:nPosY, 1:nPosX, :);

    % denominator: |template| * sqrt( sum(I^2) - (sum I)^2 / nPix ) in each
    % box-sized window, from integral images (running 2-D sums)
    windowSum   = boxSums(searchArea,       boxH, boxW, nPosY, nPosX);
    windowSumSq = boxSums(searchArea .^ 2,  boxH, boxW, nPosY, nPosX);
    windowVar   = max(windowSumSq - windowSum .^ 2 / nPixTemplate, 0);   % clip rounding negatives
    ncc = numerator ./ (templateNorm * sqrt(windowVar));
    ncc(~isfinite(ncc)) = -Inf;      % flat windows can never be the best match

    % best placement per frame
    [chunkPeak, peakLin] = max(reshape(ncc, [], nChunk), [], 1);
    [peakRow, peakCol] = ind2sub([nPosY, nPosX], peakLin);

    for iC = 1:nChunk
        iFrame = frameIdx(iC);
        if ~isfinite(chunkPeak(iC)), continue; end   % blank frame: shift 0, corr NaN
        peakCorr(iFrame) = chunkPeak(iC);
        rowOffset = 0; colOffset = 0;
        if subpixel
            rowOffset = parabolaPeak(ncc(:, :, iC), peakRow(iC), peakCol(iC), 1);
            colOffset = parabolaPeak(ncc(:, :, iC), peakRow(iC), peakCol(iC), 2);
        end
        % top-left of the best match in image coordinates, minus where the box was
        shiftY(iFrame) = (searchY1 + peakRow(iC) - 1 + rowOffset) - boxY;
        shiftX(iFrame) = (searchX1 + peakCol(iC) - 1 + colOffset) - boxX;
    end
end
end

% =========================================================================
function sums = boxSums(img, boxH, boxW, nPosY, nPosX)
% Sum of img over every boxH x boxW window (valid placements only), for
% each page of a 3-D array, using an integral image.
integral = cumsum(cumsum(img, 1), 2);
integral = padarray(integral, [1 1 0], 0, 'pre');      % row/col of zeros in front
rows = 1:nPosY; cols = 1:nPosX;
sums = integral(rows + boxH, cols + boxW, :) - integral(rows, cols + boxW, :) ...
     - integral(rows + boxH, cols, :)        + integral(rows, cols, :);
end

% =========================================================================
function offset = parabolaPeak(corrMap, peakRow, peakCol, dim)
% Vertex of the parabola through the peak and its two neighbours along dim
% (returns 0 at the edge of the map, where there is no neighbour)
offset = 0;
if dim == 1
    if peakRow == 1 || peakRow == size(corrMap, 1), return; end
    before = corrMap(peakRow - 1, peakCol); here = corrMap(peakRow, peakCol); after = corrMap(peakRow + 1, peakCol);
else
    if peakCol == 1 || peakCol == size(corrMap, 2), return; end
    before = corrMap(peakRow, peakCol - 1); here = corrMap(peakRow, peakCol); after = corrMap(peakRow, peakCol + 1);
end
if ~all(isfinite([before here after])), return; end
denom = before - 2 * here + after;
if denom < 0
    offset = 0.5 * (before - after) / denom;
    offset = max(-0.5, min(0.5, offset));
end
end
