; IMGLCK.COM - acquired mode-4, 200-line palette raster.
; Lake reference bytes retain their original addresses, 0182h..03FFh.
; Experimental IBM 5160 timing candidate; physical hardware is unverified.
; The eight-write path uses the author's CPU/CGA phase prefix at acquisition
; and frame entry, then a VRAM read after each row's refresh burst has drained.
; Aligned/even rows request five all-bank refresh transfers. Staggered odd
; rows request four, shifting the seven visible transitions by 16 CPU clocks.
; Row-end synchronization is 304 clocks; staggered first-OUT intervals are
; 320/288. These are measured results, not nominal instruction-cycle sums.
; Current evidence uses an explicitly identified private diagnostic Marty core.
; N1_BORDER retains its original initializer, timed kernel and restoration.
bits 16
cpu 8086
org 100h

%ifndef IMAGE_TICKS
%ifdef N1_BORDER
%define IMAGE_TICKS 2227
%else
%define IMAGE_TICKS 2260        ; measured centered bridge; MAIN follows 152 ticks later
%endif
%endif
%ifndef DISPLAY_FRAMES
%define DISPLAY_FRAMES 3600     ; about 60 seconds, or Escape
%endif
%ifndef ENTRY_NOPS
%define ENTRY_NOPS 0
%endif
%ifndef LINE_NOPS
%ifdef N1_BORDER
%define LINE_NOPS 33
%else
%define LINE_NOPS 9             ; actual even-row NOP count; odd rows have 13
%endif
%endif
%ifndef LEAD_NOPS
%define LEAD_NOPS 1
%endif
%ifndef INTER_NOPS
%ifdef N1_BORDER
%define INTER_NOPS 2
%else
%define INTER_NOPS 1
%endif
%endif
%ifndef MID_EXTRA_NOPS
%define MID_EXTRA_NOPS 1       ; gap 3 has one additional NOP
%endif
%ifndef MID_RETURN_NOPS
%define MID_RETURN_NOPS 0
%endif
%ifndef HBLANK_AFTER_NOPS
%ifdef N1_BORDER
%define HBLANK_AFTER_NOPS 6
%else
%define HBLANK_AFTER_NOPS 0     ; the final OUT is followed by LODSB
%endif
%endif
%ifndef LAST_EXTRA_NOPS
%define LAST_EXTRA_NOPS 0
%endif
%ifndef GAP1_NOPS
%define GAP1_NOPS INTER_NOPS
%endif
%ifndef GAP2_NOPS
%define GAP2_NOPS INTER_NOPS
%endif
%ifndef GAP3_NOPS
%define GAP3_NOPS (INTER_NOPS+MID_EXTRA_NOPS)
%endif
%ifndef GAP4_NOPS
%define GAP4_NOPS (INTER_NOPS-MID_RETURN_NOPS)
%endif
%ifndef GAP5_NOPS
%define GAP5_NOPS INTER_NOPS
%endif
%ifndef GAP6_NOPS
%define GAP6_NOPS (INTER_NOPS+LAST_EXTRA_NOPS)
%endif
%ifndef PREROLL_LINES
%define PREROLL_LINES 8
%endif
%ifndef REFRESH_PAD_NOPS
%define REFRESH_PAD_NOPS 0
%endif
%ifndef BITMAP_PATH
%define BITMAP_PATH "external/research/startlock-build/ruler.bin"
%endif

%ifndef N1_BORDER
%ifdef STAGGERED
%define STAGGERED_LATE_PREP 1
%endif
%ifndef OVERSCAN_REFRESH_TICKS
%define OVERSCAN_REFRESH_TICKS 8  ; faster overscan refresh before quiet PREP
%endif
; Adapted from reenigne's published CPU/CGA prefix: exact JMP/MUL/read sequence.
; Setup seeds unused VRAM at 3FFC..3FFE with 03,03,00. This prefix deliberately
; leaves DS=ES=B800 and SI=3FFF; callers restore DS when their work needs it.
%macro CGA_PHASE_PREFIX 0
    mov ax,0B800h
    mov es,ax
    mov ds,ax
    mov si,3FFCh
    mov dl,0DAh
    mov cl,1
    jmp short $+2
    mov al,0
    mul cl
    lodsb
    mul cl
    nop
    lodsb
    mul cl
    nop
    lodsb
    mul cl
%endmacro
%endif

    jmp setup
    times 0182h-($-$$+100h) db 90h
