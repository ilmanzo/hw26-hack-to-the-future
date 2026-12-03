#pragma clang section text=".prg_rom_2.text" rodata=".prg_rom_2.rodata"   // BANK_SCREENS, see banks.h

#include <string.h>
#include <neslib.h>
#include <nesdoug.h>
#include <mapper.h>

#include "banks.h"
#include "game.h"
#include "gfx.h"
#include "hud.h"
#include "palettes.h"
#include "progress.h"
#include "screens.h"
#include "sfx.h"         // MUSIC_*: the sound test picks these in order
#include "tuning.h"

#include "street.h"      // generated from assets/street.txt by tools/street.py
#include "title.h"       // generated from assets/title_geeko.png by tools/title_art.py

#define CREDITS_COL        1
#define CREDITS_ROW        3
#define TRACK_ROW          24     // the sound test's name: a blank row above, the PRESS A line at row 27
#define TRACK_COL          15     // the name's first tile, inside the "( ... )"
#define TRACK_NAME_LEN     6      // every name is padded to this, so a new one overwrites the old
#define TILE_EMPTY         0x00   // font space: black
#define RACE_TIME_CHARS    4      // "M:SS"
#define TERMINALS_CHARS    3      // "N/M"
#define TITLE_ART_COL      20     // the picture's top-left tile (even: the attribute grid)
#define TITLE_ART_ROW      2

// The title and game over picture's palette (assets/title.h): sub-palette 0 draws the font white, 1 orange,
// 2 green, 3 white.
#define TITLE_INK_WHITE    0
#define TITLE_INK_ORANGE   1
#define TITLE_INK_GREEN    2

// The credits' lines are coloured by a leading code (1-4: the sub-palettes of text_bg_palette), not written.
#define INK_PROSE          "\1"
#define INK_VALUE          "\2"
#define INK_HEAD           "\3"
#define INK_ALERT          "\4"

#define STR_(x)            #x
#define STR(x)             STR_(x)   // a tuning.h number as text, so the briefing cannot drift from it

// The race street (assets/street.txt, two screens wide: one nametable each): rows 0..3 are the HUD and
// blank, the street fills rows 4..29. `base_addr` is NTADR_A(0, 0) or NTADR_B(0, 0).
BANK_FN void background_draw_b(unsigned int base_addr) {
    unsigned char nt = (base_addr >> 10) & 1;

    vram_adr(base_addr);
    vram_fill(TILE_EMPTY, 3 * 32);
    vram_fill(TILE_HUD_RULE, 32);        // row 3: the rule under the HUD (the street scrolls from the line below it)
    vram_write(street_nt[nt], sizeof street_nt[nt]);
    vram_adr(base_addr + 0x3c0);
    vram_write(street_attr[nt], sizeof street_attr[nt]);
}

// The surfing Geeko of the Hack Week 26 banner (assets/title_geeko.png, tools/title_art.py) top right: his
// tiles are 0x80-0xFF of a CHR-RAM bank of their own, switched in here; gfx_screen_off() puts the game's
// back before the next screen. Used on the title screen and the game over / continue screen.
static void title_art_draw_b(unsigned char row) {
    unsigned char r, c;

    set_chr_bank(CHR_BANK_TITLE);
    pal_bg(title_bg_palette);

    for (r = 0; r < TITLE_ART_ROWS; ++r) {
        vram_adr(NTADR_A(TITLE_ART_COL, row + r));
        vram_write(title_art_nt + r * TITLE_ART_COLS, TITLE_ART_COLS);
    }
    for (r = 0; r < TITLE_ART_ROWS / 2; ++r) {
        for (c = 0; c < TITLE_ART_COLS / 2; ++c) {
            gfx_attr_set(TITLE_ART_COL + 2 * c, row + 2 * r, title_art_attr[r * (TITLE_ART_COLS / 2) + c]);
        }
    }
    gfx_attr_flush();
}

