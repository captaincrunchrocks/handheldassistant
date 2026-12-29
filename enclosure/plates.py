"""Arrange the print files on a 240 x 150 mm bed (long side left to right), flat on the bed: no raft, no brim (set BRIM = 5 to build one in).
Needs: pip install trimesh manifold3d shapely networkx scipy matplotlib
Run in enclosure/:  python3 plates.py"""
import os, trimesh, numpy as np
from shapely.geometry import Polygon
from shapely.ops import unary_union
import matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt

BED = (150, 240);   # laid out upright, turned 90 degrees on export
BRIM = 0; THICK = 0.25; GAP = 2 * BRIM + 6
PLATES = {   # rows along the long side
    'plate_1_remote':        [['remote_tub'], ['remote_lid'], ['remote_deck']],
    'plate_2_shell_tray':    [['display_shell'], ['display_tray']],
    'plate_3_back_stand':    [['display_back'], ['display_stand']],
    'plate_4_keys_clamps':   [['display_key_print_3'] * 4, ['display_clamp'] * 5],   # one spare of each
    'plate_5_remote_cap':    [['remote_cap']],
    'plate_0_screen_fit':    [['display_fit'], ['display_test']],      # quick test before plates 2 and 3
}

def outline(m, z=0.1):
    s, T = m.section([0, 0, 1], [0, 0, z]).to_2D()
    return unary_union([Polygon([(T @ [x, y, 0, 1])[:2] for x, y in p.exterior.coords]) for p in s.polygons_full])

def brimmed(name):
    m = trimesh.load(f'stl/{name}.stl')
    if name == 'display_test': m.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [0, 0, 1]))   # across the bed
    lo, hi = m.bounds
    m.apply_translation(-np.r_[(lo + hi)[:2] / 2, lo[2]])
    if not BRIM: assert m.is_watertight and m.body_count == 1, name; return m.copy(), m
    o = outline(m); ring = o.buffer(BRIM).difference(o.buffer(-0.3))
    ring = max(ring.geoms, key=lambda g: g.area) if ring.geom_type == 'MultiPolygon' else ring
    b = trimesh.creation.extrude_polygon(ring, THICK)
    u = trimesh.boolean.union([m, b], engine='manifold')
    extra = u.volume - m.volume
    assert u.is_watertight and u.body_count == 1 and 0 < extra <= b.volume + 1, (name, extra, b.volume)
    return u, m

os.makedirs('stl/plates', exist_ok=True)
fig, axes = plt.subplots(3, 2, figsize=(12, 12.6))
for ax, (plate, rows) in zip(axes.flat, PLATES.items()):
    done, y = [], 0
    for row in rows:
        x, h, line = 0, 0, []
        for n in row:
            u, m = brimmed(n); s = u.extents
            line.append((n, u, m, x + s[0] / 2)); x += s[0] + GAP - 2 * BRIM; h = max(h, s[1])
        x -= GAP - 2 * BRIM
        done += [(n, u, m, cx - x / 2, y + h / 2) for n, u, m, cx in line]; y += h + GAP - 2 * BRIM
    y -= GAP - 2 * BRIM; out = []
    ax.add_patch(plt.Rectangle((-BED[1] / 2, -BED[0] / 2), BED[1], BED[0], fc='#eef1f4', ec='#222'))
    for n, u, m, cx, cy in done:
        u.apply_translation([cx, cy - y / 2, 0]); m.apply_translation([cx, cy - y / 2, 0]); out.append(u)
        lo, hi = u.bounds; assert np.all(hi[:2] <= np.array(BED) / 2) and np.all(lo[:2] >= -np.array(BED) / 2), n
        for src, c in ((outline(u), '#f0a43a'), (outline(m), '#30343a')):
            for g in getattr(src, 'geoms', [src]): ax.fill(g.exterior.xy[1], [-v for v in g.exterior.xy[0]], color=c)
        c = m.bounds.mean(axis=0); small = 'key' in n or 'clamp' in n
        ax.text(c[1] + (9 if small else 0), -c[0], ('key' if 'key' in n else 'clamp') if small else n.split('_', 1)[1], color='#222' if small else 'w', ha='left' if small else 'center', va='center', fontsize=9)
    for i in range(len(out)):
        for j in range(i):
            a, b = out[i].bounds, out[j].bounds
            assert np.any(a[0][:2] > b[1][:2]) or np.any(b[0][:2] > a[1][:2]), 'overlap'
    p = trimesh.util.concatenate(out); p.apply_transform(trimesh.transformations.rotation_matrix(-np.pi / 2, [0, 0, 1])); p.export(f'stl/plates/{plate}.stl')
    e = p.extents; print(plate, 'x'.join(f'{v:.1f}' for v in e), 'mm, watertight', p.is_watertight, 'pieces', p.body_count)
    ax.set_title(f'{plate}\n{e[0]:.0f} x {e[1]:.0f} x {e[2]:.0f} mm', fontsize=10)
    ax.set_xlim(-123, 123); ax.set_ylim(-78, 78); ax.set_aspect('equal'); ax.axis('off')