%include "external/research/startlock-build/lake_reference.inc"
; The original final handler selects 0400h. All mode-dependent work begins here.
mode4_handoff:
%ifdef N1_BORDER
%ifdef MODE4_DIRECT
    mov al,54h
    out 43h,al
%ifdef N1_BORDER
    mov al,19
%else
    mov al,OVERSCAN_REFRESH_TICKS
%endif
    out 41h,al
%endif
%endif
    cli
    mov sp,0EC94h
    push cs
    pop ds
    mov al,20h
    out 20h,al
    mov dx,03D8h
    mov al,02h                 ; graphics, 40-column clock, display disabled
    out dx,al
    mov dx,03D4h
    mov si,mode4_crtc
    mov cx,12
.crtc:
    lodsw
    out dx,ax
    loop .crtc
%ifndef N1_BORDER
    ; Preserve CPU/CRTC phase until the standard geometry is committed.
    ; Resume all-bank refresh before waiting for the two VSYNC edges.
    mov al,54h
    out 43h,al
    mov al,OVERSCAN_REFRESH_TICKS
    out 41h,al
%endif
    mov dx,03D9h
%ifdef N1_BORDER
    mov al,0                   ; black throughout acquisition/vertical overscan
%else
    mov al,31h                 ; white index 3 / dark-blue background while hunting
%endif
    out dx,al
    dec dx
    mov al,0Ah                 ; ordinary BIOS-mode-4 interpretation
    out dx,al
    mov word [hunt_left],256
    mov byte [seen_high],0
n1_frames_setup:
    mov word [frames_left],DISPLAY_FRAMES
    mov byte [stop_requested],0
    xor ax,ax
    mov es,ax
    mov word [es:20h],mode4_probe
    mov [es:22h],cs
    mov dx,03DAh
    ; Two fresh VSYNC edges let the standard 262-line geometry settle.
    mov cx,2
.settle_low:
    in al,dx
    test al,8
    jnz .settle_low
.settle_high:
    in al,dx
    test al,8
    jz .settle_high
    loop .settle_low
    mov al,34h
    out 43h,al
    mov ax,19911               ; one PIT tick shorter than the graphics frame
    out 40h,al
    mov al,ah
    out 40h,al
    mov sp,0EC94h
    sti
    hlt
    jmp $                      ; timer should always enter a handler

    times 0500h-($-$$+100h) db 90h
mode4_probe:
    ; This IN is at the same instruction offset on every probe entry.
    in al,dx                   ; DX stays 3DAh throughout the hunt
    test al,8
    jz .low
    mov byte [cs:seen_high],1
    jmp short .again
.low:
    cmp byte [cs:seen_high],1  ; do not mistake a stale first IRQ for acquisition
    je .found
.again:
%ifdef HUNT_REFRESH
    mov al,54h
    out 43h,al
%ifdef N1_BORDER
    mov al,19
%else
    mov al,OVERSCAN_REFRESH_TICKS
%endif
    out 41h,al
%endif
    dec word [cs:hunt_left]
    jz .failed
    mov al,20h
    out 20h,al
    mov sp,0EC94h
    sti
    hlt
    jmp $
.failed:
    mov byte [cs:result_code],1
    jmp cleanup
 .found:
    ; Bootstrap LONG, then SHORT: PREP is two lines before every MAIN probe.
    mov ax,19760
    out 40h,al
    mov al,ah
    out 40h,al
    mov byte [cs:fine_state],0
    mov byte [cs:fine_left],128
    mov byte [cs:fine_dwell],3
    xor ax,ax
    mov es,ax
    mov word [es:20h],paired_boot
    mov al,20h
    out 20h,al
    mov sp,0EC94h
    sti
    hlt
    jmp $

    times 0600h-($-$$+100h) db 90h
image_bridge:
    ; IMAGE_TICKS is counting. Queue the short PREP-to-MAIN interval.
    mov ax,152
    out 40h,al
    mov al,ah
    out 40h,al
%ifndef REFRESH_FINE
    times REFRESH_PAD_NOPS nop
    mov al,54h
    out 43h,al
%ifdef N1_BORDER
    mov al,19
%else
    mov al,OVERSCAN_REFRESH_TICKS
%endif
    out 41h,al
%endif
    xor ax,ax
    mov es,ax
    mov word [es:20h],raster_prep
    mov dx,03D9h
bridge_palette:
%ifdef N1_BORDER
    mov al,0                   ; image backgrounds are loaded only at the image edge
