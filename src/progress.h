#ifndef PROGRESS_H
#define PROGRESS_H

// Run progression: world scroll, speed in MPH, score, the clock. Written only by progress.c.
// A race lasts until 88 MPH (the time-warp trigger); a crash only slows Geeko and costs time, the
// only game over is the clock reaching 0. Balance numbers live in tuning.h.

#include "tuning.h"          // MPH_START, MPH_WARP

extern unsigned int  scroll_x;    // world scroll in pixels (wraps at 65536, nametables wrap at 512)
extern unsigned char speed_px;    // pixels scrolled per frame
extern unsigned char mph;
extern unsigned int  score;
extern unsigned int  hi_score;    // survives restarts, lost on power-off
extern unsigned int  dodges;      // obstacles passed untouched this game
extern unsigned char mult;        // score multiplier, 1..MULT_MAX
extern unsigned int  time_left;   // the clock, in frames (16 bits: 65535 frames = 1092 s at most)
extern unsigned char paused;      // Start pressed in the race or a room: the game is frozen
extern unsigned char invuln;      // frames of invulnerability left after a hit
extern unsigned char epoch;       // 0-3: the era being played (the race before it, the room in it); 4: the boss
extern unsigned char year_idx;    // index into the year names, see year_text()
extern unsigned int  race_frames; // frames of the current race (for the result card)

void progress_reset(void);        // new game: score 0, full clock, first race
void race_start(void);            // new race: MPH_START, scroll 0; score and clock carry over

// One race frame: scroll, speed, score ticks. boost (Right held): the MPH climb BOOST_MULT times faster.
void progress_update(unsigned char boost);

void progress_hit(unsigned char penalty_s);   // any hit: lose penalty_s seconds, start the invulnerability
void progress_crash(void);        // race crash: a hit, plus lose speed, multiplier back to 1
void progress_room_start(void);   // entering a room: no invulnerability left over
void progress_dodge(void);        // an obstacle passed untouched: streak, multiplier, points

void score_add(unsigned int points);   // saturates at 65535
void clock_add(unsigned char seconds); // saturates at TIME_MAX_S
void clock_sub(unsigned char seconds); // saturates at 0
unsigned char clock_tick(void);        // one frame (race or room): the clock and the invulnerability count down;
                                       // returns 0 once the clock has run out

// Call once when the run ends: updates the hi-score.
void progress_game_over(void);

#define RANK_NAME_LEN 13
const char *rank_name(void);      // RANK_NAME_LEN characters, padded, from the score
const char *year_text(void);      // 4 characters, from year_idx
unsigned int year_value(unsigned char idx);   // 1985, 1990, 2000, 2010, 2020

#endif // PROGRESS_H
