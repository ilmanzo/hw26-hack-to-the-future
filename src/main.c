/*
 * Hack to the Future: Geeko McFly
 * OpenSUSE Hack Week 26 - Retro NES race and hack
 *
 * This file is the central entry point and "brain" of the game. It manages the
 * main game loop and controls the overall state machine, transitioning the game
 * between the title screen, level map, street racing segments, hacking rooms,
 * boss fights, and the game over screen. It ties all the other modules together.
 *
 * Built with llvm-mos (mos-nes-mmc3-clang), neslib, and nesdoug. Mapper: MMC3 (CHR banks, and the
 * scanline IRQ that splits the HUD from the scrolling road).
 *
 * main.c owns the game state machine; everything else lives in a module (see AGENTS.md):
 *   race_geeko / obstacles / progress  the race (Geeko on the road, score, clock)
 *   room_geeko / room                  a hacking room (Geeko on foot, terminals, foes)
 *   render / hud / screens             what is on screen
 *   sfx                                music and sound effects (FamiTone2)
 */

#include <6502.h>
#include <neslib.h>
#include <nesdoug.h>
#include <mapper.h>

#include "game.h"
#include "gfx.h"
#include "room_geeko.h"
#include "hud.h"
#include "map.h"
#include "obstacles.h"
#include "palettes.h"
#include "race_geeko.h"
#include "progress.h"
#include "render.h"
#include "room.h"
#include "screens.h"
#include "sfx.h"
#include "tuning.h"

// Keep in step with tests/lib.lua (T.STATE).
#define STATE_TITLE        0
#define STATE_RACE         1   // the race
#define STATE_GAMEOVER     2   // the clock ran out
#define STATE_WARP         3   // flash at 88 MPH, the year rolls, the room appears
#define STATE_ROOM         4
#define STATE_RESULT       5   // the card after a room
#define STATE_MAP          6   // the time map before each level
#define STATE_BRIEF_RACE   7   // what to do in the street, after the map and before the race
#define STATE_BRIEF_ROOM   8   // what to do in the room, after the warp and before the room
#define STATE_CREDITS      9   // from the title (SELECT)

#define SCENE_RACE         0   // which sprites to draw
#define SCENE_ROOM         1
#define SCENE_BLANK        2   // none: cards, the ending

#define WARP_FLASH_FRAMES  30   // brightening; then as long again (plus a bit) to fade back
#define WARP_FADE_STEP_FRAMES 8  // neslib brightness steps (BRIGHT_NORMAL 4 .. BRIGHT_MAX 8) change this often
#define WARP_FADE_OUT_FRAMES 32  // the fade back lasts this long
#define WARP_YEAR_STEP_MASK 3    // the HUD year rolls every 4 frames
#define BRIGHT_NORMAL      4     // neslib pal_bright(): 4 is the palette as defined, 8 white
#define BRIGHT_MAX         8
#define SCREEN_TIMER_MAX   255   // the frame counter of the map and the briefings stops here
#define CHR_BANK_REGS      6     // the MMC3's CHR bank registers 0-5

// ROM image: 64 KB of PRG (the MMC3 linker script needs more than 32), one 8 KB tileset.
MAPPER_PRG_ROM_KB(64);
MAPPER_CHR_ROM_KB(16);

static unsigned char game_state = STATE_TITLE;
static unsigned char scene = SCENE_BLANK;   // SCENE_*; none on the title screen
static unsigned char warp_timer;
static unsigned char screen_timer;    // frames on the map or a briefing
static unsigned char over_timer;      // frames the game over screen has kept the pad to itself
static unsigned char map_picked;      // the level-select cheat moved the selection: no timeout

static void screen_tick(void) {
    if (screen_timer < SCREEN_TIMER_MAX) ++screen_timer;
}

static unsigned char pause_toggle(unsigned char pad_new, unsigned char hud_mode) {
    if (pad_new & PAD_START) {
        paused = !paused;
        sfx_pause(paused);
        hud_pause_show(paused, hud_mode);
    }
    return paused;
}

// A fresh race: playfield, Geeko, obstacles, MPH_START. Score and clock carry over.
static void race_begin(void) {
    race_geeko_reset();
    race_start();
    obstacles_reset();
    scene = SCENE_RACE;
    year_idx = epoch;
    sfx_music(MUSIC_STREET);

    gfx_screen_off();
    pal_bg(race_bg_palette[epoch]);
    background_draw(NTADR_A(0, 0));
    background_draw(NTADR_B(0, 0)); // Second nametable for seamless scroll
    hud_draw_static(HUD_RACE);
    ppu_on_all();
    paused = 0;
}

// The time map for the era about to start; the race follows.
static void map_begin(void) {
    year_idx = epoch;
    screen_timer = 0;
    map_picked = 0;
    scene = SCENE_BLANK;
    sfx_music(MUSIC_INTRO);
    map_show(epoch);
    game_state = STATE_MAP;
}

// A new game: score 0, full clock, the map (it starts the music).
static void session_start(void) {
    progress_reset();
    sfx_beep();
    map_begin();
}

