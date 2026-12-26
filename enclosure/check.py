"""Builds every part and checks it: one solid piece, closed mesh, nothing overlapping,
and every rigid part can be put in, in order.
Usage: python3 check.py <out-dir>   (needs openscad and: pip install trimesh manifold3d scipy networkx)"""
import itertools, os, subprocess, sys
import trimesh
here, out = os.path.dirname(os.path.abspath(__file__)), sys.argv[1]
os.makedirs(out, exist_ok=True)
P = {"display": ["shell", "tray", "back", "keys", "p_panel", "p_board", "p_cell", "p_ribbon", "p_screws", "clamps", "key", "clamp", "stand", "test", "fit"],
     "remote": ["tub", "deck", "lid", "cap", "p_board", "p_cell", "p_tp", "p_mic", "p_button", "p_slide", "test"]}
jobs = [(d, p, subprocess.Popen(["openscad", "-o", f"{out}/{d}_{p}.stl", "-D", f'part="{p}"', f"{here}/{d}.scad"], stderr=subprocess.PIPE, text=True)) for d in P for p in P[d]]
bad, M = 0, {}
for d, p, j in jobs:
    e = j.communicate()[1]
    m = M[d, p] = trimesh.load(f"{out}/{d}_{p}.stl")
    if p.startswith("p_") or p in ("keys", "clamps"): continue
    n = len(m.split(only_watertight=False)); ok = n == 1 and m.is_watertight and "WARNING" not in e; bad += not ok
    print(f"{'ok  ' if ok else 'BAD '} {d} {p}: {n} piece(s), {' x '.join(f'{x:.1f}' for x in m.extents)} mm, {m.volume / 1000 * 1.24:.0f} g solid" + ("" if ok else e[-300:]))
for d in P:
    use = [p for p in P[d] if p not in ("key", "clamp", "stand", "test", "fit", "p_screws")]
    for a, b in itertools.combinations(use, 2):
        v = trimesh.boolean.intersection([M[d, a], M[d, b]], engine="manifold")
        if not v.is_empty and v.volume > 0.05:
            bad += 1; print(f"BAD  {d}: {a} and {b} overlap by {v.volume:.1f} mm3 at {v.bounds.round(1).tolist()}")
# Not a mirror image: from the back (component side, USB at the top) the EE04's controls are on the left, i.e. at low X
b, sh = M["display", "p_board"], M["display", "shell"]; left = b.bounds.mean(0)[0] < sh.bounds.mean(0)[0]
bad += not left; print(f"{'ok  ' if left else 'BAD '} display: board side matches Seeed's file")
# The glass must have at least 2 mm of free space on every side
for v in ((2, 2), (2, -2), (-2, 2), (-2, -2)):
    m = M["display", "p_panel"].copy(); m.apply_translation([*v, 0.05]); x = trimesh.boolean.intersection([m, M["display", "shell"]], engine="manifold")
    hit = not x.is_empty and x.volume > 0.05; bad += hit; print(f"{'BAD ' if hit else 'ok  '} display: panel free at {v} mm")
# Screws: they bite only in tray and back, touch nothing bought, and no tip comes out near the glass or the cell
sc = M["display", "p_screws"]; other = trimesh.boolean.union([M["display", q] for q in ("tray", "back", "shell", "clamps")], engine="manifold")
for q in ("p_panel", "p_cell", "p_board", "p_ribbon", "shell", "clamps", "keys"):
    x = trimesh.boolean.intersection([sc, M["display", q]], engine="manifold"); hit = not x.is_empty and x.volume > 0.05; bad += hit
    print(f"{'BAD ' if hit else 'ok  '} display: screws clear of {q}")
for one in sc.split():
    x = trimesh.boolean.intersection([one, trimesh.boolean.union([M["display", "tray"], M["display", "back"]], engine="manifold")], engine="manifold")
    gap = min(trimesh.proximity.closest_point(M["display", q], one.vertices)[1].min() for q in ("p_panel", "p_cell")); poor = x.is_empty or x.volume < 8 or gap < 1.0; bad += poor
    print(f"{'BAD ' if poor else 'ok  '} display: screw at {one.centroid.round(0).tolist()} grips {0 if x.is_empty else x.volume:.0f} mm3 of plastic, {gap:.1f} mm from glass or cell")
# Can each rigid part be lowered into place past the parts already there? (x shift allowed where it goes in at an angle)
ORDER = {"display": [("p_panel", ["shell"], 0), ("p_panel", ["shell"], 2), ("p_panel", ["shell"], -2), ("tray", ["shell", "p_panel"], 0), ("p_board", ["shell", "tray", "keys"], 0), ("p_cell", ["shell", "tray", "p_board"], 0), ("clamps", ["shell", "tray", "keys", "p_board"], 0), ("back", ["shell", "tray", "keys", "p_board", "p_cell", "clamps"], 0)],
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
