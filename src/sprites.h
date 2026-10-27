#ifndef SPRITES_H
#define SPRITES_H

// Metasprite format: dx, dy, tile, attribute (palette, flip, priority)
// Terminated by 128 (0x80)

// Geeko McFly - Standing / Riding (16x16 px, 4 hardware sprites)
static const unsigned char GeekoRide[] = {
    0,  0, 0x00, 0,
    8,  0, 0x01, 0,
    0,  8, 0x02, 0,
    8,  8, 0x03, 0,
    128
};

// Geeko McFly - Crouching / Ducking (16x16 px, 4 hardware sprites)
// Same 16x16 cell as riding: the board is in the same rows, only the body is squashed
static const unsigned char GeekoDuck[] = {
    0,  0, 0x04, 0,
    8,  0, 0x05, 0,
    0,  8, 0x06, 0,
    8,  8, 0x07, 0,
    128
};

// The same two poses facing left: tiles mirrored in place (flip attribute 0x40, columns swapped)
static const unsigned char GeekoRideL[] = {
    8,  0, 0x00, 0x40,
    0,  0, 0x01, 0x40,
    8,  8, 0x02, 0x40,
    0,  8, 0x03, 0x40,
    128
};

static const unsigned char GeekoDuckL[] = {
    8,  0, 0x04, 0x40,
    0,  0, 0x05, 0x40,
    8,  8, 0x06, 0x40,
    0,  8, 0x07, 0x40,
    128
};

// Obstacle 1: Software Bug / Glitch (16x16 px, palette 2)
static const unsigned char SprBug[] = {
    0, 0, 0x10, 2,
    8, 0, 0x11, 2,
    0, 8, 0x12, 2,
    8, 8, 0x13, 2,
    128
};

// Obstacle 2: Traffic cone (16x16 px, palette 1)
static const unsigned char SprCone[] = {
    0, 0, 0x14, 1,
    8, 0, 0x15, 1,
    0, 8, 0x16, 1,
    8, 8, 0x17, 1,
    128
};

// Obstacle 3: Airborne Flying Drone (16x16 px, palette 2)
static const unsigned char SprDrone[] = {
    0, 0, 0x18, 2,
    8, 0, 0x19, 2,
    0, 8, 0x1A, 2,
    8, 8, 0x1B, 2,
    128
};

// Room foes (16x16 px, first drafts): popup window, falling ceiling tile, malware padlock, phishing hook, bot
static const unsigned char SprPopup[] = {
    0, 0, 0x28, 2,   8, 0, 0x29, 2,   0, 8, 0x2A, 2,   8, 8, 0x2B, 2,
    128
};
static const unsigned char SprCeiling[] = {
    0, 0, 0x2C, 1,   8, 0, 0x2D, 1,   0, 8, 0x2E, 1,   8, 8, 0x2F, 1,
    128
};
static const unsigned char SprPadlock[] = {
    0, 0, 0x30, 1,   8, 0, 0x31, 1,   0, 8, 0x32, 1,   8, 8, 0x33, 1,
    128
};
static const unsigned char SprHook[] = {
    0, 0, 0x34, 3,   8, 0, 0x35, 3,   0, 8, 0x36, 3,   8, 8, 0x37, 3,
    128
};
static const unsigned char SprBot[] = {
    0, 0, 0x38, 2,   8, 0, 0x39, 2,   0, 8, 0x3A, 2,   8, 8, 0x3B, 2,
    128
};

// Geeko's shadow on the road while he jumps (16x8 px, palette 1)
static const unsigned char SprShadow[] = {
    0, 0, 0x22, 1,
    8, 0, 0x23, 1,
    128
};

// 88 MPH Fire Trail (8x8 px, palette 3)
static const unsigned char SprFireTrail[] = {
    0, 0, 0x20, 3,
    128
};

// Crash Particle Burst (8x8 px, palette 3)
static const unsigned char SprCrash[] = {
    0, 0, 0x21, 3,
    128
};

#endif // SPRITES_H
