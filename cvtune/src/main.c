#include "cli.h"
#include "classify.h"
#include "cpm.h"
#include "engine.h"
#include "load.h"
#include "memmap.h"
#include "playlist.h"
#include "shared.h"
#include "ui.h"
#include "vtunecfg.h"
#include <string.h>

static CliState g_cli;
static char g_play_file[64];
static unsigned char g_engine;
static unsigned char g_reload_track;

static void exit_player(unsigned char show_msg)
{
    if (show_msg) {
        ui_print_exit();
    }
    engine_mute();
    cpm_init_default_dma();
}

static unsigned char prepare_file(char *filename)
{
    unsigned char err;

    err = load_resolve_filename(filename, &g_engine);
    if (err) {
        return err;
    }
    classify_apply_engine(g_engine);

    err = load_build_fcb(filename);
    if (err) {
        return err;
    }
    err = load_validate_access();
    if (err) {
        return err;
    }
    return load_validate_structure(g_engine);
}

static void init_engine_runtime(void)
{
    engine_detect_hw();
    engine_probe_timer();
    engine_init_qdly();
    ui_print_timing_mode();
}

static unsigned char start_playback(char *filename)
{
    unsigned char err;

    strncpy(g_play_file, filename, sizeof(g_play_file) - 1);
    g_play_file[sizeof(g_play_file) - 1] = 0;

    err = prepare_file(filename);
    if (err) {
        return err;
    }

    engine_heap_init();
    engine_heap_clear();
    err = load_music_file();
    if (err) {
        return err;
    }

    err = engine_init();
    if (err) {
        return ERR_ENGINE_INIT;
    }

    sh_set8(OFF_EXIT_MSG, 1);
    sh_set8(OFF_PLAY_STATE, PLAY_PLAYING);
    sh_set8(OFF_STATUS_MSG, STATUS_NONE);

    engine_init_qdly();
    engine_apply_qdly();
    engine_update_audio_mode();

    cpm_crlf();
    ui_print_hw();
    ui_print_track_status(g_play_file, g_engine);
    ui_print_pt3_metadata();
    ui_print_audio_mode();
    ui_print_playing();
    return ERR_OK;
}

static void handle_key(unsigned char key)
{
    key &= 0x7F;
    if (!key) {
        return;
    }
    if (key == KEY_ESC || key == KEY_CTRL_C || key == KEY_QUIT || key == KEY_QUIT_L) {
        sh_set8(OFF_PLAY_STATE, PLAY_STOPPED);
        g_reload_track = 0;
        return;
    }
    if (key == KEY_PAUSE) {
        if (sh_get8(OFF_PLAY_STATE) == PLAY_PLAYING) {
            sh_set8(OFF_PLAY_STATE, PLAY_PAUSED);
            engine_mixer_off();
            sh_set8(OFF_STATUS_MSG, STATUS_PAUSED);
        } else if (sh_get8(OFF_PLAY_STATE) == PLAY_PAUSED) {
            sh_set8(OFF_PLAY_STATE, PLAY_PLAYING);
            sh_set8(OFF_STATUS_MSG, STATUS_PLAYING);
        }
        return;
    }
    if (key == KEY_NEXT || key == KEY_NEXT_L) {
        if (sh_get8(OFF_TRACK_COUNT)) {
            playlist_next();
            g_reload_track = 1;
            sh_set8(OFF_PLAY_STATE, PLAY_STOPPED);
        }
        return;
    }
    if (key == KEY_PREV || key == KEY_PREV_L) {
        if (sh_get8(OFF_TRACK_COUNT)) {
            playlist_prev();
            g_reload_track = 1;
            sh_set8(OFF_PLAY_STATE, PLAY_STOPPED);
        }
        return;
    }
    if (key == KEY_LOOP || key == KEY_LOOP_L) {
        unsigned char mode = sh_get8(OFF_LOOP_MODE);
        mode++;
        if (mode > LOOP_PLAYLIST) {
            mode = LOOP_NONE;
        }
        sh_set8(OFF_LOOP_MODE, mode);
        sh_set8(OFF_STATUS_MSG, (unsigned char)(mode + 1));
    }
}

static void print_deferred_status(void)
{
    unsigned char st = sh_get8(OFF_STATUS_MSG);
    if (!st) {
        return;
    }
    sh_set8(OFF_STATUS_MSG, STATUS_NONE);
    ui_print_status(st);
}

static unsigned char reload_current_track(void)
{
    if (sh_get8(OFF_TRACK_COUNT)) {
        return start_playback((char *)playlist_current_name());
    }
    return start_playback(g_play_file);
}

static void playback_loop(void)
{
    unsigned char err;

    while (1) {
        if (g_reload_track) {
            g_reload_track = 0;
            err = reload_current_track();
            if (err) {
                break;
            }
        }

        if (sh_get8(OFF_PLAY_STATE) == PLAY_PLAYING) {
            engine_tick();
        }

        handle_key(cpm_const());
        engine_waitq();
        print_deferred_status();

        if (sh_get8(OFF_PLAY_STATE) != PLAY_STOPPED) {
            continue;
        }

        if (g_reload_track) {
            continue;
        }

        if (sh_get8(OFF_LOOP_MODE) == LOOP_TRACK) {
            err = engine_init();
            if (err) {
                break;
            }
            sh_set8(OFF_PLAY_STATE, PLAY_PLAYING);
            continue;
        }

        if (!sh_get8(OFF_TRACK_COUNT)) {
            break;
        }

        if (sh_get8(OFF_LOOP_MODE) == LOOP_PLAYLIST) {
            playlist_next();
            err = reload_current_track();
            if (err) {
                break;
            }
            continue;
        }
        break;
    }

    cpm_flush_keys();
}

int main(void)
{
    unsigned char err;
    unsigned char count;

    shared_init();
    engine_heap_init();
    sh_set8(OFF_LOOP_MODE, LOOP_NONE);
    sh_set8(OFF_PLAY_STATE, PLAY_STOPPED);
    sh_set8(OFF_PSG_TOUCHED, 0);
    g_reload_track = 0;

    ui_banner();

    err = cli_parse(&g_cli);
    if (err) {
        cpm_crlf();
        cpm_init_default_dma();
        ui_print_error(err);
        return 0;
    }
    cli_apply_shared(&g_cli);
    init_engine_runtime();
    vtunecfg_load();

    if (g_cli.run_mode == RUNMODE_LIST) {
        cpm_print("Scanning directory...");
        cpm_crlf();
        count = playlist_scan();
        cpm_print("Tracks found: ");
        cpm_conout('0' + (count % 10));
        cpm_crlf();
        if (!count) {
            return 0;
        }
        playlist_print();
        err = start_playback((char *)playlist_current_name());
        if (err) {
            cpm_init_default_dma();
            ui_print_error(err);
            return 0;
        }
        playback_loop();
        exit_player(sh_get8(OFF_EXIT_MSG));
        return 0;
    }

    err = start_playback(g_cli.filename);
    if (err) {
        cpm_init_default_dma();
        ui_print_error(err);
        return 0;
    }
    playback_loop();
    exit_player(sh_get8(OFF_EXIT_MSG));
    return 0;
}
