#include <neslib.h>
#include <nesdoug.h>
#include <mapper.h>

#include "game.h"
#include "gfx.h"

#define ATTR_COLS          8    // attribute bytes per row of the table
#define ATTR_BLOCK_SHIFT   2    // a byte covers 4x4 tiles
#define ATTR_BOTTOM_SHIFT  4    // bit of the bottom half of the byte (the top half is at 0) ...
#define ATTR_RIGHT_SHIFT   2    // ... and of the right half of each
#define ATTR_PAL_MASK      3

static unsigned char attr[ATTR_BYTES];    // the attribute table of nametable A

void gfx_screen_off(void) {
    ppu_off();
    flush_vram_update2();
    set_chr_bank(GFX_CHR_REG_BG_HI, GFX_CHR_UNIT_BG_HI);
    set_chr_bank(GFX_CHR_REG_BG_HI + 1, GFX_CHR_UNIT_BG_HI + 1);
}

void gfx_wipe(unsigned char first_row) {
    unsigned char i;

    vram_adr(NTADR_A(0, first_row));
    vram_fill(0, (NT_ROWS - first_row) * NT_COLS);
    for (i = 0; i < ATTR_BYTES; ++i) attr[i] = 0;
    gfx_attr_flush();
}

void gfx_block(unsigned char col, unsigned char row, unsigned char first, unsigned char w, unsigned char h) {
    unsigned char x, y;

    for (y = 0; y < h; ++y) {
        vram_adr(NTADR_A(col, row + y));
        for (x = 0; x < w; ++x) vram_put(first++);
    }
}

void gfx_block_queued(unsigned char col, unsigned char row, unsigned char first, unsigned char w, unsigned char h) {
    char tiles[GFX_QUEUED_W_MAX];     // multi_vram_buffer_horz() copies it: one row buffer serves every row
    unsigned char x, y;

    for (y = 0; y < h; ++y) {
        for (x = 0; x < w; ++x) tiles[x] = first++;
        multi_vram_buffer_horz(tiles, w, NTADR_A(col, row + y));
    }
}

void gfx_attr_set(unsigned char col, unsigned char row, unsigned char pal) {
    unsigned char i = (row >> ATTR_BLOCK_SHIFT) * ATTR_COLS + (col >> ATTR_BLOCK_SHIFT);
    unsigned char shift = ((row >> 1) & 1) * ATTR_BOTTOM_SHIFT + ((col >> 1) & 1) * ATTR_RIGHT_SHIFT;

    attr[i] = (attr[i] & ~(ATTR_PAL_MASK << shift)) | (pal << shift);
}

void gfx_attr_text(unsigned char col, unsigned char row, unsigned char len, unsigned char pal) {
    unsigned char i;

    for (i = 0; i < len; ++i) gfx_attr_set(col + i, row, pal);
}

void gfx_attr_flush(void) {
    vram_adr(ATTR_TABLE_A);
    vram_write(attr, ATTR_BYTES);
}
