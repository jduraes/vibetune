#ifndef CLASSIFY_H
#define CLASSIFY_H

unsigned char classify_filename(const char *name, unsigned char *engine_out);
void classify_apply_engine(unsigned char engine);

#endif