%else
    mov al,30h                 ; patched palette for row 0 leading pixels
%endif
    out dx,al
    mov al,0FEh                ; only IRQ0; poll Escape after each timed raster
    out 21h,al
    mov al,20h
    out 20h,al
    mov sp,0EC94h
.idle:
    sti
    hlt
    jmp short .idle

keyboard_irq:
    push ax
    in al,60h
    cmp al,01h                 ; Escape make code
    jne .ack
    mov byte [cs:stop_requested],1
.ack:
    in al,61h
    mov ah,al
    or al,80h
    out 61h,al
    mov al,ah
    out 61h,al
    mov al,20h
    out 20h,al
    pop ax
    iret

    times 0700h-($-$$+100h) db 90h
fine_probe:
%ifndef N1_BORDER
    CGA_PHASE_PREFIX
    push cs
    pop ds
%endif
%ifdef CGA_PROBE_READ
    ; Optional companion to CGA_FRAME_READ: sample acquisition after a VRAM read.
    mov ax,0B800h
    mov es,ax
    mov al,[es:0000h]
%endif
    ; MAIN samples after the matched CPU/CGA phase prefix (N1 is unchanged).
    in al,dx
    mov ah,al
    ; Restore the normal refresh cadence at one fixed offset before branches.
    mov al,54h
    out 43h,al
%ifdef N1_BORDER
    mov al,19
%else
    mov al,OVERSCAN_REFRESH_TICKS
%endif
    out 41h,al
    mov [cs:fine_sample],ah
    dec byte [cs:fine_dwell]
    jnz .steady
    test byte [cs:fine_sample],8
    jnz .sample_high
.sample_low:
    cmp byte [cs:fine_state],2
    je .locked
    mov byte [cs:fine_state],1
    mov ax,153
    jmp short .nudge
.sample_high:
    cmp byte [cs:fine_state],1
    jne .back
    mov byte [cs:fine_state],2
.back:
    mov ax,151
.nudge:
    dec byte [cs:fine_left]
    jz .failed
    mov byte [cs:fine_dwell],3
    jmp short .queue
.steady:
    mov ax,152
.queue:
    ; SHORT is the next active interval; a 151/153 nudge lasts exactly once.
    out 40h,al
    mov al,ah
    out 40h,al
    xor ax,ax
    mov es,ax
    mov word [es:20h],paired_prep
.hold:
    mov al,20h
    out 20h,al
    mov sp,0EC94h
    sti
    hlt
    jmp $
.locked:
    ; LONG is active. Bridge -> PREP uses IMAGE_TICKS, PREP -> MAIN 152.
    mov ax,IMAGE_TICKS
    out 40h,al
    mov al,ah
    out 40h,al
    xor ax,ax
    mov es,ax
    mov word [es:20h],image_bridge
    jmp short .hold
.failed:
    mov byte [cs:result_code],1
    jmp cleanup

    times 0800h-($-$$+100h) db 90h
paired_prep:
    ; Keep PIT1 counting, but put its next terminal count well beyond MAIN.
    ; This lets an already-pending refresh DMA drain rather than freezing it.
%ifndef STAGGERED_LATE_PREP
    mov al,70h                 ; PIT1 mode 0, LSB/MSB
    out 43h,al
    xor al,al
    out 41h,al
    out 41h,al                 ; 65536 ticks, interrupted by MAIN after 2 lines
%endif
    mov ax,19760
    out 40h,al
    mov al,ah
    out 40h,al
    xor ax,ax
    mov es,ax
    mov word [es:20h],fine_probe
    mov al,20h
    out 20h,al
    mov sp,0EC94h
%ifdef STAGGERED_LATE_PREP
    ; Retain periodic refresh through PREP bookkeeping; MAIN stays scheduled.
    mov al,70h                 ; PIT1 mode 0, LSB/MSB
    out 43h,al
    xor al,al
    out 41h,al
    out 41h,al                 ; 65536 ticks, interrupted by MAIN after 2 lines
%endif
    sti
    hlt
    jmp $

    times 0870h-($-$$+100h) db 90h
paired_boot:
    mov ax,152
    out 40h,al
    mov al,ah
    out 40h,al
    xor ax,ax
    mov es,ax
    mov word [es:20h],paired_prep
    mov al,20h
    out 20h,al
    mov sp,0EC94h
    sti
    hlt
    jmp $

    times 0900h-($-$$+100h) db 90h
