#pragma clang section text=".prg_rom_2.text" rodata=".prg_rom_2.rodata"   // BANK_ROOM, see banks.h

#include <neslib.h>
#include <nesdoug.h>
#include <mapper.h>

#include "banks.h"
#include "game.h"
#include "boss.h"
#include "gfx.h"
#include "room_geeko.h"
#include "hud.h"
#include "palettes.h"
#include "progress.h"
#include "room.h"
#include "rooms.h"
#include "sfx.h"
#include "sprites.h"
#include "tuning.h"

// Background tiles (pattern table 0, see tools/build_chr.py)
#define TILE_BAR         0x01    // 0x01..0x09: progress bar, 0..8 pixels filled
// Terminals: 2x2 tiles per state, the tiles of the hacked one are 4 after the waiting one; one look per era (1990 CRT, 2000
// tower PC, 2010 laptop, 2020 glass screen, which the boss shares), see tools/build_chr.py.
#define ERA_2020         3    // the boss room has the terminals of 2020
static const unsigned char term_tile[ERA_2020 + 1] = { 0x90, 0xd8, 0xe3, 0xeb };
#define TILE_GATE_SHUT   0x98    // 2x3
#define TILE_GATE_OPEN   0x9e
#define TILE_SOLID_TOP   0xc0
#define TILE_SOLID_BODY  0xc1
// The background tiles of the laser and the sparks (tools/build_chr.py): the laser's emitter at each end and its beam, the
// sparks under the machine, the 2x2 machine. The boss room has a firewall instead (vents, flames, a burner) in the same
// places; the sparks are palette 3 (grey, blue, white), its flames palette 2 (red, orange).
static const unsigned char skins[2][4] = { { 0xf8, 0xf9, 0xfa, 0xfb }, { 0xa5, 0xff, 0xf7, 0xf3 } };
#define SKIN_EMITTER     0
#define SKIN_BEAM        1
#define SKIN_SPARK       2
#define SKIN_MACHINE     3

#define MAX_TERMS        6
#define MAX_FOES         4
#define EPOCHS           (BOSS_EPOCH + 1)
_Static_assert(N_ROOMS == EPOCHS, "assets/rooms.txt: one playable room (with a gate) per era, in order");
#define FOE_TYPES        10                // the FOE_* ids of assets/rooms.h, 0 unused

// Attribute palettes of the room's tiles (src/palettes.h): terminals, gate and the laser or flames (red, orange),
// the sparks and the machine over them.
#define PAL_TERM         1
#define PAL_RED          2
#define PAL_SPARK        3

// Terminals: 2x2 tiles, the hacked picture is TERM_DONE_OFFSET tiles on from the waiting one; the progress bar over it
// has BAR_TILES tiles of TILE_PX px; a terminal's hack zone is its two columns plus HACK_ZONE_MARGIN each side; the
// beep sounds every HACK_BEEP_MASK + 1 frames of hacking.
#define TERM_SIZE        2
#define TERM_DONE_OFFSET 4
#define BAR_TILES        4
#define BAR_MAX          (BAR_TILES * TILE_PX)
#define HACK_ZONE_MARGIN 1
#define HACK_BEEP_MASK   7
#define GATE_ROWS        3
#define GATE_OPEN_COLS   2    // the open gate's picture is 2x3 tiles

// Foes: the first one starts at FOE_START_FRAME of its cycle and each next FOE_STAGGER_FRAMES later (patrols bob a third
// of a cycle after the one before); a laser or the sparks blink on bit FOE_BLINK_BIT of the frame; the foe hitboxes are
// inside their 16x16 sprites.
#define FOE_START_FRAME    60
#define FOE_STAGGER_FRAMES 40
#define FOE_PHASE_STEP     85
#define FOE_BLINK_BIT      2
#define FOES_ALL_ON        0xff
#define FOE_BOX_X          2
#define FOE_BOX_Y          2
#define FOE_BOX_W          12
#define FOE_BOX_H          12
#define LASER_BOX_Y        2
#define LASER_BOX_H        4
#define LASER_EMITTERS     2
#define CEILING_SHADOW_DY  10   // the shadow of a ceiling tile is drawn this far below the top y of its landing

