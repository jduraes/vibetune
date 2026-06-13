#ifndef CLI_H
#define CLI_H

#include "memmap.h"

typedef struct {
    char filename[64];
    unsigned char run_mode;
    unsigned char delay_mode;
    unsigned char hw_mode;
    unsigned char have_file;
    unsigned char err;
} CliState;

unsigned char cli_parse(CliState *st);
void cli_apply_shared(const CliState *st);

#endif
