#include <neslib.h>
#include <famitone2.h>

#include "sfx.h"

// Sound effect ids: the song order in assets/audio/sfx.txt.
#define SFX_JUMP    0
#define SFX_DUCK    1
#define SFX_BEEP    2
#define SFX_WARP    3
#define SFX_CRASH   4

// FamiTone2 effect slots (0..3): one effect at a time per slot, so effects on the same APU
// channel share a slot and the newer one replaces the older.
#define SLOT_PULSE1   0
#define SLOT_PULSE2   1
#define SLOT_TRIANGLE 2
#define SLOT_NOISE    3

#define NO_TRACK 0xff

extern const unsigned char music_intro[], music_room[], music_street[], music_room2[], music_boss[], music_over[];
extern const unsigned char sounds_data[];

// MUSIC_*: the bank each track is in (assets/audio.s) and its data. The engine runs from the NMI and switches to the
// bank itself.
static const struct { unsigned char bank; const unsigned char *data; } tracks[] = {
    { 0, music_intro }, { 1, music_room }, { 2, music_street }, { 3, music_room2 }, { 4, music_boss }, { 0, music_over },
};

static unsigned char music_playing = NO_TRACK;

void sfx_init(void) {
    sounds_init(sounds_data);
}

void sfx_music(unsigned char track) {
    if (track == music_playing) return;
    music_playing = track;
    music_stop();
    banked_music_init(tracks[track].bank, tracks[track].data);
    music_play(0);
}

void sfx_pause(unsigned char on) {
    music_pause(on);
    sfx_beep();
}


void sfx_jump(void)  { sfx_play(SFX_JUMP,  SLOT_PULSE1); }
void sfx_duck(void)  { sfx_play(SFX_DUCK,  SLOT_PULSE1); }
void sfx_beep(void)  { sfx_play(SFX_BEEP,  SLOT_PULSE2); }
void sfx_warp(void)  { sfx_play(SFX_WARP,  SLOT_TRIANGLE); }
void sfx_crash(void) { sfx_play(SFX_CRASH, SLOT_NOISE); }
