#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
# Captures title picture 4 from the C game and prints its size, palette number,
# RGBA length and SHA-256. Linux, git, SDL2 headers (pkg-config) and private data.
#   check.sh DATA_DIR
# The capture stays in a temporary directory and is removed on exit.
set -eu

rev=26e40a2012903812f16aae5dd6af2be50b96b5cb
here=$(cd "$(dirname "$0")" && pwd)
[ $# -eq 1 ] || { echo "usage: check.sh DATA_DIR" >&2; exit 2; }
data=$(cd "$1" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fail() { echo "FAIL: $1" >&2; exit 1; }

mkdir "$tmp/src" "$tmp/home"
git -C "$(git -C "$here" rev-parse --show-toplevel)" archive "$rev" | tar -x -C "$tmp/src"
(cd "$tmp/src" && GIT_CEILING_DIRECTORIES="$tmp" git apply "$here/capture.patch")
EXTRA_CPPFLAGS=-DCAPTURE_TITLE make -C "$tmp/src" -j4 VCS_IDREV='echo capture' > "$tmp/build.log" 2>&1 ||
	{ tail -20 "$tmp/build.log" >&2; exit 1; }

# run NAME [VAR=VALUE]: capture to $tmp/NAME.rgba, report line to $tmp/NAME.txt
run() {
	name=$1
	shift
	env HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/home" SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy \
		TITLE_CAPTURE="$tmp/$name.rgba" "$@" timeout 120 "$tmp/src/opentyrian" \
		--no-sound --no-joystick --no-xmas --data="$data" > /dev/null 2> "$tmp/$name.log" ||
		{ tail -20 "$tmp/$name.log" >&2; fail "run $name"; }
	grep '^title ' "$tmp/$name.log" > "$tmp/$name.txt" || fail "run $name ended without a capture"
}

digest() { sha256sum < "$tmp/$1.rgba" | cut -d' ' -f1; }

run one
run two
run poke TITLE_POKE=1

read -r _ width height palette < "$tmp/one.txt"
bytes=$(($(wc -c < "$tmp/one.rgba")))
[ "$bytes" -eq $((width * height * 4)) ] || fail "$bytes bytes for ${width}x$height"
cmp -s "$tmp/one.rgba" "$tmp/two.rgba" || fail "two runs differ"
[ "$(digest one)" != "$(digest poke)" ] || fail "negative control: digest unchanged"

echo "dimensions: ${width}x$height"
echo "palette: $palette"
echo "rgba_bytes: $bytes"
echo "sha256: $(digest one)"
echo "ok: two runs match; one changed pixel changes the digest"
