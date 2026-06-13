    .module engine_asm
    .area _CODE
    .globl _engine_heap_clear
    .globl _engine_detect_hw
    .globl _engine_init
    .globl _engine_tick
    .globl _engine_waitq
    .globl _engine_mute
    .globl _engine_probe_timer
    .globl _engine_init_qdly
    .globl _engine_apply_qdly
    .globl _engine_ptx_detect_ts
    .globl _engine_update_audio_mode
    .globl _engine_mixer_off

_engine_heap_clear::
    call #0x7018
    ret

_engine_detect_hw::
    call #0x7015
    ret

_engine_init::
    call #0x7000
    ret

_engine_tick::
    call #0x7003
    ret

_engine_waitq::
    call #0x7006
    ret

_engine_mute::
    call #0x7009
    ret

_engine_probe_timer::
    call #0x700C
    ret

_engine_init_qdly::
    call #0x700F
    ret

_engine_apply_qdly::
    call #0x7012
    ret

_engine_ptx_detect_ts::
    call #0x701E
    ret

_engine_update_audio_mode::
    call #0x7021
    ret

_engine_mixer_off::
    call #0x7024
    ret
