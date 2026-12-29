"""Builds every part and checks it: one solid piece, closed mesh, nothing overlapping,
and every rigid part can be put in, in order.
Usage: python3 check.py <out-dir>   (needs openscad and: pip install trimesh manifold3d scipy networkx)"""
import itertools, os, subprocess, sys
import trimesh
here, out = os.path.dirname(os.path.abspath(__file__)), sys.argv[1]
os.makedirs(out, exist_ok=True)
P = {"display": ["shell", "tray", "back", "keys", "p_panel", "p_board", "p_cell", "p_ribbon", "p_screws", "clamps", "key", "clamp", "stand", "test", "fit", "joint", "slider", "slider_off", "slider_s"],
     "remote": ["tub", "deck", "lid", "cap", "p_board", "p_cell", "p_tp", "p_mic", "p_button", "p_slide", "test"]}
jobs = [(d, p, subprocess.Popen(["openscad", "-o", f"{out}/{d}_{p}.stl", "-D", f'part="{p}"', f"{here}/{d}.scad"], stderr=subprocess.PIPE, text=True)) for d in P for p in P[d]]
bad, M = 0, {}
for d, p, j in jobs:
    e = j.communicate()[1]
    m = M[d, p] = trimesh.load(f"{out}/{d}_{p}.stl")
    if p.startswith("p_") or p in ("keys", "clamps"): continue
    n = len(m.split(only_watertight=False)); ok = n == (2 if p == "joint" else 1) and m.is_watertight and "WARNING" not in e; bad += not ok
    print(f"{'ok  ' if ok else 'BAD '} {d} {p}: {n} piece(s), {' x '.join(f'{x:.1f}' for x in m.extents)} mm, {m.volume / 1000 * 1.24:.0f} g solid" + ("" if ok else e[-300:]))
for d in P:
    use = [p for p in P[d] if p not in ("key", "clamp", "stand", "test", "fit", "joint", "p_screws", "slider", "slider_off", "slider_s")]
    for a, b in itertools.combinations(use, 2):
        v = trimesh.boolean.intersection([M[d, a], M[d, b]], engine="manifold")
        if not v.is_empty and v.volume > 0.05:
            bad += 1; print(f"BAD  {d}: {a} and {b} overlap by {v.volume:.1f} mm3 at {v.bounds.round(1).tolist()}")
# Not a mirror image: from the back (component side, USB at the top) the EE04's controls are on the left, i.e. at low X
b, sh = M["display", "p_board"], M["display", "shell"]; left = b.bounds.mean(0)[0] < sh.bounds.mean(0)[0]
bad += not left; print(f"{'ok  ' if left else 'BAD '} display: board side matches Seeed's file")
# The glass: 2 mm of room where it goes in, slides down the sloped rim, and can't move more than 0.5 mm once seated
def glass(x, y, z):
    m = M["display", "p_panel"].copy(); m.apply_translation([x, y, z]); x = trimesh.boolean.intersection([m, M["display", "shell"]], engine="manifold")
    return not x.is_empty and x.volume > 0.02
for sx, sy in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
    hit = any(glass(sx * o, sy * o, z) for z in (0.05, 0.4, 0.8, 1.2, 1.6, 1.85, 4) for o in [min(2.2, 0.3 + z)]); bad += hit
    print(f"{'BAD ' if hit else 'ok  '} display: panel starts 2 mm off and slides to the middle, corner {sx, sy}")
for v in ((0.5, 0), (-0.5, 0), (0, 0.5), (0, -0.5)):
    held = glass(*v, 0.02); bad += not held; print(f"{'ok  ' if held else 'BAD '} display: seated panel stopped before {v} mm")
# Power slider: free in the shell at both ends of its travel, clear of the board as drawn and as it really sits, caught by the lever
brd = lambda y, z: (lambda m: (m.apply_translation([0, y, z]), m)[1])(M["display", "p_board"].copy())
def cut(a, b):
    x = trimesh.boolean.intersection([a, b], engine="manifold"); return 0 if x.is_empty else x.volume
