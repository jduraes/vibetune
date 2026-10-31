;===============================================================================
; VIBETUNE - PT2/PT3 music player for RomWBW CP/M (vtune.com; optional MYM via -dMYM)
;===============================================================================
;
; Copyright (C) 2026, Joao Miguel Duraes (fackie), GNU GPL v3 (or later).
; Derived from RomWBW's tune.asm by Wayne Warthen (GNU GPL v3).
;
; Incorporates third-party player engines:
;   - Universal PT2/PT3 player (PTxPlayer) (c) 2004-2007 S.V.Bulba
;     <vorobey@mail.khstu.ru>  http://bulba.untergrund.net (pt3bulba*.inc)
;   - MYMPlay 0.4 by Marq/Lieves!Tuore & Fit (optional; mymeng.inc, -dMYM)
;
; This program is free software: you can redistribute it and/or modify it
; under the terms of the GNU General Public License as published by the
; Free Software Foundation, either version 3 of the License, or (at your
; option) any later version. See the LICENSE file for the full text.
;
#IFDEF VT_IN_ROMWBW
#include "../../ver.inc"
#include "../Tune/cpm.inc"
#include "../../HBIOS/hbios.inc"
#ELSE
#include "../RomWBW/Source/ver.inc"
#include "../RomWBW/Source/Apps/Tune/cpm.inc"
#include "../RomWBW/Source/HBIOS/hbios.inc"
#ENDIF
#include "vtver.inc"

#DEFINE ERR_OK 0
#DEFINE ERR_NO_ARG 1
#DEFINE ERR_TOO_MANY_ARGS 2
#DEFINE ERR_UNSUPPORTED_FORMAT 3
#DEFINE ERR_INVALID_FILENAME 4
#DEFINE ERR_FILE_NOT_FOUND 5
#DEFINE ERR_FILE_READ 6
#DEFINE ERR_INVALID_DATA 7
#DEFINE ERR_ENGINE_INIT 8
#DEFINE ERR_UNKNOWN_SWITCH 9
#DEFINE ERR_FILE_EMPTY 10

#DEFINE ENGINE_NONE 0
#DEFINE ENGINE_PTX 1
#IFDEF MYM
#DEFINE ENGINE_MYM 2
#ENDIF

#DEFINE MAX_TRACKS 128
#DEFINE TRACK_NAME_LEN 13

; Display mode identifiers (DISP_MODE values)
#DEFINE DISP_PLAIN 0
#DEFINE DISP_VT100 1
#DEFINE DISP_ANSI 2

; Screen layout constants (rows, 1-based)
#DEFINE DISP_ROWS 24
#DEFINE DISP_COLS 80
#DEFINE DISP_ROW_BANNER 1
#DEFINE DISP_ROW_STATUS 2
#DEFINE DISP_ROW_LEGEND 3
#DEFINE DISP_ROW_TRACKS 5

; Milestone 4: Playback state machine values
#DEFINE PLAY_STOPPED 0
#DEFINE PLAY_PLAYING 1
#DEFINE PLAY_PAUSED  2

; Milestone 9: Hardware detection and configuration
; Config modes for CLI override flags
#DEFINE HW_MODE_AUTO 0		; Auto-detect via HBIOS + probing
#DEFINE HW_MODE_MSX 1		; Force MSX standard ($A0/$A1)
#DEFINE HW_MODE_RC 2		; Force RC2014 standard ($D8/$D0)
#DEFINE HW_MODE_EB 3		; Force EB module (platform-dependent)
#DEFINE HW_MODE_COLECO 4	; Force Coleco ($50/$51)
#DEFINE HW_MODE_SAA 5		; SAA1099 card ($75/$74, write-only; CFG/CLI only, no probe)

; Milestone 4: PSG hardware abstraction (AY-3-8910, RomWBW standard ports)
; Register select = write register number to PSG_REG_PORT
; Data I/O       = read/write value via PSG_DATA_PORT
; NOTE: These are now set dynamically by hardware detection, not hardcoded.
; Kept as fallback defaults if detection fails.
#DEFINE PSG_REG_PORT_DEFAULT  $A0
#DEFINE PSG_DATA_PORT_DEFAULT $A1
; Milestone 8 prep: optional second chip ports for TurboSound-style routing.
; Default remains single-chip AY until explicit runtime selection is added.
#DEFINE PSG2_REG_PORT_DEFAULT  $A3
#DEFINE PSG2_DATA_PORT_DEFAULT $A2
#DEFINE AUDIO_OUT_AY 0
#DEFINE AUDIO_OUT_TURBOSOUND 1
#DEFINE SND_AY38910 2
; TS topology (VTUNE.CFG byte 5 / -tsm); routines in tsmodule.inc
#DEFINE TS_TOPO_AUTO	0
#DEFINE TS_TOPO_DUALCARD 1
#DEFINE TS_TOPO_MODULE	2

; Tune module load area: heap from MDLADDR up to HEAPENDB page (set at startup).
#DEFINE HEAPEND $C000

; Milestone 6: Input and loop control
#DEFINE LOOP_NONE    0		; no looping
#DEFINE LOOP_TRACK   1		; loop current track indefinitely
#DEFINE LOOP_PLAYLIST 2		; loop through all tracks and restart
; Deferred status after WAITQ (avoids jitter from console I/O before frame delay)
#DEFINE STATUS_NONE         0
#DEFINE STATUS_LOOP_OFF     1
#DEFINE STATUS_LOOP_TRACK   2
#DEFINE STATUS_LOOP_PLAYLIST 3
#DEFINE STATUS_PAUSED       4
#DEFINE STATUS_PLAYING      5
#DEFINE STATUS_LOOP_UI      6	; redraw loop status line (ANSI UI)
#DEFINE STATUS_REDRAW       7	; full UI redraw (R key)
#DEFINE STATUS_OUT_AY       8	; O: output switched to the AY/YM path
#DEFINE STATUS_OUT_SAA      9	; O: output switched to the SAA1099
#DEFINE STATUS_OUT_NONE     10	; O: no alternate output available
; Key bindings
#DEFINE KEY_QUIT   'Q'
#DEFINE KEY_QUIT_L 'q'
#DEFINE KEY_QUIT_ESC $1B
#DEFINE KEY_QUIT_CTRL_C $03
#DEFINE KEY_PAUSE  ' '
#DEFINE KEY_ENTER  $0D		; CR — play selected track while paused
#DEFINE KEY_ENTER_LF $0A	; LF (some consoles)
#DEFINE KEY_NEXT   'N'
#DEFINE KEY_NEXT_L 'n'
#DEFINE KEY_PREV   'P'
#DEFINE KEY_PREV_L 'p'
#DEFINE KEY_LOOP   'L'
#DEFINE KEY_LOOP_L 'l'
#DEFINE KEY_REDRAW   'R'
#DEFINE KEY_REDRAW_L 'r'
#DEFINE KEY_OUTPUT 'O'		; live AY <-> SAA1099 output toggle
#DEFINE KEY_NAV_UP    'W'
#DEFINE KEY_NAV_UP_L  'w'
#DEFINE KEY_NAV_LEFT  'A'
#DEFINE KEY_NAV_LEFT_L 'a'
#DEFINE KEY_NAV_DOWN  'S'
#DEFINE KEY_NAV_DOWN_L 's'
#DEFINE KEY_NAV_RIGHT 'D'
#DEFINE KEY_NAV_RIGHT_L 'd'

; Cross-frame CSI assembler states (ESC_CSI_STATE)
#DEFINE ESC_ST_IDLE 0
#DEFINE ESC_ST_ESC  1			; saw Esc, waiting for [ or O
#DEFINE ESC_ST_CSI  2			; saw Esc [, waiting final
#DEFINE ESC_ST_SS3  3			; saw Esc O, waiting final
#DEFINE ESC_ST_DEL  4			; saw Esc [ 3, waiting ~

