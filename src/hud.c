#include <neslib.h>
#include <nesdoug.h>
#include <mapper.h>

#include "game.h"
#include "gfx.h"
#include "hud.h"
#include "progress.h"

#define YEAR_DIGITS        4
#define HUD_IRQ_COUNT      22     // MMC3 scanline count: the handler's writes land on scanline 23
#define HUD_ROW2_LEN       29

// What the screen shows now, so hud_update() only writes changes (0xff: unknown, write it).
static unsigned int last_secs, last_score, last_hi;
static unsigned char last_mult, last_a, last_total;
static char row2_buf[HUD_ROW2_LEN];

static void hud_row2_build(unsigned char in_room) {
    unsigned char i;
    if (in_room) {
        const char *tag = (in_room == HUD_BOSS) ? "BOSS" : "HACK";
        const char *tail = " 0/0   SCR:00000 HI:00000";
        for (i = 0; i < 4; ++i) row2_buf[i] = tag[i];
        for (i = 0; i < 25; ++i) row2_buf[4 + i] = tail[i];
    } else {
        const char *race = "SPD:20MPH  SCR:00000 HI:00000";
        for (i = 0; i < HUD_ROW2_LEN; ++i) row2_buf[i] = race[i];
    }
}

void hud_digits(unsigned int val, char *buf, unsigned char n) {
    while (n) {
        buf[--n] = '0' + val % 10;
        val /= 10;
    }
}

static void clock_to_str(unsigned int secs, char *buf) {     // "MM:SS"
    unsigned char m = secs / 60, s = secs % 60;

    buf[0] = '0' + m / 10;
    buf[1] = '0' + m % 10;
    buf[2] = ':';
    buf[3] = '0' + s / 10;
    buf[4] = '0' + s % 10;
}

void hud_draw_static(unsigned char in_room) {
    const char *year = year_text();
    char clock[5];

    clock_to_str((time_left + 59) / 60, clock);

    // Stationary HUD in nametable rows 1 and 2. Digit columns used by hud_update():
    // clock 6-10, year 18-21, multiplier 25; speed 5-6 or hacked 6 / total 8, score 16-20, hi 25-29.
    TEXT_AT(1, 1, "TIME ");
    vram_write(clock, sizeof clock);
    VRAM_TEXT("  YEAR ");
    vram_write(year, YEAR_DIGITS);
    VRAM_TEXT("  X1");

    vram_adr(NTADR_A(1, 2));
    hud_row2_build(in_room);
    vram_write(row2_buf, sizeof row2_buf);

    vram_adr(NTADR_A(0, 3));
    vram_fill(TILE_HUD_RULE, 32);

    last_secs = last_score = last_hi = 0xffff;
    last_mult = last_a = last_total = 0xff;
}

void hud_pause_show(unsigned char on, unsigned char in_room) {
    if (on) {
        multi_vram_buffer_horz("PAUSED: PRESS START TO RESUME", HUD_ROW2_LEN, NTADR_A(1, 2));
    } else {
        hud_row2_build(in_room);
        multi_vram_buffer_horz(row2_buf, sizeof row2_buf, NTADR_A(1, 2));
        last_a = last_total = 0xff;
        last_score = ~score;       // differs from what is shown even at SCORE_MAX
        last_hi = ~hi_score;
    }
}

void hud_update(unsigned char in_room, unsigned char hacked, unsigned char total) {
    static char buf_time[5];
    static char buf_one[1];
    static char buf_two[2];
    static char buf_num[SCORE_DIGITS];
    unsigned int secs = (time_left + 59) / 60;   // rounded up: the full time until a full second has passed
    unsigned char a = in_room ? hacked : mph;

    // Only what changed goes into the VRAM buffer: the NMI can flush about 100 bytes per vblank.
    if (secs != last_secs) {
        last_secs = secs;
        clock_to_str(secs, buf_time);
        multi_vram_buffer_horz(buf_time, sizeof buf_time, NTADR_A(6, 1));
    }

    if (mult != last_mult) {
        last_mult = mult;
        buf_one[0] = '0' + mult;
        multi_vram_buffer_horz(buf_one, sizeof buf_one, NTADR_A(25, 1));
    }

    if (a != last_a || total != last_total) {
        last_a = a;
        last_total = total;
        if (in_room) {
            buf_two[0] = '0' + hacked;
            buf_two[1] = '/';
            multi_vram_buffer_horz(buf_two, sizeof buf_two, NTADR_A(6, 2));
            buf_one[0] = '0' + total;
            multi_vram_buffer_horz(buf_one, sizeof buf_one, NTADR_A(8, 2));
        } else {
            hud_digits(mph, buf_two, 2);
            multi_vram_buffer_horz(buf_two, sizeof buf_two, NTADR_A(5, 2));
        }
    }

    if (score != last_score) {
        last_score = score;
        hud_digits(score, buf_num, SCORE_DIGITS);
        multi_vram_buffer_horz(buf_num, sizeof buf_num, NTADR_A(16, 2));
    }

    if (hi_score != last_hi) {
        last_hi = hi_score;
        hud_digits(hi_score, buf_num, SCORE_DIGITS);
        multi_vram_buffer_horz(buf_num, sizeof buf_num, NTADR_A(25, 2));
    }
}

// The IRQ array (nesdoug MMC3): a scanline count (one less than the lines to wait), then commands:
// 0xf0 = $2000 write (the nametable bit), 0xf5 = $2005 write (the X scroll), 0xff = the end. The
// handler's two writes land on scanline 23, before the PPU copies the scroll at dot 257, so the new
// scroll applies from scanline 24. (A count of 23 landed on line 24; tests/smoke.lua asserts 23.)
static char irq_array[6];

void hud_irq_init(void) {
    irq_array[0] = 0xff;
    set_irq_ptr(irq_array);
}

void hud_scroll(unsigned char scrolling, unsigned char shake_x, unsigned char shake_y) {
    unsigned int x = (scrolling ? scroll_x : 0) + shake_x;

    set_scroll_x(shake_x);
    set_scroll_y(shake_y);         // the Y scroll is not touched by the IRQ: the whole screen, HUD too, shifts up by shake_y
    while (!is_irq_done()) {}      // the IRQ has consumed last frame's array: safe to rewrite
    // Always armed: with the list empty (0xff first) the IRQ kept applying the last race scroll below the HUD
    // (the game over screen after a race was drawn shifted), so a screen that does not scroll sets x = shake_x.
    irq_array[0] = HUD_IRQ_COUNT;
    irq_array[1] = 0xf0;
    irq_array[2] = PPU_CTRL_BASE | ((x >> 8) & 1);
    irq_array[3] = 0xf5;
    irq_array[4] = x & 0xff;
    irq_array[5] = 0xff;
}

void hud_year_show(unsigned int year) {
    static char buf[YEAR_DIGITS];

    hud_digits(year, buf, YEAR_DIGITS);
    multi_vram_buffer_horz(buf, sizeof buf, NTADR_A(18, 1));
}
