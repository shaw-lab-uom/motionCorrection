function writeTifStack(outFile, stack, tifInfo)
% =========================================
% Function: writeTifStack.m
% Created: 14/12/2026
% Purpose: Write a rows x cols x nFrames stack as an uncompressed
%          multi-page TIF, copying the calibration tags (ImageJ description,
%          X/Y resolution) from the original so ImageJ and MAPS read the
%          same pixel size / frame interval as before.
% Inputs:  outFile - full path of the TIF to write (overwritten if it exists;
%                    the caller is responsible for asking first)
%          stack   - rows x cols x nFrames, integer or single class
%          tifInfo - struct from readTifStack (fields may be empty)
% Outputs: none (file written)
% Last modified: 14/12/2026 - created
% =========================================

% ---- input validation ---------------------------------------------------
assert(ischar(outFile) || isstring(outFile), 'outFile must be a file path.');
assert(isnumeric(stack) && ndims(stack) <= 3, 'stack must be rows x cols x nFrames.');
assert(isstruct(tifInfo), 'tifInfo must be the struct returned by readTifStack.');

% ---- per-class TIFF settings ----------------------------------------------
switch class(stack)
    case {'uint8', 'uint16', 'uint32'}
        sampleFormat = Tiff.SampleFormat.UInt;
    case {'int8', 'int16', 'int32'}
        sampleFormat = Tiff.SampleFormat.Int;
    case {'single', 'double'}
        sampleFormat = Tiff.SampleFormat.IEEEFP;
    otherwise
        error('Unsupported image class: %s', class(stack));
end
bytesPerValue = numel(typecast(zeros(1, 1, class(stack)), 'uint8'));

tagStruct.ImageLength         = size(stack, 1);
tagStruct.ImageWidth          = size(stack, 2);
tagStruct.Photometric         = Tiff.Photometric.MinIsBlack;
tagStruct.BitsPerSample       = 8 * bytesPerValue;
tagStruct.SamplesPerPixel     = 1;
tagStruct.SampleFormat        = sampleFormat;
tagStruct.PlanarConfiguration = Tiff.PlanarConfiguration.Chunky;
tagStruct.Compression         = Tiff.Compression.None;
tagStruct.RowsPerStrip        = size(stack, 1);
if ~isempty(tifInfo.XResolution),    tagStruct.XResolution    = tifInfo.XResolution;    end
if ~isempty(tifInfo.YResolution),    tagStruct.YResolution    = tifInfo.YResolution;    end
if ~isempty(tifInfo.ResolutionUnit), tagStruct.ResolutionUnit = tifInfo.ResolutionUnit; end

% BigTIFF ('w8') only if the file would pass the 4 GB classic-TIFF limit
nBytes = numel(stack) * bytesPerValue;
if nBytes > 3.9e9, writeMode = 'w8'; else, writeMode = 'w'; end

tiffObj = Tiff(outFile, writeMode);
cleanupTiff = onCleanup(@() close(tiffObj));
nFrames = size(stack, 3);
for iFrame = 1:nFrames
    pageTags = tagStruct;
    if iFrame == 1 && ~isempty(tifInfo.ImageDescription)
        % ImageJ only reads the description on the first page
        pageTags.ImageDescription = tifInfo.ImageDescription;
    end
    setTag(tiffObj, pageTags);
    write(tiffObj, stack(:, :, iFrame));
    if iFrame < nFrames, writeDirectory(tiffObj); end
end
end
