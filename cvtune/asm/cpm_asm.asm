    .module cpm_asm
    .area _CODE
    .globl _cpm_bdos

_cpm_bdos::
    pop  bc
    pop  de
    pop  af
    push af
    push de
    push bc
    ld   c, a
    call #0x0005
    ret
