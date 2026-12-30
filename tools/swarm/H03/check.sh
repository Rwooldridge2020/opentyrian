#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
# Checks exit-log.patch and, when given private data, runs the demos.
#   check.sh [DATA_DIR]   needs git, make, a C compiler, Python 3 and SDL2 headers
# DATA_DIR holds tyrian.shp and demo.1 to demo.4. Nothing is written to the repository.
set -eu

rev=26e40a2012903812f16aae5dd6af2be50b96b5cb
here=$(cd "$(dirname "$0")" && pwd)
c01=$here/../C01
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $1" >&2; exit 1; }

python3 -I "$here/demo_exit.py" --self-test

for tree in plain log; do
	mkdir "$tmp/$tree"
	git -C "$(git -C "$here" rev-parse --show-toplevel)" archive "$rev" | tar -x -C "$tmp/$tree"
	(cd "$tmp/$tree" && GIT_CEILING_DIRECTORIES="$tmp" git apply "$c01/trace.patch")
done
(cd "$tmp/log" && GIT_CEILING_DIRECTORIES="$tmp" git apply "$here/exit-log.patch")
echo "ok: patch applies to $rev plus C01"

cflags=$(pkg-config --cflags sdl2) || fail "SDL2 headers not found"
for file in demo mainint tyrian2 varz; do
	for tree in plain log; do
		# shellcheck disable=SC2086
		(cd "$tmp/$tree" && "${CC:-gcc}" -std=iso9899:1999 -O2 -w -DNDEBUG -DTARGET_UNIX $cflags \
			-c "src/$file.c" -o "$tmp/$tree.o")
	done
	cmp "$tmp/plain.o" "$tmp/log.o" || fail "$file.o differs with the flag off"
done
echo "ok: objects are byte-identical with the flag off"

build() {
	EXTRA_CPPFLAGS=$2 make -C "$tmp/$1" -j4 VCS_IDREV='echo trace' > "$tmp/build.log" 2>&1 ||
		{ tail -20 "$tmp/build.log" >&2; fail "build $1"; }
	! grep -q 'warning:' "$tmp/build.log" || fail "warnings in $1"
}
build plain -DTRACE_TICKS
build log '-DTRACE_TICKS -DDEMO_EXIT_LOG'
echo "ok: both builds, no warnings"

[ $# -eq 1 ] || { echo "SKIPPED: demo runs, no data directory given"; exit 0; }
gcc -shared -fPIC -O2 "$c01/fast_clock.c" -o "$tmp/clock.so"
python3 -I "$here/demo_exit.py" "$tmp/log/opentyrian" "$tmp/plain/opentyrian" "$tmp/clock.so" "$(cd "$1" && pwd)"
