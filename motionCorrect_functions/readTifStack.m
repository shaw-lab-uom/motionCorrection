function [stack, tifInfo] = readTifStack(tifFile)
% =========================================
% Function: readTifStack.m
% Created: 14/12/2026
% Purpose: Read a single-channel multi-page TIF (time series) into memory
%          and keep the calibration tags (ImageJ description with frame
%          interval/unit, X/Y resolution) so they can be written back
%          unchanged to the motion-corrected file. MAPS reads pixel size
%          and frame rate from exactly these tags.
% Inputs:  tifFile - full path to the .tif
% Outputs: stack   - rows x cols x nFrames, same class as the file (e.g. uint8/uint16)
%          tifInfo - struct of tags to copy to the output (empty fields if absent)
% Last modified: 14/12/2026 - created
% =========================================

% ---- input validation ---------------------------------------------------
assert(ischar(tifFile) || isstring(tifFile), 'tifFile must be a file path.');
assert(isfile(tifFile), 'TIF not found: %s', tifFile);

% ---- read all pages -------------------------------------------------------
% tiffreadVolume (R2020b+) is much faster than an imread loop on long stacks
try
    stack = tiffreadVolume(tifFile);
catch
    infoAll = imfinfo(tifFile);
    nPages  = numel(infoAll);
    firstPage = imread(tifFile, 1, 'Info', infoAll);
    stack = zeros([size(firstPage), nPages], 'like', firstPage);
    stack(:, :, 1) = firstPage;
    for iPage = 2:nPages
        stack(:, :, iPage) = imread(tifFile, iPage, 'Info', infoAll);
    end
end
assert(ndims(stack) <= 3, ['Expected a single-channel time series (rows x cols x frames). ', ...
    'Split channels first (e.g. with extractLeicaMPLifSequences).']);

% ---- calibration tags of the first page ----------------------------------
tiffObj = Tiff(tifFile, 'r');
cleanupTiff = onCleanup(@() close(tiffObj));
tifInfo = struct('ImageDescription', '', 'XResolution', [], 'YResolution', [], 'ResolutionUnit', []);
for tagName = fieldnames(tifInfo)'
    try
        tifInfo.(tagName{1}) = getTag(tiffObj, tagName{1});
    catch
        % tag not present in this file - leave empty
    end
end
end