; After a CSI arrow, some terminals auto-repeat with only the final letter
; (bare 'A') instead of full ESC [ A. Bare 'A' is also WASD-left — sticky
; treats A/B/C/D as CSI finals until idle TTL expires or another key arrives.
#DEFINE CSI_STICKY_TTL_LEN 60		; ~1.2 s idle clear (~20 ms/frame)

; Paused/playing browse debounce: frames (~20 ms each) after the last nav
; move before reloading (~1.75 s at 88). Hold-arrow/WASD only moves the
; marker; disk reload waits until the key has been released and settled.
#DEFINE NAV_DEBOUNCE_LEN 88
; Quark delay removed — use timing.inc WAITQ (CPU-calibrated ~20 ms/quark).

; Startup run mode
#DEFINE RUNMODE_PLAY 0
#DEFINE RUNMODE_LIST 1
#DEFINE RUNMODE_HELP 2
#DEFINE RUNMODE_CREDITS 3

	.ORG	$0100

START:
	CALL	HEAPENDB_INIT
	XOR	A
	LD	(RUN_MODE), A
	LD	(AUDIO_OUT_MODE), A
	LD	(PLAY_STATE), A
	LD	(PSG_TOUCHED), A
	LD	(EXIT_MSG_ON), A
	LD	(STATUS_MSG_PENDING), A
	; Banner is printed later: by the error/usage paths, or after display-mode
	; detection for plain modes. ANSI-list mode draws it inside the frame.
	; All switches are detected by SCAN_CMDLINE_SWITCHES (inside
	; PARSE_AND_CLASSIFY), which reads $0081 before any BDOS file I/O.
	CALL	PARSE_AND_CLASSIFY
	OR	A
	JP	Z, START_AFTER_PARSE_OK
	CP	ERR_NO_ARG
	JP	Z, START_NO_ARG
	CP	ERR_TOO_MANY_ARGS
	JP	Z, START_TOO_MANY
	CP	ERR_INVALID_FILENAME
	JP	Z, START_INVALID_FILENAME
	CP	ERR_FILE_NOT_FOUND
	JP	Z, START_FILE_NOT_FOUND
	CP	ERR_UNKNOWN_SWITCH
	JP	Z, START_UNKNOWN_SWITCH
	CALL	PRINT_BANNER
	LD	DE, MSG_ERR_UNSUPPORTED
	JP	EXIT_ERR

START_AFTER_PARSE_OK:
	; Help/credits are usage-only: print and exit without probing hardware (avoids pops).
	LD	A, (RUN_MODE)
	CP	RUNMODE_HELP
	JP	Z, START_HELP
	CP	RUNMODE_CREDITS
	JP	Z, START_CREDITS
	CALL	APPLY_LOOP_REQ		; -loop: resolve now that run mode is known
	; Do not probe/query the AY for usage-only or parse errors (avoids pops).
	CALL	DETECT_DISPLAY_MODE
	CALL	UI_SETUP		; decide ANSI-list before printing banner/timing
	CALL	UI_ACTIVE_TEST
	JR	NZ, START_NO_PLAIN_BANNER
	CALL	PRINT_BANNER
START_NO_PLAIN_BANNER:
	CALL	DETECT_HARDWARE_CONFIG
	CALL	PSG_MUTE_ALL		; Belt-and-suspenders: zero all PSG regs after probe
	CALL	BULBA_SYNC_PORTS
	; Snapshot Bulba self-mod + zeroed VARS once, before any INIT/PLAY.
	; TS_INIT must reload this — not a post-play CTX_SAVE (poisoned template).
	CALL	TS_CAPTURE_PRISTINE
	CALL	PROBETIMER
	CALL	INIT_QDLY_BASE
	CALL	UI_ACTIVE_TEST
	JR	NZ, START_NO_PLAIN_TIMING
	CALL	PRINT_TIMING_MODE
	CALL	CRLF
START_NO_PLAIN_TIMING:
	LD	A, (RUN_MODE)
	CP	RUNMODE_LIST
	JP	Z, START_SCAN
	JP	START_VALIDATE_FILE

START_VALIDATE_FILE:
	CALL	VALIDATE_FILE_ACCESS
	OR	A
	JP	NZ, START_VALIDATE_FILE_ERR
	CALL	VALIDATE_FORMAT_STRUCTURE
	OR	A
	JP	Z, START_VALIDATE_ENGINE
	CP	ERR_INVALID_DATA
	JP	Z, START_INVALID_DATA
	JP	START_VALIDATE_FILE_ERR

START_VALIDATE_ENGINE:
	; Engine init runs after LOAD_MUSIC_FILE (MUSIC_BUF must be valid).
	JP	START_LOAD_AND_PLAY

START_VALIDATE_FILE_ERR:
	CP	ERR_FILE_NOT_FOUND
	JP	Z, START_FILE_NOT_FOUND
	LD	DE, MSG_ERR_FILE_READ
	JP	EXIT_ERR

START_HELP:
	CALL	PRINT_BANNER
	CALL	PRINT_USAGE
	LD	DE, MSG_HELP_TEXT
	CALL	PRTSTR
	LD	DE, MSG_PLKEYS
	JP	EXIT_MSG

; Attribution lives here only (not on the plain usage screen).
START_CREDITS:
	CALL	PRINT_BANNER
	LD	DE, MSG_CREDITS
	JP	EXIT_MSG

START_NO_ARG:
	CALL	PRINT_BANNER
	CALL	PRINT_USAGE
	JP	START_EXIT

START_TOO_MANY:
	CALL	PRINT_BANNER
	CALL	PRTERR
	LD	DE, MSG_ERR_TOO_MANY
	CALL	PRSTRL
	CALL	PRINT_USAGE
	JP	START_EXIT

START_UNKNOWN_SWITCH:
	CALL	PRINT_BANNER
	LD	DE, MSG_ERR_UNKNOWN_SWITCH_PFX
	CALL	PRTSTR
	LD	DE, ARG_SCRATCH		; bad token left by validator
	CALL	PRTSTR
	LD	DE, MSG_ERR_UNKNOWN_SWITCH_SFX
	CALL	PRSTRL
	CALL	PRINT_SWITCH_LIST
	JP	START_EXIT

PRINT_BANNER:
	CALL	CRLF
	LD	DE, MSG_BANNER
	CALL	PRTSTR
	JP	CRLF

PRINT_USAGE:
	LD	DE, MSG_USAGE
	CALL	PRSTRL
	CALL	PRINT_SWITCH_LIST
	RET

; Print the shared "Error: " prefix. DE preserved for the message that follows.
PRTERR:
	PUSH	DE
	LD	DE, MSG_ERR_PFX
	CALL	PRTSTR
	POP	DE
	RET

; Error exit: print "Error: " + message at DE + CRLF, then exit to CP/M.
EXIT_ERR:
	CALL	PRTERR
	; fall through to EXIT_MSG
; Message exit: print string at DE + CRLF, then exit to CP/M.
EXIT_MSG:
	CALL	PRSTRL
	JP	START_EXIT

; -loop was parsed before the run mode was known; resolve LOOP_MODE now.
; Playlist mode loops the playlist, direct-file mode loops the track.
APPLY_LOOP_REQ:
	LD	A, (LOOP_REQ)
	OR	A
	RET	Z
	LD	A, (RUN_MODE)
	CP	RUNMODE_LIST
	LD	A, LOOP_TRACK
	JR	NZ, APPLY_LOOP_REQ_SET
	LD	A, LOOP_PLAYLIST
APPLY_LOOP_REQ_SET:
	LD	(LOOP_MODE), A
	RET

START_INVALID_FILENAME:
	CALL	PRINT_BANNER
	LD	DE, MSG_ERR_INVALID_FILENAME
	JP	EXIT_ERR

START_FILE_NOT_FOUND:
	CALL	PRINT_BANNER
	LD	DE, MSG_ERR_FILE_NOT_FOUND
	JP	EXIT_ERR

START_INVALID_DATA:
	LD	DE, MSG_ERR_INVALID_DATA
	JP	EXIT_ERR

START_ENGINE_INIT_ERR:
	LD	DE, MSG_ERR_ENGINE_INIT
	JP	EXIT_ERR

START_LOAD_FAIL:
	CP	ERR_FILE_EMPTY
	JR	Z, START_LOAD_EMPTY
	LD	DE, MSG_ERR_FILE_READ
	JP	EXIT_ERR
START_LOAD_EMPTY:
	LD	DE, MSG_ERR_EMPTY
	JP	EXIT_ERR

START_LOAD_AND_PLAY:
	; Explicit filename path: load and start playback directly.
	; Directory scan/list mode is reserved for future dedicated list entry.
	CALL	HEAP_CLEAR
	CALL	LOAD_MUSIC_FILE
	OR	A
	JP	NZ, START_LOAD_FAIL
	CALL	ENGINE_INIT
	OR	A
	JP	Z, START_LOAD_ENGINE_OK
	CP	ERR_INVALID_DATA
	JP	Z, START_INVALID_DATA
	JP	START_ENGINE_INIT_ERR
START_LOAD_ENGINE_OK:
	LD	A, 1
	LD	(EXIT_MSG_ON), A
	LD	A, PLAY_PLAYING
	LD	(PLAY_STATE), A
	CALL	INIT_QDLY_BASE
	CALL	APPLY_ENGINE_QDLY_ADJ
	LD	A, (FILE_ENGINE)
START_LOAD_SHOW_MODE:
	CALL	META_SNAPSHOT
	CALL	UPDATE_AUDIO_MODE_FROM_MUSIC
	CALL	UI_ACTIVE_TEST
	JR	Z, START_LOAD_SHOW_PLAIN
	CALL	UI_TRACK_STATUS_BLOCK
	JP	MAIN_LOOP
START_LOAD_SHOW_PLAIN:
	CALL	CRLF
	CALL	PRINT_INPUT_FILE_LINE
	CALL	CRLF
	CALL	PRINT_SONG_META_PLAIN
	CALL	PRINT_PLAYBACK_HW_CONFIG
	CALL	GET_STATE_MSG
	CALL	PRSTRL
	JP	MAIN_LOOP

START_SCAN:
	CALL	UI_ACTIVE_TEST		; UI_SETUP already ran after DETECT_DISPLAY_MODE
	JR	NZ, START_SCAN_UI
	LD	DE, MSG_SCANNING
	CALL	PRSTRL
	CALL	SCAN_TRACKS
	LD	DE, MSG_TRACKS_FOUND
	CALL	PRTSTR
	LD	A, (TRACK_COUNT)
	CALL	PRINT_DECIMAL_BYTE
	CALL	CRLF
	CALL	TRACK_COUNT_TEST
	JP	Z, START_EXIT
	CALL	PRINT_TRACK_LIST
	JR	START_SCAN_CLASSIFY
START_SCAN_UI:
	CALL	SCAN_TRACKS
	CALL	TRACK_COUNT_TEST
	JP	Z, START_EXIT
	CALL	UI_SHOW_PLAYLIST
START_SCAN_CLASSIFY:
	CALL	COPY_SELECTED_TRACK_TO_ARG
	CALL	CLASSIFY_ARG_EXTENSION
	OR	A
	JP	NZ, START_EXIT
	JP	START_VALIDATE_FILE

START_EXIT:
	; Silence hardware first (before BDOS / deep call chains).
	CALL	START_EXIT_SILENCE
	; Restore CP/M default DMA (0080h) before returning to CCP/BDOS.
	CALL	BDOS_DMA_DEFAULT
START_EXIT_MSG:
	LD	A, (EXIT_MSG_ON)
	OR	A
	JR	Z, START_EXIT_DONE
	LD	DE, MSG_EXITING
	CALL	PRSTRL
START_EXIT_DONE:
	; Drop keys that arrived during "Done..." / ANSI teardown (fn 6
	; only — same path as input; never CONST, which fills kbchar).
	CALL	FLUSH_KEYS
	; Return to CP/M via BDOS system reset (function 0).
	LD	C, 0
	JP	BDOS

; Mute PSG on exit / track switch. Always write mute (do not gate on
; PSG_TOUCHED): a skipped mute leaves the last note sustaining after a crash
; or a reload that never ticked.
START_EXIT_SILENCE:
	XOR	A
	LD	(PSG_TOUCHED), A
	LD	A, (SAAMD)
	OR	A
	JP	NZ, SAA_INIT		; SAA: full reset = silence (all amplitudes 0);
					; TSMOD_MUTE would write AY sequences into SAA regs
	LD	A, (TSFLAG)
	OR	A
	JR	NZ, START_EXIT_SILENCE_CHK
	LD	A, (TS_DUALHW)
	OR	A
	JR	NZ, START_EXIT_SILENCE_CHK
	LD	A, (TS_TOPOLOGY)
	CP	TS_TOPO_MODULE
	JP	Z, START_EXIT_SILENCE_MODULE
	JP	START_EXIT_SILENCE_ONE
START_EXIT_SILENCE_CHK:
	LD	A, (TS_DUALHW)
	OR	A
	JP	NZ, TS_MUTE_BOTH_HARDWARE
	LD	A, (TS_TOPOLOGY)
	CP	TS_TOPO_MODULE
	JP	Z, START_EXIT_SILENCE_MODULE
START_EXIT_SILENCE_ONE:
	CALL	RESTORE_PLAY_PSG_PORTS
	JP	PSG_MUTE_ALL
START_EXIT_SILENCE_MODULE:
	JP	TSMOD_MUTE

; Milestone 1A: Load display + AY config from VTUNE.CFG if present.
; Config file format (binary; written by vtunecfg.com):
;   byte 0: magic = 0xA5
;   byte 1: DISP_MODE (0=plain, 1=VT100, 2=ANSI)
;   byte 2: flags (bit 0 = ANSI colour)
;   byte 3: rows (0 -> default 24)
;   byte 4: cols (0 -> default 80)
;   byte 5: TS topology (0=auto, 1=dual-card, 2=module;
;           absent in old files -> auto)
;   byte 6: primary AY card (0=auto, 1=MSX, 2=RC, 3=EB, 4=Coleco, 5=SAA1099)
;   byte 7: second card for dual-card (0=none, 1..4, 5=SAA as O alternate)
; Missing file or invalid magic → DISP_MODE stays DISP_PLAIN, cards auto.
; CLI (-msx/-rc/-eb/-coleco/-tsm) overrides CFG. No VT100/ANSI probing.
; Output: DISP_MODE is valid and stable for all subsequent display calls.
#DEFINE CFG_MAGIC $A5
DETECT_DISPLAY_MODE:
	; Build FCB for VTUNE.CFG in CFG_FCB
	CALL	BUILD_CFG_FCB
	; Set DMA to DMA_BUFFER (safe: structural validation not yet run)
	LD	DE, DMA_BUFFER
	LD	C, $1A
	CALL	BDOS
	; Open config file (BDOS 0Fh)
	LD	DE, CFG_FCB
	LD	C, $0F
	CALL	BDOS
	CP	$FF
	JR	Z, DETECT_DISP_NO_CFG	; file not found — use default
	; Read one 128-byte block (BDOS 14h)
	XOR	A
	LD	(DMA_BUFFER+5), A	; old 5-byte CFG files -> byte 5 reads as 0 (TS auto)
	LD	DE, CFG_FCB
	LD	C, $14
	CALL	BDOS
	OR	A
	JR	NZ, DETECT_DISP_CLOSE	; read error — use default
	; Validate magic byte
	LD	A, (DMA_BUFFER)
	CP	CFG_MAGIC
	JR	NZ, DETECT_DISP_CLOSE
	; Load DISP_MODE from byte 1
	LD	A, (DMA_BUFFER+1)
	CP	DISP_ANSI + 1
	JR	NC, DETECT_DISP_CLOSE	; out of range — use default
	LD	(DISP_MODE), A
	; Byte 2: flags (bit 0 = ANSI colour)
	LD	A, (DMA_BUFFER+2)
	AND	$01
	LD	(CFG_FLAGS), A
	; Byte 3: rows (0 -> default 24)
	LD	A, (DMA_BUFFER+3)
	OR	A
	JR	NZ, DETECT_DISP_ROWS_OK
	LD	A, 24
DETECT_DISP_ROWS_OK:
	LD	(CFG_ROWS), A
	; Byte 4: cols (0 -> default 80)
	LD	A, (DMA_BUFFER+4)
	OR	A
	JR	NZ, DETECT_DISP_COLS_OK
	LD	A, 80
DETECT_DISP_COLS_OK:
	LD	(CFG_COLS), A
	; Byte 5: TS topology. CLI (-tsm) wins: do not clobber a non-auto value.
	LD	A, (TS_TOPOLOGY)
	OR	A
	JR	NZ, DETECT_DISP_CARDS
	LD	A, (DMA_BUFFER+5)
	CP	3
	JR	NC, DETECT_DISP_CARDS	; out of range — keep auto
	LD	(TS_TOPOLOGY), A
DETECT_DISP_CARDS:
	; Bytes 6-7: AY cards (old files zero-filled → auto / none).
	; Byte 6 also accepts 5 = SAA1099; byte 7 accepts 5 too, but only as
	; the O-toggle alternate output — never as a TS second AY
	; (AY_CARD_TO_TS2 rejects it, so TS dual-card stays AY-only).
	LD	A, (DMA_BUFFER+6)
	CP	6
	JR	C, DETECT_DISP_C1_OK
	XOR	A
DETECT_DISP_C1_OK:
	LD	(CFG_AY_CARD1), A
	LD	A, (DMA_BUFFER+7)
	CP	6
	JR	C, DETECT_DISP_C2_OK
	XOR	A
DETECT_DISP_C2_OK:
	LD	(CFG_AY_CARD2), A
DETECT_DISP_CLOSE:
	; Close config file (BDOS 10h)
	LD	DE, CFG_FCB
	LD	C, $10
	CALL	BDOS
DETECT_DISP_NO_CFG:
	; Final range clamp (ensures DISP_MODE is always valid)
	LD	A, (DISP_MODE)
	CP	DISP_ANSI + 1
	JR	C, DETECT_DISP_DONE
	XOR	A
	LD	(DISP_MODE), A
DETECT_DISP_DONE:
	RET

; From CP/M page 0: high byte of BDOS vector at 7; module load stops one page below.
HEAPENDB_INIT:
	LD	A, (7)
	DEC	A
	LD	(HEAPENDB), A
	RET

; Zero player + TS context before load (VARS .. MUSIC_BUF-1).
; Starts at VARS, NOT HEAP: parse buffers / TRACK_LIST / BULBA_PORTS sit
; below VARS and must survive. Must NOT clear through HEAPEND ($C000): that
; range includes the CP/M stack, so an LDIR there on track reload corrupts
; return addresses (crash + sustained last note). MUSIC_BUF is overwritten
; by LOAD_MUSIC_FILE.
HEAP_CLEAR:
	LD	HL, VARS
	XOR	A
	LD	(HL), A
	LD	DE, VARS + 1
	LD	BC, MUSIC_BUF - VARS - 1
	LDIR
	RET

; Build a CP/M FCB in CFG_FCB for VTUNE.CFG (drive 0, current drive).
BUILD_CFG_FCB:
	LD	HL, CFG_FCB
	LD	B, 36
BUILD_CFG_CLR:
	XOR	A
	LD	(HL), A
	INC	HL
	DJNZ	BUILD_CFG_CLR
	; Name field: "VTUNE   CFG" (8+3, space-padded)
	LD	HL, CFG_FCB + 1
	LD	DE, MSG_CFG_NAME
	LD	B, 11
BUILD_CFG_NAME:
	LD	A, (DE)
	LD	(HL), A
	INC	HL
	INC	DE
	DJNZ	BUILD_CFG_NAME
	RET

; Parse one command-line file argument and classify extension.
; If no extension is present, probe supported extensions in this order:
;   .pt3, .pt2, .mym
; Returns A = ERR_OK, ERR_NO_ARG, ERR_TOO_MANY_ARGS,
;            ERR_UNSUPPORTED_FORMAT, ERR_INVALID_FILENAME, ERR_FILE_NOT_FOUND.
PARSE_AND_CLASSIFY:
	CALL	PARSE_CMDLINE
	OR	A
	RET	NZ
	LD	A, (RUN_MODE)
	CP	RUNMODE_PLAY
	JP	Z, CLASSIFY_ARG_EXTENSION
	XOR	A
	RET

; Case-insensitive substring search within bounded haystack (B bytes at HL).
STRINDEX_UP_LEN:
STRINDEX_UP_LEN_TRY:
	LD	A, B
	OR	A
	JR	Z, STRINDEX_UP_LEN_FAIL
	PUSH	HL
	PUSH	DE
	CALL	STRCMP_UP
	POP	DE
	POP	HL
	JR	Z, STRINDEX_UP_LEN_OK
	INC	HL
	DEC	B
	JR	STRINDEX_UP_LEN_TRY
STRINDEX_UP_LEN_FAIL:
	OR	$FF
	RET
STRINDEX_UP_LEN_OK:
	XOR	A
	RET

; Z = found if needle appears in bounded CLI tail or default FCB name field.
; DE = needle on entry. Uses GET_CMD_TAIL_LEN (does not require HL=$81).
SCAN_SWITCH_IN_CMD:
	PUSH	DE
	CALL	GET_CMD_TAIL_LEN
	POP	DE
	LD	A, B
	OR	A
	JR	Z, SCAN_SWITCH_FCB
	CALL	STRINDEX_UP_LEN
	RET	Z
; Substring search in default FCB name+ext ($5D..$67, 11 bytes). Leading switches
; only (e.g. vtune -delay rl2wof). Interior NUL bytes are skipped, not fatal.
SCAN_SWITCH_FCB:
	LD	HL, FCB + 1
	LD	B, 11
	JP	STRINDEX_UP_LEN

; Scan command line for switches (any token order). Primary: $0081 like tune.com.
; Table-driven: each entry is token ptr, target var ptr, value.
SCAN_CMDLINE_SWITCHES:
	LD	BC, SCAN_SW_TABLE
SCAN_SW_LOOP:
	LD	A, (BC)
	LD	E, A
	INC	BC
	LD	A, (BC)
	LD	D, A
	INC	BC
	LD	A, D
	OR	E
	RET	Z			; end of table
	PUSH	BC
	CALL	SCAN_SWITCH_IN_CMD	; DE=token; Z if present
	POP	BC
	JR	NZ, SCAN_SW_NEXT
	LD	A, (BC)		; var ptr -> HL
	LD	L, A
	INC	BC
	LD	A, (BC)
	LD	H, A
	INC	BC
	LD	A, (BC)		; value
	INC	BC
	LD	(HL), A
	JR	SCAN_SW_LOOP
SCAN_SW_NEXT:
	INC	BC
	INC	BC
	INC	BC
	JR	SCAN_SW_LOOP

; Z = 1 if A is NUL, CR, or CP/M end-of-line (high bit set on last byte).
CMD_CHAR_END:
	AND	$7F
	OR	A
	RET	Z
	CP	0DH
	RET

; Compare strings at HL and DE (case-insensitive). HL may end at NUL, CR, or
; CP/M high-bit delimiter. Needle (DE) drives the walk; Z = needle consumed.
; HL is preserved in all cases (callers compare the same token against
; several needles in a row). No PUSH/POP AF around the compare — POP AF
; would restore F and discard the CP result.
STRCMP_UP:
	PUSH	HL
STRCMP_UP_LOOP:
	LD	A, (DE)
	OR	A
	JR	Z, STRCMP_UP_MATCH
	PUSH	AF
	CALL	TO_UPPER
	LD	C, A
	POP	AF
	LD	A, (HL)
	CALL	CMD_CHAR_END
	JR	Z, STRCMP_UP_NOMATCH
	CALL	TO_UPPER
	CP	C
	JR	NZ, STRCMP_UP_NOMATCH
	INC	HL
	INC	DE
	JR	STRCMP_UP_LOOP
STRCMP_UP_NOMATCH:
	POP	HL
	OR	$FF
	RET
STRCMP_UP_MATCH:
	POP	HL
	XOR	A
	RET

; Parse CP/M command line: tune.com-style tail scan + default FCB filename.
; Returns A = error code.
PARSE_CMDLINE:
	XOR	A
	LD	(HW_DETECT_MODE), A
	LD	(ARG_HAVE), A
	LD	HL, ARG_BUFFER
	LD	B, 128

PARSE_CLR_ARG_BUF:
	LD	(HL), A
	INC	HL
	DJNZ	PARSE_CLR_ARG_BUF
	CALL	SCAN_CMDLINE_SWITCHES
	; Reject unknown -foo tokens even in -list/-help/-credits (those modes
	; used to skip the token walk, so typos like -tms were silently ignored).
	CALL	VALIDATE_SWITCH_TOKENS
	OR	A
	RET	NZ
	LD	A, (RUN_MODE)
	CP	RUNMODE_LIST
	JR	Z, PARSE_CL_DONE
	CP	RUNMODE_HELP
	JR	Z, PARSE_CL_DONE
	CP	RUNMODE_CREDITS
	JR	Z, PARSE_CL_DONE
	CALL	COPY_FCB_TO_ARG
	; Tail filename wins over the FCB so a switch may follow the file.
	; PARSE_SWITCH_ONLY stays 0 until a tail filename is accepted; the FCB
	; name is only kept when the tail has no filename token.
	XOR	A
	LD	(PARSE_SWITCH_ONLY), A
	CALL	PARSE_TOKENS_FOR_FILENAME
	OR	A
	RET	NZ
	LD	A, (ARG_HAVE)
	OR	A
	JP	Z, PARSE_ERR_NO_ARG
PARSE_CL_DONE:
	XOR	A
	RET

; Copy CP/M default FCB ($5C) filename into ARG_BUFFER when usable.
; Blank or '-' first name char => leave ARG_HAVE=0 (caller uses token scan).
COPY_FCB_TO_ARG:
	XOR	A
	LD	(ARG_HAVE), A
	LD	HL, FCB+1
	LD	A, (HL)
	CP	' '
	RET	Z
	CP	'-'
	RET	Z
	LD	DE, ARG_BUFFER
	LD	B, 8

COPY_FCB_NAME:
	LD	A, (HL)
	CP	' '
	JR	Z, COPY_FCB_NAME_SKIP
	CALL	TO_UPPER
	LD	(DE), A
	INC	DE
	INC	HL
	DJNZ	COPY_FCB_NAME
	JR	COPY_FCB_EXT

COPY_FCB_NAME_SKIP:
	INC	HL
	DJNZ	COPY_FCB_NAME

COPY_FCB_EXT:
	LD	HL, FCB+9
	LD	A, (HL)
	CP	' '
	JR	Z, COPY_FCB_DONE
	CP	'-'			; 8-char name: CCP parks "-sw" in the ext field
	JR	Z, COPY_FCB_DONE
	LD	A, '.'
	LD	(DE), A
	INC	DE
	LD	B, 3

COPY_FCB_EXT_LOOP:
	LD	A, (HL)
	CP	' '
	JR	Z, COPY_FCB_DONE
	CALL	TO_UPPER
	LD	(DE), A
	INC	DE
	INC	HL
	DJNZ	COPY_FCB_EXT_LOOP

COPY_FCB_DONE:
	XOR	A
	LD	(DE), A
	LD	A, 1
	LD	(ARG_HAVE), A
	RET

; Effective command-tail length from CP/M byte $0080, clamped to first
; NUL/CR/high-bit terminator inside that declared span.
; ZPM3 quirk: $0080 may be 0 even when a tail is present at $0081 — in that
; case derive the length by scanning to the first terminator (max 127).
; Returns B = effective length, HL = $0081.
GET_CMD_TAIL_LEN:
	LD	A, ($0080)
	OR	A
	JR	NZ, GET_CMD_TAIL_DECLARED
	LD	HL, $0081
	LD	B, 0
GET_CMD_TAIL_SCAN:
	LD	A, B
	CP	127
	JR	Z, GET_CMD_TAIL_DONE
	LD	A, (HL)
	CALL	CMD_CHAR_END
	JR	Z, GET_CMD_TAIL_DONE
	INC	HL
	INC	B
	JR	GET_CMD_TAIL_SCAN
GET_CMD_TAIL_DECLARED:
	LD	D, A
	LD	HL, $0081
	LD	B, 0
GET_CMD_TAIL_CLAMP:
	LD	A, D
	OR	A
	JR	Z, GET_CMD_TAIL_DONE
	LD	A, (HL)
	CALL	CMD_CHAR_END
	JR	Z, GET_CMD_TAIL_DONE
	INC	HL
	INC	B
	DEC	D
	JR	GET_CMD_TAIL_CLAMP

GET_CMD_TAIL_DONE:
	LD	HL, $0081
	RET

; First non-switch tail token is the filename (either side of the switches).
; A second non-switch token is too many. Returns A = ERR_TOO_MANY_ARGS or 0.
PARSE_TOKENS_FOR_FILENAME:
	CALL	GET_CMD_TAIL_LEN

PARSE_TOK_SKIP:
	LD	A, B
	OR	A
	RET	Z
	LD	A, (HL)
	CP	' '
	JR	Z, PARSE_TOK_ADV
	CALL	CMD_CHAR_END
	JR	Z, PARSE_TOK_ADV
	JR	PARSE_TOK_TOKEN

PARSE_TOK_ADV:
	INC	HL
	DEC	B
	JR	PARSE_TOK_SKIP

PARSE_TOK_TOKEN:
	LD	DE, ARG_SCRATCH
	LD	A, (HL)
	CP	'"'
	JR	Z, PARSE_TOK_QUOTED

PARSE_TOK_UNQ:
	LD	A, B
	OR	A
	JR	Z, PARSE_TOK_DISPATCH
	LD	A, (HL)
	CP	' '
	JR	Z, PARSE_TOK_DISPATCH
	CALL	CMD_CHAR_END
	JR	Z, PARSE_TOK_DISPATCH
	LD	(DE), A
	INC	DE
	INC	HL
	DEC	B
	JR	PARSE_TOK_UNQ

PARSE_TOK_QUOTED:
	INC	HL
	DEC	B

PARSE_TOK_QLOOP:
	LD	A, B
	OR	A
	JR	Z, PARSE_TOK_DISPATCH
	LD	A, (HL)
	CP	'"'
	JR	Z, PARSE_TOK_QEND
	LD	(DE), A
	INC	DE
	INC	HL
	DEC	B
	JR	PARSE_TOK_QLOOP

PARSE_TOK_QEND:
	INC	HL
	DEC	B

PARSE_TOK_DISPATCH:
	XOR	A
	LD	(DE), A
	PUSH	HL			; tail position
	PUSH	BC			; B = remaining length; IS_KNOWN clobbers BC
	LD	HL, ARG_SCRATCH
	CALL	APPLY_IF_SWITCH
	POP	BC
	POP	HL
	CP	2
	JP	Z, PARSE_ERR_BAD_SWITCH
	OR	A
	JR	NZ, PARSE_TOK_SKIP_AFTER
	LD	A, (PARSE_SWITCH_ONLY)
	OR	A
	JP	NZ, PARSE_ERR_TOO_MANY

PARSE_TOK_TAKE_FILENAME:
	LD	A, 1
	LD	(ARG_HAVE), A
	LD	(PARSE_SWITCH_ONLY), A
	PUSH	HL			; keep tail; copy uses HL
	PUSH	BC
	LD	HL, ARG_SCRATCH
	LD	DE, ARG_BUFFER

PARSE_TOK_COPY:
	LD	A, (HL)
	LD	(DE), A
	OR	A
	JR	Z, PARSE_TOK_COPY_DONE
	INC	HL
	INC	DE
	JR	PARSE_TOK_COPY

PARSE_TOK_COPY_DONE:
	POP	BC
	POP	HL
	JP	PARSE_TOK_SKIP

PARSE_TOK_SKIP_AFTER:
	JP	PARSE_TOK_SKIP

; HL = token. Returns A=0 filename, A=1 known switch, A=2 unknown switch.
APPLY_IF_SWITCH:
	LD	A, (HL)
	CP	'-'
	JR	Z, APPLY_IF_SWITCH_CHK
	XOR	A
	RET
APPLY_IF_SWITCH_CHK:
	CALL	IS_KNOWN_SWITCH_TOKEN
	OR	A
	JR	Z, APPLY_IF_SWITCH_Y
	LD	A, 2
	RET
APPLY_IF_SWITCH_Y:
	LD	A, 1
	RET

; HL = NUL-terminated token. Z (A=0) if it exactly matches a known switch.
IS_KNOWN_SWITCH_TOKEN:
	LD	BC, SWITCH_TOKEN_TABLE
IS_KNOWN_SW_LOOP:
	LD	A, (BC)
	LD	E, A
	INC	BC
	LD	A, (BC)
	LD	D, A
	INC	BC
	OR	E
	JR	Z, IS_KNOWN_SW_NO
	PUSH	BC
	CALL	SWITCH_TOKEN_EQ
	POP	BC
	RET	Z
	JR	IS_KNOWN_SW_LOOP
IS_KNOWN_SW_NO:
	OR	$FF
	RET

; Print "Valid switches: " + the table tokens, space-separated, then CRLF.
PRINT_SWITCH_LIST:
	LD	DE, MSG_VALID_SW
	CALL	PRTSTR
	LD	BC, SWITCH_TOKEN_TABLE
PRINT_SW_LOOP:
	LD	A, (BC)
	LD	E, A
	INC	BC
	LD	A, (BC)
	LD	D, A
	INC	BC
	OR	E
	JP	Z, CRLF
	PUSH	BC
	CALL	PRTSTR
	LD	A, ' '
	CALL	PRTCHR
	POP	BC
	JR	PRINT_SW_LOOP

; Exact case-insensitive match of token HL to needle DE (both must end together).
; Z if equal. Preserves HL. Clobbers AF/BC/DE.
SWITCH_TOKEN_EQ:
	PUSH	HL
	PUSH	DE
SWITCH_TOKEN_EQ_LOOP:
	LD	A, (DE)
	OR	A
	JR	Z, SWITCH_TOKEN_EQ_NEEDLE_END
	PUSH	AF
	CALL	TO_UPPER
	LD	C, A
	POP	AF
	LD	A, (HL)
	CALL	CMD_CHAR_END
	JR	Z, SWITCH_TOKEN_EQ_NO
	CALL	TO_UPPER
	CP	C
	JR	NZ, SWITCH_TOKEN_EQ_NO
	INC	HL
	INC	DE
	JR	SWITCH_TOKEN_EQ_LOOP
SWITCH_TOKEN_EQ_NEEDLE_END:
	LD	A, (HL)
	CALL	CMD_CHAR_END
	JR	NZ, SWITCH_TOKEN_EQ_NO
	POP	DE
	POP	HL
	XOR	A
	RET
SWITCH_TOKEN_EQ_NO:
	POP	DE
	POP	HL
	OR	$FF
	RET

; Walk command-tail tokens; any -foo that is not a known switch → error.
; Same tokenizer bounds as PARSE_TOKENS_FOR_FILENAME. Returns A=0 or ERR_*.
VALIDATE_SWITCH_TOKENS:
	CALL	GET_CMD_TAIL_LEN
VAL_SW_SKIP:
	LD	A, B
	OR	A
	JR	Z, VAL_SW_OK
	LD	A, (HL)
	CALL	CMD_CHAR_END
	JR	Z, VAL_SW_OK
	CP	' '
	JR	Z, VAL_SW_ADV
	CP	9
	JR	Z, VAL_SW_ADV
	JR	VAL_SW_TOKEN
VAL_SW_ADV:
	INC	HL
	DEC	B
	JR	VAL_SW_SKIP
VAL_SW_TOKEN:
	LD	DE, ARG_SCRATCH
VAL_SW_UNQ:
	LD	A, B
	OR	A
	JR	Z, VAL_SW_DISPATCH
	LD	A, (HL)
	CALL	CMD_CHAR_END
	JR	Z, VAL_SW_DISPATCH
	CP	' '
	JR	Z, VAL_SW_DISPATCH
	CP	9
	JR	Z, VAL_SW_DISPATCH
	LD	(DE), A
	INC	DE
	INC	HL
	DEC	B
	JR	VAL_SW_UNQ
VAL_SW_DISPATCH:
	XOR	A
	LD	(DE), A
	PUSH	HL
	PUSH	BC
	LD	HL, ARG_SCRATCH
	LD	A, (HL)
	CP	'-'
	JR	NZ, VAL_SW_NEXT
	CALL	IS_KNOWN_SWITCH_TOKEN
	OR	A
	JR	Z, VAL_SW_NEXT
	POP	BC
	POP	HL
	LD	A, ERR_UNKNOWN_SWITCH
	RET
VAL_SW_NEXT:
	POP	BC
	POP	HL
	JR	VAL_SW_SKIP
VAL_SW_OK:
	XOR	A
	RET

PARSE_ERR_NO_ARG:
	LD	A, ERR_NO_ARG
	RET

PARSE_ERR_TOO_MANY:
	LD	A, ERR_TOO_MANY_ARGS
	RET

PARSE_ERR_BAD_SWITCH:
	LD	A, ERR_UNKNOWN_SWITCH
	RET

; Classify ARG_BUFFER extension as PTx or MYM.
; Returns A = ERR_OK or ERR_UNSUPPORTED_FORMAT.
CLASSIFY_ARG_EXTENSION:
	LD	HL, ARG_BUFFER
	LD	DE, 0

CLASS_SCAN_LOOP:
	LD	A, (HL)
	OR	A
	JR	Z, CLASS_SCAN_DONE
	CP	'.'
	JR	NZ, CLASS_SCAN_NEXT
	LD	D, H
	LD	E, L

CLASS_SCAN_NEXT:
	INC	HL
	JR	CLASS_SCAN_LOOP

CLASS_SCAN_DONE:
	LD	A, D
	OR	E
	JR	Z, RESOLVE_MISSING_EXTENSION
	EX	DE, HL
	INC	HL

	LD	A, (HL)
	OR	A
	JR	Z, CLASS_UNSUPPORTED
	CALL	TO_UPPER
	CP	'P'
	JR	Z, CLASS_TRY_PTX
#IFDEF MYM
	CP	'M'
	JR	Z, CLASS_TRY_MYM
#ENDIF
	JR	CLASS_UNSUPPORTED

CLASS_TRY_PTX:
	INC	HL
	LD	A, (HL)
	CALL	TO_UPPER
	CP	'T'
	JR	NZ, CLASS_UNSUPPORTED
	INC	HL
	LD	A, (HL)
	CP	'2'
	JR	Z, CLASS_PTX_END
	CP	'3'
	JR	NZ, CLASS_UNSUPPORTED

CLASS_PTX_END:
	INC	HL
	LD	A, (HL)
	OR	A
	JR	NZ, CLASS_UNSUPPORTED
	LD	A, ENGINE_PTX
	LD	(FILE_ENGINE), A
	XOR	A
	RET

#IFDEF MYM
CLASS_TRY_MYM:
	INC	HL
	LD	A, (HL)
	CALL	TO_UPPER
	CP	'Y'
	JR	NZ, CLASS_UNSUPPORTED
	INC	HL
	LD	A, (HL)
	CALL	TO_UPPER
	CP	'M'
	JR	NZ, CLASS_UNSUPPORTED
	INC	HL
	LD	A, (HL)
	OR	A
	JR	NZ, CLASS_UNSUPPORTED
	LD	A, ENGINE_MYM
	LD	(FILE_ENGINE), A
	XOR	A
	RET
#ENDIF

CLASS_UNSUPPORTED:
	LD	A, ERR_UNSUPPORTED_FORMAT
	RET

; Resolve extensionless ARG_BUFFER by probing files in this order:
;   .PT3 -> .PT2 -> .MYM
; On success, ARG_BUFFER is updated in-place with the found extension and
; FILE_ENGINE is set accordingly.
; Returns A = ERR_OK, ERR_INVALID_FILENAME, or ERR_FILE_NOT_FOUND.
RESOLVE_MISSING_EXTENSION:
	; Find NUL terminator in ARG_BUFFER (HL points at end).
	LD	HL, ARG_BUFFER
RESOLVE_FIND_END:
	LD	DE, ARG_BUFFER + 127
	LD	A, H
	CP	D
	JR	C, RESOLVE_FIND_STEP
	JR	NZ, RESOLVE_HAVE_END
	LD	A, L
	CP	E
	JR	NC, RESOLVE_HAVE_END

RESOLVE_FIND_STEP:
	LD	A, (HL)
	OR	A
	JR	Z, RESOLVE_HAVE_END
	CP	0DH
	JR	Z, RESOLVE_HAVE_END
	INC	HL
	JR	RESOLVE_FIND_END

RESOLVE_HAVE_END:
	PUSH	HL			; keep end pointer for each candidate and final restore

	; Try .PT3 first
	POP	HL
	PUSH	HL
	CALL	APPEND_EXT_PT3
	CALL	BUILD_FCB_FROM_ARG
	OR	A
	JR	NZ, RESOLVE_FAIL_INVALID
	CALL	PROBE_FCB_EXISTS
	OR	A
	JR	Z, RESOLVE_TRY_PT2
	LD	A, ENGINE_PTX
	LD	(FILE_ENGINE), A
	POP	HL
	XOR	A
	RET

RESOLVE_TRY_PT2:
	POP	HL
	PUSH	HL
	CALL	APPEND_EXT_PT2
	CALL	BUILD_FCB_FROM_ARG
	OR	A
	JR	NZ, RESOLVE_FAIL_INVALID
	CALL	PROBE_FCB_EXISTS
	OR	A
#IFDEF MYM
	JR	Z, RESOLVE_TRY_MYM
#ELSE
	JR	Z, RESOLVE_FAIL_NOT_FOUND
#ENDIF
	LD	A, ENGINE_PTX
	LD	(FILE_ENGINE), A
	POP	HL
	XOR	A
	RET

#IFDEF MYM
RESOLVE_TRY_MYM:
	POP	HL
	PUSH	HL
	CALL	APPEND_EXT_MYM
	CALL	BUILD_FCB_FROM_ARG
	OR	A
	JR	NZ, RESOLVE_FAIL_INVALID
	CALL	PROBE_FCB_EXISTS
	OR	A
	JR	Z, RESOLVE_FAIL_NOT_FOUND
	LD	A, ENGINE_MYM
	LD	(FILE_ENGINE), A
	POP	HL
	XOR	A
	RET
#ENDIF

RESOLVE_FAIL_INVALID:
	POP	HL
	LD	(HL), 0			; restore original extensionless ARG_BUFFER
	LD	A, ERR_INVALID_FILENAME
	RET

RESOLVE_FAIL_NOT_FOUND:
	POP	HL
	LD	(HL), 0			; restore original extensionless ARG_BUFFER
	LD	A, ERR_FILE_NOT_FOUND
	RET

; Append extension string at DE to NUL-terminated buffer at HL.
APPEND_EXT_STR:
	LD	A, (DE)
	OR	A
	JR	Z, APPEND_EXT_STR0
	LD	(HL), A
	INC	HL
	INC	DE
	JR	APPEND_EXT_STR
APPEND_EXT_STR0:
	LD	(HL), 0
	RET

; Append ".PT3" at end pointer HL (which must point to trailing NUL).
APPEND_EXT_PT3:
	LD	DE, MSG_EXT_PT3
	JP	APPEND_EXT_STR

; Append ".PT2" at end pointer HL (which must point to trailing NUL).
APPEND_EXT_PT2:
	LD	DE, MSG_EXT_PT2
	JP	APPEND_EXT_STR

#IFDEF MYM
; Append ".MYM" at end pointer HL (which must point to trailing NUL).
APPEND_EXT_MYM:
	LD	DE, MSG_EXT_MYM
	JP	APPEND_EXT_STR
#ENDIF

; Probe FCB_WORK existence by open/close.
; Returns A=1 if file exists, A=0 if missing.
PROBE_FCB_EXISTS:
	CALL	BDOS_FCB_OPEN
	CP	$FF
	JR	Z, PROBE_FCB_MISS
	CALL	BDOS_FCB_CLOSE
	LD	A, 1
	RET

PROBE_FCB_MISS:
	XOR	A
	RET

; Stage 2 validation: build CP/M FCB from argument and verify open/read path.
; Returns A = ERR_OK, ERR_INVALID_FILENAME, ERR_FILE_NOT_FOUND, ERR_FILE_READ.
VALIDATE_FILE_ACCESS:
	CALL	BUILD_FCB_FROM_ARG
	OR	A
	RET	NZ

	CALL	BDOS_FCB_OPEN
	CP	$FF
	JR	Z, VALIDATE_FILE_MISSING

	LD	DE, DMA_BUFFER
	LD	C, $1A
	CALL	BDOS

	LD	DE, FCB_WORK
	LD	C, $14
	CALL	BDOS
	CP	0
	JR	Z, VALIDATE_FILE_CLOSE_OK
	CP	1
	JR	Z, VALIDATE_FILE_CLOSE_OK

	CALL	BDOS_FCB_CLOSE
	LD	A, ERR_FILE_READ
	RET

VALIDATE_FILE_CLOSE_OK:
	CALL	BDOS_FCB_CLOSE
	XOR	A
	RET

VALIDATE_FILE_MISSING:
	LD	A, ERR_FILE_NOT_FOUND
	RET

; Stage 2 lightweight structural checks from first DMA block.
; Returns A = ERR_OK or ERR_INVALID_DATA.
VALIDATE_FORMAT_STRUCTURE:
	LD	A, (FILE_ENGINE)
#IFDEF MYM
	CP	ENGINE_MYM
	JR	Z, VALIDATE_MYM_STRUCTURE
#ENDIF
	CP	ENGINE_PTX
	JR	Z, VALIDATE_PTX_STRUCTURE
	LD	A, ERR_INVALID_DATA
	RET

#IFDEF MYM
VALIDATE_MYM_STRUCTURE:
	; First word = frame/row count; reject zero or absurdly large.
	LD	A, (DMA_BUFFER)
	LD	HL, DMA_BUFFER+1
	OR	(HL)
	JP	Z, VALIDATE_FORMAT_INVALID
	LD	A, (DMA_BUFFER+1)
	CP	64
	JP	NC, VALIDATE_FORMAT_INVALID
	XOR	A
	RET
#ENDIF

VALIDATE_PTX_STRUCTURE:
	CALL	PTX_MATCH_VORTEX_HEADER
	OR	A
	JR	Z, VALIDATE_PTX_OK
	CALL	PTX_MATCH_PROTRACKER_HEADER
	OR	A
	JR	Z, VALIDATE_PTX_OK
	; Classic layout: plain 30-byte name at +0, signature at $1E. The old
	; 16-byte printable-prefix gate was fatal for these; the signature
	; match is the real check, so the fallback runs unconditionally.
	CALL	PTX_MATCH_VORTEX_HDR_C
	OR	A
	JR	Z, VALIDATE_PTX_OK
	CALL	PTX_MATCH_PROTRACKER_HDR_C
	OR	A
	JP	NZ, VALIDATE_FORMAT_INVALID

VALIDATE_PTX_OK:
	XOR	A
	RET

PTX_MATCH_SIG:
	LD	A, (DE)
	OR	A
	RET	Z
	CP	(HL)
	JR	NZ, PTX_MATCH_SIG_BAD
	INC	DE
	INC	HL
	JR	PTX_MATCH_SIG

PTX_MATCH_SIG_BAD:
	LD	A, 1
	RET

PTX_SIG_VORTEX:
	.DB	"Vortex Tracker", 0
PTX_SIG_PROTRACKER:
	.DB	"ProTracker ", 0

PTX_MATCH_VORTEX_HEADER:
	LD	HL, DMA_BUFFER
	JR	PTX_MATCH_VORTEX_GO
PTX_MATCH_VORTEX_MUSIC:
	LD	HL, MUSIC_BUF
PTX_MATCH_VORTEX_GO:
	LD	DE, PTX_SIG_VORTEX
	JP	PTX_MATCH_SIG
PTX_MATCH_VORTEX_HDR_C:		; classic layout: signature at $1E
	LD	HL, DMA_BUFFER + $1E
	JR	PTX_MATCH_VORTEX_GO
PTX_MATCH_VORTEX_MUS_C:
	LD	HL, MUSIC_BUF + $1E
	JR	PTX_MATCH_VORTEX_GO

PTX_MATCH_PROTRACKER_HEADER:
	LD	HL, DMA_BUFFER
	JR	PTX_MATCH_PROTRACKER_GO
PTX_MATCH_PROTRACKER_MUSIC:
	LD	HL, MUSIC_BUF
PTX_MATCH_PROTRACKER_GO:
	LD	DE, PTX_SIG_PROTRACKER
	JP	PTX_MATCH_SIG
PTX_MATCH_PROTRACKER_HDR_C:	; classic layout: signature at $1E
	LD	HL, DMA_BUFFER + $1E
	JR	PTX_MATCH_PROTRACKER_GO
PTX_MATCH_PROTRACKER_MUS_C:
	LD	HL, MUSIC_BUF + $1E
	JR	PTX_MATCH_PROTRACKER_GO

VALIDATE_FORMAT_INVALID:
	LD	A, ERR_INVALID_DATA
	RET

; Stage 3 validation: engine-specific initialization checkpoint.
; Returns A = ERR_OK, ERR_INVALID_DATA, or ERR_ENGINE_INIT.
ENGINE_INIT:
	LD	A, (FILE_ENGINE)
	CP	ENGINE_PTX
	JP	Z, ENGINE_INIT_PTX
#IFDEF MYM
	CP	ENGINE_MYM
	JP	Z, ENGINE_INIT_MYM
#ENDIF
	LD	A, ERR_INVALID_DATA
	RET

ENGINE_INIT_PTX:
	CALL	PTX_MATCH_VORTEX_MUSIC
	OR	A
	JP	Z, ENGINE_INIT_PTX_BULBA
	CALL	PTX_MATCH_PROTRACKER_MUSIC
	OR	A
	JP	Z, ENGINE_INIT_PTX_BULBA
	CALL	PTX_MATCH_VORTEX_MUS_C
	OR	A
	JP	Z, ENGINE_INIT_PTX_BULBA
	CALL	PTX_MATCH_PROTRACKER_MUS_C
	OR	A
	JP	Z, ENGINE_INIT_PTX_BULBA
	LD	A, ERR_INVALID_DATA
	RET

ENGINE_INIT_PTX_BULBA:
	; Mute using still-valid TSFLAG/TS_DUALHW from the previous track,
	; then clear those flags for the new init.
	CALL	START_EXIT_SILENCE
	XOR	A
	LD	(PTX_DONE), A
	LD	(TSFLAG), A
	LD	(TS_DUALHW), A
	LD	(TS_OFF2), A
	LD	(TS_OFF2+1), A
	CALL	BULBA_SYNC_PORTS
	CALL	PTX_DETECT_TURBOSOUND
	OR	A
	JR	Z, ENGINE_INIT_PTX_SINGLE
	CALL	TS_PORTS_SETUP
	LD	A, (TS_DUALHW)
	OR	A
	JR	Z, ENGINE_INIT_PTX_SINGLE
	CALL	TS_INIT
	LD	A, (TS_TOPOLOGY)
	CP	TS_TOPO_MODULE
	CALL	Z, TSMOD_MUTE		; both virtual chips; INIT ROUT is per-chip only
	XOR	A
	RET

ENGINE_INIT_PTX_SINGLE:
	; Playlist re-init: prior track has mutated Bulba self-mod. Dual TS_INIT
	; reloads TS_CTXTMPL; single path must too or INIT jumps into garbage
	; (crash on RL2WOF→RL2WOFTS when module dual is refused).
	CALL	TS_END_DUAL_SESSION
	CALL	TS_LOAD_TMPL
	LD	A, BULBA_SETUP_INIT
	LD	(BULBA_START + 10), A
	CALL	BULBA_START
	XOR	A
	RET

; Milestone 3: Scan current drive for .PT2/.PT3 files (and .MYM if -dMYM).
; Fills TRACK_LIST with NUL-terminated 8.3 name strings (TRACK_NAME_LEN each).
; Sets TRACK_COUNT. Returns A = count.
; Ordering follows CP/M directory slot order which is deterministic per disk image.
SCAN_TRACKS:
	XOR	A
	LD	(TRACK_COUNT), A
	LD	(TRACK_SELECTED), A

	; Clear wildcard FCB
	LD	HL, SCAN_FCB
	LD	B, 36
SCAN_FCB_CLR:
	XOR	A
	LD	(HL), A
	INC	HL
	DJNZ	SCAN_FCB_CLR

	; Fill name+ext fields with '?'
	LD	HL, SCAN_FCB+1
	LD	B, 11
SCAN_FCB_WILD:
	LD	(HL), '?'
	INC	HL
	DJNZ	SCAN_FCB_WILD

	; Set DMA to DMA_BUFFER
	LD	DE, DMA_BUFFER
	LD	C, $1A
	CALL	BDOS

	; Search first
	LD	DE, SCAN_FCB
	LD	C, $11
	CALL	BDOS
	CP	$FF
	JP	Z, SCAN_DONE

SCAN_LOOP:
	; A = entry index (0-3) in DMA_BUFFER; each entry = 32 bytes
	LD	L, A
	LD	H, 0
	ADD	HL, HL
	ADD	HL, HL
	ADD	HL, HL
	ADD	HL, HL
	ADD	HL, HL
	LD	DE, DMA_BUFFER
	ADD	HL, DE

	; Skip deleted entries ($E5).
	; Do not force user 0 here: BDOS search already scopes to current user area.
	LD	A, (HL)
	CP	$E5
	JP	Z, SCAN_NEXT

	; Extract name/ext, check for supported extension
	PUSH	HL
	CALL	EXTRACT_TRACK_NAME
	POP	HL
	OR	A
	JP	Z, SCAN_NEXT

	; Deduplicate: skip if already in list
	CALL	TRACK_LIST_FIND
	OR	A
	JP	NZ, SCAN_NEXT

	; Add to track list
	CALL	TRACK_LIST_ADD

SCAN_NEXT:
	LD	DE, SCAN_FCB
	LD	C, $12
	CALL	BDOS
	CP	$FF
	JP	Z, SCAN_DONE
	JP	SCAN_LOOP

SCAN_DONE:
	; Restore DMA to default ($0080) before returning from scan.
	; The DMA was set to DMA_BUFFER during BDOS 11h/12h calls; if we don't restore it,
	; any subsequent BDOS call may read/write wrong location, corrupting memory.
	CALL	BDOS_DMA_DEFAULT
	LD	A, (TRACK_COUNT)
	RET

; Extract name from directory entry at HL into SCAN_NAME_BUF.
; Checks extension against PT2/PT3/MYM.
; Returns A=1 if supported, A=0 if not.
EXTRACT_TRACK_NAME:
	PUSH	BC
	PUSH	DE
	PUSH	HL

	INC	HL		; skip user byte
	LD	DE, SCAN_NAME_BUF
	LD	B, 8

EXTR_NAME_LOOP:
	LD	A, (HL)
	INC	HL		; always advance
	AND	$7F		; strip attribute bit
	CP	' '
	JR	Z, EXTR_NAME_SKIP
	LD	(DE), A
	INC	DE
EXTR_NAME_SKIP:
	DJNZ	EXTR_NAME_LOOP

	; HL now points to ext[0]; copy 3 ext bytes to SCAN_EXT_BUF
	LD	A, (HL)
	AND	$7F
	LD	(SCAN_EXT_BUF), A
	INC	HL
	LD	A, (HL)
	AND	$7F
	LD	(SCAN_EXT_BUF+1), A
	INC	HL
	LD	A, (HL)
	AND	$7F
	LD	(SCAN_EXT_BUF+2), A

	; Check: PT2 / PT3
	LD	A, (SCAN_EXT_BUF)
	CP	'P'
#IFDEF MYM
	JR	NZ, EXTR_TRY_MYM
#ELSE
	JR	NZ, EXTR_UNSUPPORTED
#ENDIF
	LD	A, (SCAN_EXT_BUF+1)
	CP	'T'
#IFDEF MYM
	JR	NZ, EXTR_TRY_MYM
#ELSE
	JR	NZ, EXTR_UNSUPPORTED
#ENDIF
	LD	A, (SCAN_EXT_BUF+2)
	CP	'2'
	JR	Z, EXTR_EXT_OK
	CP	'3'
	JR	Z, EXTR_EXT_OK
	JR	EXTR_UNSUPPORTED

#IFDEF MYM
EXTR_TRY_MYM:
	LD	A, (SCAN_EXT_BUF)
	CP	'M'
	JR	NZ, EXTR_UNSUPPORTED
	LD	A, (SCAN_EXT_BUF+1)
	CP	'Y'
	JR	NZ, EXTR_UNSUPPORTED
	LD	A, (SCAN_EXT_BUF+2)
	CP	'M'
	JR	NZ, EXTR_UNSUPPORTED
#ENDIF

EXTR_EXT_OK:
	; Append '.' + 3 ext chars + NUL to DE
	LD	A, '.'
	LD	(DE), A
	INC	DE
	LD	A, (SCAN_EXT_BUF)
	LD	(DE), A
	INC	DE
	LD	A, (SCAN_EXT_BUF+1)
	LD	(DE), A
	INC	DE
	LD	A, (SCAN_EXT_BUF+2)
	LD	(DE), A
	INC	DE
	XOR	A
	LD	(DE), A
	POP	HL
	POP	DE
	POP	BC
	LD	A, 1
	RET

EXTR_UNSUPPORTED:
	POP	HL
	POP	DE
	POP	BC
	XOR	A
	RET

; Z if the playlist is empty (TRACK_COUNT = 0). A = TRACK_COUNT.
; RET preserves flags, so callers branch on the result directly.
TRACK_COUNT_TEST:
	LD	A, (TRACK_COUNT)
	OR	A
	RET

; Search TRACK_LIST for SCAN_NAME_BUF.
; Returns A=1 if found, A=0 if not.
TRACK_LIST_FIND:
	CALL	TRACK_COUNT_TEST
	JR	Z, TRACK_FIND_NOTFOUND
	LD	B, A
	LD	HL, TRACK_LIST

TRACK_FIND_LOOP:
	LD	DE, SCAN_NAME_BUF
	PUSH	HL
	PUSH	BC
	LD	B, TRACK_NAME_LEN

TRACK_CMP_LOOP:
	LD	A, (DE)
	CP	(HL)
	JR	NZ, TRACK_CMP_MISS
	OR	A
	JR	Z, TRACK_CMP_MATCH
	INC	HL
	INC	DE
	DJNZ	TRACK_CMP_LOOP

TRACK_CMP_MATCH:
	POP	BC
	POP	HL
	LD	A, 1
	RET

TRACK_CMP_MISS:
	POP	BC
	POP	HL
	LD	DE, TRACK_NAME_LEN
	ADD	HL, DE
	DJNZ	TRACK_FIND_LOOP

TRACK_FIND_NOTFOUND:
	XOR	A
	RET

; Add SCAN_NAME_BUF to TRACK_LIST if not full.
TRACK_LIST_ADD:
	LD	A, (TRACK_COUNT)
	CP	MAX_TRACKS
	RET	NC
	; Compute destination: TRACK_LIST + count * TRACK_NAME_LEN
	CALL	UI_TRACK_PTR
	; Copy SCAN_NAME_BUF to HL (TRACK_NAME_LEN bytes)
	LD	DE, SCAN_NAME_BUF
	LD	B, TRACK_NAME_LEN
TRACK_ADD_COPY:
	LD	A, (DE)
	LD	(HL), A
	INC	HL
	INC	DE
	DJNZ	TRACK_ADD_COPY
	LD	HL, TRACK_COUNT
	INC	(HL)
	RET

; Print all tracks in TRACK_LIST.
; Selected item (index == TRACK_SELECTED) is prefixed with "> ".
; All others are prefixed with "  ".
PRINT_TRACK_LIST:
	CALL	TRACK_COUNT_TEST
	RET	Z
	LD	B, A		; B = loop counter (TRACK_COUNT down to 1)
	LD	C, 0		; C = current 0-based index
	LD	HL, TRACK_LIST

PRINT_TRACK_LOOP:
	PUSH	BC
	PUSH	HL
	; Compare C (current index) to TRACK_SELECTED
	LD	A, (TRACK_SELECTED)
	CP	C
	JR	NZ, PRINT_TRACK_UNSEL
	LD	A, '>'
	CALL	PRTCHR
	LD	A, ' '
	CALL	PRTCHR
	JR	PRINT_TRACK_NAME
PRINT_TRACK_UNSEL:
	LD	A, ' '
	CALL	PRTCHR
	LD	A, ' '
	CALL	PRTCHR
PRINT_TRACK_NAME:
	LD	D, H
	LD	E, L
	CALL	PRSTRL
	POP	HL
	LD	DE, TRACK_NAME_LEN
	ADD	HL, DE
	POP	BC
	INC	C		; advance 0-based index
	DJNZ	PRINT_TRACK_LOOP
	RET

; Print A as decimal (0-99).
PRINT_DECIMAL_BYTE:
	LD	B, 0
PRINT_DEC_TENS:
	CP	10
	JR	C, PRINT_DEC_EMIT
	SUB	10
	INC	B
	JR	PRINT_DEC_TENS
PRINT_DEC_EMIT:
	PUSH	AF
	LD	A, B
	OR	A
	JR	Z, PRINT_DEC_UNITS
	ADD	A, '0'
	CALL	PRTCHR
PRINT_DEC_UNITS:
	POP	AF
	ADD	A, '0'
	JP	PRTCHR

;===============================================================================
; Milestone 4: Playback architecture foundation
;===============================================================================

; Z180 slow I/O (tune.com SLOWIO/NORMIO). Z180_IO_BASE=$C0 on RCZ180 EB per CFGTBL.
PSG_IO_SLOW_ENTER:
	PUSH	AF
	PUSH	BC
	LD	A, (Z180_IO_BASE)
	CP	$FF
	JR	Z, PSG_IO_ENTER_DONE
	ADD	A, $32
	LD	C, A
	LD	B, 0
	IN	A, (C)
	LD	(PSG_IO_DCSAV), A
	OR	$30
	OUT	(C), A
PSG_IO_ENTER_DONE:
	POP	BC
	POP	AF
	RET

PSG_IO_SLOW_EXIT:
	PUSH	AF
	PUSH	BC
	LD	A, (Z180_IO_BASE)
	CP	$FF
	JR	Z, PSG_IO_EXIT_DONE
	ADD	A, $32
	LD	C, A
	LD	B, 0
	LD	A, (PSG_IO_DCSAV)
	OUT	(C), A
PSG_IO_EXIT_DONE:
	POP	BC
	POP	AF
	RET

; Bulk-write 14 AY registers from (HL). Matches tune.com ROUT/LOUT for RomWBW.
; Input: HL = register block (regs 0-13).
; Z180: OUT (C),A / OUTI use full BC as the port — B must be 0 or the write
; hits BC = (B<<8)|C (e.g. B=$0D → high byte aliases SC126 LED latch decode).
PSG_ROUT_BLOCK:
	LD	A, 1
	LD	(PSG_TOUCHED), A
	LD	A, (SAAMD)
	OR	A
	JR	Z, PSG_ROUT_BLOCK_AY
	; SAA1099 backend: translate the 14-byte AY image at (HL).
	; TSMOD_CURSEL $FE (TS module chip 2) -> SAA channels 3-5.
	DI
	PUSH	IX			; SAA_XLATE uses IX
	LD	A, (TSMOD_CURSEL)
	CP	$FE
	LD	A, 0
	JR	NZ, PSG_ROUT_SAA0
	LD	A, 3
PSG_ROUT_SAA0:
	CALL	SAA_XLATE
	POP	IX
	EI
	RET
PSG_ROUT_BLOCK_AY:
	DI
	CALL	TSMOD_SLOWIO		; slow enter + optional module chip select
	LD	A, (PSG_DATA_PORT)
	LD	D, A
	LD	A, (PSG_REG_PORT)
	LD	E, A
	XOR	A
PSG_ROUT_LOOP:
	LD	C, E
	LD	B, 0
	OUT	(C), A
	LD	C, D
	LD	B, 0
	OUTI				; (C)<-(HL), HL++, B--
	INC	A
	CP	13
	JR	NZ, PSG_ROUT_LOOP
	LD	C, E
	LD	B, 0
	OUT	(C), A
	LD	A, (HL)
	AND	A
	JP	M, PSG_ROUT_DONE
	LD	C, D
	LD	B, 0
	OUT	(C), A
PSG_ROUT_DONE:
	CALL	PSG_IO_SLOW_EXIT
	EI
	RET

; Mute like tune.com MUTE+ROUT: zero shadow block, flush to hardware.
PSG_MUTE_ROUT:
	LD	HL, PSG_MUTE_REGS
	LD	B, 14
	XOR	A
PSG_MUTE_ZERO:
	LD	(HL), A
	INC	HL
	DJNZ	PSG_MUTE_ZERO
	LD	A, $3F			; mixer: disable all tone/noise (0=enable on AY)
	LD	(PSG_MUTE_REGS + 7), A
	LD	HL, PSG_MUTE_REGS
	JP	PSG_ROUT_BLOCK

PSG_MUTE_ALL:
	LD	A, 1
	LD	(PSG_TOUCHED), A
	; tune.com default: direct ROUT mute (zeros + bulk write), not BF_SNDRESET.
	JP	PSG_MUTE_ROUT

; Playback state machine dispatcher.
; Called once per audio frame (50 Hz, polled in M6 main loop).
; Checks PLAY_STATE; if PLAYING dispatches to per-engine tick.
; Returns: nothing. All registers preserved.
PLAYBACK_TICK:
	PUSH	AF
	PUSH	BC
	PUSH	DE
	PUSH	HL
	LD	A, (PLAY_STATE)
	CP	PLAY_PLAYING
	JR	NZ, PLAYBACK_TICK_DONE
	; Dispatch on FILE_ENGINE
	LD	A, (FILE_ENGINE)
	CP	ENGINE_PTX
	JP	Z, PTX_ENGINE_TICK
#IFDEF MYM
	CP	ENGINE_MYM
	JP	Z, MYM_ENGINE_TICK
#ENDIF
PLAYBACK_TICK_DONE:
	POP	HL
	POP	DE
	POP	BC
	POP	AF
	RET

;-------------------------------------------------------------------------------
; Milestone 5: PTx engine — PT3 uses Bulba player from tune.asm (pt3bulba.inc).
;-------------------------------------------------------------------------------
#include "pt3shim.inc"
#include "pt3bulba.inc"

#include "timing.inc"

#include "ansiui.inc"

#include "tsmodule.inc"

#include "saa1099.inc"

#DEFINE PTX_HDR_OFFSET $62
#DEFINE PT3SIG0 'P'
#DEFINE PT3SIG1 'T'
#DEFINE PT3SIG2 '3'
#DEFINE PT3SIG3 '!'
#DEFINE PTX_PATCHSZ 52
; Bulba VARS slice size (VAR0END-VARS = ChanA/B/C+misc+VT_+16). Keep in sync
; with the VARS layout below; used for .DS before the EQU would be visible.
#DEFINE PTX_CTXSIZ 109
#DEFINE TS_VTNT_SIZ 432		; VT_+16..VT_+255 (240) + NT_ (192)

PTX_ENGINE_TICK:
	LD	A, (TSFLAG)
	OR	A
	JR	Z, PTX_ENGINE_TICK_SINGLE
	LD	A, (TS_DUALHW)
	OR	A
	JR	Z, PTX_ENGINE_TICK_SINGLE
	CALL	TS_PLAYQUARK
	JR	PTX_ENGINE_TICK_AFTER_QUARK

PTX_ENGINE_TICK_SINGLE:
	CALL	BULBA_START + 5

PTX_ENGINE_TICK_AFTER_QUARK:
	CALL	PTX_ENGINE_CHECK_END
	LD	A, 1
	LD	(PSG_TOUCHED), A
	JP	PLAYBACK_TICK_DONE

; tune.com PTXLP / PTxPlay.txt: SETUP bit7 or PTX_DONE when module order finishes.
; Dual TurboSound: both instances must report bit7 (old_vibetune PTXLP / TSSET1+TSSET2).
PTX_ENGINE_CHECK_END:
	LD	A, (PTX_DONE)
	OR	A
	JR	NZ, PTX_ENGINE_STOP
	LD	A, (TSFLAG)
	OR	A
	JR	Z, PTX_ENGINE_CHECK_SINGLE
	LD	A, (TS_DUALHW)
	OR	A
	JR	Z, PTX_ENGINE_CHECK_SINGLE
	LD	A, (TSSET1)
	BIT	7, A
	RET	Z
	LD	A, (TSSET2)
	BIT	7, A
	RET	Z
	JR	PTX_ENGINE_STOP
PTX_ENGINE_CHECK_SINGLE:
	LD	A, (BULBA_START + 10)
	BIT	7, A
	RET	Z
PTX_ENGINE_STOP:
	LD	A, PLAY_STOPPED
	LD	(PLAY_STATE), A
	RET

TS_PORTS_SETUP:
	LD	A, (SAAMD)
	OR	A
	JR	Z, TS_PORTS_SETUP_AY
	; SAA1099 backend: one chip has 6 tone channels — play both TS chips
	; on it, chip 1 -> SAA ch 0-2, chip 2 -> SAA ch 3-5.  Reuse the module
	; topology: TS_SETPORTS1/2_MOD set TSMOD_CURSEL ($FF/$FE), and the SAA
	; branch in ROUT maps that to base channel 0/3.
	; Seed chip-1 ports from the AY play pair so an O-toggle to AY has
	; sane ports (SAA mode otherwise leaves TS_PORT1_* zeroed).
	LD	A, (PSG_PLAY_REG_PORT)
	LD	(TS_PORT1_RSEL), A
	LD	A, (PSG_PLAY_DATA_PORT)
	LD	(TS_PORT1_RDAT), A
	LD	A, TS_TOPO_MODULE
	LD	(TS_TOPOLOGY), A
	LD	A, 1
	LD	(TS_DUALHW), A
	RET
TS_PORTS_SETUP_AY:
	LD	A, (PSG_PLAY_REG_PORT)
	LD	(TS_PORT1_RSEL), A
	LD	(TS_PORT2_RSEL), A
	LD	A, (PSG_PLAY_DATA_PORT)
	LD	(TS_PORT1_RDAT), A
	LD	(TS_PORT2_RDAT), A
	CALL	TS_ASSIGN_DESC1
	XOR	A
	LD	(TS_DUALHW), A

	LD	A, (TS_TOPOLOGY)
	CP	TS_TOPO_MODULE
	JP	Z, TS_PORTS_SETUP_MODULE
	CP	TS_TOPO_DUALCARD
	JR	NZ, TS_PORTS_SETUP_AUTO

	; Dual-card + SAA as second card: v0.1.35 vtunecfg forced dual-card
	; just to declare the O-toggle alternate. card2=5 can never be a TS
	; second AY — reinterpret as the AVR-module probe so the user's
	; module topology is healed without re-running vtunecfg.
	LD	A, (CFG_AY_CARD2)
	CP	HW_MODE_SAA
	JP	Z, TS_PORTS_SETUP_MODULE
	JP	TS_PORTS_CFG_DUAL

TS_PORTS_SETUP_AUTO:
	; Auto: try a second real AY (HBIOS). Do NOT promote Hi-Z to
	; AVR module — write-only AY clones (e.g. KC89C72) and empty
	; buses look identical to the dual-AVR module. Use CFG/-tsm.
	JP	TS_PORTS_TRY_DUALCARD

; CFG dual-card: chip1 = current play ports, chip2 = CFG_AY_CARD2.
; RomWBW does not enumerate two AYs; Z180 must not guess alien pairs.
TS_PORTS_CFG_DUAL:
	LD	A, (CFG_AY_CARD2)
	OR	A
	RET	Z			; no second card configured
	CALL	AY_CARD_TO_TS2
	OR	A
	RET	NZ			; unknown / auto id
	; Refuse chip2 ports inside the Z180 internal I/O window.
	LD	A, (TS_PORT2_RSEL)
	CALL	AY_PORT_IN_Z180_WIN
	RET	NZ
	LD	A, (TS_PORT2_RDAT)
	CALL	AY_PORT_IN_Z180_WIN
	RET	NZ
	CALL	TS_ASSIGN_DESC2
	CALL	TS_VERIFY_DUAL_PORTS
	RET	NZ
	LD	A, 1
	LD	(TS_DUALHW), A
	RET

; Map CFG card id in A to TS_PORT2_*. A=0 ok, A!=0 if auto/invalid.
AY_CARD_TO_TS2:
	CP	HW_MODE_MSX
	JR	Z, AY_CARD_TS2_MSX
	CP	HW_MODE_RC
	JR	Z, AY_CARD_TS2_RC
	CP	HW_MODE_EB
	JR	Z, AY_CARD_TS2_EB
	CP	HW_MODE_COLECO
	JR	Z, AY_CARD_TS2_COLECO
	LD	A, 1
	RET
AY_CARD_TS2_MSX:
	LD	A, $A0
	LD	(TS_PORT2_RSEL), A
	LD	A, $A1
	LD	(TS_PORT2_RDAT), A
	XOR	A
	RET
AY_CARD_TS2_RC:
	LD	A, $D8
	LD	(TS_PORT2_RSEL), A
	LD	A, $D0
	LD	(TS_PORT2_RDAT), A
	XOR	A
	RET
AY_CARD_TS2_EB:
	LD	A, $68
	LD	(TS_PORT2_RSEL), A
	LD	A, $60
	LD	(TS_PORT2_RDAT), A
	XOR	A
	RET
AY_CARD_TS2_COLECO:
	LD	A, $50
	LD	(TS_PORT2_RSEL), A
	LD	A, $51
	LD	(TS_PORT2_RDAT), A
	XOR	A
	RET

; Probe HBIOS / tune-style fallback for a second distinct AY. Sets TS_DUALHW
; on success. On Z180, skip the non-readback card swap (unsafe I/O window).
TS_PORTS_TRY_DUALCARD:
	CALL	HBIOS_IDENT_OK
	JR	NZ, TS_PORTS_TRY_PROBE

	LD	C, 1			; Query sound unit 1 (second device)
	LD	B, BF_SNDQUERY
	LD	E, BF_SNDQ_DEV
	RST	08
	OR	A
	JR	NZ, TS_PORTS_TRY_PROBE
	LD	A, B
	CP	SND_AY38910
	JR	NZ, TS_PORTS_TRY_PROBE

	LD	A, (TS_PORT1_RSEL)
	CP	D
	JR	NZ, TS_PORTS_TRY_DISTINCT
	LD	A, (TS_PORT1_RDAT)
	CP	E
	JR	Z, TS_PORTS_TRY_PROBE

TS_PORTS_TRY_DISTINCT:
	LD	A, D
	LD	(TS_PORT2_RSEL), A
	LD	A, E
	LD	(TS_PORT2_RDAT), A
	JP	TS_PORTS_SETUP_DUAL_OK

TS_PORTS_TRY_PROBE:
	; Do not assign Coleco/MSX as a phantom chip2 — that would
	; enable dual-card mute/routing on a single AY.
	LD	A, (HBIOS_PLATFORM_ID)
	CP	$08			; SCZ180
	RET	Z
	CP	$0A			; RCZ180
	RET	Z
	RET

; Require two distinct data ports before enabling dual-chip playback.
TS_PORTS_SETUP_DUAL_OK:
	CALL	TS_ASSIGN_DESC2
	CALL	TS_VERIFY_DUAL_PORTS
	RET	NZ
	LD	A, 1
	LD	(TS_DUALHW), A
	RET

; Explicit -tsm / CFG module: one port pair, both chips via 0xFF/0xFE.
;
; The module is Hi-Z on reads — HBIOS/auto detection cannot see it — so CLI
; port forces (-msx/-rc/-eb/-coleco) are normal when the build's default ports
; are wrong. Enable dual when the *configured* play ports look Hi-Z (module or
; empty). Readable AY on those ports → real chip → chip 1 only (FF/FE on a
; real AY overlays both streams). Do not shotgun-probe foreign pairs.
; (Auto topology never reaches here — Hi-Z is ambiguous with write-only clones.)
TS_PORTS_SETUP_MODULE:
	CALL	TS_ASSIGN_DESC2
	CALL	TSMOD_PROBE_CONFIGURED
	OR	A
	RET	Z			; readable on play ports → leave TS_DUALHW=0
	LD	A, 1
	LD	(TS_DUALHW), A
	RET

; Probe only PSG_REG_PORT/PSG_DATA_PORT. MSX also tries RIN=$A0 if $A2 fails.
; A=0 if readable AY, A!=0 if Hi-Z/empty. Clobbers BC/DE.
TSMOD_PROBE_CONFIGURED:
	LD	A, (PSG_REG_PORT)
	LD	B, A
	LD	A, (PSG_DATA_PORT)
	LD	C, A
	CALL	TSMOD_RIN_FROM_RSEL
	CALL	PROBE_AY_PORTS
	OR	A
	RET	Z
	LD	A, (PSG_REG_PORT)
	CP	$A0
	JR	NZ, TSMOD_PROBE_CFG_NONE
	LD	B, $A0
	LD	C, $A1
	LD	D, $A0			; 2-port cards: read via RSEL
	CALL	PROBE_AY_PORTS
	OR	A
	RET	Z
TSMOD_PROBE_CFG_NONE:
	OR	$FF
	RET

; Map detected RSEL to the probe RIN port (same table as PROBE_HARDWARE_CONFIG).
; Returns D = RIN. Clobbers A.
TSMOD_RIN_FROM_RSEL:
	LD	A, (PSG_REG_PORT)
	CP	$A0			; MSX
	JR	NZ, TSMOD_RIN_NOT_MSX
	LD	D, $A2
	RET
TSMOD_RIN_NOT_MSX:
	CP	$51			; Coleco
	JR	NZ, TSMOD_RIN_SAME
	LD	D, $52
	RET
TSMOD_RIN_SAME:
	LD	D, A			; EB/RC: RIN = RSEL
	RET

TS_ASSIGN_DESC1:
	LD	A, (TS_PORT1_RSEL)
	JP	TS_RSEL_TO_DESC1

TS_ASSIGN_DESC2:
	LD	A, (TS_PORT2_RSEL)
	JP	TS_RSEL_TO_DESC2

TS_RSEL_TO_DESC1:
	CALL	TS_RSEL_TO_DESC
	LD	(TS_DESC1), DE
	RET

TS_RSEL_TO_DESC2:
	CALL	TS_RSEL_TO_DESC
	LD	(TS_DESC2), DE
	RET

; Map AY register-select port in A to a description string in DE.
TS_RSEL_TO_DESC:
	CP	$A0
	JR	Z, TS_DESC_MSX
	CP	$50
	JR	Z, TS_DESC_COLECO
	CP	$51
	JR	Z, TS_DESC_COLECO
	CP	$D8
	JR	Z, TS_DESC_RC
	CP	$68
	JR	Z, TS_DESC_EB
	LD	DE, TSSTR_UNKNOWN
	RET
TS_DESC_MSX:
	LD	DE, HW_DESC_MSX
	RET
TS_DESC_COLECO:
	LD	DE, HW_DESC_COLECO
	RET
TS_DESC_RC:
	LD	DE, HW_DESC_EB_RC
	RET
TS_DESC_EB:
	LD	DE, HW_DESC_EB_Z180
	RET

TS_VERIFY_DUAL_PORTS:
	LD	A, (TS_PORT1_RDAT)
	LD	B, A
	LD	A, (TS_PORT2_RDAT)
	CP	B
	JR	NZ, TS_VERIFY_DUAL_OK
	OR	$FF
	RET
TS_VERIFY_DUAL_OK:
	XOR	A
	RET

TS_SETPORTS1:
	LD	A, (TS_PORT1_RSEL)
	LD	(BULBA_PORTS + 0), A
	LD	A, (TS_PORT1_RDAT)
	LD	(BULBA_PORTS + 1), A
	LD	A, (TS_TOPOLOGY)
	CP	TS_TOPO_MODULE
	JR	Z, TS_SETPORTS1_MOD
	XOR	A
	LD	(TSMOD_CURSEL), A	; dual-card: no FF/FE latch
	RET
TS_SETPORTS1_MOD:
	LD	A, (TS_PORT1_RSEL)	; module: keep PSG globals on the pair too
	LD	(PSG_REG_PORT), A
	LD	A, (TS_PORT1_RDAT)
	LD	(PSG_DATA_PORT), A
	LD	A, $FF			; chip 0; ROUT/SLOWIO latches before dump
	LD	(TSMOD_CURSEL), A
	RET

TS_SETPORTS2:
	LD	A, (TS_TOPOLOGY)
	CP	TS_TOPO_MODULE
	JR	Z, TS_SETPORTS2_MOD
	XOR	A
	LD	(TSMOD_CURSEL), A
	LD	A, (TS_PORT2_RSEL)
	LD	(BULBA_PORTS + 0), A
	LD	A, (TS_PORT2_RDAT)
	LD	(BULBA_PORTS + 1), A
	RET
TS_SETPORTS2_MOD:
	; module: same single port pair as chip 0; ROUT latches FE before dump
	LD	A, (TS_PORT1_RSEL)
	LD	(BULBA_PORTS + 0), A
	LD	(PSG_REG_PORT), A
	LD	A, (TS_PORT1_RDAT)
	LD	(BULBA_PORTS + 1), A
	LD	(PSG_DATA_PORT), A
	LD	A, $FE
	LD	(TSMOD_CURSEL), A
	RET

; Capture pristine Bulba patch bytes (+ zeroed VARS) into TS_CTXTMPL_*.
; Call once at startup before any INIT/PLAY. Template must survive HEAP_CLEAR
; (stored pre-VARS) so list-mode dual re-init cannot re-snapshot dirty self-mod.
TS_CAPTURE_PRISTINE:
	LD	HL, VARS
	XOR	A
	LD	(HL), A
	LD	DE, VARS + 1
	LD	BC, PTX_CTXSIZ - 1
	LDIR
	JP	CTX_SAVE_TMPL

TS_INIT:
	LD	A, (TS_DUALHW)
	OR	A
	RET	Z
	; Never CTX_SAVE_TMPL here: after a prior track the self-mod is dirty,
	; and HEAP_CLEAR has zeroed any heap-resident template. Always reload
	; the boot-time pristine snapshot before each chip INIT.
	CALL	TS_SETPORTS1
	CALL	TS_LOAD_TMPL
	LD	A, BULBA_SETUP_INIT
	LD	(BULBA_START + 10), A
	LD	HL, MUSIC_BUF
	CALL	BULBA_START + 3
	CALL	TS_SAVE_CTX1
	LD	A, (BULBA_START + 10)
	LD	(TSSET1), A

	CALL	TS_SETPORTS2
	CALL	TS_LOAD_TMPL
	LD	A, BULBA_SETUP_INIT
	LD	(BULBA_START + 10), A
	LD	HL, MUSIC_BUF
	LD	DE, (TS_OFF2)
	ADD	HL, DE
	CALL	BULBA_START + 3
	CALL	TS_SAVE_CTX2
	LD	A, (BULBA_START + 10)
	LD	(TSSET2), A
	RET

TS_PLAYQUARK:
	LD	A, (TS_DUALHW)
	OR	A
	RET	Z
	CALL	TS_LOAD_CTX1
	CALL	TS_SETPORTS1
	CALL	BULBA_START + 5
	CALL	TS_SAVE_CTX1
	LD	A, (BULBA_START + 10)
	LD	(TSSET1), A
	CALL	TS_LOAD_CTX2
	CALL	TS_SETPORTS2
	CALL	BULBA_START + 5
	CALL	TS_SAVE_CTX2
	LD	A, (BULBA_START + 10)
	LD	(TSSET2), A
	RET

; Hard-mute both TurboSound chips via detected port pairs (not chip-1 globals only).
TS_MUTE_BOTH_HARDWARE:
	LD	A, (TS_TOPOLOGY)
	CP	TS_TOPO_MODULE
	JP	Z, TSMOD_MUTE
	LD	A, (TS_PORT1_RSEL)
	LD	(PSG_REG_PORT), A
	LD	A, (TS_PORT1_RDAT)
	LD	(PSG_DATA_PORT), A
	CALL	PSG_MUTE_ROUT
	LD	A, (TS_PORT2_RSEL)
	LD	(PSG_REG_PORT), A
	LD	A, (TS_PORT2_RDAT)
	LD	(PSG_DATA_PORT), A
	CALL	PSG_MUTE_ROUT
	JP	RESTORE_PLAY_PSG_PORTS

CTX_SAVE_TMPL:
	LD	HL, TS_CTXTMPL_VARS
	LD	(CTX_VPTR), HL
	LD	HL, TS_CTXTMPL_PATCH
	LD	(CTX_PPTR), HL
	JP	CTX_SAVE

TS_LOAD_TMPL:
	LD	HL, TS_CTXTMPL_VARS
	LD	(CTX_VPTR), HL
	LD	HL, TS_CTXTMPL_PATCH
	LD	(CTX_PPTR), HL
	JP	CTX_LOAD

TS_SAVE_CTX1:
	XOR	A
	JR	TS_SAVE_CTXN
TS_SAVE_CTX2:
	LD	A, 1
TS_SAVE_CTXN:
	PUSH	AF
	CALL	TS_CTXN_RESOLVE
	CALL	CTX_SAVE
	POP	AF
	ADD	A, A
	LD	HL, TS_CTX_VTNT_TBL
	LD	E, A
	LD	D, 0
	ADD	HL, DE
	LD	A, (HL)
	INC	HL
	LD	H, (HL)
	LD	L, A
	PUSH	HL			; TS_CTXn_VTNT
	LD	HL, VT_ + 16
	POP	DE
	LD	BC, TS_VTNT_SIZ
	LDIR
	RET

TS_LOAD_CTX1:
	XOR	A
	JR	TS_LOAD_CTXN
TS_LOAD_CTX2:
	LD	A, 1
TS_LOAD_CTXN:
	PUSH	AF
	CALL	TS_CTXN_RESOLVE
	CALL	CTX_LOAD
	POP	AF
	ADD	A, A
	LD	HL, TS_CTX_VTNT_TBL
	LD	E, A
	LD	D, 0
	ADD	HL, DE
	LD	A, (HL)
	INC	HL
	LD	H, (HL)
	LD	L, A
	LD	DE, VT_ + 16
	LD	BC, TS_VTNT_SIZ
	LDIR
	RET

; In: A = context index (0 or 1). Sets CTX_VPTR and CTX_PPTR.
TS_CTXN_RESOLVE:
	ADD	A, A
	LD	E, A
	LD	D, 0
	LD	HL, TS_CTX_VAR_TBL
	ADD	HL, DE
	LD	A, (HL)
	INC	HL
	LD	H, (HL)
	LD	L, A
	LD	(CTX_VPTR), HL
	LD	HL, TS_CTX_PATCH_TBL
	ADD	HL, DE
	LD	A, (HL)
	INC	HL
	LD	H, (HL)
	LD	L, A
	LD	(CTX_PPTR), HL
	RET

TS_CTX_VAR_TBL:
	.DW	TS_CTX1_VARS
	.DW	TS_CTX2_VARS
TS_CTX_PATCH_TBL:
	.DW	TS_CTX1_PATCH
	.DW	TS_CTX2_PATCH
TS_CTX_VTNT_TBL:
	.DW	TS_CTX1_VTNT
	.DW	TS_CTX2_VTNT

PTX_PATCHTBL:
	; Per-chip SETUP (bit7=order finished) — required for TurboSound dual so
	; chip1's end flag does not contaminate chip2's player state. Host end
	; detect uses TSSET1/TSSET2 (both bit7) like old_vibetune PTXLP.
	.DW	SETUP
	.DB	1
	.DW	PTDECOD+1
	.DB	2
	.DW	PsCalc
	.DB	2
	.DW	PDSP_+1
	.DB	2
	.DW	PSP_+1
	.DB	2
	.DW	CSP_+1
	.DB	2
	.DW	L3
	.DB	1
	.DW	M2
	.DB	1
	.DW	OrnCP
	.DB	1
	.DW	OrnLD
	.DB	1
	.DW	SamClc2
	.DB	1
	.DW	SamCP
	.DB	1
	.DW	SamLD
	.DB	1
	.DW	SamCnv
	.DB	2
	.DW	PrNote+1
	.DB	1
	.DW	PrSlide+1
	.DB	2
	.DW	Version
	.DB	1
	.DW	LoStep
	.DB	1
	.DW	OrnPtrs
	.DB	2
	.DW	MDADDR2
	.DB	2
	.DW	SamPtrs
	.DB	2
	.DW	MDADDR1
	.DB	2
	.DW	AdInPtA
	.DB	2
	.DW	CrPsPtr
	.DB	2
	.DW	LPosPtr
	.DB	2
	.DW	PatsPtr
	.DB	2
	.DW	MODADDR
	.DB	2
	.DW	AdInPtB
	.DB	2
	.DW	AdInPtC
	.DB	2
	.DW	Delay
	.DB	1
	.DW	AddToEn
	.DB	1
	.DW	Env_Del
	.DB	1
	.DW	ESldAdd
	.DB	2
	.DW	$FFFF
	.DB	0

CTX_SAVE:
	LD	HL, VARS
	LD	DE, (CTX_VPTR)
	LD	BC, PTX_CTXSIZ
	LDIR
	LD	IX, PTX_PATCHTBL
	LD	DE, (CTX_PPTR)
CTX_SLP:
	LD	L, (IX+0)
	LD	H, (IX+1)
	LD	A, H
	CP	$FF
	JR	NZ, CTX_SHAVE
	LD	A, L
	CP	$FF
	RET	Z
CTX_SHAVE:
	LD	C, (IX+2)
	LD	B, 0
	LDIR
	LD	BC, 3
	ADD	IX, BC
	JR	CTX_SLP

CTX_LOAD:
	LD	HL, (CTX_VPTR)
	LD	DE, VARS
	LD	BC, PTX_CTXSIZ
	LDIR
	LD	IX, PTX_PATCHTBL
	LD	HL, (CTX_PPTR)
CTX_LLP:
	LD	E, (IX+0)
	LD	D, (IX+1)
	LD	A, D
	CP	$FF
	JR	NZ, CTX_LHAVE
	LD	A, E
	CP	$FF
	RET	Z
CTX_LHAVE:
	LD	C, (IX+2)
	LD	B, 0
	LDIR
	LD	BC, 3
	ADD	IX, BC
	JR	CTX_LLP

#IFDEF MYM
#include "mymeng.inc"
#ENDIF

;===============================================================================
; Milestone 6: Main playback loop, keystroke dispatch, loop/nav state
;===============================================================================

; Main playback loop. Entered after LOAD_MUSIC_FILE succeeds.
; Each iteration: tick engine, poll key, dispatch action, frame delay.
; Exits when PLAY_STOPPED and no restart needed, or on quit.
MAIN_LOOP:
	CALL	FORCED_DLY_FRAME_BEGIN

	; Cross-frame CSI pending: do not tick (would re-sound a muted note).
	LD	A, (ESC_CSI_STATE)
	OR	A
	JP	NZ, MAIN_ESC_CONTINUE

	CALL	PLAYBACK_TICK

	; Hold-arrow drain may have consumed a non-nav byte; dispatch it
	; before polling BDOS (already 7-bit and uppercased).
	LD	A, (PENDING_KEY)
	OR	A
	JR	Z, MAIN_POLL_BDOS
	PUSH	AF
	XOR	A
	LD	(PENDING_KEY), A
	POP	AF
	JR	MAIN_KEY_GOT
MAIN_POLL_BDOS:
	; Non-blocking key poll (same as tune.com: BDOS 06h direct, E=FF).
	LD	C, $06
	LD	E, $FF
	CALL	BDOS
	OR	A
	JP	Z, MAIN_LOOP_NOKEY
	AND	$7F
	OR	A
	JP	Z, MAIN_LOOP_NOKEY
	CP	'l'			; preserve case for the l/L loop toggle
	JR	Z, MAIN_KEY_GOT
	CALL	TO_UPPER
MAIN_KEY_GOT:

	; Key dispatch
	; Orphan CSI '[' (Esc lost to hold-arrow overlap) — assemble final.
	CP	'['
	JP	Z, MAIN_ESC_ORPHAN_CSI
	; Delete-arm triple press (DEL or BS) — any other key resets the count.
	CP	$7F
	JP	Z, MAIN_DEL_PRESS
	CP	$08
	JP	Z, MAIN_DEL_PRESS
	PUSH	AF
	XOR	A
	LD	(DELCNT), A
	POP	AF
	CP	KEY_QUIT
	JP	Z, MAIN_QUIT
	CP	KEY_QUIT_ESC
	JP	Z, MAIN_ESC
	CP	KEY_QUIT_CTRL_C
	JP	Z, MAIN_QUIT
	CP	KEY_PAUSE
	JP	Z, MAIN_PAUSE_TOGGLE
	CP	KEY_ENTER
	JP	Z, MAIN_ENTER_PLAY
	CP	KEY_ENTER_LF
	JP	Z, MAIN_ENTER_PLAY
	CP	KEY_NEXT
	JP	Z, MAIN_NEXT
	CP	KEY_PREV
	JP	Z, MAIN_PREV
	CP	KEY_LOOP
	JP	Z, MAIN_LOOP_PL_TOGGLE
	CP	KEY_LOOP_L
	JP	Z, MAIN_LOOP_TRK_TOGGLE
	CP	KEY_REDRAW
	JP	Z, MAIN_REDRAW_REQ
	CP	KEY_OUTPUT
	JP	Z, MAIN_OUTPUT_TOGGLE
	; CSI auto-repeat sticky: bare A/B/C/D mean arrows, not WASD.
	LD	C, A
	LD	A, (CSI_ARROW_STICKY)
	OR	A
	LD	A, C
	JR	Z, MAIN_KEY_WASD
	CP	'A'
	JP	Z, MAIN_CSI_STICKY_UP
	CP	'B'
	JP	Z, MAIN_CSI_STICKY_DOWN
	CP	'C'
	JP	Z, MAIN_CSI_STICKY_RIGHT
	CP	'D'
	JP	Z, MAIN_CSI_STICKY_LEFT
	; Other key ends sticky (WASD W/S, letters, etc.).
	PUSH	AF
	XOR	A
	LD	(CSI_ARROW_STICKY), A
	LD	(CSI_STICKY_TTL), A
	POP	AF
MAIN_KEY_WASD:
	CP	KEY_NAV_UP
	JP	Z, MAIN_NAV_UP
	CP	KEY_NAV_LEFT
	JP	Z, MAIN_NAV_LEFT
	CP	KEY_NAV_DOWN
	JP	Z, MAIN_NAV_DOWN
	CP	KEY_NAV_RIGHT
	JP	Z, MAIN_NAV_RIGHT
	JP	MAIN_LOOP_NODELAY

; No console byte: decay CSI sticky TTL so WASD A/D work after arrow hold.
MAIN_LOOP_NOKEY:
	LD	A, (CSI_ARROW_STICKY)
	OR	A
	JP	Z, MAIN_LOOP_NODELAY
	LD	A, (CSI_STICKY_TTL)
	OR	A
	JR	Z, MAIN_LOOP_CLR_STICKY
	DEC	A
	LD	(CSI_STICKY_TTL), A
	JP	NZ, MAIN_LOOP_NODELAY
MAIN_LOOP_CLR_STICKY:
	XOR	A
	LD	(CSI_ARROW_STICKY), A
	JP	MAIN_LOOP_NODELAY

; Esc may start an arrow-key CSI (ESC [ A/B/C/D). In playlist mode always
; probe the sequence before quitting — plain -list used to treat Esc as
; immediate quit, so arrow keys never navigated (help text promised they do).
; Mute immediately when playing so the current note does not sustain through
; CSI wait / reload; skip PLAYBACK_TICK while ESC_CSI_STATE is pending.
MAIN_ESC:
	CALL	TRACK_COUNT_TEST
	JP	Z, MAIN_ESC_QUIT		; direct-file: bare Esc quits
	CALL	FORCED_DLY_FRAME_END	; EI before BDOS CSI probes
	LD	A, (PLAY_STATE)
	CP	PLAY_PLAYING
	JR	NZ, MAIN_ESC_ARM
	CALL	START_EXIT_SILENCE
MAIN_ESC_ARM:
	LD	A, ESC_ST_ESC
	LD	(ESC_CSI_STATE), A
	CALL	UI_ESC_TRY		; same-frame spin for [ / letter
	JR	MAIN_ESC_DISPATCH

; Bare '[' in the key poll: Esc was dropped (hold-arrow desync). Treat as
; CSI introducer and spin for the final so 'A' is Up, not WASD Left.
MAIN_ESC_ORPHAN_CSI:
	CALL	TRACK_COUNT_TEST
	JP	Z, MAIN_LOOP_NODELAY
	CALL	FORCED_DLY_FRAME_END
	LD	A, $FF
	LD	(UI_IDXTMP), A
	LD	A, ESC_ST_CSI
	LD	(ESC_CSI_STATE), A
	CALL	UI_ESC_GETCH
	OR	A
	JR	NZ, MAIN_ESC_ORPHAN_FIN
	LD	A, $FF
	JR	MAIN_ESC_DISPATCH
MAIN_ESC_ORPHAN_FIN:
	CALL	UI_ESC_FIN_CSI
	JR	MAIN_ESC_DISPATCH

; Refresh CSI sticky + TTL (hold-repeat may send only the final letter).
MAIN_CSI_STICKY_TOUCH:
	LD	A, $FF
	LD	(CSI_ARROW_STICKY), A
	LD	A, CSI_STICKY_TTL_LEN
	LD	(CSI_STICKY_TTL), A
	RET
MAIN_CSI_STICKY_UP:
	CALL	MAIN_CSI_STICKY_TOUCH
	JP	MAIN_NAV_UP
MAIN_CSI_STICKY_DOWN:
	CALL	MAIN_CSI_STICKY_TOUCH
	JP	MAIN_NAV_DOWN
MAIN_CSI_STICKY_RIGHT:
	CALL	MAIN_CSI_STICKY_TOUCH
	JP	MAIN_NAV_RIGHT
MAIN_CSI_STICKY_LEFT:
	CALL	MAIN_CSI_STICKY_TOUCH
	JP	MAIN_NAV_LEFT

; Pending CSI from a prior frame (Esc arrived; follower still in flight).
MAIN_ESC_CONTINUE:
	CALL	FORCED_DLY_FRAME_END
	CALL	UI_ESC_CONTINUE		; non-blocking; may complete or quit
MAIN_ESC_DISPATCH:
	CP	$FF
	JP	Z, MAIN_LOOP_NODELAY	; still waiting for CSI tail
	OR	A
	JR	Z, MAIN_ESC_QUIT		; bare Esc
	CP	2
	JP	Z, MAIN_DEL_PRESS	; ESC [ 3 ~ = delete key
	CP	3
	JP	Z, MAIN_ENTER_PLAY	; ESC O M = keypad Enter
	LD	A, (UI_IDXTMP)
	CP	$FF
	JP	NZ, MAIN_NAV_GO		; arrow key -> move
	JP	MAIN_LOOP_NODELAY	; other sequence — swallowed
MAIN_ESC_QUIT:
	XOR	A
	LD	(ESC_CSI_STATE), A
	JP	MAIN_QUIT

; Triple-DEL arms deletion of the selected track (playlist mode only).
MAIN_DEL_PRESS:
	CALL	TRACK_COUNT_TEST
	JP	Z, MAIN_LOOP_NODELAY	; single-file mode: ignore
	LD	A, (DELCNT)
	INC	A
	LD	(DELCNT), A
	CP	3
	JP	NZ, MAIN_LOOP_NODELAY
	XOR	A
	LD	(DELCNT), A
	JP	MAIN_DELETE_ATTEMPT

; Confirm + delete the selected track file (ported from VibeTune-old
; PLAYLIST_CONFIRM_DELETE / PLAYLIST_DELETE_SELECTED).
MAIN_DELETE_ATTEMPT:
	XOR	A
	LD	(NAV_DEBOUNCE), A	; cancel any pending paused-browse reload
	; Force pause + silence while the prompt is up.
	LD	A, (PLAY_STATE)
	LD	(DEL_STATE), A
	CP	PLAY_PAUSED
	JR	Z, MAIN_DEL_PROMPT
	LD	A, PLAY_PAUSED
	LD	(PLAY_STATE), A
	CALL	START_EXIT_SILENCE
MAIN_DEL_PROMPT:
	CALL	UI_ACTIVE_TEST
	JR	Z, MAIN_DEL_PROMPT_PLAIN
	CALL	UI_FOOTER_STATE_ROW
	JR	C, MAIN_DEL_PROMPT_PLAIN
	CALL	UI_CLR_ROW_HOME
	CALL	TCFG_COL_PRM
	JR	MAIN_DEL_PROMPT2
MAIN_DEL_PROMPT_PLAIN:
	CALL	CRLF
MAIN_DEL_PROMPT2:
	CALL	COPY_SELECTED_TRACK_TO_ARG
	LD	DE, MSG_DEL_Q1
	CALL	PRTSTR
	LD	DE, ARG_BUFFER
	CALL	PRTSTR
	LD	DE, MSG_DEL_Q2
	CALL	PRTSTR
MAIN_DEL_KEY:
	LD	C, $06
	LD	E, $FF
	CALL	BDOS
	OR	A
	JR	Z, MAIN_DEL_KEY
	AND	$7F
	CP	'y'
	JR	Z, MAIN_DEL_YES
	CP	'Y'
	JR	Z, MAIN_DEL_YES
	CP	'n'
	JR	Z, MAIN_DEL_NO
	CP	'N'
	JR	Z, MAIN_DEL_NO
	JR	MAIN_DEL_KEY
MAIN_DEL_NO:
	LD	A, (DEL_STATE)
	CP	PLAY_PLAYING
	JR	NZ, MAIN_DEL_NO2
	LD	(PLAY_STATE), A		; resume if it was playing
MAIN_DEL_NO2:
	CALL	MAIN_DEL_REDRAW_STATUS
	JP	MAIN_LOOP
MAIN_DEL_YES:
	CALL	UI_ACTIVE_TEST
	JR	Z, MAIN_DEL_YES_PLAIN
	CALL	TCFG_COL_RST
	CALL	UI_FOOTER_STATE_ROW
	JR	C, MAIN_DEL_YES_PLAIN
	CALL	UI_CLR_ROW_HOME
	JR	MAIN_DEL_YES2
MAIN_DEL_YES_PLAIN:
	CALL	CRLF
MAIN_DEL_YES2:
	LD	DE, MSG_DELING
	CALL	PRTSTR
	LD	DE, ARG_BUFFER
	CALL	PRTSTR
	; BDOS fn 19 (delete file) via FCB_WORK built from ARG_BUFFER
	CALL	BUILD_FCB_FROM_ARG
	OR	A
	JR	NZ, MAIN_DEL_NO		; cannot build FCB — abort quietly
	LD	DE, FCB_WORK
	LD	C, $13
	CALL	BDOS
	; Rebuild the list from disk (deleted entry disappears)
	LD	A, (DEL_STATE)		; pre-prompt play state...
	LD	(NAV_SAVED_STATE), A	; ...preserved across the slot reload
	LD	A, (TRACK_SELECTED)
	LD	(DEL_STATE), A		; reuse as scratch: desired index
	CALL	SCAN_TRACKS			; resets TRACK_COUNT/SELECTED
	CALL	TRACK_COUNT_TEST
	JP	Z, MAIN_LOOP_END		; nothing left — exit
	; Restore the deleted slot, clamped to the new list end
	LD	B, A				; B = count
	LD	A, (DEL_STATE)
	CP	B
	JR	C, MAIN_DEL_CLAMP_OK
	LD	A, B
	DEC	A
MAIN_DEL_CLAMP_OK:
	LD	(TRACK_SELECTED), A
	LD	(TRACK_OLD), A
	CALL	UI_SHOW_PLAYLIST		; full list redraw (UI only)
	CALL	UI_SHOW_LOOP_STATUS	; the redraw erased the loop row too
	JP	MAIN_RELOAD_TRACK

; Redraw the status row after a cancelled delete prompt.
MAIN_DEL_REDRAW_STATUS:
	CALL	UI_ACTIVE_TEST
	JR	Z, MAIN_DEL_RS_PLAIN
	LD	A, (PLAY_STATE)
	CP	PLAY_PAUSED
	JP	Z, UI_STATUS_PAUSED
	JP	UI_STATUS_PLAYING
MAIN_DEL_RS_PLAIN:
	CALL	GET_STATE_MSG
	JP	PRSTRL

; Matrix navigation: marker == current track, a move switches tracks.
MAIN_NAV_UP:
	CALL	UI_NAV_UP
	JP	MAIN_NAV_GO
MAIN_NAV_LEFT:
	CALL	UI_NAV_LEFT
	JP	MAIN_NAV_GO
MAIN_NAV_DOWN:
	CALL	UI_NAV_DOWN
	JP	MAIN_NAV_GO
MAIN_NAV_RIGHT:
	CALL	UI_NAV_RIGHT
MAIN_NAV_GO:
	LD	(UI_IDXTMP), A		; UI_NAV_* clobber C; park the index
	CALL	NAV_PREP
	JP	Z, MAIN_LOOP_NODELAY
	LD	A, (UI_IDXTMP)
	LD	(TRACK_SELECTED), A
	JP	MAIN_NAV_RELOAD_OR_DEFER

; R: mute, full UI redraw from already-loaded track state, resume.
; No disk I/O — must not call MAIN_RELOAD_TRACK (directory seek + file read
; scale with slot/size; late list entries felt like multi-second "redraw").
MAIN_REDRAW_REQ:
	LD	A, (PLAY_STATE)
	LD	(NAV_SAVED_STATE), A	; preserve play/pause across paint
	CP	PLAY_PLAYING
	JR	NZ, MAIN_REDRAW_STOP
	CALL	START_EXIT_SILENCE
MAIN_REDRAW_STOP:
	XOR	A
	LD	(PLAY_STATE), A		; no ticks during paint
	CALL	UI_ACTIVE_TEST
	JR	Z, MAIN_REDRAW_RESUME
	LD	A, (NAV_SAVED_STATE)
	CP	PLAY_PAUSED
	JR	NZ, MAIN_REDRAW_PAINT
	LD	(PLAY_STATE), A		; paused footer only; still not PLAYING
MAIN_REDRAW_PAINT:
	CALL	UI_FULL_REDRAW
	CALL	START_EXIT_SILENCE	; keep PSG dead through long ANSI
MAIN_REDRAW_RESUME:
	LD	A, (NAV_SAVED_STATE)
	CP	PLAY_PAUSED
	JR	Z, MAIN_REDRAW_PAUSED
	LD	A, PLAY_PLAYING
	LD	(PLAY_STATE), A
	LD	(NAV_SAVED_STATE), A
	JP	MAIN_LOOP
MAIN_REDRAW_PAUSED:
	LD	A, PLAY_PAUSED
	LD	(PLAY_STATE), A
	JP	MAIN_LOOP

; O: switch live output between the AY/YM path and the SAA1099 mid-song.
; Mutes the chip being left, flips SAAMD (the per-frame dispatch flag in
; PSG_ROUT_BLOCK), mutes the target chip (no stuck notes), swaps the
; Hardware: description, and queues a deferred status note (printed after
; WAITQ, so no console I/O before the frame delay). Song position is
; untouched: the same AY register image just routes to the other chip.
; Both sides must be "known": the SAA is write-only (no presence test), so
; it counts only when explicitly configured (-saa / VTUNE.CFG card 5);
; the AY side needs an AY source found at startup (OUT_AY_AV = 0).
; Otherwise O prints "no alternate output available" and changes nothing.
; TurboSound: dual AY cards -> one SAA playing 3+3 (topology forced to the
; module plumbing while SAAMD=1, restored on the way back).
MAIN_OUTPUT_TOGGLE:
	LD	A, (SAAMD)
	OR	A
	JR	Z, MAIN_OUT_TO_SAA
	; SAA -> AY: only when an AY path was configured/detected at startup
	LD	A, (OUT_AY_AV)
	OR	A
	JR	NZ, MAIN_OUT_NONE
	CALL	START_EXIT_SILENCE	; SAAMD=1: SAA full reset
	XOR	A
	LD	(SAAMD), A
	LD	A, (OUT_SAVED_TOPO)
	CP	$FF
	JR	Z, MAIN_OUT_TO_AY1
	LD	(TS_TOPOLOGY), A	; restore pre-toggle AY topology
	LD	A, $FF
	LD	(OUT_SAVED_TOPO), A
MAIN_OUT_TO_AY1:
	CALL	OUT_SWAP_DESC
	CALL	START_EXIT_SILENCE	; silence target AY side too
	LD	A, STATUS_OUT_AY
	JR	MAIN_OUT_DONE
MAIN_OUT_TO_SAA:
	; AY -> SAA1099: only when the SAA was explicitly configured
	; (-saa / VTUNE.CFG card 5) — it is write-only, no presence test.
	LD	A, (OUT_SAA_AV)
	OR	A
	JR	NZ, MAIN_OUT_NONE
	CALL	START_EXIT_SILENCE	; SAAMD=0: AY/TS-aware mute
	LD	A, 1
	LD	(SAAMD), A
	LD	A, (TS_DUALHW)		; dual AY topology -> single SAA 3+3
	OR	A
	JR	Z, MAIN_OUT_TO_SAA1
	LD	A, (TS_TOPOLOGY)
	CP	TS_TOPO_MODULE
	JR	Z, MAIN_OUT_TO_SAA1	; already module: nothing to save
	LD	(OUT_SAVED_TOPO), A
	LD	A, TS_TOPO_MODULE
	LD	(TS_TOPOLOGY), A
MAIN_OUT_TO_SAA1:
	CALL	OUT_SWAP_DESC
	CALL	START_EXIT_SILENCE	; SAA_INIT: clean slate on the target
	LD	A, STATUS_OUT_SAA
MAIN_OUT_DONE:
	LD	(STATUS_MSG_PENDING), A
	JP	MAIN_LOOP_NODELAY
MAIN_OUT_NONE:
	LD	A, STATUS_OUT_NONE
	JR	MAIN_OUT_DONE

; Swap the active and alternate hardware description pointers (O toggle).
OUT_SWAP_DESC:
	LD	HL, (HW_CONFIG_DESC)
	LD	DE, (ALT_HW_DESC)
	LD	(HW_CONFIG_DESC), DE
	LD	(ALT_HW_DESC), HL
	RET

MAIN_QUIT:
	CALL	FORCED_DLY_FRAME_END
	XOR	A
	LD	(ESC_CSI_STATE), A
	CALL	START_EXIT_SILENCE
	CALL	FLUSH_KEYS
	CALL	UI_EXIT_TO_PROMPT
	JP	START_EXIT

MAIN_PAUSE_TOGGLE:
	LD	A, (PLAY_STATE)
	CP	PLAY_PLAYING
	JR	NZ, MAIN_RESUME
	LD	A, PLAY_PAUSED
	LD	(PLAY_STATE), A
	CALL	START_EXIT_SILENCE
	CALL	UI_ACTIVE_TEST
	JR	Z, MAIN_PAUSE_PLAIN
	CALL	UI_DRAW_STATE_PAUSED
	CALL	UI_CURSOR_ON_SELECTED
	JP	MAIN_LOOP_NODELAY
MAIN_PAUSE_PLAIN:
	LD	A, STATUS_PAUSED
	LD	(STATUS_MSG_PENDING), A
	JP	MAIN_LOOP_NODELAY
MAIN_RESUME:
	CP	PLAY_PAUSED
	JP	NZ, MAIN_LOOP_NODELAY
	LD	A, (NAV_DEBOUNCE)
	OR	A
	JR	Z, MAIN_RESUME_PLAY
	; Paused browsing with a pending reload: load the selected track and play.
	XOR	A
	LD	(NAV_DEBOUNCE), A
	LD	A, PLAY_PLAYING
	LD	(NAV_SAVED_STATE), A
	JP	MAIN_RELOAD_TRACK
MAIN_RESUME_PLAY:
	LD	A, PLAY_PLAYING
	LD	(PLAY_STATE), A
	CALL	UI_ACTIVE_TEST
	JR	Z, MAIN_RESUME_PLAIN
	CALL	UI_DRAW_STATE_PLAYING
	CALL	UI_CURSOR_ON_SELECTED
	JP	MAIN_LOOP_NODELAY
MAIN_RESUME_PLAIN:
	LD	A, STATUS_PLAYING
	LD	(STATUS_MSG_PENDING), A
	JP	MAIN_LOOP_NODELAY

; Enter: resume when paused on the already-loaded track; otherwise load
; TRACK_SELECTED and play (e.g. paused browse with a pending selection).
MAIN_ENTER_PLAY:
	CALL	TRACK_COUNT_TEST
	JP	Z, MAIN_LOOP_NODELAY	; direct-file mode: ignore
	LD	A, (PLAY_STATE)
	CP	PLAY_PAUSED
	JR	NZ, MAIN_ENTER_PLAY_RELOAD
	LD	A, (NAV_DEBOUNCE)
	OR	A
	JP	NZ, MAIN_ENTER_PLAY_RELOAD
	JP	MAIN_RESUME_PLAY
MAIN_ENTER_PLAY_RELOAD:
	XOR	A
	LD	(NAV_DEBOUNCE), A
	LD	A, PLAY_PLAYING
	LD	(NAV_SAVED_STATE), A
	LD	(PLAY_STATE), A		; clear pause immediately
	JP	MAIN_RELOAD_TRACK

MAIN_NEXT:
	CALL	NAV_PREP
	JP	Z, MAIN_LOOP_NODELAY
	LD	A, (TRACK_SELECTED)	; NAV_PREP returns the count in A
	INC	A
	LD	HL, TRACK_COUNT
	CP	(HL)
	JR	C, MAIN_NEXT_OK
	XOR	A				; wrap to 0
MAIN_NEXT_OK:
	LD	(TRACK_SELECTED), A
	JP	MAIN_NAV_RELOAD_OR_DEFER

MAIN_PREV:
	CALL	NAV_PREP
	JP	Z, MAIN_LOOP_NODELAY
	LD	A, (TRACK_SELECTED)	; NAV_PREP returns the count in A
	OR	A
	JR	NZ, MAIN_PREV_DEC
	LD	A, (TRACK_COUNT)
	DEC	A				; wrap to last
	JR	MAIN_PREV_OK
MAIN_PREV_DEC:
	DEC	A
MAIN_PREV_OK:
	LD	(TRACK_SELECTED), A
	JP	MAIN_NAV_RELOAD_OR_DEFER

; Snapshot PLAY_STATE → NAV_SAVED_STATE only when not already settling.
; Repeat N/P (or second arrow) while PLAY_PAUSED mid-browse must not
; overwrite a prior PLAY_PLAYING intent.
NAV_SAVE_IF_IDLE:
	LD	A, (NAV_DEBOUNCE)
	OR	A
	RET	NZ
	LD	A, (PLAY_STATE)
	LD	(NAV_SAVED_STATE), A
	RET

; Nav-key preamble: Z when no tracks (caller jumps to MAIN_LOOP_NODELAY);
; otherwise saves play state if idle and snapshots TRACK_SELECTED to TRACK_OLD.
; Returns A = TRACK_COUNT with NZ intact: NAV_SAVE_IF_IDLE's OR A would leave
; flags describing NAV_DEBOUNCE, not the track count (v0.1.37 nav regression).
NAV_PREP:
	CALL	TRACK_COUNT_TEST
	RET	Z
	PUSH	AF			; keep count/NZ across the save+snapshot
	CALL	NAV_SAVE_IF_IDLE
	LD	A, (TRACK_SELECTED)
	LD	(TRACK_OLD), A
	POP	AF
	RET

; Track selected by a manual nav key (arrows / WASD / N/P).
; Hold only moves the marker; reload after key-release settle (NAV_DEBOUNCE).
; Playing: mute and enter PLAY_PAUSED so browse matches pause mode exactly
; (PLAY_STOPPED=0 would falsely trigger end-of-track advance each frame).
MAIN_NAV_RELOAD_OR_DEFER:
	LD	A, (PLAY_STATE)
	CP	PLAY_PLAYING
	JR	NZ, MAIN_NAV_DEFER
	CALL	START_EXIT_SILENCE
	LD	A, PLAY_PAUSED
	LD	(PLAY_STATE), A		; same path as pause; NAV_SAVED keeps play
MAIN_NAV_DEFER:
	LD	A, NAV_DEBOUNCE_LEN
	LD	(NAV_DEBOUNCE), A
	; Auto-repeat fills the UART faster than one ANSI marker paint per
	; frame. Drain queued nav now (update TRACK_SELECTED only), then
	; paint once — otherwise hold >~3s backs up and "chokes" for seconds.
	CALL	NAV_DRAIN_PENDING
	CALL	UI_UPDATE_MARKER_DELTA
	JP	MAIN_LOOP_NODELAY

; Swallow extra arrow/WASD/N/P (and CSI) already waiting in BDOS.
; First key of the burst already wrote TRACK_OLD + first TRACK_SELECTED;
; further moves just advance TRACK_SELECTED. Non-nav byte → PENDING_KEY.
; Incomplete CSI leaves ESC_CSI_STATE for the next frame.
NAV_DRAIN_PENDING:
	LD	B, 128			; cap (HBIOS FIFO is smaller)
NAV_DRAIN_LOOP:
	PUSH	BC
	LD	C, $06
	LD	E, $FF
	CALL	BDOS
	POP	BC
	OR	A
	RET	Z
	AND	$7F
	JR	Z, NAV_DRAIN_MORE
	CALL	TO_UPPER
	CP	KEY_QUIT_ESC
	JP	Z, NAV_DRAIN_ESC
	CP	'['
	JP	Z, NAV_DRAIN_BRACK
	LD	C, A
	LD	A, (CSI_ARROW_STICKY)
	OR	A
	LD	A, C
	JR	Z, NAV_DRAIN_WASD
	CP	'A'
	JR	Z, NAV_DRAIN_ST_UP
	CP	'B'
	JR	Z, NAV_DRAIN_ST_DN
	CP	'C'
	JR	Z, NAV_DRAIN_ST_RT
	CP	'D'
	JR	Z, NAV_DRAIN_ST_LF
	PUSH	AF
	XOR	A
	LD	(CSI_ARROW_STICKY), A
	LD	(CSI_STICKY_TTL), A
	POP	AF
NAV_DRAIN_WASD:
	CP	KEY_NAV_UP
	JR	Z, NAV_DRAIN_UP
	CP	KEY_NAV_LEFT
	JR	Z, NAV_DRAIN_LEFT
	CP	KEY_NAV_DOWN
	JR	Z, NAV_DRAIN_DOWN
	CP	KEY_NAV_RIGHT
	JR	Z, NAV_DRAIN_RIGHT
	CP	KEY_NEXT
	JR	Z, NAV_DRAIN_NXT
	CP	KEY_PREV
	JR	Z, NAV_DRAIN_PRV
	LD	(PENDING_KEY), A
	RET
NAV_DRAIN_ST_UP:
	CALL	MAIN_CSI_STICKY_TOUCH
NAV_DRAIN_UP:
	PUSH	BC
	CALL	UI_NAV_UP
NAV_DRAIN_STORE:
	LD	(TRACK_SELECTED), A
	POP	BC
NAV_DRAIN_MORE:
	DEC	B
	JP	NZ, NAV_DRAIN_LOOP
	RET
NAV_DRAIN_ST_DN:
	CALL	MAIN_CSI_STICKY_TOUCH
NAV_DRAIN_DOWN:
	PUSH	BC
	CALL	UI_NAV_DOWN
	JR	NAV_DRAIN_STORE
NAV_DRAIN_ST_RT:
	CALL	MAIN_CSI_STICKY_TOUCH
NAV_DRAIN_RIGHT:
	PUSH	BC
	CALL	UI_NAV_RIGHT
	JR	NAV_DRAIN_STORE
NAV_DRAIN_ST_LF:
	CALL	MAIN_CSI_STICKY_TOUCH
NAV_DRAIN_LEFT:
	PUSH	BC
	CALL	UI_NAV_LEFT
	JR	NAV_DRAIN_STORE
NAV_DRAIN_NXT:
	PUSH	BC
	LD	A, (TRACK_SELECTED)
	INC	A
	LD	HL, TRACK_COUNT
	CP	(HL)
	JR	C, NAV_DRAIN_STORE
	XOR	A
	JR	NAV_DRAIN_STORE
NAV_DRAIN_PRV:
	PUSH	BC
	LD	A, (TRACK_SELECTED)
	OR	A
	JR	NZ, NAV_DRAIN_PRV1
	LD	A, (TRACK_COUNT)
NAV_DRAIN_PRV1:
	DEC	A
	JR	NAV_DRAIN_STORE
NAV_DRAIN_ESC:
	PUSH	BC
	CALL	UI_ESC_TRY
	POP	BC
NAV_DRAIN_CSI_RES:
	CP	$FF
	RET	Z			; tail next frame; marker already coalesced
	OR	A
	JR	Z, NAV_DRAIN_QUIT
	CP	1
	JR	NZ, NAV_DRAIN_SEQ
	LD	A, (UI_IDXTMP)
	CP	$FF
	JR	Z, NAV_DRAIN_MORE	; swallowed non-arrow seq
	LD	(TRACK_SELECTED), A
	JR	NAV_DRAIN_MORE
NAV_DRAIN_BRACK:
	PUSH	BC
	LD	A, $FF
	LD	(UI_IDXTMP), A
	CALL	UI_ESC_TRY_CSI
	POP	BC
	JR	NAV_DRAIN_CSI_RES
NAV_DRAIN_QUIT:
	LD	A, KEY_QUIT_ESC
	LD	(PENDING_KEY), A
	RET
NAV_DRAIN_SEQ:
	CP	2
	JR	NZ, NAV_DRAIN_ENT
	LD	A, $7F
	LD	(PENDING_KEY), A
	RET
NAV_DRAIN_ENT:
	LD	A, KEY_ENTER
	LD	(PENDING_KEY), A
	RET

; 'l' toggles LOOP_TRACK, 'L' toggles LOOP_PLAYLIST (mutually exclusive).
; Plain mode keeps the deferred scrolling message; UI mode redraws the
; loop status line instead.
MAIN_LOOP_TRK_TOGGLE:
	LD	B, LOOP_TRACK
	JR	MAIN_LOOP_SET
MAIN_LOOP_PL_TOGGLE:
	LD	B, LOOP_PLAYLIST
MAIN_LOOP_SET:
	LD	A, (LOOP_MODE)
	CP	B
	JR	NZ, MAIN_LOOP_SET_NEW
	LD	B, LOOP_NONE		; same mode pressed again -> off
MAIN_LOOP_SET_NEW:
	LD	A, B
	LD	(LOOP_MODE), A
	CALL	UI_ACTIVE_TEST
	JR	NZ, MAIN_LOOP_SET_UI
	LD	A, (LOOP_MODE)
	INC	A
	LD	(STATUS_MSG_PENDING), A
	JR	MAIN_LOOP_NODELAY
MAIN_LOOP_SET_UI:
	LD	A, STATUS_LOOP_UI
	LD	(STATUS_MSG_PENDING), A
	JR	MAIN_LOOP_NODELAY

MAIN_LOOP_NODELAY:
	CALL	WAITQ
	CALL	PRINT_DEFERRED_STATUS
	CALL	FORCED_DLY_FRAME_END

	; Browse debounce: reload once the selection has settled.
	LD	A, (NAV_DEBOUNCE)
	OR	A
	JR	Z, MAIN_NO_DEBOUNCE
	DEC	A
	LD	(NAV_DEBOUNCE), A
	JP	Z, MAIN_RELOAD_TRACK
	JP	MAIN_LOOP		; still settling — never treat as track-end
MAIN_NO_DEBOUNCE:

	; Check if stopped: handle loop/next logic
	LD	A, (PLAY_STATE)
	CP	PLAY_STOPPED
	JP	NZ, MAIN_LOOP		; still playing/paused — iterate
	LD	A, (LOOP_MODE)
	CP	LOOP_TRACK
	JP	Z, MAIN_RELOAD_CHECK
	CALL	TRACK_COUNT_TEST
	JR	Z, MAIN_LOOP_END		; direct-file playback, no loop — exit
	; Playlist: track ended — always advance to the next track.
	LD	A, (TRACK_SELECTED)
	LD	(TRACK_OLD), A
	INC	A
	LD	HL, TRACK_COUNT
	CP	(HL)
	JR	C, MAIN_PLAYLIST_OK	; more tracks — advance
	; Last track ended: wrap to the first only when playlist-loop is on.
	LD	A, (LOOP_MODE)
	CP	LOOP_PLAYLIST
	JR	NZ, MAIN_LOOP_END
	XOR	A				; wrap to 0
MAIN_PLAYLIST_OK:
	LD	(TRACK_SELECTED), A
	JP	MAIN_RELOAD_TRACK

MAIN_LOOP_END:
	CALL	FORCED_DLY_FRAME_END
	CALL	FLUSH_KEYS
	CALL	UI_EXIT_TO_PROMPT
	JP	START_EXIT

; Drain any pending console input (e.g. Esc) before returning to CP/M.
FLUSH_KEYS:
	XOR	A
	LD	(PENDING_KEY), A
	LD	C, $06
	LD	E, $FF
FLUSH_KEYS_LOOP:
	CALL	BDOS
	OR	A
	JR	NZ, FLUSH_KEYS_LOOP
	RET

; Print pause/loop status queued by key handler; runs after WAITQ only.
PRINT_DEFERRED_STATUS:
	LD	A, (STATUS_MSG_PENDING)
	OR	A
	RET	Z
	PUSH	AF
	XOR	A
	LD	(STATUS_MSG_PENDING), A
	POP	AF
	CP	STATUS_OUT_AY
	JR	Z, PDS_OUT_AY
	CP	STATUS_OUT_SAA
	JR	Z, PDS_OUT_SAA
	CP	STATUS_OUT_NONE
	JR	Z, PDS_OUT_NONE
	CP	STATUS_REDRAW
	JP	Z, PDS_REDRAW
	CP	STATUS_LOOP_UI
	JR	Z, PDS_LOOP_UI
	CP	STATUS_PLAYING
	JR	Z, PDS_PLAYING
	CP	STATUS_PAUSED
	JR	Z, PDS_PAUSED
	CP	STATUS_LOOP_PLAYLIST
	JR	Z, PDS_LOOP_PLAYLIST
	CP	STATUS_LOOP_TRACK
	JR	Z, PDS_LOOP_TRACK
	LD	DE, MSG_LOOP_OFF
	JR	PDS_EMIT
PDS_LOOP_TRACK:
	LD	DE, MSG_LOOP_TRACK
	JR	PDS_EMIT
PDS_LOOP_PLAYLIST:
	LD	DE, MSG_LOOP_PLAYLIST
	JR	PDS_EMIT
PDS_PAUSED:
	CALL	UI_ACTIVE_TEST
	JR	Z, PDS_PAUSED_PLAIN
	CALL	UI_STATUS_PAUSED
	RET
PDS_PAUSED_PLAIN:
	LD	DE, MSG_STATE_PAUSED
	JR	PDS_EMIT
PDS_OUT_AY:
	CALL	UI_ACTIVE_TEST
	JR	Z, PDS_OUT_AY_PLAIN
	CALL	UI_OUT_HW_ROW
	RET
PDS_OUT_AY_PLAIN:
	LD	DE, MSG_OUT_AY
	JR	PDS_EMIT
PDS_OUT_SAA:
	CALL	UI_ACTIVE_TEST
	JR	Z, PDS_OUT_SAA_PLAIN
	CALL	UI_OUT_HW_ROW
	RET
PDS_OUT_SAA_PLAIN:
	LD	DE, MSG_OUT_SAA
	JR	PDS_EMIT
PDS_OUT_NONE:
	CALL	UI_ACTIVE_TEST
	JR	Z, PDS_OUT_NONE_PLAIN
	; UI: show the note on the State footer row (next state change rewrites it)
	CALL	UI_FOOTER_STATE_ROW
	RET	C
	CALL	UI_CLR_ROW_HOME
	LD	DE, MSG_OUT_NONE
	CALL	PRTSTR
	JP	UI_CURSOR_ON_SELECTED
PDS_OUT_NONE_PLAIN:
	LD	DE, MSG_OUT_NONE
	JR	PDS_EMIT
PDS_PLAYING:
	CALL	UI_ACTIVE_TEST
	JR	Z, PDS_PLAYING_PLAIN
	CALL	UI_STATUS_PLAYING
	RET
PDS_PLAYING_PLAIN:
	LD	DE, MSG_STATE_PLAYING
PDS_EMIT:
	CALL	PRTSTR
	JP	CRLF
PDS_LOOP_UI:
	CALL	UI_SHOW_LOOP_STATUS
	RET
PDS_REDRAW:
	CALL	UI_FULL_REDRAW
	RET

; LOOP_TRACK: reload from disk (playlist) or re-init in memory (direct file).
MAIN_RELOAD_CHECK:
	CALL	TRACK_COUNT_TEST
	JP	Z, MAIN_RELOAD_DIRECT
	JP	MAIN_RELOAD_TRACK

; Re-init current module in MUSIC_BUF (no disk I/O).
MAIN_RELOAD_DIRECT:
	CALL	ENGINE_INIT
	OR	A
	JP	NZ, MAIN_LOOP_END
	LD	A, PLAY_PLAYING
	LD	(PLAY_STATE), A
	JP	MAIN_LOOP

; Reload the track selected by TRACK_SELECTED from TRACK_LIST.
; Rebuilds FCB_WORK from the track name, reinits engine, re-enters main loop.
; ANSI nav paint policy: marker (d1) immediately before disk I/O; track meta (c)
; after load; full playlist (d2) never on this path (only first list / R-key
; UI_FULL_REDRAW / delete).
MAIN_RELOAD_TRACK:
	CALL	FORCED_DLY_FRAME_END
	XOR	A
	LD	(NAV_DEBOUNCE), A	; no pending debounce survives a reload
	LD	(PLAY_STATE), A		; stop ticks for the duration of reload I/O
	LD	(ESC_CSI_STATE), A	; drop any in-flight CSI across reload
	; Instant mute on track switch: the last register state would otherwise
	; sustain on the PSG for the duration of the reload disk I/O (~300ms).
	; TS-aware; no-op if the PSG is already silent (end-of-track advance).
	CALL	START_EXIT_SILENCE
	; d1: move '>' before slow load so selection feels instant.
	CALL	UI_ACTIVE_TEST
	CALL	NZ, UI_UPDATE_MARKER_DELTA
	CALL	COPY_SELECTED_TRACK_TO_ARG
	CALL	CLASSIFY_ARG_EXTENSION
	OR	A
	JP	NZ, MAIN_LOOP_END
	CALL	VALIDATE_FILE_ACCESS
	OR	A
	JP	NZ, MAIN_LOOP_END
	CALL	VALIDATE_FORMAT_STRUCTURE
	OR	A
	JP	NZ, MAIN_LOOP_END
	CALL	HEAP_CLEAR
	CALL	LOAD_MUSIC_FILE
	OR	A
	JP	NZ, MAIN_LOOP_END
	CALL	ENGINE_INIT
	OR	A
	JP	NZ, MAIN_LOOP_END
	CALL	INIT_QDLY_BASE
	CALL	APPLY_ENGINE_QDLY_ADJ
	CALL	UPDATE_AUDIO_MODE_FROM_MUSIC
	CALL	META_SNAPSHOT
	; INIT/ROUT may leave audible residue; kill it before any slow UI work.
	CALL	START_EXIT_SILENCE
	CALL	UI_ACTIVE_TEST
	JR	Z, MAIN_RELOAD_SHOW_PLAIN
	; c: input/meta/hardware values only — not the playlist tiles.
	CALL	UI_TRACK_STATUS_UPDATE
	LD	A, (NAV_SAVED_STATE)
	CP	PLAY_PAUSED
	JR	NZ, MAIN_RELOAD_SET_PLAYING
	LD	A, PLAY_PAUSED
	LD	(PLAY_STATE), A
	CALL	UI_DRAW_STATE_PAUSED
	JR	MAIN_RELOAD_UI_DONE
MAIN_RELOAD_SET_PLAYING:
	LD	A, PLAY_PLAYING
	LD	(PLAY_STATE), A
	CALL	UI_DRAW_STATE_PLAYING
MAIN_RELOAD_UI_DONE:
	CALL	UI_CURSOR_ON_SELECTED
	JR	MAIN_RELOAD_STATE_OK
MAIN_RELOAD_SHOW_PLAIN:
	LD	A, (NAV_SAVED_STATE)
	CP	PLAY_PAUSED
	JR	NZ, MAIN_RELOAD_PLAYING
	LD	A, PLAY_PAUSED
	LD	(PLAY_STATE), A
	JR	MAIN_RELOAD_STATE_OK
MAIN_RELOAD_PLAYING:
	LD	A, PLAY_PLAYING
	LD	(PLAY_STATE), A
MAIN_RELOAD_STATE_OK:
	; Keys pressed during the reload disk I/O sat unread in the console
	; buffer; feeding them to the key handler now would parse half-arrived
	; Esc sequences out of context. Ignore input typed while loading.
	CALL	FLUSH_KEYS
	XOR	A
	LD	(ESC_CSI_STATE), A
	LD	(CSI_ARROW_STICKY), A	; hold-repeat must not instant-retrigger
	LD	(CSI_STICKY_TTL), A
	LD	A, PLAY_PLAYING
	LD	(NAV_SAVED_STATE), A	; consume: default is always play
	CALL	UI_ACTIVE_TEST
	JP	NZ, MAIN_LOOP
	CALL	CRLF
	CALL	PRINT_TRACK_LIST	; refresh '>' marker on the new selection
	CALL	CRLF
	CALL	PRINT_INPUT_FILE_LINE
	CALL	CRLF
	CALL	PRINT_SONG_META_PLAIN
	CALL	PRINT_PLAYBACK_HW_CONFIG
	CALL	GET_STATE_MSG
	CALL	PRSTRL
	JP	MAIN_LOOP

; Copy TRACK_SELECTED entry from TRACK_LIST to ARG_BUFFER.
COPY_SELECTED_TRACK_TO_ARG:
	LD	A, (TRACK_SELECTED)
	CALL	UI_TRACK_PTR
	LD	DE, ARG_BUFFER
	LD	B, TRACK_NAME_LEN
COPY_SEL_CPY:
	LD	A, (HL)
	LD	(DE), A
	INC	HL
	INC	DE
	DJNZ	COPY_SEL_CPY
	RET

; "Input file: NAME.EXT [Regular|TurboSound]" at current cursor. No CRLF.
PRINT_INPUT_FILE_LINE:
	LD	DE, MSG_INPUT
	CALL	PRTSTR
	LD	DE, ARG_BUFFER
	CALL	PRTSTR
	LD	A, (TSFLAG)
	OR	A
	JR	NZ, PRINT_INPUT_TS
	LD	DE, MSG_FTYPE_REG
	JP	PRTSTR
PRINT_INPUT_TS:
	LD	DE, MSG_FTYPE_TS
	JP	PRTSTR

; Determine runtime audio routing from loaded music content.
; PT3: enable TurboSound routing when a second embedded PT3 header exists.
; Other formats: force single-chip AY mode.
UPDATE_AUDIO_MODE_FROM_MUSIC:
	XOR	A
	LD	(AUDIO_OUT_MODE), A	; default single-chip AY
	LD	A, (FILE_ENGINE)
	CP	ENGINE_PTX
	RET	NZ
	LD	A, (TSFLAG)
	OR	A
	RET	Z
	LD	A, AUDIO_OUT_TURBOSOUND
	LD	(AUDIO_OUT_MODE), A
	RET

; Hardware value only (column 13 in ANSI UI). No CRLF.
PRINT_HW_DESC_VALUE:
	LD	HL, (HW_CONFIG_DESC)
	LD	DE, HW_DESC_UNKNOWN
	LD	A, H
	OR	L
	JR	NZ, PRINT_HW_DESC_HAS
	EX	DE, HL
PRINT_HW_DESC_HAS:
	EX	DE, HL
	JP	PRTSTR

; One-line hardware summary at current cursor. No CRLF.
; Regular file:           Hardware:   <card>
; TS + AVR module dual:   Hardware:   <card> - TurboSound 0xFF/0xFE chip select in use
; TS + one real AY:       Hardware:   Single-Card mode <card>
; TS + two real AYs:      Hardware:   Dual-Card mode <card1> / <card2>
PRINT_PLAYBACK_HW_LINE:
	LD	DE, MSG_PFX_HW
	CALL	PRTSTR
	; fall through — value column shared with ANSI UI
; Value column only (no "Hardware:   " prefix).
PRINT_PLAYBACK_HW_VALUE:
	LD	A, (TSFLAG)
	OR	A
	JR	NZ, PRINT_HW_VAL_TS
	JP	PRINT_HW_DESC_VALUE

PRINT_HW_VAL_TS:
	LD	A, (TS_DUALHW)
	OR	A
	JR	Z, PRINT_HW_VAL_TS_SINGLE
	LD	A, (TS_TOPOLOGY)
	CP	TS_TOPO_MODULE
	JR	Z, PRINT_HW_VAL_AVR
	LD	DE, MSG_HW_DUAL
	CALL	PRTSTR
	LD	DE, (TS_DESC1)
	CALL	PRTSTR
	LD	DE, MSG_HW_SEP
	CALL	PRTSTR
	LD	DE, (TS_DESC2)
	JP	PRTSTR

PRINT_HW_VAL_AVR:
	CALL	PRINT_HW_DESC_VALUE
	LD	A, (SAAMD)	; SAA reuses module plumbing but no FF/FE select
	OR	A
	LD	DE, MSG_HW_AVR_TAG
	JR	Z, PRINT_HW_VAL_AVR1
	LD	DE, MSG_HW_SAA_TS
PRINT_HW_VAL_AVR1:
	JP	PRTSTR

PRINT_HW_VAL_TS_SINGLE:
	LD	DE, MSG_HW_SINGLE
	CALL	PRTSTR
	JP	PRINT_HW_DESC_VALUE

; Plain-mode wrapper: hardware line + CRLF.
PRINT_PLAYBACK_HW_CONFIG:
	CALL	PRINT_PLAYBACK_HW_LINE
	JP	CRLF

; Detect TurboSound-packed PT3 footer:
; "PT3!" <off2> "PT3!" <len2> "02TS"
; On match sets TSFLAG and records TS_OFF2/TS_LEN2.
PTX_DETECT_TURBOSOUND:
	XOR	A
	LD	(TSFLAG), A
	LD	(TS_OFF2), A
	LD	(TS_OFF2+1), A
	LD	(TS_LEN2), A
	LD	(TS_LEN2+1), A
	LD	HL, (MUSIC_SIZE)
	LD	DE, 16
	OR	A
	SBC	HL, DE
	RET	C
	LD	B, H
	LD	C, L			; BC = bytes_to_scan
	LD	IX, MUSIC_BUF

PTX_TS_SCAN_LOOP:
	LD	A, (IX+0)
	CP	PT3SIG0
	JP	NZ, PTX_TS_NEXT
	LD	A, (IX+1)
	CP	PT3SIG1
	JP	NZ, PTX_TS_NEXT
	LD	A, (IX+2)
	CP	PT3SIG2
	JR	NZ, PTX_TS_NEXT
	LD	A, (IX+3)
	CP	PT3SIG3
	JR	NZ, PTX_TS_NEXT
	LD	A, (IX+6)
	CP	PT3SIG0
	JR	NZ, PTX_TS_NEXT
	LD	A, (IX+7)
	CP	PT3SIG1
	JR	NZ, PTX_TS_NEXT
	LD	A, (IX+8)
	CP	PT3SIG2
	JR	NZ, PTX_TS_NEXT
	LD	A, (IX+9)
	CP	PT3SIG3
	JR	NZ, PTX_TS_NEXT
	LD	A, (IX+12)
	CP	'0'
	JR	NZ, PTX_TS_NEXT
	LD	A, (IX+13)
	CP	'2'
	JR	NZ, PTX_TS_NEXT
	LD	A, (IX+14)
	CP	'T'
	JR	NZ, PTX_TS_NEXT
	LD	A, (IX+15)
	CP	'S'
	JR	NZ, PTX_TS_NEXT

	LD	E, (IX+4)
	LD	D, (IX+5)		; DE = off2
	LD	L, (IX+10)
	LD	H, (IX+11)		; HL = len2
	ADD	HL, DE			; HL = off2 + len2
	LD	A, H
	OR	L
	JR	Z, PTX_TS_NEXT
	PUSH	HL
	PUSH	IX
	POP	BC
	LD	H, B
	LD	L, C
	LD	DE, MUSIC_BUF
	OR	A
	SBC	HL, DE			; HL = candidate file-relative offset
	EX	DE, HL			; DE = candidate offset
	POP	HL
	OR	A
	SBC	HL, DE
	JR	NZ, PTX_TS_NEXT

	LD	E, (IX+4)
	LD	D, (IX+5)
	LD	(TS_OFF2), DE
	LD	E, (IX+10)
	LD	D, (IX+11)
	LD	(TS_LEN2), DE
	LD	A, 1
	LD	(TSFLAG), A
	RET

PTX_TS_NEXT:
	INC	IX
	DEC	BC
	LD	A, B
	OR	C
	JP	NZ, PTX_TS_SCAN_LOOP
	XOR	A
	RET

; Milestone 9: Hardware detection and configuration
; Priority: 1) CLI (-msx/-rc/-eb/-coleco)  2) VTUNE.CFG primary card
;           3) HBIOS  4) probe  5) MSX default
DETECT_HARDWARE_CONFIG:
	CALL	OUT_COMPUTE_SAA_AV
	LD	A, (SAAMD)
	OR	A
	JR	NZ, DETECT_HW_SAA
	LD	A, (CFG_AY_CARD1)	; VTUNE.CFG primary card 5 = SAA1099
	CP	HW_MODE_SAA
	JR	NZ, DETECT_HW_AY
	LD	A, (HW_DETECT_MODE)	; CLI AY switch (-msx/-rc/-eb/-coleco) wins over CFG
	OR	A
	JR	NZ, DETECT_HW_AY
	LD	A, 1
	LD	(SAAMD), A
