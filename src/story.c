#pragma clang section text=".prg_rom_1.text" rodata=".prg_rom_1.rodata"   // BANK_CHR, see banks.h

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
#include "story.h"

#define STORY_COL     2      // the text's first tile
#define STORY_ROW     4      // the first line's row
#define STORY_PROMPT  27     // "PRESS A OR START", centred below the text

// A line's ink, as a leading code that is not written (the same scheme as the credits, src/screens.c): the
// sub-palettes of text_bg_palette.
#define INK_PROSE     "\1"
#define INK_VALUE     "\2"
#define INK_HEAD      "\3"
#define INK_ALERT     "\4"

// One block per screen (STORY_*): lines are at most 30 characters (STORY_COL .. column 31), uppercase only
// (the font has no lowercase), '\n' between lines. A line without a code is prose.
static const char story_intro[] =
    INK_HEAD  "2054: BLACKBOX CORP\n"
    INK_ALERT "CLOSED SOURCE. NO FUTURE.\n"
    "\n"
    INK_PROSE "THE CORP WRITES THE LAW\n"
    INK_PROSE "AND SELLS THE FUTURE BACK.\n"
    INK_PROSE "ITS MAINFRAME PURGES\n"
    INK_PROSE "EVERY OPEN-SOURCE SYSTEM.\n"
    "\n"
    INK_PROSE "GEEKO MCFLY RIDES THE\n"
    INK_PROSE "TIMELINE BACK TO 1990,\n"
    INK_PROSE "WHERE THE SOURCE WAS FREE,\n"
    INK_PROSE "TO INSTALL OPENSUSE IN\n"
    INK_PROSE "EVERY ERA BEFORE IT IS\n"
    INK_PROSE "ERASED.\n"
    "\n"
    INK_VALUE "THE CLOCK IS RUNNING.";

static const char story_1990[] =
    INK_HEAD  "1990: UNIX LABS\n"
    "\n"
    INK_PROSE "GEEKO ARRIVES ON THE BBS\n"
    INK_PROSE "BACKBONE. BEIGE BOXES,\n"
    INK_PROSE "GREEN TEXT ON BLACK.\n"
    "\n"
    INK_PROSE "THE FIRST OPEN SYSTEMS\n"
    INK_PROSE "ARE STILL UNWRITTEN.\n"
    "\n"
    INK_PROSE "BLACKBOX IS STILL A GARAGE.";

static const char story_2000[] =
    INK_HEAD  "2000: DOT-COM FARM\n"
    "\n"
    INK_PROSE "SERVER RACKS GROW LIKE\n"
    INK_PROSE "WEEDS AND THE CRASH IS\n"
    INK_PROSE "ALWAYS ONE PATCH AWAY.\n"
    "\n"
    INK_PROSE "BLACKBOX BUYS THE FARM.\n"
    "\n"
    INK_PROSE "CLICK, HACK, SAVE THE\n"
    INK_PROSE "SOURCE.";

static const char story_2010[] =
    INK_HEAD  "2010: CLOUD CLEANROOM\n"
    "\n"
    INK_PROSE "CLEAN AISLES, LASERS AND\n"
    INK_PROSE "HOVERING LAPTOPS.\n"
    "\n"
    INK_PROSE "BLACKBOX OWNS THE CLOUD.\n"
    "\n"
    INK_PROSE "THE CLOUD HAS NO ROAD,\n"
    INK_PROSE "ONLY UPTIME.";

static const char story_2020[] =
    INK_HEAD  "2020: AI EDGE\n"
    "\n"
    INK_PROSE "BLACKBOX TURNS THE AI ON.\n"
    INK_PROSE "ITS AGENTS SCAN EVERY\n"
    INK_PROSE "PORT.\n"
    "\n"
    INK_ALERT "HACK FAST. IT LEARNS.";

static const char story_boss[] =
    INK_HEAD  "2054: BLACKBOX CORP\n"
    "\n"
    INK_PROSE "THE CORP'S MAINFRAME\n"
    INK_PROSE "OPENS ITS EYE OVER THE\n"
    INK_PROSE "CITADEL.\n"
    "\n"
    INK_ALERT "NO SOURCE. NO FUTURE.\n"
    "\n"
    INK_PROSE "PULL THE PLUG.";

