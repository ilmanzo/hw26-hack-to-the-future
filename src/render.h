#ifndef RENDER_H
#define RENDER_H

// Builds the OAM for one frame. This is the only place that decides draw order.
// crashed: crash pose and burst (first frames after a hit).
void render_all_sprites(unsigned char crashed);

// A room: foes, then Geeko (hacking: hack pose).
void render_room_sprites(unsigned char hacking);

// The time map: Geeko blinking over the next era.
void render_map_sprites(unsigned char epoch, unsigned char timer);

// Screen shake after a hit: during the first SHAKE_FRAMES of the invulnerability the whole screen (scroll
// and sprites) is shifted by 0..SHAKE_PX px, differently every frame, the amount shrinking to 1.
// Call render_shake_update() at the start of a frame (active: a state that counts the invulnerability
// down, the race or a room): shake_x / shake_y are then this frame's shift for hud_scroll(), and
// render_shake_sprites() moves the sprites by the same amount once the OAM is built.
extern unsigned char shake_x, shake_y;
void render_shake_update(unsigned char active);
void render_shake_sprites(void);

// The boss overload: the room (not the HUD) shakes for the frames given (room_status.overload). Call it
// instead of render_shake_update(), then hud_scroll_room(shake_x) instead of hud_scroll().
void render_shake_overload(unsigned char frames);

// No sprites (cards, the ending).
void render_clear(void);

#endif // RENDER_H
