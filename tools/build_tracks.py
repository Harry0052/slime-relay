#!/usr/bin/env python3
"""Builds the courses in data/tracks.json from short descriptions (the tiles
snap to a grid; see scripts/game/track.gd for what each letter is). Keeps the
tuning, names, plans and medal times already in the file.
   python3 tools/build_tracks.py"""
import json, os

H = 14          # rows; the ground's top is row 11
GROUND = 11


class G:
    def __init__(self, w):
        self.w = w
        self.g = [["."] * w for _ in range(H)]

    def put(self, x, y, c):
        self.g[y][x] = c

    def box(self, x0, x1, y0, y1, c="#"):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.g[y][x] = c

    def ground(self, x0, x1, top=GROUND, c="#"):
        self.box(x0, x1, top, H - 1, "#")
        if c != "#":
            self.box(x0, x1, top, top, c)

    def gap(self, x0, x1):
        self.box(x0, x1, GROUND, H - 1, ".")

    def rows(self):
        return ["".join(r) for r in self.g]


def first_hops():
    g = G(46)
    g.ground(0, 45)
    g.box(11, 12, 9, 10)            # a wall to hop over
    g.gap(20, 22)                   # a gap
    g.box(30, 31, 10, 10, "^")      # spikes
    g.put(2, 10, "S"); g.put(25, 10, "C"); g.put(43, 10, "F")
    return g


def bounce_hill():
    g = G(48)
    g.ground(0, 47)
    g.ground(11, 12, c="T")         # a trampoline right against a wall too tall to hop
    g.box(13, 14, 5, 10)
    g.box(19, 20, 10, 10, "^")      # spikes, a safe pad, spikes
    g.box(24, 25, 10, 10, "^")
    g.ground(31, 32, c="T")         # a trampoline before a wide gap
    g.gap(33, 36)
    g.box(40, 41, 8, 10)            # a last little wall
    g.put(2, 10, "S"); g.put(28, 10, "C"); g.put(45, 10, "F")
    return g


def jelly_slide():
    g = G(58)
    g.ground(0, 57)
    g.box(0, 57, 0, 6)              # a low cave roof
    g.box(24, 27, 7, 7, "v")        # drips: hop low (lean forward) under them
    g.box(48, 50, 7, 7, "v")
    g.ground(6, 16, c=">")          # a long slide...
    g.gap(17, 20)                   # ...over a gap
    g.box(31, 32, 9, 10)            # a jelly block
    g.ground(35, 43, c=">")
    g.gap(44, 46)
    g.box(51, 52, 10, 10, "^")
    g.put(2, 10, "S"); g.put(29, 10, "C"); g.put(55, 10, "F")
    return g


def zap_tunnel():
    g = G(48)
    g.ground(0, 47)
    g.box(0, 47, 0, 5)              # a low tunnel roof: no going over the beams
    for x in (11, 22, 34):
        g.box(x, x, 6, 10, "Z")
    g.box(15, 16, 10, 10, "^")
    g.gap(27, 29)
    g.box(38, 39, 10, 10, "^")
    g.put(2, 10, "S"); g.put(19, 10, "C"); g.put(45, 10, "F")
    return g


def sprinkle_steps():
    g = G(56)
    g.box(0, 6, 11, 13)             # the start pad
    g.box(10, 12, 9, 9)             # floating steps
    g.box(16, 18, 7, 7)
    g.box(23, 26, 8, 8)
    g.box(30, 33, 11, 11, "T")      # a cloud trampoline, low down
    g.box(37, 40, 6, 6)             # a high step
    g.box(45, 47, 8, 8)
    g.box(50, 55, 10, 13)           # the finish cliff
    g.put(2, 10, "S"); g.put(24, 7, "C"); g.put(53, 9, "F")
    return g


def relay_finale():
    g = G(50)
    g.ground(0, 49)
    g.ground(5, 9, c=">")           # a slide, then a short run-up
    g.gap(12, 14)
    g.ground(17, 18, c="T")         # a trampoline right against a tall block
    g.box(19, 20, 5, 10)
    g.box(24, 24, 6, 10, "Z")
    g.box(23, 25, 0, 5)             # the zapper hangs from a block: no going over
    g.box(28, 29, 10, 10, "^")      # spikes, a pad, spikes
    g.box(33, 34, 10, 10, "^")
    g.gap(39, 41)
    g.box(43, 46, 0, 6)             # a low ceiling with a drip
    g.box(44, 45, 7, 7, "v")
    g.put(2, 10, "S"); g.put(31, 10, "C"); g.put(48, 10, "F")
    return g


TRACKS = [
    ("first_hops", "First Hops", "meadow", first_hops, {}),
    ("bounce_hill", "Bounce Hill", "meadow", bounce_hill, {}),
    ("jelly_slide", "Jelly Slide", "caves", jelly_slide, {}),
    ("zap_tunnel", "Zap Tunnel", "caves", zap_tunnel, {"zap": {"period": 90, "on": 45}}),
    ("sprinkle_steps", "Sprinkle Steps", "sky", sprinkle_steps, {}),
    ("relay_finale", "Relay Finale", "sky", relay_finale, {"zap": {"period": 100, "on": 50}}),
]


def main():
    path = os.path.join(os.path.dirname(__file__), "..", "data", "tracks.json")
    db = json.load(open(path))
    old = {l["id"]: l for l in db.get("levels", [])}
    levels = []
    for tid, name, biome, fn, extra in TRACKS:
        lv = {"id": tid, "name": name, "biome": biome, "limit": 15}
        lv.update(extra)
        for k in ("plan", "gold", "silver"):
            if k in old.get(tid, {}):
                lv[k] = old[tid][k]
        lv["rows"] = fn().rows()
        levels.append(lv)
    db["levels"] = levels
    out = json.dumps(db, indent="\t")
    open(path, "w").write(out + "\n")
    print("wrote %d courses" % len(levels))


if __name__ == "__main__":
    main()
