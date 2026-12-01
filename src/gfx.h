#ifndef GFX_H
#define GFX_H

// PPU drawing helpers shared by the room, the time map and the cards. Rendering must be off.

#define ATTR_TABLE_A       0x23c0   // the attribute table of nametable A ...
#define ATTR_BYTES         64       // ... one byte per 4x4 tiles (8 per row), a palette (2 bits) per 2x2 tiles in it

// vram_write() of a string literal, its length counted by the compiler (not by hand).
#define VRAM_TEXT(s)       vram_write((s), sizeof(s) - 1)

// A string literal at tile (x, y) of nametable A. Rendering must be off.
#define TEXT_AT(x, y, s)   do { vram_adr(NTADR_A(x, y)); VRAM_TEXT(s); } while (0)

// The same, in background sub-palette pal (0-3). The attribute is buffered until gfx_attr_flush().
#define TEXT_AT_PAL(x, y, s, pal) do { \
        TEXT_AT(x, y, s); \
        gfx_attr_text((x), (y), sizeof(s) - 1, (pal)); \
    } while (0)

// Turn rendering off before drawing a whole screen. Writes still queued in the VRAM buffer (the HUD
// numbers of the last frame) are flushed first, so they cannot land on top of the new screen later.
// It also puts back the game's background tiles 0x80-0xFF, which the title replaces with its picture.
void gfx_screen_off(void);

// The MMC3 CHR bank registers of background tiles 0x80-0xBF and 0xC0-0xFF (A12 inverted: 1 KB banks), and the
// 1 KB units of graphics.chr they hold during the game.
#define GFX_CHR_REG_BG_HI  4
#define GFX_CHR_UNIT_BG_HI 2

// Blank the nametable from tile row first_row down (rows below 3 leave the HUD alone) and the whole
// attribute table: palette 0 everywhere. Starts a fresh attribute buffer.
void gfx_wipe(unsigned char first_row);

// A w x h block of tiles first, first+1, ... (row-major) with its top-left at (col, row).
void gfx_block(unsigned char col, unsigned char row, unsigned char first, unsigned char w, unsigned char h);

// The same block through the VRAM buffer: for a screen that is on (the NMI flushes it). w at most GFX_QUEUED_W_MAX.
#define GFX_QUEUED_W_MAX   4
void gfx_block_queued(unsigned char col, unsigned char row, unsigned char first, unsigned char w, unsigned char h);
// Give the 2x2 tile area containing (col, row) palette pal. Buffered until gfx_attr_flush().
void gfx_attr_set(unsigned char col, unsigned char row, unsigned char pal);
// The same for every column of a run of len tiles at (col, row): the attribute of a line of text.
void gfx_attr_text(unsigned char col, unsigned char row, unsigned char len, unsigned char pal);

// Write the buffered attribute table to the PPU.
void gfx_attr_flush(void);

#endif // GFX_H
