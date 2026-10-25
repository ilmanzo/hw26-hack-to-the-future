#ifndef OBSTACLES_H
#define OBSTACLES_H

#include "game.h"

// Bugs (they hop), traffic cones (ground: jump) and drones (flying and bobbing: duck) that scroll in from
// the right, each on a lane of the road within LANE_AIM of Geeko's lane when it spawns. They hit by box
// overlap, so one on a lane far from Geeko's cannot touch him.

void obstacles_reset(void);

// One frame: spawn countdown and spawning, then move every active obstacle left.
void obstacles_update(void);

// 1 if any active obstacle overlaps the box (that obstacle then gives no dodge points).
unsigned char obstacles_hit(const struct Box *box);

// in_front 1: those on Geeko's lane or nearer (draw them before Geeko); 0: the farther ones (after).
void obstacles_draw(unsigned char in_front);

#endif // OBSTACLES_H