setup:
    cli
    mov ax,cs
    mov ss,ax
    mov sp,0EC94h
    mov ds,ax
    sti
    cld
    mov ax,0004h
    int 10h
    push cs
    pop ds
    mov ax,0B800h
    mov es,ax
    xor di,di
    mov si,bitmap
    mov cx,2000h
    rep movsw
%ifndef N1_BORDER
    ; Scratch bytes are outside the 320x200 visible memory area.
    mov di,3FFCh
    mov ax,0303h
    stosw
    mov al,0
    stosb
%endif
    cli
    xor ax,ax
    mov es,ax
    mov ax,[es:20h]
    mov [old_irq0],ax
    mov ax,[es:22h]
    mov [old_irq0+2],ax
    mov ax,[es:24h]
    mov [old_irq1],ax
    mov ax,[es:26h]
    mov [old_irq1+2],ax
    mov word [es:24h],keyboard_irq
    mov [es:26h],cs
    in al,21h
    mov [old_pic],al
    in al,61h
    mov [old_speaker],al
    mov al,0FEh
    out 21h,al
    mov [sample_segment],cs     ; preserves original 03F9h instruction behavior
    mov byte [result_code],0
    mov ax,cs
    mov ds,ax
    times ENTRY_NOPS nop        ; optional entry perturbation, before acquisition
%ifndef N1_BORDER
    ; Normalize CPU/CGA/CRTC phase with the author's exact bounded prefix.
    ; The later Lake IRQ startup is not entered.
    jmp mode4_phase_lock
%else
%ifdef MODE4_DIRECT
    jmp mode4_tiny_lock
%else
    jmp L_0182
%endif
%endif

    times 0C00h-($-$$+100h) db 90h
cleanup:
    cli
    mov ax,cs
    mov ss,ax
    mov sp,0EC94h
    mov ds,ax
    mov al,20h
    out 20h,al
    mov al,54h
    out 43h,al
    mov al,18
    out 41h,al                 ; standard refresh restored
    mov al,34h
    out 43h,al
    xor al,al
    out 40h,al
    out 40h,al                 ; BIOS timer baseline: 65536 ticks
    xor ax,ax
    mov es,ax
    mov ax,[old_irq0]
    mov [es:20h],ax
    mov ax,[old_irq0+2]
    mov [es:22h],ax
    mov ax,[old_irq1]
    mov [es:24h],ax
    mov ax,[old_irq1+2]
    mov [es:26h],ax
    mov al,[old_speaker]
    out 61h,al
    mov al,[old_pic]
    out 21h,al
    sti
    mov ax,0003h
    int 10h
    push cs
    pop ds
    mov dx,msg_done
    cmp byte [result_code],0
    je .report
    mov dx,msg_failed
.report:
    mov ah,09h
    int 21h
    mov al,[result_code]
    mov ah,4Ch
    int 21h

    times 0E00h-($-$$+100h) db 0
old_irq0:       dd 0
old_irq1:       dd 0
old_pic:        db 0
old_speaker:    db 0
result_code:    db 0
seen_high:      db 0
fine_pipeline:  db 0
fine_state:     db 0
fine_left:      db 64
fine_dwell:     db 3
fine_sample:    db 0
hunt_left:      dw 256
frames_left:    dw DISPLAY_FRAMES
stop_requested: db 0
%ifdef N1_BORDER
n1_exit_on_keypress: db 0
n1_last_key: db 0
n1_key_initialized: db 0
%endif
mode4_crtc:
    dw 3800h,2801h,2D02h,0A03h,7F04h,0605h
    dw 6406h,7007h,0208h,0109h,000Ch,000Dh
msg_done:
    db 'IMGLCK finished. Run IMGLCK to acquire again.',13,10
    db 'Mode 4 image timing experiment; physical hardware remains unverified.',13,10,'$'
msg_failed:
    db 'IMGLCK: mode-4 acquisition timed out; no lock claimed.',13,10,'$'

    ; Versioned template descriptor at file offset 0E00h (COM address 0F00h).
    ; All stored pointers below are FILE OFFSETS, ready for bytearray patching.
    times 0F00h-($-$$+100h) db 0
%ifdef N1_BORDER
    db 'N1BRD001'
    dw bitmap-$$,palette_offsets-$$,600,n1_frames_setup-$$+4
    dw frames_left-$$,n1_exit_on_keypress-$$,image_irq-$$,raster_end-$$
    dw palette_1-$$+2,palette_0-$$+2
    dw n1_first_foreground-$$+1
