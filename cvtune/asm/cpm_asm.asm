    .module cpm_asm
    .area _CODE
    .globl _cpm_bdos
    .globl _cpm_hbios_probe_timer

; SDCC sdcccall(1): callers jp here with A=func, DE=param.
_cpm_bdos::
    ld   c, a
    call #0x0005
    ret

; PROBETIMER from TPA (match vtune timing.inc). Writes WMOD at SHARED+34.
_cpm_hbios_probe_timer::
    ld   a, (#0x5023)        ; DELAYMD
    or   a
    jr   z, cpm_probe_timer_go
    xor  a
    ld   (#0x5022), a        ; WMOD
    ret
cpm_probe_timer_go:
    xor  a
    ld   (#0x5022), a
    ld   b, #0xF8            ; BF_SYSGET
    ld   c, #0xD0
    rst  #0x08
    ld   a, l
    or   h
    or   e
    or   d
    jr   z, cpm_probe_timer_done
    ld   a, #0xFF
    ld   (#0x5022), a
cpm_probe_timer_done:
    ret
