#include <neslib.h>
#include <famitone2.h>

#include "banks.h"
#include "sfx.h"

// FamiTone2's banked music calls __get_prg_bank / __set_prg_bank, which llvm-mos' UNROM 512 mapper does not
// define (the MMC1 and MMC3 ones do): same job as its get_prg_bank() / set_prg_bank(), but touching only A, X
// and Y, as FamiTone2 expects (it keeps __rc2/__rc3 across the calls). The NMI re-writes _BANK_SHADOW to the
// register first thing, so an NMI between the shadow and the register write is safe.
asm(".zeropage _BANK_SHADOW\n"
    ".section .text.prg_bank_shim,\"ax\",@progbits\n"
    ".globl __get_prg_bank\n"
    "__get_prg_bank:\n"
    "  lda _BANK_SHADOW\n"
    "  and #$1f\n"
    "  rts\n"
    ".globl __set_prg_bank\n"
    "__set_prg_bank:\n"
    "  and #$1f\n"
    "  pha\n"
    "  lda _BANK_SHADOW\n"
    "  and #$e0\n"
    "  tsx\n"
    "  ora $101,x\n"
    "  sta _BANK_SHADOW\n"
    "  tay\n"
    "  sta __rom_poke_table,y\n"
    "  pla\n"
    "  rts\n");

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

// MUSIC_*: the track's data. All of them sit in BANK_AUDIO (assets/audio.s); the engine runs from the NMI,
// switches to it and puts the interrupted bank back.
static const unsigned char *const tracks[] = {
    [MUSIC_INTRO] = music_intro, [MUSIC_ROOM] = music_room, [MUSIC_STREET] = music_street,
    [MUSIC_ROOM2] = music_room2, [MUSIC_BOSS] = music_boss, [MUSIC_OVER] = music_over,
};
_Static_assert(sizeof tracks / sizeof tracks[0] == MUSIC_TRACKS, "one track per MUSIC_* id (src/sfx.h)");

static unsigned char music_playing = NO_TRACK;

void sfx_init(void) {
    sounds_init(sounds_data);
}

void sfx_music(unsigned char track) {
    if (track == music_playing) return;
    music_playing = track;
    music_stop();
    banked_music_init(BANK_AUDIO, tracks[track]);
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
