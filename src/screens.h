#ifndef SCREENS_H
#define SCREENS_H

// Full-screen layouts: the scrolling background and the title / game-over text. Code and data are in
// BANK_SCREENS (banks.h); these functions switch to it.

// Draw sky, mountains, road and bedrock into the nametable at base_addr (NTADR_A / NTADR_B).
// Rows 0-2 are left alone for the HUD. Rendering must be off.
void background_draw(unsigned int base_addr);

// Turns rendering off, draws the title screen, turns rendering back on.
void title_screen_draw(void);

// The credits (music and street art authors and licenses), a blank screen of text. Turns rendering off
// and on again.
void credits_show(void);

// Replace the track name of the credits' sound test (MUSIC_*, src/sfx.h); rendering is on (VRAM buffer).
void credits_track_show(unsigned char track);

// The game-over screen (GAME OVER, score, rank, PRESS START TO RESTART; main.c ignores the pad for
// GAMEOVER_LOCK_FRAMES first) over the sky through the direct writes (turns rendering off and on again).
void game_over_show(unsigned char finished);   // finished: TO BE CONTINUED instead of GAME OVER

// The card after a room: terminals, race time, clean-room bonus, score, rank. Turns rendering off
// and on again.
void result_card_draw(unsigned char clean, unsigned char hacked, unsigned char total);

// The briefing before a part of a level (epoch 0-3): the street race (room = 0, after the time map) or
// the room (room = 1, after the warp), with its goal, the controls, the points and the penalties
// (numbers from tuning.h). The room's also redraws the HUD for a room, in the room's year. Turns
// rendering off and on again.
void brief_show(unsigned char epoch, unsigned char room);

#endif // SCREENS_H
