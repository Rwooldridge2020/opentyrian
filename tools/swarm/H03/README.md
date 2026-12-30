# H03: why demos 1 to 3 stop

**The ship is destroyed. In a cold run of demos 1 to 4, demos 1, 2 and 3 each take the death branch with input left over. Demo 4, the control, takes the end-of-input branch.**

Another starting friction phase can change this for demos 1 and 2. Demo 3 dies in all six phases. Whether the DOS game does the same is **unknown**: nothing here observed it.

## Cold run, demos in order

| Demo | Start phase (x, y) | First exit branch | At update | Death at | Final completed update | Input used |
|---|---|---|---|---|---|---|
| 1 | 0, 0 | death, `tyrian2.c` 2010 | 6633 | 6574 | 6633 | 6574 of 7134 |
| 2 | 0, 2 | death, `tyrian2.c` 2010 | 4991 | 4932 | 4991 | 4932 of 5043 |
| 3 | 0, 2 | death, `tyrian2.c` 2010 | 2195 | 2136 | 2195 | 2136 of 4798 |
| 4 | 0, 2 | end of input, `mainint.c` 3447 | 1702 | none | 1733 | 1702 of 1702 |

Updates count from 0, so update 6633 is the 6634th. Lines are for `26e40a2`. Input is counted in updates, not file records.

- **The branch:** `JE_playerDamage` (`varz.c` 1027) clears `is_alive` and starts 60 explosion updates. `playDemo` then makes `tyrian2.c` 2010 set `reallyEndLevel`, and 2266 leaves the level.
- **What kills it:** a collision with an enemy (`mainint.c` 4787), not a shot, in every death here. The hit that kills is the first one larger than the remaining shield plus armor. A ship with armor 0 is still alive.
- **Armor in demo 1:** 10, 8, 6, 4, 2, 0. The last four steps come one update apart (6570 to 6573), then death at 6574. From 6563 on the ship was in contact with an enemy on every update, which first used up the shield.
- **Demo 3 gained armor once,** from 1 to 5, and still died.

## Friction phase

`x_friction_ticks` and `y_friction_ticks` are not reset at level start. Each demo was started alone in each phase, as "ending, final update":

| Phase (x, y) | Demo 1 | Demo 2 | Demo 3 | Demo 4 |
|---|---|---|---|---|
| 0, 0 | death, 6633 | death, 4988 | death, 2192 | end of input, 1732 |
| 0, 1 | death, 6628 | scripted, 5022 | death, 3005 | end of input, 1733 |
| 0, 2 | death, 6633 | death, 4991 | death, 2195 | end of input, 1733 |
| 1, 0 | death, 6650 | scripted, 5022 | death, 3010 | end of input, 1733 |
| 1, 1 | death, 6631 | scripted, 5022 | death, 1673 | end of input, 1733 |
| 1, 2 | end of input, 7165 | scripted, 5030 | death, 3011 | end of input, 1733 |

- "Scripted" is the level's own ending: event 36 at update 4748, then a clear screen (`tyrian2.c` 2244). It still leaves 43 or 51 updates of input unused.
- Each cold demo has the same log, update by update, as the lone run with its phase. Within what the log records, the phase is the only carried-over state that mattered.

**Not shown:** why the recorded input leads into enemies. The phase cannot be the whole answer, because no phase saves demo 3. This program's recorder stops at death or level end, so leftover input suggests the replay had left the recorded path. The recordings were not necessarily made by this program, so that is only a hint.

## A still ship proves nothing

Demo 1's ship stays still for 193 updates while alive and well. That is three times longer than the 60 explosion updates. The runner therefore never uses position. It reads the first logged write to `endLevel` or `reallyEndLevel`:

| Ending | Needs |
|---|---|
| death | the write at 2010, and a logged death before it |
| end of input | the write at `mainint.c` 3447 |
| scripted exit | a write at `tyrian2.c` 2231, 2244, 4270 or 4275 |
| key press | the write at `tyrian2.c` 2044 |
| harness stop | the runner or its 300 second limit killed the game before the level ended |
| UNKNOWN | anything else, including a flag set by a branch without a log line |

Controls in the real game: Space sent at update 1000 gives "key press" at 1001. Killing the game after update 1000 gives "harness stop".

## Run it

    tools/swarm/H03/check.sh              # needs SDL2 headers; no game data
    tools/swarm/H03/check.sh DATA_DIR     # also runs the demos, about a minute

`exit-log.patch` applies on top of `../C01/trace.patch` and is off unless built with `-DDEMO_EXIT_LOG`. It adds JSON lines for level begin, hits, armor and life changes, event 36, flag writes and leaving. Each line has the update number, input cursor, shield, armor and friction ticks. Environment variables for the patched build: `DEMO_FIRST`, `DEMO_PHASE=x,y`, `DEMO_KEY_TICK`.

The script checks that:

- the four changed objects are byte-identical with the flag off, and the log does not change the C01 trace of demos 1 to 4
- every run gives the same log twice (28 cases, 56 runs)
- update counts match C01 and an earlier separate phase probe
- negative control in `--self-test`: a death exit without a logged death is not called a death

## Limits

- GCC 13.3 on Linux, dummy video, no sound, virtual clock, no network support.
- Log lines cover the branches a one-player demo can reach. Menu, cheat, respawn and network branches have none and would show as UNKNOWN.
- Shield changes are recorded on other lines but do not get their own.
