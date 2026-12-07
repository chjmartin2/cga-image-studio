# Mode Switch synchronization investigation

The owner reported failure on an IBM 5160 with physical CGA and asked for reenigne's proposed
VRAM-read synchronization, without a larger acquisition rewrite.
**Current local result:** both eight-write profiles pass 384 startup-phase
cases and 54,912 exact frames, plus 40 real DOS launches and 440 exact frames
with consistent horizontal registration. The source checkout includes the
author-normalizer aligned template and the staggered late-PREP template.
The emulator is
based on `cfc9e35c` with eight explicitly recorded local core corrections; it is
not an unmodified upstream release. Previously published binaries are unchanged.

DOS tests check five invocations in each of eight cases, with no CPU reset
between invocations. Every invocation has the same geometry, and every case
returns to the completion message and DOS prompt. Native desktop startup and
disk loading also pass; those logs are not a visual raster qualification.
Physical IBM5160 hardware remains unverified. The focused application, ASM
export, Marty link and Mode Switch UI checks pass 33 tests. The Tk UI suite
still prints pre-existing queued-callback teardown warnings.

The separate N1/Repeat **Keep Border Black** path regresses on this corrected
core. All 15 current cases (900 frames) fail exact image/border comparison,
including the formerly exact Cycle phases 0/1/2. An unpatched reconstruction
of the same upstream revision passes the identical standard Cycle-0 fixture.
No N1 timing candidate passed; its original production bytes are retained.
See [N1 current status](../N1_BORDER.md) and
`artifacts/mode-switch-sync/final-n1-regression/COMPATIBILITY-WORK.md`.
The eight-write results below do not qualify N1.

Another 192 load/entry combinations pass 27,456 exact frames: eight entry
padding counts, three load segments and four representative PIT offsets in
both modes. These comprise 184 fresh cases and eight explicitly reused phase
cases. The final application export gate independently passes 24 cases and
3,432 frames, including photographs, all-index registration, exact row/frame
cadence and five/four DMA-controller increments per row. The final staggered
gates were rerun after the PREP reorder; aligned evidence is reused only after
proving its complete binary unchanged.

Current evidence is under `artifacts/mode-switch-sync/`:

- `quiet-raster/author-entry/provenance.json` and `README.md`
- `quiet-raster/boot-reentry-author/report.json` (aligned) and
  `quiet-raster/boot-reentry-late-prep/report.json` (staggered)
- `quiet-raster/final-author-entry/` (aligned) and `quiet-raster/final-late-prep/`
  (staggered, with explicit byte-identical aligned reuse)
- `final-author-canonical/aligned/validation.json` and
  `final-late-prep-canonical/staggered/validation.json`
- `quiet-raster/dma-coverage-compact/RESULTS-FINAL.md`
- `native-author-entry-smoke/README.md`
- `marty-local-cga-patch/manifest.json` and `INDEPENDENT-REVIEW.md`

The sections below preserve the investigation in chronological order.
Statements about candidates not being installed describe those earlier stages.

## Current implementation

The startup executes reenigne's exact 225-byte CPU/CGA/CRTC normalizer
(original Lake COM addresses 0182h through 0262h), relocated to 4800h.
It then programs standard mode-4 CRTC geometry and resumes periodic refresh
before waiting for two VSYNC edges. The later Lake interrupt startup is
bypassed. The original Lake bytes and N1 binary remain intact. The copied
normalizer's SHA-256 is
`764759fc5820d90f04d12afcc21065d1845615d7ef747c1d75bdff6ebc5b8403`.

The CPU/CGA prefix also runs at acquisition and frame entry. Each raster
row requests a bounded refresh burst, lets the final DMA operation drain,
then reads CGA VRAM before the next row. The read uses the CGA wait mechanism
reenigne described; controlled refresh keeps later DMA from moving palette
writes away from that relationship. Aligned/even rows use five transfers.
Odd staggered rows use four and relocate one existing NOP after their burst,
so their visible boundaries shift by 24 logical pixels without accumulating
frame drift.

Staggered mode keeps periodic refresh active during PREP's existing timer,
vector and interrupt bookkeeping. Its unchanged quieting block runs immediately
before STI/HLT instead. This moves the last refresh about 161 CPU clocks later
without moving MAIN or the first raster burst. It corrects a measured 2.010800 ms
128-row boundary interval; the final upper bound is 1.977276 ms. The active
raster, author prefix, geometry and refresh divisors are unchanged.

