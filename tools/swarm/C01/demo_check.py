# SPDX-License-Identifier: GPL-2.0-or-later
import json
import pathlib
import sys

data = pathlib.Path(sys.argv[1])


def input_length(path):
    raw = path.read_bytes()
    return sum(int.from_bytes(raw[i:i + 2], "big") for i in range(30, len(raw) - 1, 3))


runs = {}
presents = 0
between = {}
for text in sys.stdin:
    row = json.loads(text)
    if "present" in row:
        presents += 1
        continue
    if row["run"] == 5:
        break
    ticks = runs.setdefault(row["run"], [])
    assert row["tick"] == len(ticks), row
    ticks.append(row)
    between.setdefault(row["run"], []).append(presents)

assert sorted(runs) == [0, 1, 2, 3, 4], f"saw runs {sorted(runs)}"
bad = 0
for run, ticks in runs.items():
    want = input_length(data / f"demo.{run + 1}")
    got = next((r["tick"] for r in ticks if r["endLevel"]), None)
    shown = between[run][-1] - between[run][0] + 1
    last = ticks[-1]
    still = 0
    for row in reversed(ticks):
        if (row["x"], row["y"]) != (last["x"], last["y"]):
            break
        still += 1
    if got is not None:
        ok = got == want
        note = f"input ran out at tick {got}"
    else:
        # A dead ship stays put for its 60 explosion updates, then the level ends.
        ok = len(ticks) < want and still >= 60
        note = f"ship stopped for the last {still} updates, input left over"
    bad += not ok
    print(f"demo.{run + 1}: updates={len(ticks)} presentations={shown} "
          f"input={want} {note} {'ok' if ok else 'FAIL'}")
print(f"all presentations up to demo 6: {presents}")
sys.exit(bad != 0)
