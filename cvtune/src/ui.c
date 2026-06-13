#include "ui.h"
#include "cpm.h"
#include "memmap.h"
#include "shared.h"
#include "vtversion.h"

static void print_hex_byte(unsigned char v)
{
    static const char hex[] = "0123456789ABCDEF";
    cpm_conout(hex[(v >> 4) & 0x0F]);
    cpm_conout(hex[v & 0x0F]);
}

void ui_banner(void)
{
    cpm_crlf();
    cpm_print("CVibeTune Player for RomWBW v");
    cpm_print(VT_VERSION);
    cpm_print(", ");
    cpm_print(VT_BUILD_DATE);
    cpm_crlf();
}

void ui_print_hw(void)
{
    /* Hardware description is set by engine_detect_hw in shared HW_CONFIG_DESC pointer.
       For C shell we print a simple line based on hw mode / TS flags. */
    if (sh_get8(OFF_TSFLAG)) {
        cpm_print("Hardware: TurboSound (2x AY-3-8910)");
        cpm_crlf();
        return;
    }
    switch (sh_get8(OFF_HW_DETECT)) {
    case HW_MODE_MSX:
        cpm_print("Hardware: MSX standard ($A0/$A1)");
        break;
    case HW_MODE_RC:
        cpm_print("Hardware: RC2014 standard ($D8/$D0)");
        break;
    case HW_MODE_COLECO:
        cpm_print("Hardware: Coleco ports ($50/$51)");
        break;
    case HW_MODE_EB:
        cpm_print("Hardware: RCZ180 EB module ($68/$60)");
        break;
    default:
        cpm_print("Hardware: auto-detected AY ports");
        break;
    }
    cpm_crlf();
}

void ui_print_audio_mode(void)
{
    if (sh_get8(OFF_AUDIO_MODE) == AUDIO_OUT_TS) {
        cpm_print("Audio mode: TurboSound (auto-detected)");
    } else {
        cpm_print("Audio mode: AY (single-chip)");
    }
    cpm_crlf();
}

void ui_print_track_status(const char *filename, unsigned char engine)
{
    cpm_print("Input file: ");
    cpm_print(filename);
    cpm_crlf();
    if (engine == ENGINE_PTX) {
        cpm_print("Classification: PTx (.pt2/.pt3)");
        cpm_crlf();
        if (sh_get8(OFF_PTX_VARIANT) == PTX_VARIANT_PROTRACKER) {
            cpm_print("PTX variant: ProTracker family");
        } else {
            cpm_print("PTX variant: Vortex Tracker family");
        }
        cpm_crlf();
    } else {
        cpm_print("Classification: MYM (.mym)");
        cpm_crlf();
        ui_print_mym_hint();
    }
}

void ui_print_pt3_metadata(void)
{
    const unsigned char *m = (const unsigned char *)MUSIC_BUF_ADDR;
    unsigned char i;

    if (sh_get8(OFF_FILE_ENGINE) != ENGINE_PTX) {
        return;
    }
    cpm_print("Song: ");
    for (i = 0; i < 30; i++) {
        unsigned char c = m[0x63 + i];
        if (!c || c < 32) {
            break;
        }
        cpm_conout((char)c);
    }
    cpm_crlf();
    cpm_print("Author: ");
    for (i = 0; i < 30; i++) {
        unsigned char c = m[0x63 + 30 + i];
        if (!c || c < 32) {
            break;
        }
        cpm_conout((char)c);
    }
    cpm_crlf();
}

void ui_print_mym_hint(void)
{
    cpm_print("MYM frame hint: 0x");
    print_hex_byte(sh_get8(OFF_MYM_HINT));
    cpm_crlf();
}

void ui_print_timing_mode(void)
{
    /* Match vtune.com: WMOD=0 -> delay path, WMOD!=0 -> HBIOS timer path. */
    if (sh_get8(OFF_WMOD)) {
        cpm_print("Timing: timer mode");
    } else {
        cpm_print("Timing: delay mode");
    }
    cpm_crlf();
}

void ui_print_playing(void)
{
    cpm_print("Playing... (Esc=quit)");
    cpm_crlf();
}

void ui_print_error(unsigned char err)
{
    switch (err) {
    case ERR_NO_ARG:
        cpm_print("Usage: CVibeTune [switches] file[.pt3|.pt2|.mym]  switches: -delay -msx -rc -coleco -eb -list");
        break;
    case ERR_TOO_MANY_ARGS:
        cpm_print("Error: multiple arguments are not supported.");
        cpm_crlf();
        cpm_print("Usage: CVibeTune [switches] file[.pt3|.pt2|.mym]  switches: -delay -msx -rc -coleco -eb -list");
        break;
    case ERR_UNSUPPORTED_FORMAT:
        cpm_print("Error: unsupported extension (supported: .pt2, .pt3, .mym).");
        break;
    case ERR_INVALID_FILENAME:
        cpm_print("Error: invalid CP/M filename (use 8.3 format).");
        break;
    case ERR_FILE_NOT_FOUND:
        cpm_print("Error: file not found.");
        break;
    case ERR_FILE_READ:
        cpm_print("Error: unable to read input file.");
        break;
    case ERR_INVALID_DATA:
        cpm_print("Error: invalid tune structure for selected format.");
        break;
    case ERR_ENGINE_INIT:
        cpm_print("Error: engine initialization failed.");
        break;
    default:
        cpm_print("Error: unknown failure.");
        break;
    }
    cpm_crlf();
}

void ui_print_status(unsigned char status)
{
    switch (status) {
    case STATUS_PLAYING:
        cpm_print("State: Playing");
        break;
    case STATUS_PAUSED:
        cpm_print("State: Paused");
        break;
    case STATUS_LOOP_TRACK:
        cpm_print("Loop mode: Track");
        break;
    case STATUS_LOOP_PLAYLIST:
        cpm_print("Loop mode: Playlist");
        break;
    default:
        cpm_print("Loop mode: Off");
        break;
    }
    cpm_crlf();
}

void ui_print_exit(void)
{
    cpm_print("Exiting.");
    cpm_crlf();
}
