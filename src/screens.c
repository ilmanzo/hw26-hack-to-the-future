#include <string.h>
#include <neslib.h>
#include <nesdoug.h>
#include <mapper.h>

#include "game.h"
#include "gfx.h"
#include "hud.h"
#include "palettes.h"
#include "progress.h"
#include "screens.h"
#include "tuning.h"

#include "street.h"      // generated from assets/street.txt by tools/street.py
#include "title.h"       // generated from assets/title_geeko.png by tools/title_art.py

#define CREDITS_COL        1
#define CREDITS_ROW        3
#define TILE_EMPTY         0x00   // font space: black
#define RACE_TIME_CHARS    4      // "M:SS"
#define TERMINALS_CHARS    3      // "N/M"
#define TITLE_ART_COL      20     // the picture's top-left tile (even: the attribute grid)
#define TITLE_ART_ROW      2
#define TITLE_CHR_BANK     8      // 1 KB CHR units 8-9: assets/title.chr, after the 8 KB of graphics.chr

// The cold screens (everything but background_draw) are code in bank 4, next to the boss music (assets/audio.s),
// to keep the fixed region free: the public functions at the end switch to it and back. The NMI's music engine
// restores whatever bank it found, so it may interrupt. Banked code must not switch the $8000 bank itself and
// leave it switched: background_draw puts the bank back.
#define SCREENS_BANK       4
#define BANKED             __attribute__((noinline, section(".prg_rom_4.text")))
#define IN_SCREENS_BANK(call) do { \
        unsigned char old_bank = get_prg_8000(); \
        set_prg_8000(SCREENS_BANK); \
        call; \
        set_prg_8000(old_bank); \
    } while (0)

#define STR_(x)            #x
#define STR(x)             STR_(x)   // a tuning.h number as text, so the briefing cannot drift from it

// The race street (assets/street.txt, two screens wide: one nametable each): rows 0..3 are the HUD and
// blank, the street fills rows 4..29. `base_addr` is NTADR_A(0, 0) or NTADR_B(0, 0).
void background_draw(unsigned int base_addr) {
    unsigned char nt = (base_addr >> 10) & 1;
    unsigned char old_bank = get_prg_8000();

    vram_adr(base_addr);
    vram_fill(TILE_EMPTY, 3 * 32);
    vram_fill(TILE_HUD_RULE, 32);        // row 3: the rule under the HUD (scrolls with the street: it is the same tile all along)
    set_prg_8000(STREET_BANK);           // the street tables are not in the fixed region
    vram_write(street_nt[nt], sizeof street_nt[nt]);
    vram_adr(base_addr + 0x3c0);
    vram_write(street_attr[nt], sizeof street_attr[nt]);
    set_prg_8000(old_bank);
}