DETECT_HW_SAA:
	; SAA1099 backend: write-only chip on fixed ports $75/$74 — no
	; detection/probing possible or needed; just reset it and report.
	; Also locate an AY path so the O key can toggle output live: the AY
	; side counts as known only when CLI / CFG / HBIOS / probe found one
	; (the bare MSX fallback leaves OUT_AY_AV set and O shows a note).
	CALL	DETECT_HW_AY_KNOWN	; A=0 when an AY source applied
	LD	(OUT_AY_AV), A
	LD	HL, (HW_CONFIG_DESC)	; detected AY description (for O toggle)
	LD	(ALT_HW_DESC), HL
	LD	HL, HWSTR_SAA
	LD	(HW_CONFIG_DESC), HL
	CALL	SAA_INIT
	XOR	A
	RET

; Same chain as DETECT_HW_AY (CLI -> CFG -> HBIOS -> probe -> MSX default),
; but reports A=0 only when a real AY source applied; A=1 on bare fallback.
DETECT_HW_AY_KNOWN:
	CALL	CHECK_HW_CLI_FLAGS
	OR	A
	JR	NZ, DAK_TRY_CFG
	XOR	A
	RET
DAK_TRY_CFG:
	CALL	APPLY_CFG_CARD1
	OR	A
	JR	NZ, DAK_TRY_HBIOS
	XOR	A
	RET
