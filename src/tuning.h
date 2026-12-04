#ifndef TUNING_H
#define TUNING_H

// Game-balance numbers, all in one place. Plain numeric #defines (no expressions, no casts):
// change a value, `make`, play. tests/*.lua read this file, so they follow your values.
// Units: _S = seconds, _FRAMES = frames (60 per second, NTSC).
// Used by progress.c, hud.c, room_geeko.c, room.c, race_geeko.c, obstacles.c, main.c and read by the tests.

// The clock: one for the whole game.
#define GAME_TIME_S          480    // 8 minutes: 28,800 frames, fits the 16-bit frame counter
#define TIME_MAX_S           480    // bonuses never push the clock above this
#define HIT_TIME_PENALTY_S   5      // lost on a race crash
#define ROOM_HIT_TIME_PENALTY_S 10  // lost on contact with a foe in a room (a hacked terminal pays HACK_TIME_BONUS_S)
#define HACK_TIME_BONUS_S    10     // gained for every hacked terminal
#define CLOCK_WARN_S         30     // the clock blinks in its last this many seconds (hud.c)

// The clock is a 16-bit count of frames: 65535 frames = 1092 s is the most it can hold.
#if GAME_TIME_S > 1092 || TIME_MAX_S > 1092
#error "GAME_TIME_S and TIME_MAX_S must be at most 1092 (16-bit frame counter)"
#endif

// Race.
#define MPH_START            54     // a race starts at this speed ...
#define MPH_WARP             88     // ... and ends at this one (the time warp)
#define RACE_FRAMES_PER_MPH  53     // +1 MPH per this many frames: 54 -> 88 MPH in about 30 s (60 s from 20 MPH)
#define BOOST_MULT           2      // holding Right makes the MPH climb this many times faster (a shorter race, saves clock)
#define CRASH_MPH_LOSS       10     // speed lost on a crash (never below MPH_START)
#define INVULN_FRAMES        120    // no second hit for this long after a hit (race and rooms)
#define SHAKE_FRAMES         60     // the screen shakes for the first this many of them ...
#define SHAKE_PX             3      // ... by up to this many px, shrinking to 1 (render.c)
#define CRASH_POSE_FRAMES    20     // the race's crash pose and burst last this long after a hit
#if SHAKE_FRAMES > INVULN_FRAMES || SHAKE_FRAMES < CRASH_POSE_FRAMES
#error "SHAKE_FRAMES must be between CRASH_POSE_FRAMES and INVULN_FRAMES (progress.c INVULN_IDLE)"
#endif

// Race: Geeko moves across the road with Up and Down (A jumps, B ducks). A lane is the sprite's top y while
// standing: the road spans y 152..239 and the farthest lane puts the board on its first row. Nestopia and
// TVs hide the lines 0-7 and 232-239 (overscan), so the nearest lane keeps Geeko's last pixel row (lane + 16)
// and the shadow of a jump (lane + 17) on line 231 at most; tests/smoke.lua checks it.
#define LANE_TOP_Y           146    // farthest lane
#define LANE_BOTTOM_Y        214    // nearest lane
#define LANE_SPEED           2      // px per frame
#define LANE_AIM             24     // obstacles spawn within this many px of Geeko's lane

// Foes that move up and down (px). The race drone only ever rises above its flying line: lower, it would
// hit a ducking Geeko (its box must clear the crouched hitbox, see obstacles.c).
#define SPEED_BASE_PX        2      // race: px per frame the road scrolls at the start ...
#define MPH_PER_SPEED_PX     25     // ... plus 1 px per frame for every this many MPH
#define OBS_FIRST_SPAWN_FRAMES 40   // the first obstacle comes this long after the race starts
#define OBS_GAP_BASE_FRAMES  50     // frames to the next obstacle: this, + a random 0..OBS_GAP_SPREAD-1 ...
#define OBS_GAP_SPREAD       40
#define OBS_GAP_PER_SPEED    4      // ... minus this per px of speed ...
#define OBS_GAP_MIN_FRAMES   35     // ... never below this
#define OBS_GAP_EASY_FRAMES  12     // 1990: every gap and its minimum this much longer (1990 also has no drones)
#define OBS_GAP_HARD_STEP_FRAMES 5  // each era after 2000: gaps and minimum shorter by this
#define DRONE_LIFT_PX        8      // race drone: flies this far above its lane (its box must clear the crouched hitbox)
#define BUG_CYCLE_FRAMES     64     // race bug: on the ground for the first half of this, then a hop
#define DRONE_BOB_PX         12     // race drone: rises this far and back (a 128-frame cycle)
#define BUG_HOP_PX           24     // race bug: hops this high, in the second half of every 64 frames
#define ROOM_DRONE_BOB_PX    8      // room drone: rises this far above its patrol row and back
#define COYOTE_FRAMES        5      // jump press accepted for this many frames after leaving a ledge without jumping
#define JUMP_BUFFER_FRAMES   6      // jump press accepted up to this many frames before landing, executed on landing

// The hoverboard floats: while Geeko stands (race and rooms) he is drawn lifted by 0..GEEKO_BOB_PX px and back
// down over 64 frames. Only the drawing moves; the hitbox and the ground stay where they are.
#define GEEKO_BOB_PX         3

