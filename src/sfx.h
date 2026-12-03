#ifndef SFX_H
#define SFX_H

// Music and sound effects, both through FamiTone2 (neslib). Data lives in assets/audio/
// (regenerate with tools/export_audio.sh). Do not poke the APU registers directly: the engine
// rewrites every channel each frame.

void sfx_init(void);   // load the music and effect data; call once at boot

// The music tracks (assets/audio.s).
#define MUSIC_INTRO   0   // title, map, briefings, result card
#define MUSIC_ROOM    1   // hacking rooms, the 1st and 3rd era
#define MUSIC_STREET  2   // the race
#define MUSIC_ROOM2   3   // hacking rooms, the 2nd and 4th era
#define MUSIC_BOSS    4   // the boss room
#define MUSIC_OVER    5   // the game over screen
#define MUSIC_TRACKS  6   // how many there are: the credits' sound test steps through them

void sfx_music(unsigned char track);   // play the track from its start, unless it is already playing

void sfx_pause(unsigned char on);      // pause or unpause music with confirmation beep

void sfx_jump(void);
void sfx_duck(void);
void sfx_beep(void);
void sfx_warp(void);
void sfx_crash(void);

#endif // SFX_H