BANK_FN void title_screen_draw_b(void) {
    gfx_screen_off();
    gfx_wipe(0);
    title_art_draw_b(TITLE_ART_ROW);

    // Font tiles are indexed by ASCII (tools/build_chr.py); the attribute sets the ink of each line.
    TEXT_AT_PAL(1, 6, "HACK TO THE FUTURE", TITLE_INK_ORANGE);
    TEXT_AT_PAL(1, 9, "OPENSUSE", TITLE_INK_WHITE);
    TEXT_AT_PAL(1, 10, "HACK WEEK 26", TITLE_INK_WHITE);

    TEXT_AT_PAL(8, 18, "PRESS START OR A", TITLE_INK_GREEN);
    TEXT_AT_PAL(8, 20, "SELECT: CREDITS", TITLE_INK_GREEN);
    TEXT_AT_PAL(7, 23, "A: JUMP    B: DUCK", TITLE_INK_WHITE);
    TEXT_AT_PAL(8, 24, "UP/DOWN: MOVE", TITLE_INK_WHITE);
    TEXT_AT_PAL(4, 27, "\"WHERE WE GO, NO ROADS!\"", TITLE_INK_ORANGE);
    gfx_attr_flush();

    ppu_on_all();
}

BANK_FN void game_over_show_b(unsigned char finished) {
    static char buf[SCORE_DIGITS];

    // Rendering off: this is more text than the VRAM buffer can flush in one vblank.
    gfx_screen_off();
    gfx_wipe(3);
    oam_clear();
    title_art_draw_b(4);

    if (finished) {
        TEXT_AT_PAL(1, 6, "TO BE CONTINUED", TITLE_INK_ORANGE);
    } else {
        TEXT_AT_PAL(1, 6, "GAME OVER", TITLE_INK_ORANGE);
    }
    TEXT_AT(1, 8, "SCORE ");
    hud_digits(score, buf, SCORE_DIGITS);
    vram_write(buf, sizeof buf);
    gfx_attr_text(1, 8, sizeof("SCORE ") - 1 + SCORE_DIGITS, TITLE_INK_WHITE);
    TEXT_AT(1, 9, "RANK ");
    vram_write(rank_name(), RANK_NAME_LEN);
    gfx_attr_text(1, 9, sizeof("RANK ") - 1 + RANK_NAME_LEN, TITLE_INK_WHITE);
    TEXT_AT_PAL(5, 20, "PRESS START TO RESTART", TITLE_INK_GREEN);
    gfx_attr_flush();
    ppu_on_all();
}

BANK_FN void result_card_draw_b(unsigned char clean, unsigned char hacked, unsigned char total) {
    static char buf[SCORE_DIGITS];
    unsigned int secs = race_frames / FRAMES_PER_S;

    gfx_screen_off();
    pal_bg(text_bg_palette);
    gfx_wipe(3);                         // the HUD rows stay

    TEXT_AT_PAL(8, 6, "INSTALL COMPLETE", TEXT_HEAD);

    TEXT_AT(8, 8, "RACE TIME ");
    buf[0] = '0' + secs / 60;
    buf[1] = ':';
    buf[2] = '0' + (secs % 60) / 10;
    buf[3] = '0' + secs % 10;
    vram_write(buf, RACE_TIME_CHARS);
    gfx_attr_text(8, 8, sizeof("RACE TIME ") - 1 + RACE_TIME_CHARS, TEXT_VALUE);

    TEXT_AT(8, 9, "TERMINALS ");
    buf[0] = '0' + hacked;
    buf[1] = '/';
    buf[2] = '0' + total;
    vram_write(buf, TERMINALS_CHARS);
    gfx_attr_text(8, 9, sizeof("TERMINALS ") - 1 + TERMINALS_CHARS, TEXT_VALUE);

    if (clean) {
        TEXT_AT_PAL(8, 10, "CLEAN ROOM BONUS", TEXT_PROSE);
    } else {
        TEXT_AT_PAL(8, 10, "HIT: NO BONUS", TEXT_ALERT);
    }

    TEXT_AT(8, 12, "SCORE ");
    hud_digits(score, buf, SCORE_DIGITS);
    vram_write(buf, sizeof buf);
    gfx_attr_text(8, 12, sizeof("SCORE ") - 1 + SCORE_DIGITS, TEXT_VALUE);

    TEXT_AT(8, 13, "RANK  ");
    vram_write(rank_name(), RANK_NAME_LEN);
    gfx_attr_text(8, 13, sizeof("RANK  ") - 1 + RANK_NAME_LEN, TEXT_VALUE);

    TEXT_AT_PAL(6, 16, "PRESS A TO CONTINUE", TEXT_HEAD);
    gfx_attr_flush();

    ppu_on_all();
}

// The sound test's track names, padded to TRACK_NAME_LEN; keep in step with the MUSIC_* order of src/sfx.h.
static const char track_names[][TRACK_NAME_LEN] = { "INTRO ", "ROOM  ", "STREET", "ROOM2 ", "BOSS  ", "OVER  " };

