#!/usr/bin/env python3
"""Read the rooms (assets/rooms.txt, drawn as ASCII) and check them: can Geeko get from his start to
every platform, terminal and the gate with the jump he has, in height (the rise) and in width (the gap)?

    python3 tools/check_rooms.py        # one line per room, then what is out of reach; exit 1 if any
    python3 tools/check_rooms.py -v     # also print each map as ASCII

A Room is rectangles of solid tiles (row0, row1, col0, col1, inclusive) plus object lists: the input
format of tools/build_rooms.py, which turns the playable rooms into assets/rooms.h for the game.
This script is a model of the jump, not the emulator: a recorded-input playthrough is
still the proof. The jump numbers come from src/geeko.h (same fixed-point order), with one tile
(8 px) of margin everywhere.
"""
import os
import re
import sys

W, H = 32, 30
FLOOR = 26          # top row of the floor
MARGIN = 8          # px of safety on every limit
RUN_PX = 2          # px/frame a jump across a gap is sized for: GEEKO_RUN_MAX is 2 (1 = "no run-up needed")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
_geeko_h = open(os.path.join(ROOT, "src", "geeko.h")).read()
_tuning_h = open(os.path.join(ROOT, "src", "tuning.h")).read()


def _const(pattern, name):
    m = re.search(pattern, _geeko_h)
    if not m:
        sys.exit(f"check_rooms.py: cannot find {name} in src/geeko.h (renamed? update the pattern)")
    return int(m.group(1), 0)


def _tuning(name):
    m = re.search(r"#define\s+" + name + r"\s+(\d+)", _tuning_h)
    if not m:
        sys.exit(f"check_rooms.py: cannot find {name} in src/tuning.h (renamed? update the pattern)")
    return int(m.group(1))


GRAVITY = _const(r"#define\s+GEEKO_GRAVITY\s+(0x[0-9a-fA-F]+|\d+)", "GEEKO_GRAVITY")
IMPULSE = _const(r"#define\s+GEEKO_JUMP\s+(0x[0-9a-fA-F]+|\d+)", "GEEKO_JUMP")

# The hook's cycle in src/tuning.h: its shadow, its fall speed and the frames before it aims again.
CEILING_SHADOW_FRAMES = _tuning("CEILING_SHADOW_FRAMES")
CEILING_FALL_PX = _tuning("CEILING_FALL_PX")
ROOM_FOE_CYCLE = _tuning("ROOM_FOE_CYCLE")


def frames_to_land(rise_px):
    """Frames from take-off until the arc comes back down through height rise_px (None: never gets there).
    Also returns the apex in px. 8.8 fixed point: vel += gravity; y += vel, like geeko.c."""
    y, v, t, apex = 0, -IMPULSE, 0, 0
    while t < 300:
        v += GRAVITY
        y += v
        t += 1
        apex = max(apex, -y)
        if v > 0 and -y <= rise_px * 256:
            return t, apex / 256
    return None, apex / 256


