#pragma clang section text=".prg_rom_2.text" rodata=".prg_rom_2.rodata"   // BANK_ROOM, see banks.h

#include <neslib.h>
#include <nesdoug.h>

#include "geeko.h"
#include "room_geeko.h"
#include "progress.h"
#include "room.h"
#include "sprites.h"
#include "tuning.h"

// Geeko in a room: the shared body (geeko.c) plus tile collision and knockback.
#define H_HURT_VX   0x200
#define H_HURT_VY   0x300
#define H_HURT_FRAMES 10
#define ROOM_GEEKO_X_MAX  (SCREEN_W - SPRITE_PX)   // the rightmost x: the sprite stays on the screen

static struct Geeko room_geeko;
static unsigned char hurt_timer;   // knocked back: D-pad ignored
static unsigned char bob_timer;    // frames, for the hover bob
static unsigned char coyote_timer;
static unsigned char jump_buffer_timer;
static unsigned char jumped;       // a jump started this frame (room_geeko_jumped)

static unsigned char solid_column(unsigned char px, unsigned char top, unsigned char bottom) {
    unsigned char ty;
    for (ty = top >> TILE_SHIFT; ty <= bottom >> TILE_SHIFT; ++ty) {
        if (room_solid(px, ty << TILE_SHIFT)) return 1;
    }
    return 0;
}

static unsigned char solid_row(unsigned char left, unsigned char right, unsigned char py) {
    return room_solid(left, py) || room_solid((left + right) >> 1, py) || room_solid(right, py);
}

void room_geeko_reset(unsigned char row, unsigned char col) {
    geeko_reset(&room_geeko, col * TILE_PX, row * TILE_PX - SPRITE_PX);
    hurt_timer = 0;
    coyote_timer = 0;
    jump_buffer_timer = 0;
    jumped = 0;
}

static void move_x(void) {
    unsigned int nx = room_geeko.x + (unsigned int)room_geeko.vx;
    unsigned char px = nx >> 8;
    unsigned char top = (room_geeko.y >> 8) + GEEKO_BOX_Y;
    unsigned char bottom = top + GEEKO_BOX_H - 1;

    if (room_geeko.vx > 0) {
        if (px > ROOM_GEEKO_X_MAX) { px = ROOM_GEEKO_X_MAX; room_geeko.vx = 0; nx = (unsigned int)px << 8; }
        else if (solid_column(px + GEEKO_BOX_X + GEEKO_BOX_W - 1, top, bottom)) {
            px = ((px + GEEKO_BOX_X + GEEKO_BOX_W - 1) & TILE_MASK) - (GEEKO_BOX_X + GEEKO_BOX_W);
            nx = (unsigned int)px << 8;
            room_geeko.vx = 0;
        }
    } else if (room_geeko.vx < 0) {
        if (px > ROOM_GEEKO_X_MAX) { px = 0; room_geeko.vx = 0; nx = 0; }   // wrapped below 0
        else if (solid_column(px + GEEKO_BOX_X, top, bottom)) {
            px = (((px + GEEKO_BOX_X) & TILE_MASK) + TILE_PX) - GEEKO_BOX_X;
            nx = (unsigned int)px << 8;
            room_geeko.vx = 0;
        }
    }
    room_geeko.x = nx;
}

static void move_y(void) {
    unsigned int ny = room_geeko.y + (unsigned int)room_geeko.vy;
    unsigned char py = ny >> 8;
    unsigned char left = (room_geeko.x >> 8) + GEEKO_BOX_X;
    unsigned char right = left + GEEKO_BOX_W - 1;

    if (room_geeko.vy > 0) {
        if (solid_row(left, right, py + GEEKO_BOX_Y + GEEKO_BOX_H - 1)) {
            py = ((py + GEEKO_BOX_Y + GEEKO_BOX_H - 1) & TILE_MASK) - SPRITE_PX;
            ny = (unsigned int)py << 8;
            room_geeko.vy = 0;
        }
    } else if (room_geeko.vy < 0) {
        if (solid_row(left, right, py + GEEKO_BOX_Y)) {
            py = (((py + GEEKO_BOX_Y) & TILE_MASK) + TILE_PX) - GEEKO_BOX_Y;
            ny = (unsigned int)py << 8;
            room_geeko.vy = 0;
        }
    }
    room_geeko.y = ny;
}

void room_geeko_update(unsigned char pad, unsigned char pad_new, unsigned char hacking) {
    signed char dir = 0;
    unsigned char left, right;

    ++bob_timer;
    jumped = 0;

    if (hurt_timer) {
        --hurt_timer;
    } else if (!hacking) {
        if (pad & PAD_LEFT) dir = -1;
        else if (pad & PAD_RIGHT) dir = 1;
    }

    // Run, jump and fall: the same code as in the race (geeko.c)
    if (!hurt_timer) geeko_run(&room_geeko, dir);
    if (!hacking) {
        unsigned char jump_pad = pad_new;
        if (!room_geeko.grounded && coyote_timer && (jump_pad & (PAD_A | PAD_UP))) {
            room_geeko.grounded = 1;
        } else if (room_geeko.grounded && jump_buffer_timer) {
            jump_pad |= PAD_A;
        }
        if (geeko_jump(&room_geeko, jump_pad)) {
            jumped = 1;
            coyote_timer = 0;
            jump_buffer_timer = 0;
        } else {
            if (pad_new & (PAD_A | PAD_UP)) {
                jump_buffer_timer = JUMP_BUFFER_FRAMES;
            } else if (jump_buffer_timer) {
                --jump_buffer_timer;
            }
            if (!room_geeko.grounded && coyote_timer) {
                --coyote_timer;
            }
        }
    }
    geeko_fall(&room_geeko, pad);

    move_x();
    move_y();

    // Standing on something? (a pixel row below the feet)
    left = (room_geeko.x >> 8) + GEEKO_BOX_X;
    right = left + GEEKO_BOX_W - 1;
    room_geeko.grounded = room_geeko.vy >= 0 && solid_row(left, right, (room_geeko.y >> 8) + SPRITE_PX);
    if (room_geeko.grounded) {
        coyote_timer = COYOTE_FRAMES;
    }
}

void room_geeko_knock(unsigned char foe_x) {
    hurt_timer = H_HURT_FRAMES;
    room_geeko.vx = (room_geeko.x >> 8) + SPRITE_PX / 2 < foe_x ? -H_HURT_VX : H_HURT_VX;
    room_geeko.vy = -H_HURT_VY;
    room_geeko.grounded = 0;
    coyote_timer = 0;
    jump_buffer_timer = 0;
}

void room_geeko_get_box(struct Box *box) {
    geeko_box(&room_geeko, 0, box);
}

unsigned char room_geeko_x(void) { return room_geeko.x >> 8; }
unsigned char room_geeko_y(void) { return room_geeko.y >> 8; }
unsigned char room_geeko_grounded(void) { return room_geeko.grounded; }
unsigned char room_geeko_still(void) { return room_geeko.vx == 0; }
unsigned char room_geeko_facing_left(void) { return room_geeko.facing_left; }
unsigned char room_geeko_jumped(void) { return jumped; }

unsigned char room_geeko_lift(unsigned char hacking) {
    return geeko_lift(&room_geeko, hacking, bob_timer);
}

void room_geeko_draw(unsigned char hacking) {
    if (geeko_hidden()) {
        return;     // blink while invulnerable
    }
    geeko_draw(&room_geeko, hacking, room_geeko_lift(hacking));
}