DAK_TRY_HBIOS:
	CALL	DETECT_HBIOS_PLATFORM
	OR	A
	JR	NZ, DAK_TRY_PROBE
	CALL	SANITIZE_AY_PORTS
	XOR	A
	RET
DAK_TRY_PROBE:
	CALL	PROBE_HARDWARE_CONFIG
	OR	A
	JR	NZ, DAK_NONE
	CALL	SANITIZE_AY_PORTS
	XOR	A
	RET
DAK_NONE:
	CALL	SET_CONFIG_MSX
	CALL	CAPTURE_PLATFORM_Z180	; keep Z180_IO_BASE valid for timing gates
	LD	A, 1
	RET
DETECT_HW_AY:
	CALL	CHECK_HW_CLI_FLAGS
	OR	A
	JR	NZ, DETECT_HW_TRY_CFG
	XOR	A
	RET

DETECT_HW_TRY_CFG:
	CALL	APPLY_CFG_CARD1
	OR	A
	JR	NZ, DETECT_HW_TRY_HBIOS
	XOR	A
	RET

DETECT_HW_TRY_HBIOS:
	CALL	DETECT_HBIOS_PLATFORM
	OR	A
	JR	NZ, DETECT_HW_TRY_PROBE
	JR	DETECT_HW_OK