static const unsigned char hack_frames_by_epoch[EPOCHS] = { HACK_FRAMES_1990, HACK_FRAMES_2000, HACK_FRAMES_2010,
                                                       HACK_FRAMES_2020, HACK_FRAMES_BOSS };

static const struct RoomDef *room;
#define SOLID_SHIFT      3                     // the solid tiles as one bit each, 1 << SOLID_SHIFT columns per byte
#define SOLID_BYTES      (NT_COLS >> SOLID_SHIFT)
static unsigned char solid[NT_ROWS][SOLID_BYTES];
static const unsigned char col_bit[8] = { 1, 2, 4, 8, 16, 32, 64, 128 };
static unsigned char hack_frames;
static unsigned char term_prog[MAX_TERMS];     // frames held so far
static unsigned char term_done[MAX_TERMS];
static unsigned char term_fill[MAX_TERMS];     // bar pixels drawn (0..32)
static unsigned char n_hacked;
static unsigned char hacking;
static unsigned char gate_open;
static unsigned char finished;
static unsigned char hit_taken;
static unsigned char term_idle;                // the first tile of this era's waiting terminal
static const unsigned char *skin;              // skins[boss]
static unsigned char boss;                     // this is the boss room (era 4): boss.c adds its rules
static unsigned char foe_mask;                 // bit i: foe i is active (the boss turns them on as it loses hit points)

// How a foe moves, by type (the FOE_* ids 1..9 of assets/rooms.h: drone, bug, popup, ceiling tile, laser, sparking
// machine, padlock, hook, bot; index 0 is unused).
#define MOVE_PATROL      0       // walks between the two ends of its path at foe_speed (8.8 px per frame)
#define MOVE_HOVER       1       // bobs up and down by foe_amp px around its start row (a 128-frame cycle; consecutive hovers move in opposite phase)
#define MOVE_FALL        2       // a shadow for CEILING_SHADOW_FRAMES, then falls from its start row to the first solid below
#define MOVE_LASER       3       // a beam across its columns, drawn on the background
#define MOVE_SPARK       4       // a machine on the ceiling and a column of sparks under it, on the background
static const unsigned char foe_move[FOE_TYPES] = { 0, MOVE_PATROL, MOVE_PATROL, MOVE_HOVER, MOVE_FALL, MOVE_LASER,
                                            MOVE_SPARK, MOVE_PATROL, MOVE_HOVER, MOVE_PATROL };
static const unsigned char foe_speed[FOE_TYPES] = { 0, ROOM_SLOW_SPEED, ROOM_FAST_SPEED, 0, 0, 0, 0, ROOM_SLOW_SPEED, 0,
                                             ROOM_BOT_SPEED };
static const unsigned char foe_amp[FOE_TYPES] = { 0, ROOM_DRONE_BOB_PX, 0, ROOM_POPUP_PX, 0, 0, 0, 0, ROOM_HOOK_PX, 0 };
static const unsigned char *const foe_sprite[FOE_TYPES] = { 0, SprDrone, SprBug, SprPopup, SprCeiling, 0, 0, SprPadlock,
                                                     SprHook, SprBot };

// Foes: position 8.8 (only a patrol moves it), the start row in pixels, patrol limits, direction, the width of
// a laser in pixels, where a falling ceiling tile lands (its top y) or the sparks end (the floor's y), the frame of its
// cycle, and whether its laser or sparks are drawn on the background now.
static unsigned char foe_type[MAX_FOES];
static unsigned int foe_x[MAX_FOES];
static unsigned char foe_y[MAX_FOES];
static unsigned int foe_min[MAX_FOES], foe_max[MAX_FOES];
static signed char foe_dir[MAX_FOES];
static unsigned char foe_w[MAX_FOES];
static unsigned char foe_land[MAX_FOES];
static unsigned char foe_cnt[MAX_FOES];
static unsigned char foe_shown[MAX_FOES];
static unsigned char foe_tick;

