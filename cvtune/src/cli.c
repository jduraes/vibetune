#include "cli.h"
#include "memmap.h"
#include "shared.h"
#include <string.h>

#define FCB_NAME ((volatile unsigned char *)0x005D)
#define FCB_EXT  ((volatile unsigned char *)0x0065)

static unsigned char cmd_end(unsigned char c)
{
    c &= 0x7F;
    return (c == 0 || c == '\r');
}

static unsigned char to_upper(unsigned char c)
{
    c &= 0x7F;
    if (c >= 'a' && c <= 'z') {
        return (unsigned char)(c - 32);
    }
    return c;
}

/* Clamp $0080 length to the real command tail (tune.com GET_CMD_TAIL_CLAMP). */
static unsigned char cmd_tail_len(void)
{
    const char *p = (const char *)CLIARGS;
    unsigned char n = *((volatile unsigned char *)0x0080);
    unsigned char i;

    if (n > 127) {
        n = 127;
    }
    for (i = 0; i < n; i++) {
        if (cmd_end((unsigned char)p[i])) {
            return i;
        }
    }
    return n;
}

static unsigned char tail_has_ci(const char *hay, unsigned char hlen, const char *needle)
{
    unsigned char i;
    unsigned char nlen = (unsigned char)strlen(needle);

    if (!nlen || hlen < nlen) {
        return 0;
    }
    for (i = 0; i + nlen <= hlen; i++) {
        unsigned char j;
        for (j = 0; j < nlen; j++) {
            if (cmd_end((unsigned char)hay[i + j])) {
                break;
            }
            if (to_upper((unsigned char)hay[i + j]) != to_upper((unsigned char)needle[j])) {
                break;
            }
        }
        if (j == nlen) {
            return 1;
        }
    }
    return 0;
}

static unsigned char copy_default_fcb_filename(CliState *st)
{
    unsigned char i;
    unsigned char nlen = 0;
    unsigned char c;
    char *out = st->filename;

    c = to_upper(FCB_NAME[0]);
    if (c <= ' ' || c == '-') {
        return 0;
    }

    for (i = 0; i < 8; i++) {
        c = to_upper(FCB_NAME[i]);
        if (c <= ' ') {
            break;
        }
        out[nlen++] = (char)c;
    }
    if (!nlen) {
        return 0;
    }

    c = to_upper(FCB_EXT[0]);
    if (c > ' ') {
        out[nlen++] = '.';
        for (i = 0; i < 3; i++) {
            c = to_upper(FCB_EXT[i]);
            if (c <= ' ') {
                break;
            }
            out[nlen++] = (char)c;
        }
    }

    out[nlen] = 0;
    st->have_file = 1;
    return 1;
}

static unsigned char copy_cmdline_filename(const char *p, unsigned char len, CliState *st)
{
    unsigned char i = 0;
    const char *end = p + len;
    char *out = st->filename;

    while (p < end && (*p == ' ' || *p == '\t')) {
        p++;
    }

    while (p < end && i < sizeof(st->filename) - 1) {
        unsigned char c = (unsigned char)*p & 0x7F;

        if (c == ' ' || c == '\t' || c == 0 || c == '\r') {
            if (!i) {
                p++;
                continue;
            }
            break;
        }
        if (c == '-' && !i) {
            while (p < end && !cmd_end((unsigned char)*p) && *p != ' ' && *p != '\t') {
                p++;
            }
            while (p < end && (*p == ' ' || *p == '\t')) {
                p++;
            }
            if (p >= end) {
                break;
            }
            continue;
        }
        out[i++] = (char)c;
        p++;
    }

    if (!i) {
        return 0;
    }

    out[i] = 0;
    st->have_file = 1;
    return 1;
}

unsigned char cli_parse(CliState *st)
{
    const char *p = (const char *)CLIARGS;
    unsigned char tlen;

    memset(st, 0, sizeof(*st));
    st->hw_mode = HW_MODE_AUTO;

    copy_default_fcb_filename(st);

    tlen = cmd_tail_len();
    if (tail_has_ci(p, tlen, "-delay")) {
        st->delay_mode = 1;
    }
    if (tail_has_ci(p, tlen, "-list")) {
        st->run_mode = RUNMODE_LIST;
    }
    if (tail_has_ci(p, tlen, "-msx")) {
        st->hw_mode = HW_MODE_MSX;
    }
    if (tail_has_ci(p, tlen, "-rc")) {
        st->hw_mode = HW_MODE_RC;
    }
    if (tail_has_ci(p, tlen, "-coleco")) {
        st->hw_mode = HW_MODE_COLECO;
    }
    if (tail_has_ci(p, tlen, "-eb")) {
        st->hw_mode = HW_MODE_EB;
    }

    if (!st->have_file && tlen) {
        copy_cmdline_filename(p, tlen, st);
    }

    if (st->run_mode == RUNMODE_LIST) {
        return ERR_OK;
    }
    if (!st->have_file) {
        return ERR_NO_ARG;
    }
    return ERR_OK;
}

void cli_apply_shared(const CliState *st)
{
    sh_set8(OFF_RUN_MODE, st->run_mode);
    sh_set8(OFF_DELAYMD, st->delay_mode);
    sh_set8(OFF_HW_DETECT, st->hw_mode);
}