%else
    db 'IMGLK001'
    dw bitmap-$$,palette_offsets-$$,1600,first_line_palette-$$+1
    dw frames_left-$$
    dw image_irq-$$,raster_end-$$
    dw LINE_NOPS,LEAD_NOPS,INTER_NOPS,HBLANK_AFTER_NOPS,IMAGE_TICKS
%endif

%ifdef N1_BORDER
    ; Keep the initializer's absolute data addresses; the larger N=1 kernel
    ; starts after them. The default eight-write binary remains unchanged.
    times 45C6h-($-$$+100h) db 0
sample_segment: dw 0
    times 45E4h-($-$$+100h) db 0
    dw 13FDh,0045h,0000h
    times 4800h-($-$$+100h) db 90h
%else
    times 1000h-($-$$+100h) db 90h
%endif
image_irq:
%ifdef CGA_FRAME_READ
    ; Reenigne's proposed per-frame synchronization through CGA memory waits.
    ; Hardware trial only: not enabled in the packaged timing profiles.
    mov ax,0B800h
    mov es,ax
    mov al,[es:0000h]
%endif
    ; PREP drains an existing request before the matched MAIN entry.
    ; N1 keeps its original continuous mode-2 refresh schedule.
%ifdef N1_BORDER
    mov al,54h
    out 43h,al
    mov al,19
    out 41h,al
%endif
    mov ax,152
    out 40h,al
    mov al,ah
    out 40h,al
    xor ax,ax
    mov es,ax
    mov word [es:20h],raster_prep
%ifndef N1_BORDER
    ; All PIT/vector bookkeeping precedes CPU/CGA synchronization.
    mov al,50h                 ; PIT1 mode0, LSB; each row explicitly reloads1
    out 43h,al
    CGA_PHASE_PREFIX
    mov dl,0D9h
%endif
    ; IRQ entry masks nesting; keyboard work is confined to vertical blank.
    ; Slots0..6 select visible regions; slot7 selects the next row's lead.
    ; Per-row code fetch and DMA overlap are part of the measured schedule.
%ifdef N1_BORDER
%include "tools/n1_border_kernel.inc"
%else
%assign palette_index 0
%assign raster_row 0
%rep 200+PREROLL_LINES
row_%+raster_row:
    ; Odd visible rows shift the palette stream and use four refresh requests.
    ; Their blanking NOP follows the final reload, so DMA/MOV overlap keeps
    ; the final VRAM read in the same synchronization window.
%assign row_shift 0
%assign row_gap6 GAP6_NOPS
%assign row_refresh 5
%ifdef STAGGERED
%if raster_row >= PREROLL_LINES
%if ((raster_row-PREROLL_LINES) % 2) == 1
%assign row_shift 4
%assign row_refresh 4
%endif
%endif
%endif
    times (LEAD_NOPS+row_shift) nop
%rep 7
%if raster_row >= PREROLL_LINES
palette_%+palette_index:
%endif
    mov al,30h
    out dx,al
%assign palette_index palette_index+1
%if (palette_index % 8) == 1
    times GAP1_NOPS nop
%endif
%if (palette_index % 8) == 2
    times GAP2_NOPS nop
%endif
%if (palette_index % 8) == 3
    times GAP3_NOPS nop
%endif
%if (palette_index % 8) == 4
    times GAP4_NOPS nop
%endif
%if (palette_index % 8) == 5
    times GAP5_NOPS nop
%endif
%if (palette_index % 8) == 6
    times row_gap6 nop
%endif
%endrep
%if row_refresh == 5
    nop
%endif
    mov al,1
%rep row_refresh
    out 41h,al
%endrep
%if row_refresh == 4
    nop
%endif
%if raster_row >= PREROLL_LINES
palette_%+palette_index:
%endif
%if raster_row == PREROLL_LINES-1
first_line_palette:
%endif
    mov al,30h
    out dx,al
%assign palette_index palette_index+1
    ; The final refresh deadline and accepted transfer must be drained here.
    lodsb
%assign raster_row raster_row+1
%if raster_row == PREROLL_LINES
%assign palette_index 0
%endif
%endrep
%if PREROLL_LINES == 0
first_line_palette equ bridge_palette
%endif
%endif
raster_end:
%ifndef N1_BORDER
    push cs
    pop ds
    mov al,54h
    out 43h,al
    mov al,OVERSCAN_REFRESH_TICKS
    out 41h,al
