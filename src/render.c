#include <neslib.h>
#include <nesdoug.h>

#include "game.h"
#include "hero.h"
#include "hud.h"
#include "map.h"
#include "obstacles.h"
#include "player.h"
#include "progress.h"
#include "render.h"
#include "room.h"
#include "sprites.h"

static unsigned char fire_trail_frame = 0;

// 88 MPH fire trail behind the hoverboard; the second flame flickers.
static void fire_trail_draw(void) {
    unsigned char py = player_y() - player_lift();      // the trail follows the board

    ++fire_trail_frame;
    oam_meta_spr(GEEKO_X - 12, py + 7, SprFireTrail);
    if (fire_trail_frame & 2) {
        oam_meta_spr(GEEKO_X - 20, py + 8, SprFireTrail);
    }
}

void render_all_sprites(unsigned char crashed) {
    oam_clear();

    // OAM order = priority, and also depth: obstacles nearer than Geeko (lower on the road) cover him,
    // Geeko covers the farther ones. The PPU drops sprites past 8 per scanline, lowest priority first.
    // Geeko is 2 tiles wide, so 2 obstacles (2 tiles each) + Geeko + shadow + fire trail can pass 8:
    // draw the cosmetic sprites last so they are the ones that get dropped.
    obstacles_draw(1);
    player_draw(crashed);
    obstacles_draw(0);
    player_draw_shadow();
    if (mph >= MPH_WARP) {
        fire_trail_draw();
    }
}

void render_room_sprites(unsigned char hacking) {
    oam_clear();
    room_draw_foes();
    hero_draw(hacking);
}

void render_clear(void) {
    oam_clear();
}

void render_map_sprites(unsigned char epoch, unsigned char timer) {
    oam_clear();
    map_draw_geeko(epoch, timer);
}
