#pragma clang section text=".prg_rom_2.text" rodata=".prg_rom_2.rodata"   // BANK_ROOM, see banks.h

#include <neslib.h>
#include <nesdoug.h>

#include "boss.h"
#include "game.h"
#include "geeko.h"
#include "gfx.h"
#include "hud.h"
#include "room_geeko.h"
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
#define EYE_SIZE      4     // tiles, each way
#define EYE_INNER     2     // the shutter or the open eye in the middle: 2x2 tiles
#define PAL_EYE       2     // attribute palettes: the eye (red and orange), the rest of the head
#define PAL_HEAD      3

// Background tiles (tools/build_chr.py): the ring of the eye in four pieces (top row, bottom row, left and right middle),
// the shutter and the open eye (2x2 each), the head's metal and the cracks a hit leaves on it.
#define TILE_EYE_RING   0xc2
#define TILE_EYE_RING_BOTTOM  (TILE_EYE_RING + 4)
#define TILE_EYE_RING_LEFT    (TILE_EYE_RING + 8)
#define TILE_EYE_RING_RIGHT   (TILE_EYE_RING + 10)
#define TILE_EYE_SHUT   0xce
#define TILE_EYE_OPEN   0xd2
#define TILE_HEAD       0xd6
#define TILE_HEAD_TOP   0xd7
#define TILE_CRACK      0xa6
#define TILE_CRACK_HEAVY 0xa7

// The head cracks a little more with every hit point: one spot per hit, scattered so the damage looks random (rooms
// use no random numbers, and the tests need fixed spots). Rows 7..19: not the lit top edge (row 6), not the eye
// (columns 14..17, rows 14..17). Hits 1..4 chip a panel (0xA6), the rest split it (0xA7): the damage deepens.
#define CRACK_HEAVY_FROM 5
static const unsigned char crack_spot[][2] = {
    {12, 8}, {18, 7}, {15, 11}, {19, 12}, {13, 10}, {17, 18}, {12, 15}, {19, 19}, {14, 19}
};
_Static_assert(sizeof crack_spot / sizeof crack_spot[0] == BOSS_HP, "one crack spot per hit point");
// The tongue: it leaves the snout at these x offsets from Geeko (right, left), 1 px below his top; its hitbox is TONGUE_BOX_H
// high, TONGUE_BOX_DY below his top. The tip is drawn while the lash is out, not in its first and last TONGUE_EDGE_FRAMES.
#define SNOUT_RIGHT_DX  15
#define SNOUT_LEFT_DX   1
#define TONGUE_DY       1
#define TONGUE_BOX_DY   2
#define TONGUE_BOX_H    6
#define TONGUE_EDGE_FRAMES 3
#define TONGUE_ATTR     3                          // palette 3: one colour, the red
#define TONGUE_ATTR_L   (TONGUE_ATTR | OAM_FLIP_H)
#define DEATH_FLASH_SHIFT 3                        // the backdrop flashes every 8 frames during the overload

// The overload (boss beaten, BOSS_OVERLOAD_FRAMES): three cracks spread over the eye's ring, one per third of it.
static const unsigned char eye_crack[][2] = {
    {EYE_COL, EYE_ROW + 1}, {EYE_COL + EYE_SIZE - 1, EYE_ROW + EYE_INNER}, {EYE_COL + EYE_INNER, EYE_ROW + EYE_SIZE - 1}
};

// Which of the room's foes are on, by bit: 0-1 the flame jets, 3 the floor flames, 2 the drone (the order of the foes in
// assets/rooms.txt, row by row: jet, jet, drone, flames).
#define FOES_JETS          0x03
#define FOES_JETS_FLAMES   0x0b
#define FOES_ALL           0x0f
#define BOSS_ONE_THIRD     (BOSS_HP / 3)
#define BOSS_TWO_THIRDS    (2 * BOSS_HP / 3)

// Sprite tiles: the middle of the tongue and its tip, drawn pointing right (attribute 3: one colour, 2 px thick).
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
static unsigned char cracks_shown;      // hit points whose crack is on the head

static void backdrop(unsigned char white) {
    pal_col(0, white ? C_WHITE : room_bg_palette[BOSS_EPOCH][0]);
}

// The 2x2 tiles in the middle of the eye, through the VRAM buffer (rendering is on).
static void eye_show(unsigned char first) {
    gfx_block_queued(EYE_COL + 1, EYE_ROW + 1, first, EYE_INNER, EYE_INNER);
}