// One line per row, each starting with its ink code (INK_*, not written); keep in step with the README's credits
// (the CC-BY 3.0 ones are a license duty).
static const char credits_text[] =
    INK_HEAD "CREDITS\n"
    INK_ALERT "MUSIC BY SHIRU8BIT, CC-BY 3.0\n"
    "\n"                                     // row 5: an attribute pair holds two rows, so lines of different inks need one
    INK_PROSE "DANGER STREETS, VOIDFILLER,\n"
    INK_PROSE "CAR CHASE (CONVERTED FOR NES)\n"
    INK_ALERT "MUSIC BY PHILLIP MILLER, CC0\n"
    "\n"
    INK_PROSE "NES 19 UPBEAT, NES 11 SOFT,\n"
    INK_PROSE "THEN LOUD, NES 07 JAZZ\n"
    INK_VALUE "STREET: 8-BIT CITY TILE SET\n"
    "\n"
    INK_PROSE "BY GNUDIST, CC0\n"
    "\n"
    INK_VALUE "FONT: PRESS START 2P\n"
    "\n"
    INK_PROSE "BY CODEMAN38, SIL OFL 1.1\n"
    INK_PROSE "ALL FROM OPENGAMEART.ORG\n"
    INK_PROSE "CC-BY 3.0: CREATIVECOMMONS.ORG/\n"
    INK_PROSE "LICENSES/BY/3.0";              // row 21; rows 22-23 stay blank before the sound test on row 24

BANK_FN void credits_show_b(void) {
    const char *p = credits_text;
    unsigned char row = CREDITS_ROW, n, i, ink;

    gfx_screen_off();
    pal_bg(text_bg_palette);
    gfx_wipe(0);
    while (*p) {
        ink = TEXT_PROSE;
        if (*p >= 1 && *p <= 4) ink = *p++ - 1;   // the line's ink code
        n = strcspn(p, "\n");
        if (n) {
            vram_adr(NTADR_A(CREDITS_COL, row));
            vram_write(p, n);
            for (i = 0; i < n; ++i) gfx_attr_set(CREDITS_COL + i, row, ink);
        }
        p += n;
        if (*p) ++p;                     // the line break
        ++row;
    }

    // The sound test: LEFT/RIGHT in main.c pick a track; this draws its name, which credits_track_show_b replaces.
    TEXT_AT_PAL(1, TRACK_ROW, "SOUND TEST  ( ", TEXT_HEAD);
    TEXT_AT_PAL(TRACK_COL + TRACK_NAME_LEN, TRACK_ROW, " )", TEXT_HEAD);
    vram_adr(NTADR_A(TRACK_COL, TRACK_ROW));
    vram_write(track_names[MUSIC_INTRO], TRACK_NAME_LEN);
    gfx_attr_text(TRACK_COL, TRACK_ROW, TRACK_NAME_LEN, TEXT_VALUE);

    TEXT_AT_PAL(8, 27, "PRESS A OR START", TEXT_HEAD);
    gfx_attr_flush();
    ppu_on_all();
}

// The track the sound test picked: its name only (rendering is on, so through the VRAM buffer).
BANK_FN void credits_track_show_b(unsigned char track) {
    multi_vram_buffer_horz(track_names[track], TRACK_NAME_LEN, NTADR_A(TRACK_COL, TRACK_ROW));
}

