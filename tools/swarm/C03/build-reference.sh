#!/bin/sh
# Build the C reference from a clean checkout and record what produced it.
# No downloads, no packaging.  The source tree is never written to.
#
# Usage: build-reference.sh [--dry-run] [--data DIR] SRC OUT
#   SRC     clean git checkout of the C fork
#   OUT     directory to create; must not exist
#   --data  local game data to fingerprint (names and SHA-256 only)
set -eu
fail() { echo "build-reference: $*" >&2; exit 1; }

dry=0 data=
while [ $# -gt 0 ]; do
	case $1 in
		--dry-run) dry=1 ;;
		--data) [ $# -ge 2 ] || fail "--data needs a directory"; data=$2; shift ;;
		-*) fail "unknown option $1" ;;
		*) break ;;
	esac
	shift
done
[ $# -eq 2 ] || fail "usage: build-reference.sh [--dry-run] [--data DIR] SRC OUT"
src=$1 out=$2

unset CPPFLAGS CFLAGS LDFLAGS LDLIBS EXTRA_CPPFLAGS MAKEFLAGS MFLAGS
cc=${CC:-cc}
pkg=${PKG_CONFIG:-pkg-config}
for tool in git make sha256sum "$cc" "$pkg"; do
	command -v "$tool" >/dev/null || fail "missing tool: $tool"
done

src=$(git -C "$src" rev-parse --show-toplevel) || fail "not a git checkout: $1"
dirty=$(git -C "$src" status --porcelain --untracked-files=normal)
[ -z "$dirty" ] || fail "dirty source tree:
$dirty"
rev=$(git -C "$src" rev-parse HEAD)

for lib in sdl2 SDL2_net; do
	"$pkg" --exists "$lib" || fail "missing SDL: pkg-config cannot find $lib (Debian: libsdl2-dev libsdl2-net-dev)"
done
[ -z "$data" ] || [ -d "$data" ] || fail "no such data directory: $data"

[ ! -e "$out" ] || fail "output already exists: $out"
mkdir -p "$out"
out=$(cd "$out" && pwd)
mkdir "$out/src"
git -C "$src" archive "$rev" | tar -x -C "$out/src"

# Fixed version string, so it does not depend on tags in the build copy.
# (Do not pass EXTRA_CPPFLAGS here: it would override the Makefile's own.)
run_make() {
	make -C "$out/src" CC="$cc" PKG_CONFIG="$pkg" WITH_NETWORK=true \
		VCS_IDREV="echo $(echo "$rev" | cut -c1-12)" "$@"
}

run_make -n opentyrian > "$out/commands.txt"
for flag in -DWITH_NETWORK -DOPENTYRIAN_VERSION; do
	grep -q -e "$flag" "$out/commands.txt" || fail "compile command lacks $flag"
done
{
	echo "revision: $rev"
	echo "host: $(uname -srm)"
	echo "compiler: $("$cc" --version | head -n 1)"
	echo "target: $("$cc" -dumpmachine)"
	echo "sdl2: $("$pkg" --modversion sdl2)"
	echo "sdl2_net: $("$pkg" --modversion SDL2_net)"
	echo "compile: $(grep -m 1 -e ' -c -o obj/' "$out/commands.txt" | sed "s|$out|OUT|g")"
	echo "link: $(grep -e ' -o opentyrian ' "$out/commands.txt" | sed 's| obj/[^ ]*\.o| OBJ|; s| obj/[^ ]*\.o||g')"
} > "$out/record.txt"

if [ -n "$data" ]; then
	(cd "$data" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum) > "$out/data.sha256"
	[ -s "$out/data.sha256" ] || fail "data directory is empty: $data"
	echo "data_files: $(wc -l < "$out/data.sha256")" >> "$out/record.txt"
	echo "data_manifest_sha256: $(sha256sum < "$out/data.sha256" | cut -d' ' -f1)" >> "$out/record.txt"
else
	echo "data_files: not provided" >> "$out/record.txt"
fi

if [ "$dry" -eq 1 ]; then
	echo "mode: dry-run (nothing compiled)" >> "$out/record.txt"
else
	run_make -j"$(getconf _NPROCESSORS_ONLN)" opentyrian > "$out/build.log" 2>&1 ||
		{ tail -n 20 "$out/build.log" >&2; fail "compile failed, see $out/build.log"; }
	echo "mode: compiled" >> "$out/record.txt"
	echo "warnings: $(grep -c 'warning:' "$out/build.log" || true)" >> "$out/record.txt"
	echo "binary_sha256: $(sha256sum < "$out/src/opentyrian" | cut -d' ' -f1)" >> "$out/record.txt"
fi
cat "$out/record.txt"