void boss_load(void) {
    unsigned char r, c;

    hp = BOSS_HP;
    open_left = window_hits = tongue = wait = lashed = flash = dying = dead = cracks_shown = 0;

    for (r = HEAD_ROW0; r <= HEAD_ROW1; ++r) {
        vram_adr(NTADR_A(HEAD_COL, r));
        vram_fill(r == HEAD_ROW0 ? TILE_HEAD_TOP : TILE_HEAD, HEAD_W);
    }
    for (r = HEAD_ROW0; r <= HEAD_ROW1; r += 2) {
        for (c = HEAD_COL; c < HEAD_COL + HEAD_W; c += 2) {
            gfx_attr_set(c, r, (r >= EYE_ROW && r < EYE_ROW + EYE_SIZE && c >= EYE_COL && c < EYE_COL + EYE_SIZE) ? PAL_EYE : PAL_HEAD);
        }
    }
    gfx_block(EYE_COL, EYE_ROW, TILE_EYE_RING, EYE_SIZE, 1);
    gfx_block(EYE_COL, EYE_ROW + EYE_SIZE - 1, TILE_EYE_RING_BOTTOM, EYE_SIZE, 1);
    gfx_block(EYE_COL, EYE_ROW + 1, TILE_EYE_RING_LEFT, 1, EYE_INNER);
    gfx_block(EYE_COL + EYE_SIZE - 1, EYE_ROW + 1, TILE_EYE_RING_RIGHT, 1, EYE_INNER);
    gfx_block(EYE_COL + 1, EYE_ROW + 1, TILE_EYE_SHUT, EYE_INNER, EYE_INNER);
}

void boss_shield_down(void) {
    open_left = BOSS_OPEN_FRAMES;
    window_hits = 0;
    eye_show(TILE_EYE_OPEN);
}

// Does the lash reach the eye? The lash is a strip TONGUE_REACH wide in front of the snout, a few px thick.
static unsigned char lash_hits_eye(void) {
    int x0 = room_geeko_facing_left() ? (int)room_geeko_x() + SNOUT_LEFT_DX - TONGUE_REACH : (int)room_geeko_x() + SNOUT_RIGHT_DX;
    unsigned char y0 = room_geeko_y() + TONGUE_BOX_DY;

    return x0 < (EYE_COL + EYE_SIZE) * TILE_PX && x0 + TONGUE_REACH > EYE_COL * TILE_PX &&
           y0 < (EYE_ROW + EYE_SIZE) * TILE_PX && y0 + TONGUE_BOX_H > EYE_ROW * TILE_PX;
}

static void shut_eye(void) {
    open_left = 0;
    eye_show(TILE_EYE_SHUT);
}

unsigned char boss_update(unsigned char pad_new, unsigned char at_terminal) {
    unsigned char shut = 0;

    if (flash && --flash == 0) {                 // the hit's flash is over: now the crack it left
        backdrop(0);
        while (cracks_shown < BOSS_HP - hp) {
            unsigned char i = cracks_shown++;
            one_vram_buffer(i + 1 < CRACK_HEAVY_FROM ? TILE_CRACK : TILE_CRACK_HEAVY,
                            NTADR_A(crack_spot[i][0], crack_spot[i][1]));
        }
    }
    if (dying) {
        unsigned char elapsed = BOSS_OVERLOAD_FRAMES - dying;

        if (--dying == 0) {
            dead = 1;
            backdrop(0);
        } else {
            backdrop((dying >> DEATH_FLASH_SHIFT) & 1);
            if (elapsed == 0 || elapsed == BOSS_OVERLOAD_FRAMES / 3 || elapsed == 2 * BOSS_OVERLOAD_FRAMES / 3) {
                unsigned char i = elapsed == 0 ? 0 : elapsed == BOSS_OVERLOAD_FRAMES / 3 ? 1 : 2;
                one_vram_buffer(TILE_CRACK_HEAVY, NTADR_A(eye_crack[i][0], eye_crack[i][1]));
            }
        }
    }
    if (tongue) --tongue;
    if (wait) --wait;

    if (!hp) {                                    // beaten: the eye shuts and the backdrop flashes, then the gate opens
        if (!dying && !dead) {
            dying = BOSS_OVERLOAD_FRAMES;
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
        shut_eye();
        shut = 1;
    }
    return shut;
}

void boss_draw(unsigned char hacking) {
    unsigned char p = TONGUE_FRAMES - tongue;       // 0 .. TONGUE_FRAMES - 1 while it lasts
    unsigned char left = room_geeko_facing_left(), tip = p >= TONGUE_EDGE_FRAMES && p < TONGUE_FRAMES - TONGUE_EDGE_FRAMES;
    unsigned char y = room_geeko_y() + TONGUE_DY - geeko_lift(&room_geeko, hacking);
    int x = left ? (int)room_geeko_x() + SNOUT_LEFT_DX - TILE_PX : (int)room_geeko_x() + SNOUT_RIGHT_DX;

    if (dying) hud_split_sprite();                  // the overload shakes the room below the HUD (hud_scroll_room())
    if (!tongue || geeko_hidden()) return;          // it blinks out with him after a hit
    if (x >= 0 && x < SCREEN_W - TILE_PX) oam_spr(x, y, TILE_TONGUE, left ? TONGUE_ATTR_L : TONGUE_ATTR);
    x += left ? -TILE_PX : TILE_PX;
    if (tip && x >= 0 && x < SCREEN_W - TILE_PX) oam_spr(x, y, TILE_TONGUE_TIP, left ? TONGUE_ATTR_L : TONGUE_ATTR);
}

unsigned char boss_foes(void) {
    if (!hp) return 0;
    return hp > BOSS_TWO_THIRDS ? FOES_JETS : hp > BOSS_ONE_THIRD ? FOES_JETS_FLAMES : FOES_ALL;
}

unsigned char boss_hp(void) { return hp; }
unsigned char boss_defeated(void) { return dead; }
unsigned char boss_overload(void) { return dying; }   // frames of the overload left (room shake, hud split)
