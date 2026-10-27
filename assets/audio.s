; FamiTone2 data for neslib's banked_music_init() / sounds_init(). Regenerate with tools/export_audio.sh.
; Each track sits in a switchable 8 KB bank (.prg_rom_N): the bank numbers are the ones in src/sfx.c. Bank 1 also holds
; the street picture (tools/street.py).
; The DPCM samples must sit in the fixed region ($c000 up): the SDK's .dpcm section.
.macro track bank, name
.section .prg_rom_\bank\().music_\name,"a",@progbits
.globl music_\name
.include "audio/music_\name\().s"
.endm

track 0, intro
track 0, over
track 1, room
track 2, street
track 3, room2
track 4, boss

; <name>_dpcm_ptr is what the track's sample table adds to its sample offsets: the SDK's __dpcm_offset (where .dpcm
; starts, in 64-byte units from $c000) plus where this track's samples start in .dpcm.
.macro dpcm name
.balign 64
\name\()_dmc:
.incbin "audio/music_\name\().dmc"
.set \name\()_dpcm_ptr, __dpcm_offset + ((\name\()_dmc - dpcm_base) >> 6)
.endm

.section .dpcm,"a",@progbits
dpcm_base:
dpcm room2
dpcm boss

.section .rodata.sounds_data,"a",@progbits
.globl sounds_data
sounds_data:
  .include "audio/sfx.s"
