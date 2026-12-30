#!/usr/bin/env bash
# J07: apply windows-packaging.patch to a temporary copy of HEAD's workflow and run the patched
# package and license-check steps against a fake MSYS2 (stub pacman and ldd, real zip/unzip).
#   tools/swarm/J07/check.sh [patch]
# NO_PATCH=1 runs the unpatched workflow instead (negative control; must FAIL).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(git -C "$here" rev-parse --show-toplevel)
patch=$(realpath "${1:-$here/windows-packaging.patch}")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git -C "$repo" archive HEAD .github | tar -x -C "$tmp"
[ -n "${NO_PATCH:-}" ] || (cd "$tmp" && git apply "$patch")

step() {  # step <name>: print that step's run block
  awk -v want="      - name: $1" '
    $0 == want { found = 1; next }
    found && /^        run: \|$/ { run = 1; next }
    found && !run && /^        run: / { print substr($0, 14); exit }
    run && !/^          / { exit }
    run { print substr($0, 11) }' "$tmp/.github/workflows/windows.yml" |
    sed -e 's/\${{ matrix.arch }}/x86_64/g' -e "s#/tmp/pkgtest#$tmp/case/pkgtest#g"
}
step 'Package (exe + DLLs + game data)' > "$tmp/package.sh"
step 'Extract the package' > "$tmp/extract.sh"
step 'Verify the package contains the license texts' > "$tmp/verify.sh"
grep -q zip "$tmp/package.sh"

mkdir "$tmp/stub"
cat > "$tmp/stub/pacman" <<'STUB'
#!/bin/sh
# -Qqo <file>: owning package.  -Qlq <pkg>: its file list.
case $1 in
  -Qqo) cat "$FAKE/owner/$(basename "$2")" ;;
  -Qlq) cat "$FAKE/list/$2" ;;
  *) exit 2 ;;
esac
STUB
cat > "$tmp/stub/ldd" <<'STUB'
#!/bin/sh
case $1 in
  *SDL3.dll) echo "  KERNEL32.DLL => /c/Windows/System32/KERNEL32.DLL (0x0)" ;;
  *) echo "  SDL2.dll => $MINGW_PREFIX/bin/SDL2.dll (0x0)"
     echo "  SDL2_net.dll => $MINGW_PREFIX/bin/SDL2_net.dll (0x0)" ;;
esac
STUB
chmod +x "$tmp/stub/"*

setup() {  # setup <sdl2 package suffix>: fresh fake install and source tree
  c=$tmp/case; rm -rf "$c"
  export FAKE=$c/fake MINGW_PREFIX=$c/ucrt64
  mkdir -p "$c/src/data" "$c/src/doc" "$FAKE/owner" "$FAKE/list" "$MINGW_PREFIX/bin" "$c/pkgtest"
  for f in opentyrian.exe COPYING data/x doc/tyrian-freeware-license.txt; do echo x > "$c/src/$f"; done
  add SDL2.dll "p-$1" "$1/LICENSE.txt"
  add SDL2_net.dll p-SDL2_net SDL2_net/LICENSE.txt
  if [ "$1" = sdl2-compat ]; then add SDL3.dll p-sdl3 sdl3/LICENSE.txt; fi
}
add() {  # add <dll> <package> <license path under share/licenses>
  echo x > "$MINGW_PREFIX/bin/$1"
  echo "$2" > "$FAKE/owner/$1"
  mkdir -p "$MINGW_PREFIX/share/licenses/${3%/*}"
  echo "text of $2" > "$MINGW_PREFIX/share/licenses/$3"
  printf '%s\n' "$MINGW_PREFIX/bin/$1" "$MINGW_PREFIX/share/licenses/" \
    "$MINGW_PREFIX/share/licenses/${3%/*}/" "$MINGW_PREFIX/share/licenses/$3" > "$FAKE/list/$2"
}
rename() {  # rename <package> <old> <new>
  local d=$MINGW_PREFIX/share/licenses
  mkdir -p "$d/${3%/*}"; mv "$d/$2" "$d/$3"; sed -i "s#$d/$2\$#$d/$3#" "$FAKE/list/$1"
}
run() {  # run <script>
  (cd "$tmp/case/src" && PATH="$tmp/stub:$PATH" bash -eo pipefail "$tmp/$1") > "$tmp/$1.log" 2>&1
}
all() { run package.sh && run extract.sh && run verify.sh; }
texts() {  # every expected license text reached the archive unchanged
  for n in "$@"; do
    grep -qx "text of p-${n#*=}" "$tmp/case/pkgtest/opentyrian/licenses/${n%=*}.txt" || return 1
  done
}

bad=0
report() { if [ "$1" = 0 ]; then echo "ok   $2"; else echo "FAIL $2"; bad=1; fi; }
pass() { if all && texts "${@:2}"; then report 0 "$1"; else report 1 "$1"; fi; }
fail() { if run package.sh; then report 1 "$1 (accepted)"; else report 0 "$1"; fi; }
compat=(SDL2=sdl2-compat SDL2_net=SDL2_net SDL3=sdl3)

setup sdl2-compat; pass "sdl2-compat: SDL2, SDL2_net, SDL3 texts and SDL3.dll" "${compat[@]}"
[ -f "$tmp/case/pkgtest/opentyrian/SDL3.dll" ]; report $? "SDL3.dll is in the archive"
setup SDL2; pass "classic SDL2 package, no SDL3" SDL2=SDL2 SDL2_net=SDL2_net
setup sdl2-compat; rename p-sdl2-compat sdl2-compat/LICENSE.txt other/COPYING.md
pass "renamed license directory and file" "${compat[@]}"
for p in p-sdl2-compat p-SDL2_net p-sdl3; do
  setup sdl2-compat; sed -i '/share\/licenses\/.*LICENSE/d' "$FAKE/list/$p"; fail "$p lists no license"
done
setup sdl2-compat; rm "$MINGW_PREFIX/share/licenses/SDL2_net/LICENSE.txt"; fail "listed license file absent"

for n in SDL2 SDL2_net SDL3; do
  setup sdl2-compat; run package.sh && run extract.sh && : > "$tmp/case/pkgtest/opentyrian/licenses/$n.txt"
  if run verify.sh; then report 1 "verify step: empty $n.txt (accepted)"; else report 0 "verify step: empty $n.txt"; fi
done

[ $bad = 0 ] && echo PASS || { echo FAIL; exit 1; }