for q in ("slider", "slider_off"):
    s = M["display", q]
    for n in ("shell", "tray", "back"): hit = cut(s, M["display", n]) > 0.02; bad += hit; print(f"{'BAD ' if hit else 'ok  '} display: {q} clear of {n}")
for z in (0, 0.8, 1.6):
    s = M["display", "slider"]; hit = cut(s, brd(0, z)) > 0.02; bad += hit; print(f"{'BAD ' if hit else 'ok  '} display: slider clear of the board, board {z} mm high")
    held = cut(s, brd(0.5, z)) > 0.02 and cut(s, brd(-0.5, z)) > 0.02; bad += not held; print(f"{'ok  ' if held else 'BAD '} display: lever moves the slider, board {z} mm high")
hit = any(cut(M["display", "slider"], brd(0, z)) > 0.02 for z in (3, 5, 7)); bad += hit; print(f"{'BAD ' if hit else 'ok  '} display: board drops onto the slider")
x = trimesh.boolean.intersection([brd(0, 1.2), M["display", "back"]], engine="manifold"); hit = not x.is_empty and x.volume > 0.02; bad += hit; print(f"{'BAD ' if hit else 'ok  '} display: cover clears the board sitting 1.2 mm high")
# Screws: they bite only in tray and shell, touch nothing bought, and no tip comes out near the glass or the cell
sc = M["display", "p_screws"]
for q in ("p_panel", "p_cell", "p_board", "p_ribbon", "back", "clamps", "keys"):
    x = trimesh.boolean.intersection([sc, M["display", q]], engine="manifold"); hit = not x.is_empty and x.volume > 0.05; bad += hit
    print(f"{'BAD ' if hit else 'ok  '} display: screws clear of {q}")
for one in sc.split():
    x = trimesh.boolean.intersection([one, trimesh.boolean.union([M["display", "tray"], M["display", "shell"]], engine="manifold")], engine="manifold")
    gap = min(trimesh.proximity.closest_point(M["display", q], one.vertices)[1].min() for q in ("p_panel", "p_cell")); poor = x.is_empty or x.volume < 8 or gap < 1.0; bad += poor
    print(f"{'BAD ' if poor else 'ok  '} display: screw at {one.centroid.round(0).tolist()} grips {0 if x.is_empty else x.volume:.0f} mm3 of plastic, {gap:.1f} mm from glass or cell")
# Can each rigid part be lowered into place past the parts already there? (x shift allowed where it goes in at an angle)
ORDER = {"display": [("p_panel", ["shell"], 0), ("tray", ["shell", "p_panel"], 0), ("p_board", ["shell", "tray", "keys"], 0), ("p_cell", ["shell", "tray", "p_board"], 0), ("clamps", ["shell", "tray", "keys", "p_board"], 0), ("back", ["shell", "tray", "keys", "p_board", "p_cell", "clamps"], 0)],
         "remote": [("p_slide", ["tub"], None), ("p_cell", ["tub"], 1.4), ("deck", ["tub", "p_cell", "p_tp", "p_slide"], 0), ("p_board", ["tub", "deck"], 1.4)]}
for d in ORDER:
    for p, there, dx in ORDER[d]:
        if dx is None: continue
        top = max(M[d, q].bounds[1][2] for q in there) - M[d, p].bounds[0][2]; worst = 0
        for i in range(1, int(top) + 2):
            m = M[d, p].copy(); m.apply_translation([dx, 0, i - 0.5])
            for q in there:
                v = trimesh.boolean.intersection([m, M[d, q]], engine="manifold")
                if not v.is_empty and v.volume > max(worst, 0.05): worst, why = v.volume, f"{q}, {i - 0.5} mm above its place, at {v.bounds.round(1).tolist()}"
        bad += worst > 0; print(f"{'BAD ' if worst else 'ok  '} {d}: {p} goes in" + (f" - blocked by {why}: {worst:.1f} mm3" if worst else ""))
print("all clear" if not bad else f"{bad} problem(s)"); sys.exit(bool(bad))
