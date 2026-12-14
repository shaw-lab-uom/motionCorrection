function figHandle = plotMotionCorrection(mc, titleText, saveBase)
% =========================================
% Function: plotMotionCorrection.m
% Created: 14/12/2026
% Purpose: Summary figure of a motion correction run: reference image with
%          the alignment box, mean image before vs after, zoom of the box
%          before vs after, the X/Y shift per frame, and how well each
%          frame's box matches the template before vs after.
% Inputs:  mc - struct with fields
%               .refImage, .meanBefore, .meanAfter (2-D images)
%               .boxPos [x y w h], .shiftY, .shiftX, .corrBefore, .corrAfter
%               (1 x nFrames), .fps (Hz, NaN = unknown -> x axis in frames),
%               .maxShiftPx
%          titleText - figure title (e.g. TIF name)
%          saveBase  - full path WITHOUT extension ('' = don't save);
%                      '.png' and '.fig' are added
% Outputs: figHandle - figure handle (left open for the caller)
% Last modified: 14/12/2026 - created
% =========================================

% ---- input validation ---------------------------------------------------
needed = {'refImage', 'meanBefore', 'meanAfter', 'boxPos', 'shiftY', 'shiftX', ...
          'corrBefore', 'corrAfter', 'fps', 'maxShiftPx'};
assert(isstruct(mc) && all(isfield(mc, needed)), 'mc is missing fields: %s', ...
    strjoin(needed(~isfield(mc, needed)), ', '));

nFrames = numel(mc.shiftY);
if isfinite(mc.fps) && mc.fps > 0
    xVals = (0:nFrames - 1) / mc.fps;  xLabel = 'Time (s)';
else
    xVals = 1:nFrames;                 xLabel = 'Frame';
end

figHandle = figure('Color', 'w', 'Name', titleText, 'NumberTitle', 'off');
screenSz = get(0, 'ScreenSize');
figHandle.Position = [40, 40, min(1500, screenSz(3) - 80), min(950, screenSz(4) - 120)];
layout = tiledlayout(figHandle, 3, 4, 'TileSpacing', 'compact', 'Padding', 'compact');
title(layout, ['Motion correction: ' titleText], 'Interpreter', 'none', 'FontWeight', 'bold');

% shared contrast for before/after so they are directly comparable
limits = prctile(double(mc.meanBefore(:)), [1 99.5]);
if limits(2) <= limits(1), limits = [0 1]; end
boxColour = [1 0.5 0];
bx = mc.boxPos;

ax = nexttile(layout, 1);
imshow(double(mc.refImage), prctile(double(mc.refImage(:)), [1 99.5]), 'Parent', ax);
rectangle(ax, 'Position', bx, 'EdgeColor', boxColour, 'LineWidth', 1.5);
title(ax, 'Reference + alignment box');

ax = nexttile(layout, 2);
imshow(double(mc.meanBefore), limits, 'Parent', ax);
rectangle(ax, 'Position', bx, 'EdgeColor', boxColour, 'LineWidth', 1);
title(ax, 'Mean image BEFORE');

ax = nexttile(layout, 3);
imshow(double(mc.meanAfter), limits, 'Parent', ax);
rectangle(ax, 'Position', bx, 'EdgeColor', boxColour, 'LineWidth', 1);
title(ax, 'Mean image AFTER');

% zoom on the box: before | after, side by side
rows = bx(2):bx(2) + bx(4) - 1;  cols = bx(1):bx(1) + bx(3) - 1;
zoomPair = [double(mc.meanBefore(rows, cols)), nan(numel(rows), 2), double(mc.meanAfter(rows, cols))];
ax = nexttile(layout, 4);
imshow(zoomPair, limits, 'Parent', ax);
title(ax, 'Box zoom: before | after');

% shifts
ax = nexttile(layout, 5, [1 4]);
plot(ax, xVals, mc.shiftX, 'Color', [0.85 0.33 0.1]); hold(ax, 'on');
plot(ax, xVals, mc.shiftY, 'Color', [0 0.45 0.74]);
yline(ax, [-1 1] * mc.maxShiftPx, ':', 'Color', [0.5 0.5 0.5], 'HandleVisibility', 'off');
hold(ax, 'off'); box(ax, 'off');
ylabel(ax, 'Shift (pixels)'); xlabel(ax, xLabel);
legend(ax, {'X (+ = right)', 'Y (+ = down)'}, 'Location', 'northeastoutside');
title(ax, sprintf('Measured movement per frame (dotted = search limit +/-%d px)', mc.maxShiftPx));
xlim(ax, [xVals(1), xVals(end)]);

% match quality
ax = nexttile(layout, 9, [1 4]);
plot(ax, xVals, mc.corrBefore, 'Color', [0.6 0.6 0.6]); hold(ax, 'on');
plot(ax, xVals, mc.corrAfter, 'Color', [0.1 0.6 0.2]);
hold(ax, 'off'); box(ax, 'off');
ylabel(ax, 'Correlation with template'); xlabel(ax, xLabel);
legend(ax, {sprintf('before (median %.2f)', median(mc.corrBefore, 'omitnan')), ...
            sprintf('after (median %.2f)', median(mc.corrAfter, 'omitnan'))}, ...
       'Location', 'northeastoutside');
title(ax, 'How well the boxed structure matches the template in each frame');
xlim(ax, [xVals(1), xVals(end)]);

% hide axes toolbars so they don't appear in the saved PNG
for axItem = findall(figHandle, 'Type', 'axes')'
    axItem.Toolbar.Visible = 'off';
end

if strlength(string(saveBase)) > 0
    exportgraphics(figHandle, [char(saveBase) '.png'], 'Resolution', 150);
    savefig(figHandle, [char(saveBase) '.fig']);
end
end
