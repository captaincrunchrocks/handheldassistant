"""Builds every part and checks it: one solid piece, closed mesh, nothing overlapping.
Usage: python3 check.py <out-dir>   (needs openscad and: pip install trimesh manifold3d scipy networkx)"""
import itertools, os, subprocess, sys
import trimesh
here, out = os.path.dirname(os.path.abspath(__file__)), sys.argv[1]
os.makedirs(out, exist_ok=True)
P = {"display": ["shell", "tray", "back", "keys", "p_panel", "p_board", "p_cell", "p_ribbon", "key", "stand", "test"],
     "remote": ["tub", "deck", "lid", "cap", "p_board", "p_cell", "p_tp", "p_mic", "p_button", "p_slide", "test"]}
jobs = [(d, p, subprocess.Popen(["openscad", "-o", f"{out}/{d}_{p}.stl", "-D", f'part="{p}"', f"{here}/{d}.scad"], stderr=subprocess.PIPE, text=True)) for d in P for p in P[d]]
bad, M = 0, {}
for d, p, j in jobs:
    e = j.communicate()[1]
    m = M[d, p] = trimesh.load(f"{out}/{d}_{p}.stl")
    if p.startswith("p_") or p == "keys": continue
    n = len(m.split(only_watertight=False)); ok = n == 1 and m.is_watertight and "WARNING" not in e; bad += not ok
    print(f"{'ok  ' if ok else 'BAD '} {d} {p}: {n} piece(s), {' x '.join(f'{x:.1f}' for x in m.extents)} mm, {m.volume / 1000 * 1.24:.0f} g solid" + ("" if ok else e[-300:]))
for d in P:
    use = [p for p in P[d] if p not in ("key", "stand", "test")]
    for a, b in itertools.combinations(use, 2):
        v = trimesh.boolean.intersection([M[d, a], M[d, b]], engine="manifold")
        if not v.is_empty and v.volume > 0.05:
            bad += 1; print(f"BAD  {d}: {a} and {b} overlap by {v.volume:.1f} mm3 at {v.bounds.round(1).tolist()}")
print("all clear" if not bad else f"{bad} problem(s)"); sys.exit(bool(bad))
