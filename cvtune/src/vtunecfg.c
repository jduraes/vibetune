#include "vtunecfg.h"
#include "cpm.h"
#include "memmap.h"
#include "shared.h"

static unsigned char cfg_fcb[36];

static void cfg_fcb_build(void)
{
    unsigned char i;
    for (i = 0; i < 36; i++) {
        cfg_fcb[i] = 0;
    }
    cfg_fcb[1] = 'V';
    cfg_fcb[2] = 'T';
    cfg_fcb[3] = 'U';
    cfg_fcb[4] = 'N';
    cfg_fcb[5] = 'E';
    cfg_fcb[10] = 'C';
    cfg_fcb[11] = 'F';
    cfg_fcb[12] = 'G';
}

void vtunecfg_load(void)
{
    unsigned char r;
    unsigned char *dma = (unsigned char *)DMA_BUFFER_ADDR;

    sh_set8(OFF_DISP_MODE, 0);
    cfg_fcb_build();
    cpm_set_dma(DMA_BUFFER_ADDR);
    r = cpm_bdos(0x0F, (unsigned int)cfg_fcb);
    if (r == 0xFF) {
        cpm_init_default_dma();
        return;
    }
    r = cpm_bdos(0x14, (unsigned int)cfg_fcb);
    cpm_bdos(0x10, (unsigned int)cfg_fcb);
    cpm_init_default_dma();
    if (r != 0) {
        return;
    }
    if (dma[0] != CFG_MAGIC) {
        return;
    }
    if (dma[1] < 3) {
        sh_set8(OFF_DISP_MODE, dma[1]);
    }
}

unsigned char vtunecfg_read_disp_mode(void)
{
    return sh_get8(OFF_DISP_MODE);
}

unsigned char vtunecfg_write(unsigned char disp_mode)
{
    unsigned char block[128];
    unsigned char i;
    unsigned char r;

    if (disp_mode > 2) {
        return 1;
    }
    cfg_fcb_build();
    for (i = 0; i < 128; i++) {
        block[i] = 0;
    }
    block[0] = CFG_MAGIC;
    block[1] = disp_mode;
    for (i = 0; i < 128; i++) {
        ((unsigned char *)DMA_BUFFER_ADDR)[i] = block[i];
    }
    cpm_set_dma(DMA_BUFFER_ADDR);
    r = cpm_bdos(0x16, (unsigned int)cfg_fcb);
    if (r == 0xFF) {
        r = cpm_bdos(0x15, (unsigned int)cfg_fcb);
        if (r == 0xFF) {
            cpm_init_default_dma();
            return 1;
        }
    }
    cpm_bdos(0x10, (unsigned int)cfg_fcb);
    cpm_init_default_dma();
    return 0;
}
