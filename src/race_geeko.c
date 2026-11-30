#include <neslib.h>
#include <nesdoug.h>

#include "geeko.h"
#include "race_geeko.h"
#include "progress.h"
#include "sfx.h"
#include "sprites.h"
#include "tuning.h"

// Where the crash burst sits on Geeko, and the shadow under him (the board is in rows 10-15 of the sprite).
#define CRASH_STAR_DX      4
#define CRASH_STAR_DY      2
#define SHADOW_DY          12

// The race: Geeko's x is fixed and Up/Down move him across the road. `race_geeko_ground` is the lane: the
// sprite's top y while standing (LANE_TOP_Y..LANE_BOTTOM_Y). Jump, fall and hitbox come from geeko.c
// (shared with the rooms); this file adds the lane, ducking (B) and the hoverboard bob. Up does not jump.
static struct Geeko race_geeko;
static unsigned char race_geeko_ground = GROUND_Y;
static unsigned char race_geeko_ducking = 0;
static unsigned char race_geeko_bob_timer = 0;

// Crouched only counts on the ground: a ducking player who jumps stands up.
static unsigned char is_crouched(void) {
    return race_geeko_ducking && race_geeko.grounded;
}

void race_geeko_reset(void) {
    race_geeko_ground = GROUND_Y;
    geeko_reset(&race_geeko, GEEKO_X, GROUND_Y);
    race_geeko_ducking = 0;
    race_geeko_bob_timer = 0;
}

// Move across the road by `step` px (negative: away); a jump in progress moves with the lane.
static void change_lane(signed char step) {
    race_geeko_ground += step;
    race_geeko.y += (int)step * FP_ONE;
}

void race_geeko_update(unsigned char pad, unsigned char pad_new) {
    ++race_geeko_bob_timer;

    if ((pad & PAD_UP) && race_geeko_ground > LANE_TOP_Y) {
        change_lane(-(race_geeko_ground - LANE_TOP_Y < LANE_SPEED ? race_geeko_ground - LANE_TOP_Y : LANE_SPEED));
    } else if ((pad & PAD_DOWN) && race_geeko_ground < LANE_BOTTOM_Y) {
        change_lane(LANE_BOTTOM_Y - race_geeko_ground < LANE_SPEED ? LANE_BOTTOM_Y - race_geeko_ground : LANE_SPEED);
    }

    geeko_jump(&race_geeko, pad_new & ~PAD_UP);

    // Duck input
    if (pad & PAD_B) {
        if (!race_geeko_ducking && race_geeko.grounded) {
            sfx_duck();
        }
        race_geeko_ducking = 1;
    } else {
        race_geeko_ducking = 0;
    }

    geeko_fall(&race_geeko, pad & ~PAD_UP);
    race_geeko.y += race_geeko.vy;

    // The road
    if (race_geeko.y >= ((unsigned int)race_geeko_ground << 8)) {
        race_geeko.y = (unsigned int)race_geeko_ground << 8;
        race_geeko.vy = 0;
        race_geeko.grounded = 1;
    } else {
        race_geeko.grounded = 0;
    }
}

unsigned char race_geeko_lane(void) {
    return race_geeko_ground;
}

unsigned char race_geeko_y(void) {
    return race_geeko.y >> 8;
}

// How far the hoverboard floats above the road now: the bob while Geeko stands, none in the air or crouched.
unsigned char race_geeko_lift(void) {
    return geeko_lift(&race_geeko, is_crouched(), race_geeko_bob_timer);
}

void race_geeko_get_box(struct Box *box) {
    geeko_box(&race_geeko, is_crouched(), box);
}

void race_geeko_draw(unsigned char crashed) {
    if (crashed) {
        oam_meta_spr(GEEKO_X + CRASH_STAR_DX, race_geeko_y() + CRASH_STAR_DY, SprCrash);    // the burst over him
    } else if (geeko_hidden()) {
        return;     // blink while invulnerable
    }
    // Crashed: squashed on the board, which does not float.
    geeko_draw(&race_geeko, crashed || is_crouched(), crashed ? 0 : race_geeko_lift());
}

// A shadow on the lane while Geeko is in the air, so the lane can be told from the jump height.
void race_geeko_draw_shadow(void) {
    if (!race_geeko.grounded) oam_meta_spr(GEEKO_X, race_geeko_ground + SHADOW_DY, SprShadow);
}
