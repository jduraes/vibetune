#include "cli.h"
#include "memmap.h"
#include "shared.h"
#include <string.h>

static unsigned char to_upper(unsigned char c)
{
    if (c >= 'a' && c <= 'z') {
        return (unsigned char)(c - 32);
    }
    return c;
}

static unsigned char cmd_end(unsigned char c)
{
    return c == 0 || c == '\r' || c >= 0x80;
}

static unsigned char str_contains_ci(const char *hay, const char *needle)
{
    const char *h;
    const char *n;
    if (!hay || !needle) {
        return 0;
    }
    while (*hay) {
        h = hay;
        n = needle;
        while (*n && !cmd_end((unsigned char)*h) && to_upper((unsigned char)*h) == to_upper((unsigned char)*n)) {
            h++;
            n++;
        }
        if (*n == 0) {
            return 1;
        }
        hay++;
    }
    return 0;
}

static unsigned char is_switch_token(const char *tok)
{
    return tok[0] == '-' || (tok[0] && str_contains_ci(tok, "-delay"));
}

static unsigned char copy_token(const char *src, char *dst, unsigned char maxlen)
{
    unsigned char i = 0;
    while (src[i] && !cmd_end((unsigned char)src[i]) && src[i] != ' ' && src[i] != '\t' && i < maxlen - 1) {
        dst[i] = src[i];
        i++;
    }
    dst[i] = 0;
    return i;
}

static void skip_ws(const char **p)
{
    while (**p == ' ' || **p == '\t') {
        (*p)++;
    }
}

static unsigned char parse_hw_switch(const char *tok, unsigned char *hw)
{
    if (str_contains_ci(tok, "-msx")) {
        *hw = HW_MODE_MSX;
        return 1;
    }
    if (str_contains_ci(tok, "-rc")) {
        *hw = HW_MODE_RC;
        return 1;
    }
    if (str_contains_ci(tok, "-coleco")) {
        *hw = HW_MODE_COLECO;
        return 1;
    }
    if (str_contains_ci(tok, "-eb")) {
        *hw = HW_MODE_EB;
        return 1;
    }
    return 0;
}

unsigned char cli_parse(CliState *st)
{
    const char *p = (const char *)CLIARGS;
    unsigned char file_count = 0;

    memset(st, 0, sizeof(*st));
    st->hw_mode = HW_MODE_AUTO;

    if (str_contains_ci(p, "-DELAY") || str_contains_ci(p, "-delay")) {
        st->delay_mode = 1;
    }
    if (str_contains_ci(p, "-LIST") || str_contains_ci(p, "-list")) {
        st->run_mode = RUNMODE_LIST;
    }

    skip_ws(&p);
    while (*p && !cmd_end((unsigned char)*p)) {
        char tok[32];
        unsigned char n;

        n = copy_token(p, tok, sizeof(tok));
        if (!n) {
            break;
        }
        p += n;
        skip_ws(&p);

        if (parse_hw_switch(tok, &st->hw_mode)) {
            continue;
        }
        if (str_contains_ci(tok, "-delay") || str_contains_ci(tok, "-list") ||
            str_contains_ci(tok, "-msx") || str_contains_ci(tok, "-rc") ||
            str_contains_ci(tok, "-coleco") || str_contains_ci(tok, "-eb")) {
            continue;
        }
        if (tok[0] == '-') {
            continue;
        }

        if (file_count) {
            return ERR_TOO_MANY_ARGS;
        }
        strncpy(st->filename, tok, sizeof(st->filename) - 1);
        st->filename[sizeof(st->filename) - 1] = 0;
        st->have_file = 1;
        file_count = 1;
        skip_ws(&p);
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
