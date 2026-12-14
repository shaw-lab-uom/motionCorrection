function corrected = applyShifts(stack, shiftY, shiftX)
% =========================================
% Function: applyShifts.m
% Created: 14/12/2026
% Purpose: Move every frame back by its measured shift so the boxed
%          structure stays in the same place. Pixels that have no data
%          after the move (at the image edges) are set to 0 (black).
%          Whole-pixel shifts copy pixel values unchanged; fractional
%          shifts use bilinear interpolation (slight smoothing).
% Inputs:  stack          - rows x cols x nFrames
%          shiftY, shiftX - 1 x nFrames, from estimateShifts (pixels)
% Outputs: corrected - same size and class as stack
% Last modified: 14/12/2026 - created
% =========================================

% ---- input validation ---------------------------------------------------
assert(isnumeric(stack) && ndims(stack) <= 3, 'stack must be rows x cols x nFrames.');
nFrames = size(stack, 3);
assert(numel(shiftY) == nFrames && numel(shiftX) == nFrames, ...
    'Need one shiftY and one shiftX per frame.');

[nRows, nCols, ~] = size(stack);
corrected = zeros(size(stack), 'like', stack);

for iFrame = 1:nFrames
    moveY = -shiftY(iFrame);   % correction = move content back
    moveX = -shiftX(iFrame);
    if moveY == round(moveY) && moveX == round(moveX)
        % whole pixels: plain copy of the overlapping block, rest stays 0
        srcRows = max(1, 1 - moveY) : min(nRows, nRows - moveY);
        srcCols = max(1, 1 - moveX) : min(nCols, nCols - moveX);
        if isempty(srcRows) || isempty(srcCols), continue; end
        corrected(srcRows + moveY, srcCols + moveX, iFrame) = stack(srcRows, srcCols, iFrame);
    else
        corrected(:, :, iFrame) = imtranslate(stack(:, :, iFrame), [moveX, moveY], ...
            'linear', 'FillValues', 0);
    end
end
end
