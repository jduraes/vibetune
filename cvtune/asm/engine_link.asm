    .module engine_link
    .area _CODE (ABS)
    .org 0x7000
_engine_blob::
    .incbin "engine.bin"
