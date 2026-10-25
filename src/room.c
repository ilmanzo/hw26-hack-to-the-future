#include <neslib.h>
#include <nesdoug.h>

#include "game.h"
#include "gfx.h"
#include "hero.h"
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
#define TILE_TERM_IDLE   0x90    // 2x2
#define TILE_TERM_DONE   0x94
#define TILE_GATE_SHUT   0x98    // 2x3
#define TILE_GATE_OPEN   0x9e
#define TILE_SOLID_TOP   0xc0
#define TILE_SOLID_BODY  0xc1
#define TILE_EMITTER     0xf8    // laser: an emitter at each end, a beam between (palette 2)
#define TILE_BEAM        0xf9
#define TILE_SPARK       0xfa    // sparks under the machine (palette 3)
#define TILE_MACHINE     0xfb    // 2x2: the sparking machine

#define MAX_TERMS        6
#define MAX_FOES         4

static const unsigned char hack_frames_by_epoch[4] = { HACK_FRAMES_1990, HACK_FRAMES_2000, HACK_FRAMES_2010,
                                                       HACK_FRAMES_2020 };

static const struct RoomDef *room;
static unsigned char hack_frames;
static unsigned char term_prog[MAX_TERMS];     // frames held so far
static unsigned char term_done[MAX_TERMS];
static unsigned char term_fill[MAX_TERMS];     // bar pixels drawn (0..32)
static unsigned char n_hacked;
static unsigned char hacking;
static unsigned char gate_open;
static unsigned char finished;
static unsigned char hit_taken;

// How a foe moves, by type (the FOE_* ids 1..9 of assets/rooms.h: drone, bug, popup, CRT, laser, sparking
// machine, padlock, hook, bot; index 0 is unused).
#define MOVE_PATROL      0       // walks between the two ends of its path at foe_speed (8.8 px per frame)
#define MOVE_HOVER       1       // bobs up and down by foe_amp px around its start row (a 128-frame cycle)
#define MOVE_FALL        2       // a shadow for CRT_SHADOW_FRAMES, then falls from its start row to the first solid below
#define MOVE_LASER       3       // a beam across its columns, drawn on the background
#define MOVE_SPARK       4       // a machine on the ceiling and a column of sparks under it, on the background
static const unsigned char foe_move[10] = { 0, MOVE_PATROL, MOVE_PATROL, MOVE_HOVER, MOVE_FALL, MOVE_LASER,
                                            MOVE_SPARK, MOVE_PATROL, MOVE_HOVER, MOVE_PATROL };
static const unsigned char foe_speed[10] = { 0, ROOM_SLOW_SPEED, ROOM_FAST_SPEED, 0, 0, 0, 0, ROOM_SLOW_SPEED, 0,
                                             ROOM_BOT_SPEED };
static const unsigned char foe_amp[10] = { 0, ROOM_DRONE_BOB_PX, 0, ROOM_POPUP_PX, 0, 0, 0, 0, ROOM_HOOK_PX, 0 };
static const unsigned char *const foe_sprite[10] = { 0, SprDrone, SprBug, SprPopup, SprCrt, 0, 0, SprPadlock,
                                                     SprHook, SprBot };

// Foes: position 8.8 (only a patrol moves it), the start row in pixels, patrol limits, direction, the width of
// a laser in pixels, where a falling CRT lands (its top y) or the sparks end (the floor's y), the frame of its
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
// before) or hovers.
static unsigned char foe_top(unsigned char i) {
    unsigned char t = foe_type[i], phase = (unsigned char)((foe_tick << 1) + i * 85);

    if (foe_move[t] == MOVE_HOVER) return foe_y[i] - foe_amp[t] + tri_wave(phase, foe_amp[t] * 2);
    return foe_y[i] - tri_wave(phase, foe_amp[t]);
}

// A falling CRT: its top y in the cycle, and whether it is in the air (it lands, and is gone, at foe_land).
static unsigned int crt_top(unsigned char i) {
    return foe_y[i] + (unsigned int)(foe_cnt[i] - CRT_SHADOW_FRAMES) * CRT_FALL_PX;
}