BANK_FN void brief_show_b(unsigned char epoch, unsigned char room) {
    static char head[16];

    gfx_screen_off();
    pal_bg(text_bg_palette);             // also when coming from the warp
    gfx_wipe(3);                         // the HUD rows stay

    strcpy(head, room ? TEXT_LIT("LEVEL _: ROOM") : TEXT_LIT("LEVEL _: STREET"));
    head[6] = '1' + epoch;
    if (room && epoch >= 4) strcpy(head + 9, TEXT_LIT("BOSS"));
    vram_adr(NTADR_A(room ? 9 : 8, 4));
    vram_write(head, strlen(head));
    gfx_attr_text(room ? 9 : 8, 4, strlen(head), TEXT_HEAD);

    if (room && epoch >= 4) {
        TEXT_AT_PAL(2, 7, "HACK A TERMINAL: EYE OPENS", TEXT_ALERT);
        TEXT_AT_PAL(2, 8, "THEN TAP B TO LICK THE EYE", TEXT_ALERT);
        TEXT_AT_PAL(2, 10, "D-PAD: RUN    A: JUMP", TEXT_VALUE);
        TEXT_AT_PAL(2, 12, STR(BOSS_HITS_PER_WINDOW) " HITS SHUT THE EYE AGAIN", TEXT_PROSE);
        TEXT_AT_PAL(2, 13, STR(BOSS_HP) " HITS BEAT THE MAINFRAME", TEXT_PROSE);
        TEXT_AT_PAL(2, 15, "FOE HIT: -" STR(ROOM_HIT_TIME_PENALTY_S) " SEC, NO BONUS", TEXT_ALERT);
        hud_draw_static(HUD_BOSS);              // BOSS, not HACK
        hud_update(1, 0, 0);
    } else if (room) {
        TEXT_AT_PAL(2, 7, "HACK ALL TERMINALS", TEXT_ALERT);
        TEXT_AT_PAL(2, 8, "THEN REACH THE OPEN GATE", TEXT_ALERT);
        TEXT_AT_PAL(2, 10, "D-PAD: RUN    A: JUMP", TEXT_VALUE);
        TEXT_AT_PAL(2, 11, "STAND AT A TERMINAL AND", TEXT_VALUE);
        TEXT_AT_PAL(2, 12, "HOLD B TO HACK IT", TEXT_VALUE);
        TEXT_AT_PAL(2, 14, "HACKED: +" STR(TERMINAL_POINTS) " PTS, +" STR(HACK_TIME_BONUS_S) " SEC", TEXT_PROSE);
        TEXT_AT_PAL(2, 15, "CLEAN ROOM: +" STR(CLEAN_ROOM_POINTS) " PTS", TEXT_PROSE);
        TEXT_AT_PAL(2, 16, "FOE HIT: -" STR(ROOM_HIT_TIME_PENALTY_S) " SEC, NO BONUS", TEXT_ALERT);
        hud_draw_static(HUD_ROOM);              // HACK, not SPD, and the room's year
        hud_update(1, 0, 0);
    } else {
        TEXT_AT_PAL(2, 7, "REACH " STR(MPH_WARP) " MPH TO TIME WARP", TEXT_ALERT);
        TEXT_AT_PAL(2, 9, "UP/DOWN: CHANGE LANE", TEXT_VALUE);
        TEXT_AT_PAL(2, 10, "A: JUMP    B: DUCK", TEXT_VALUE);
        TEXT_AT_PAL(2, 11, "HOLD RIGHT: GO FASTER", TEXT_VALUE);
        TEXT_AT_PAL(2, 13, "CRASH: -" STR(CRASH_MPH_LOSS) " MPH, -" STR(HIT_TIME_PENALTY_S) " SEC", TEXT_ALERT);
        TEXT_AT_PAL(2, 15, "DODGE: +" STR(DODGE_POINTS) " PTS EACH", TEXT_PROSE);
        TEXT_AT_PAL(2, 16, "KEEP DODGING: SCORE UP TO X" STR(MULT_MAX), TEXT_PROSE);
        TEXT_AT_PAL(2, 17, "A CRASH RESETS THE BONUS", TEXT_PROSE);
    }
    TEXT_AT_PAL(2, 20, "CLOCK AT ZERO: GAME OVER", TEXT_ALERT);
    TEXT_AT_PAL(8, 25, "PRESS A OR START", TEXT_HEAD);
    gfx_attr_flush();

    ppu_on_all();
}

#pragma clang section text="" rodata=""

void background_draw(unsigned int base_addr) { IN_BANK(BANK_SCREENS, background_draw_b(base_addr)); }
void title_screen_draw(void) { IN_BANK(BANK_SCREENS, title_screen_draw_b()); }
void game_over_show(unsigned char finished) { IN_BANK(BANK_SCREENS, game_over_show_b(finished)); }
void result_card_draw(unsigned char clean, unsigned char hacked, unsigned char total) {
    IN_BANK(BANK_SCREENS, result_card_draw_b(clean, hacked, total));
}
void credits_show(void) { IN_BANK(BANK_SCREENS, credits_show_b()); }
void credits_track_show(unsigned char track) { IN_BANK(BANK_SCREENS, credits_track_show_b(track)); }
void brief_show(unsigned char epoch, unsigned char room) { IN_BANK(BANK_SCREENS, brief_show_b(epoch, room)); }
