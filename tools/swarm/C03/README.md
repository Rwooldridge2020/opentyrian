# C03 · Reference build recipe

    tools/swarm/C03/build-reference.sh [--dry-run] [--data DIR] SRC OUT

Builds a clean checkout `SRC` in a copy under `OUT` and writes `OUT/record.txt` (revision, compiler,
flags, SDL versions, data digests), `commands.txt` and `data.sha256`. No downloads or packaging.
SDL2_net is required, so network support cannot silently drop out.

Run on a clean checkout of `26e40a2`, Ubuntu 24.04 x86_64, GCC 13.3.0, SDL2 2.30.0, SDL2_net 2.2.0.

| Check | Command | Actual |
| --- | --- | --- |
| Dry run (nothing compiled) | `--dry-run` | record written, `mode: dry-run`, no object files |
| Real compile | `--data DIR` | `mode: compiled`, `warnings: 0`, binary passes `--help` |
| Repeat, different `OUT` path | same | identical record, including binary SHA-256 |
| Missing SDL | `PKG_CONFIG_LIBDIR=/nonexistent` | `missing SDL`, exit 1 |
| Dirty tree (negative control) | untracked file added | `dirty source tree`, exit 1 |
| Missing compiler | `CC=nope` | `missing tool: nope`, exit 1 |

Local data: 107 files, manifest SHA-256 `70469f4d45c0407eaff50666fdee25940dcb7c2a9c147b168e97407fa06fae7d`.

Limits: Linux only. Reproducibility was checked on one machine. The binary hash changes with compiler
or SDL version. Flags come from the Makefile defaults; ambient `CFLAGS` and `CPPFLAGS` are ignored.
