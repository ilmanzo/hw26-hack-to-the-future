#pragma clang section text=".prg_rom_1.text" rodata=".prg_rom_1.rodata"

#include <neslib.h>
#include <nesdoug.h>
#include <mapper.h>

#include "banks.h"
#include "gfx.h"

#define PPU_DATA           (*(volatile unsigned char *)0x2007)
#define PAGE               256
#define CHR_PAGES          32         // graphics.chr is 8 KB: background tiles 0x00-0xFF at $0000, sprites at $1000
#define BG_LO_PAGES        8          // background tiles 0x00-0x7F: the font and the like
#define TITLE_CHR_ADDR     0x0800     // background tiles 0x80-0xFF
#define TITLE_CHR_PAGES    8

extern const unsigned char graphics_chr[], title_chr[];

// Straight to the PPU, 14 cycles a byte: neslib's vram_write() takes twice that, a third of a second at boot.
static void copy_to_ppu(const unsigned char *src, unsigned char pages) {
    do {
        unsigned char i = 0;
        do PPU_DATA = src[i]; while (++i);
        src += PAGE;
    } while (--pages);
}

// CHR-RAM bank 0: the game's tiles. Bank 1: the font and the like with the title
// picture on background tiles 0x80-0xFF, for the title and game over screens; they show no sprites (render_clear()).
// Switching later is one register write (gfx_screen_off(), screens.c). Rendering must be off.
BANK_FN void chr_load_b(void) {
    set_chr_bank(CHR_BANK_GAME);
    vram_adr(0);
    copy_to_ppu(graphics_chr, CHR_PAGES);
    set_chr_bank(CHR_BANK_TITLE);
    vram_adr(0);
    copy_to_ppu(graphics_chr, BG_LO_PAGES);
    vram_adr(TITLE_CHR_ADDR);
    copy_to_ppu(title_chr, TITLE_CHR_PAGES);
    set_chr_bank(CHR_BANK_GAME);
}

#pragma clang section text="" rodata=""

void chr_load(void) { IN_BANK(BANK_CHR, chr_load_b()); }