// The surfing Geeko of the Hack Week 26 banner (assets/title_geeko.png, tools/title_art.py) top right:
// his tiles are 0x80-0xFF of two CHR banks of their own, switched in here; gfx_screen_off() puts the
// game's back before the next screen. Used on the title screen and the game over / continue screen.
static BANKED void title_art_draw_b(unsigned char row) {
    unsigned char r, c;

    set_chr_bank(GFX_CHR_REG_BG_HI, TITLE_CHR_BANK);
    set_chr_bank(GFX_CHR_REG_BG_HI + 1, TITLE_CHR_BANK + 1);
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

static BANKED void title_screen_draw_b(void) {
    gfx_screen_off();
    gfx_wipe(0);
    title_art_draw_b(TITLE_ART_ROW);

    // Font tiles are indexed by ASCII (tools/build_chr.py); sub-palette 0 of the title draws them white.
    TEXT_AT(1, 6, "HACK TO THE FUTURE");
    TEXT_AT(1, 9, "OPENSUSE");
    TEXT_AT(1, 10, "HACK WEEK 26");

    TEXT_AT(8, 18, "PRESS START OR A");
    TEXT_AT(8, 20, "SELECT: CREDITS");
    TEXT_AT(7, 23, "A: JUMP    B: DUCK");
    TEXT_AT(8, 24, "UP/DOWN: MOVE");
    TEXT_AT(4, 27, "\"WHERE WE GO, NO ROADS!\"");

    ppu_on_all();
}

static BANKED void game_over_show_b(unsigned char finished) {
    static char buf[SCORE_DIGITS];

    // Rendering off: this is more text than the VRAM buffer can flush in one vblank.
    gfx_screen_off();
    gfx_wipe(3);
    oam_clear();
    title_art_draw_b(4);

    if (finished) {
        TEXT_AT(1, 6, "TO BE CONTINUED");
    } else {
        TEXT_AT(1, 6, "GAME OVER");
    }
    TEXT_AT(1, 8, "SCORE ");
    hud_digits(score, buf, SCORE_DIGITS);
    vram_write(buf, sizeof buf);
    TEXT_AT(1, 9, "RANK ");
    vram_write(rank_name(), RANK_NAME_LEN);
    TEXT_AT(7, 20, "PRESS A TO RESTART");
    ppu_on_all();
}

static BANKED void result_card_draw_b(unsigned char clean, unsigned char hacked, unsigned char total) {
    static char buf[SCORE_DIGITS];
    unsigned int secs = race_frames / FRAMES_PER_S;

    gfx_screen_off();
    pal_bg(screen_bg_palette);
    gfx_wipe(3);                         // the HUD rows stay

    TEXT_AT(8, 6, "INSTALL COMPLETE");

    TEXT_AT(8, 8, "RACE TIME ");
    buf[0] = '0' + secs / 60;
    buf[1] = ':';
    buf[2] = '0' + (secs % 60) / 10;
    buf[3] = '0' + secs % 10;
    vram_write(buf, RACE_TIME_CHARS);

    TEXT_AT(8, 9, "TERMINALS ");
    buf[0] = '0' + hacked;
    buf[1] = '/';
    buf[2] = '0' + total;
    vram_write(buf, TERMINALS_CHARS);

    if (clean) {
        TEXT_AT(8, 10, "CLEAN ROOM BONUS");
    } else {
        TEXT_AT(8, 10, "HIT: NO BONUS");
    }

    TEXT_AT(8, 12, "SCORE ");
    hud_digits(score, buf, SCORE_DIGITS);
    vram_write(buf, sizeof buf);

    TEXT_AT(8, 13, "RANK  ");
    vram_write(rank_name(), RANK_NAME_LEN);

    TEXT_AT(6, 16, "PRESS A TO CONTINUE");

    ppu_on_all();
}

// One line per row; keep in step with the README's credits (the CC-BY 3.0 ones are a licence duty).
static const char credits_text[] __attribute__((section(".prg_rom_4.rodata"))) =
    "CREDITS\n"
    "\n"
    "MUSIC BY SHIRU8BIT, CC-BY 3.0\n"
    "DANGER STREETS, VOIDFILLER,\n"
    "CAR CHASE (CONVERTED FOR NES)\n"
    "\n"
    "MUSIC BY PHILLIP MILLER, CC0\n"
    "NES 19 UPBEAT, NES 11 SOFT\n"
    "THEN LOUD, NES 07 JAZZ\n"
    "\n"
    "STREET: 8-BIT CITY TILE SET\n"
    "BY GNUDIST, CC0\n"
    "\n"
    "FONT: PRESS START 2P\n"
    "BY CODEMAN38, SIL OFL 1.1\n"
    "\n"
    "ALL FROM OPENGAMEART.ORG\n"
    "CC-BY 3.0: CREATIVECOMMONS.ORG/\n"
    "LICENSES/BY/3.0";

static BANKED void credits_show_b(void) {
    const char *p = credits_text;
    unsigned char row = CREDITS_ROW, n;

    gfx_screen_off();
    pal_bg(screen_bg_palette);
    gfx_wipe(0);
    while (*p) {
        n = strcspn(p, "\n");
        if (n) {
            vram_adr(NTADR_A(CREDITS_COL, row));
            vram_write(p, n);
        }
        p += n;
        if (*p) ++p;                     // the line break
        ++row;
    }
    TEXT_AT(8, 25, "PRESS A OR START");
    ppu_on_all();
}

static BANKED void brief_show_b(unsigned char epoch, unsigned char room) {
    static char head[16];

    gfx_screen_off();
    pal_bg(screen_bg_palette);           // also when coming from the warp
    gfx_wipe(3);                         // the HUD rows stay

    strcpy(head, room ? "LEVEL _: ROOM" : "LEVEL _: STREET");
    head[6] = '1' + epoch;
    if (room && epoch >= 4) strcpy(head + 9, "BOSS");
    vram_adr(NTADR_A(room ? 9 : 8, 4));
    vram_write(head, strlen(head));

    if (room && epoch >= 4) {
        TEXT_AT(2, 7, "HACK A TERMINAL: EYE OPENS");
        TEXT_AT(2, 8, "THEN TAP B TO LICK THE EYE");
        TEXT_AT(2, 10, "D-PAD: RUN    A: JUMP");
        TEXT_AT(2, 12, STR(BOSS_HITS_PER_WINDOW) " HITS SHUT THE EYE AGAIN");
        TEXT_AT(2, 13, STR(BOSS_HP) " HITS BEAT THE MAINFRAME");
        TEXT_AT(2, 15, "FOE HIT: -" STR(ROOM_HIT_TIME_PENALTY_S) " SEC, NO BONUS");
        hud_draw_static(HUD_BOSS);              // BOSS, not HACK
        hud_update(1, 0, 0);
    } else if (room) {
        TEXT_AT(2, 7, "HACK ALL TERMINALS");
        TEXT_AT(2, 8, "THEN REACH THE OPEN GATE");
        TEXT_AT(2, 10, "D-PAD: RUN    A: JUMP");
        TEXT_AT(2, 11, "STAND AT A TERMINAL AND");
        TEXT_AT(2, 12, "HOLD B TO HACK IT");
        TEXT_AT(2, 14, "HACKED: +" STR(TERMINAL_POINTS) " PTS, +" STR(HACK_TIME_BONUS_S) " SEC");
        TEXT_AT(2, 15, "CLEAN ROOM: +" STR(CLEAN_ROOM_POINTS) " PTS");
        TEXT_AT(2, 16, "FOE HIT: -" STR(ROOM_HIT_TIME_PENALTY_S) " SEC, NO BONUS");
        hud_draw_static(HUD_ROOM);              // HACK, not SPD, and the room's year
        hud_update(1, 0, 0);
    } else {
        TEXT_AT(2, 7, "REACH " STR(MPH_WARP) " MPH TO TIME WARP");
        TEXT_AT(2, 9, "UP/DOWN: CHANGE LANE");
        TEXT_AT(2, 10, "A: JUMP    B: DUCK");
        TEXT_AT(2, 11, "HOLD RIGHT: GO FASTER");
        TEXT_AT(2, 13, "CRASH: -" STR(CRASH_MPH_LOSS) " MPH, -" STR(HIT_TIME_PENALTY_S) " SEC");
        TEXT_AT(2, 15, "DODGE: +" STR(DODGE_POINTS) " PTS EACH");
        TEXT_AT(2, 16, "KEEP DODGING: SCORE UP TO X" STR(MULT_MAX));
        TEXT_AT(2, 17, "A CRASH RESETS THE BONUS");
    }
    TEXT_AT(2, 20, "CLOCK AT ZERO: GAME OVER");
    TEXT_AT(8, 25, "PRESS A OR START");

    ppu_on_all();
}

void title_screen_draw(void) { IN_SCREENS_BANK(title_screen_draw_b()); }
void game_over_show(unsigned char finished) { IN_SCREENS_BANK(game_over_show_b(finished)); }
void result_card_draw(unsigned char clean, unsigned char hacked, unsigned char total) {
    IN_SCREENS_BANK(result_card_draw_b(clean, hacked, total));
}
void credits_show(void) { IN_SCREENS_BANK(credits_show_b()); }
void brief_show(unsigned char epoch, unsigned char room) { IN_SCREENS_BANK(brief_show_b(epoch, room)); }
