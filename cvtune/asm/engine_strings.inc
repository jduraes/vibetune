MSG_BANNER:
	.DB	"VibeTune Player for RomWBW v", VT_VERSION, ", ", VT_BUILD_DATE, 0
; Config file FCB name field: "VTUNE   " + "CFG" (exactly 11 bytes, space-padded)
MSG_CFG_NAME:
	.DB	"VTUNE   CFG"
MSG_INPUT:
	.DB	"Input file: ", 0
MSG_CLASS_PTX:
	.DB	"Classification: PTx (.pt2/.pt3)", 0
MSG_CLASS_MYM:
	.DB	"Classification: MYM (.mym)", 0
MSG_MYM_HINT_PREFIX:
	.DB	"MYM frame hint: 0x", 0
MSG_PTX_VARIANT_VORTEX:
	.DB	"PTX variant: Vortex Tracker family", 0
MSG_PTX_VARIANT_PROTRACKER:
	.DB	"PTX variant: ProTracker family", 0
MSG_AUDIO_MODE_AY:
	.DB	"Audio mode: AY (single-chip)", 0
MSG_AUDIO_MODE_TS:
	.DB	"Audio mode: TurboSound (auto-detected)", 0
MSG_TS_HW_HDR:
	.DB	"Hardware: TurboSound (2x AY-3-8910)", 0
MSG_TS_CHIP1_PFX:
	.DB	"  Chip 1: ", 0
MSG_TS_CHIP2_PFX:
	.DB	"  Chip 2: ", 0
TSSTR_MSX:
	.DB	"MSX standard ($A0H/$A1H)", 0
TSSTR_COLECO:
	.DB	"Coleco AY ($50H/$51H)", 0
TSSTR_RC:
	.DB	"RC2014 standard ($D8H/$D0H)", 0
TSSTR_EB:
	.DB	"RCZ180 EB module ($68H/$60H)", 0
TSSTR_UNKNOWN:
	.DB	"Unknown AY port set", 0
MSG_PLAYING:
	.DB	"Playing... (Esc=quit)", 0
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
MSG_SCANNING:
	.DB	"Scanning directory...", 0
MSG_TRACKS_FOUND:
	.DB	"Tracks found: ", 0
MSG_USAGE:
	.DB	"Usage: VTUNE [switches] file[.pt3|.pt2|.mym]  switches: -delay -msx -rc -coleco -eb -list", 0
MSG_SWITCH_LIST:
	.DB	"-list", 0
MSG_SWITCH_LIST_TUNE:
	.DB	"-LIST", 0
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
MSG_SWITCH_DELAY_TUNE:
	.DB	"-DELAY", 0
MSG_SWITCH_DELAY_WORD:
	.DB	"delay", 0
MSG_DBG_CPU:
	.DB	"  CPU kHz (hex): ", 0
MSG_DBG_QDLY0:
	.DB	"  QDLY0 (hex): ", 0
MSG_DBG_SUB1:
	.DB	"  after bias (hex): ", 0
MSG_DBG_QDLY:
	.DB	"  QDLY final (hex): ", 0
MSG_DBG_APPLY:
	.DB	"  apply# (hex): ", 0
MSG_DBG_FLAGS:
	.DB	"  flags eng/ts/dual/wmod (dec): ", 0
MSG_ERR_NO_ARG:
	.DB	"Error: missing file argument.", 0
MSG_ERR_TOO_MANY:
	.DB	"Error: multiple arguments are not supported.", 0
MSG_ERR_UNSUPPORTED:
	.DB	"Error: unsupported extension (supported: .pt2, .pt3, .mym).", 0
MSG_ERR_INVALID_FILENAME:
	.DB	"Error: invalid CP/M filename (use 8.3 format).", 0
MSG_ERR_FILE_NOT_FOUND:
	.DB	"Error: file not found.", 0
MSG_ERR_FILE_READ:
	.DB	"Error: unable to read input file.", 0
MSG_ERR_INVALID_DATA:
	.DB	"Error: invalid tune structure for selected format.", 0
MSG_ERR_ENGINE_INIT:
	.DB	"Error: engine initialization failed.", 0
MSG_EXITING:
	.DB	"Exiting.", 0

; Milestone 9: Hardware configuration strings and descriptions
HW_DESC_UNKNOWN:
	.DB	"Hardware: Unknown (using default)", 0
HW_DESC_HBIOS:
	.DB	"Hardware: HBIOS-reported AY ports", 0
HW_DESC_MSX:
	.DB	"Hardware: MSX standard ($A0/$A1)", 0
HW_DESC_RC:
	.DB	"Hardware: RC2014 standard ($D8/$D0)", 0
HW_DESC_EB_RC:
	.DB	"Hardware: RC2014 EB module ($D8/$D0)", 0
HW_DESC_EB_Z180:
	.DB	"Hardware: RCZ180 EB module ($68/$60)", 0
MSG_TIMING_DLY:
	.DB	"Timing: delay mode", 0
MSG_TIMING_TIM:
	.DB	"Timing: timer mode", 0
HW_DESC_COLECO:
	.DB	"Hardware: Coleco ports ($50/$51)", 0

