---
name: project-nes-game-state
description: "The NES \"Hack to the Future\" project: repo facts and the decisions the user made; status lives in plan.md section 0, not here"
metadata:
  node_type: memory
  type: project
  originSessionId: 1b5b91a4-ef9a-4fbf-8e65-3a189a75f91f
  modified: 2026-10-25T00:00:00.000Z
---

**Status, open questions and next steps: `plan.md` section 0 (the only status document; no handoff files). History: `DIARY.md`.** Check `git log` / `git status`: the working tree often holds uncommitted work.

Repo facts:
* Public GitHub repo https://github.com/ilmanzo/hw26-hack-to-the-future (`origin/main`), licence **GPL-3.0**. Images (`*.png`, `*.jpg`, `*.jpeg`) are gitignored on purpose: the concept art is linked from an external site. `Containerfile` pins the llvm-mos SDK by SHA256; there is no local llvm-mos, build with `make podman`.
* History was rewritten and force-pushed 2026-10-19 (the other platform's game scrubbed from every commit message and file version); GitHub may serve old hashes until its GC; a local backup ref `refs/original/refs/heads/main` still exists (deleting it is the user's call).
* This memory directory lives in the repo (`memory/`); `~/.claude/projects/.../memory` is a symlink to it.

Decisions by the user (the why is in `plan.md` section 9 and `DIARY.md`):
* **RACE + HACK**: runner to 88 MPH, then single-screen rooms (hold B at a terminal). No combat, no tongue, no tail-hang (Mario-style jumping with inertia). **No death**: one clock, 8 minutes since 2026-10-25 (u16 frames; 10 before the race got shorter), crash or foe contact costs 5 s (a race crash also -10 MPH), a hacked terminal gives 10 s; only the clock at 0 is a game over. Balance numbers are `#define`s in `src/tuning.h`.
* **Mapper MMC3**. **Geeko is 16x16** (2x2 tiles, 2026-10-16), striped chameleon on a white hoverboard; the user wants to draw it by hand.
* **Free art** (CC0, or CC-BY with attribution kept) replaces the old art, Geeko stays; the race is a city street (2026-10-23). **Lanes**: Up/Down move Geeko across the road, A jumps, B ducks, Right is a throttle (the MPH climb x2); the bug hops, the drone bobs, the cone stands. See [[feedback-asset-licences]].
* Level-select cheat and invulnerability cheat are `#define`s in `tuning.h` (off in a release); `make test` needs the defaults. On the map LEFT/RIGHT pick the era and SELECT starts its room; every era has its own room now (2026-10-25).
* Rooms are drawn as ASCII in `assets/rooms.txt` (the user wants to design them there; `d-------d` is a patrol); the user wants more, harder foes with other movements, and the game should get harder with the eras (more hazards per level): planned in `plan.md` 8a.4a-8a.4b, not built.
* The street race is 30 s since 2026-10-25 (the user found 60 s too long; the first lever was a higher start speed: `MPH_START` 54, same climb). The score amounts were re-centred (`DODGE_POINTS` 20, `FINISH_POINTS_PER_S` 12, `CLEAN_ROOM_POINTS` 300; the user's to retune). The clock was cut to 8 minutes for it (`GAME_TIME_S` 480, `FINISH_POINTS_PER_S` 17).
* Geeko bobs 0-3 px on the hoverboard while he stands (2026-10-25); more idle animation is possible (tail, a shadow under the board).

**Why:** the user is building this for openSUSE Hack Week 26 (Nov 30 - Dec 4, 2026) and iterates in small steps, giving direction one message at a time.
**How to apply:** read `plan.md` first (section 0); do not re-ask resolved decisions; do not commit unless asked. Related: [[feedback-keep-docs-in-sync]], [[reference-nes-sibling-projects]].
