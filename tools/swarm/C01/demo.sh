#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
# Optional check in the real game. Linux, SDL2 headers, Python 3 and private data.
#   demo.sh DATA_DIR   (holds tyrian.shp and demo.1 to demo.5)
# Builds the patched game with TRACE_TICKS, lets the title screen start each demo,
# and compares the update where the input runs out with the demo's input length.
# Prints counts only. No game data is written to the repository.
set -eu

rev=26e40a2012903812f16aae5dd6af2be50b96b5cb
here=$(cd "$(dirname "$0")" && pwd)
data=$(cd "$1" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

git -C "$(git -C "$here" rev-parse --show-toplevel)" archive "$rev" | tar -x -C "$tmp"
(cd "$tmp" && GIT_CEILING_DIRECTORIES="$tmp" git apply "$here/trace.patch")
EXTRA_CPPFLAGS=-DTRACE_TICKS make -C "$tmp" -j4 VCS_IDREV='echo trace' > "$tmp/build.log" 2>&1 ||
	{ tail -20 "$tmp/build.log" >&2; exit 1; }
gcc -shared -fPIC -O2 "$here/fast_clock.c" -o "$tmp/clock.so"

mkdir "$tmp/home"
HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/home" SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy \
	LD_PRELOAD="$tmp/clock.so" timeout 300 "$tmp/opentyrian" --no-sound --no-joystick --no-xmas \
	--data="$data" 2> "$tmp/game.log" | python3 -I "$here/demo_check.py" "$data"
