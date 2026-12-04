#ifndef RACE_GEEKO_H
#define RACE_GEEKO_H

#include "game.h"
#include "geeko.h"

// Geeko in the race: input (Up/Down across the road, A jump, B duck), jump physics, hitbox and drawing.
// The body is race_geeko, shared through geeko.h (the renderer reads it for the hover bob).

extern struct Geeko race_geeko;

void race_geeko_reset(void);

// One frame of input + physics. pad = buttons held, pad_new = buttons pressed this frame.
void race_geeko_update(unsigned char pad, unsigned char pad_new);

void race_geeko_get_box(struct Box *box);

// crashed: draw the crash pose and burst (first frames after a hit); otherwise Geeko blinks while
// invulnerable.
void race_geeko_draw(unsigned char crashed);

// Screen Y of the sprite's top edge (the hoverboard bob is not included).
unsigned char race_geeko_y(void);

// The lane: the sprite's top y when standing on the road at this depth (also while jumping).
unsigned char race_geeko_lane(void);

// The shadow on the lane, drawn while Geeko is in the air.
void race_geeko_draw_shadow(void);

#endif // RACE_GEEKO_H
