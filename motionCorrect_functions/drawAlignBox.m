function boxPos = drawAlignBox(refImage, titleText)
% =========================================
% Function: drawAlignBox.m
% Created: 14/12/2026
% Purpose: Show the reference image and let the user draw a box over the
%          structure to align on. The box can be moved/resized; a
%          double-click inside it confirms.
% Inputs:  refImage  - 2-D reference image
%          titleText - text for the window name (e.g. the TIF name)
% Outputs: boxPos - [x y w h] in whole pixels (x,y = top-left corner, 1-based)
% Last modified: 14/12/2026 - created
% =========================================

% ---- input validation ---------------------------------------------------
assert(isnumeric(refImage) && ismatrix(refImage), 'refImage must be a 2-D image.');

hFig = figure('Name', ['Draw alignment box - ' char(titleText)], 'NumberTitle', 'off', 'Color', 'w');
screenSz = get(0, 'ScreenSize');
figSide = min(screenSz(3:4)) * 0.8;
hFig.Position = [(screenSz(3) - figSide) / 2, (screenSz(4) - figSide) / 2, figSide, figSide];
ax = axes(hFig);
showContrast(ax, refImage);
title(ax, {'Draw a box over a clear structure AWAY from the edges', ...
           '(e.g. a vessel branch point). Adjust it, then', 'DOUBLE-CLICK inside the box.'}, ...
      'FontSize', 11);

roi = drawrectangle(ax, 'Color', [1 0.5 0], 'LineWidth', 1.5);
wait(roi);                                  % returns on double-click inside the box
assert(isvalid(roi), 'Box drawing was cancelled (window closed).');
boxPos = round(roi.Position);

% keep the box inside the image
[nRows, nCols] = size(refImage);
boxPos(1:2) = max(boxPos(1:2), 1);
boxPos(3) = min(boxPos(3), nCols - boxPos(1) + 1);
boxPos(4) = min(boxPos(4), nRows - boxPos(2) + 1);
assert(all(boxPos(3:4) >= 8), 'Box too small - draw at least 8 x 8 pixels.');
close(hFig);
end

% =========================================================================
function showContrast(ax, img)
% display with a 1st-99.5th percentile contrast stretch (2P frames are noisy)
img = double(img);
limits = prctile(img(:), [1 99.5]);
if limits(2) <= limits(1), limits = [min(img(:)), max(img(:)) + eps]; end
imshow(img, limits, 'Parent', ax);
end