static unsigned char crt_falling(unsigned char i) {
    return foe_cnt[i] >= CRT_SHADOW_FRAMES && crt_top(i) < foe_land[i];
}

unsigned char room_solid(unsigned char x, unsigned char y) {
    unsigned char r = y >> 3, c = x >> 3, i;

    if (r >= 30) return 0;
    for (i = 0; i < room->n_rects; ++i) {
        const struct Rect *q = &room->rects[i];
        if (r >= q->r0 && r <= q->r1 && c >= q->c0 && c <= q->c1) return 1;
    }
    return 0;
}

// The first row at or below `row` with a solid tile under the 2 tile wide column that starts at `col`.
static unsigned char land_row(unsigned char col, unsigned char row) {
    for (; row < 30; ++row) {
        if (room_solid(col << 3, row << 3) || room_solid((col + 1) << 3, row << 3)) return row;
    }
    return 30;
}

void room_load(unsigned char id) {
    unsigned char i, x, y;

    room = &room_defs[id % N_ROOMS];          // the boss (era 4) has no room yet
    hack_frames = hack_frames_by_epoch[id < 4 ? id : 3];
    n_hacked = hacking = gate_open = finished = 0;
    hit_taken = 0;
    foe_tick = 0;
    progress_room_start();

    gfx_screen_off();
    pal_bg(room_bg_palette[id & 3]);

    gfx_wipe(0);

    for (i = 0; i < room->n_rects; ++i) {
        const struct Rect *q = &room->rects[i];
        for (y = q->r0; y <= q->r1; ++y) {
            vram_adr(NTADR_A(q->c0, y));
            for (x = q->c0; x <= q->c1; ++x) {      // the lit edge is where nothing solid is above (rectangles may stack)
                vram_put(y > q->r0 || (y > 0 && room_solid(x << 3, (y - 1) << 3)) ? TILE_SOLID_BODY : TILE_SOLID_TOP);
            }
        }
    }

    for (i = 0; i < room->n_terms; ++i) {
        unsigned char row = room->terms[i * 2], col = room->terms[i * 2 + 1];
        term_prog[i] = term_done[i] = term_fill[i] = 0;
        gfx_block(col, row - 2, TILE_TERM_IDLE, 2, 2);
        gfx_attr_set(col, row - 2, 1);
    }

    gfx_block(room->gate_col, room->gate_row - 3, TILE_GATE_SHUT, room->gate_w, 3);
    for (y = room->gate_row - 3; y < room->gate_row; y += 2) {
        for (i = 0; i < room->gate_w; i += 2) gfx_attr_set(room->gate_col + i, y, 2);
    }

    for (i = 0; i < room->n_foes; ++i) {
        const struct Foe *f = &room->foes[i];
        unsigned char m = foe_move[f->type];

        foe_type[i] = f->type;
        foe_min[i] = (unsigned int)f->c0 * 8 << 8;
        foe_max[i] = (unsigned int)((f->c1 + 1) * 8 - 16) << 8;
        foe_x[i] = foe_min[i];
        foe_y[i] = f->row * 8;
        foe_dir[i] = 1;
        foe_w[i] = (f->c1 - f->c0 + 1) * 8;
        foe_cnt[i] = (60 + i * 40) % ROOM_FOE_CYCLE;
        foe_shown[i] = 0;
        if (m == MOVE_FALL) {
            foe_land[i] = land_row(f->c0, f->row + 2) * 8 - 16;
        } else if (m == MOVE_LASER) {
            vram_adr(NTADR_A(f->c0, f->row));
            vram_put(TILE_EMITTER);
            vram_adr(NTADR_A(f->c1, f->row));
            vram_put(TILE_EMITTER);
            for (x = f->c0; x <= f->c1; ++x) gfx_attr_set(x, f->row, 2);
        } else if (m == MOVE_SPARK) {
            y = land_row(f->c0, f->row + 2);
            foe_land[i] = y * 8;
            gfx_block(f->c0, f->row, TILE_MACHINE, 2, 2);
            for (x = f->row; x < y; x += 2) gfx_attr_set(f->c0, x, 3);
        }
    }
    gfx_attr_flush();

    hud_draw_static(1);

    hero_reset(room->start_row, room->start_col);
}