APEX = frames_to_land(0)[1]
MAX_RISE = int((APEX - MARGIN) // 8)    # tiles


def max_gap(rise):
    """Widest edge-to-edge gap (tiles) for a jump up by `rise` tiles, at RUN_PX px/frame."""
    if rise > MAX_RISE:
        return -1
    frames, _ = frames_to_land(rise * 8)
    return (frames * RUN_PX - MARGIN) // 8


class Room:
    def __init__(self, name, rects, terminals, gate, start, foes=(), cams=()):
        self.name, self.terminals, self.gate, self.start, self.foes = name, terminals, gate, start, foes
        self.cams = list(cams)                   # (row, left column) pairs: decoration, no reach test
        self.rects_list = list(rects)
        self.solid = [[False] * W for _ in range(H)]
        for r0, r1, c0, c1 in rects:
            for r in range(r0, r1 + 1):
                for c in range(c0, c1 + 1):
                    self.solid[r][c] = True

    def free(self, r, c):
        return 0 <= r < H and 0 <= c < W and not self.solid[r][c]

    def surfaces(self):
        """Runs (row, col0, col1) of solid cells with 2 free rows above (Geeko is 2 tiles tall)."""
        runs = []
        for r in range(3, H):
            c = 0
            while c < W:
                if self.solid[r][c] and self.free(r - 1, c) and self.free(r - 2, c):
                    c0 = c
                    while c + 1 < W and self.solid[r][c + 1] and self.free(r - 1, c + 1) and self.free(r - 2, c + 1):
                        c += 1
                    runs.append((r, c0, c))
                c += 1
        return runs

    def blocked(self, ra, rb, lo, hi):
        """A solid cell in the gap columns reaching up to the higher of the two surfaces."""
        for c in range(lo, hi + 1):
            for r in range(3, max(ra, rb)):
                if self.solid[r][c] and r >= min(ra, rb):
                    return True
        return False

    def link(self, a, b):
        """None if a jump or a drop gets Geeko from surface a to surface b, else (shortfall in tiles, why)."""
        (ra, a0, a1), (rb, b0, b1) = a, b
        overlap = not (b1 < a0 or b0 > a1)
        if b1 < a0:
            gap, lo, hi = a0 - b1 - 1, b1 + 1, a0 - 1
        elif b0 > a1:
            gap, lo, hi = b0 - a1 - 1, a1 + 1, b0 - 1
        else:
            gap, lo, hi = 0, 0, -1
        rise = ra - rb                           # > 0: b is higher
        if rise > MAX_RISE:
            return rise - MAX_RISE, f"it is {rise} tiles higher, a jump rises {MAX_RISE} at most"
        if rise > 0 and overlap:                 # b above a: jump from a column of a beside b's end
            if a0 < b0 or a1 > b1:
                return None
            return 1, "it is right above and covers it: there is no column to jump from"
        reach = max_gap(max(rise, 0))          # a drop falls longer than a level jump: at least as far
        if not overlap and gap > reach:
            how = f"a jump up {rise}" if rise > 0 else "a jump across" if rise == 0 else "a drop"
            return gap - reach, f"it is {gap} tiles away, {how} covers {reach}"
        if not overlap and self.blocked(ra, rb, lo, hi):
            return 1, "something solid is in the way"
        return None

    def edges(self, runs):
        return {i: {j for j, b in enumerate(runs) if j != i and self.link(a, b) is None}
                for i, a in enumerate(runs)}

    def land_row(self, c, r):
        """First solid row at or below r under the two tile columns c, c+1 (the tile a falling foe needs)."""
        while r < H:
            if self.solid[r][c] or (c + 1 < W and self.solid[r][c + 1]):
                return r
            r += 1
        return H

    def hook_problems(self):
        """A hook must be back at its rest row before its cycle restarts: the shadow, the fall and the same-speed
        reel back up, for every tile column it can aim at (0..W-2, see ceiling_aim in src/room.c)."""
        bad = []
        for foe in self.foes:
            if foe[0] != "h":
                continue
            row = foe[1]
            worst = 0
            for c in range(W - 1):
                drop = max(0, self.land_row(c, row + 2) * 8 - 16 - row * 8)
                frames = (drop + CEILING_FALL_PX - 1) // CEILING_FALL_PX
                worst = max(worst, CEILING_SHADOW_FRAMES + 2 * frames)
            if worst > ROOM_FOE_CYCLE:
                bad.append(f"the hook at row {row} col {foe[2]} needs {worst} frames to show its shadow, drop and reel "
                           f"back up, more than the {ROOM_FOE_CYCLE} of a cycle (src/tuning.h)")
        return bad

    def problems(self):
        """What Geeko cannot reach from his start: every platform out of the jump's range, with the
        reason (the dimension that falls short, measured from the nearest platform he can reach)."""
        runs = self.surfaces()
        adj = self.edges(runs)

        def run_of(r, c):
            for i, (rr, a, b) in enumerate(runs):
                if rr == r and a <= c <= b:
                    return i

        src = run_of(*self.start)
        if src is None:
            return [f"Geeko's start (row {self.start[0]} col {self.start[1]}) is not on a surface with 2 free rows above"]
        seen, todo = {src}, [src]
        while todo:
            for v in adj[todo.pop()]:
                if v not in seen:
                    seen.add(v)
                    todo.append(v)
        bad = []
        things = [(f"terminal {k + 1}", r, c) for k, (r, c) in enumerate(self.terminals)]
        if self.gate:
            things.append(("the gate", self.gate[0], self.gate[1]))
        for name, r, c in things:
            if run_of(r, c) is None:
                bad.append(f"{name} (row {r} col {c}) does not stand on a surface with 2 free rows above")
        for i, (r, c0, c1) in enumerate(runs):
            if i in seen:
                continue
            _, why, p = min(self.link(runs[p], runs[i]) + (p,) for p in seen)       # the nearest to reach it from
            pr, p0, p1 = runs[p]
            on = [name for name, tr, tc in things if run_of(tr, tc) == i]
            bad.append(f"platform at row {r}, columns {c0}-{c1}" + (f" ({', '.join(on)})" if on else "") +
                       f" is out of reach, from the platform at row {pr}, columns {p0}-{p1}: {why}")
        bad += self.hook_problems()
        return bad

    def ascii(self):
        g = [["#" if self.solid[r][c] else "." for c in range(W)] for r in range(H)]
        for r, c in self.terminals:
            for dr in (1, 2):
                for dc in (0, 1):
                    g[r - dr][c + dc] = "T"
        if self.gate:
            r, c, w = self.gate
            for dr in range(1, 4):
                for dc in range(w):
                    g[r - dr][c + dc] = "G"
        r, c = self.start
        g[r - 1][c] = "S"
        for r, c in self.cams:
            g[r][c] = g[r][c + 1] = "v"
        for foe in self.foes:                    # (letter, row, col) or, patrolling, (letter, row, col, last col)
            g[foe[1]][foe[2]] = foe[0]
            if len(foe) == 4:
                for c in range(foe[2] + 1, foe[3]):
                    g[foe[1]][c] = "-"
                g[foe[1]][foe[3]] = foe[0]
        first = next(r for r in range(3, H) if set(g[r]) != {"."})
        out = ["    " + "".join(str(c % 10) for c in range(W))]
        out += [f"{r:2d}  " + "".join(g[r]) for r in range(max(3, first - 1), H)]
        return "\n".join(out)


FL = (FLOOR, 29, 0, 31)

# ---- assets/rooms.txt: the rooms drawn as ASCII (the format is described at the top of that file) ----

FOE_LETTERS = "dbpclskho"     # drone, bug, popup, ceiling-tile spawner, laser, sparking machine, padlock, hook, bot
RANGED = "dbkol"              # these walk (or, the laser, span) between two letters: d-------d; the others are one letter
CAMERA = "v"                  # a decorative ceiling camera, two tiles wide (src/room.c)
HUD_ROWS = 3                  # rows 0-2 are the HUD: the playfield starts below them
ROOMS_FILE = os.path.join(ROOT, "assets", "rooms.txt")
ROW_LINE = re.compile(r"^\s*(\d+)\s+(\S{%d})\s*$" % W)


def rects_of(solid):
    """Disjoint rectangles (row0, row1, col0, col1) covering the solid cells: horizontal runs, merged with the
    run above when both have the same columns."""
    done, open_runs = [], {}                    # open_runs: (col0, col1) -> first row
    for r in range(H + 1):
        runs = set()
        c = 0
        while r < H and c < W:
            if solid[r][c]:
                c0 = c
                while c + 1 < W and solid[r][c + 1]:
                    c += 1
                runs.add((c0, c))
            c += 1
        for run in [k for k in open_runs if k not in runs]:
            done.append((open_runs.pop(run), r - 1, run[0], run[1]))
        for run in runs:
            open_runs.setdefault(run, r)
    return sorted(done)


def room_from_grid(name, grid, err):
    """grid: row number -> string of W characters. Problems are appended to err; returns a Room."""
    def cell(r, c):
        return grid[r][c] if r in grid else "."

    def bad(msg):
        err.append(f"room '{name}': {msg}")

    solid = [[cell(r, c) == "#" for c in range(W)] for r in range(H)]

    def ground(r, c0, c1):                      # is every cell of row r, columns c0..c1 solid?
        return r < H and all(solid[r][c] for c in range(c0, c1 + 1))

    foes = []
    for r in sorted(grid):
        c = 0
        while c < W:
            ch = grid[r][c]
            if ch not in ".#TGS-" + FOE_LETTERS + CAMERA:
                bad(f"row {r} col {c}: '{ch}' is not a room character")
            elif ch == CAMERA:
                pass                             # decoration: checked below
            elif ch == "-":
                bad(f"row {r} col {c}: a '-' belongs between two equal foe letters")
            elif ch in FOE_LETTERS:
                end = c + 1
                while end < W and grid[r][end] == "-":
                    end += 1
                if end == c + 1:
                    foes.append((ch, r, c))
                elif end < W and grid[r][end] == ch:
                    foes.append((ch, r, c, end))
                    c = end
                else:
                    bad(f"row {r} col {c}: the path of '{ch}' must end in another '{ch}'")
                    c = end - 1
            c += 1

    for f in foes:
        if (f[0] in RANGED) != (len(f) == 4):
            bad(f"foe '{f[0]}' at row {f[1]} col {f[2]}: " + (f"it needs a path, two '{f[0]}' joined by dashes"
                                                          if f[0] in RANGED else "it stays where it is, no dashes"))
        if len(f) == 4 and f[0] in "dbko" and f[2] == 0:
            # src/room.c moves a patrol's 16-bit x left by its speed, so below 0 it wraps to ~65400 and the
            # ">= foe_max" clamp turns the wrap into a jump to the right end of the path.
            bad(f"foe '{f[0]}' at row {f[1]} col 0: a patrol must not start at column 0 (src/room.c's x would wrap below 0)")
        if f[0] == "s" and f[2] % 2:
            bad(f"sparking machine at row {f[1]} col {f[2]}: it must be on an even column (its palette is per 2x2 block)")

    terminals, T = [], {(r, c) for r in grid for c in range(W) if cell(r, c) == "T"}
    for r, c in sorted(T):
        block = {(r, c), (r, c + 1), (r + 1, c), (r + 1, c + 1)}
        if (r, c) not in T:
            continue
        if not block <= T:
            bad(f"row {r} col {c}: a T must be part of a 2x2 block (a terminal)")
            T.discard((r, c))
            continue
        T -= block
        if r % 2 or c % 2:
            bad(f"terminal at row {r} col {c}: it must start on an even row and an even column (its palette is per 2x2 block)")
        if not ground(r + 2, c, c + 1):
            bad(f"terminal at row {r} col {c} does not stand on solid ground")
        terminals.append((r + 2, c))

    gates, G = [], {(r, c) for r in grid for c in range(W) if cell(r, c) == "G"}
    while G:
        r, c = min(G)
        w = 1
        while (r, c + w) in G:
            w += 1
        block = {(r + i, c + j) for i in range(3) for j in range(w)}
        if not block <= G:
            bad(f"gate at row {r} col {c}: it must be a block of G 3 rows high")
            G -= {(r, c + j) for j in range(w)}
            continue
        G -= block
        if c % 2 or w % 2:
            bad(f"gate at row {r} col {c}: it must start on an even column and be an even number of columns wide")
        if not ground(r + 3, c, c + w - 1):
            bad(f"gate at row {r} col {c} does not stand on solid ground")
        gates.append((r + 3, c, w))
    if len(gates) > 1:
        bad("there is more than one gate")

    starts = [(r, c) for r in grid for c in range(W) if cell(r, c) == "S"]
    if len(starts) != 1:
        bad(f"there must be exactly one S (Geeko's start), found {len(starts)}")
        starts = [(0, 0)]
    elif not ground(starts[0][0] + 1, starts[0][1], starts[0][1]):
        bad(f"S at row {starts[0][0]} col {starts[0][1]} does not stand on solid ground")

    cams, second = [], set()                     # a camera is two tiles wide: 'vv' is one camera, 'v.' too
    for r, c in sorted((r, c) for r in grid for c in range(W) if cell(r, c) == CAMERA):
        if (r, c) in second:
            continue
        cams.append((r, c))
        second.add((r, c + 1))
    for r, c in cams:
        if r < HUD_ROWS:
            bad(f"camera at row {r} col {c} is in the HUD: it hangs from the playfield, row {HUD_ROWS} or lower")
        elif c > W - 2:
            bad(f"camera at row {r} col {c} runs off the screen: it is two tiles wide")

    return Room(name, rects_of(solid), terminals, gates[0] if gates else None,
                (starts[0][0] + 1, starts[0][1]), foes, cams)


def parse_text(text, where):
    """The rooms of a rooms.txt as Rooms; a mistake stops with every message found."""
    blocks, err = [], []
    for n, line in enumerate(text.split("\n"), 1):
        s = line.strip()
        if not s or s.startswith("#") or s.isdigit():       # blank, comment, ruler
            continue
        if s.startswith("room "):
            blocks.append((s[5:].strip(), {}))
            continue
        m = ROW_LINE.match(line)
        if not m or not blocks:
            err.append(f"{where}:{n}: expected 'room NAME', a row (its number, then {W} characters) or a # comment")
        elif int(m.group(1)) >= H or int(m.group(1)) in blocks[-1][1]:
            err.append(f"{where}:{n}: row {m.group(1)} is outside 0-{H - 1} or given twice")
        else:
            blocks[-1][1][int(m.group(1))] = m.group(2)
    rooms = [room_from_grid(name, grid, err) for name, grid in blocks]
    if err:
        sys.exit("\n".join(err))
    return rooms


def parse(path):
    return parse_text(open(path).read(), os.path.relpath(path, ROOT))


ROOMS = parse(ROOMS_FILE)


def selftest():
    """The checker must say yes to possible rooms and no to impossible ones (start: floor col 2)."""
    def problems(*rects, terminal):
        return Room("t", [FL, *rects], terminals=[terminal], gate=None, start=(26, 2)).problems()
    assert not problems((22, 22, 4, 8), terminal=(22, 6)), "rise 4 from the floor, beside the platform"
    assert not problems((22, 22, 4, 8), (18, 18, 10, 14), terminal=(18, 12)), "rise 4, gap 1"
    assert not problems((22, 22, 4, 8), (18, 18, 16, 20), terminal=(18, 18)), "rise 4, gap 7 (the widest)"
    assert problems((22, 22, 4, 8), (18, 18, 17, 21), terminal=(18, 19)), "rise 4, gap 8 is too wide"
    assert problems((20, 20, 10, 14), terminal=(20, 12)), "rise 6 from the floor is too high"
    # what is out of reach is named with the dimension that falls short
    far = Room("t", [(26, 29, 0, 10), (22, 22, 20, 24)], terminals=[(22, 20)], gate=None, start=(26, 2)).problems()
    assert len(far) == 1 and "9 tiles away" in far[0] and "terminal 1" in far[0], far
    high = Room("t", [FL, (22, 22, 4, 8), (14, 14, 6, 10)], terminals=[(22, 6)], gate=None, start=(26, 2)).problems()
    assert len(high) == 1 and "8 tiles higher" in high[0], high
    drop = Room("t", [(26, 29, 0, 6), (27, 29, 15, 20)], terminals=[(27, 16)], gate=None, start=(26, 2)).problems()
    assert not drop, f"a drop of 1 row covers a level jump's gap of 8: {drop}"

    # the hook's cycle: a short drop fits before it aims again, a long one does not
    def hook_problems(row):
        return Room("t", [FL], terminals=[(26, 2)], gate=None, start=(26, 2), foes=[("h", row, 10)]).problems()
    assert not hook_problems(20), hook_problems(20)
    assert any("hook at row 3" in p for p in hook_problems(3)), hook_problems(3)

    # the file format: every room reads back as it prints, and the mistakes are named
    for room in ROOMS:
        again = parse_text("room x\n" + room.ascii(), "ascii")[0]
        assert (again.solid, again.terminals, again.gate, again.start, again.foes, again.cams) == \
               (room.solid, room.terminals, room.gate, room.start, room.foes, room.cams), room.name

    def room_text(*edits):                       # a floor on rows 26-27, plus (row, col, text) edits
        rows = {r: ["."] * W for r in range(2, 28)}
        rows[26] = rows[27] = ["#"] * W
        for r, c, text in edits:
            rows[r][c:c + len(text)] = text
        return "room t\n" + "\n".join(f"{r:2d}  {''.join(v)}" for r, v in sorted(rows.items()))

    def mistake(*edits):
        try:
            parse_text(room_text(*edits), "t")
        except SystemExit as e:
            return str(e)
    good = [(25, 2, "S"), (24, 10, "TT"), (25, 10, "TT")]
    assert mistake(*good) is None, "a small good room"
    assert "even row and an even column" in mistake((25, 2, "S"), (24, 11, "TT"), (25, 11, "TT"))
    assert "exactly one S" in mistake((24, 10, "TT"), (25, 10, "TT"))
    assert "2x2" in mistake(*good, (24, 20, "T"))
    assert "3 rows high" in mistake(*good, (24, 28, "GG"), (25, 28, "GG"))
    assert "must end in another" in mistake(*good, (24, 20, "d--"))
    assert "not a room character" in mistake(*good, (24, 20, "?"))
    assert "needs a path" in mistake(*good, (24, 20, "d"))
    assert "no dashes" in mistake(*good, (24, 20, "p--p"))
    assert "even column" in mistake(*good, (24, 21, "s"))
    assert "column 0" in mistake(*good, (24, 0, "d--d"))
    assert mistake(*good, (24, 0, "l--l")) is None, "a laser stays put, so column 0 is fine for it"
    assert mistake(*good, (24, 20, "v")) is None, "a camera is decoration, so no reach test"
    assert "HUD" in mistake(*good, (2, 20, "v")), "a camera hangs from the playfield, not from the HUD"
    assert "two tiles wide" in mistake(*good, (24, 31, "v"))


if __name__ == "__main__":
    selftest()
    failed = False
    for room in ROOMS:
        bad = room.problems()
        failed = failed or bool(bad)
        print(f"{room.name}: " + ("all reachable" if not bad else "OUT OF REACH"))
        for line in bad:
            print("  " + line)
        if "-v" in sys.argv:
            print(room.ascii() + "\n")
    sys.exit(1 if failed else 0)
