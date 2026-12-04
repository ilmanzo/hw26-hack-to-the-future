#pragma clang section text=".prg_rom_2.text" rodata=".prg_rom_2.rodata"   // BANK_SCREENS, see banks.h

#include <neslib.h>
#include <nesdoug.h>
#include <mapper.h>

#include "banks.h"
#include "gfx.h"
#include "hud.h"
#include "map.h"
#include "palettes.h"
#include "sprites.h"
#include "tuning.h"

// Background tiles (pattern table 0, see tools/build_chr.py)
#define TILE_PATH        0xa4
#define TILE_NODE_WAIT   0xa8    // 2x2 each
#define TILE_NODE_DONE   0xac
#define TILE_NODE_BOSS   0xb0

#define NODES            5
#define NODE_ROW         10      // top row of the 2x2 nodes (even, for the palette)
#define MAP_ACCENT       3       // screen_bg_palette: yellow ink for the title, the years and the stop

static const unsigned char node_col[NODES] = { 4, 10, 16, 22, 28 };   // left column (even)
static const char years[NODES][4] = { {'1','9','9','0'}, {'2','0','0','0'}, {'2','0','1','0'},
                                      {'2','0','2','0'}, {'2','0','5','4'} };
// Captions, centred in 15 characters so a new one overwrites the old (cols 8-22).
static const char names[NODES][15] = { "   UNIX LABS   ", " DOT-COM FARM  ", "CLOUD CLEANROOM", "    AI EDGE    ",
                                       " BLACKBOX CORP " };

static unsigned char shown;      // the era the map shows now

// First tile of node i's 2x2 icon when era `epoch` is the next stop.
static unsigned char node_tile(unsigned char i, unsigned char epoch) {
    return i == NODES - 1 ? TILE_NODE_BOSS : i < epoch ? TILE_NODE_DONE : TILE_NODE_WAIT;
}

BANK_FN void map_show_b(unsigned char epoch) {
    unsigned char i;

    gfx_screen_off();
    pal_bg(screen_bg_palette);

    gfx_wipe(3);                         // the HUD rows stay

    TEXT_AT_PAL(12, 5, "TIME MAP", MAP_ACCENT);

    for (i = 0; i < NODES; ++i) {
        unsigned char col = node_col[i];
        if (i + 1 < NODES) {             // the path to the next node
            vram_adr(NTADR_A(col + 2, NODE_ROW + 1));
            vram_fill(TILE_PATH, node_col[i + 1] - col - 2);
        }
        gfx_block(col, NODE_ROW, node_tile(i, epoch), 2, 2);
        gfx_attr_set(col, NODE_ROW, i == NODES - 1 ? 2 : 1);
        vram_adr(NTADR_A(col - 1, NODE_ROW + 3));
        vram_write(years[i], sizeof years[i]);
        gfx_attr_text(col - 1, NODE_ROW + 3, sizeof years[i], MAP_ACCENT);
    }

    TEXT_AT(11, 17, "NEXT STOP");
    vram_adr(NTADR_A(8, 19));
    vram_write(names[epoch], sizeof names[epoch]);
    gfx_attr_text(8, 19, sizeof names[epoch], MAP_ACCENT);
    TEXT_AT_PAL(10, 24, "PRESS A TO GO", MAP_ACCENT);
    if (level_select) {
        TEXT_AT(4, 26, "LEFT/RIGHT: PICK A LEVEL");
        TEXT_AT(5, 27, "A: RACE    SELECT: ROOM");
    }
    shown = epoch;

    gfx_attr_flush();

    hud_draw_static(HUD_RACE);
    ppu_on_all();
}

BANK_FN void map_select_b(unsigned char epoch) {
    unsigned char i, t;

    for (i = 0; i < NODES; ++i) {
        t = node_tile(i, epoch);
        if (t != node_tile(i, shown)) gfx_block_queued(node_col[i], NODE_ROW, t, 2, 2);   // only the node that changed colour
    }
    multi_vram_buffer_horz(names[epoch], sizeof names[epoch], NTADR_A(8, 19));
    shown = epoch;
}

BANK_FN void map_draw_geeko_b(unsigned char epoch, unsigned char timer) {
    if ((timer >> 3) & 1) return;        // blink: 8 frames on, 8 off
    oam_meta_spr(node_col[epoch] * 8, NODE_ROW * 8 - 20, GeekoRide);
}

#pragma clang section text="" rodata=""

void map_show(unsigned char epoch) { IN_BANK(BANK_SCREENS, map_show_b(epoch)); }
void map_select(unsigned char epoch) { IN_BANK(BANK_SCREENS, map_select_b(epoch)); }
void map_draw_geeko(unsigned char epoch, unsigned char timer) { IN_BANK(BANK_SCREENS, map_draw_geeko_b(epoch, timer)); }