static void draw_bar(unsigned char i, unsigned char fill) {
    unsigned char row = room->terms[i * 2], col = room->terms[i * 2 + 1];
    char tiles[4];
    unsigned char k;
    int left;

    for (k = 0; k < 4; ++k) {
        left = (int)fill - k * 8;
        tiles[k] = fill == 0 ? 0 : TILE_BAR + (left < 0 ? 0 : left > 8 ? 8 : left);
    }
    multi_vram_buffer_horz(tiles, 4, NTADR_A(col - 1, row - 3));
    term_fill[i] = fill;
}

static void finish_terminal(unsigned char i) {
    unsigned char row = room->terms[i * 2], col = room->terms[i * 2 + 1];
    static const char top[2] = { TILE_TERM_DONE, TILE_TERM_DONE + 1 };
    static const char bottom[2] = { TILE_TERM_DONE + 2, TILE_TERM_DONE + 3 };
    static const char open_row[3][2] = {
        { TILE_GATE_OPEN, TILE_GATE_OPEN + 1 }, { TILE_GATE_OPEN + 2, TILE_GATE_OPEN + 3 },
        { TILE_GATE_OPEN + 4, TILE_GATE_OPEN + 5 } };
    unsigned char y;

    term_done[i] = 1;
    ++n_hacked;
    draw_bar(i, 0);
    multi_vram_buffer_horz(top, 2, NTADR_A(col, row - 2));
    multi_vram_buffer_horz(bottom, 2, NTADR_A(col, row - 1));
    clock_add(HACK_TIME_BONUS_S);
    score_add(TERMINAL_POINTS);
    sfx_warp();

    if (n_hacked == room->n_terms) {
        gate_open = 1;
        for (y = 0; y < 3; ++y) {
            multi_vram_buffer_horz(open_row[y], 2, NTADR_A(room->gate_col, room->gate_row - 3 + y));
        }
    }
}

// The box of foe i that hurts now, or 0 when it is harmless (a beam that is off, a CRT that is not falling).
static unsigned char foe_box(unsigned char i, struct Box *b) {
    unsigned char t = foe_type[i];

    switch (foe_move[t]) {
    case MOVE_LASER:
        if (foe_cnt[i] >= LASER_ON_FRAMES) return 0;
        b->x = foe_x[i] >> 8;
        b->y = foe_y[i] + 2;
        b->width = foe_w[i];
        b->height = 4;
        return 1;
    case MOVE_SPARK:
        if (foe_cnt[i] >= SPARK_ON_FRAMES) return 0;
        b->x = foe_x[i] >> 8;
        b->y = foe_y[i] + 16;
        b->width = 16;
        b->height = foe_land[i] - foe_y[i] - 16;
        return 1;
    case MOVE_FALL:
        if (!crt_falling(i)) return 0;
        b->y = crt_top(i) + 2;
        break;
    default:
        b->y = foe_top(i) + 2;
    }
    b->x = (foe_x[i] >> 8) + 2;
    b->width = 12;
    b->height = 12;
    return 1;
}

// A laser or the sparks: draw or erase them on the background when their state changes (queued: rendering is on).
// Before they turn on they blink for FOE_WARN_FRAMES.
static void foe_background(unsigned char i) {
    unsigned char p = foe_cnt[i], laser = foe_type[i] == FOE_LASER;
    unsigned char show = p < (laser ? LASER_ON_FRAMES : SPARK_ON_FRAMES) ||
                         (p >= ROOM_FOE_CYCLE - FOE_WARN_FRAMES && (p & 2));
    unsigned char col = foe_x[i] >> 11, r, n;
    char tiles[32];

    if (show == foe_shown[i]) return;
    foe_shown[i] = show;
    if (laser) {
        n = (foe_w[i] >> 3) - 2;
        for (r = 0; r < n; ++r) tiles[r] = show ? TILE_BEAM : 0;
        if (n) multi_vram_buffer_horz(tiles, n, NTADR_A(col + 1, foe_y[i] >> 3));
    } else {
        tiles[0] = tiles[1] = show ? TILE_SPARK : 0;
        for (r = (foe_y[i] >> 3) + 2; r < (foe_land[i] >> 3); ++r) multi_vram_buffer_horz(tiles, 2, NTADR_A(col, r));
    }
}

