/* CP/M memory map for cvtune hybrid (RC2014 / RomWBW / ZPM3). */
#ifndef MEMMAP_H
#define MEMMAP_H

#define COM_BASE        0x0100
#define ENGINE_BASE     0x7000
/* engine.bin padded to 128-byte boundary (update if blob grows past 6272 bytes) */
#define ENGINE_PAD      0x1880
#define SHARED_BASE     0x5000
#define BULBA_VARS      0x6000
#define MUSIC_BUF_ADDR  (ENGINE_BASE + ENGINE_PAD)
#define STACK_TOP       0xE000

#define FCB_WORK_ADDR   (BULBA_VARS + 56)
#define DMA_BUFFER_ADDR (BULBA_VARS + 92)
#define SCAN_FCB_ADDR   (BULBA_VARS + 20)
#define TRACK_LIST_ADDR (BULBA_VARS + 220)

#define ENG_JP_SIZE     3
#define ENG_OFF_INIT        0
#define ENG_OFF_TICK        3
#define ENG_OFF_WAITQ       6
#define ENG_OFF_MUTE        9
#define ENG_OFF_PROBE_TIMER 12
#define ENG_OFF_INIT_QDLY   15
#define ENG_OFF_APPLY_QDLY  18
#define ENG_OFF_DETECT_HW   21
#define ENG_OFF_HEAP_CLEAR  24
#define ENG_OFF_TS_MUTE     27
#define ENG_OFF_PTX_DETECT  30
#define ENG_OFF_UPDATE_AUDIO 33
#define ENG_OFF_MIXER_OFF    36

#define OFF_HEAPENDB      0
#define OFF_FILE_ENGINE   1
#define OFF_PTX_VARIANT   2
#define OFF_MYM_HINT      3
#define OFF_DISP_MODE     4
#define OFF_AUDIO_MODE    5
#define OFF_PSG_REG       6
#define OFF_PSG_DATA      7
#define OFF_PSG2_REG      8
#define OFF_PSG2_DATA     9
#define OFF_Z180_IO       12
#define OFF_HW_DETECT     18
#define OFF_HBIOS_PLT     19
#define OFF_PSG_TOUCHED   20
#define OFF_EXIT_MSG      21
#define OFF_PSG_HW_VALID  22
#define OFF_QDLY          24
#define OFF_QDLY0         26
#define OFF_WMOD          34
#define OFF_DELAYMD       35
#define OFF_RUN_MODE      38
#define OFF_TRACK_COUNT   39
#define OFF_TRACK_SEL     40
#define OFF_PLAY_STATE    43
#define OFF_PTX_DONE      44
#define OFF_LOOP_MODE     45
#define OFF_STATUS_MSG    46
#define OFF_MUSIC_SIZE    47
#define OFF_MYM_PTR       51
#define OFF_HBIOSMD       53
#define OFF_TSFLAG        54
#define OFF_TS_DUALHW     55
#define OFF_TS_OFF2       56
#define OFF_TS_LEN2       58

#define ENGINE_NONE     0
#define ENGINE_PTX      1
#define ENGINE_MYM      2

#define PTX_VARIANT_VORTEX      1
#define PTX_VARIANT_PROTRACKER  2

#define PLAY_STOPPED    0
#define PLAY_PLAYING    1
#define PLAY_PAUSED     2

#define LOOP_NONE       0
#define LOOP_TRACK      1
#define LOOP_PLAYLIST   2

#define RUNMODE_PLAY    0
#define RUNMODE_LIST    1

#define HW_MODE_AUTO    0
#define HW_MODE_MSX     1
#define HW_MODE_RC      2
#define HW_MODE_COLECO  3
#define HW_MODE_EB      4

#define AUDIO_OUT_AY    0
#define AUDIO_OUT_TS    1

#define ERR_OK                  0
#define ERR_NO_ARG              1
#define ERR_TOO_MANY_ARGS       2
#define ERR_UNSUPPORTED_FORMAT  3
#define ERR_INVALID_FILENAME    4
#define ERR_FILE_NOT_FOUND      5
#define ERR_FILE_READ           6
#define ERR_INVALID_DATA        7
#define ERR_ENGINE_INIT         8

#define KEY_ESC         0x1B
#define KEY_CTRL_C      0x03
#define KEY_PAUSE       ' '
#define KEY_NEXT        'N'
#define KEY_NEXT_L      'n'
#define KEY_PREV        'P'
#define KEY_PREV_L      'p'
#define KEY_LOOP        'L'
#define KEY_LOOP_L      'l'
#define KEY_QUIT        'Q'
#define KEY_QUIT_L      'q'

#define STATUS_NONE         0
#define STATUS_LOOP_OFF     1
#define STATUS_LOOP_TRACK   2
#define STATUS_LOOP_PLAYLIST 3
#define STATUS_PAUSED       4
#define STATUS_PLAYING      5

#define MAX_TRACKS      32
#define TRACK_NAME_LEN  13
#define CFG_MAGIC       0xA5

#define CLIARGS         0x0081

#endif
