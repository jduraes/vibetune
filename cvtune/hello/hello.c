int main(void)
{
    __asm
        ld   c, #9
        ld   de, #_msg
        call #0x0005
        ld   c, #0
        jp   #0x0005
    __endasm;
}

__asm
    .area _CODE
    .db 0
_msg:
    .ascii "cvtune SDCC hello"
    .db 13, 10, '$'
__endasm;