The initial divisor-18 overscan candidate was rejected despite perfect pixels.
A matched trace measured a 128-row handoff interval of 2.195–2.201 ms, exceeding
the conditional 2 ms refresh model; the 256-row/4 ms model also failed. The
installed candidate uses divisor 8 during overscan and restores 18 at DOS exit.
The complete Lake startup was also rejected: despite exact pixels, it left
refresh quiet for about 4.8 ms. The bounded author normalizer reduces the
measured longest consecutive CPU refresh-service gap there to 1,636 CPU
clocks, about 0.343 ms.

Bypassing all initial CRTC normalization did not work either. That candidate
passed raw-COM tests but selected three horizontal origins across real DOS
launches, shifting by 0, 8 or 16 logical pixels. Its CPU/CGA phase and relative
palette-write timing were identical; the CRTC line origin was not. Reinstating
the author's exact normalizer fixes those repeated-launch shifts without
retuning the raster or expected geometry.

The final continuous DOS refresh captures cover acquisition, every displayed
frame, cleanup and return to DOS. CPU refresh-service timing and actual
controller address accounting are separate checks. Periodic-refresh
controller/CPU accounting already disagrees before COM entry; it is not valid
to force those sequences into one-to-one correspondence. Actual-address RAM
coverage remains **unproven**. Conditional CPU-arbitration row-age bounds
must not be presented as physical hardware qualification.

Each capture includes 99,976 measured CPU clocks before COM entry and 60,018
after the actual DOS exit request, with 35,424,858 continuous clocks and no
gaps. All 11 complete frames in each capture match the expected pixels.
Under the explicitly stated assumption that each complete CPU refresh
arbitration advances one physical refresh address, the tested upper bounds
pass for both modes:

| Mode and model | Acquisition/first frame | Frame handoffs | Cleanup |
| --- | --- | --- | --- |
| Aligned, 128 rows / 2 ms | 1.937676 ms | 1.887600 ms | 1.940610 ms |
| Staggered, 128 rows / 2 ms | 1.972038 ms | 1.977276 ms | 1.940610 ms |
| Aligned, 256 rows / 4 ms | 3.868648 ms | 3.530057 ms | 3.871581 ms |
| Staggered, 256 rows / 4 ms | 3.868648 ms | 3.774152 ms | 3.871581 ms |
| Aligned, 512 rows / 8 ms | 7.730800 ms | 6.785429 ms | 7.732895 ms |
| Staggered, 512 rows / 8 ms | 7.730800 ms | 7.402267 ms | 7.732895 ms |

These conditional address models do not certify the installed DRAM parts,
motherboard wiring or the emulator's unreconciled controller addresses.

## Original minimal-read trial (historical)

Assemble `tools/imagelock.asm` with `-DCGA_FRAME_READ=1` to add only this
sequence at `image_irq`, before restarting PIT1 refresh:

```asm
mov ax,0B800h
mov es,ax
mov al,[es:0000h]
```

This reads CGA memory for its bus wait, discards the byte and leaves VRAM intact.
The existing handler subsequently resets ES for its interrupt-vector update.
There is no new multiplication sequence, CRTC setup or per-line schedule.
`-DCGA_PROBE_READ=1` optionally adds the same read before the acquisition
status sample, so acquisition observes the CGA after a memory access too.
Neither flag is enabled for the packaged templates.

