# Local MartyPC source build

The only active MartyPC source is `external/martypc`. Desktop launchers and
headless validators use this checkout. Earlier installations, research cores,
and diagnostic binaries are preserved as archives and are not current test
runners.

## Current upstream source

The October 20, 2026 update uses upstream branch `0.5.0/new_vx0`, commit
[`cfc9e35ce4a8c92d9f5ac1782037cc141677b3bf`](https://github.com/dbalsom/martypc/commit/cfc9e35ce4a8c92d9f5ac1782037cc141677b3bf),
dated October 15, 2026. The package version remains **0.5.0**, so the displayed
version alone cannot distinguish this build from older source builds.

The active build now includes **local experimental IBM5160/CGA timing
corrections** on that revision. It is not an official release or an unmodified
upstream build. The corrections account for pending CGA clocks in memory waits,
the captured long CGA wait phase, one-shot PIT refresh edges, and completion of
already accepted DMA requests. Their scope is the stock Intel 8088/divisor-3
configuration; other CPUs, turbo and runtime clock changes are unqualified.

The local corrections also expose a regression in Studio's separate N1/Repeat
**Keep Border Black** timing. Its prior exact pixel-clock phases no longer pass.
The original N1 template is preserved; see [current N1 results](N1_BORDER.md).
The passing eight-write tests do not establish compatibility for that path.

The exact eight changed core files, original/patched hashes and review are
preserved locally in `artifacts/mode-switch-sync/marty-local-cga-patch/`.
Patch SHA256:
`25444dc7c9ad756701606d01576d6ebf9a557ea5b22d635cc3a5e2824ae315c2`.
The previous executable and source files are preserved under
`Old Storage/local-work/martypc-before-local-cga-fix-2026-10-20/`.
No patch was submitted upstream.

This upstream archive's lock contained an absent `xtask` package and its unused
dependencies. Cargo pruned those entries during installation; no retained
dependency version, checksum, or Git revision changed. Both the original
upstream lock and resolved lock are preserved in the installation evidence.
Subsequent desktop builds use the resolved lock with `--locked`.

`external/martypc/INSTALLATION.json` records the installed upstream source and
its local provenance. Each build script also writes a `*.build.json` beside
its executable, recording the executable hash, source revision, core and
observer input hashes, dependency lock, and Rust version. Timing reports from
older commits remain historical evidence; installing a newer build does not
revalidate those reports.

## Build and launch

From the project directory:

```powershell
cmd /c tools\build_martypc.cmd
cmd /c tools\launchers\run_martypc_latest.cmd
```

The desktop build initializes Visual Studio's C++ toolchain and runs:

```text
cargo build --locked --release -p martypc_eframe --bin martypc --features devtools
```

`devtools` enables the upstream diagnostic UI, including video stepping.
The separate, recorded local core changes provide the timing corrections.

The script reads the actual Git HEAD and supplies it through `built`'s
supported process-local metadata overrides, including `GIT_DIRTY=true` when
tracked files differ, so the upstream base and local modifications are not
confused. Build records include hashes of every modified tracked source file.

The executable is `external/martypc/target/release/martypc.exe`. The launcher
sets its working directory to `external/martypc/install` and supplies the
absolute path of `martypc-cga.toml`; running the EXE directly from `target`
can fail to find its configuration. This upstream revision's CLI uses
`--config_file` for that path. Locally generated shortcuts use the same
launcher. To recreate them after moving the project:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/create_martypc_shortcuts.ps1
```

For a build log:

```powershell
cmd /c tools\build_martypc.cmd *> external\marty-toolchain\build-release.log
$LASTEXITCODE
```

## Headless validation

Build the two canonical observers without starting a test:

```powershell
cmd /c tools\validate_imagelock.cmd --build-only
cmd /c tools\validate_startlock.cmd --build-only
```

Their Cargo manifests reference `external/martypc/crates/lib/marty_core` and
`marty_common`. They have separate targets under
`external/research/imagelock-validation/target` and
`external/research/startlock-validation/target`; do not share a target cache
with another copy of the core. The wrappers seed their dependency locks from
the current upstream lock and preserve any previous lock when it changes.
The offline build uses the local dependency cache populated by the desktop
build.

`validate_imagelock` can compare the complete RGBI framebuffer with an expected
image. `validate_startlock` observes the start-line marker. Both explicitly
enable CPU wait states and check that DRAM refresh is active. PIT phases are
master-clock offsets **0 through 11**, without silent masking.

For a COM with an IMGLK001 descriptor, a timing capture can be requested as:

```powershell
cmd /c tools\validate_imagelock.cmd files\REGLOCK.COM 0 45000000 artifacts\current-marty-capture auto --clocking-mode dynamic
```

This is a capture, not proof of correct output. Supply the expected 320 by 200
RGBI index file after `auto` when comparing actual image pixels. Record the
chosen clock mode: the upstream Cycle and Dynamic renderers can produce
different mid-scanline palette observations. The wrapper defaults to Dynamic;
`--clocking-mode cycle` selects the actual Cycle renderer explicitly.
`--cga-phase 0` selects the CGA startup offset; values 0 through 15 are accepted.
Use `--no-debug-video` for ordinary framebuffer comparisons without diagnostic
video markings.

The release gate tests all twelve PIT startup offsets by default. For a short
representative run with registration patterns and a photograph:

```powershell
.venv\Scripts\python.exe tools\validate_mode4_release.py --quick --pit-phases 0 3 6 9 --directory artifacts\current-mode4-gate
```

Add `--staggered` for the staggered template. Use `--cga-phases` to specify
additional CGA offsets. The gate records its clock settings and build
provenance, continues independent cases after a pixel failure, writes
`validation.json`, and exits nonzero if any case fails. CPU waits, active
refresh, sustained frames, exact RGBI pixels, row/frame periods and five/four
DMA-controller transfers per row are required. Full CPU/controller arbitration
and refresh retention use separate diagnostic traces; the per-row counter check
alone does not establish physical RAM retention.

The Python export validators require a current build record and refuse an
executable whose source or recorded hash has changed. A manual check is:

```powershell
.venv\Scripts\python.exe tools\marty_build_provenance.py check imagelock
```

The detailed VRAM observer source from the earlier investigation remains
preserved with its captures. Before reusing it, rebuild it against the active
`external/martypc` checkout in a separate target and record the new provenance.
Do not run its archived executable or silently substitute a different core.

## Configuration and prerequisites

The project configuration is `external/martypc/install/martypc-cga.toml`, with
machine definition `install/configs/machines/cga_studio_5160.toml`. Preserve
these local files, ROM resources, and runtime disk images when updating the
upstream checkout.

The intended test machine is a non-turbo IBM 5160 with 640 KiB, CGA, CPU wait
states and simulated DRAM refresh enabled, RGBI output, and 360 KiB drives.
The local GLaBIOS XT 0.2.6 ROM makes startup convenient; it is not the original
IBM ROM. Use disposable runtime copies for writable mounted disks.

| Component | Location |
| --- | --- |
| Project Python | `.venv/Scripts/python.exe` |
| Rustup proxies and Cargo cache | `external/marty-toolchain/cargo` |
| Rust toolchains | `external/marty-toolchain/rustup` |
| libclang | `external/marty-toolchain/clang/clang/native/libclang.dll` |
| Visual Studio C++ Build Tools | Discovered using Microsoft's `vswhere.exe` |
| Desktop release output | `external/martypc/target/release` |

Build scripts set process-local environment variables. They do not modify the
permanent PATH. Rustup follows the active source's `rust-toolchain.toml` for
the desktop build. The external source, toolchain, and generated captures are
ignored by CGA Image Studio's Git repository.

## Subsequent updates

Inspect local changes, obtain the intended upstream revision, preserve the
previous installation, and rebuild the desktop and validators together.
Do not run `cargo update` merely to update MartyPC: the desktop uses
`--locked` to retain the upstream-selected dependencies. Refresh
`INSTALLATION.json` and inspect the new `*.build.json` records. Retain old
builds as archives, without routing active launchers to them.

A successful compilation or startup smoke check establishes that the emulator
runs. Raster geometry still needs explicit phase and framebuffer checks, and
emulator results require separate comparison with physical CGA hardware.

On October 20, 2026, both canonical headless validators compiled against
`cfc9e35c` using Rust 1.92.0, passed their build-provenance checks, and completed
BIOS startup and COM injection without emulator errors. The smoke ran zero
COM execution cycles and made no raster-timing claim. Logs are preserved under
`artifacts/marty-current-build-smoke/`.

Subsequent pixel checks on the unchanged revision found startup-dependent
palette boundaries in both old eight-write templates. The new templates and
locally corrected core are tested together; see
`docs/research/mode4_vram_read_trial.md` for current results and limitations.
The upstream desktop frontend masks configured PIT phase with `& 3`; the
headless validator calls the clock API directly for all twelve offsets.
