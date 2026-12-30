# H01: C title reference

`capture.patch` applies to `26e40a2012903812f16aae5dd6af2be50b96b5cb` and does nothing unless the game is built with `-DCAPTURE_TITLE` and run with `TITLE_CAPTURE=FILE`. It changes no shared file on this branch.

    tools/swarm/H01/check.sh DATA_DIR

The script builds a temporary copy, captures the title picture three times and prints the dimensions, palette number, RGBA byte length and SHA-256. It fails if two runs differ or if changing one pixel leaves the digest unchanged. The capture is deleted on exit. Never commit it.

## What is captured

- Point: in `titleScreen`, straight after `JE_loadPic(VGAScreen, 4, false)` (`tyrian2.c` 3221), before the version text, logo and fades. The program then exits.
- Colours: `colors`, which `JE_loadPic` sets to `palettes[pcxpal[3]]`, palette 8 (`picload.c`, `pcxmast.c`). The patch checks this. The hardware palette is not used, because the title has not faded in yet.
- 6-bit to 8-bit: done by `loadPals` as `(c << 2) | (c >> 4)`.
- Layout: rows top to bottom, `w` pixels from each row of `pitch` bytes, bytes R, G, B, A with A = 255.

## Limits

- `check.sh` was run with GCC on Linux, with dummy SDL video and audio. The patched tree also compiles with Clang.
- With the flags used by the build here, pitch equals the width, so the padding exclusion was read, not exercised.