// The year of the room of era `epoch` (the street before it shows the era's own); the boss stays in 2020.
static unsigned char room_year(void) {
    return epoch < BOSS_EPOCH ? epoch + 1 : epoch;
}

// Draw the briefing of the part about to start, the street race or the room; the caller sets the state.
static void brief_draw(unsigned char to_room) {
    year_idx = to_room ? room_year() : epoch;
    scene = SCENE_BLANK;
    screen_timer = 0;
    sfx_music(MUSIC_INTRO);
    brief_show(epoch, to_room);
}

static void room_begin(void) {
    year_idx = room_year();
    sfx_music(epoch >= BOSS_EPOCH ? MUSIC_BOSS : (epoch & 1) ? MUSIC_ROOM2 : MUSIC_ROOM);   // the rooms alternate by era
    room_load(epoch);
    ppu_on_all();
    scene = SCENE_ROOM;
    paused = 0;
}

static void game_over_begin(unsigned char finished) {
    scene = SCENE_BLANK;            // the screen has no sprites left from the race or the room
    sfx_music(MUSIC_OVER);
    game_state = STATE_GAMEOVER;
    over_timer = 0;
    progress_game_over();
    game_over_show(finished);
}

static void state_title(unsigned char pad_new) {
    if (pad_new & (PAD_START | PAD_A)) {
        seed_rng();
        session_start();
    } else if (pad_new & PAD_SELECT) {
        credits_show();
        game_state = STATE_CREDITS;
    }
}

static void state_credits(unsigned char pad_new) {
    if (pad_new & (PAD_START | PAD_A)) {
        title_screen_draw();
        game_state = STATE_TITLE;
    }
}

static void state_playing(unsigned char pad, unsigned char pad_new) {
    struct Box player_box;

    if (pause_toggle(pad_new, HUD_RACE)) return;

    race_geeko_update(pad, pad_new);
    progress_update((pad & PAD_RIGHT) != 0);
    obstacles_update();

    // A hit slows Geeko and costs time; it never ends the run. No second hit while invulnerable.
    if (invuln == 0) {
        race_geeko_get_box(&player_box);
        if (obstacles_hit(&player_box)) {
            progress_crash();
            sfx_crash();
        }
    }

    if (!clock_tick()) {
        game_over_begin(0);
    } else if (mph >= MPH_WARP) {
        game_state = STATE_WARP;
        warp_timer = 0;
        sfx_warp();
    }

    hud_update(0, 0, 0);
}

static void state_warp(void) {
    ++warp_timer;
    if (warp_timer < WARP_FLASH_FRAMES) {
        pal_bright(BRIGHT_NORMAL + warp_timer / WARP_FADE_STEP_FRAMES);
        if ((warp_timer & WARP_YEAR_STEP_MASK) == 0) {
            unsigned int from = year_value(epoch), to = year_value(epoch + 1);
            hud_year_show(from + (to - from) * warp_timer / WARP_FLASH_FRAMES);
        }
    } else if (warp_timer == WARP_FLASH_FRAMES) {
        pal_bright(BRIGHT_MAX);
        brief_draw(1);
    } else {
        pal_bright(BRIGHT_MAX - (warp_timer - WARP_FLASH_FRAMES) / WARP_FADE_STEP_FRAMES);
        if (warp_timer >= WARP_FLASH_FRAMES + WARP_FADE_OUT_FRAMES) {
            pal_bright(BRIGHT_NORMAL);
            game_state = STATE_BRIEF_ROOM;
        }
    }
}

static void state_room(unsigned char pad, unsigned char pad_new) {
    if (pause_toggle(pad_new, epoch >= BOSS_EPOCH ? HUD_BOSS : HUD_ROOM)) return;

    room_geeko_update(pad, pad_new, room_hacking());
    room_update(pad, pad_new);

    if (!clock_tick()) {
        game_over_begin(0);
    } else if (room_done()) {
        if (room_clean()) score_add(CLEAN_ROOM_POINTS);
        result_card_draw(room_clean(), room_hacked(), room_total());
        sfx_music(MUSIC_INTRO);
        game_state = STATE_RESULT;
    }

    hud_update(1, room_bar(), room_bar_max());
}

static void state_result(unsigned char pad_new) {
    if (pad_new & (PAD_START | PAD_A)) {
        if (epoch >= BOSS_EPOCH) {   // the boss room was the last
            game_over_begin(1);
        } else {
            ++epoch;        // the next era; BOSS_EPOCH is the boss
            map_begin();
        }
    }
}

// Leave the map for the era `epoch`: the briefing of its race, or (the cheat) of its room. The boss has no race.
// After the boss room the game ends with TO BE CONTINUED.
static void map_leave(unsigned char to_room) {
    if (epoch >= BOSS_EPOCH) to_room = 1;
    brief_draw(to_room);
    game_state = to_room ? STATE_BRIEF_ROOM : STATE_BRIEF_RACE;
}