static const char story_end[] =
    INK_HEAD  "BLACKBOX CORP FALLS.\n"
    "\n"
    INK_PROSE "ONE BY ONE THE ERAS BOOT\n"
    INK_PROSE "OPENSUSE AGAIN. THE\n"
    INK_PROSE "TIMELINE IS FREE.\n"
    "\n"
    INK_PROSE "GEEKO HAS A HOVERBOARD\n"
    INK_PROSE "AND 88 MPH TO GET HOME.\n"
    "\n"
    INK_ALERT "TO BE CONTINUED.";

static const char *const story_text[STORY_COUNT] = {
    story_intro, story_1990, story_2000, story_2010, story_2020, story_boss, story_end
};
_Static_assert(sizeof story_text / sizeof story_text[0] == STORY_COUNT, "one text block per STORY_* id");

BANK_FN void story_show_b(unsigned char id) {
    const char *p = story_text[id];
    unsigned char row = STORY_ROW, n, i, ink;

    // Rendering off: this is more text than the VRAM buffer can flush in one vblank.
    gfx_screen_off();
    pal_bg(text_bg_palette);
    gfx_wipe(0);
    while (*p) {
        ink = TEXT_PROSE;
        if (*p >= 1 && *p <= 4) ink = *p++ - 1;   // the line's ink code
        n = strcspn(p, "\n");
        if (n) {
            vram_adr(NTADR_A(STORY_COL, row));
            vram_write(p, n);
            for (i = 0; i < n; ++i) gfx_attr_set(STORY_COL + i, row, ink);
        }
        p += n;
        if (*p) ++p;                             // the line break
        ++row;
    }

    TEXT_AT_PAL(8, STORY_PROMPT, "PRESS A OR START", TEXT_HEAD);
    gfx_attr_flush();
    ppu_on_all();
}

// The WIN card: the boss is beaten (main.c adds the finish bonus first). Same layout rules as the story screens.
#define WIN_COL 6
BANK_FN void win_show_b(unsigned int bonus) {
    char digits[SCORE_DIGITS];
    char clock[4];
    unsigned int secs = time_left / FRAMES_PER_S;

    gfx_screen_off();
    pal_bg(text_bg_palette);
    gfx_wipe(0);

    TEXT_AT_PAL(8, 6, "MAINFRAME PURGED", TEXT_HEAD);
    TEXT_AT_PAL(2, 8, "BLACKBOX CORP IS DOWN.", TEXT_PROSE);
    TEXT_AT_PAL(2, 9, "THE TIMELINE IS OPEN SOURCE.", TEXT_PROSE);

    clock[0] = '0' + secs / 60;
    clock[1] = ':';
    clock[2] = '0' + (secs % 60) / 10;
    clock[3] = '0' + secs % 10;
    TEXT_VALUE_AT(WIN_COL, 13, "TIME LEFT ", clock, sizeof clock, TEXT_VALUE);

    hud_digits(bonus, digits, SCORE_DIGITS);
    TEXT_VALUE_AT(WIN_COL, 15, "FINISH BONUS ", digits, sizeof digits, TEXT_VALUE);
    hud_digits(score, digits, SCORE_DIGITS);
    TEXT_VALUE_AT(WIN_COL, 17, "SCORE ", digits, sizeof digits, TEXT_VALUE);
    TEXT_VALUE_AT(WIN_COL, 18, "RANK  ", rank_name(), RANK_NAME_LEN, TEXT_VALUE);

    TEXT_AT_PAL(6, 23, "PRESS A OR START", TEXT_HEAD);
    gfx_attr_flush();
    ppu_on_all();
}

#pragma clang section text="" rodata=""

void story_show(unsigned char id) { IN_BANK(BANK_CHR, story_show_b(id)); }
void win_show(unsigned int bonus) { IN_BANK(BANK_CHR, win_show_b(bonus)); }
