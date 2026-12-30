# J07 · Windows packaging: proposed repair

Base `26e40a2`. Proposal only: `.github/` is not modified on this branch.

- `windows-packaging.patch`: apply at the repo root with `git apply`.
- `check.sh`: runs the patched steps against a fake MSYS2 install.

## Cause (F01)
MSYS2's SDL2 is now `sdl2-compat`, whose license is under `share/licenses/sdl2-compat/`. The packaging
step hard-coded `share/licenses/SDL2/LICENSE.txt`.

## Change
- License paths come from `pacman -Qlq` of the package that owns each DLL (`pacman -Qqo`), so a renamed
  package or file is followed. No license file, or a listed file that is absent, fails the step.
- When the owner of `SDL2.dll` is `sdl2-compat`, `SDL3.dll`, its non-system DLLs and the SDL3 license are
  bundled too. `ldd` on the exe cannot see a DLL that is loaded at run time.
- A new step, after extraction, requires non-empty `SDL2.txt` and `SDL2_net.txt` (and `SDL3.dll` plus
  `SDL3.txt` with sdl2-compat). No existing step is skipped or weakened.

## Checks
- `check.sh`: 11 cases pass (both layouts, renamed file, four missing-license cases, three empty texts).
- Negative controls: `NO_PATCH=1` (original workflow) fails the first case; the patch with the
  missing-license `return 1` changed to `return 0` fails.
- The patched YAML loads with PyYAML.

## Not verified
Nothing ran on Windows or MSYS2: `pacman` and `ldd` are stubs. Unconfirmed until a CI run: the real
`pacman -Qlq` layout of `sdl2-compat`, `SDL2_net` and SDL3, and that the packaged exe starts using only
its own DLLs. The "clean directory" step inherits MSYS2's `PATH`, so it does not prove that last point.
The arm64 job reaches this step only after J08.