// Foes in the rooms. Speeds are 8.8 fixed point px per frame (128 = half a pixel). The laser, the
// sparks, the falling ceiling tiles and the hooks run a cycle of ROOM_FOE_CYCLE frames and start staggered.
#define ROOM_SLOW_SPEED      128    // drone, padlock
#define ROOM_FAST_SPEED      192    // Y2K bug
#define ROOM_BOT_SPEED       160    // bots
#define ROOM_POPUP_PX        16     // popup window: bobs this far up and down (a 128-frame cycle)
#define ROOM_MIMIC_RANGE_PX  40     // a bot answers a jump this close to it (centre to centre) ...
#define ROOM_MIMIC_DELAY_FRAMES 6   // ... after this many frames, with the race bug's hop curve ...
#define ROOM_MIMIC_REST_FRAMES 48   // ... then it rests this long and ignores jumps
#define ROOM_ALARM_SHIFT     1      // bots move at their speed times 2^this while Geeko hacks
// The ceiling cameras of every room (decoration, src/room.c): the recording light is this many frames on, then off.
#define CAM_BLINK_FRAMES     32
#define ROOM_FOE_CYCLE       120
#define LASER_ON_FRAMES      60     // the beam is on this long, off for the rest of the cycle
#define SPARK_ON_FRAMES      40
#define FOE_WARN_FRAMES      20     // the beam or the sparks blink this long before they turn on
#define CEILING_SHADOW_FRAMES    30     // a ceiling tile hangs in the ceiling with its shadow this long, then it falls
#define CEILING_FALL_PX          3      // px per frame

// Score. Tuned so that a flawless run is worth about 25,000 points (tests/smoke.lua checks the model).
#define SCORE_TICK_FRAMES    4      // race: every this many frames the speed adds points
#define SCORE_SPEED_DIV      20     // ... mph / this (20 MPH gives 1 point per tick, 88 MPH gives 4)
#define DODGE_POINTS         20     // per obstacle passed untouched, times the multiplier
#define DODGE_STREAK_STEP    3      // the multiplier grows by 1 every this many dodges in a row
#define MULT_MAX             5      // a hit puts the multiplier back to 1
#define TERMINAL_POINTS      100    // per hacked terminal
#define CLEAN_ROOM_POINTS    300    // for a room finished without being hit
#define FINISH_POINTS_PER_S  17     // for winning: seconds left on the clock times this

// Ranks, by final score (also shown on the game-over screen).
#define RANK_2_SCORE         5000   // SCRIPT KIDDIE
#define RANK_3_SCORE         13000  // SYSADMIN
#define RANK_4_SCORE         21000  // ROOT (below RANK_2_SCORE: NEWBIE)

// Level-select cheat for testing. 1 = on: on the time map LEFT/RIGHT pick any level (the five nodes),
// A starts its race, SELECT starts its room right away. 0 = off (a release build). Change it before
// building: make rebuilds by itself, and the tests that need the cheat say so when it is 0.
#ifndef DEV_LEVEL_SELECT
#define DEV_LEVEL_SELECT     1
#endif

// Invulnerability cheat for testing. 1 = on: Geeko is never hit, in the race or in a room, and blinks
// all the time. 0 = off (a release build). Change it before building. The tests that hit Geeko need 0.
#ifndef DEV_INVULNERABLE
#define DEV_INVULNERABLE     0
#endif

// The time map shown before each level: it stays this many frames, and A or Start skips it after
// MAP_SKIP_FRAMES.
#define MAP_FRAMES           360
#define MAP_SKIP_FRAMES      60

// A briefing ignores A and Start for this many frames, so a player who mashes A through the map still
// sees it (it never times out).
#define BRIEF_SKIP_FRAMES    60

// A story screen (src/story.c) ignores A and Start for this many frames: it follows the result card,
// whose A press would otherwise skip it at once. After that, A or Start advances it.
#define STORY_SKIP_FRAMES    60

// The game over / TO BE CONTINUED screen ignores the pad for this long, so the player can read it, and
// then starts a new game only on Start (main.c: state_gameover).
#define GAMEOVER_LOCK_FRAMES 180
#if GAMEOVER_LOCK_FRAMES > 255
#error "GAMEOVER_LOCK_FRAMES must fit the game over screen's frame counter (a byte)"
#endif

// Hacking: hold B this long next to a terminal.
#define HACK_FRAMES_1990     60
#define HACK_FRAMES_2000     75
#define HACK_FRAMES_2010     90
#define HACK_FRAMES_2020     105
#define HACK_FRAMES_BOSS     120

// The boss, THE MAINFRAME (src/boss.c). Hacking a terminal opens its eye for BOSS_OPEN_FRAMES; a tongue lash (tap B
// away from a terminal) that reaches the open eye takes a hit point; every BOSS_HITS_PER_WINDOW hits the eye shuts
// again, and then a terminal must be hacked again (a hack gives no time here). At 0 the boss is beaten and the gate opens.
// The foes of the room ramp up with the hit points (one third lost, two thirds lost).
#define BOSS_HP                 9
#define BOSS_HITS_PER_WINDOW    3
#define BOSS_OPEN_FRAMES        420
#define BOSS_HIT_POINTS         100    // score per hit
#define BOSS_FLASH_FRAMES       6      // the backdrop flashes white on a hit
#define BOSS_OVERLOAD_FRAMES    180    // beaten: the eye shuts, the backdrop flashes, cracks spread and the room
                                       // shakes (the HUD stays still), then the gate opens and the WIN card follows
#define TONGUE_FRAMES           14     // a lash lasts this long ...
#define TONGUE_WAIT_FRAMES      24     // ... and the next one can start this long after the first
#define TONGUE_REACH            20     // px the lash reaches past the snout
#if BOSS_HP > 9
#error "BOSS_HP must be at most 9 (the HUD shows it as one digit)"
#endif

#endif // TUNING_H
