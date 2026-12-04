#ifndef SPRITES_H
#define SPRITES_H

// Metasprite format: dx, dy, tile, attribute (palette, flip, priority)
// Terminated by 128 (0x80)

// Geeko McFly - Standing / Riding (16x16 px, 4 hardware sprites): the map's still one
static const unsigned char GeekoRide[] = {
    0,  0, 0x00, 0,
    8,  0, 0x01, 0,
    0,  8, 0x02, 0,
    8,  8, 0x03, 0,
    128
};

// The other Geeko poses (ducking, facing left, the idle animation) are drawn tile by tile in geeko.c.

// Obstacle 1: Software Bug / Glitch (16x16 px, palette 2: dark brown legs, yellow body)
static const unsigned char SprBug[] = {
    0, 0, 0x10, 2,
    8, 0, 0x11, 2,
    0, 8, 0x12, 2,
    8, 8, 0x13, 2,
    128
};

// Obstacle 2: Traffic cone (16x16 px, palette 3: red outline, orange body, white bands)
static const unsigned char SprCone[] = {
    0, 0, 0x14, 3,
    8, 0, 0x15, 3,
    0, 8, 0x16, 3,
    8, 8, 0x17, 3,
    128
};

// Obstacle 3: Airborne Flying Drone (16x16 px, palette 1: black shading, cyan body, white rim)
static const unsigned char SprDrone[] = {
    0, 0, 0x18, 1,
    8, 0, 0x19, 1,
    0, 8, 0x1A, 1,
    8, 8, 0x1B, 1,
    128
};

// Room foes (16x16 px, first drafts): popup window, falling ceiling tile, malware padlock, phishing hook, bot
static const unsigned char SprPopup[] = {
    0, 0, 0x28, 2,   8, 0, 0x29, 2,   0, 8, 0x2A, 2,   8, 8, 0x2B, 2,
    128
};
static const unsigned char SprCeiling[] = {
    0, 0, 0x2C, 2,   8, 0, 0x2D, 2,   0, 8, 0x2E, 2,   8, 8, 0x2F, 2,
    128
};
static const unsigned char SprPadlock[] = {
    0, 0, 0x30, 2,   8, 0, 0x31, 2,   0, 8, 0x32, 2,   8, 8, 0x33, 2,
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

// Ceiling camera (16x8 px, palette 1: black, cyan, white): decoration in every room (assets/rooms.txt 'v'), the
// right tile carries the recording light, which blinks (src/room.c draw_cams(), CAM_BLINK_FRAMES).
static const unsigned char SprCam[] = {
    0, 0, 0x0C, 1,
    8, 0, 0x0D, 1,
    128
};
static const unsigned char SprCamOn[] = {
    0, 0, 0x0C, 1,
    8, 0, 0x0E, 1,
    128
};

// Geeko's shadow on the road while he jumps (16x8 px, palette 1: 1 black)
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
