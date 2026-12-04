#ifndef BOSS_H
#define BOSS_H

// THE MAINFRAME: the extra rules of the boss room (era 4, the last room of assets/rooms.txt) on top of the room engine
// (room.c). A head with a big eye is drawn on the background. Hacking a terminal opens the eye for a while; Geeko's
// tongue (tap B away from a terminal) takes a hit point off the boss when it reaches the open eye; every few hits the
// eye shuts and a terminal must be hacked again. The room's foes ramp up as the boss loses hit points, and when it
// is beaten the gate opens. State is private to boss.c; the numbers (BOSS_*, TONGUE_*) are in tuning.h.

// Draw the head and the eye and start the fight. Rendering must be off, and room_load() must not have flushed the
// attribute table yet.
void boss_load(void);

// One frame, after room_geeko_update(). pad_new: buttons pressed this frame; at_terminal: Geeko stands in the zone of a
// terminal he can hack (B hacks there, it does not lick). Returns 1 on the frame the eye shuts (the terminals come back).
unsigned char boss_update(unsigned char pad_new, unsigned char at_terminal);

void boss_shield_down(void);        // a terminal was hacked: the eye opens

void boss_draw(unsigned char hacking);   // the tongue, as sprites, on Geeko's snout (it rides the hover bob; hacking: his pose)

unsigned char boss_foes(void);      // the foes of the room that are active now: bit i = foe i
unsigned char boss_hp(void);        // hit points left
unsigned char boss_defeated(void);  // beaten, and the overload is over: open the gate
unsigned char boss_overload(void);  // frames of the overload left (the room shakes; 0 when it is over)

#endif // BOSS_H
