# motionCorrection

Scripts to align frames in multiphoton (MP) recordings (TIF files).

Rigid (X/Y translation) motion correction for two-photon time-series TIFs, written for awake-mouse vessel imaging before diameter extraction with [MAPS](https://github.com/shaw-lab-uom/MAPS). It works like the ImageJ *Template Matching* plugin, with a two-pass template refinement as in [Suite2p](https://github.com/MouseLand/suite2p):

1. A reference image is built from the mean of the first frames of the movie.
2. You draw a box over a clear structure (e.g. a vessel branch point) away from the image edges.
3. Every frame is matched to that box with normalised cross-correlation, searching up to ±`MAX_SHIFT_PX` pixels. This is computed with FFTs on 500 frames at a time and gives the same result as `normxcorr2`, about 10× faster.
4. Each frame is shifted so the boxed structure stays still. Pixels moved in from outside the image are set to 0 (black).
5. Pass 2 repeats the matching against the mean of the pass-1 corrected movie, which is a cleaner template.

![Example summary figure](motionCorrect_functions/example_motionCorrection.png)

Part of the Shaw lab awake 2P pipeline: Leica `.lif` → TIF → **motion correction** → [MAPS](https://github.com/shaw-lab-uom/MAPS) vessel diameter → alignment with Neurotar locomotion.

## Quick start

```matlab
% 1. Download/clone this repository. Keep motionCorrectTif.m and the
%    motionCorrect_functions folder together (the script adds the folder
%    to the path itself).
% 2. Open motionCorrectTif.m, set EXP_DIR at the top, then run (F5):
EXP_DIR = 'D:\myData\mouse1\Exp2';
% 3. Pick the TIF, draw a box over a clear structure, double-click inside it.
```

## Requirements

- MATLAB R2020b or later (`tiffreadVolume`, `drawrectangle`)
- Image Processing Toolbox (`normxcorr2`, `imgaussfilt`, `imtranslate`)
- A single-channel time-series TIF (rows × cols × frames). Split multi-channel data first.

## Repository contents

```
motionCorrectTif.m              main script: edit the settings at the top, then run
motionCorrect_functions/
    readTifStack.m              read a multi-page TIF and keep its calibration tags
    drawAlignBox.m              show the reference image, let the user draw the box
    estimateShifts.m            template matching (normalised cross-correlation, FFT) -> X/Y shift per frame
    applyShifts.m               shift frames back, black (0) fill at the edges
    boxCorrelation.m            before/after match quality per frame
    writeTifStack.m             write the corrected TIF with the original calibration
    plotMotionCorrection.m      summary figure (PNG + FIG)
    example_motionCorrection.png  example summary figure (shown above)
```

## How to use

1. Open `motionCorrectTif.m` and set `EXP_DIR` to the experiment folder.
2. Run it (F5) and pick the TIF in the file dialog.
3. Draw a box over a distinct structure away from the edges. Move or resize it, then **double-click inside the box** to start.
4. Check the summary figure:
   - the AFTER mean image should be sharper than BEFORE;
   - the "after" correlation should be higher and flatter than "before".

### Settings (top of `motionCorrectTif.m`)

| Setting | Default | What it does |
|---|---|---|
| `EXP_DIR` | – | Folder where the file dialog opens |
| `REF_N_FRAMES` | 30 | Reference = mean of the first N frames (1 = frame 1 only; single 2P frames are noisy) |
| `MAX_SHIFT_PX` | 20 | Largest movement searched for, in pixels |
| `SMOOTH_SIGMA` | 1 | Gaussian blur used for matching only. It is never applied to the saved data. 0 = off |
| `SUBPIXEL` | `false` | `false` = whole-pixel shifts, raw pixel values kept; `true` = sub-pixel shifts with bilinear interpolation (slight blur) |
| `N_PASSES` | 2 | Pass 2 re-matches to the mean of the pass-1 corrected movie |
| `TIF_FILE`, `BOX_POSITION` | empty | Fill in to rerun without pop-ups. `BOX_POSITION = [x y width height]` in pixels; it is printed on every run |

## Outputs (saved next to the input TIF; the input is never modified)

| File | Contents |
|---|---|
| `<name>_motionCorrected.tif` | Corrected movie. Same size, bit depth and calibration (ImageJ description incl. frame interval, X/Y resolution) as the input, so ImageJ and MAPS read the same pixel size and frame rate |
| `<name>_motionCorrected_shifts.mat` | Struct `motionCorrection`: `shiftX_px`, `shiftY_px` (how far the content moved in each frame; the correction moved it back by −shift), `boxPos_xywh`, `peakCorr`, `corrBefore`, `corrAfter`, all settings, source/output paths |
| `<name>_motionCorrection_YYYYMMDD.png` / `.fig` | Summary figure: reference + box, mean image before/after, box zoom before/after, X/Y shift per frame, correlation per frame before/after |

If `<name>_motionCorrected.tif` already exists, the script asks before overwriting it.

## Example (figure above)

Awake whisker-stim recording, 256 × 256 px × 3000 frames (uint8, 4.57 Hz), box `[105 100 80 80]` over a vessel branch point, default settings:

- Measured movement: X −3 to +8 px, Y −2 to +7 px.
- Median correlation of the boxed structure with the template: 0.82 before, 0.85 after correction.
- Run time: about 50 s in total from a local drive. Each matching pass takes about 4 s; most of the rest is reading and writing the TIF. Reading over a network drive can take several minutes, so copy large TIFs to a local disk first.
- Checks:
  - The shifts are identical on all 3000 frames to a frame-by-frame `normxcorr2` implementation.
  - They are within 1 px of an independent Python brute-force NCC.
  - With whole-pixel shifts, pixel values are unchanged.
  - The ImageJ calibration (pixel size, `finterval`) is preserved.

## Warnings the script gives

- **Frames hit the search limit:** the movement may be bigger than `MAX_SHIFT_PX`, or the box locked onto the wrong structure. Increase `MAX_SHIFT_PX` or choose a more distinctive box.
- **More than 5% of frames correlate < 0.5 with the template after correction:** likely z-motion (structure going out of focus), dark frames, or a poor box.

## Limitations and tips

- Rigid translation only. It cannot fix z-drift, rotation or within-frame (line-by-line) warping.
- Choose a structure with edges in both X and Y, such as a vessel branch point or a bright static feature. A box containing only the wall of a straight vessel that dilates can be pulled along by the dilation.
- The whole movie is held in memory twice (original + corrected).

## Author

Kira Shaw, University of Manchester. Written with Claude Code, December 2026.
