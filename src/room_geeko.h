#ifndef ROOM_GEEKO_H
#define ROOM_GEEKO_H

#include "game.h"

// Geeko in a room: run with inertia, jump, collide with the room's solid tiles. State is private to
// room_geeko.c. (race_geeko.c is Geeko in the race.)

// Stand on the surface row (tile row) at tile column col, facing right.
void room_geeko_reset(unsigned char row, unsigned char col);

// One frame. pad = buttons held, pad_new = pressed this frame. hacking: Geeko is hacking a
// terminal (D-pad ignored, hack pose).
void room_geeko_update(unsigned char pad, unsigned char pad_new, unsigned char hacking);

// A foe touched Geeko: knock back, away from foe_x (pixel x of the foe's centre).
void room_geeko_knock(unsigned char foe_x);

void room_geeko_get_box(struct Box *box);
unsigned char room_geeko_x(void);        // sprite left edge, pixels
unsigned char room_geeko_y(void);        // sprite top edge, pixels
unsigned char room_geeko_grounded(void);
unsigned char room_geeko_still(void);    // horizontal speed is 0
unsigned char room_geeko_facing_left(void);
unsigned char room_geeko_jumped(void);   // 1 only on the frame a jump starts, else 0

// How many px Geeko is drawn above where he stands now (the hover bob; 0 in the air or while hacking).
unsigned char room_geeko_lift(unsigned char hacking);

// hacking: draw the hack pose; blinks while invulnerable.
void room_geeko_draw(unsigned char hacking);

#endif // ROOM_GEEKO_H
