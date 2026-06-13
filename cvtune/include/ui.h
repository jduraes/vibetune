#ifndef UI_H
#define UI_H

void ui_banner(void);
void ui_print_hw(void);
void ui_print_audio_mode(void);
void ui_print_track_status(const char *filename, unsigned char engine);
void ui_print_pt3_metadata(void);
void ui_print_mym_hint(void);
void ui_print_timing_mode(void);
void ui_print_playing(void);
void ui_print_error(unsigned char err);
void ui_print_status(unsigned char status);
void ui_print_exit(void);

#endif
