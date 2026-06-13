#ifndef ENGINE_H
#define ENGINE_H

#include "memmap.h"

void engine_heap_init(void);
void engine_heap_clear(void);
unsigned char engine_detect_hw(void);
unsigned char engine_init(void);
void engine_tick(void);
void engine_waitq(void);
void engine_mute(void);
void engine_probe_timer(void);
void engine_init_qdly(void);
void engine_apply_qdly(void);
unsigned char engine_ptx_detect_ts(void);
void engine_update_audio_mode(void);
void engine_mixer_off(void);

#endif
