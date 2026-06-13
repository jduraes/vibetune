#include "shared.h"
#include "memmap.h"

void shared_init(void)
{
    unsigned char *p = (unsigned char *)SHARED_BASE;
    unsigned char i;

    for (i = 0; i < 80; i++) {
        p[i] = 0;
    }
}