DETECT_HW_TRY_PROBE:
	CALL	PROBE_HARDWARE_CONFIG
	OR	A
	JR	NZ, DETECT_HW_FALLBACK
	JR	DETECT_HW_OK

DETECT_HW_OK:
	CALL	SANITIZE_AY_PORTS
	XOR	A
	RET

DETECT_HW_FALLBACK:

	CALL	SET_CONFIG_MSX
	CALL	APPLY_Z180_FOR_PLATFORM	; MSX ports on Z180 still need DCNTL slow-I/O
	XOR	A
	RET

; The SAA1099 is write-only — it cannot be probed, so for the O toggle it
; counts as "known" only when explicitly configured: -saa (SAAMD), or
; VTUNE.CFG primary/secondary card 5.  Sets OUT_SAA_AV: 0 = known.
OUT_COMPUTE_SAA_AV:
	LD	A, (CFG_AY_CARD1)
	CP	HW_MODE_SAA
	JR	Z, OCS_KNOWN
	LD	A, (CFG_AY_CARD2)
	CP	HW_MODE_SAA
	JR	Z, OCS_KNOWN
	LD	A, (SAAMD)
	OR	A
	JR	NZ, OCS_KNOWN
	LD	A, 1
	LD	(OUT_SAA_AV), A
	RET
