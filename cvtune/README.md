# cvtune — hybrid C shell + Z80 engine

> **ARCHIVED 13-Jun-2026.** Playback not verified on SC126. Use **`vtune.com` on `master`**. See [`ARCHIVE.md`](ARCHIVE.md).

`cvtune.com` is a CP/M player for RomWBW / ZPM3 (RC2014): **SDCC C shell** (CLI, load, UI, playlist, config) plus an **unchanged TASM engine blob** (Bulba PT3, WAITQ tempo, PSG/HBIOS I/O, TurboSound, MYM).

## Build (Windows)

From the VibeTune repo root on branch `cvtune`:

```
Build-cvtune.cmd
```

Produces `cvtune.com` and copies to `..\RomWBW\Binary\Apps\` when that folder exists.

### Toolchain

- **SDCC 4.5+** (`sdcc`, `sdasz80`, `packihx`, `makebin`) on PATH
- **TASM 3.2** (RomWBW `Tools\tasm32`) on PATH

### Pipeline

1. `tasm` → `cvtune/asm/engine.bin` (Z80 engine at ORG 0)
2. `sdcc` → C shell `.rel` objects + `engine_asm.rel` / `cpm_asm.rel`
3. Link at `--code-loc 0x0100`, `--data-loc 0x4100` with CP/M `crt0.asm` (`--no-std-crt0`)
4. `packihx` / `makebin -p -o 256` → `.com` (skip SDCC org-0 reset vectors)
5. **Splice** `engine.bin` into the image at **0x7000** (file offset `0x6F00`)

> SDCC `.incbin` crashes on this host; the splice step is the supported linkage method.

## Memory map

| Region        | Address   | Owner        |
|---------------|-----------|--------------|
| C code        | 0x0100+   | SDCC         |
| C data        | 0x4100+   | SDCC         |
| Shared state  | 0x5000    | C + engine   |
| Bulba/FCB     | 0x6000    | engine equates |
| Engine code   | 0x7000    | TASM blob (must not be cleared by HEAP_CLEAR) |
| Music buffer  | 0x8880    | `ENGINE_BASE + 0x1880` (BDOS load) |
| Stack         | `(0006h)` | `LD SP,(0006h)` in `crt0.asm` (CP/M TPA top) |

Jump-table entry points are at `ENGINE_BASE + offset` (see `cvtune/include/memmap.h`).

## Usage

Same switches as `vtune.com`:

```
cvtune [-delay] [-msx|-rc|-coleco|-eb] [-list] file[.pt3|.pt2|.mym]
```

Keys during playback: **Esc** quit, **Space** pause, **N/P** next/prev (playlist), **L** loop toggle.

## SDCC smoke test

```
cvtune\hello\Build-hello.cmd
```

(optional trivial `.com`; full player build is `Build-cvtune.cmd`.)

## Make (optional)

```
cd cvtune && make
```

Requires MSYS `make` and RomWBW `Tools` paths from the Makefile.
