#include <string.h>
#include <neslib.h>
#include <nesdoug.h>
#include <mapper.h>

#include "gfx.h"
#include "hud.h"
#include "palettes.h"
#include "progress.h"
#include "screens.h"
#include "tuning.h"

#include "street.h"      // generated from assets/street.txt by tools/street.py

#define TILE_EMPTY         0x00   // font space: black

#define STR_(x)            #x
#define STR(x)             STR_(x)   // a tuning.h number as text, so the briefing cannot drift from it

// The race street (assets/street.txt, two screens wide: one nametable each): rows 0..3 are the HUD and
// blank, the street fills rows 4..29. `base_addr` is NTADR_A(0, 0) or NTADR_B(0, 0).
void background_draw(unsigned int base_addr) {
    unsigned char nt = (base_addr >> 10) & 1;

    vram_adr(base_addr);
    vram_fill(TILE_EMPTY, 4 * 32);
    set_prg_8000(STREET_BANK);           // the street tables are not in the fixed region (the music engine switches back and forth itself)
    vram_write(street_nt[nt], sizeof street_nt[nt]);
    vram_adr(base_addr + 0x3c0);
    vram_write(street_attr[nt], sizeof street_attr[nt]);
}

void title_screen_draw(void) {
    ppu_off();

    // Clear Nametable 0
    vram_adr(NTADR_A(0, 0));
    vram_fill(TILE_EMPTY, 1024);

    background_draw(NTADR_A(0, 0));

    // The buildings would hide the text: black above the road, and the attribute rows of the text
    // (0..19) back to palette 0, white.
    vram_adr(NTADR_A(0, 4));
    vram_fill(TILE_EMPTY, 14 * 32);
    vram_adr(0x23c0);
    vram_fill(0, 40);

    // Title Banners (font tiles are indexed by ASCII; see tools/build_chr.py for the glyphs)
    vram_adr(NTADR_A(7, 4));
    vram_write("HACK TO THE FUTURE", 18);

    vram_adr(NTADR_A(9, 6));
    vram_write("GEEKO MCFLY '85", 15);

    vram_adr(NTADR_A(4, 8));
    vram_write("OPENSUSE HACK WEEK 26", 21);

    vram_adr(NTADR_A(2, 11));
    vram_write("\"WHERE WE GO, NO ROADS!\"", 24);

    vram_adr(NTADR_A(8, 16));
    vram_write("PRESS START OR A", 16);

    vram_adr(NTADR_A(7, 18));
    vram_write("A: JUMP    B: DUCK", 18);

    vram_adr(NTADR_A(8, 19));
    vram_write("UP/DOWN: MOVE", 13);

    ppu_on_all();
}

void game_over_show(unsigned char finished) {
    static char buf[5];

    // Rendering off: this is more text than the VRAM buffer can flush in one vblank.
    gfx_screen_off();
    if (finished) gfx_wipe(3);           // came from the map: wipe it (the HUD stays)
    if (finished) {
        vram_adr(NTADR_A(8, 6));
        vram_write("TO BE CONTINUED", 15);
    } else {
        vram_adr(NTADR_A(11, 6));
        vram_write("GAME OVER", 9);
    }
    vram_adr(NTADR_A(10, 8));
    vram_write("SCORE ", 6);
    hud_num5(score, buf);
    vram_write(buf, 5);
    vram_adr(NTADR_A(7, 9));
    vram_write("RANK ", 5);
    vram_write(rank_name(), 13);
    vram_adr(NTADR_A(7, 11));
    vram_write("PRESS A TO RESTART", 18);
    ppu_on_all();
}