// Top y of a foe that patrols (a drone bobs up from its row, each one a third of a cycle after the one
// before), hovers (consecutive hovers move in opposite phase) or hops (the bug).
static unsigned char foe_top(unsigned char i) {
    unsigned char t = foe_type[i];
    unsigned char offset = (foe_move[t] == MOVE_HOVER) ? (unsigned char)(i << 7) : (unsigned char)(i * FOE_PHASE_STEP);
    unsigned char phase = (unsigned char)((foe_tick << 1) + offset);

    if (t == FOE_BUG) return foe_y[i] - bug_hop((unsigned char)(foe_tick + i * FOE_PHASE_STEP));
    if (foe_move[t] == MOVE_HOVER) return foe_y[i] - foe_amp[t] + tri_wave(phase, foe_amp[t] * 2);
    return foe_y[i] - tri_wave(phase, foe_amp[t]);
}

// A falling ceiling tile: its top y in the cycle, and whether it is in the air (it lands, and is gone, at foe_land).
static unsigned int ceiling_top(unsigned char i) {
    return foe_y[i] + (unsigned int)(foe_cnt[i] - CEILING_SHADOW_FRAMES) * CEILING_FALL_PX;
}

static unsigned char ceiling_falling(unsigned char i) {
    return foe_cnt[i] >= CEILING_SHADOW_FRAMES && ceiling_top(i) < foe_land[i];
}

unsigned char room_solid(unsigned char x, unsigned char y) {
    unsigned char r = y >> TILE_SHIFT;

    return r < NT_ROWS && (solid[r][x >> (TILE_SHIFT + SOLID_SHIFT)] & col_bit[(x >> TILE_SHIFT) & 7]) != 0;
}

// The rectangles of the room as bits, so that the probes of room_geeko.c cost one lookup instead of a scan of every rectangle.
static void solid_build(void) {
    unsigned char i, r, c;

    for (r = 0; r < NT_ROWS; ++r) {
        for (c = 0; c < SOLID_BYTES; ++c) solid[r][c] = 0;
    }
    for (i = 0; i < room->n_rects; ++i) {
        const struct Rect *q = &room->rects[i];
        for (r = q->r0; r <= q->r1 && r < NT_ROWS; ++r) {
            for (c = q->c0; c <= q->c1; ++c) solid[r][c >> SOLID_SHIFT] |= col_bit[c & 7];
        }
    }
}

// The first row at or below `row` with a solid tile under the 2 tile wide column that starts at `col`.
static unsigned char land_row(unsigned char col, unsigned char row) {
    for (; row < NT_ROWS; ++row) {
        if (room_solid(col << TILE_SHIFT, row << TILE_SHIFT) || room_solid((col + 1) << TILE_SHIFT, row << TILE_SHIFT)) return row;
    }
    return NT_ROWS;
}

// A ceiling tile aims at Geeko when its shadow appears: the tile column under him, kept in the room. It falls
// where it aimed, so moving away after the 30-frame shadow (CEILING_SHADOW_FRAMES) is safe. It never aims while
// he hacks, because hacking pins him in place until the bar fills: it waits in the ceiling until he lets go.
static void ceiling_aim(unsigned char i) {
    unsigned char col = (room_geeko_x() & TILE_MASK) >> TILE_SHIFT;

    if (col > NT_COLS - (SPRITE_PX >> TILE_SHIFT)) col = NT_COLS - (SPRITE_PX >> TILE_SHIFT);
    foe_x[i] = (unsigned int)col << (TILE_SHIFT + 8);
    foe_land[i] = land_row(col, (foe_y[i] >> TILE_SHIFT) + 2) * TILE_PX - SPRITE_PX;
}

static unsigned char term_row(unsigned char i) { return room->terms[i * 2]; }       // the tile row of the surface it stands on
static unsigned char term_col(unsigned char i) { return room->terms[i * 2 + 1]; }   // its left tile column

