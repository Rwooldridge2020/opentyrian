# C01: trace boundary

`trace.patch` makes the C game print one JSON line per completed simulation update. It applies to `26e40a2012903812f16aae5dd6af2be50b96b5cb` and does nothing unless the game is built with `-DTRACE_TICKS`. No shared C file is changed on this branch.

    git apply tools/swarm/C01/trace.patch
    EXTRA_CPPFLAGS=-DTRACE_TICKS make
    ./opentyrian --data=DIR > trace.jsonl

Set `EXTRA_CPPFLAGS` in the environment as shown. As a make argument it would drop the network and version flags.

## Boundary

An update is one pass through `level_loop` in `JE_main`. Line numbers are for `src/tyrian2.c` at 26e40a2 unless another file is named.

1. HUD, shield and power (from 939), then level events (1112)
2. Backgrounds and enemies (from 1130), then player shots
3. Collisions (1618), then `JE_mainGamePlayerFunctions` (1623): input, including demo keys, and movement
4. Enemy shots, explosions, timers and game over
5. Pause, menu and cheat handling (from 2038)
6. Draw, delay and present (2182 to 2209)
7. End-of-level checks (2214 to 2258)
8. Window events (2264), which supply live input for the next update

| Hook | Original location | Purpose |
|---|---|---|
| `TRACE_TICKS_BEGIN` | before `level_loop`, 939 | new `run`, tick 0 |
| `TRACE_TICK_END(0, ...)` | after step 7, before `JE_handleChat`, 2261 | normal end, both for the next update and for leaving the level |
| `TRACE_TICK_END(1, ...)` | before `goto level_loop`, 2062 | in-game help shortcut |

`tick` restarts at 0 for each level, so select one `run` before using a validator that expects consecutive ticks. `curLoc`, `x`, `y` and `endLevel` are sample state. Random call counts belong to C02, and demo keys are not included.

## Paths that miss the normal hook

| Path | Result |
|---|---|
| In-game help (F1, `mainint.c` 3024) jumps back at 2062 | Traced with `early: 1`. The simulation ran, but steps 6 and 7 did not |
| Network game ends after events, 1116 | No line. The update is incomplete |
| Window closed during pause, menu or help (`keyboard.c` 366), or menu quit in constant play (`mainint.c` 1735) | The process exits inside the update. No line |
| Fatal network halt | The process exits. No line |

These paths do reach the normal hook:

- Pause (2076) and menu (2090) waits happen inside one update, so they add no lines.
- The update after help, and the update that opened the menu, are not presented (2182) but are traced.
- A dead ship returns early from `JE_playerMovement` (`mainint.c` 3417), and a respawn jumps to `redo` (3372). Both stay within one update.
- After game over, 1622 skips player movement. The update still counts.

Shop previews, Destruct, cutscenes and menus do not use this loop and are not traced.

## Evidence

`check.sh` uses a **stub**, not the game. It copies the loop's control flow and includes the real `tick_trace.h`.

    tools/swarm/C01/check.sh

- Two updates and three presentations: two lines, ticks 0 and 1.
- Help shortcut, two updates and one presentation: two lines, ticks 0 and 1.
- Negative control, hook moved to presentation: three lines.
- Flag off: no output, and `tyrian2.o` is byte-identical to the original.

`demo.sh` runs the **real game** with private data and a virtual clock.

    tools/swarm/C01/demo.sh DATA_DIR

| Demo | Updates | Input ticks in file | Ending |
|---|---|---|---|
| 1 | 6634 | 7134 | ship stopped for the last 61 updates |
| 2 | 4992 | 5043 | ship stopped for the last 61 updates |
| 3 | 2196 | 4798 | ship stopped for the last 65 updates |
| 4 | 1734 | 1702 | input ran out at tick 1702 |
| 5 | 2982 | 2950 | input ran out at tick 2950 |

GCC 13.3 and Clang builds gave identical traces for all five.

## Limits

- Demos 1 to 3 end before their input does. The pattern matches the ship being destroyed. Whether the DOS game does the same is not known, so do not treat these as full-length references yet.
- The help shortcut was tested only in the stub. Pause, menu, two-player and network paths were read, not run in the real game.
- `demo.sh` was run on Linux only. A Windows build without a console may need stdout redirected.
