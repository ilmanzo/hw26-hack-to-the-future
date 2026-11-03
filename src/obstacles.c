#include <neslib.h>
#include <nesdoug.h>

#include "game.h"
#include "obstacles.h"
#include "player.h"
#include "progress.h"
#include "sprites.h"
#include "tuning.h"

#define MAX_OBSTACLES      2

#define OBS_BUG            0
#define OBS_CONE           1
#define OBS_DRONE          2
#define OBS_TYPES          3

// Hitbox of an obstacle inside its 16x16 sprite; the drone's box (y+2..y+12) hits a standing Geeko, not a ducking one.
#define OBS_BOX_X          2
#define OBS_BOX_Y          2
#define OBS_BOX_W          12
#define OBS_BOX_H          14
#define OBS_DRONE_BOX_H    10
#define OBS_STAND_PX       1      // ground things stand this far above their lane
#define OBS_SPAWN_X        (SCREEN_W - SPRITE_PX)   // enters at the right edge
#define BUG_HALF_CYCLE     (BUG_CYCLE_FRAMES / 2)
#define BUG_HOP_NORM       (BUG_HALF_CYCLE * BUG_HALF_CYCLE / 4)   // t * (half - t) is this at the top of the hop

// First four fields must stay x, y, width, height: this struct is passed to nesdoug's
// check_collision() through struct Box (see game.h).
struct Obstacle {
    unsigned char x;
    unsigned char y;
    unsigned char width;
    unsigned char height;
    unsigned char type;
    unsigned char active;
    unsigned char hit;      // it hit Geeko: no dodge points when it passes
    unsigned char scored;   // already counted as passed
    unsigned char lane;     // the road line it stands on, in Geeko's terms (player_lane())
    unsigned char phase;    // frames since it spawned (mod 256): the bug's hop, the drone's bob
};

static struct Obstacle obstacles[MAX_OBSTACLES];
static unsigned char spawn_timer = 0;   // frames until the next spawn

void obstacles_reset(void) {
    unsigned char i;

    spawn_timer = OBS_FIRST_SPAWN_FRAMES;
    for (i = 0; i < MAX_OBSTACLES; ++i) {
        obstacles[i].active = 0;
    }
}

// Where the sprite is now: ground things stand 1 px above their lane, the drone flies 8 px above it and
// only ever rises from there (its box must clear the crouched hitbox: lane + 6), the bug hops (64-frame
// cycle: on the ground for 32 frames, then a parabola BUG_HOP_PX high).
static void place(struct Obstacle *o) {
    o->y = o->lane - OBS_STAND_PX;
    if (o->type == OBS_DRONE) {
        o->y = o->lane - DRONE_LIFT_PX - tri_wave((unsigned char)(o->phase << 1), DRONE_BOB_PX);
    } else if (o->type == OBS_BUG) {
        unsigned char t = o->phase & (BUG_CYCLE_FRAMES - 1);
        if (t >= BUG_HALF_CYCLE) {
            t -= BUG_HALF_CYCLE;
            o->y -= (unsigned int)t * (BUG_HALF_CYCLE - t) * BUG_HOP_PX / BUG_HOP_NORM;
        }
    }
}

static void spawn(struct Obstacle *o) {
    unsigned char r = rand8() % OBS_TYPES;
    int lane = (int)player_lane() + (int)(rand8() % (2 * LANE_AIM + 1)) - LANE_AIM;

    if (lane < LANE_TOP_Y) lane = LANE_TOP_Y;
    if (lane > LANE_BOTTOM_Y) lane = LANE_BOTTOM_Y;

    o->active = 1;
    o->hit = 0;
    o->scored = 0;
    o->x = OBS_SPAWN_X;
    o->type = r;
    o->width = OBS_BOX_W;
    o->lane = lane;
    o->phase = rand8();
    o->height = (r == OBS_DRONE) ? OBS_DRONE_BOX_H : OBS_BOX_H;
    place(o);

    // Random gap to next spawn
    spawn_timer = OBS_GAP_BASE_FRAMES + (rand8() % OBS_GAP_SPREAD) - (speed_px * OBS_GAP_PER_SPEED);
    if (spawn_timer < OBS_GAP_MIN_FRAMES) spawn_timer = OBS_GAP_MIN_FRAMES;
}

void obstacles_update(void) {
    unsigned char i;

    // Spawn countdown
    if (spawn_timer > 0) {
        --spawn_timer;
    } else {
        // Find inactive slot
        for (i = 0; i < MAX_OBSTACLES; ++i) {
            if (!obstacles[i].active) {
                spawn(&obstacles[i]);
                break;
            }
        }
    }

    // Move active obstacles
    for (i = 0; i < MAX_OBSTACLES; ++i) {
        if (obstacles[i].active) {
            if (obstacles[i].x <= speed_px) {
                obstacles[i].active = 0;
            } else {
                obstacles[i].x -= speed_px;
            }
            ++obstacles[i].phase;
            place(&obstacles[i]);
            // Passed Geeko (right edge left of Geeko's x): a dodge unless it hit.
            if (obstacles[i].active && !obstacles[i].scored && obstacles[i].x + SPRITE_PX < GEEKO_X) {
                obstacles[i].scored = 1;
                if (!obstacles[i].hit) progress_dodge();
            }
        }
    }
}

unsigned char obstacles_hit(const struct Box *box) {
    unsigned char i;

    for (i = 0; i < MAX_OBSTACLES; ++i) {
        if (obstacles[i].active) {
            struct Box obox;
            obox.x = obstacles[i].x + OBS_BOX_X;
            obox.y = obstacles[i].y + OBS_BOX_Y;
            obox.width = obstacles[i].width;
            obox.height = obstacles[i].height;

            if (check_collision((void *)box, &obox)) {
                obstacles[i].hit = 1;
                return 1;
            }
        }
    }
    return 0;
}

// in_front 1: the obstacles on Geeko's lane or nearer (lower on the road), drawn before Geeko so that
// they cover him; 0: the farther ones, drawn after him.
void obstacles_draw(unsigned char in_front) {
    unsigned char i, lane = player_lane();

    for (i = 0; i < MAX_OBSTACLES; ++i) {
        if (obstacles[i].active && (obstacles[i].lane >= lane) == in_front) {
            if (obstacles[i].type == OBS_BUG) {
                oam_meta_spr(obstacles[i].x, obstacles[i].y, SprBug);
            } else if (obstacles[i].type == OBS_CONE) {
                oam_meta_spr(obstacles[i].x, obstacles[i].y, SprCone);
            } else {
                oam_meta_spr(obstacles[i].x, obstacles[i].y, SprDrone);
            }
        }
    }
}