fig.tight_layout(); fig.savefig('previews/plates.png', dpi=130)

# One part per file with a 10 mm hold-down brim, for an unheated bed: less plastic pulling at once, and one failure costs one part.
BRIM, THICK = 10, 0.3   # one first layer (0.27 mm)
os.makedirs('stl/single', exist_ok=True)
for i, n in enumerate(['display_fit', 'display_test', 'display_shell', 'display_tray', 'display_stand'], 2):
    u, m = brimmed(n)
    if u.extents[1] > u.extents[0]: u.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [0, 0, 1]))
    e = u.extents; assert e[0] <= BED[1] and e[1] <= BED[0] and abs(u.bounds[0][2]) < 1e-6, n
    u.export(f'stl/single/{i}_{n[8:]}_brim.stl'); print(n, 'x'.join(f'{v:.1f}' for v in e), 'mm with brim, watertight', u.is_watertight)
m = trimesh.load('stl/display_joint.stl'); assert m.is_watertight and m.bounds[0][2] == 0; m.export('stl/single/1_screw_test.stl')
# Cover and sliders with their hold-down edge built in: 12 mm on the cover's short sides and 9 on its long ones, 5 mm round each slider, none in the slider's fork.
def edged(name, w):
    m = trimesh.load(f'stl/{name}.stl'); o = outline(m); full = Polygon(o.exterior) if w > 5 else o.convex_hull
    ring = full.buffer(w).difference(full.difference(o)).difference(o.buffer(-0.3))
    ring = max(ring.geoms, key=lambda g: g.area) if ring.geom_type == 'MultiPolygon' else ring
    if w > 5:                                          # 9 mm on the long sides: the slicer's skirt (4.5 mm out) must stay inside Y +-76.5
        x0, y0, x1, y1 = full.bounds; ring = ring.intersection(Polygon([(x0 - w, y0 - 9), (x1 + w, y0 - 9), (x1 + w, y1 + 9), (x0 - w, y1 + 9)]))
    if w <= 5: ring = full.buffer(w).difference(full.difference(o).buffer(-0.05).buffer(0.04))      # flat bottom, no pockets: a whole sheet, open at the fork
    u = trimesh.boolean.union([m, trimesh.creation.extrude_polygon(ring, THICK)], engine='manifold'); u.apply_translation(-u.bounds[0])
    assert u.is_watertight and u.body_count == 1 and u.volume > m.volume, name; return u
u = edged('display_back', 12); assert u.extents[0] <= BED[1] and u.extents[1] <= BED[0]; u.export('stl/single/cover_with_edge.stl'); print('cover', u.extents.round(1))
S = [edged(f'display_{n}', 5) for n in ('slider', 'slider', 'slider_s', 'slider_s')]
for i, s in enumerate(S): s.apply_translation([i * 20 + (i > 1) * 8, 0, 0])
u = trimesh.util.concatenate(S); u.export('stl/single/power_sliders_with_edge.stl'); print('sliders', u.extents.round(1), u.body_count)
