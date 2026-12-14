function corrPerFrame = boxCorrelation(stack, boxPos, template)
% =========================================
% Function: boxCorrelation.m
% Created: 14/12/2026
% Purpose: Pearson correlation between the template and the box region of
%          every frame (at the box's fixed position). Used as a before/after
%          quality measure: well-aligned frames correlate highly.
% Inputs:  stack    - rows x cols x nFrames
%          boxPos   - [x y w h] (pixels, top-left 1-based)
%          template - boxH x boxW reference patch
% Outputs: corrPerFrame - 1 x nFrames (NaN for a flat/blank box)
% Last modified: 14/12/2026 - created
% =========================================

% ---- input validation ---------------------------------------------------
assert(isnumeric(stack) && ndims(stack) <= 3, 'stack must be rows x cols x nFrames.');
assert(numel(boxPos) == 4, 'boxPos must be [x y w h].');
rows = boxPos(2):boxPos(2) + boxPos(4) - 1;
cols = boxPos(1):boxPos(1) + boxPos(3) - 1;
assert(isequal(size(template), [numel(rows), numel(cols)]), 'template size must match the box.');

nFrames = size(stack, 3);
boxPixels = reshape(double(stack(rows, cols, :)), [], nFrames);   % pixels x frames
templateVec = double(template(:));

% centre both and correlate all frames at once
boxPixels   = boxPixels - mean(boxPixels, 1);
templateVec = templateVec - mean(templateVec);
corrPerFrame = (templateVec' * boxPixels) ./ (norm(templateVec) * sqrt(sum(boxPixels .^ 2, 1)));
corrPerFrame(~isfinite(corrPerFrame)) = NaN;
end