static void load(unsigned char id) {
    unsigned char i, x, y;

    room = &room_defs[id];                    // era 4 is the boss
    boss = id >= BOSS_EPOCH;
    term_idle = term_tile[boss ? ERA_2020 : id];
    skin = skins[boss];
    hack_frames = hack_frames_by_epoch[id];
    n_hacked = hacking = gate_open = finished = 0;
    hit_taken = 0;
    foe_tick = 0;
    progress_room_start();
    solid_build();

    gfx_screen_off();
    pal_bg(room_bg_palette[id]);

    gfx_wipe(0);

    for (i = 0; i < room->n_rects; ++i) {
        const struct Rect *q = &room->rects[i];
        for (y = q->r0; y <= q->r1; ++y) {
            vram_adr(NTADR_A(q->c0, y));
            for (x = q->c0; x <= q->c1; ++x) {      // the lit edge is where nothing solid is above (rectangles may stack)
                vram_put(y > q->r0 || (y > 0 && room_solid(x << TILE_SHIFT, (y - 1) << TILE_SHIFT)) ? TILE_SOLID_BODY : TILE_SOLID_TOP);
            }
        }
    }

    for (i = 0; i < room->n_terms; ++i) {
        unsigned char row = term_row(i), col = term_col(i);
        term_prog[i] = term_done[i] = term_fill[i] = 0;
        gfx_block(col, row - TERM_SIZE, term_idle, TERM_SIZE, TERM_SIZE);
        gfx_attr_set(col, row - TERM_SIZE, PAL_TERM);
    }

    gfx_block(room->gate_col, room->gate_row - GATE_ROWS, TILE_GATE_SHUT, room->gate_w, GATE_ROWS);
    for (y = room->gate_row - GATE_ROWS; y < room->gate_row; y += 2) {
        for (i = 0; i < room->gate_w; i += 2) gfx_attr_set(room->gate_col + i, y, PAL_RED);
    }

    for (i = 0; i < room->n_foes; ++i) {
        const struct Foe *f = &room->foes[i];
        unsigned char m = foe_move[f->type];

        foe_type[i] = f->type;
        foe_min[i] = (unsigned int)f->c0 * TILE_PX << 8;
        foe_max[i] = (unsigned int)((f->c1 + 1) * TILE_PX - SPRITE_PX) << 8;
        foe_x[i] = foe_min[i];
        foe_y[i] = f->row * TILE_PX;
        foe_dir[i] = 1;
        foe_w[i] = (f->c1 - f->c0 + 1) * TILE_PX;
        foe_cnt[i] = (FOE_START_FRAME + i * FOE_STAGGER_FRAMES) % ROOM_FOE_CYCLE;
        if (m == MOVE_FALL && foe_cnt[i] < CEILING_SHADOW_FRAMES) foe_cnt[i] = ROOM_FOE_CYCLE - 1;  // its first shadow aims too
        foe_shown[i] = 0;
        if (m == MOVE_FALL) {
            foe_land[i] = land_row(f->c0, f->row + 2) * TILE_PX - SPRITE_PX;
        } else if (m == MOVE_LASER) {
            vram_adr(NTADR_A(f->c0, f->row));
            vram_put(skin[SKIN_EMITTER]);
            vram_adr(NTADR_A(f->c1, f->row));
            vram_put(skin[SKIN_EMITTER]);
            for (x = f->c0; x <= f->c1; ++x) gfx_attr_set(x, f->row, PAL_RED);
        } else if (m == MOVE_SPARK) {
            y = land_row(f->c0, f->row + 2);
            foe_land[i] = y * TILE_PX;
            gfx_block(f->c0, f->row, skin[SKIN_MACHINE], 2, 2);
            for (x = f->row; x < y; x += 2) gfx_attr_set(f->c0, x, boss ? PAL_RED : PAL_SPARK);
        }
    }
    foe_mask = FOES_ALL_ON;
    if (boss) {
        boss_load();
        foe_mask = boss_foes();
    }
    gfx_attr_flush();

    hud_draw_static(boss ? HUD_BOSS : HUD_ROOM);

    room_geeko_reset(room->start_row, room->start_col);
}

