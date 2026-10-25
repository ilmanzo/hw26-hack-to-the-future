#ifndef GAME_H
#define GAME_H

// Constants and types shared by more than one module.

#define GROUND_Y           155    // Geeko's start lane in the race (screen Y of the sprite's top, standing)
#define GEEKO_X            36     // Fixed horizontal screen position

// PPU control value the game runs with (neslib's bank_spr(1), bank_bg(0), NMI on); the HUD's scroll IRQ
// rewrites it with the nametable bit of the scroll.
#define PPU_CTRL_BASE      0x88

// Axis-aligned collision box. Layout matches what nesdoug's check_collision() reads:
// the first four bytes of both arguments must be x, y, width, height.
struct Box {
    unsigned char x;
    unsigned char y;
    unsigned char width;
    unsigned char height;
};

// A triangle wave: 0 up to amp (at most 127) and back to 0 as phase runs 0..255. Foes use it to bob up and down.
static inline unsigned char tri_wave(unsigned char phase, unsigned char amp) {
    unsigned char p = phase < 128 ? phase : 255 - phase;
    return (unsigned char)(((unsigned int)p * amp) >> 7);
}

#endif // GAME_H
