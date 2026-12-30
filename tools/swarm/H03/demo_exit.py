# SPDX-License-Identifier: GPL-2.0-or-later
# Runs demos in a build with exit-log.patch and names the branch that ended each one.
#   demo_exit.py --self-test                    no game or data needed
#   demo_exit.py GAME PLAIN_GAME CLOCK_SO DATA  every run twice; PLAIN_GAME has only the C01 patch
# Prints counts only.
import json
import os
import pathlib
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

SCRIPTED = {"tyrian2.c:2231", "tyrian2.c:2244", "tyrian2.c:4270", "tyrian2.c:4275"}
PHASES = [(x, y) for x in range(2) for y in range(3)]

# Updates per demo. Cold run: tools/swarm/C01/README.md. Phases: an earlier separate probe (F06 note).
COLD = {1: 6634, 2: 4992, 3: 2196, 4: 1734}
BY_PHASE = {
    1: [6634, 6629, 6634, 6651, 6632, 7166],
    2: [4989, 5023, 4992, 5023, 5023, 5031],
    3: [2193, 3006, 2196, 3011, 1674, 3012],
    4: [1733, 1734, 1734, 1734, 1734, 1734],
}


def classify(rows, stopped):
    """rows: exit-log rows of one demo. stopped: this script killed the game."""
    if any(r["exit"] == "unexplained" for r in rows):
        return "UNKNOWN: a flag was set by an unlogged branch"
    if not rows or rows[-1]["exit"] != "leave":
        return "harness stop" if stopped else "UNKNOWN: process ended"
    write = next((r for r in rows if r["exit"] == "write"), None)
    if write is None:
        return "UNKNOWN: no exit branch logged"
    before = [r["exit"] for r in rows[:rows.index(write)]]
    site = write["site"]
    if site == "tyrian2.c:2010":
        return "death" if "death" in before else "UNKNOWN: death exit without a death"
    if site == "mainint.c:3447":
        return "end of input"
    if site == "tyrian2.c:2044":
        return "key press"
    if site in SCRIPTED:
        return "scripted exit"
    return f"UNKNOWN: {site}"


def play(game, clock, data, demos=1, first=1, phase=None, key=None, stop=None):
    """Returns ([[rows, ticks]] per demo, stopped). Kills the game after `demos` demos or update `stop`."""
    with tempfile.TemporaryDirectory() as home:
        env = dict(os.environ, HOME=home, XDG_CONFIG_HOME=home, SDL_VIDEODRIVER="dummy",
                   SDL_AUDIODRIVER="dummy", LD_PRELOAD=clock, DEMO_FIRST=str(first))
        for name in ("DEMO_PHASE", "DEMO_KEY_TICK"):
            env.pop(name, None)
        if phase:
            env["DEMO_PHASE"] = "%d,%d" % phase
        if key is not None:
            env["DEMO_KEY_TICK"] = str(key)
        game = subprocess.Popen(
            ["timeout", "300", game, "--no-sound", "--no-joystick", "--no-xmas", "--data=" + data],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=env, text=True)
        runs, stopped = [], False
        for text in game.stdout:
            row = json.loads(text)
            if "run" in row:
                if row["run"] == demos:  # only a build without the exit log gets here
                    break
                while len(runs) <= row["run"]:
                    runs.append([[], []])
                ticks = runs[row["run"]][1]
                assert row["tick"] == len(ticks), row
                ticks.append((row["curLoc"], row["x"], row["y"], row["endLevel"]))
                if stop is not None and row["tick"] == stop:
                    stopped = True
                    break
            elif "exit" in row:
                if row["exit"] == "begin":
                    runs.append([[], []])
                runs[-1][0].append(row)
                if row["exit"] == "leave":
                    assert row["tick"] == len(runs[-1][1]) - 1, row
                    if len(runs) == demos:
                        break
        game.terminate()  # timeout(1) passes this on
        game.stdout.close()
        if game.wait() == 124:
            stopped = True
        return runs, stopped


def input_length(data, demo):
    raw = (pathlib.Path(data) / f"demo.{demo}").read_bytes()
    return sum(int.from_bytes(raw[i:i + 2], "big") for i in range(30, len(raw) - 1, 3))


def still_while_alive(rows, ticks):
    """Longest stretch of updates without movement before any death or exit."""
    end = next((r["tick"] for r in rows if r["exit"] in ("death", "write")), len(ticks))
    best = run = 0
    for i in range(1, end):
        run = run + 1 if ticks[i][1:3] == ticks[i - 1][1:3] else 0
        best = max(best, run + 1 if run else 0)
    return best


