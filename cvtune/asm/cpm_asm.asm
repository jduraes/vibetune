    .module cpm_asm
    .area _CODE
    .globl _cpm_bdos

; SDCC sdcccall(1): callers jp here with A=func, DE=param.
_cpm_bdos::
    ld   c, a
    call #0x0005
    ret
