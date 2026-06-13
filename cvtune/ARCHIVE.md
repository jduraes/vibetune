# cvtune branch — archived (13-Jun-2026)

**Status:** Abandoned for hardware playback on SC126. **Use `vtune.com` on `master`.**

**Last build:** `v0.0.161-cvt` (13-Jun-2026)  
**Last hardware test:** SC126 / RomWBW ZPM3 — banner only, no playback; prior builds showed hangs, reboots, or spurious list mode.

## Goal (not achieved on target hardware)

Hybrid CP/M player: **SDCC C shell** (CLI, load, UI, playlist, config) + **TASM engine blob** (Bulba, WAITQ, PSG/HBIOS, TurboSound, MYM) spliced at `0x7000`, output `cvtune.com`.

Reference player: `vtune.com` on same SC126 plays `rl2wof` with timer mode, EB hardware, and clean exit.

## What was built

| Component | Location |
|-----------|----------|
| C sources | `cvtune/src/*.c`, `cvtune/include/*.h` |
| Engine blob | `cvtune/asm/engine.asm` → `engine.bin` → splice at `0x7000` |
| Asm stubs | `cvtune/asm/crt0.asm`, `engine_asm.asm`, `cpm_asm.asm` |
| Build | `Build-cvtune.cmd`, `cvtune/Makefile` |
| Binary | `cvtune.com` (tracked in git on this branch) |

### Memory map (final)

| Region | Address |
|--------|---------|
| C code | `0x0100` |
| C data | `0x4100` |
| Shared state | `0x5000` |
| Bulba/FCB heap | `0x6000` |
| Engine blob | `0x7000` |
| Music buffer | `0x8880` (`ENGINE_BASE + 0x1880`, after padded engine) |
| Stack | `LD SP,(0006h)` — CP/M TPA top in `crt0.asm` |

## Bugs found and fixes applied (chronological themes)

1. **Startup hang** — SDCC default crt0 vectors; fixed custom `crt0.asm`, `makebin -p -o 256`, `--no-std-crt0`.
2. **HEAP_CLEAR** — cleared through `0x8FFF`, wiping engine at `0x7000`; fixed stop at `ENGINE_BASE`.
3. **HEAPENDB** — `shared_init()` zeroed `HEAPENDB` after `engine_heap_init()`; fixed init order.
4. **Music buffer at `0x9000`** — above TPA on SC126; moved to `0x8880`, vtune-style heap page check.
5. **CLI high-bit** — CP/M last char `|0x80`; mask with `$7F` on parse/FCB.
6. **FCB filename** — RomWBW often relies on default FCB `$5C`; seed from `$5D`/`$65` like `vtune` `COPY_FCB_TO_ARG`.
7. **Spurious `-list`** — byte-scan past command tail into `.com` image; fixed `cmd_tail_len()` clamp (vtune `GET_CMD_TAIL_CLAMP`).
8. **Stack / reboot** — SDCC needs full TPA stack; `LD HL,(0006h); LD SP,HL` in crt0 (**not** `LD SP,#0006`).

## Still open on SC126 (why archived)

- **v0.0.161:** Banner prints once, then immediate return to CP/M — no timing line, no error, no playback.
- **Timer mode:** Engine probe from `0x7000` reported delay; `vtune` reports timer on same hardware. TPA-side `cpm_hbios_probe_timer` was tried and reverted (crash/hang).
- **Integration risk:** C shell + fixed engine splice + ZPM3 stack/CLI semantics need more soak time than available.

## Resume checklist (if revisiting)

1. Confirm `crt0` disassembly starts with `2A 06 00 F9` (load SP from `$0006`).
2. Single-file path only: `cvtune rl2wof` must **not** enter list mode; FCB must read `RL2WOF.PT3`.
3. After banner: timing line → hardware → `Playing...` (parity with `vtune rl2wof`).
4. Consider **asm CLI** or minimal C (no `strlen`/deep frames) for ZPM3.
5. Do not change root `vtversion.inc` on this branch without syncing `master` — branch uses `0.0.161-cvt` suffix.

## Build

```
Build-cvtune.cmd
```

Requires SDCC 4.5+ and RomWBW TASM on PATH (see `cvtune/README.md`).
