/*
 * Hack to the Future: Geeko McFly
 * OpenSUSE Hack Week 26 - Retro NES race and hack
 *
 * This file is the central entry point and "brain" of the game. It manages the
 * main game loop and controls the overall state machine, transitioning the game
 * between the title screen, level map, street racing segments, hacking rooms,
 * boss fights, and the game over screen. It ties all the other modules together.
 *
 * Built with llvm-mos (mos-nes-unrom-512-clang), neslib, and nesdoug. Mapper: UNROM 512 (mapper 30): PRG banks
 * (src/banks.h), CHR-RAM banks, no scanline IRQ (the HUD split is a sprite 0 hit, hud.c).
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

#include "banks.h"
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
#include "story.h"
#include "tuning.h"

// tests/lib.lua reads these numbers (T.STATE): keep the STATE_* names.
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
#define STATE_STORY        10  // a story screen (src/story.c) after the title or between levels

#define SCENE_RACE         0   // which sprites to draw
#define SCENE_ROOM         1
#define SCENE_MAP          2   // the time map's Geeko
#define SCENE_BLANK        3   // none: cards, the ending

#define WARP_FLASH_FRAMES  30   // brightening; then as long again (plus a bit) to fade back
#define WARP_FADE_STEP_FRAMES 8  // neslib brightness steps (BRIGHT_NORMAL 4 .. BRIGHT_MAX 8) change this often
#define WARP_FADE_OUT_FRAMES 32  // the fade back lasts this long
#define WARP_YEAR_STEP_MASK 3    // the HUD year rolls every 4 frames
#define BRIGHT_NORMAL      4     // neslib pal_bright(): 4 is the palette as defined, 8 white
#define BRIGHT_MAX         8
#define SCREEN_TIMER_MAX   600   // the frame counter of the map and the briefings stops here

// What a story screen leads to once the player advances it (src/story.c).
#define STORY_AFTER_MAP      0   // the time map of the era
#define STORY_AFTER_GAMEOVER 1   // the ending: the TO BE CONTINUED screen

// ROM image: 64 KB of PRG in 16 KB banks (the fixed one and BANK_*, see banks.h), and 32 KB of CHR-RAM in four
// 8 KB banks (CHR_BANK_*, gfx.h).
MAPPER_PRG_ROM_KB(64);
MAPPER_CHR_RAM_KB(32);

static unsigned char game_state = STATE_TITLE;
static unsigned char scene = SCENE_BLANK;   // SCENE_*; none on the title screen
static unsigned char warp_timer;
static unsigned int screen_timer;     // frames on the map or a briefing
static unsigned char over_timer;      // frames the game over screen has kept the pad to itself
static unsigned char map_picked;      // the level-select cheat moved the selection: no timeout
static unsigned char credits_track;   // the credits' sound test: a MUSIC_* track (src/sfx.h)
static unsigned char story_after;     // STORY_AFTER_*: where the last story screen of a stop leads
static unsigned char story_next;      // the next STORY_* screen, or STORY_NONE
unsigned char level_select = DEV_LEVEL_SELECT;   // dev build 1, release 0; the Konami code on the title sets it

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
    scene = SCENE_MAP;
    sfx_music(MUSIC_INTRO);
    map_show(epoch);
    game_state = STATE_MAP;
}

// A story screen: text over a blank scene. `next` is another screen of the same stop (the intro, then the
// first era), or STORY_NONE; when there is none, `after` says what comes next.
static void story_begin(unsigned char id, unsigned char next, unsigned char after) {
    scene = SCENE_BLANK;
    screen_timer = 0;
    story_after = after;
    story_next = next;
    story_show(id);
    game_state = STATE_STORY;
}

// A new game: score 0, full clock, the intro and the first era's story, then the map (it starts the music).
static void session_start(void) {
    progress_reset();
    sfx_beep();
    story_begin(STORY_INTRO, STORY_1990, STORY_AFTER_MAP);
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

// The code UP UP DOWN DOWN LEFT RIGHT LEFT RIGHT B A on the title turns the cheat on in any build.
static const unsigned char konami[] = { PAD_UP, PAD_UP, PAD_DOWN, PAD_DOWN, PAD_LEFT,
                                        PAD_RIGHT, PAD_LEFT, PAD_RIGHT, PAD_B, PAD_A };
static unsigned char konami_idx;

static void state_title(unsigned char pad_new) {
    if (pad_new == konami[konami_idx]) {
        if (++konami_idx == sizeof konami) {
            level_select = 1;
            sfx_warp();
            konami_idx = 0;
            return;                     // the last A is the code's, not the start button
        }
    } else if (pad_new) {
        // The only overlap of the pattern with itself is its leading UPs.
        konami_idx = pad_new == PAD_UP ? (konami_idx == 2 ? 2 : 1) : 0;
    }
    if (pad_new & (PAD_START | PAD_A)) {
        seed_rng();
        session_start();
    } else if (pad_new & PAD_SELECT) {
        credits_track = MUSIC_INTRO;
        credits_show();
        game_state = STATE_CREDITS;
    }
}

// LEFT/RIGHT pick a track and play it at once (the credits name it); A or Start go back to the title, which
// plays the intro track again.
static void state_credits(unsigned char pad_new) {
    if (pad_new & (PAD_LEFT | PAD_RIGHT)) {
        if (pad_new & PAD_RIGHT) {
            if (++credits_track == MUSIC_TRACKS) credits_track = 0;
        } else if (credits_track) {
            --credits_track;
        } else {
            credits_track = MUSIC_TRACKS - 1;
        }
        sfx_music(credits_track);
        credits_track_show(credits_track);
    }
    if (pad_new & (PAD_START | PAD_A)) {
        sfx_music(MUSIC_INTRO);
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

    room_frame(pad, pad_new);

    if (!clock_tick()) {
        game_over_begin(0);
    } else if (room_status.done) {
        if (room_status.clean) score_add(CLEAN_ROOM_POINTS);
        scene = SCENE_BLANK;            // the card has no sprites
        sfx_music(MUSIC_INTRO);
        game_state = STATE_RESULT;
        if (epoch >= BOSS_EPOCH) {
            // The finish bonus: the clock left at the end is the reward (D13), on the WIN card. The card wipes
            // the HUD rows, so no hud_update() goes on top of it.
            unsigned int bonus = (time_left / FRAMES_PER_S) * FINISH_POINTS_PER_S;
            score_add(bonus);
            win_show(bonus);
            return;
        }
        result_card_draw(room_status.clean, room_status.hacked, room_status.total);
    }

    hud_update(1, room_status.bar, room_status.bar_max);
}

static void state_result(unsigned char pad_new) {
    if (pad_new & (PAD_START | PAD_A)) {
        if (epoch >= BOSS_EPOCH) {   // the boss room was the last: its ending, then TO BE CONTINUED
            story_begin(STORY_END, STORY_NONE, STORY_AFTER_GAMEOVER);
        } else {
            ++epoch;        // the next era; BOSS_EPOCH is the boss
            story_begin(epoch < BOSS_EPOCH ? STORY_1990 + epoch : STORY_BOSS, STORY_NONE, STORY_AFTER_MAP);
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

// The map stays MAP_FRAMES (A or Start skips it after MAP_SKIP_FRAMES), then the briefing of the race comes. The
// level select (DEV_LEVEL_SELECT, or the Konami code) makes LEFT/RIGHT move the selection (and stop the timeout)
// and SELECT start the room.
static void state_map(unsigned char pad_new) {
    screen_tick();     // stays on the map as long as the cheat's picker wants
    hud_update(0, 0, 0);
    if (level_select) {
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
    }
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

// A story screen waits for A or Start (ignored for STORY_SKIP_FRAMES), then shows the next screen of the stop
// or moves on to the map or the ending.
static void state_story(unsigned char pad_new) {
    screen_tick();
    if (screen_timer < STORY_SKIP_FRAMES || !(pad_new & (PAD_START | PAD_A))) return;
    if (story_next != STORY_NONE) {
        unsigned char id = story_next;
        story_next = STORY_NONE;
        screen_timer = 0;
        story_show(id);
    } else if (story_after == STORY_AFTER_GAMEOVER) {
        game_over_begin(1);
    } else {
        map_begin();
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

int main(void) {
    unsigned char pad;
    unsigned char pad_new;

    ppu_off();
    chr_load();
    sfx_init();

    pal_spr(spr_palette);

    bank_spr(1); // Use CHR pattern table 1 for sprites
    bank_bg(0);  // Use CHR pattern table 0 for background & font

    set_vram_buffer();

    title_screen_draw();
    sfx_music(MUSIC_INTRO);

    while (1) {
        ppu_wait_nmi();

        // HUD stays put, the ground below scrolls (only while racing): the sprite 0 hit splits them. After a hit
        // the whole screen shakes (the invulnerability only counts down in the race and in a room). The boss
        // overload shakes only the room: the split keeps the HUD still.
        if (game_state == STATE_ROOM && room_status.overload && !paused) {
            render_shake_overload(room_status.overload);
            hud_scroll_room(shake_x);
        } else {
            render_shake_update(!paused && (game_state == STATE_RACE || game_state == STATE_ROOM));   // a pause ends the shake (invuln stays frozen)
            hud_scroll(game_state == STATE_RACE, shake_x, shake_y);
        }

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
        case STATE_STORY:    state_story(pad_new); break;
        default:             state_gameover(pad_new); break;
        }

        switch (scene) {
        case SCENE_MAP:  render_map_sprites(epoch, screen_timer); break;
        case SCENE_ROOM: render_room_sprites(game_state == STATE_ROOM && room_status.hacking); break;
        case SCENE_RACE: render_all_sprites(game_state == STATE_RACE && invuln > INVULN_FRAMES - CRASH_POSE_FRAMES); break;
        default:         render_clear(); break;
        }
        render_shake_sprites();
    }
}
