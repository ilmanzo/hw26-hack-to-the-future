; FamiTone2 data for neslib's banked_music_init() / sounds_init(). Regenerate with tools/export_audio.sh.
; All music tracks sit in switchable bank 0 (BANK_AUDIO, src/banks.h): 12 KB of the 16.
; The DPCM samples must sit in the fixed region ($C000 up): the SDK's .dpcm section.
.macro track name
.section .prg_rom_0.music_\name,"a",@progbits
.globl music_\name
.include "audio/music_\name\().s"
.endm

track intro
track over
track room
track street
track room2
track boss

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
