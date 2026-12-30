#!/usr/bin/env bash
# J08: verify write-only-globals.patch on a temporary copy of HEAD. src/ is never touched.
# Needs gcc, objdump, SDL2 + SDL2_net headers. Optional: CLANG_TIDY=<clang-tidy 23 binary>.
#   SDL_CFLAGS='-I/path/to/SDL2' CLANG_TIDY=/path/to/clang-tidy tools/swarm/J08/check.sh [patch]
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(git -C "$here" rev-parse --show-toplevel)
patch=$(realpath "${1:-$here/write-only-globals.patch}")
sdl=${SDL_CFLAGS:-$(pkg-config sdl2 SDL2_net --cflags)}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/old" "$tmp/new"
git -C "$repo" archive HEAD src | tar -x -C "$tmp/old"
git -C "$repo" archive HEAD src | tar -x -C "$tmp/new"
(cd "$tmp/new" && git apply "$patch")

common=(-std=iso9899:1999 -pedantic -Wall -Wextra -Wno-missing-field-initializers -DTARGET_UNIX -DWITH_NETWORK '-DTYRIAN_DIR="x"')
fail=0
for f in "$tmp"/new/src/*.c; do
  # shellcheck disable=SC2086
  gcc "${common[@]}" -Wno-format-truncation -Werror -O0 -g3 $sdl -c "$f" -o "$tmp/x.o" || fail=1
done
echo "gcc debug -Werror: $([ $fail = 0 ] && echo ok || echo FAIL)"

# Removing dead stores must not change optimised machine code.
for f in game_menu lds_play nortsong opl starlib; do
  for side in old new; do
    # shellcheck disable=SC2086
    (cd "$tmp/$side" && gcc "${common[@]}" -w -O2 -DNDEBUG $sdl -c "src/$f.c" -o "$tmp/$side.o")
    objdump -d --no-show-raw-insn "$tmp/$side.o" | tail -n +4 > "$tmp/$side.s"
  done
  if cmp -s "$tmp/old.s" "$tmp/new.s"; then echo "$f -O2 text identical"; else echo "$f -O2 text DIFFERS"; fail=1; fi
done

if [ -n "${CLANG_TIDY:-}" ]; then
  for net in -DWITH_NETWORK -UWITH_NETWORK; do
    for mode in -UNDEBUG -DNDEBUG; do
      for f in "$tmp"/new/src/*.c; do
        # The extra check only satisfies clang-tidy's "at least one check" rule.
        # shellcheck disable=SC2086
        "$CLANG_TIDY" '--checks=-*,clang-diagnostic-*,bugprone-bad-signal-to-kill-thread' "$f" -- \
          "${common[@]}" -Werror -ferror-limit=0 $net $mode $sdl > "$tmp/tidy.log" 2>&1 ||
          { grep -E 'error:' "$tmp/tidy.log" || cat "$tmp/tidy.log"; fail=1; }
      done
    done
  done
  echo "Clang front end ($("$CLANG_TIDY" --version | grep -o 'version [0-9.]*')), 4 host variants: done"
else
  echo "CLANG_TIDY unset: Clang 23 check SKIPPED"
fi
[ $fail = 0 ] && echo PASS || { echo FAIL; exit 1; }