void result_card_draw(unsigned char clean, unsigned char hacked, unsigned char total) {
    static char buf[5];
    unsigned int secs = race_frames / 60;

    gfx_screen_off();
    gfx_wipe(3);                         // the HUD rows stay

    vram_adr(NTADR_A(8, 6));
    vram_write("INSTALL COMPLETE", 16);

    vram_adr(NTADR_A(8, 8));
    vram_write("RACE TIME ", 10);
    buf[0] = '0' + secs / 60;
    buf[1] = ':';
    buf[2] = '0' + (secs % 60) / 10;
    buf[3] = '0' + secs % 10;
    vram_write(buf, 4);

    vram_adr(NTADR_A(8, 9));
    vram_write("TERMINALS ", 10);
    buf[0] = '0' + hacked;
    buf[1] = '/';
    buf[2] = '0' + total;
    vram_write(buf, 3);

    vram_adr(NTADR_A(8, 10));
    if (clean) {
        vram_write("CLEAN ROOM BONUS", 16);
    } else {
        vram_write("HIT: NO BONUS", 13);
    }

    vram_adr(NTADR_A(8, 12));
    vram_write("SCORE ", 6);
    hud_num5(score, buf);
    vram_write(buf, 5);

    vram_adr(NTADR_A(8, 13));
    vram_write("RANK  ", 6);
    vram_write(rank_name(), 13);

    vram_adr(NTADR_A(6, 16));
    vram_write("PRESS A TO CONTINUE", 19);

    ppu_on_all();
}

// Text at (col, row), its length counted by the compiler.
static void put(unsigned char col, unsigned char row, const char *s) {
    vram_adr(NTADR_A(col, row));
    vram_write(s, strlen(s));
}

void brief_show(unsigned char epoch, unsigned char room) {
    static char head[16];

    gfx_screen_off();
    pal_bg(room_bg_palette[0]);          // black, also when coming from the warp
    gfx_wipe(3);                         // the HUD rows stay

    strcpy(head, room ? "LEVEL _: ROOM" : "LEVEL _: STREET");
    head[6] = '1' + epoch;
    if (room && epoch >= 4) strcpy(head + 9, "BOSS");
    put(room ? 9 : 8, 4, head);

    if (room && epoch >= 4) {
        put(2, 7,  "HACK A TERMINAL: EYE OPENS");
        put(2, 8,  "THEN TAP B TO LICK THE EYE");
        put(2, 10, "D-PAD: RUN    A: JUMP");
        put(2, 12, STR(BOSS_HITS_PER_WINDOW) " HITS SHUT THE EYE AGAIN");
        put(2, 13, STR(BOSS_HP) " HITS BEAT THE MAINFRAME");
        put(2, 15, "FOE HIT: -" STR(ROOM_HIT_TIME_PENALTY_S) " SEC, NO BONUS");
        hud_draw_static(2);              // BOSS, not HACK
        hud_update(1, 0, 0);
    } else if (room) {
        put(2, 7,  "HACK ALL TERMINALS");
        put(2, 8,  "THEN REACH THE OPEN GATE");
        put(2, 10, "D-PAD: RUN    A: JUMP");
        put(2, 11, "STAND AT A TERMINAL AND");
        put(2, 12, "HOLD B TO HACK IT");
        put(2, 14, "HACKED: +" STR(TERMINAL_POINTS) " PTS, +" STR(HACK_TIME_BONUS_S) " SEC");
        put(2, 15, "CLEAN ROOM: +" STR(CLEAN_ROOM_POINTS) " PTS");
        put(2, 16, "FOE HIT: -" STR(ROOM_HIT_TIME_PENALTY_S) " SEC, NO BONUS");
        hud_draw_static(1);              // HACK, not SPD, and the room's year
        hud_update(1, 0, 0);
    } else {
        put(2, 7,  "REACH " STR(MPH_WARP) " MPH TO TIME WARP");
        put(2, 9,  "UP/DOWN: CHANGE LANE");
        put(2, 10, "A: JUMP    B: DUCK");
        put(2, 11, "HOLD RIGHT: GO FASTER");
        put(2, 13, "CRASH: -" STR(CRASH_MPH_LOSS) " MPH, -" STR(HIT_TIME_PENALTY_S) " SEC");
        put(2, 15, "DODGE: +" STR(DODGE_POINTS) " PTS EACH");
        put(2, 16, "KEEP DODGING: SCORE UP TO X" STR(MULT_MAX));
        put(2, 17, "A CRASH RESETS THE BONUS");
    }
    put(2, 20, "CLOCK AT ZERO: GAME OVER");
    put(8, 25, "PRESS A OR START");

    ppu_on_all();
}
