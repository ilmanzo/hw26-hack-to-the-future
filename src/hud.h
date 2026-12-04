#ifndef HUD_H
#define HUD_H

// Stationary HUD (nametable rows 1-2) above the scrolling playfield.
//
// The split is a sprite 0 hit (the UNROM 512 has no scanline IRQ): hud_scroll() waits for it right after the
// frame starts, about 31 scanlines of CPU time, then writes the scroll registers, so everything below the HUD
// scrolls. tests/smoke.lua asserts the scroll lands on scanline 31.

#define TILE_HUD_RULE 0x5F   // font "_": tools/build_chr.py draws it as a full-width line on the bottom pixel row, the HUD's border in nametable row 3

#define HUD_RACE   0    // the second row shows the speed
#define HUD_ROOM   1    // ... the terminals hacked
#define HUD_BOSS   2    // ... "BOSS" and its hit points instead of "HACK"

// Static text. Rendering must be off. in_room: HUD_RACE, HUD_ROOM or HUD_BOSS.
void hud_draw_static(unsigned char in_room);

// Show or hide the pause banner on HUD row 2. on: 1 = show "PAUSED: PRESS START TO RESUME",
// 0 = restore row 2 static text and queue digit updates. in_room: HUD_RACE, HUD_ROOM or HUD_BOSS.
void hud_pause_show(unsigned char on, unsigned char in_room);

// The last n decimal digits of v into buf, zero padded (no terminator).
void hud_digits(unsigned int v, char *buf, unsigned char n);
#define SCORE_DIGITS 5

// Refresh clock, multiplier, speed (or terminals), score and hi-score through the VRAM buffer (safe
// while rendering). hacked / total: terminals, only used in a room.
void hud_update(unsigned char in_room, unsigned char hacked, unsigned char total);

// Start-of-frame scroll registers and the split for this frame. scrolling = scroll_x below the HUD (the race
// has put hud_split_sprite() in the OAM: without it this waits for ever); otherwise the whole screen stays at
// 0. shake_x / shake_y (px, 0 or more): the whole screen, HUD included, is shifted left and up by them (the
// screen shake, see render.h). Call it right after ppu_wait_nmi(), before the frame's work.
void hud_scroll(unsigned char scrolling, unsigned char shake_x, unsigned char shake_y);

// The boss overload: the HUD stays still, the room below the rule shakes by x. The room draw must have put
// hud_split_sprite() in the OAM (boss.c does it while the overload runs).
void hud_scroll_room(unsigned char x);

// Sprite 0, for the race: first in the OAM (right after oam_clear()).
void hud_split_sprite(void);

// Show a year (4 digits) in the HUD's year field, through the VRAM buffer (the warp rolls it).
void hud_year_show(unsigned int year);

#endif // HUD_H
