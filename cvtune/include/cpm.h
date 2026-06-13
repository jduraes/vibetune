#ifndef CPM_H
#define CPM_H

void cpm_init_default_dma(void);
void cpm_set_dma(unsigned int addr);
unsigned char cpm_bdos(unsigned char func, unsigned int param);
void cpm_conout(char c);
void cpm_print(const char *s);
void cpm_crlf(void);
unsigned char cpm_const(void);
void cpm_flush_keys(void);
void cpm_hbios_probe_timer(void);

#endif
