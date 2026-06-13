#include "load.h"
#include "classify.h"
#include "cpm.h"
#include "memmap.h"
#include "shared.h"
#include <string.h>

#define FCB ((volatile unsigned char *)FCB_WORK_ADDR)
#define DMA ((volatile unsigned char *)DMA_BUFFER_ADDR)

static unsigned char fcb_exists(void)
{
    unsigned char r;

    r = cpm_bdos(0x0F, FCB_WORK_ADDR);
    if (r == 0xFF) {
        return 0;
    }
    cpm_bdos(0x10, FCB_WORK_ADDR);
    return 1;
}

unsigned char load_resolve_filename(char *name, unsigned char *engine_out)
{
    const char *dot;
    unsigned char nlen;
    unsigned char i;
    static const char *exts[3] = { "PT3", "PT2", "MYM" };

    dot = strchr(name, '.');
    if (dot) {
        return classify_filename(name, engine_out);
    }

    nlen = (unsigned char)strlen(name);
    if (!nlen || nlen > 60) {
        return ERR_INVALID_FILENAME;
    }

    for (i = 0; i < 3; i++) {
        name[nlen] = '.';
        name[nlen + 1] = exts[i][0];
        name[nlen + 2] = exts[i][1];
        name[nlen + 3] = exts[i][2];
        name[nlen + 4] = 0;

        if (load_build_fcb(name) != ERR_OK) {
            name[nlen] = 0;
            return ERR_INVALID_FILENAME;
        }
        if (fcb_exists()) {
            *engine_out = (i == 2) ? ENGINE_MYM : ENGINE_PTX;
            return ERR_OK;
        }
        name[nlen] = 0;
    }

    return ERR_FILE_NOT_FOUND;
}

static unsigned char to_upper(unsigned char c)
{
    c &= 0x7F;
    if (c >= 'a' && c <= 'z') {
        return (unsigned char)(c - 32);
    }
    return c;
}

static void fcb_clear(void)
{
    unsigned char i;
    for (i = 0; i < 36; i++) {
        FCB[i] = 0;
    }
    for (i = 1; i <= 11; i++) {
        FCB[i] = ' ';
    }
}

static unsigned char skip_user_spec(const char **p)
{
    const char *s = *p;
    if (*s < '0' || *s > '9') {
        return 0;
    }
    while (*s >= '0' && *s <= '9') {
        s++;
    }
    if (*s != ':') {
        return 0;
    }
    *p = s + 1;
    return 1;
}

unsigned char load_build_fcb(const char *arg)
{
    unsigned char i = 0;
    unsigned char ext_i = 0;
    unsigned char in_ext = 0;
    const char *p = arg;

    fcb_clear();
    skip_user_spec(&p);

    while (*p && *p != '.' && i < 8) {
        unsigned char c = to_upper((unsigned char)*p);
        if (c == ' ') {
            break;
        }
        FCB[1 + i++] = c;
        p++;
    }
    if (!i) {
        return ERR_INVALID_FILENAME;
    }
    if (*p == '.') {
        p++;
        in_ext = 1;
    }
    while (*p && ext_i < 3) {
        unsigned char c = to_upper((unsigned char)*p);
        if (c == ' ') {
            break;
        }
        FCB[9 + ext_i++] = c;
        p++;
    }
    if (!in_ext || !ext_i) {
        return ERR_INVALID_FILENAME;
    }
    return ERR_OK;
}

unsigned char load_validate_access(void)
{
    unsigned char r;

    r = cpm_bdos(0x0F, FCB_WORK_ADDR);
    if (r == 0xFF) {
        return ERR_FILE_NOT_FOUND;
    }
    cpm_set_dma(DMA_BUFFER_ADDR);
    r = cpm_bdos(0x14, FCB_WORK_ADDR);
    cpm_bdos(0x10, FCB_WORK_ADDR);
    if (r > 1) {
        return ERR_FILE_READ;
    }
    return ERR_OK;
}

static unsigned char dma_printable_prefix(void)
{
    unsigned char i;
    for (i = 0; i < 16; i++) {
        unsigned char c = DMA[i];
        if (c < 32 || c >= 127) {
            return 1;
        }
    }
    return 0;
}

static unsigned char match_vortex(void)
{
    const char sig[] = "Vortex Tracker";
    unsigned char i;
    for (i = 0; i < 14; i++) {
        if (DMA[i] != (unsigned char)sig[i]) {
            return 0;
        }
    }
    return 1;
}

static unsigned char match_protracker(void)
{
    const char sig[] = "ProTracker";
    unsigned char i;
    for (i = 0; i < 10; i++) {
        if (DMA[i] != (unsigned char)sig[i]) {
            return 0;
        }
    }
    return DMA[10] == ' ';
}

unsigned char load_validate_structure(unsigned char engine)
{
    if (engine == ENGINE_MYM) {
        if (DMA[0] != 0x92 || DMA[1] == 0 || DMA[1] >= 64) {
            return ERR_INVALID_DATA;
        }
        sh_set8(OFF_MYM_HINT, DMA[1]);
        return ERR_OK;
    }
    if (engine != ENGINE_PTX) {
        return ERR_INVALID_DATA;
    }
    if (dma_printable_prefix()) {
        return ERR_INVALID_DATA;
    }
    if (match_vortex()) {
        sh_set8(OFF_PTX_VARIANT, PTX_VARIANT_VORTEX);
        return ERR_OK;
    }
    if (match_protracker()) {
        sh_set8(OFF_PTX_VARIANT, PTX_VARIANT_PROTRACKER);
        return ERR_OK;
    }
    return ERR_INVALID_DATA;
}

unsigned char load_music_file(void)
{
    unsigned char *music = (unsigned char *)MUSIC_BUF_ADDR;
    unsigned int size = 0;
    unsigned char heap_end = sh_get8(OFF_HEAPENDB);
    unsigned char r;

    FCB[12] = 0;
    FCB[32] = 0;
    r = cpm_bdos(0x0F, FCB_WORK_ADDR);
    if (r == 0xFF) {
        return ERR_FILE_NOT_FOUND;
    }

    while (1) {
        unsigned int next = size + 128;
        unsigned char end_page = (unsigned char)((MUSIC_BUF_ADDR + next) >> 8);

        /* Match vtune LOAD_MUSIC_FILE: reject when next block reaches HEAPENDB page. */
        if (end_page >= heap_end) {
            cpm_bdos(0x10, FCB_WORK_ADDR);
            cpm_init_default_dma();
            return ERR_FILE_READ;
        }
        cpm_set_dma(MUSIC_BUF_ADDR + size);
        r = cpm_bdos(0x14, FCB_WORK_ADDR);
        if (r != 0) {
            break;
        }
        size = next;
    }

    cpm_bdos(0x10, FCB_WORK_ADDR);
    cpm_init_default_dma();
    if (!size) {
        return ERR_FILE_READ;
    }
    sh_set16(OFF_MUSIC_SIZE, size);
    music[0] = music[0]; /* keep compiler quiet about music use */
    return ERR_OK;
}
