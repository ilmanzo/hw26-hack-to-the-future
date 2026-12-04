#ifndef GEEKO_H
#define GEEKO_H

#include "game.h"

// Geeko's body, shared by every level: the race (race_geeko.c) and the rooms and boss (room_geeko.c) use the
// same jump, fall and run code, so Geeko feels the same everywhere. What differs is only the
// ground: the race has a flat road, rooms collide with tiles (room_geeko.c).

struct Geeko {
    unsigned int x, y;          // 8.8 fixed point, sprite top-left
    int vx, vy;                 // 8.8 fixed point per frame
    unsigned char grounded;
    unsigned char facing_left;
    unsigned char crouched;     // the race's duck: the hover bob is off (rooms pass the hack pose instead)
    unsigned char bob_timer;    // frames: the hover bob's clock (last: the tests read the fields by index)
};

// 8.8 fixed point per frame
#define GEEKO_GRAVITY    0x38
#define GEEKO_JUMP       0x4c0
#define GEEKO_JUMP_CUT   0x180   // upward speed after letting go of the jump button while rising
#define GEEKO_FALL_MAX   0x700   // under one tile per frame: no tunnelling through a 1-tile platform
#define GEEKO_ACCEL      0x18    // run acceleration on the ground
#define GEEKO_AIR        0x0c    // steering in the air
#define GEEKO_RUN_MAX    0x200   // 2 px per frame
#define GEEKO_FRICTION   0x10    // glide to a stop
#define GEEKO_SKID       0x30    // turning round on the board

// Hitbox inside the 16x16 sprite: x+2, width 12; standing y+1, height 15; crouched y+6, height 10.
#define GEEKO_BOX_X      2
#define GEEKO_BOX_W      12
#define GEEKO_BOX_Y      1
#define GEEKO_BOX_H      15
#define GEEKO_CROUCH_Y   6
#define GEEKO_CROUCH_H   10

#define GEEKO_BLINK_SHIFT      2   // blinks out for 4 frames, back for 4, while invulnerable
#define GEEKO_BOB_PHASE_SHIFT  2   // the bob's 256 phases pass in 64 frames

// Idle animation, always on (the clock counts geeko_draw() calls): the tail flicks every 16 frames,
// the eye shuts for the last 8 of every 128 frames. The tiles are in tools/build_chr.py.
#define GEEKO_TAIL_BIT         0x10
#define GEEKO_BLINK_MASK       0x7f
#define GEEKO_BLINK_AT         120
#define TILE_RIDE              0x00
#define TILE_DUCK              0x04
#define TILE_RIDE_TAIL_BL      0x08
#define TILE_RIDE_SHUT_TR      0x09
#define TILE_DUCK_SHUT_TR      0x0A
#define TILE_DUCK_SHUT_BR      0x0B

// Standing still at pixel (x, y) (sprite top-left), facing right.
void geeko_reset(struct Geeko *g, unsigned char x, unsigned char y);

// How far the hoverboard floats above its place: the bob (g->bob_timer frames) while Geeko stands,
// none in the air or crouched. One copy for the four callers (race, room, fire trail, boss).
__attribute__((noinline))
unsigned char geeko_lift(const struct Geeko *g, unsigned char crouched);

// Jump if standing and A or Up was pressed this frame (plays the jump sound). Returns 1 if it did.
unsigned char geeko_jump(struct Geeko *g, unsigned char pad_new);

// Vertical speed for this frame: a jump button let go early cuts the jump, gravity, fall speed cap;
// standing keeps vy at 0. Call before moving g->y.
void geeko_fall(struct Geeko *g, unsigned char pad);

// Horizontal speed: dir -1 / 0 / +1. Inertia on the ground (accelerate, skid, glide), weaker
// steering in the air. Sets facing. Not used by the race (Geeko's x is fixed there).
void geeko_run(struct Geeko *g, signed char dir);

void geeko_box(const struct Geeko *g, unsigned char crouched, struct Box *box);

// 1 while Geeko blinks out after a hit (invulnerable): skip drawing then.
unsigned char geeko_hidden(void);

// Riding pose, or the crouched one (race: duck; room: hacking), facing the right way, in the idle animation.
// `lift` px above its place (the hover bob).
void geeko_draw(const struct Geeko *g, unsigned char crouched, unsigned char lift);

#endif // GEEKO_H