static void draw_bar(unsigned char i, unsigned char fill) {
    unsigned char row = term_row(i), col = term_col(i);
    char tiles[BAR_TILES];
    unsigned char k;
    int left;

    for (k = 0; k < BAR_TILES; ++k) {
        left = (int)fill - k * TILE_PX;
        tiles[k] = fill == 0 ? 0 : TILE_BAR + (left < 0 ? 0 : left > TILE_PX ? TILE_PX : left);
    }
    multi_vram_buffer_horz(tiles, BAR_TILES, NTADR_A(col - 1, row - 3));
    term_fill[i] = fill;
}

// The 2x2 tiles of terminal i, `first` = term_idle or term_idle + 4 (the hacked one; queued: rendering is on).
static void term_draw(unsigned char i, unsigned char first) {
    gfx_block_queued(term_col(i), term_row(i) - TERM_SIZE, first, TERM_SIZE, TERM_SIZE);
}

static void open_gate(void) {
    gate_open = 1;
    gfx_block_queued(room->gate_col, room->gate_row - GATE_ROWS, TILE_GATE_OPEN, GATE_OPEN_COLS, GATE_ROWS);
}

// The boss room: every terminal locks (drawn done) while the eye is open, and comes back when it shuts.
static void terminals_lock(unsigned char locked) {
    unsigned char i;

    for (i = 0; i < room->n_terms; ++i) {
        term_done[i] = locked;
        term_prog[i] = 0;
        if (term_fill[i]) draw_bar(i, 0);      // an empty bar costs nothing: leave it out of the NMI's flush (see below)
        term_draw(i, locked ? term_idle + TERM_DONE_OFFSET : term_idle);
    }
}

static void finish_terminal(unsigned char i) {
    term_done[i] = 1;
    ++n_hacked;
    sfx_warp();
    if (boss) {                       // no clock bonus here: the eye opens
        boss_shield_down();
        terminals_lock(1);
        return;
    }
    draw_bar(i, 0);
    term_draw(i, term_idle + TERM_DONE_OFFSET);
    clock_add(HACK_TIME_BONUS_S);
    score_add(TERMINAL_POINTS);
    if (n_hacked == room->n_terms) open_gate();
}

// The box of foe i that hurts now, or 0 when it is harmless (a beam that is off, a ceiling tile that is not falling).
static unsigned char foe_box(unsigned char i, struct Box *b) {
    unsigned char t = foe_type[i];

    switch (foe_move[t]) {
    case MOVE_LASER:
        if (foe_cnt[i] >= LASER_ON_FRAMES) return 0;
        b->x = foe_x[i] >> 8;
        b->y = foe_y[i] + LASER_BOX_Y;
        b->width = foe_w[i];
        b->height = LASER_BOX_H;
        return 1;
    case MOVE_SPARK:
        if (foe_cnt[i] >= SPARK_ON_FRAMES) return 0;
        b->x = foe_x[i] >> 8;
        b->y = foe_y[i] + SPRITE_PX;
        b->width = SPRITE_PX;
        b->height = foe_land[i] - foe_y[i] - SPRITE_PX;
        return 1;
    case MOVE_FALL:
        if (!ceiling_falling(i)) return 0;
        b->y = ceiling_top(i) + FOE_BOX_Y;
        break;
    default:
        b->y = foe_top(i) + FOE_BOX_Y;
    }
    b->x = (foe_x[i] >> 8) + FOE_BOX_X;
    b->width = FOE_BOX_W;
    b->height = FOE_BOX_H;
    return 1;
}

