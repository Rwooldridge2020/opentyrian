#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
# Checks trace.patch against the pinned C revision. Needs git and a C compiler.
# The game objects are also compared when SDL2 headers are installed.
set -eu

rev=26e40a2012903812f16aae5dd6af2be50b96b5cb
here=$(cd "$(dirname "$0")" && pwd)
cc=${CC:-gcc}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fail() { echo "FAIL: $1" >&2; exit 1; }

mkdir "$tmp/old" "$tmp/new"
git -C "$(git -C "$here" rev-parse --show-toplevel)" archive "$rev" | tar -x -C "$tmp/old"
cp -R "$tmp/old/." "$tmp/new"
(cd "$tmp/new" && GIT_CEILING_DIRECTORIES="$tmp" git apply "$here/trace.patch")
echo "ok: patch applies to $rev"
grep -n 'TRACE_TICK' "$tmp/new/src/tyrian2.c"

stub() { "$cc" -std=c99 -Wall -Wextra -Werror -I"$tmp/new/src" "$@" "$here/stub.c" -o "$tmp/stub"; }
line() { echo "{\"run\":0,\"tick\":$1,\"early\":$2,\"curLoc\":$3,\"x\":0,\"y\":0,\"endLevel\":0}"; }

stub -DTRACE_TICKS
{ line 0 0 1; line 1 0 2; } > "$tmp/want"
"$tmp/stub" pause > "$tmp/got" 2> "$tmp/counts"
cat "$tmp/got" "$tmp/counts"
cmp "$tmp/want" "$tmp/got" || fail "pause trace"
grep -qx 'updates=2 presentations=3' "$tmp/counts" || fail "pause counts"
echo "ok: STUB pause, 2 updates and 3 presentations give ticks 0 and 1"

{ line 0 1 1; line 1 0 2; } > "$tmp/want"
"$tmp/stub" help > "$tmp/got" 2> "$tmp/counts"
cat "$tmp/got" "$tmp/counts"
cmp "$tmp/want" "$tmp/got" || fail "help trace"
grep -qx 'updates=2 presentations=1' "$tmp/counts" || fail "help counts"
echo "ok: STUB help, 2 updates and 1 presentation give ticks 0 and 1"

stub -DTRACE_TICKS -DHOOK_AT_PRESENT
"$tmp/stub" pause > "$tmp/got" 2> /dev/null
[ "$(wc -l < "$tmp/got")" -eq 3 ] || fail "negative control should give 3 lines"
echo "ok: NEGATIVE CONTROL, a hook on presentation gives 3 lines, not 2"

stub
"$tmp/stub" pause > "$tmp/got" 2> /dev/null
[ ! -s "$tmp/got" ] || fail "output without the flag"
echo "ok: no output without TRACE_TICKS"

if cflags=$(pkg-config --cflags sdl2 2>/dev/null); then
	for tree in old new; do
		# shellcheck disable=SC2086
		(cd "$tmp/$tree" && "$cc" -std=c99 -O2 -w -DNDEBUG -DTARGET_UNIX $cflags -c src/tyrian2.c -o "$tmp/$tree.o")
	done
	cmp "$tmp/old.o" "$tmp/new.o" || fail "flag-off object differs"
	echo "ok: tyrian2.o is byte-identical with the flag off"
else
	echo "SKIPPED: object comparison, SDL2 headers not found"
fi
