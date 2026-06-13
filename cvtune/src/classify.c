#include "classify.h"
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

static const char *find_ext(const char *name)
{
    const char *dot = 0;
    const char *p = name;
    while (*p) {
        if (*p == '.') {
            dot = p;
        }
        p++;
    }
    return dot;
}

static unsigned char ext_is(const char *ext, char a, char b, char c)
{
    if (!ext) {
        return 0;
    }
    return to_upper((unsigned char)ext[1]) == a &&
           to_upper((unsigned char)ext[2]) == b &&
           to_upper((unsigned char)ext[3]) == c;
}

static unsigned char probe_ext(const char *base, const char *ext3, char *out, unsigned char outlen)
{
    unsigned char i = 0;
    while (base[i] && i < outlen - 5) {
        out[i] = base[i];
        i++;
    }
    out[i++] = '.';
    out[i++] = ext3[0];
    out[i++] = ext3[1];
    out[i++] = ext3[2];
    out[i] = 0;
    return 1;
}

unsigned char classify_filename(const char *name, unsigned char *engine_out)
{
    const char *ext = find_ext(name);
    char probe[64];
    const char *use = name;

    if (!ext) {
        if (!probe_ext(name, "PT3", probe, sizeof(probe))) {
            return ERR_INVALID_FILENAME;
        }
        use = probe;
        ext = find_ext(use);
    }

    if (ext_is(ext, 'P', 'T', '3') || ext_is(ext, 'P', 'T', '2')) {
        *engine_out = ENGINE_PTX;
        return ERR_OK;
    }
    if (ext_is(ext, 'M', 'Y', 'M')) {
        *engine_out = ENGINE_MYM;
        return ERR_OK;
    }
    return ERR_UNSUPPORTED_FORMAT;
}

void classify_apply_engine(unsigned char engine)
{
    sh_set8(OFF_FILE_ENGINE, engine);
}
