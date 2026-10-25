#ifndef PLAYER_H
#define PLAYER_H

#include "game.h"

// Geeko in the race: input (Up/Down across the road, A jump, B duck), jump physics, hitbox and drawing.
// State is private to player.c.

void player_reset(void);

// One frame of input + physics. pad = buttons held, pad_new = buttons pressed this frame.
void player_update(unsigned char pad, unsigned char pad_new);

void player_get_box(struct Box *box);

// crashed: draw the crash pose and burst (first frames after a hit); otherwise Geeko blinks while
// invulnerable.
void player_draw(unsigned char crashed);

// Screen Y of the sprite's top edge (the hoverboard bob is not included).
unsigned char player_y(void);

// How far the board floats above the lane in the drawing (the hover bob), px.
unsigned char player_lift(void);

// The lane: the sprite's top y when standing on the road at this depth (also while jumping).
unsigned char player_lane(void);

// The shadow on the lane, drawn while Geeko is in the air.
void player_draw_shadow(void);

#endif // PLAYER_H
