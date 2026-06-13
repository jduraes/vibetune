#include "playlist.h"
#include "cpm.h"
#include "memmap.h"
#include "shared.h"
#include <string.h>

#define SCAN_FCB ((volatile unsigned char *)SCAN_FCB_ADDR)
#define TRACK_LIST ((char *)TRACK_LIST_ADDR)

static char scan_name[TRACK_NAME_LEN];
static char scan_ext[4];

static unsigned char ext_supported(void)
{
    if (scan_ext[0] == 'P' && scan_ext[1] == 'T' && (scan_ext[2] == '2' || scan_ext[2] == '3')) {
        return 1;
    }
    if (scan_ext[0] == 'M' && scan_ext[1] == 'Y' && scan_ext[2] == 'M') {
        return 1;
    }
    return 0;
}

static void extract_name(unsigned char *entry)
{
    unsigned char i;
    unsigned char di = 0;
    entry++;
    for (i = 0; i < 8; i++) {
        unsigned char c = entry[i] & 0x7F;
        if (c != ' ') {
            scan_name[di++] = (char)c;
        }
    }
    scan_ext[0] = (char)(entry[8] & 0x7F);
    scan_ext[1] = (char)(entry[9] & 0x7F);
    scan_ext[2] = (char)(entry[10] & 0x7F);
    scan_ext[3] = 0;
    if (ext_supported()) {
        scan_name[di++] = '.';
        scan_name[di++] = scan_ext[0];
        scan_name[di++] = scan_ext[1];
        scan_name[di++] = scan_ext[2];
    }
    scan_name[di] = 0;
}

static unsigned char track_find(void)
{
    unsigned char count = sh_get8(OFF_TRACK_COUNT);
    unsigned char i;
    for (i = 0; i < count; i++) {
        if (strncmp(&TRACK_LIST[i * TRACK_NAME_LEN], scan_name, TRACK_NAME_LEN) == 0) {
            return 1;
        }
    }
    return 0;
}

static void track_add(void)
{
    unsigned char count = sh_get8(OFF_TRACK_COUNT);
    char *dst;
    if (count >= MAX_TRACKS) {
        return;
    }
    dst = &TRACK_LIST[count * TRACK_NAME_LEN];
    strncpy(dst, scan_name, TRACK_NAME_LEN);
    sh_set8(OFF_TRACK_COUNT, count + 1);
}

unsigned char playlist_scan(void)
{
    unsigned char i;
    unsigned char r;

    sh_set8(OFF_TRACK_COUNT, 0);
    sh_set8(OFF_TRACK_SEL, 0);

    for (i = 0; i < 36; i++) {
        SCAN_FCB[i] = 0;
    }
    for (i = 1; i <= 11; i++) {
        SCAN_FCB[i] = '?';
    }

    cpm_set_dma(DMA_BUFFER_ADDR);
    r = cpm_bdos(0x11, SCAN_FCB_ADDR);
    if (r == 0xFF) {
        cpm_init_default_dma();
        return 0;
    }

    while (1) {
        unsigned char *dma = (unsigned char *)DMA_BUFFER_ADDR;
        unsigned char *entry = &dma[r * 32];
        if (entry[0] != 0xE5) {
            extract_name(entry);
            if (scan_name[0] && ext_supported() && !track_find()) {
                track_add();
            }
        }
        r = cpm_bdos(0x12, SCAN_FCB_ADDR);
        if (r == 0xFF) {
            break;
        }
    }

    cpm_init_default_dma();
    return sh_get8(OFF_TRACK_COUNT);
}

void playlist_print(void)
{
    unsigned char count = sh_get8(OFF_TRACK_COUNT);
    unsigned char sel = sh_get8(OFF_TRACK_SEL);
    unsigned char i;
    for (i = 0; i < count; i++) {
        if (i == sel) {
            cpm_print("> ");
        } else {
            cpm_print("  ");
        }
        cpm_print(&TRACK_LIST[i * TRACK_NAME_LEN]);
        cpm_crlf();
    }
}

unsigned char playlist_select(unsigned char index)
{
    if (index >= sh_get8(OFF_TRACK_COUNT)) {
        return 0;
    }
    sh_set8(OFF_TRACK_SEL, index);
    return 1;
}

void playlist_next(void)
{
    unsigned char count = sh_get8(OFF_TRACK_COUNT);
    unsigned char sel = sh_get8(OFF_TRACK_SEL);
    if (!count) {
        return;
    }
    sel++;
    if (sel >= count) {
        sel = 0;
    }
    sh_set8(OFF_TRACK_SEL, sel);
}

void playlist_prev(void)
{
    unsigned char count = sh_get8(OFF_TRACK_COUNT);
    unsigned char sel = sh_get8(OFF_TRACK_SEL);
    if (!count) {
        return;
    }
    if (sel == 0) {
        sel = count - 1;
    } else {
        sel--;
    }
    sh_set8(OFF_TRACK_SEL, sel);
}

const char *playlist_current_name(void)
{
    unsigned char sel = sh_get8(OFF_TRACK_SEL);
    return &TRACK_LIST[sel * TRACK_NAME_LEN];
}
