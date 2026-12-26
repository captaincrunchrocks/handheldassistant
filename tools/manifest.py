"""Writes <dir>/manifest.json, which the phone reads to find the newest firmware."""
import hashlib, json, pathlib, sys
d = pathlib.Path(sys.argv[1])
v = (pathlib.Path(__file__).parent.parent / "VERSION").read_text().strip()
fw = {}
for n in ("display-p5", "display-p6", "remote"):
    b = (d / f"{n}.bin").read_bytes()
    assert b[0] == 0xE9 and v.encode() in b, f"{n}: not an image of version {v}"
    fw[n] = {"file": f"{n}.bin", "sha256": hashlib.sha256(b).hexdigest(), "size": len(b)}
(d / "manifest.json").write_text(json.dumps({"version": v, "firmware": fw}, indent=1))
print(f"manifest for {v}")
