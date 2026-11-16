.section .chr_rom,"a",@progbits
.incbin "graphics.chr"
.incbin "title.chr"           ; 1 KB units 8-9: the title picture (tools/title_art.py)
.fill 6144                    ; the CHR ROM is 16 KB
