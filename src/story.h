#ifndef STORY_H
#define STORY_H

// The story screens: full screens of text after the title and between the levels (plan step 2.7). The text
// table is in src/story.c; main.c decides when each one appears and what follows it.

// One id per screen, in the order of the table.
#define STORY_INTRO   0   // 2054, Blackbox Corp and the trip back
#define STORY_1990    1   // the story of the first era ...
#define STORY_2000    2
#define STORY_2010    3
#define STORY_2020    4
#define STORY_BOSS    5   // 2054, before the boss room
#define STORY_END     6   // after the boss room
#define STORY_COUNT   7
#define STORY_NONE    0xff  // no further screen in this stop

// Draw story screen `id` (STORY_*) and turn rendering back on. Rendering is switched off first; the screen
// waits for A or Start (main.c ignores both for STORY_SKIP_FRAMES). The text is in BANK_CHR (banks.h), so
// this function switches to that bank.
void story_show(unsigned char id);

// The WIN card after the boss (plan 7.4): the clock left, the finish bonus (bonus) and the final score and
// rank, drawn like a story screen. main.c shows it where a boss result card would be; A or Start then shows
// STORY_END. The text is in BANK_CHR, like the story screens.
void win_show(unsigned int bonus);

#endif // STORY_H