OCS_KNOWN:
	XOR	A
	LD	(OUT_SAA_AV), A
	RET

; Apply VTUNE.CFG primary card when non-zero. Same IDs as HW_MODE_*.
; Returns A=0 if applied, A!=0 if auto / unset.
APPLY_CFG_CARD1:
	LD	A, (CFG_AY_CARD1)
	OR	A
	JR	Z, APPLY_CFG_CARD1_NONE
	LD	(HW_DETECT_MODE), A	; reuse CLI apply path
	JP	CHECK_HW_CLI_FLAGS
APPLY_CFG_CARD1_NONE:
	LD	A, 1
	RET

; Apply CLI port override (-msx, -rc, -coleco, -eb). Returns A=0 if applied, A!=0 if auto.
CHECK_HW_CLI_FLAGS:
	LD	A, (HW_DETECT_MODE)
	OR	A
	JR	Z, CHECK_HW_CLI_NONE
	CP	HW_MODE_MSX
	JR	Z, CHECK_HW_CLI_MSX
	CP	HW_MODE_RC
	JR	Z, CHECK_HW_CLI_RC
	CP	HW_MODE_COLECO
	JR	Z, CHECK_HW_CLI_COLECO
	CP	HW_MODE_EB
	JR	Z, CHECK_HW_CLI_EB