%endif
    ; Poll/acknowledge keyboard only in the vertical blanking budget. Keyboard
    ; IRQ1 is masked while showing the image, so no handler can disturb a row.
    in al,60h
%ifdef N1_BORDER
    cmp byte [cs:n1_key_initialized],0
    jne .check_key
    mov [cs:n1_last_key],al
    mov byte [cs:n1_key_initialized],1
    jmp short .ack_key
.check_key:
    mov ah,[cs:n1_last_key]
    mov [cs:n1_last_key],al
    cmp al,ah
    je .ack_key
    test al,80h               ; ignore release codes and extended prefixes
    jnz .ack_key
    or al,al
    jz .ack_key
    cmp byte [cs:n1_exit_on_keypress],0
    jne .done
.ack_key:
%else
    cmp al,01h
    je .done
%endif
    in al,61h
    mov ah,al
    or al,80h
    out 61h,al
    mov al,ah
    out 61h,al
    dec word [cs:frames_left]
    jz .done
    mov al,20h
    out 20h,al
    mov sp,0EC94h
.idle:
    sti
    hlt
    jmp short .idle
.done:
    jmp cleanup

raster_prep:
    ; Two scanlines before MAIN: drain accepted DMA, then quiet future edges.
    ; The eight-write path resumes explicit refresh bursts in its preroll.
%ifndef STAGGERED_LATE_PREP
    mov al,70h
    out 43h,al
    xor al,al
    out 41h,al
    out 41h,al
%endif
    mov ax,19760
    out 40h,al
    mov al,ah
    out 40h,al
    xor ax,ax
    mov es,ax
    mov word [es:20h],image_irq
    mov al,20h
    out 20h,al
    mov sp,0EC94h
%ifdef STAGGERED_LATE_PREP
    ; Retain periodic refresh through PREP bookkeeping; MAIN stays scheduled.
    mov al,70h
    out 43h,al
    xor al,al
    out 41h,al
    out 41h,al
%endif
    sti
    hlt
    jmp $

    ; Absolute data references preserved from the released initializer.
%ifndef N1_BORDER
    times 45C6h-($-$$+100h) db 0
sample_segment: dw 0
    times 45E4h-($-$$+100h) db 0
    dw 13FDh,0045h,0000h
%endif

%ifdef N1_BORDER
%ifdef MODE4_DIRECT
    times 4800h-($-$$+100h) db 0
mode4_tiny_lock:
    incbin "external/research/imagelock-reentry/tiny-lock.bin"
    jmp mode4_handoff
%endif
%else
    times 4800h-($-$$+100h) db 0
mode4_phase_lock:
; Exact released author bytes 0182..0262, relocated; relative branches only.
; CPU/CGA prefix plus CRTC display-enable loop, without later Lake IRQs.
PHASE_0182:
    db 0xBA, 0xD8, 0x03                           ; 0182  mov dx, 0x3d8
    db 0xB0, 0x00                                 ; 0185  mov al, 0
    db 0xEE                                       ; 0187  out dx, al
    db 0x42                                       ; 0188  inc dx
    db 0xB0, 0x00                                 ; 0189  mov al, 0
    db 0xEE                                       ; 018B  out dx, al
    db 0xB2, 0xD4                                 ; 018C  mov dl, 0xd4

