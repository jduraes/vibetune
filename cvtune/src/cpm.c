#include "cpm.h"

unsigned char cpm_bdos(unsigned char func, unsigned int param);

void cpm_init_default_dma(void)
{
    cpm_set_dma(0x0080);
}

void cpm_set_dma(unsigned int addr)
{
    cpm_bdos(0x1A, addr);
}

void cpm_conout(char c)
{
    cpm_bdos(0x02, (unsigned int)(unsigned char)c);
}

void cpm_print(const char *s)
{
    while (*s) {
        cpm_conout(*s++);
    }
}

void cpm_crlf(void)
{
    cpm_conout('\r');
    cpm_conout('\n');
}

unsigned char cpm_const(void)
{
    return cpm_bdos(0x06, 0x00FF);
}

void cpm_flush_keys(void)
{
    while (cpm_const()) {
        /* drain */
    }
}
