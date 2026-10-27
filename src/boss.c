#include <neslib.h>
#include <nesdoug.h>

#include "boss.h"
#include "game.h"
#include "geeko.h"
#include "gfx.h"
#include "hero.h"
#include "palettes.h"
#include "progress.h"
#include "sfx.h"
#include "tuning.h"

// Where the head and the eye are, in tiles. The eye is 4x4 tiles on an even row and column (one attribute block each);
// a platform at row 18 puts the tongue (about 4 px below the top of Geeko) level with it.
#define HEAD_COL      12
#define HEAD_ROW0     6
#define HEAD_ROW1     19
#define HEAD_W        8
#define EYE_COL       14
#define EYE_ROW       14

// Background tiles (tools/build_chr.py): the ring of the eye in four pieces (top row, bottom row, left and right middle),
// the shutter and the open eye (2x2 each), the head's metal.
#define TILE_EYE_RING   0xc2
#define TILE_EYE_SHUT   0xce
#define TILE_EYE_OPEN   0xd2
#define TILE_HEAD       0xd6
#define TILE_HEAD_TOP   0xd7
// Sprite tiles: the middle of the tongue and its tip, drawn pointing right (attribute 3: red and orange).
#define TILE_TONGUE     0x40
#define TILE_TONGUE_TIP 0x41

static unsigned char hp;                // hit points left
static unsigned int  open_left;         // frames the eye stays open; 0: shut
static unsigned char window_hits;       // hits in the current opening
static unsigned char tongue;            // frames of the lash left
static unsigned char wait;              // frames until the next lash may start
static unsigned char lashed;            // this lash has hit already
static unsigned char flash;             // frames of the hit flash left
static unsigned char dying;             // frames of the death flashes left
static unsigned char dead;              // they are over

static void backdrop(unsigned char white) {
    pal_col(0, white ? C_WHITE : room_bg_palette[4][0]);
}

// The 2x2 tiles in the middle of the eye, through the VRAM buffer (rendering is on).
static void eye_show(unsigned char first) {
    char row[2];

    row[0] = first;
    row[1] = first + 1;
    multi_vram_buffer_horz(row, 2, NTADR_A(EYE_COL + 1, EYE_ROW + 1));
    row[0] = first + 2;
    row[1] = first + 3;
    multi_vram_buffer_horz(row, 2, NTADR_A(EYE_COL + 1, EYE_ROW + 2));
}

void boss_load(void) {
    unsigned char r, c;

    hp = BOSS_HP;
    open_left = window_hits = tongue = wait = lashed = flash = dying = dead = 0;

    for (r = HEAD_ROW0; r <= HEAD_ROW1; ++r) {
        vram_adr(NTADR_A(HEAD_COL, r));
        vram_fill(r == HEAD_ROW0 ? TILE_HEAD_TOP : TILE_HEAD, HEAD_W);
    }
    for (r = HEAD_ROW0; r <= HEAD_ROW1; r += 2) {
        for (c = HEAD_COL; c < HEAD_COL + HEAD_W; c += 2) {
            gfx_attr_set(c, r, (r >= EYE_ROW && r < EYE_ROW + 4 && c >= EYE_COL && c < EYE_COL + 4) ? 2 : 3);
        }
    }
    gfx_block(EYE_COL, EYE_ROW, TILE_EYE_RING, 4, 1);
    gfx_block(EYE_COL, EYE_ROW + 3, TILE_EYE_RING + 4, 4, 1);
    gfx_block(EYE_COL, EYE_ROW + 1, TILE_EYE_RING + 8, 1, 2);
    gfx_block(EYE_COL + 3, EYE_ROW + 1, TILE_EYE_RING + 10, 1, 2);
    gfx_block(EYE_COL + 1, EYE_ROW + 1, TILE_EYE_SHUT, 2, 2);
}

void boss_shield_down(void) {
    open_left = BOSS_OPEN_FRAMES;
    window_hits = 0;
    eye_show(TILE_EYE_OPEN);
}

// Does the lash reach the eye? The lash is a strip TONGUE_REACH wide in front of the snout, a few px thick.
static unsigned char lash_hits_eye(void) {
    int x0 = hero_facing_left() ? (int)hero_x() + 1 - TONGUE_REACH : (int)hero_x() + 15;
    unsigned char y0 = hero_y() + 2;

    return x0 < (EYE_COL + 4) * 8 && x0 + TONGUE_REACH > EYE_COL * 8 && y0 < (EYE_ROW + 4) * 8 && y0 + 6 > EYE_ROW * 8;
}

static void shut_eye(void) {
    open_left = 0;
    eye_show(TILE_EYE_SHUT);
}

unsigned char boss_update(unsigned char pad_new, unsigned char at_terminal) {
    unsigned char shut = 0;

    if (flash && --flash == 0) backdrop(0);
    if (dying) {
        if (--dying == 0) {
            dead = 1;
            backdrop(0);
        } else {
            backdrop((dying >> 2) & 1);
        }
    }
    if (tongue) --tongue;
    if (wait) --wait;

    if (!hp) {                                    // beaten: the eye shuts and the backdrop flashes, then the gate opens
        if (!dying && !dead) {
            dying = BOSS_DEATH_FRAMES;
            shut_eye();
        }
        return 0;                                 // the terminals stay locked
    }

    if ((pad_new & PAD_B) && !at_terminal && !wait) {
        tongue = TONGUE_FRAMES;
        wait = TONGUE_WAIT_FRAMES;
        lashed = 0;
        sfx_duck();
    }
    if (tongue && !lashed && open_left && lash_hits_eye()) {
        lashed = 1;
        --hp;
        ++window_hits;
        score_add(BOSS_HIT_POINTS);
        sfx_crash();
        flash = BOSS_FLASH_FRAMES;
        backdrop(1);
        if (hp && window_hits >= BOSS_HITS_PER_WINDOW) {
            shut_eye();
            shut = 1;
        }
    }
    if (open_left && --open_left == 0) {
        eye_show(TILE_EYE_SHUT);
        shut = 1;
    }
    return shut;
}

void boss_draw(unsigned char hacking) {
    unsigned char p = TONGUE_FRAMES - tongue;       // 0 .. TONGUE_FRAMES - 1 while it lasts
    unsigned char left = hero_facing_left(), tip = p >= 3 && p < TONGUE_FRAMES - 3;
    unsigned char y = hero_y() + 1 - hero_lift(hacking);
    int x = left ? (int)hero_x() + 1 - 8 : (int)hero_x() + 15;

    if (!tongue || geeko_hidden()) return;          // it blinks out with him after a hit
    if (x >= 0 && x < 248) oam_spr(x, y, TILE_TONGUE, left ? 0x43 : 3);
    x += left ? -8 : 8;
    if (tip && x >= 0 && x < 248) oam_spr(x, y, TILE_TONGUE_TIP, left ? 0x43 : 3);
}

unsigned char boss_foes(void) {
    if (!hp) return 0;
    return hp > 2 * BOSS_HP / 3 ? 0x03 : hp > BOSS_HP / 3 ? 0x0b : 0x0f;   // two flame jets; + the floor flames; + the drone
}

unsigned char boss_hp(void) { return hp; }
unsigned char boss_defeated(void) { return dead; }