def describe(rows, ticks, data):
    begin, last = rows[0], rows[-1]
    write = next((r for r in rows if r["exit"] == "write"), None)
    death = next((r for r in rows if r["exit"] == "death"), None)
    out = f"start=({begin['xf']},{begin['yf']}) last_tick={len(ticks) - 1}"
    if last["exit"] == "leave":
        out += f" input={last['reads']}/{input_length(data, last['demo'])} records={last['records']}"
    if write:
        out += f" first_exit={write['site']}@{write['tick']}"
    if any(r["exit"] == "event-36" for r in rows):
        out += f" event36@{next(r['tick'] for r in rows if r['exit'] == 'event-36')}"
    if death:
        hit = [r for r in rows[:rows.index(death)] if r["exit"].startswith("hit-")][-1]
        out += f" death@{death['tick']} by {hit['exit'][4:]}"
    armor = [begin["armor"]] + [r["armor"] for r in rows if r["exit"] == "armor"]
    return out + f" still_alive_max={still_while_alive(rows, ticks)} armor={'>'.join(map(str, armor))}"


def self_test():
    def r(kind, site=""):
        return {"exit": kind, "site": site}
    begin, leave = r("begin"), r("leave")
    cases = [
        ("death", [begin, r("death"), r("write", "tyrian2.c:2010"), leave], False),
        ("UNKNOWN: death exit without a death", [begin, r("write", "tyrian2.c:2010"), leave], False),
        ("end of input", [begin, r("write", "mainint.c:3447"), r("write", "mainint.c:3712"), leave], False),
        ("scripted exit", [begin, r("event-36"), r("write", "tyrian2.c:2244"), leave], False),
        ("key press", [begin, r("write", "tyrian2.c:2044"), leave], False),
        ("harness stop", [begin, r("death")], True),
        ("UNKNOWN: process ended", [begin, r("death")], False),
        ("UNKNOWN: no exit branch logged", [begin, leave], False),
        ("UNKNOWN: a flag was set by an unlogged branch", [begin, r("unexplained"), leave], False),
    ]
    for want, rows, stopped in cases:
        got = classify(rows, stopped)
        assert got == want, (want, got)
    print(f"ok: self-test, {len(cases)} cases")


def main(game, plain, clock, data):
    jobs = {"cold 1-4": (game, dict(demos=4)), "C01 only": (plain, dict(demos=4))}
    for demo in COLD:
        for phase in PHASES:
            jobs[f"demo {demo} phase {phase}"] = (game, dict(first=demo, phase=phase))
    jobs["control: key at 1000"] = (game, dict(key=1000))
    jobs["control: stop at 1000"] = (game, dict(stop=1000))

    with ThreadPoolExecutor(os.cpu_count()) as pool:
        futures = {name: [pool.submit(play, exe, clock, data, **args) for _ in range(2)]
                   for name, (exe, args) in jobs.items()}
        results = {name: [f.result() for f in pair] for name, pair in futures.items()}

    bad = 0

    def check(ok, text):
        nonlocal bad
        bad += not ok
        print("ok:  " if ok else "FAIL:", text)

    for name, (one, two) in results.items():
        check(one == two, f"{name}: two runs identical")

    def report(name, rows, ticks, stopped, want):
        reason = classify(rows, stopped)
        check(want(reason, len(ticks)), f"{name}: {reason}; {describe(rows, ticks, data)}")

    known = {"death", "end of input", "scripted exit"}
    cold = results["cold 1-4"][0][0]
    check([t for _, t in cold] == [t for _, t in results["C01 only"][0][0]],
          "the exit log does not change the C01 trace of demos 1-4")
    for demo, (rows, ticks) in enumerate(cold, 1):
        report(f"cold demo {demo}", rows, ticks, False,
               lambda why, n: why == ("end of input" if demo == 4 else "death") and n == COLD[demo])
        phase = (rows[0]["xf"], rows[0]["yf"])
        alone = results[f"demo {demo} phase {phase}"][0][0][0]
        check([rows, ticks] == alone, f"cold demo {demo} equals the lone run with phase {phase}")
    for demo in COLD:
        for i, phase in enumerate(PHASES):
            [[rows, ticks]], stopped = results[f"demo {demo} phase {phase}"][0]
            report(f"demo {demo}", rows, ticks, stopped,
                   lambda why, n: why in known and n == BY_PHASE[demo][i])
    for name, want in (("control: key at 1000", "key press"), ("control: stop at 1000", "harness stop")):
        [[rows, ticks]], stopped = results[name][0]
        report(name, rows, ticks, stopped, lambda why, n: why == want)
    print("FAILED" if bad else "all checks passed")
    return bad != 0


if __name__ == "__main__":
    if sys.argv[1:] == ["--self-test"]:
        self_test()
    else:
        sys.exit(main(*sys.argv[1:]))