The suggestion is a hypothesis, not a guarantee that one read suffices with
this program's existing acquisition and refresh schedule. Reenigne's
[CGA lockstep explanation](https://www.reenigne.org/blog/adventures-in-cga-lockstep/)
also distinguishes fixed-within-run timer timing from repeatable CPU/CGA phase.
The current trial follows the more recent explanation supplied by the owner.

## What was measured

The unchanged local MartyPC core at
`6f9ac9c0ab643c371931bd8a993152c2598d9f42` used cycle CGA clocking, CPU waits,
active raster refresh, a normal-speed 8088 and fixed CGA startup phase zero.
PIT offsets 0, 3, 6 and 9 are **master-clock ticks**, covering the four
representative groups. The previous validator silently masked offsets to 0–3;
it now accepts 0–11 and records its selected clock mode.

The pattern uses bitmap index zero and different background colors at every
palette write. Boundaries come from completed display buffers, not OUT
instruction endpoints. These are geometry probes, not all-index acceptance.

The matched acquisition/frame read produced 326 completed frames. Each run was
stationary, with 304 CPU clocks per row and 79,648 per frame, but the seven
visible boundaries still varied across phase groups:

| PIT offset | Palette transition x positions, logical pixels |
| --- | --- |
| 0 | 20, 60, 107, 153, 203, 243, 284 |
| 3 | 21, 61, 109, 156, 204, 244, 285 |
| 6 | 20, 61, 107, 154, 203, 244, 284 |
| 9 | 20, 61, 109, 155, 203, 244, 284 |

The frame-only read also failed to converge. Moving the ES setup into PREP to
make the read the first IRQ instruction introduced within-run jitter and was
not retained. The larger three-read/CRTC experiments were set aside when the
owner narrowed the scope.

## Hardware comparison

Local packet:
`artifacts/mode-switch-sync/hardware-read-trial/CGA-frame-read-trial.zip`.

- `CONTROL.COM`: current timing with the registration pattern.
- `FRAMERD.COM`: only the frame-entry read.
- `MATCHRD.COM`: frame-entry read plus the matching acquisition read.

Copy the COM files to an existing DOS disk. Escape or about 60 seconds returns
to DOS. Compare repeated DOS launches and cold power starts on the same machine.
Record whether boundaries remain stationary within a run and return to the
same positions across runs. An overall offset versus CONTROL is expected
because the added instructions take time; alignment to image pixels would
still need tuning after repeatability is established.

The packet includes instructions and hashes, with no DOS, ROM or emulator.
Both trial COMs are byte-identical to the geometry probes measured above.
Results from these trial COMs and the CGA card revision are pending.
Raw captures and deferred experiments remain under ignored
`artifacts/mode-switch-sync/experiment/`.

## Follow-up in MartyPC, October 20

The owner requested a working result in MartyPC before another hardware trial.
The following additional checks used the unchanged `6f9ac9c0` core, Cycle
clocking, enabled CPU waits, and active raster refresh. None is a passing
application timing profile:

- A final byte read after the timer/vector writes, at 16 padding positions,
  with and without a prefetch-clearing jump.
- A word read at the same address.
- Reenigne's published CPU/CGA prefix, using the original `03,03,00` scratch
  bytes and `MUL CL` sequence, without a new CRTC initializer.
- A byte read immediately before visible row zero, after the eight preroll
  rows. This disturbed the early row periods before they settled to 304
  clocks; moving one NOP between the first two gaps did not resolve it.

The observer confirms the canonical reads return `03,03,00`. PIT offsets 0
and 6 reach the same reported beam positions after that prefix and through
the PIT1 restart, but their first visible palette writes differ by 12 master
clock dots. This localizes that divergence to the refresh/preroll interval.
Beam positions are rounded to two dots in this graphics mode; equal beam
positions alone are not proof of identical internal CGA phase.

MartyPC also calculates a fractional PIT offset for refresh scheduling which
`machine.rs` currently ignores. An isolated diagnostic correction subtracts the
elapsed fraction from the initial DMA countdown; it leaves the recurring
76-clock refresh period unchanged. Across 24 reference/corrected-core runs and
2,930 completed frames, it reduced the canonical program's large phase-group
offset but did not produce matching geometry across phases. This is a timing
defect candidate, not a validated emulator repair or application fix.

To separate the remaining discrepancy from application integration, a minimal
COM includes the author's unchanged `lockstep 1` macro directly from
`defaults_common.asm`. Sixteen runs combine entry padding 0, 1, 7, and 31 with
PIT offsets 0, 3, 6, and 9. Immediately after the final MUL, before CRTC
normalization or any application timer restart, the core's actual
`CGA cycles % 16` is 15 in ten cases and 14 in six. The scratch reads are
correct. This reproduces incomplete convergence without CGA Image Studio's
raster code; it does not by itself identify which emulator behavior differs
from hardware.

The measured MUL durations, 72 clocks for AL=03 and 70 for AL=00 with CL=1,
agree with the fuller timing formula in the author's
`8088/demo/cga/span/span.txt`. Multiplication timing is therefore not established
as the cause. Changing wait tables or instruction timings until the image
matches would not be sufficient validation.

The application templates and installed emulator remain unchanged. A working
MartyPC result, staggered-mode qualification, and physical hardware
qualification are still outstanding.

Raw candidates and display buffers are under
`artifacts/mode-switch-sync/marty-fix/`; instruction observations are under
`artifacts/mode-switch-sync/vram-read-observer/`. The standalone author-code
reproduction is in that directory's `original-lockstep/` subfolder. These are
local research artifacts, not release downloads.

## Latest upstream build: October 20 retest

The sole active MartyPC installation is now upstream development revision
`cfc9e35ce4a8c92d9f5ac1782037cc141677b3bf` (October 15), package version 0.5.0.
The following results use fresh observers built against that revision.
Old emulator executables were not used. **The mode-switch repair is still
unresolved; none of these trials qualifies a new application template.**

Fresh packaged exports exercise all four bitmap indices on every row.
Both aligned and staggered output is stationary, but palette boundaries
depend on PIT startup phase and fail the application's expected RGBI pixels.
For aligned registration images at PIT offsets 0/3/6/9, every completed frame
has 2,800/4,400/11,200/7,200 mismatching dots. Staggered counts are
3,000/4,400/11,000/7,200. Row periods, frame periods, active CPU waits,
PIT1 refresh and paired low-resolution dots all pass.

The original CONTROL, FRAMERD and MATCHRD COMs were repeated in normal Dynamic
clocking. The matching acquisition/frame read still produces four different
boundary layouts. Moving the read after timer bookkeeping or into the final
preroll row does not resolve this. These variants remain isolated artifacts.

### Independent checks

The complete, unchanged author `lockstep 1` macro was tested at all sixteen
CGA startup offsets, with quiet refresh, correct scratch bytes and `CL=1`.
On unmodified current Marty, it reaches three internal phases after the last
MUL: 14, 15 and 0. Executing the remaining CRTC-normalization loop does not
remove the discrepancy: all sixteen runs return, at phases 1, 2 and 3.
This reproduces the issue without the application raster, but does not by
itself identify the remaining emulation or integration error.
The entire 225-byte macro expansion is byte-identical to the one in the
shipped Lake COM, including setup and normalization. The author's callers
do not establish an additional register or queue prerequisite.

CPU cycle traces were compared with the primary hardware-generated
[SingleStepTests 8088 data](https://github.com/SingleStepTests/8088/tree/aea84484abc79d09639d855b7b0ab32bc9e4dbeb).
The ordinary MUL timings and the relevant LODSB prefetch/bus schedules agree.
The first warm-up MUL takes 73 actual CPU cycles; an earlier observer reported
75 using machine/device update boundaries. Later MUL values 72/72/70 are
unchanged. Instruction durations must be taken from the CPU trace when
prefetch crosses an observation boundary.

### Isolated emulator diagnostics

Three private diagnostics were built from the same current upstream source.
They were never installed or selected by application launchers.

1. Passing the complete device timestamp for read waits instead of
   `instr_elapsed` only translates the three final phases.
2. Applying that timestamp to both memory read/write waits, and including
   the bus's pending CGA clocks, corrects an independent throughput check.
   `instr_elapsed` resets after RAM accesses even though those accesses do
   not advance the CGA, so it is not a valid elapsed timestamp for subsequent
   CGA waits in the same instruction.
3. Adding the separately derived fractional PIT adjustment to the initial
   refresh countdown still does not fix the application. The recurring
   refresh period is unchanged.

For diagnostic 2, RAM REP MOVSW remains 75 master-clock dots per word.
CGA REP MOVSW changes from 108 to approximately 112, agreeing with
[reenigne's published hardware measurement](https://www.reenigne.org/blog/the-cga-wait-states/).
This supports the timestamp correction, but is not sufficient qualification:
the author's lockstep macro still has two final phases and the application
still fails phase convergence.

Another independent hardware observation also holds: long strings of
`STOSW NOP NOP` and `STOSW NOP` have equal throughput. On both unchanged
Marty and diagnostic 2, the incremental 256-to-512-word measurement is
96 master-clock dots per word for either sequence, with refresh quiet.
This check supplies no further correction to the remaining discrepancy.

Diagnostics 2 and 3 each ran the same twelve application cases
(CONTROL/FRAMERD/MATCHRD at PIT offsets 0/3/6/9), with Dynamic clocking and
debug video disabled. Their 1,269 and 1,239 completed frames respectively are
stationary with correct cadence and active waits/refresh. Neither diagnostic
produces matching images across phases. No wait table or instruction duration
was altered.

### Direct hardware capture

The published [Marty tools Lake bus capture](https://github.com/dbalsom/marty_tools/tree/main/bus_sniffer/captures/area5150)
includes the original macro. It provides the missing comparison with actual
CGA READY waits, rather than ordinary zero-wait instruction tests.

The hardware's three LODSB instructions take 20, 16 and 21 CPU clocks, including
7, 4 and 9 wait clocks. Their base timings are 13, 12 and 12; MUL and NOP
timings also agree with the emulator. In diagnostic 2's matching path,
the third read instead takes 15 clocks with only 3 waits.

Four ordinary scratch/read transfers independently determine the phase offset.
The two remaining transfers, a scratch write and the final read, both land
at table phase 5 and both incur 9 waits on hardware. Marty predicts 3 there.
This supports a private candidate changing that entry from 9 to 25 master
ticks: one additional 16-dot CGA clock period, rounded to 9 CPU waits.
This is derived from the captured transactions, not fitted to an output image.
It is still a single hardware capture and does not establish behavior for
every CGA card or a possibly inconsistent READY boundary.

The CSV contains one CPU rising edge per row, independently checked against
PIT edges and raw queue-status signals. Its synthetic seconds column advances
at half that period and must not be used to derive instruction durations.
A19 was not captured; the scratch addresses therefore appear as `3BFFC`
through `3BFFE`. Scratch data and the surrounding instructions identify them.
The excerpt, derivation and source hashes are preserved under
`artifacts/mode-switch-sync/lake-hardware-lockstep/`.

Diagnostic 4 combines diagnostic 2's timestamp accounting with this single
READY-table correction, without changing DMA. All sixteen CGA startup phases
now reach phase 13 after the prefix and phase 0 at the full macro return.
The hardware-matching path has LODSB durations 20/16/21. The independent
MOVSW and paired-STOSW throughput checks still pass.

That is progress in the emulator, not a completed application repair.
The twelve unchanged application probes produce 1,248 stationary frames
with correct cadence, but still fail phase convergence. CONTROL has four
layouts; the two read variants have two layouts each (PIT 0/3 and PIT 6/9).
The remaining handoff is being investigated separately.

### Reproduction and current status

The release validator now defaults to all twelve PIT offsets, accepts explicit
CGA offsets, records the selected clock mode and build provenance, saves
failed results, and exits nonzero when pixel comparison fails:

```powershell
.venv\Scripts\python.exe tools\validate_mode4_release.py --quick --directory artifacts\current-mode4-gate
.venv\Scripts\python.exe tools\validate_mode4_release.py --quick --staggered --directory artifacts\current-staggered-gate
```

The completed all-PIT runs tested two registration entry timings and one
photograph for each mode: **0 of 72 cases passed**, across 8,304 visible frames.
Each mode contributed 36 cases and 4,152 frames. Every case failed its RGBI
pixel comparison, and both commands returned exit code 1. Changing entry
padding also changes some mismatch counts at a fixed PIT phase, so selecting
one startup phase is not a qualification.

Current evidence is local and ignored by Git:

- `artifacts/marty-current-release-all-pit/validation.json`: all twelve PIT
  offsets, aligned mode, Dynamic clocking, debug video disabled.
- `artifacts/marty-current-staggered-all-pit/validation.json`: the same gate
  for staggered mode.
- `artifacts/marty-new-raster-baseline/`: packaged-template pixel comparisons.
- `artifacts/marty-current-read-trial/`: current-core byte-read trials.
- `artifacts/mode-switch-sync/reenigne-newcore-observer/`: unchanged author macro,
  all sixteen startup phases, actual CPU traces and full-macro returns.
- `artifacts/mode-switch-sync/singlestep-evidence/`: pinned hardware test data,
  extraction script and comparison.
- `artifacts/mode-switch-sync/rep-movsw-anchor/`: independent throughput control.
- `artifacts/mode-switch-sync/paired-stosw-anchor/`: paired instruction
  throughput comparison on the unchanged core and diagnostic 2.
- `artifacts/mode-switch-sync/read-write-clock-origin/`: timestamp diagnostic,
  exact source diff, hashes and throughput comparison.
- `artifacts/mode-switch-sync/clock-origin-app-check/`: diagnostic 2 application runs.
- `artifacts/mode-switch-sync/clock-origin-dma-app-check/`: diagnostic 3 runs,
  with baseline and diagnostic 2 comparisons.
- `artifacts/mode-switch-sync/read-write-ready-boundary/`: diagnostic 4
  source diff, phase convergence and independent throughput checks.
- `artifacts/mode-switch-sync/ready-boundary-app-check/`: diagnostic 4's
  still-failing application probes.

The canonical emulator core and packaged application binaries remain unchanged.
The hardware-derived READY correction passes isolated lockstep validation. No working
application repair, new hardware qualification or native-UI raster qualification
is claimed.

## Refresh DMA breaks the application's acquired alignment

Combining the hardware-backed READY correction with the guarded fractional
refresh-countdown correction does not repair the application. Diagnostic 5
passes the original full lockstep macro at all sixteen CGA phases, but the
unchanged application probes still produce four phase-dependent images.
The 16 application cases contain 1,806 stationary frames with valid row/frame
cadence. Moving the single read after all timer/vector writes also fails on
both diagnostic 4 and 5: eight cases, 3,798 stationary frames, distinct geometry.

Read-only CPU tracing of the same MATCHRD binary at PIT phases 0 and 6
identifies the cause. Both executions leave the frame-entry VRAM read at the
same machine clock and CGA position. The PIT accumulator still differs by six
master-clock ticks. After PIT1 restarts, its refresh requests overlap different
instruction prefetches. The NOP pair at 102Eh/102Fh takes 15 CPU clocks in one
run and 16 in the other. Both instrumented runs reproduce their uninstrumented
framebuffer hashes exactly. Thus the read acquires alignment, and later
refresh DMA disturbs it.

Evidence and reproduction:

- `artifacts/mode-switch-sync/ready-dma-app-check/README.md`
- `artifacts/mode-switch-sync/app-handoff-v5/README.md`
- `artifacts/mode-switch-sync/after-timer-read-check/report.json`

The next isolated trial keeps PIT1 quiet through the unrolled raster and
restores normal refresh immediately afterward. This follows reenigne's
[documented instruction-fetch refresh method](https://www.reenigne.org/blog/how-to-get-away-with-disabling-dram-refresh/).
It needs its own proof of DRAM-row coverage across the transitions, new
measured row timing, and full pixel validation. Disabling a refresh assertion
in a diagnostic collector is not an acceptance result.

## Quiet-raster pixel success is not a hardware-safe repair

The isolated quiet-raster candidate uses the published three-read CPU/CGA
sequence at acquisition and frame entry, restores PIT1 divisor 18 after the
raster, and uses measured 304-clock rows. Removing the old staggered-row
prefetch jump gives the corresponding 320/288 alternating first-write cadence.
With declared new geometry, both variants pass all-index RGBI comparisons for
all 12 PIT offsets and all 16 CGA offsets: **384 cases passed** on private
diagnostic 5. The same binaries fail on the untouched upstream core. This is
not evidence that the installed emulator or packaged application is fixed.

The RAM review rejects promotion of that candidate. IBM's March 1986
5155/5160 Technical Reference, schematic sheet 3 for both planars, shows
bank-selected RAS for ordinary accesses and all-bank RAS for DMA refresh.
The trace records 13.5007 ms quiet windows with no ordinary accesses in
multiple installed-bank address ranges. Instruction fetches alone therefore
cannot certify preservation of all RAM on this machine. The schematic,
hashes, renders and measured coverage are preserved in:

- `artifacts/mode-switch-sync/quiet-raster-bank-review/README.md`
- `artifacts/mode-switch-sync/quiet-raster/coverage/RESULTS.md`
- `artifacts/mode-switch-sync/quiet-raster/pixels/matrix.json`

## Short timer reloads expose a second DMA accounting defect

An isolated follow-up uses five PIT1 mode-0/count-1 reloads after the last
visible palette transition, then reads CGA memory before the next row.
The compact instruction sequence appears to converge at 304 clocks per row,
but read-only tracing finds **five DMA-controller transfers and only one CPU
DMA arbitration sequence** per row. The PIT can reach terminal count and
wrap during an I/O instruction's device catch-up; the instruction-end CPU
refresh scheduler then sees the wrapped count rather than the elapsed edge.
The apparent fast timing is not hardware-real.

A slower MOV/OUT sequence records all five transfers and all five CPU stalls.
Its 336-clock rows can be shortened to 304 by removing eight visible NOPs,
but startup phases still give different horizontal registration. Neither
candidate is accepted. A single bounded rate-generator burst was also
rejected: stopping the timer freezes pending CPU DMA state across the read
and following palette writes.

Evidence remains separate from production:

- `artifacts/mode-switch-sync/quiet-raster/burst/trace-dma-device-state/dma-accounting-comparison.json`
- `artifacts/mode-switch-sync/quiet-raster/burst/trace-five-mode0/entry-comparison.json`
- `artifacts/mode-switch-sync/quiet-raster/rate-burst/README.md`

Correcting an already-wrapped countdown after the instruction would introduce
a late stall rather than emulate the original bus timing. Any emulator
correction must schedule the future timer edge at the I/O write and retain
normal DMA bus arbitration. No such change has been installed or promoted.

## A future-edge diagnostic restores honest DMA timing

Private diagnostic 6 schedules a mode-0/LSB channel-1 edge at its I/O write,
before the edge occurs. It consumes the event after the current CPU DMA tick
and suppresses the stale instruction-end countdown reconstruction. The new
path is restricted to the stock 8088 clock configuration used in these tests.
The existing arbitration states, instruction latencies and PIT reload rules
are unchanged. It is not installed as the canonical emulator.

An independent oracle advances the actual PIT one master tick at a time:
192 cases pass, covering all twelve accumulator phases, counts 1/2/19/0,
and four reload histories. The unchanged author's full lockstep macro still
passes all sixteen CGA startup phases. Ordinary divisor-19 application runs
remain byte-identical to diagnostic 5 at PIT phases 0/3/6/9, including their
304-clock row and 79,648-clock frame cadence.

The compact burst now produces five controller transfers and five CPU
arbitration sequences in every traced sample. Its honest row duration is
320 CPU clocks. This corrects the false fast result; it does not make the
application pass.

A separate, independently tested drain correction lets already accepted
DMA requests finish after future refresh scheduling stops. It does not
generate additional requests while disabled. Five lifecycle tests pass;
the old implementation fails the three tests involving pending requests.
The combined diagnostic differs from diagnostic 6 only by those drain
guards. Neither correction changes the packaged program.

- `artifacts/mode-switch-sync/read-write-ready-dma-mode0-event/README.md`
- `artifacts/mode-switch-sync/mode0-rate19-check/report.json`
- `artifacts/mode-switch-sync/quiet-raster/drain-lifecycle-tests/report.json`
- `artifacts/mode-switch-sync/quiet-raster/mode0-event-drain-core/README.md`

The following application trials remain rejected. Moving the CGA read
before the eighth palette write lets the fifth scheduled refresh overlap
the read; DMA being Idle at an instruction boundary does not establish that
there is no future request. Keeping the original order and removing four
visible NOPs gives a sustained 304-clock row at all four tested PIT phases,
but three different horizontal registrations remain. These traces distinguish
the read acquiring a consistent clock relationship from acquiring the same
absolute character boundary. A complete repair still needs both.

## Refreshed aligned candidate passes the startup pixel matrix

The next measured candidate uses five consecutive count-1 reloads, one NOP
before that burst, the eighth palette write, then the CGA read. The palette
write gives the final refresh time to finish. Tracing confirms 80 complete
sampled rows, including preroll: every row has five actual controller
transfers and five CPU DMA completions. All forty sampled synchronization
reads have no pending deadline or DMA operation; the last transfer finishes
six CPU clocks before the read.

The observed recurrence predicts the same read endpoint at every PIT phase.
The traces confirm endpoints `307 + 304*n` relative to the frame prefix,
with 304-clock rows and 79,648-clock frames. This candidate passes exact
all-index RGBI comparisons at every combination of twelve PIT startup
offsets and sixteen CGA offsets: **192 cases and 27,360 visible frames**.
The test compares every pixel, including inherited leading palettes and
the first and last rows.

The candidate remains an ignored experiment on the private combined
diagnostic core. The complete RAM-retention transitions, staggered variant,
DOS launch/reentry, and final application integration are not yet qualified.

- `artifacts/mode-switch-sync/quiet-raster/burst-pixels/matrix.json`
- `artifacts/mode-switch-sync/quiet-raster/variant-observers/combined/read-after-slot8-direct-delayed/`
- Candidate COM SHA256:
  `3c623879561a193e0932115ea1738174104b5cadd357d3b2da58ea2dff5d9b0b`
