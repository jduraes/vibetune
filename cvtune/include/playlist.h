#ifndef PLAYLIST_H
#define PLAYLIST_H

unsigned char playlist_scan(void);
void playlist_print(void);
unsigned char playlist_select(unsigned char index);
void playlist_next(void);
void playlist_prev(void);
const char *playlist_current_name(void);

#endif
