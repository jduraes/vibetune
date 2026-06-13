    .module crt0
    .area _CODE
    .globl start
start::
    ld sp, #0xE000
    call _main
    ld c, #0
    jp 0x0005