// A laser or the sparks: draw or erase them on the background when their state changes (queued: rendering is on).
// Before they turn on they blink for FOE_WARN_FRAMES. A foe that is not `on` shows nothing.
// Keep an update short: the NMI flush of the VRAM buffer must fit in vblank. A longer one spills into rendering,
// and those last PPU data writes land at whatever address the PPU is fetching from: CHR-RAM (dots in every tile)
// or the nametable. The spark column is the biggest: two vertical runs, not one horizontal run per row.
static void foe_background(unsigned char i, unsigned char on) {
    unsigned char p = foe_cnt[i], laser = foe_type[i] == FOE_LASER;
    unsigned char show = on && (p < (laser ? LASER_ON_FRAMES : SPARK_ON_FRAMES) ||
                                (p >= ROOM_FOE_CYCLE - FOE_WARN_FRAMES && (p & FOE_BLINK_BIT)));
    unsigned char col = foe_x[i] >> (8 + TILE_SHIFT), r, n;
    char tiles[NT_COLS];

    if (show == foe_shown[i]) return;
    foe_shown[i] = show;
    if (laser) {
        n = (foe_w[i] >> TILE_SHIFT) - LASER_EMITTERS;
        for (r = 0; r < n; ++r) tiles[r] = show ? skin[SKIN_BEAM] : 0;
        if (n) multi_vram_buffer_horz(tiles, n, NTADR_A(col + 1, foe_y[i] >> TILE_SHIFT));
    } else {                                  // one vertical run per column: 2 entries, not one per row
        unsigned char c, r0 = (foe_y[i] >> TILE_SHIFT) + 2, r1 = foe_land[i] >> TILE_SHIFT;
        unsigned char rows = r1 > r0 ? r1 - r0 : 0;

        if (rows > NT_COLS) rows = NT_COLS;
        for (c = 0; c < rows; ++c) tiles[c] = show ? skin[SKIN_SPARK] : 0;
        if (rows) {
            multi_vram_buffer_vert(tiles, rows, NTADR_A(col, r0));
            multi_vram_buffer_vert(tiles, rows, NTADR_A(col + 1, r0));
        }
    }
}

static void update(unsigned char pad, unsigned char pad_new) {
    unsigned char i, cx, foot, in_zone, at_terminal = 0;
    struct Box hb, fb;

    // Terminals: hold B in the zone (the terminal's two columns plus one each side) while standing
    // on its surface; D-pad is ignored then, so Geeko slides to a stop; progress runs while still.
    cx = room_geeko_x() + SPRITE_PX / 2;
    foot = room_geeko_y() + SPRITE_PX;
    hacking = 0;
    for (i = 0; i < room->n_terms; ++i) {
        unsigned char row = term_row(i), col = term_col(i);
        if (term_done[i]) continue;
        in_zone = room_geeko_grounded() && foot == row * TILE_PX && cx >= (col - HACK_ZONE_MARGIN) * TILE_PX && cx < (col + TERM_SIZE + HACK_ZONE_MARGIN) * TILE_PX;
        at_terminal |= in_zone;
        if (in_zone && (pad & PAD_B)) {
            hacking = 1;
            if (room_geeko_still()) {
                if (++term_prog[i] >= hack_frames) {
                    finish_terminal(i);
                } else {
                    unsigned char fill = (unsigned int)term_prog[i] * BAR_MAX / hack_frames;
                    if ((term_prog[i] & HACK_BEEP_MASK) == 0) sfx_beep();
                    if (fill != term_fill[i]) draw_bar(i, fill);
                }
            }
        } else if (term_prog[i]) {
            term_prog[i] = 0;
            draw_bar(i, 0);
        }
    }

    // The boss: the tongue, the eye, which foes are on; the terminals come back when the eye shuts; at 0 the gate opens.
    if (boss) {
        if (boss_update(pad_new, at_terminal)) terminals_lock(0);
        foe_mask = boss_foes();
        if (boss_defeated() && !gate_open) {
            open_gate();
            sfx_warp();
        }
    }

    // Foes move, and a touch costs time (once per invulnerability).
    room_geeko_get_box(&hb);
    ++foe_tick;
    for (i = 0; i < room->n_foes; ++i) {
        unsigned char t = foe_type[i], on = (foe_mask >> i) & 1;
        unsigned char hangs = hacking && foe_move[t] == MOVE_FALL && !ceiling_falling(i);

        if (!hangs && ++foe_cnt[i] >= ROOM_FOE_CYCLE) {    // hangs: in the ceiling, its cycle kept
            foe_cnt[i] = 0;
            if (foe_move[t] == MOVE_FALL) ceiling_aim(i);    // its shadow appears now, aimed at Geeko
        }
        if (foe_move[t] == MOVE_PATROL) {
            foe_x[i] += (int)foe_dir[i] * foe_speed[t];
            if (foe_x[i] >= foe_max[i]) { foe_x[i] = foe_max[i]; foe_dir[i] = -1; }
            if (foe_x[i] <= foe_min[i]) { foe_x[i] = foe_min[i]; foe_dir[i] = 1; }
        } else if (foe_move[t] == MOVE_LASER || foe_move[t] == MOVE_SPARK) {
            foe_background(i, on);
        }
        if (on && invuln == 0 && foe_box(i, &fb) && check_collision(&hb, &fb)) {
            progress_hit(ROOM_HIT_TIME_PENALTY_S);
            room_geeko_knock(fb.x + (fb.width >> 1));
            sfx_crash();
            hit_taken = 1;
        }
    }

    // The gate: open once everything is hacked (the boss beaten); touching it ends the room.
    if (gate_open) {
        fb.x = room->gate_col * TILE_PX;
        fb.y = (room->gate_row - GATE_ROWS) * TILE_PX;
        fb.width = room->gate_w * TILE_PX - 1;      // x + width must stay under 256: a gate at the right edge (col 30) is 240..255
        fb.height = GATE_ROWS * TILE_PX;
        if (check_collision(&hb, &fb)) finished = 1;
    }
}

