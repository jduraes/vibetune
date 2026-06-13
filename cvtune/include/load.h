#ifndef LOAD_H
#define LOAD_H

unsigned char load_build_fcb(const char *arg);
unsigned char load_validate_access(void);
unsigned char load_validate_structure(unsigned char engine);
unsigned char load_music_file(void);

#endif
