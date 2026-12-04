#include <neslib.h>
#include <nesdoug.h>

#include "game.h"
#include "hud.h"
#include "map.h"
#include "obstacles.h"
#include "race_geeko.h"
#include "progress.h"
#include "render.h"
#include "room.h"
#include "sprites.h"

// The two flames of the fire trail, behind the board (rows 10-15 of the sprite): x and y from Geeko; the far one flickers.
#define FIRE_TRAIL_DX      12
#define FIRE_TRAIL_DY      7
#define FIRE_TRAIL2_DX     20
#define FIRE_TRAIL2_DY     8
#define FIRE_FLICKER_BIT   2

// The hit shake takes the four corners in turn: bit 0 of the invulnerability counter shakes x, bit 1 y.
#define SHAKE_X_BIT        1
#define SHAKE_Y_BIT        2

static unsigned char fire_trail_frame = 0;

// 88 MPH fire trail behind the hoverboard; the second flame flickers.
static void fire_trail_draw(void) {
    unsigned char py = race_geeko_y() - geeko_lift(&race_geeko, race_geeko.crouched);      // the trail follows the board

    ++fire_trail_frame;
    oam_meta_spr(GEEKO_X - FIRE_TRAIL_DX, py + FIRE_TRAIL_DY, SprFireTrail);
    if (fire_trail_frame & FIRE_FLICKER_BIT) {
        oam_meta_spr(GEEKO_X - FIRE_TRAIL2_DX, py + FIRE_TRAIL2_DY, SprFireTrail);
    }
}

void render_all_sprites(unsigned char crashed) {
    oam_clear();
    hud_split_sprite();         // slot 0, for the HUD split

    // OAM order = priority, and also depth: obstacles nearer than Geeko (lower on the road) cover him,
    // Geeko covers the farther ones. The PPU drops sprites past 8 per scanline, lowest priority first.
    // Geeko is 2 tiles wide, so 2 obstacles (2 tiles each) + Geeko + shadow + fire trail can pass 8:
    // draw the cosmetic sprites last so they are the ones that get dropped.
    obstacles_draw(1);
    race_geeko_draw(crashed);
    obstacles_draw(0);
    race_geeko_draw_shadow();
    if (mph >= MPH_WARP) {
        fire_trail_draw();
    }
}

void render_room_sprites(unsigned char hacking) {
    oam_clear();
    room_draw(hacking);
}

unsigned char shake_x = 0, shake_y = 0;

void render_shake_update(unsigned char active) {
    unsigned char left = invuln > INVULN_FRAMES - SHAKE_FRAMES ? invuln - (INVULN_FRAMES - SHAKE_FRAMES) : 0;
    unsigned char amount = active ? (left * SHAKE_PX + SHAKE_FRAMES - 1) / SHAKE_FRAMES : 0;   // SHAKE_PX .. 1, 0 when over

    shake_x = (invuln & SHAKE_X_BIT) ? amount : 0;      // the four corners in turn: 0/0, x, y, x+y
    shake_y = (invuln & SHAKE_Y_BIT) ? amount : 0;
}

// The room's own shake: full SHAKE_PX left and back every 4 frames, x only (the split keeps the HUD still).
void render_shake_overload(unsigned char frames) {
    shake_x = (frames & 2) ? SHAKE_PX : 0;
    shake_y = 0;
}

extern unsigned char OAM_BUF[OAM_SPRITES * OAM_ENTRY_BYTES];   // neslib's sprite buffer

void render_shake_sprites(void) {
    unsigned char i;

    if (!shake_x && !shake_y) return;
    for (i = 0; i < OAM_SPRITES; ++i) {       // the background moved left and up: so do the sprites (not off the edge)
        unsigned char *s = OAM_BUF + i * OAM_ENTRY_BYTES;
        if (s[OAM_Y] < OAM_Y_HIDDEN && s[OAM_Y] >= shake_y && s[OAM_X] >= shake_x) {
            s[OAM_Y] -= shake_y;
            s[OAM_X] -= shake_x;
        }
    }
}

void render_clear(void) {
    oam_clear();
}

void render_map_sprites(unsigned char epoch, unsigned char timer) {
    oam_clear();
    map_draw_geeko(epoch, timer);
}
