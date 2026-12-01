; The pattern tables, copied into CHR-RAM at boot by src/chr.c. They share a switchable bank with that code.
.section .prg_rom_1.rodata,"a",@progbits

.globl graphics_chr
graphics_chr:
    .incbin "graphics.chr"        ; 8 KB: tools/build_chr.py

.globl title_chr
title_chr:
    .incbin "title.chr"           ; 2 KB: the title picture's tiles 0x80-0xFF (tools/title_art.py)
