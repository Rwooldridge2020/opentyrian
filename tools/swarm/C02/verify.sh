#!/bin/sh
# Compare 10,000 draws before and after the patch, then check the counter.
# Usage: tools/swarm/C02/verify.sh   (CC overrides the compiler)
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(git -C "$here" rev-parse --show-toplevel)
base=26e40a2012903812f16aae5dd6af2be50b96b5cb
cc=${CC:-cc}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/before" "$tmp/after"
git -C "$root" archive "$base" src/mtrand.c src/mtrand.h | tar -x -C "$tmp/before"
git -C "$root" archive "$base" src/mtrand.c src/mtrand.h | tar -x -C "$tmp/after"
git -C "$tmp/after" apply "$here/rng-count.patch"

build() { # tree, output, extra flags
	$cc -std=iso9899:1999 -pedantic -Wall -Wextra -Werror -O2 $3 \
		-I"$1/src" "$here/probe.c" "$1/src/mtrand.c" -o "$2"
}
build "$tmp/before" "$tmp/b" ""
build "$tmp/after" "$tmp/off" ""
build "$tmp/after" "$tmp/on" "-DSWARM_RNG_COUNT ${PROBE_FLAGS:-}"
"$tmp/b" > "$tmp/b.txt"
"$tmp/off" > "$tmp/off.txt"
"$tmp/on" > "$tmp/on.txt"
cmp "$tmp/b.txt" "$tmp/off.txt"
cmp "$tmp/b.txt" "$tmp/on.txt"
echo "draws: $(wc -l < "$tmp/b.txt"), identical before / flag off / flag on"
sha256sum < "$tmp/b.txt"
