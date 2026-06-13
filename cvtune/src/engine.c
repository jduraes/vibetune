#include "engine.h"
#include "shared.h"

void engine_heap_init(void)
{
    SH8(OFF_HEAPENDB) = *((volatile unsigned char *)7) - 1;
}

extern void engine_heap_clear(void);
extern unsigned char engine_detect_hw(void);
extern unsigned char engine_init(void);
extern void engine_tick(void);
extern void engine_waitq(void);
extern void engine_mute(void);
extern void engine_probe_timer(void);
extern void engine_init_qdly(void);
extern void engine_apply_qdly(void);
extern unsigned char engine_ptx_detect_ts(void);
extern void engine_update_audio_mode(void);
extern void engine_mixer_off(void);