; Initial 40-column timing: 57 chars/line, 262 scanlines/frame.
PHASE_018E:
    db 0xB8, 0x00, 0x38                           ; 018E  mov ax, 0x3800
    db 0xEF                                       ; 0191  out dx, ax
    db 0xB8, 0x01, 0x28                           ; 0192  mov ax, 0x2801
    db 0xEF                                       ; 0195  out dx, ax
    db 0xB8, 0x02, 0x2D                           ; 0196  mov ax, 0x2d02
    db 0xEF                                       ; 0199  out dx, ax
    db 0xB8, 0x03, 0x0A                           ; 019A  mov ax, 0xa03
    db 0xEF                                       ; 019D  out dx, ax
    db 0xB8, 0x04, 0x1F                           ; 019E  mov ax, 0x1f04
    db 0xEF                                       ; 01A1  out dx, ax
    db 0xB8, 0x05, 0x06                           ; 01A2  mov ax, 0x605
    db 0xEF                                       ; 01A5  out dx, ax
    db 0xB8, 0x06, 0x19                           ; 01A6  mov ax, 0x1906
    db 0xEF                                       ; 01A9  out dx, ax
    db 0xB8, 0x07, 0x1C                           ; 01AA  mov ax, 0x1c07
    db 0xEF                                       ; 01AD  out dx, ax
    db 0xB8, 0x08, 0x02                           ; 01AE  mov ax, 0x208
    db 0xEF                                       ; 01B1  out dx, ax
    db 0xB8, 0x09, 0x07                           ; 01B2  mov ax, 0x709
    db 0xEF                                       ; 01B5  out dx, ax
    db 0xB8, 0x0A, 0x06                           ; 01B6  mov ax, 0x60a
    db 0xEF                                       ; 01B9  out dx, ax
    db 0xB8, 0x0B, 0x07                           ; 01BA  mov ax, 0x70b
    db 0xEF                                       ; 01BD  out dx, ax
    db 0xB8, 0x0C, 0x00                           ; 01BE  mov ax, 0xc
    db 0xEF                                       ; 01C1  out dx, ax
    db 0x40                                       ; 01C2  inc ax
    db 0xEF                                       ; 01C3  out dx, ax
    db 0xB8, 0x0E, 0x03                           ; 01C4  mov ax, 0x30e
    db 0xEF                                       ; 01C7  out dx, ax
    db 0xB8, 0x0F, 0xC0                           ; 01C8  mov ax, 0xc00f
    db 0xEF                                       ; 01CB  out dx, ax
    db 0xB2, 0xDA                                 ; 01CC  mov dl, 0xda

; Wait for VSYNC bit 3 low, then high (port 3DAh).
PHASE_01CE:
    db 0xEC                                       ; 01CE  in al, dx
    db 0xA8, 0x08                                 ; 01CF  test al, 8
    db 0x75, 0xFB                                 ; 01D1  jne 0x1ce
    db 0xEC                                       ; 01D3  in al, dx
    db 0xA8, 0x08                                 ; 01D4  test al, 8
    db 0x74, 0xFB                                 ; 01D6  je 0x1d3

; Wait for status bit 0 LOW (active display timing).
PHASE_01D8:
    db 0xEC                                       ; 01D8  in al, dx
    db 0xA8, 0x01                                 ; 01D9  test al, 1
    db 0x75, 0xFB                                 ; 01DB  jne 0x1d8

; Tiny CRTC geometry: R0=1, R4=1, R9=0; HSYNC unreachable.
PHASE_01DD:
    db 0xBA, 0xD4, 0x03                           ; 01DD  mov dx, 0x3d4
    db 0xB8, 0x00, 0x01                           ; 01E0  mov ax, 0x100
    db 0xEF                                       ; 01E3  out dx, ax
    db 0xB8, 0x01, 0x01                           ; 01E4  mov ax, 0x101
    db 0xEF                                       ; 01E7  out dx, ax
    db 0xB8, 0x02, 0x2D                           ; 01E8  mov ax, 0x2d02
    db 0xEF                                       ; 01EB  out dx, ax
    db 0xB8, 0x03, 0x0A                           ; 01EC  mov ax, 0xa03
    db 0xEF                                       ; 01EF  out dx, ax
    db 0xB8, 0x04, 0x01                           ; 01F0  mov ax, 0x104
    db 0xEF                                       ; 01F3  out dx, ax
    db 0xB8, 0x05, 0x00                           ; 01F4  mov ax, 5
    db 0xEF                                       ; 01F7  out dx, ax
    db 0xB8, 0x06, 0x01                           ; 01F8  mov ax, 0x106
    db 0xEF                                       ; 01FB  out dx, ax
    db 0xB8, 0x07, 0x1D                           ; 01FC  mov ax, 0x1d07
    db 0xEF                                       ; 01FF  out dx, ax
    db 0xB8, 0x08, 0x02                           ; 0200  mov ax, 0x208
    db 0xEF                                       ; 0203  out dx, ax
    db 0xB8, 0x09, 0x00                           ; 0204  mov ax, 9
    db 0xEF                                       ; 0207  out dx, ax

; Disable maskable interrupts before refresh and bus alignment.
PHASE_0208:
    db 0xFA                                       ; 0208  cli
    db 0xFC                                       ; 0209  cld
    db 0x31, 0xC0                                 ; 020A  xor ax, ax
    db 0x8E, 0xD8                                 ; 020C  mov ds, ax
    db 0x89, 0xC6                                 ; 020E  mov si, ax
    db 0xB9, 0x00, 0x01                           ; 0210  mov cx, 0x100

