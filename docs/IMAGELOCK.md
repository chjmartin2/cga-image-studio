# Mode Switch image test

The October 20 repair targets **320x200 Mode Switch: 8 and 8 staggered** on a
stock-speed IBM 5160/CGA configuration. The current tests use the local MartyPC
build described in [MARTYPC_BUILD.md](MARTYPC_BUILD.md). That build includes
explicitly recorded local emulator timing corrections; it is not an unmodified
upstream release. Physical CGA hardware has not been validated.

## Use

Restart CGA Image Studio with `run_cga_v167.cmd`, choose **320x200 (4 Colors)
Mode Switch**, select **8** or **8 staggered**, and convert the image again.
Preview, quantizer, COM, ASM and DSK exports use the same measured geometry.
Previously exported COM/DSK files retain their old timing and must be regenerated.
After converting, click **Open in MartyPC** to boot the current result.

For the included Picard diagnostic, first regenerate the disk:

```powershell
.\.venv\Scripts\python.exe tools/build_imagelock.py
.\tools\launchers\run_imagelock.cmd
```

The launcher uses the sole active `external/martypc` installation and a fresh
runtime copy of `files/IMGLCK.DSK`. DOS automatically runs Picard. Escape returns
to DOS; the program also stops after approximately 60 seconds of display.
Type `IMGLCK` to repeat it or `REGLOCK` for the palette registration pattern.

## Timing and geometry

The bitmap is ordinary mode 4: packed two-bit pixels in the standard 16 KiB CGA
banks. Seven visible palette switches divide each row; an eighth write during
blanking supplies the next row's leading palette. This allows all 16 RGBI colors
across the image, not an independent selection of 16 colors at each pixel.

Aligned/even row boundaries are **0, 33, 67, 102, 142, 177, 211, 246, 320**.
Staggered odd rows use **0, 57, 91, 126, 166, 201, 235, 270, 320**.
The eight-write path starts with reenigne's exact 225-byte CPU/CGA/CRTC
normalization routine. It restores standard CRTC geometry, resumes periodic
refresh, then enters the coarse/fine IRQ acquisition. Each frame uses the
CPU/CGA synchronization prefix and reads CGA memory after each refresh burst.
The later Lake interrupt startup is bypassed; the original bytes remain intact
for N1.
It does not rely on the computer powering on with a particular PIT/CGA phase.

Aligned/even rows request five one-shot DMA refreshes, and staggered odd rows
request four. The last refresh drains before the synchronization read. Faster
periodic refresh (divisor 8) runs during overscan; cleanup restores divisor 18.
Staggered PREP keeps refresh active through its bookkeeping before pausing it
for the timed entry.
Aligned first-write spacing is 304 CPU clocks. Staggered spacing alternates
320/288; frame spacing is 79,648 clocks. These are measured schedules, not sums
of nominal instruction timings. The one-write N1 template remains byte-identical,
but its separate **Keep Border Black** timing regresses on this local core;
see [the current N1 results](N1_BORDER.md). The eight-write gates do not
qualify that experimental path.

## Evidence and limits

[The investigation and current acceptance results](research/mode4_vram_read_trial.md)
separate exact framebuffer comparisons, real DOS boot/reentry, CPU/controller
refresh accounting and physical hardware qualification. A successful emulator
launch or stationary picture alone does not pass the pixel test. Earlier
September results describe older templates and are historical.

The supported local emulator configuration is Intel 8088, normal speed, IBM5160,
CGA, CPU wait states and DMA refresh enabled, RGBI output, with title hacks and
ROM patching disabled. Tests use GLaBIOS 0.2.6 rather than an original IBM ROM.
Other CPUs, turbo clocks, CGA revisions and physical memory timing remain unqualified.

## Rebuild

`tools/build_imagelock.py` uses the application's converter and packaged template.
NASM is only required for `--rebuild-template`, which checks the source output
against the calibrated template hash. A changed timing kernel must be measured
before updating the profile.

Generated diagnostics remain under `files/`: `IMGLCK.COM`, `IMGLCK.DSK`,
`IMGLCK.asm`, the source/preview/expected images, `REGLOCK.COM`, and the JSON
manifest. These local DOS disk images and third-party resources are not routine
GitHub publication inputs.
