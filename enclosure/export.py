"""Turn check.py's output into print files: each display part the right way up, corner at 0,0,0.
Run in enclosure/ after check.py says "all clear":  python3 export.py <out-dir>"""
import sys, numpy as np, trimesh
FLIP = {"back"}                      # printed with its outside face on the bed
for p in ["shell", "tray", "back", "key", "stand", "test", "fit", "clamp", "joint"]:
    m = trimesh.load(f"{sys.argv[1]}/display_{p}.stl")
    if p in FLIP: m.apply_transform(trimesh.transformations.rotation_matrix(np.pi, [1, 0, 0]))
    m.apply_translation(-m.bounds[0]); m.export(f"stl/display_{'key_print_3' if p == 'key' else p}.stl")
    print(p, m.extents.round(1), "watertight", m.is_watertight)