CHECK_HW_CLI_NONE:
	LD	A, 1
	RET
CHECK_HW_CLI_MSX:
	CALL	SET_CONFIG_MSX
	JR	CHECK_HW_CLI_DONE
CHECK_HW_CLI_RC:
	CALL	SET_CONFIG_RC
	JR	CHECK_HW_CLI_DONE
CHECK_HW_CLI_COLECO:
	CALL	SET_CONFIG_COLECO
	JR	CHECK_HW_CLI_DONE
CHECK_HW_CLI_EB:
	CALL	SET_CONFIG_EB_Z180
CHECK_HW_CLI_DONE:
	CALL	CAPTURE_PLATFORM_Z180	; -msx/-rc/etc on Z180 still need slow-I/O
	CALL	SANITIZE_AY_PORTS	; -rc $D8/$D0 collide with Z180 regs @ $C0
	XOR	A
	RET

; Z if the HBIOS ident ('W' + complement) is present at ($FFFC).
; RET preserves flags, so callers branch on the result directly.
HBIOS_IDENT_OK:
	LD	HL, ($FFFC)
	LD	A, 'W'
	CP	(HL)
	RET	NZ
	INC	HL
	LD	A, ~'W'
	CP	(HL)
	RET

; If HBIOS is present, record platform id and map Z180_IO_BASE (DCNTL slow-I/O).
; No-op when HBIOS is absent (Z180_IO_BASE stays as set by SET_CONFIG_*).
CAPTURE_PLATFORM_Z180:
	CALL	HBIOS_IDENT_OK
	RET	NZ
	LD	B, BF_SYSVER
	LD	C, 0
	RST	08			; L := platform id
	LD	A, L
	LD	(HBIOS_PLATFORM_ID), A
	JP	APPLY_Z180_FOR_PLATFORM

; Detect RomWBW HBIOS and query the primary AY device ports.
; Returns A=0 on success, A!=0 on failure.
DETECT_HBIOS_PLATFORM:
	CALL	HBIOS_IDENT_OK
	RET	NZ

	LD	B, BF_SYSVER
	LD	C, 0
	RST	08			; L := platform id
	LD	A, L
	LD	(HBIOS_PLATFORM_ID), A

	LD	BC, BC_SYSGET_SNDCNT
	RST	08
	LD	A, E
	OR	A
	RET	Z			; E=0 → no sound devices

	XOR	A
	LD	C, A			; Query sound unit 0
	LD	B, BF_SNDQUERY
	LD	E, BF_SNDQ_DEV
	RST	08
	OR	A
	RET	NZ

	; D=RSEL, E=RDAT from HBIOS query-dev
	LD	A, D
	LD	(PSG_REG_PORT), A
	LD	A, E
	LD	(PSG_DATA_PORT), A
	LD	A, D
	LD	(PSG2_REG_PORT), A
	LD	A, E
	LD	(PSG2_DATA_PORT), A
	CALL	SET_HW_DESC_FROM_RSEL
	LD	A, HW_MODE_AUTO
	LD	(HW_DETECT_MODE), A
	CALL	APPLY_Z180_FOR_PLATFORM
	CALL	SNAPSHOT_PLAY_PSG_PORTS
	XOR	A
	RET

; Map HBIOS platform id to Z180 I/O base (tune.com CFGTBL Z180 column).
APPLY_Z180_FOR_PLATFORM:
	LD	HL, HW_Z180_PLT_TBL
APPLY_Z180_LOOP:
	LD	C, (HL)			; platform id, or $FF terminator
	INC	HL
	LD	B, (HL)			; Z180 I/O base
	INC	HL
	LD	A, C
	CP	$FF
	JR	Z, APPLY_Z180_NONE
	LD	A, (HBIOS_PLATFORM_ID)
	CP	C
	JR	NZ, APPLY_Z180_LOOP
	LD	A, B
	LD	(Z180_IO_BASE), A
	RET
APPLY_Z180_NONE:
	LD	A, $FF
	LD	(Z180_IO_BASE), A
	RET

; Map a known RSEL port to a human-readable hardware description.
; Input: A=RSEL port. Preserves BC/DE/HL.
SET_HW_DESC_FROM_RSEL:
	PUSH	AF
	CP	$A0
	JR	Z, SET_HW_DESC_MSX
	CP	$A1
	JR	Z, SET_HW_DESC_MSX
	CP	$D8
	JR	Z, SET_HW_DESC_RC
	CP	$68
	JR	Z, SET_HW_DESC_Z180
	CP	$51
	JR	Z, SET_HW_DESC_COLECO
	LD	HL, HW_DESC_HBIOS
	JR	SET_HW_DESC_STORE
SET_HW_DESC_MSX:
	LD	HL, HW_DESC_MSX
	JR	SET_HW_DESC_STORE
SET_HW_DESC_RC:
	LD	HL, HW_DESC_EB_RC
	JR	SET_HW_DESC_STORE
SET_HW_DESC_Z180:
	LD	HL, HW_DESC_EB_Z180
	JR	SET_HW_DESC_STORE
SET_HW_DESC_COLECO:
	LD	HL, HW_DESC_COLECO
SET_HW_DESC_STORE:
	LD	(HW_CONFIG_DESC), HL
	POP	AF
	RET

; Probe hardware to determine PSG presence and configuration.
; Tries common port triples and tests each with a Tune-compatible probe.
; Returns A=0 on success (config set), A!=0 on failure.
PROBE_HARDWARE_CONFIG:
	; Z180 EB ($68/$60/$68) before RC/MSX to avoid false positives on SCZ180
	LD	B, $68			; RSEL
	LD	C, $60			; RDAT
	LD	D, $68			; RIN
	CALL	PROBE_AY_PORTS
	OR	A
	JR	Z, PROBE_HW_SET_Z180

	LD	B, $A0			; MSX RSEL
	LD	C, $A1			; RDAT
	LD	D, $A2			; RIN
	CALL	PROBE_AY_PORTS
	OR	A
	JR	Z, PROBE_HW_SET_MSX

	LD	B, $D8			; RC/EB RSEL
	LD	C, $D0			; RDAT
	LD	D, $D8			; RIN
	CALL	PROBE_AY_PORTS
	OR	A
	JR	Z, PROBE_HW_SET_RC

	LD	B, $51			; Coleco RSEL
	LD	C, $50			; RDAT
	LD	D, $52			; RIN
	CALL	PROBE_AY_PORTS
	OR	A
	JR	Z, PROBE_HW_SET_COLECO

	LD	A, 1
	RET

PROBE_HW_SET_MSX:
	CALL	SET_CONFIG_MSX
	JR	PROBE_SUCCESS
PROBE_HW_SET_RC:
	CALL	SET_CONFIG_RC
	JR	PROBE_SUCCESS
PROBE_HW_SET_Z180:
	CALL	SET_CONFIG_EB_Z180
	JR	PROBE_SUCCESS
PROBE_HW_SET_COLECO:
	CALL	SET_CONFIG_COLECO
	JR	PROBE_SUCCESS

PROBE_SUCCESS:
	CALL	APPLY_Z180_FOR_PLATFORM	; probe may pick MSX ports on a Z180 board
	XOR	A
	RET

; Undo probe side effects on port pair BC (RSEL, RDAT): mixer off, amps down.
; Do not write tone period registers (0 = max pitch).
; Input: B=RSEL, C=RDAT.
; Caller (PROBE_AY_PORTS) already holds PSG_IO_SLOW_ENTER — do not nest
; enter/exit here (nested save of DCNTL corrupts the restore on Z180).
PROBE_AY_QUIET:
	PUSH	AF
	PUSH	BC
	PUSH	DE
	LD	A, B
	LD	E, A			; E = RSEL
	LD	A, C
	LD	D, A			; D = RDAT
	LD	B, 0
	LD	C, E
	LD	A, 7
	OUT	(C), A
	LD	C, D
	LD	A, $3F
	OUT	(C), A
	LD	C, E
	LD	A, 8
	OUT	(C), A
	LD	C, D
	LD	A, $00
	OUT	(C), A
	LD	C, E
	LD	A, 9
	OUT	(C), A
	LD	C, D
	LD	A, $00
	OUT	(C), A
	LD	C, E
	LD	A, 10
	OUT	(C), A
	LD	C, D
	LD	A, $00
	OUT	(C), A
	POP	DE
	POP	BC
	POP	AF
	RET

; Tune-compatible AY probe (write $AA to R2, read back via RIN).
; Input: B=RSEL, C=RDAT, D=RIN. Returns A=0 if present, A!=0 if not.
PROBE_AY_PORTS:
	PUSH	BC
	DI
	CALL	PSG_IO_SLOW_ENTER
	PUSH	DE			; preserve RIN (D)
	LD	A, B
	LD	E, A			; E := RSEL
	LD	A, C
	LD	D, A			; D := RDAT
	LD	B, 0
	LD	C, E
	LD	A, 2
	OUT	(C), A
	LD	C, D
	LD	A, $AA
	OUT	(C), A
	LD	C, E
	LD	A, 2
	OUT	(C), A
	POP	DE			; restore RIN in D
	LD	C, D
	IN	A, (C)
	CP	$AA
	LD	A, 1
	JR	NZ, PROBE_AY_DONE
	XOR	A
PROBE_AY_DONE:
	POP	BC
	CALL	PROBE_AY_QUIET
	CALL	PSG_IO_SLOW_EXIT
	EI
	RET

; Configuration setters: Each sets port registers and description pointer.

; Snapshot the configured primary play port pair (immune to TS mute stomping).
SNAPSHOT_PLAY_PSG_PORTS:
	LD	A, (PSG_REG_PORT)
	LD	(PSG_PLAY_REG_PORT), A
	LD	A, (PSG_DATA_PORT)
	LD	(PSG_PLAY_DATA_PORT), A
	RET

RESTORE_PLAY_PSG_PORTS:
	LD	A, (PSG_PLAY_REG_PORT)
	LD	(PSG_REG_PORT), A
	LD	A, (PSG_PLAY_DATA_PORT)
	LD	(PSG_DATA_PORT), A
	RET

; Configuration setters: table-driven. Table entry: data port, reg port,
; chip-2 data port, chip-2 reg port, description pointer, Z180_IO_BASE
; ($FF = leave unchanged; MSX chip 2 uses the next port pair $A2/$A3).
; Do not force Z180_IO_BASE=$FF in the common path: MSX-addressed cards on
; SCZ180/RCZ180 still need DCNTL slow-I/O. Caller applies
; APPLY_Z180_FOR_PLATFORM / CAPTURE_PLATFORM_Z180 once the platform id is known.
SET_CONFIG_TBL_HL:
	PUSH	DE			; originals clobbered only A/HL; keep that contract
	LD	A, (HL)
	LD	(PSG_DATA_PORT), A
	INC	HL
	LD	A, (HL)
	LD	(PSG_REG_PORT), A
	INC	HL
	LD	A, (HL)
	LD	(PSG2_DATA_PORT), A
	INC	HL
	LD	A, (HL)
	LD	(PSG2_REG_PORT), A
	INC	HL
	LD	E, (HL)
	INC	HL
	LD	D, (HL)
	INC	HL
	LD	(HW_CONFIG_DESC), DE
	LD	A, (HL)
	CP	$FF
	JR	Z, SET_CONFIG_TBL_DONE
	LD	(Z180_IO_BASE), A
SET_CONFIG_TBL_DONE:
	POP	DE
	JP	SNAPSHOT_PLAY_PSG_PORTS

SET_CONFIG_MSX:
	LD	HL, SET_CONFIG_TBL_MSX
	JR	SET_CONFIG_TBL_HL

SET_CONFIG_RC:
	LD	HL, SET_CONFIG_TBL_RC
	JR	SET_CONFIG_TBL_HL

SET_CONFIG_EB_Z180:
	LD	HL, SET_CONFIG_TBL_EB
	JR	SET_CONFIG_TBL_HL

SET_CONFIG_COLECO:
	LD	HL, SET_CONFIG_TBL_COLECO
	JR	SET_CONFIG_TBL_HL

SET_CONFIG_TBL_MSX:
	.DB	$A1, $A0, $A2, $A3
	.DW	HW_DESC_MSX
	.DB	$FF
SET_CONFIG_TBL_RC:
	.DB	$D0, $D8, $D0, $D8
	.DW	HW_DESC_EB_RC
	.DB	$FF
SET_CONFIG_TBL_EB:
	.DB	$60, $68, $60, $68
	.DW	HW_DESC_EB_Z180
	.DB	$C0
SET_CONFIG_TBL_COLECO:
	.DB	$50, $51, $50, $51
	.DW	HW_DESC_COLECO
	.DB	$FF

; True (A!=0) if port A lies in the Z180 internal I/O window
; [Z180_IO_BASE, Z180_IO_BASE+3Fh]. A=0 if no Z180 or port is safe.
; On SC126 IO_BASE=$C0, so $D0/$D8 (-rc) are TCR / internal — not AY.
AY_PORT_IN_Z180_WIN:
	LD	B, A
	LD	A, (Z180_IO_BASE)
	CP	$FF
	JR	Z, AY_PORT_Z180_SAFE
	LD	C, A			; C = base
	LD	A, B
	SUB	C
	JR	C, AY_PORT_Z180_SAFE	; port < base
	CP	$40
	JR	NC, AY_PORT_Z180_SAFE	; port >= base+64
	LD	A, 1
	RET
AY_PORT_Z180_SAFE:
	XOR	A
	RET

; If current PSG ports collide with Z180 internal regs, explain and abort.
; Do not remap and continue — $D0/$D8 are not usable for AY on stock SC126.
; Clobbers AF/BC/DE/HL; does not return on collision.
SANITIZE_AY_PORTS:
	LD	A, (PSG_REG_PORT)
	CALL	AY_PORT_IN_Z180_WIN
	OR	A
	JR	NZ, SANITIZE_AY_ABORT
	LD	A, (PSG_DATA_PORT)
	CALL	AY_PORT_IN_Z180_WIN
	OR	A
	RET	Z
SANITIZE_AY_ABORT:
	LD	DE, MSG_Z180_WARN
	CALL	PRSTRL
	; Park ports outside the Z180 window so exit mute cannot hit TCR/etc.
	XOR	A
	LD	(TSFLAG), A
	LD	(TS_DUALHW), A
	CALL	SET_CONFIG_MSX
	JP	START_EXIT

; Milestone 5: Load tune from FCB_WORK into MUSIC_BUF.
; FCB_WORK must already be built (BUILD_FCB_FROM_ARG called in validation).
; Reopens the file, reads 128-byte DMA blocks into MUSIC_BUF sequentially,
; stops at EOF (BDOS 14h returns non-zero) or HEAPENDB page limit.
; Stores actual loaded size (blocks * 128) in MUSIC_SIZE.
; On success: A=0, PLAY_STATE=PLAY_PLAYING.
; On open error: A=ERR_FILE_NOT_FOUND.
; On oversize: A=ERR_FILE_READ (tune exceeds heap up to HEAPENDB).
; Register use: IX=write pointer.
LOAD_MUSIC_FILE:
	; Reset FCB current-record fields before reopening
	XOR	A
	LD	(FCB_WORK+12), A	; EX = extent 0
	LD	(FCB_WORK+32), A	; CR = current record 0
	; Open file
	CALL	BDOS_FCB_OPEN
	CP	$FF
	JR	Z, LOAD_MF_NOT_FOUND
	; 0-byte file: FCB record count (extent 0) is 0. Do not trust the first
	; read — some BDOS flavours report success with stale DMA, which then
	; fails later as the misleading "invalid tune structure".
	LD	A, (FCB_WORK+15)	; RC = records in extent 0
	OR	A
	JR	Z, LOAD_MF_EMPTY
	; Setup IX = write pointer
	LD	IX, MUSIC_BUF
#IFDEF MYM
	LD	A, (FILE_ENGINE)
	CP	ENGINE_MYM
	JR	NZ, LOAD_MF_BLOCK
	LD	IX, MYM_ROWS
#ENDIF

LOAD_MF_BLOCK:
	PUSH	IX
	POP	HL
	LD	DE, 128
	ADD	HL, DE
	LD	A, (HEAPENDB)
	CP	H
	JP	Z, LOAD_MF_OVERSIZE
	; Set DMA to IX (current write pointer)
	PUSH	IX
	POP	DE
	LD	C, $1A
	CALL	BDOS
	; Read one 128-byte sequential block
	LD	DE, FCB_WORK
	LD	C, $14
	CALL	BDOS
	OR	A
	JR	NZ, LOAD_MF_EOF	; non-zero = EOF or error
	; Advance IX by 128
	LD	DE, 128
	ADD	IX, DE
	JR	LOAD_MF_BLOCK

LOAD_MF_EOF:
	; Close file
	CALL	BDOS_FCB_CLOSE
	; Restore default DMA before any further BDOS/console I/O (ZPM3/CP/M+).
	CALL	BDOS_DMA_DEFAULT
	; MUSIC_SIZE = IX - load_base (= blocks_read * 128)
	PUSH	IX
	POP	DE			; DE = current write pointer (next free block)
	LD	HL, MUSIC_BUF
#IFDEF MYM
	LD	A, (FILE_ENGINE)
	CP	ENGINE_MYM
	JR	NZ, LOAD_MF_SIZE
	LD	HL, MYM_ROWS
#ENDIF
LOAD_MF_SIZE:
	LD	A, E
	SUB	L
	LD	L, A
	LD	A, D
	SBC	A, H
	LD	H, A			; HL = size in bytes (rounded to 128)
	LD	(MUSIC_SIZE), HL
	LD	A, H
	OR	L
	JR	NZ, LOAD_MF_OK
	LD	A, ERR_FILE_EMPTY	; 0 records read (defensive; RC check catches it first)
	RET
LOAD_MF_OK:
	XOR	A
	RET

LOAD_MF_NOT_FOUND:
	LD	A, ERR_FILE_NOT_FOUND
	RET

LOAD_MF_EMPTY:
	CALL	BDOS_FCB_CLOSE
	CALL	BDOS_DMA_DEFAULT
	LD	A, ERR_FILE_EMPTY
	RET

LOAD_MF_OVERSIZE:
	CALL	BDOS_FCB_CLOSE
	CALL	BDOS_DMA_DEFAULT
	LD	A, ERR_FILE_READ
	RET

; Convert ARG_BUFFER to a CP/M FCB at FCB_WORK.
; Supports optional drive (A:FILE.PT3) and ZPM3 user (3:FILE) prefixes, 8.3 name.
; Returns A = ERR_OK or ERR_INVALID_FILENAME.
BUILD_FCB_FROM_ARG:
	LD	HL, FCB_WORK
	LD	B, 36

BUILD_FCB_CLEAR:
	XOR	A
	LD	(HL), A
	INC	HL
	DJNZ	BUILD_FCB_CLEAR

	LD	HL, FCB_WORK+1
	LD	B, 11

BUILD_FCB_FILL_SPACES:
	LD	(HL), ' '
	INC	HL
	DJNZ	BUILD_FCB_FILL_SPACES

	LD	HL, ARG_BUFFER
	LD	A, (HL)
	OR	A
	JP	Z, BUILD_FCB_INVALID
	CALL	TO_UPPER
	CP	'A'
	JR	C, BUILD_FCB_NAME_START
	CP	'Z'+1
	JR	NC, BUILD_FCB_NAME_START
	INC	HL
	LD	A, (HL)
	CP	':'
	JR	NZ, BUILD_FCB_NAME_REWIND
	DEC	HL
	LD	A, (HL)
	CALL	TO_UPPER
	SUB	'A'-1
	LD	(FCB_WORK), A
	INC	HL
	INC	HL
	JR	BUILD_FCB_NAME_START

BUILD_FCB_NAME_REWIND:
	DEC	HL

BUILD_FCB_NAME_START:
	CALL	BUILD_FCB_SKIP_USER_SPEC
	LD	DE, FCB_WORK+1
	LD	B, 0

BUILD_FCB_NAME_LOOP:
	LD	A, (HL)
	OR	A
	JR	Z, BUILD_FCB_NAME_DONE
	CP	0DH
	JR	Z, BUILD_FCB_NAME_DONE
	CP	'.'
	JR	Z, BUILD_FCB_EXT_START
	CP	92
	JR	Z, BUILD_FCB_INVALID
	CP	'/'
	JR	Z, BUILD_FCB_INVALID
	CP	':'
	JR	Z, BUILD_FCB_INVALID
	CP	'"'
	JR	Z, BUILD_FCB_INVALID
	LD	A, B
	CP	8
	JR	NC, BUILD_FCB_INVALID
	LD	A, (HL)
	CALL	TO_UPPER
	LD	(DE), A
	INC	DE
	INC	HL
	INC	B
	JR	BUILD_FCB_NAME_LOOP