; PIT1 control 54h: mode 2, LSB only; temporary refresh count 2.
PHASE_0213:
    db 0xB0, 0x54                                 ; 0213  mov al, 0x54
    db 0xE6, 0x43                                 ; 0215  out 0x43, al
    db 0xB0, 0x02                                 ; 0217  mov al, 2
    db 0xE6, 0x41                                 ; 0219  out 0x41, al

; 256 word reads from RAM while rapid refresh runs.
PHASE_021B:
    db 0xF3, 0xAD                                 ; 021B  rep lodsw ax, word ptr [si]

; PIT1 control 50h: mode 0, then count 1; stops periodic refresh.
PHASE_021D:
    db 0xB0, 0x50                                 ; 021D  mov al, 0x50
    db 0xE6, 0x43                                 ; 021F  out 0x43, al
    db 0xB0, 0x01                                 ; 0221  mov al, 1
    db 0xE6, 0x41                                 ; 0223  out 0x41, al

; VRAM scratch bytes at B800:3FFC are 03h,03h,00h.
PHASE_0225:
    db 0xB8, 0x00, 0xB8                           ; 0225  mov ax, 0xb800
    db 0x8E, 0xC0                                 ; 0228  mov es, ax
    db 0x8E, 0xD8                                 ; 022A  mov ds, ax
    db 0xBF, 0xFC, 0x3F                           ; 022C  mov di, 0x3ffc
    db 0x89, 0xFE                                 ; 022F  mov si, di
    db 0xB8, 0x03, 0x03                           ; 0231  mov ax, 0x303
    db 0xAB                                       ; 0234  stosw word ptr es:[di], ax
    db 0xB0, 0x00                                 ; 0235  mov al, 0
    db 0xAA                                       ; 0237  stosb byte ptr es:[di], al
    db 0xB2, 0xDA                                 ; 0238  mov dl, 0xda
    db 0xB1, 0x01                                 ; 023A  mov cl, 1
    db 0xEB, 0x00                                 ; 023C  jmp 0x23e
    db 0xB0, 0x00                                 ; 023E  mov al, 0

; MUL/VRAM-read delay sequence aligns execution using CGA wait states.
PHASE_0240:
    db 0xF6, 0xE1                                 ; 0240  mul cl
    db 0xAC                                       ; 0242  lodsb al, byte ptr [si]
    db 0xF6, 0xE1                                 ; 0243  mul cl
    db 0x90                                       ; 0245  nop
    db 0xAC                                       ; 0246  lodsb al, byte ptr [si]
    db 0xF6, 0xE1                                 ; 0247  mul cl
    db 0x90                                       ; 0249  nop
    db 0xAC                                       ; 024A  lodsb al, byte ptr [si]
    db 0xF6, 0xE1                                 ; 024B  mul cl
    db 0xB8, 0x01, 0x00                           ; 024D  mov ax, 1
    db 0xA8, 0x01                                 ; 0250  test al, 1
    db 0x75, 0x00                                 ; 0252  jne 0x254

; DIV/NOP/3DA polling loop: repeat while status bit 0 is high.
PHASE_0254:
    db 0xB0, 0x01                                 ; 0254  mov al, 1
    db 0xF6, 0xF1                                 ; 0256  div cl
    db 0x90                                       ; 0258  nop
    db 0x90                                       ; 0259  nop
    db 0x90                                       ; 025A  nop
    db 0x90                                       ; 025B  nop
    db 0x90                                       ; 025C  nop
    db 0x90                                       ; 025D  nop
    db 0xEC                                       ; 025E  in al, dx
    db 0xA8, 0x01                                 ; 025F  test al, 1
    db 0x75, 0xF1                                 ; 0261  jne 0x254

    jmp mode4_handoff
%endif

    ; 1600 file offsets point directly to MOV AL,imm8 operands, never opcodes.
    times 8000h-($-$$+100h) db 0
palette_offsets:
%assign palette_index 0
%ifdef N1_BORDER
%rep 600
    dw palette_%+palette_index-$$+1
%assign palette_index palette_index+1
%endrep
%else
%rep 1600
    dw palette_%+palette_index-$$+1
%assign palette_index palette_index+1
%endrep
%endif

    times 0A000h-($-$$+100h) db 0
bitmap:
    incbin BITMAP_PATH
%if ($-bitmap) != 4000h
%error "Mode 4 bitmap must be exactly 16384 bytes"
%endif
%if ($-$$+100h) >= 0EC00h
%error "COM overlaps acquisition stack"
%endif
