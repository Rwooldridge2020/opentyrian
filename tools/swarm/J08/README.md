# J08 · Windows arm64 debug compile: proposed repair

Base `26e40a2`. Proposal only: `src/` is not modified on this branch.

- `write-only-globals.patch`: apply at the repo root with `git apply`.
- `check.sh`: applies it to a temporary copy of HEAD and checks it (usage in the header).

## Diagnostics (Clang 23.1.8, all 52 `src/*.c`, `-Werror -ferror-limit=0`)

CI stopped at the first file (F02). Compiling every file shows seven variables, not three:

    src/game_menu.c:94:16: error: variable 'curItemType' set but not used [unused-but-set-global]
    src/game_menu.c:94:29: error: variable 'curItem' set but not used
    src/game_menu.c:94:38: error: variable 'cursor' set but not used
    src/lds_play.c:80:28: error: variable 'jumping' set but not used
    src/nortsong.c:46:15: error: variable 'frameSpeed' set but not used
    src/opl.c:154:15: error: variable 'opl_index' set but not used
    src/starlib.c:38:19: error: variable 'run' set but not used

The same seven appear in all eight variants: {x86_64 Linux, `aarch64-w64-windows-gnu`} ×
{network on, off} × {`-O0 -UNDEBUG`, `-O2 -DNDEBUG`}. After the patch all eight report nothing.

## Trace of each flagged variable

| Variable | Writes | Reads | Change |
|---|---|---|---|
| `curItemType`, `curItem`, `cursor` | constants in `JE_itemScreen` | none | delete |
| `jumping` | `lds_rewind` chain, `lds_update` case `0xf9` | none | delete; `jumppos` and `songlooped` stay |
| `frameSpeed` | initialiser, `setFrameSpeed` | none | delete; `framePeriod` is computed from the argument |
| `opl_index` | `adlib_init`, `adlib_write_index` | only with `OPLTYPE_IS_OPL3` | move under that `#if` |
| `run` | ESC/X case in `starLibMain` | none | delete the store, keep the `case` labels and `break` |

No removed write calls a function or reads anything with a side effect. `opl.c` with
`-DOPLTYPE_IS_OPL3` (the alternate build) has no diagnostics before or after the patch, on both targets.

## Checks
- `check.sh` with gcc 13.3: debug `-Werror` passes; `-O2 -DNDEBUG` disassembly of the five changed
  objects is identical before and after. The same held with clang 18.1.3 (run by hand).
- Negative control: the patch without its `starlib.c` hunk fails on `'run' set but not used`.

## ARM validation: PENDING
The Clang here is the 23.1.8 front end from the PyPI `clang-tidy` wheel, not MSYS2's
`clang-aarch64 23.1.7`. The arm64 pass used mingw-w64 11.0.1 headers and SDL 2.30.0 headers. Nothing was
code-generated, linked or run for arm64. Only the Windows arm64 CI job can confirm the repair.
That job will then reach the packaging step, which needs J07.

`run` had no effect on ESC: the jukebox caller handles the key itself (`src/jukebox.c`, `SDL_SCANCODE_ESCAPE`).
