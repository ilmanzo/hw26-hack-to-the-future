#include <neslib.h>
#include <nesdoug.h>

#include "geeko.h"
#include "player.h"
#include "progress.h"
#include "sfx.h"
#include "sprites.h"
#include "tuning.h"

// Where the crash burst sits on Geeko, and the shadow under him (the board is in rows 10-15 of the sprite).
#define CRASH_STAR_DX      4
#define CRASH_STAR_DY      2
#define SHADOW_DY          12

// The race: Geeko's x is fixed and Up/Down move him across the road. `player_ground` is the lane: the
// sprite's top y while standing (LANE_TOP_Y..LANE_BOTTOM_Y). Jump, fall and hitbox come from geeko.c
// (shared with the rooms); this file adds the lane, ducking (B) and the hoverboard bob. Up does not jump.
static struct Geeko player;
static unsigned char player_ground = GROUND_Y;
static unsigned char player_ducking = 0;
static unsigned char player_bob_timer = 0;

// Crouched only counts on the ground: a ducking player who jumps stands up.
static unsigned char is_crouched(void) {
    return player_ducking && player.grounded;
}

void player_reset(void) {
    player_ground = GROUND_Y;
    player.x = (unsigned int)GEEKO_X << 8;
    player.y = (unsigned int)GROUND_Y << 8;
    player.vx = player.vy = 0;
    player.grounded = 1;
    player.facing_left = 0;
    player_ducking = 0;
    player_bob_timer = 0;
}

// Move across the road by `step` px (negative: away); a jump in progress moves with the lane.
static void change_lane(signed char step) {
    player_ground += step;
    player.y += (int)step * FP_ONE;
}

void player_update(unsigned char pad, unsigned char pad_new) {
    ++player_bob_timer;

    if ((pad & PAD_UP) && player_ground > LANE_TOP_Y) {
        change_lane(-(player_ground - LANE_TOP_Y < LANE_SPEED ? player_ground - LANE_TOP_Y : LANE_SPEED));
    } else if ((pad & PAD_DOWN) && player_ground < LANE_BOTTOM_Y) {
        change_lane(LANE_BOTTOM_Y - player_ground < LANE_SPEED ? LANE_BOTTOM_Y - player_ground : LANE_SPEED);
    }

    geeko_jump(&player, pad_new & ~PAD_UP);

    // Duck input
    if (pad & PAD_B) {
        if (!player_ducking && player.grounded) {
            sfx_duck();
        }
        player_ducking = 1;
    } else {
        player_ducking = 0;
    }

    geeko_fall(&player, pad & ~PAD_UP);
    player.y += player.vy;

    // The road
    if (player.y >= ((unsigned int)player_ground << 8)) {
        player.y = (unsigned int)player_ground << 8;
        player.vy = 0;
        player.grounded = 1;
    } else {
        player.grounded = 0;
    }
}

unsigned char player_lane(void) {
    return player_ground;
}

unsigned char player_y(void) {
    return player.y >> 8;
}

// How far the hoverboard floats above the road now: the bob while Geeko stands, none in the air or crouched.
unsigned char player_lift(void) {
    return player.grounded && !is_crouched() ? geeko_bob(player_bob_timer) : 0;
}

void player_get_box(struct Box *box) {
    geeko_box(&player, is_crouched(), box);
}

void player_draw(unsigned char crashed) {
    if (crashed) {
        // Crash burst over Geeko
        oam_meta_spr(GEEKO_X + CRASH_STAR_DX, player_y() + CRASH_STAR_DY, SprCrash);
        geeko_draw(&player, 1, 0);
    } else if (geeko_hidden()) {
        return;     // blink while invulnerable
    } else if (is_crouched()) {
        geeko_draw(&player, 1, 0);
    } else {
        geeko_draw(&player, 0, player_lift());
    }
}

// A shadow on the lane while Geeko is in the air, so the lane can be told from the jump height.
void player_draw_shadow(void) {
    if (!player.grounded) oam_meta_spr(GEEKO_X, player_ground + SHADOW_DY, SprShadow);
}