// The map stays MAP_FRAMES (A or Start skips it after MAP_SKIP_FRAMES), then the briefing of the race comes. With
// DEV_LEVEL_SELECT, LEFT/RIGHT move the selection (and stop the timeout) and SELECT starts the room.
static void state_map(unsigned char pad_new) {
    screen_tick();     // stays on the map as long as the cheat's picker wants
    hud_update(0, 0, 0);
#if DEV_LEVEL_SELECT
    if (pad_new & (PAD_LEFT | PAD_RIGHT)) {
        if ((pad_new & PAD_RIGHT) && epoch < BOSS_EPOCH) ++epoch;
        if ((pad_new & PAD_LEFT) && epoch > 0) --epoch;
        year_idx = epoch;
        map_select(epoch);
        hud_year_show(year_value(epoch));
        map_picked = 1;
    }
    if (pad_new & PAD_SELECT) {
        map_leave(1);
        return;
    }
#endif
    if ((!map_picked && screen_timer >= MAP_FRAMES) || (screen_timer >= MAP_SKIP_FRAMES && (pad_new & (PAD_START | PAD_A)))) {
        map_leave(0);
    }
}

static void state_brief(unsigned char pad_new) {
    screen_tick();
    if (screen_timer >= BRIEF_SKIP_FRAMES && (pad_new & (PAD_START | PAD_A))) {
        if (game_state == STATE_BRIEF_ROOM) {
            room_begin();
            game_state = STATE_ROOM;
        } else {
            race_begin();
            game_state = STATE_RACE;
        }
    }
}

// The game over / TO BE CONTINUED screen ignores the pad for GAMEOVER_LOCK_FRAMES so the player can read it;
// after that START (not A) starts a new game.
static void state_gameover(unsigned char pad_new) {
    if (over_timer < GAMEOVER_LOCK_FRAMES) {
        ++over_timer;
        return;
    }
    if (pad_new & PAD_START) {
        session_start();
    }
}

// The MMC3 powers on in an undefined state. CHR: the 8 KB tileset as 1 KB units 0-7, A12 inverted so
// the background (pattern table 0) is units 0-3 as four 1 KB banks and the sprites (table 1) are
// units 4-7 as two 2 KB banks. PRG mode 0, bank 0 at $8000. Vertical mirroring: the two nametables
// sit side by side for the scroll. Then the HUD's scanline IRQ.
static void mapper_init(void) {
    static const unsigned char chr_banks[CHR_BANK_REGS] = { 4, 6, 0, 1, 2, 3 };
    unsigned char i;

    disable_irq();
    CLI();
    set_prg_mode(PRG_MODE_0);
    set_chr_a12_inversion(CHR_A12_INVERT);
    set_prg_8000(0);
    for (i = 0; i < CHR_BANK_REGS; ++i) set_chr_bank(i, chr_banks[i]);
    set_mirroring(MIRROR_VERTICAL);
    hud_irq_init();
}

int main(void) {
    unsigned char pad;
    unsigned char pad_new;

    mapper_init();
    sfx_init();
    ppu_off();

    pal_spr(spr_palette);

    bank_spr(1); // Use CHR pattern table 1 for sprites
    bank_bg(0);  // Use CHR pattern table 0 for background & font

    set_vram_buffer();

    title_screen_draw();
    sfx_music(MUSIC_INTRO);

    while (1) {
        ppu_wait_nmi();

        // HUD stays put, the ground below scrolls (only while racing): the MMC3 IRQ splits them. After a hit
        // the whole screen shakes (the invulnerability only counts down in the race and in a room).
        render_shake_update(!paused && (game_state == STATE_RACE || game_state == STATE_ROOM));   // a pause ends the shake (invuln stays frozen)
        hud_scroll(game_state == STATE_RACE, shake_x, shake_y);

        pad = pad_poll(0);
        pad_new = get_pad_new(0);

        switch (game_state) {
        case STATE_TITLE:    state_title(pad_new); break;
        case STATE_CREDITS:  state_credits(pad_new); break;
        case STATE_RACE:     state_playing(pad, pad_new); break;
        case STATE_WARP:     state_warp(); break;
        case STATE_ROOM:     state_room(pad, pad_new); break;
        case STATE_RESULT:   state_result(pad_new); break;
        case STATE_MAP:      state_map(pad_new); break;
        case STATE_BRIEF_RACE:
        case STATE_BRIEF_ROOM: state_brief(pad_new); break;
        default:             state_gameover(pad_new); break;
        }

        if (game_state == STATE_RESULT || (scene == SCENE_BLANK && game_state != STATE_MAP)) {
            render_clear();
        } else if (game_state == STATE_MAP) {
            render_map_sprites(epoch, screen_timer);
        } else if (scene == SCENE_ROOM) {
            render_room_sprites(game_state == STATE_ROOM && room_hacking());
        } else {
            render_all_sprites(game_state == STATE_RACE && invuln > INVULN_FRAMES - CRASH_POSE_FRAMES);
        }
        render_shake_sprites();
    }
}