void room_update(unsigned char pad) {
    unsigned char i, cx, foot, in_zone;
    struct Box hb, fb;

    // Terminals: hold B in the zone (the terminal's two columns plus one each side) while standing
    // on its surface; D-pad is ignored then, so Geeko slides to a stop; progress runs while still.
    cx = hero_x() + 8;
    foot = hero_y() + 16;
    hacking = 0;
    for (i = 0; i < room->n_terms; ++i) {
        unsigned char row = room->terms[i * 2], col = room->terms[i * 2 + 1];
        if (term_done[i]) continue;
        in_zone = hero_grounded() && foot == row * 8 && cx >= (col - 1) * 8 && cx < (col + 3) * 8;
        if (in_zone && (pad & PAD_B)) {
            hacking = 1;
            if (hero_still()) {
                if (++term_prog[i] >= hack_frames) {
                    finish_terminal(i);
                } else {
                    unsigned char fill = (unsigned int)term_prog[i] * 32 / hack_frames;
                    if ((term_prog[i] & 7) == 0) sfx_beep();
                    if (fill != term_fill[i]) draw_bar(i, fill);
                }
            }
        } else if (term_prog[i]) {
            term_prog[i] = 0;
            draw_bar(i, 0);
        }
    }

    // Foes move, and a touch costs time (once per invulnerability).
    hero_get_box(&hb);
    ++foe_tick;
    for (i = 0; i < room->n_foes; ++i) {
        unsigned char t = foe_type[i];

        if (++foe_cnt[i] >= ROOM_FOE_CYCLE) foe_cnt[i] = 0;
        if (foe_move[t] == MOVE_PATROL) {
            foe_x[i] += (int)foe_dir[i] * foe_speed[t];
            if (foe_x[i] >= foe_max[i]) { foe_x[i] = foe_max[i]; foe_dir[i] = -1; }
            if (foe_x[i] <= foe_min[i]) { foe_x[i] = foe_min[i]; foe_dir[i] = 1; }
        } else if (foe_move[t] == MOVE_LASER || foe_move[t] == MOVE_SPARK) {
            foe_background(i);
        }
        if (invuln == 0 && foe_box(i, &fb) && check_collision(&hb, &fb)) {
            progress_hit();
            hero_knock(fb.x + (fb.width >> 1));
            sfx_crash();
            hit_taken = 1;
        }
    }

    // The gate: open once everything is hacked; touching it ends the room.
    if (gate_open) {
        fb.x = room->gate_col * 8;
        fb.y = (room->gate_row - 3) * 8;
        fb.width = room->gate_w * 8 - 1;      // x + width must stay under 256: a gate at the right edge (col 30) is 240..255
        fb.height = 24;
        if (check_collision(&hb, &fb)) finished = 1;
    }
}

void room_draw_foes(void) {
    unsigned char i, t;

    for (i = 0; i < room->n_foes; ++i) {
        t = foe_type[i];
        switch (foe_move[t]) {
        case MOVE_FALL:       // a shadow where it will land, then the CRT itself
            if (foe_cnt[i] < CRT_SHADOW_FRAMES) oam_meta_spr(foe_x[i] >> 8, foe_land[i] + 10, SprShadow);
            else if (crt_falling(i)) oam_meta_spr(foe_x[i] >> 8, (unsigned char)crt_top(i), foe_sprite[t]);
            break;
        case MOVE_LASER:      // on the background
        case MOVE_SPARK:
            break;
        default:
            oam_meta_spr(foe_x[i] >> 8, foe_top(i), foe_sprite[t]);
        }
    }
}

unsigned char room_hacking(void) { return hacking; }
unsigned char room_hacked(void)  { return n_hacked; }
unsigned char room_total(void)   { return room->n_terms; }
unsigned char room_done(void)    { return finished; }
unsigned char room_clean(void)   { return !hit_taken; }