static void draw_foes(void) {
    unsigned char i, t;

    for (i = 0; i < room->n_foes; ++i) {
        t = foe_type[i];
        if (!((foe_mask >> i) & 1)) continue;
        switch (foe_move[t]) {
        case MOVE_FALL:       // the tile appears in the ceiling with a shadow where it will land, hangs there, then falls
            if (foe_cnt[i] < CEILING_SHADOW_FRAMES) {
                oam_meta_spr(foe_x[i] >> 8, foe_land[i] + CEILING_SHADOW_DY, SprShadow);
                oam_meta_spr(foe_x[i] >> 8, (unsigned char)foe_y[i], foe_sprite[t]);
            } else if (ceiling_falling(i)) oam_meta_spr(foe_x[i] >> 8, (unsigned char)ceiling_top(i), foe_sprite[t]);
            break;
        case MOVE_LASER:      // on the background
        case MOVE_SPARK:
            break;
        default:
            oam_meta_spr(foe_x[i] >> 8, foe_top(i), foe_sprite[t]);
        }
    }
}

struct RoomStatus room_status;

static void status_refresh(void) {
    room_status.hacking = hacking;
    room_status.hacked = n_hacked;
    room_status.total = room->n_terms;
    room_status.bar = boss ? boss_hp() : n_hacked;
    room_status.bar_max = boss ? BOSS_HP : room->n_terms;
    room_status.done = finished;
    room_status.clean = !hit_taken;
}

BANK_FN void room_load_b(unsigned char id) {
    load(id);
    status_refresh();
}

BANK_FN void room_frame_b(unsigned char pad, unsigned char pad_new) {
    room_geeko_update(pad, pad_new, hacking);
    update(pad, pad_new);
    status_refresh();
}

BANK_FN void room_draw_b(unsigned char hack) {
    boss_draw(hack);          // the tongue: nothing outside the boss room
    draw_foes();
    room_geeko_draw(hack);
}

#pragma clang section text="" rodata=""

void room_load(unsigned char id) { IN_BANK(BANK_ROOM, room_load_b(id)); }
void room_frame(unsigned char pad, unsigned char pad_new) { IN_BANK(BANK_ROOM, room_frame_b(pad, pad_new)); }
void room_draw(unsigned char hack) { IN_BANK(BANK_ROOM, room_draw_b(hack)); }
