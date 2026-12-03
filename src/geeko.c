#include <neslib.h>
#include <nesdoug.h>

#include "geeko.h"
#include "progress.h"
#include "sfx.h"
#include "sprites.h"
#include "tuning.h"

void geeko_reset(struct Geeko *g, unsigned char x, unsigned char y) {
    g->x = (unsigned int)x << 8;
    g->y = (unsigned int)y << 8;
    g->vx = g->vy = 0;
    g->grounded = 1;
    g->facing_left = 0;
}

// The lift of the hover bob for a frame counter: 0..GEEKO_BOB_PX px, a 64-frame cycle (tuning.h).
static unsigned char geeko_bob(unsigned char tick) {
    return tri_wave((unsigned char)(tick << GEEKO_BOB_PHASE_SHIFT), GEEKO_BOB_PX + 1);
}

unsigned char geeko_lift(const struct Geeko *g, unsigned char crouched, unsigned char tick) {
    return g->grounded && !crouched ? geeko_bob(tick) : 0;
}

unsigned char geeko_jump(struct Geeko *g, unsigned char pad_new) {
    if (g->grounded && (pad_new & (PAD_A | PAD_UP))) {
        g->vy = -GEEKO_JUMP;
        g->grounded = 0;
        sfx_jump();
        return 1;
    }
    return 0;
}

void geeko_fall(struct Geeko *g, unsigned char pad) {
    if (!(pad & (PAD_A | PAD_UP)) && g->vy < -GEEKO_JUMP_CUT) {
        g->vy = -GEEKO_JUMP_CUT;
    }
    if (g->grounded && g->vy >= 0) {
        g->vy = 0;
    } else {
        g->vy += GEEKO_GRAVITY;
        if (g->vy > GEEKO_FALL_MAX) g->vy = GEEKO_FALL_MAX;
    }
}

void geeko_run(struct Geeko *g, signed char dir) {
    if (dir) {
        g->facing_left = dir < 0;
        if (g->grounded) {
            g->vx += dir * ((g->vx && ((g->vx < 0) != (dir < 0))) ? GEEKO_SKID : GEEKO_ACCEL);
        } else {
            g->vx += dir * GEEKO_AIR;
        }
        if (g->vx > GEEKO_RUN_MAX) g->vx = GEEKO_RUN_MAX;
        if (g->vx < -GEEKO_RUN_MAX) g->vx = -GEEKO_RUN_MAX;
    } else if (g->grounded) {
        if (g->vx > GEEKO_FRICTION) g->vx -= GEEKO_FRICTION;
        else if (g->vx < -GEEKO_FRICTION) g->vx += GEEKO_FRICTION;
        else g->vx = 0;
    }
}

void geeko_box(const struct Geeko *g, unsigned char crouched, struct Box *box) {
    box->x = (g->x >> 8) + GEEKO_BOX_X;   // leaves the tail curl and snout tip out
    box->width = GEEKO_BOX_W;
    if (crouched) {
        box->y = (g->y >> 8) + GEEKO_CROUCH_Y;
        box->height = GEEKO_CROUCH_H;     // low profile: body rows 5..9 + board
    } else {
        box->y = (g->y >> 8) + GEEKO_BOX_Y;
        box->height = GEEKO_BOX_H;        // full standing profile: body + board
    }
}

unsigned char geeko_hidden(void) {
    return invuln && !paused && ((invuln >> GEEKO_BLINK_SHIFT) & 1);
}

void geeko_draw(const struct Geeko *g, unsigned char crouched, unsigned char lift) {
    static unsigned char idle;      // frames drawn: the idle animation's clock
    unsigned char x = g->x >> 8, y = (g->y >> 8) - lift, t = idle++;
    unsigned char shut = (t & GEEKO_BLINK_MASK) >= GEEKO_BLINK_AT;
    unsigned char tl, tr, bl, br;
    unsigned char left = g->facing_left, near = left ? 8 : 0, far = 8 - near;

    if (crouched) {
        tl = TILE_DUCK; tr = shut ? TILE_DUCK_SHUT_TR : TILE_DUCK + 1;
        bl = TILE_DUCK + 2; br = shut ? TILE_DUCK_SHUT_BR : TILE_DUCK + 3;
    } else {
        tl = TILE_RIDE; tr = shut ? TILE_RIDE_SHUT_TR : TILE_RIDE + 1;
        bl = (t & GEEKO_TAIL_BIT) ? TILE_RIDE_TAIL_BL : TILE_RIDE + 2; br = TILE_RIDE + 3;
    }
    // Facing left: the same tiles mirrored in place (flip attribute 0x40, columns swapped).
    left <<= 6;
    oam_spr(x + near, y, tl, left);
    oam_spr(x + far, y, tr, left);
    oam_spr(x + near, y + 8, bl, left);
    oam_spr(x + far, y + 8, br, left);
}