BUILD_FCB_NAME_DONE:
	LD	A, B
	OR	A
	JR	Z, BUILD_FCB_INVALID
	XOR	A
	RET

BUILD_FCB_EXT_START:
	LD	A, B
	OR	A
	JR	Z, BUILD_FCB_INVALID
	INC	HL
	LD	DE, FCB_WORK+9
	LD	B, 0

BUILD_FCB_EXT_LOOP:
	LD	A, (HL)
	OR	A
	JR	Z, BUILD_FCB_EXT_DONE
	CP	0DH
	JR	Z, BUILD_FCB_EXT_DONE
	CP	'.'
	JR	Z, BUILD_FCB_INVALID
	CP	92
	JR	Z, BUILD_FCB_INVALID
	CP	'/'
	JR	Z, BUILD_FCB_INVALID
	CP	':'
	JR	Z, BUILD_FCB_INVALID
	CP	'"'
	JR	Z, BUILD_FCB_INVALID
	LD	A, B
	CP	3
	JR	NC, BUILD_FCB_INVALID
	LD	A, (HL)
	CALL	TO_UPPER
	LD	(DE), A
	INC	DE
	INC	HL
	INC	B
	JR	BUILD_FCB_EXT_LOOP

BUILD_FCB_EXT_DONE:
	LD	A, B
	OR	A
	JR	Z, BUILD_FCB_INVALID
	XOR	A
	RET

BUILD_FCB_INVALID:
	LD	A, ERR_INVALID_FILENAME
	RET

; Skip optional ZPM3 user prefix only when digits are followed by ':'.
; Examples: 3:RL2WOF, 12:SONG. Leading digits without ':' are the filename
; (06LOOKIN must not become LOOKIN / 6LOOKIN).
BUILD_FCB_SKIP_USER_SPEC:
	PUSH	HL
	LD	A, (HL)
	CP	'0'
	JR	C, BUILD_FCB_SKIP_USER_KEEP
	CP	'9' + 1
	JR	NC, BUILD_FCB_SKIP_USER_KEEP
BUILD_FCB_SKIP_USER_DIG:
	INC	HL
	LD	A, (HL)
	CP	'0'
	JR	C, BUILD_FCB_SKIP_USER_CHK
	CP	'9' + 1
	JR	NC, BUILD_FCB_SKIP_USER_CHK
	JR	BUILD_FCB_SKIP_USER_DIG
BUILD_FCB_SKIP_USER_CHK:
	CP	':'
	JR	NZ, BUILD_FCB_SKIP_USER_KEEP
	INC	HL			; consume ':'
	POP	BC			; discard saved start
	RET
BUILD_FCB_SKIP_USER_KEEP:
	POP	HL			; restore — digits belong to the name
	RET

TO_UPPER:
	AND	$7F
	CP	'a'
	RET	C
	CP	'z' + 1
	RET	NC
	SUB	32
	RET

; Print the zero-terminated string addressed by DE.
PRTSTR:
	PUSH	AF
	PUSH	DE

PRTSTR_LOOP:
	LD	A, (DE)
	OR	A
	JR	Z, PRTSTR_DONE
	CALL	PRTCHR
	INC	DE
	JR	PRTSTR_LOOP

PRTSTR_DONE:
	POP	DE
	POP	AF
	RET

; Print the character in A via BDOS fn 6 (direct out), not fn 2.
; CP/M 2.2 fn 2 calls CONBRK and can steal a typed byte into kbchar;
; fn 6 never sees that buffer, so Esc/CSI leftovers showed up on the
; CCP line as ^[ or [. Preserves AF (some BDOS builds return A=0).
PRTCHR:
	PUSH	AF
	PUSH	BC
	PUSH	DE
	PUSH	HL
	LD	E, A
	LD	C, $06
	CALL	BDOS
	POP	HL
	POP	DE
	POP	BC
	POP	AF
	RET

CRLF:
	PUSH	AF
	LD	A, 13
	CALL	PRTCHR
	LD	A, 10
	CALL	PRTCHR
	POP	AF
	RET

; Print the zero-terminated string at DE, then CRLF. Same clobbers as
; PRTSTR + CRLF (both preserve AF).
PRSTRL:
	CALL	PRTSTR
	JP	CRLF

; DE = MSG_STATE_PLAYING, or MSG_STATE_PAUSED when PLAY_STATE = PLAY_PAUSED.
; Clobbers A/DE only.
GET_STATE_MSG:
	LD	A, (PLAY_STATE)
	CP	PLAY_PAUSED
	LD	DE, MSG_STATE_PLAYING
	RET	NZ
	LD	DE, MSG_STATE_PAUSED
	RET

; BDOS tail-call helpers: end in JP BDOS so BDOS return values (A etc.)
; pass straight through to the caller.
BDOS_DMA_DEFAULT:
	LD	DE, $0080
	LD	C, $1A
	JP	BDOS

BDOS_FCB_OPEN:
	LD	DE, FCB_WORK
	LD	C, $0F
	JP	BDOS

BDOS_FCB_CLOSE:
	LD	DE, FCB_WORK
	LD	C, $10
	JP	BDOS

MSG_EXT_PT3:
	.DB	".PT3", 0
MSG_EXT_PT2:
	.DB	".PT2", 0
#IFDEF MYM
MSG_EXT_MYM:
	.DB	".MYM", 0
#ENDIF
MSG_BANNER:
	.DB	"VibeTune Player for RomWBW v", VT_VERSION, ", ", VT_BUILD_DATE, 0
; Config file FCB name field: "VTUNE   " + "CFG" (exactly 11 bytes, space-padded)
MSG_CFG_NAME:
	.DB	"VTUNE   CFG"
MSG_CREDITS:
	.DB	"Copyright (C) 2026, Joao Miguel Duraes (fackie), GNU GPL v3+", 13, 10
	.DB	"Derivative work from:", 13, 10
	.DB	"RomWBW tune.com (C) 2026, Wayne Warthen (GPL v3)", 13, 10
	.DB	"PTxPlayer (C) 2004-2007, S.V.Bulba", 13, 10
#IFDEF MYM
	.DB	"MYMPlay by Marq/Lieves!Tuore"
#ENDIF
	.DB	0
MSG_HELP_TEXT:
	.DB	13, 10
	.DB	"  -help     this help", 13, 10
	.DB	"  -credits  copyright/attribution", 13, 10
	.DB	"  -list     play all PT2/PT3"
#IFDEF MYM
	.DB	"/MYM"
#ENDIF
	.DB	" on current drive", 13, 10
	.DB	"  -loop     loop playlist (-list) or track", 13, 10
	.DB	"  -delay    delay-loop timing (no HBIOS timer)", 13, 10
	.DB	"  -msx/-rc/-coleco/-eb  force PSG ports:", 13, 10
	.DB	"            MSX $A0/$A1, RC2014 $D8/$D0, Coleco $50/$51, EB $68/$60", 13, 10
	.DB	"  -tsm      TurboSound dual-AVR module (FF/FE)", 13, 10
	.DB	"  -saa      SAA1099 card ($75/$74)", 13, 10, 13, 10
	.DB	0
MSG_Z180_WARN:
	.DB	"Cannot use AY ports $D0/$D8 (-rc) on this Z180:", 13, 10
	.DB	"they overlap the Z180 internal I/O window", 13, 10
	.DB	"(Z180_IO_BASE, usually $C0 on SC126).", 13, 10, 13, 10
	.DB	"Use -eb (Rev5 $60/$68) or -msx/-coleco (Rev6.1).", 13, 10
	.DB	"Aborting.", 0
; Field prefixes, padded so values align at column 12 (see also ansiui.inc).
MSG_INPUT:
	.DB	"Input file: ", 0
MSG_FTYPE_REG:
	.DB	" [Regular]", 0
MSG_FTYPE_TS:
	.DB	" [TurboSound]", 0
MSG_PFX_HW:
	.DB	"Hardware:   ", 0
MSG_HW_SINGLE:
	.DB	"Single-Card mode ", 0
MSG_HW_DUAL:
	.DB	"Dual-Card mode ", 0
MSG_HW_SEP:
	.DB	" / ", 0
MSG_HW_AVR_TAG:
	.DB	" - TurboSound FF/FE chip select in use", 0
MSG_HW_SAA_TS:
	.DB	" - TurboSound 3+3 on one SAA1099", 0
TSSTR_UNKNOWN:
	.DB	"Unknown AY port set", 0
MSG_STATE_PLAYING:
	.DB	"State: Playing", 0
MSG_STATE_PAUSED:
	.DB	"State: Paused", 0
MSG_LOOP_OFF:
	.DB	"Loop mode: Off", 0
MSG_LOOP_TRACK:
	.DB	"Loop mode: Track", 0
MSG_LOOP_PLAYLIST:
	.DB	"Loop mode: Playlist", 0
MSG_OUT_AY:
	.DB	"Output: AY/YM sound card", 0
MSG_OUT_SAA:
	.DB	"Output: SAA1099 sound card", 0
MSG_OUT_NONE:
	.DB	"Output: no alternate output available", 0
; ANSI UI loop-status values alias the suffixes after "Loop mode: " (11 chars).
; (EQUs must live here: TASM rejects forward references in equates.)
MSG_LOOPSTAT_OFF	.EQU	MSG_LOOP_OFF + 11
MSG_LOOPSTAT_TRK	.EQU	MSG_LOOP_TRACK + 11
MSG_LOOPSTAT_PL	.EQU	MSG_LOOP_PLAYLIST + 11
MSG_DEL_Q1:
	.DB	"Delete ", 0
MSG_DEL_Q2:
	.DB	"? (Y/N)", 0
MSG_DELING:
	.DB	"Deleting ", 0
MSG_SCANNING:
	.DB	"Scanning directory...", 0
MSG_TRACKS_FOUND:
	.DB	"Tracks found: ", 0
MSG_USAGE:
	.DB	"Usage: VTUNE [switches] file[.pt3|.pt2"
#IFDEF MYM
	.DB	"|.mym"
#ENDIF
	.DB	"] [switches]", 0
MSG_VALID_SW:
	.DB	"Valid switches: ", 0
SWITCH_TOKEN_TABLE:
	.DW	MSG_SWITCH_LIST, MSG_SWITCH_HELP, MSG_SWITCH_CREDITS
	.DW	MSG_SWITCH_LOOP, MSG_SWITCH_MSX, MSG_SWITCH_RC
	.DW	MSG_SWITCH_COLECO, MSG_SWITCH_EB, MSG_SWITCH_DELAY
	.DW	MSG_SWITCH_TSM, MSG_SWITCH_SAA
	.DW	0

; SCAN_CMDLINE_SWITCHES table: token ptr, target var ptr, value.
SCAN_SW_TABLE:
	.DW	MSG_SWITCH_LIST, RUN_MODE
	.DB	RUNMODE_LIST
	.DW	MSG_SWITCH_HELP, RUN_MODE
	.DB	RUNMODE_HELP
	.DW	MSG_SWITCH_CREDITS, RUN_MODE
	.DB	RUNMODE_CREDITS
	.DW	MSG_SWITCH_LOOP, LOOP_REQ
	.DB	1			; applied once run mode is known
	.DW	MSG_SWITCH_MSX, HW_DETECT_MODE
	.DB	HW_MODE_MSX
	.DW	MSG_SWITCH_RC, HW_DETECT_MODE
	.DB	HW_MODE_RC
	.DW	MSG_SWITCH_COLECO, HW_DETECT_MODE
	.DB	HW_MODE_COLECO
	.DW	MSG_SWITCH_EB, HW_DETECT_MODE
	.DB	HW_MODE_EB
	.DW	MSG_SWITCH_DELAY, DELAYMD
	.DB	1
	.DW	MSG_SWITCH_TSM, TS_TOPOLOGY
	.DB	TS_TOPO_MODULE
	.DW	MSG_SWITCH_SAA, SAAMD
	.DB	1			; SAA1099 direct I/O backend
	.DW	0
MSG_SWITCH_LIST:
	.DB	"-list", 0
MSG_SWITCH_MSX:
	.DB	"-msx", 0
MSG_SWITCH_RC:
	.DB	"-rc", 0
MSG_SWITCH_COLECO:
	.DB	"-coleco", 0
MSG_SWITCH_EB:
	.DB	"-eb", 0
MSG_SWITCH_DELAY:
	.DB	"-delay", 0
MSG_SWITCH_TSM:
	.DB	"-tsm", 0
MSG_SWITCH_SAA:
	.DB	"-saa", 0
MSG_SWITCH_HELP:
	.DB	"-help", 0
MSG_SWITCH_CREDITS:
	.DB	"-credits", 0
MSG_SWITCH_LOOP:
	.DB	"-loop", 0
MSG_ERR_PFX:
	.DB	"Error: ", 0
MSG_ERR_TOO_MANY:
	.DB	"too many arguments.", 0
MSG_ERR_UNSUPPORTED:
	.DB	"unsupported extension (want .pt2/.pt3"
#IFDEF MYM
	.DB	"/.mym"
#ENDIF
	.DB	").", 0
MSG_ERR_INVALID_FILENAME:
	.DB	"invalid filename (want 8.3).", 0
MSG_ERR_FILE_NOT_FOUND:
	.DB	"file not found.", 0
MSG_ERR_FILE_READ:
	.DB	"unable to read input file.", 0
MSG_ERR_EMPTY:
	.DB	"empty file.", 0
MSG_ERR_INVALID_DATA:
	.DB	"invalid tune structure.", 0
MSG_ERR_ENGINE_INIT:
	.DB	"engine init failed.", 0
MSG_ERR_UNKNOWN_SWITCH_PFX:
	.DB	"Error: unknown switch [", 0
MSG_ERR_UNKNOWN_SWITCH_SFX:
	.DB	"].", 0
MSG_EXITING:
	.DB	"Done...", 0
HW_DESC_UNKNOWN:
	.DB	"Unknown (default)", 0
HW_DESC_HBIOS:
	.DB	"HBIOS-reported AY ports", 0
HW_DESC_MSX:
	.DB	"MSX standard ($A0H/$A1H)", 0
HW_DESC_EB_RC:
	.DB	"RC2014 EB module ($D8H/$D0H)", 0
HW_DESC_EB_Z180:
	.DB	"RCZ180 EB module ($68H/$60H)", 0
MSG_TIMING_DLY:
	.DB	"Timing: delay mode", 0
MSG_TIMING_TIM:
	.DB	"Timing: timer mode", 0
HW_DESC_COLECO:
	.DB	"Coleco ports ($50H/$51H)", 0
HWSTR_SAA:
	.DB	"SAA1099 sound card (direct I/O, $75H/$74H)", 0

;===============================================================================
; Initialized data (EMITTED into the .COM image; no .DS here).
;
; CRITICAL: keep this block free of .DS reservations. TASM omits .DS gaps from
; the .com output, which would shift every following byte's load address and
; break absolute references. All scratch/uninitialized storage lives in the
; heap below (after HEAP), which is not emitted and is zeroed at runtime.
;===============================================================================
HEAPENDB:
	.DB	HEAPEND >> 8		; runtime ceiling page (updated at startup)
FILE_ENGINE:
	.DB	ENGINE_NONE
DISP_MODE:
	.DB	DISP_PLAIN
CFG_FLAGS:
	.DB	0			; VTUNE.CFG byte 2 (bit 0 = ANSI colour)
CFG_ROWS:
	.DB	24			; VTUNE.CFG byte 3 (0 -> 24)
CFG_COLS:
	.DB	80			; VTUNE.CFG byte 4 (0 -> 80)
CFG_AY_CARD1:
	.DB	0			; VTUNE.CFG byte 6 (0=auto, HW_MODE_* if set)
CFG_AY_CARD2:
	.DB	0			; VTUNE.CFG byte 7 (dual-card second AY)
UI_ACTIVE:
	.DB	0			; $FF when ANSI playlist UI is in use
UI_INIT:
	.DB	0			; $FF once the UI frame has been drawn
AUDIO_OUT_MODE:
	.DB	AUDIO_OUT_AY
PSG_REG_PORT:
	.DB	PSG_REG_PORT_DEFAULT
PSG_DATA_PORT:
	.DB	PSG_DATA_PORT_DEFAULT
PSG_PLAY_REG_PORT:
	.DB	PSG_REG_PORT_DEFAULT
PSG_PLAY_DATA_PORT:
	.DB	PSG_DATA_PORT_DEFAULT
PSG2_REG_PORT:
	.DB	PSG2_REG_PORT_DEFAULT
PSG2_DATA_PORT:
	.DB	PSG2_DATA_PORT_DEFAULT
PSG_IO_DCSAV:
	.DB	0
Z180_IO_BASE:
	.DB	$FF
HW_Z180_PLT_TBL:
	.DB	$08, $C0
	.DB	$0A, $C0
	.DB	$FF
HW_DETECT_MODE:
	.DB	HW_MODE_AUTO
HBIOS_PLATFORM_ID:
	.DB	0
PSG_TOUCHED:
	.DB	0
EXIT_MSG_ON:
	.DB	0
QDLY:
	.DW	0
QDLY0:
	.DW	0	; HBIOS CPU kHz/2 base; APPLY always starts here
CPUKHZ:
	.DW	0	; raw CPU kHz from HBIOS $F0 (before /2)
WMOD:
	.DB	0
DELAYMD:
	.DB	0
SAAMD:
	.DB	0			; 1 = SAA1099 direct I/O backend (-saa / O toggle)
ALT_HW_DESC:
	.DW	HWSTR_SAA		; 'other chip' description (O toggle; SAA in AY mode)
OUT_AY_AV:
	.DB	0			; SAA mode: 0 = an AY source was found at startup
OUT_SAA_AV:
	.DB	1			; 0 = SAA explicitly configured (-saa / CFG card 5)
OUT_SAVED_TOPO:
	.DB	$FF			; AY TS topology saved across an AY->SAA toggle
FORCED_DLY_HWTIMER:
	.DB	0
HW_CONFIG_DESC:
	.DW	HW_DESC_UNKNOWN
RUN_MODE:
	.DB	RUNMODE_PLAY
TRACK_COUNT:
	.DB	0
TRACK_SELECTED:
	.DB	0
ARG_HAVE:
	.DB	0
PARSE_SWITCH_ONLY:
	.DB	0
PLAY_STATE:
	.DB	PLAY_STOPPED
NAV_SAVED_STATE:
	.DB	PLAY_PLAYING		; pause preserved across nav-key switches
NAV_DEBOUNCE:
	.DB	0			; paused-browse reload countdown (0=idle)
ESC_CSI_STATE:
	.DB	ESC_ST_IDLE		; cross-frame Esc/[ /letter assembler
CSI_ARROW_STICKY:
	.DB	0			; $FF: bare A/B/C/D are CSI finals
CSI_STICKY_TTL:
	.DB	0			; idle frames until sticky clears
PENDING_KEY:
	.DB	0			; non-nav byte consumed by NAV_DRAIN_PENDING
PTX_DONE:
	.DB	0
LOOP_MODE:
	.DB	LOOP_NONE
LOOP_REQ:
	.DB	0			; -loop switch seen (applied post-parse)
STATUS_MSG_PENDING:
	.DB	STATUS_NONE
MUSIC_SIZE:
	.DW	0
TSFLAG:
	.DB	0
TS_DUALHW:
	.DB	0
TSSET1:
	.DB	0			; SETUP snapshot after chip-1 quark (bit7=order done)
TSSET2:
	.DB	0			; SETUP snapshot after chip-2 quark
TS_TOPOLOGY:
	.DB	TS_TOPO_AUTO	; VTUNE.CFG byte 5 / -tsm switch (0=auto, 1=dual-card, 2=module)
TSMOD_CURSEL:
	.DB	0			; 0=none, $FF/$FE = pending module select for ROUT
TS_OFF2:
	.DW	0
TS_LEN2:
	.DW	0
TS_PORT1_RSEL:
	.DB	0
TS_PORT1_RDAT:
	.DB	0
TS_PORT2_RSEL:
	.DB	0
TS_PORT2_RDAT:
	.DB	0
TS_DESC1:
	.DW	HW_DESC_MSX
TS_DESC2:
	.DW	HW_DESC_COLECO
CTX_VPTR:
	.DW	0
CTX_PPTR:
	.DW	0

;===============================================================================
; PTx/MYM shared heap (tune.com model). Pure .DS storage: NOT emitted into the
; .COM image (file ends at HEAP). Zeroed at runtime by HEAP_CLEAR before load.
;===============================================================================
HEAP	.EQU	$

	.ORG	HEAP

PSG_MUTE_REGS:
	.DS	14
SCAN_EXT_BUF:
	.DS	3
SCAN_NAME_BUF:
	.DS	14
SCAN_FCB:
	.DS	36
CFG_FCB:
	.DS	36
ARG_SCRATCH:
	.DS	16
ARG_BUFFER:
	.DS	128
FCB_WORK:
	.DS	36
DMA_BUFFER:
	.DS	128
TRACK_LIST:
	.DS	MAX_TRACKS * TRACK_NAME_LEN
BULBA_PORTS:
	.DS	2
; ANSI playlist UI state (pre-VARS: survives HEAP_CLEAR on track reload)
UI_PLCOLS:
	.DS	1
UI_ROWCUR:
	.DS	1
UI_COLCUR:
	.DS	1
UI_COLUSED:
	.DS	1
UI_MARK:
	.DS	1
UI_IDXTMP:
	.DS	1
TRACK_OLD:
	.DS	1
DELCNT:
	.DS	1			; consecutive DEL/BS presses (delete arm)
DEL_STATE:
	.DS	1			; saved PLAY_STATE during delete prompt
#IFDEF MYM
; MYM engine state (re-initialized by ENGINE_INIT_MYM on every track load)
MYM_PLAYED:
	.DS	1			; frames left in current fragment
MYM_DEST1:
	.DS	2			; depack destination 1
MYM_DEST2:
	.DS	2			; depack destination 2
MYM_PSOURCE:
	.DS	2			; playing offset into depack windows
MYM_PROWS:
	.DS	2			; rows depacked so far
MYM_NEXT_SRC:
	.DS	2			; IY saved from last MYM_EXTRACT
MYM_CURRENT:
	.DS	14			; current values of PSG registers
MYM_FRAME:
	.DS	14			; per-tick register gather scratch
#ENDIF
METATITLE:
	.DS	32
METAARTIST:
	.DS	32
; Pristine Bulba template (pre-VARS): survives HEAP_CLEAR. Filled once by
; TS_CAPTURE_PRISTINE at startup; TS_INIT reloads it before each chip INIT.
TS_CTXTMPL_VARS:
	.DS	PTX_CTXSIZ
TS_CTXTMPL_PATCH:
	.DS	PTX_PATCHSZ
VARS:
ChanA	.DS	29
ChanB	.DS	29
ChanC	.DS	29
DelyCnt	.DS	1
CurESld	.DS	2
CurEDel	.DS	1
Ns_Base	.DS	1
AddToNs	.DS	1
AYREGS:
VT_	.DS	256
NT_	.DS	192

; Bulba internal equates (must follow VARS labels above)
T1_		.EQU	VT_ + 16
T_OLD_1		.EQU	T1_
T_OLD_2		.EQU	T_OLD_1 + 24
T_OLD_3		.EQU	T_OLD_2 + 24
T_OLD_0		.EQU	T_OLD_3 + 2
T_NEW_0		.EQU	T_OLD_0
T_NEW_1		.EQU	T_OLD_1
T_NEW_2		.EQU	T_NEW_0 + 24
T_NEW_3		.EQU	T_OLD_3
PT2EMPTYORN	.EQU	VT_ + 31
VAR0END		.EQU	VT_ + 16
; PTX_CTXSIZ is #DEFINE'd above (109); must equal VAR0END-VARS.
EnvBase		.EQU	VT_ + 14
Ampl		.EQU	AYREGS + AmplC
Ns_Base_AddToNs	.EQU	Ns_Base

TS_CTX1_VARS:
	.DS	PTX_CTXSIZ
TS_CTX2_VARS:
	.DS	PTX_CTXSIZ
TS_CTX1_PATCH:
	.DS	PTX_PATCHSZ
TS_CTX2_PATCH:
	.DS	PTX_PATCHSZ
TS_CTX1_VTNT:
	.DS	TS_VTNT_SIZ
TS_CTX2_VTNT:
	.DS	TS_VTNT_SIZ

MUSIC_BUF:

#IFDEF MYM
; MYM depack layout (overlaid at MUSIC_BUF): 3*FRAG*REGS bytes of rotating
; register windows, then the packed file image (row-count word + packed data).
MYM_UNCOMP	.EQU	MUSIC_BUF	; depack windows (3*FRAG*REGS bytes)
MYM_ROWS	.EQU	MYM_UNCOMP + (3*MYM_FRAG*MYM_REGS)
MYM_DATA	.EQU	MYM_ROWS + 2
#ENDIF

	.END	START
