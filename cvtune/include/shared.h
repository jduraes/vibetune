#ifndef SHARED_H
#define SHARED_H

#include "memmap.h"

#define SH8(off)   (*(volatile unsigned char *)(SHARED_BASE + (unsigned int)(off)))
#define SH16(off)  (*(volatile unsigned int *)(SHARED_BASE + (unsigned int)(off)))

#define sh_set8(off, v)  (SH8(off) = (v))
#define sh_get8(off)     (SH8(off))
#define sh_set16(off, v) (SH16(off) = (v))
#define sh_get16(off)    (SH16(off))

void shared_init(void);

#endif
