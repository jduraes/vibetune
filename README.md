# VibeTune

[10-Dec-2026]

RomWBW CP/M music player for real Z80-family hardware. `vtune.com` plays PT2
and PT3 on AY-3-8910 / YM2149 cards and on the SAA1099, with an ANSI playlist
UI and TurboSound (two cards, a dual-AVR module, or one SAA1099). Default
builds omit MYM; `Build.cmd MYM` adds it. `vtunecfg.com` writes `VTUNE.CFG`
(display, sound card, TurboSound topology).

Current release: **v0.1.43**.

## Features

- **Formats:** PT2/PT3 from the file extension (MYM only in a `-dMYM` build).
  PT3 title/author shown while playing.
- **Playlist (`-list`):** up to 128 tracks on the current drive/user. Arrows
  and WASD move the marker; the file reloads after a short settle so holding
  a key does not thrash the disk. `-loop` loops the playlist in `-list`, or
  the single file otherwise. `l`/`L` toggle track/playlist loop at runtime.
- **ANSI UI:** tiled multi-column list, cursor keys, play/pause and loop
  footer. Plain terminals get a scrolling list. Same key path on CP/M 2.2,
  CP/M 3, ZPM3 and ZDOS.
- **Config:** `vtunecfg` sets terminal type, colour, screen size (up to
  150×50), primary card (AY cards or SAA1099), TurboSound mode, and optional
  second card. CFG is the default; CLI switches override it.
- **Timing:** HBIOS timer when present; otherwise a calibrated delay loop
  (`-delay` forces delay mode).

## Sound hardware

Auto-detect uses the HBIOS platform ID and port probing. CLI / CFG override:

| Switch    | Card                         | Ports (reg/data) |
|-----------|------------------------------|------------------|
| (auto)    | HBIOS-reported AY            | platform default |
| `-msx`    | MSX standard                 | `$A0 / $A1`      |
| `-rc`     | RC2014 standard              | `$D8 / $D0`      |
| `-coleco` | Coleco                       | `$50 / $51`      |
| `-eb`     | Ed Brindley (EB) module      | `$68 / $60`      |
| `-saa`    | SAA1099                      | `$75 / $74`      |

The SAA1099 is write-only and cannot be probed, so it is never auto-detected —
select it with `-saa` or as primary card 5 in `vtunecfg` (as a second card it
is only the `O` toggle alternate, never a TurboSound chip). The card is
expected jumpered at `$74/$75`:
the Sam Coupé-style `$FF/$FE` default is unusable on Z180 machines, where
`$C0–$FF` is the CPU's internal I/O window (`$FF` = ICR, `$FE` = OMCR —
writing there hangs the machine).

On Z80 (RC2014 / RCZ80) the EB module is `$D8/$D0`. On Z180 (SC126 / RCZ180)
those ports sit in the internal I/O window and are rejected; use `-eb` or
MSX/Coleco. Tested on SC126 and RC2014.

Rev 5 EB cards use a YM2149; Rev 6.x can host a dual-AVR TurboSound module
(`docs/TurboSound-AVR-EB-Rev6.md`).

## TurboSound

Packed dual-module PT3 files tick two AY contexts.

**Dual-card:** two chips on two port pairs. Set both cards in `vtunecfg`
(RomWBW does not enumerate a second AY).

**Dual-AVR module (`-tsm` / CFG module):** one port pair; chips selected by
latching `0xFF` / `0xFE` on the register port. Must be selected explicitly —
auto never infers the module from Hi-Z (write-only AY clones look the same).
A TS file on a single chip plays chip 1 only (UI: Single-Card).

Single-chip files are unchanged. See `docs/TurboSound-Module.md`.

## SAA1099

The SAA1099 backend (`saa1099.inc`, `-saa` / CFG primary card 5) translates
each AY register frame onto the 6-channel SAA:

- **Stereo in software.** The SAA has per-channel left/right amplitudes but no
  AY-style hardware channel mixing, so panning is applied by lookup tables:
  A → left, C → right, B → both sides at ~62% (the AY's golden-ratio split).
- **Envelope bass.** AY envelope-shaped channels are remapped to SAA channels
  2/5 (the two hardware envelope channels). The envelope is clocked by a
  silent tone on channel 1 at twice the envelope rate, and the audible channel
  plays a sustain carrier whose pitch derives from the AY envelope period —
  that period, not the note period, is what carries the envelope-bass pitch.
  A zero envelope period plays flat (AY frozen-envelope idiom).
- **TurboSound files play on one chip:** chip 1 → SAA channels 0–2, chip 2 →
  channels 3–5, no `0xFF`/`0xFE` chip-select latching needed. Enveloped
  channels on the second chip play flat (no spare clock channel).
- **Live A/B with `O`:** while a song plays, `O` switches output between the
  AY/YM path and the SAA1099 (mute → flip → mute, position kept). Both sides
  must be *known*, otherwise `O` shows "no alternate output available" and
  changes nothing: the AY side needs an AY source found at startup
  (CLI/CFG/HBIOS/probe — not the bare fallback), and the SAA1099, being
  write-only and unprobeable, must be explicitly configured — start with
  `-saa`, or declare it as primary card (5) or as the `O` alternate
  (`vtunecfg`: with auto/AVR-module TS topology answer the O-alternate
  prompt with `S`; with dual-card topology pick `S` at the second-card
  prompt; a second SAA is only an `O` alternate, never a TurboSound
  second chip, and never changes the TS topology). A dual-chip
  TurboSound song toggles between "dual AY" and "single SAA (3+3)".

## Usage

```
VTUNE [switches] file[.pt3|.pt2] [switches]
Valid switches: -help -credits -list -loop -delay -msx -rc -coleco -eb -tsm -saa
```

(`file[.mym]` only in a MYM build.)

Playlist keys: `Esc` quit, `Space` pause, `Enter` play the selection (when
paused; loads it if you have been browsing), `N`/`P` next/previous,
`WASD`/arrows navigate, `R` redraw (mute + full UI refresh, no disk),
`O` toggle live output between the AY/YM card and the SAA1099,
`l`/`L` loop track/playlist, `DEL` ×3 delete the selected file.

```
VTUNECFG                      interactive setup (term, colour, size, cards, TS)
VTUNECFG plain|vt100|ansi     one-shot terminal type (0|1|2 also accepted)
VTUNECFG show                 print current settings
VTUNECFG verify               write/read/compare CFG round-trip
```

## Building

```
Build.cmd           default (no MYM)
Build.cmd MYM       include MYMPlay
make                uz80as via RomWBW Tools/Makefile.inc
```

Keep sources dual-assembler clean (`#IF`/`#ENDIF`, explicit `(IX+0)`).

The build needs a RomWBW checkout for its tools (`Tools/tasm32`) and
includes. Two layouts are detected automatically:

- **Sibling** — `RomWBW/` and `VibeTune/` side by side. Includes and tools
  come from `../RomWBW`; outputs copy to `../RomWBW/Binary/Apps/`.
- **Inside RomWBW** — this repo at `RomWBW/Source/Apps/VibeTune`. The build
  sees `../../../Tools/tasm32`, passes `-dVT_IN_ROMWBW` (includes resolve to
  RomWBW's `Source/ver.inc`, `Apps/Tune/cpm.inc`, `HBIOS/hbios.inc`) and
  copies to `RomWBW/Binary/Apps/`.

### Building inside the RomWBW tree

VibeTune is a standalone project, not part of RomWBW. Hosting it in a local
RomWBW checkout is optional and lets RomWBW's Apps build compile it. Clone
straight into the Apps directory:

```
cd RomWBW/Source/Apps
git clone https://github.com/jduraes/vibetune.git VibeTune
```

Or keep a sibling clone and link it in (one working copy for both layouts):

```
cd RomWBW\Source\Apps
mklink /J VibeTune ..\..\..\VibeTune        (Windows junction)
ln -s ../../../VibeTune VibeTune            (Linux / macOS)
```

`Build.cmd` / `make` inside `Source/Apps/VibeTune` now builds against the
host RomWBW. To have RomWBW's own Apps build (and so a full RomWBW build)
compile VibeTune too, add it to the three Apps lists in your local copy:

| File | Add |
|------|-----|
| `Source/Apps/Build.cmd` | `call :build VibeTune \|\| exit /b` |
| `Source/Apps/Clean.cmd` | `call :clean VibeTune \|\| exit /b` |
| `Source/Apps/Makefile`  | `VibeTune` in `SUBDIRS` |

Also add `Source/Apps/VibeTune/` to RomWBW's `.gitignore` (or
`.git/info/exclude`) so RomWBW does not track the nested repo. These are
local edits only; a fresh RomWBW clone needs the clone/link and the three
lines again.

Key sources: `vibetune.asm`, `ansiui.inc`, `pt3bulba.inc` / `pt3shim.inc`,
`timing.inc`, `tsmodule.inc`, `saa1099.inc`, `mymeng.inc` (optional),
`vtunecfg.asm`, `vtver.inc`.

## Docs

| Doc | Topic |
|-----|--------|
| `docs/TurboSound-Module.md` | Dual-card vs dual-AVR module |
| `docs/TurboSound-AVR-EB-Rev6.md` | AVR module on EB Rev6 |
| `docs/SC126-Forced-Delay.md` | SC126 forced-delay timing |
| `docs/SIMH-Testing.md` | SIMH / telnet tests |
| `docs/PT3FormatSpec.md` | PT3 format notes |

## Attribution and license

GNU GPL v3 (or later) — see `LICENSE`.

- **VibeTune** — Copyright (C) 2026, Joao Miguel Duraes (fackie)
- Derived from **RomWBW `tune.com`** — Copyright (C) 2026, Wayne Warthen
- **PTxPlayer** — Copyright (C) 2004-2007, S.V.Bulba
- **MYMPlay 0.4** — Marq/Lieves!Tuore (MYM builds only)
