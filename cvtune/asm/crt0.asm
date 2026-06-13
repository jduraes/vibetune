; CP/M .com startup (replaces SDCC generic crt0: no org-0 vectors, valid SP, BDOS exit).
	.module crt0
	.optsdcc -mz80 sdcccall(1)
	.globl _main
	.globl l__DATA
	.globl s__DATA
	.globl l__INITIALIZER
	.globl s__INITIALIZED
	.globl s__INITIALIZER

	.area _CODE
	.globl start
start::
	; SDCC needs a generous stack; CP/M passes TPA top at $0006.
	ld	hl, (#0x0006)
	ld	sp, hl
	call	gsinit
	call	_main
	ld	c, #0
	jp	0x0005

	.area	_HOME
	.area	_INITIALIZER
	.area	_GSINIT
gsinit::
	ld	bc, #l__DATA
	ld	a, b
	or	a, c
	jr	Z, gsinit_idata
	ld	hl, #s__DATA
	ld	(hl), #0
	dec	bc
	ld	a, b
	or	a, c
	jr	Z, gsinit_idata
	ld	d, h
	ld	e, l
	inc	de
	ldir
gsinit_idata:
	ld	bc, #l__INITIALIZER
	ld	a, b
	or	a, c
	jr	Z, gsinit_done
	ld	de, #s__INITIALIZED
	ld	hl, #s__INITIALIZER
	ldir
gsinit_done:

	.area	_GSFINAL
	ret

	.area	_DATA
	.area	_INITIALIZED
	.area	_BSEG
	.area	_BSS
	.area	_HEAP
