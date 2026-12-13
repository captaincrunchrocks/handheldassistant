# Rugged enclosure: draft v0.1

Parametric OpenSCAD model: `enclosure.scad`. STLs are in `stl/` and previews in `previews/`.

> **Draft: measure before you print.** Every value marked `[MEASURE]` in the `.scad` file comes from a datasheet or an estimate. The values that matter most are: CM5 + heatsink stack height, the CM5 mounting-hole pattern, the e-paper module thickness and active-area offset, the USB-C position on the charger, and the mic port position. Change the parameter at the top of the file and re-export.

## Size

| | L × W × H (mm) |
|---|---|
| Shell + lid (bare) | 98 × 68 × 32 |
| With TPU bumper sleeve | ~102 × 72 × 34 (106 mm including the lanyard tab) |
| King-size cigarette pack (reference) | ~88 × 55 × 22 |

The bare shell is smaller than a phone in length and width, but about 3–4× a phone's thickness. Getting it down to cigarette-pack size needs the custom carrier PCB (Phase 3).

## Parts

| Part | Material | Qty | Print notes |
|---|---|---|---|
| `shell.stl` | ASA (best) or PETG | 1 | Open side up. 4 perimeters, 40% gyroid infill, 0.2 mm layers. Supports only for the USB-C and side holes. |
| `lid.stl` | ASA / PETG | 1 | Already flipped face-down, so the window recess prints flat. 4 perimeters. |
| `sleeve.stl` | TPU 95A | 1 | Print upright, slow (20–25 mm/s), 3 perimeters, 100% infill. |
| `gasket.stl` | TPU 85A–95A | 1 | Or use 1.5 mm silicone O-ring cord (~300 mm) in the groove instead. |
| `plunger_ptt.stl` | PETG | 1 | Flange down. |
| `plunger_nav.stl` | PETG | 2 | Flange down. |
| `usb_plug.stl` | TPU 95A | 1 | Friction-fit plug for the USB-C port. |

**Avoid PLA.** It softens at ~55–60 °C, which a car dashboard in summer will exceed.

## Hardware (not printed)

- 4 × M2.5 brass heat-set inserts, ~3.5 mm OD × 4–5 mm long (match `insert_d`)
- 4 × M2.5 × 8 stainless button-head screws + 4 × nylon/rubber M2.5 sealing washers
- 4 × M2.5 inserts + M2.5 × 6 screws for the CM5 standoffs
- 1 mm clear polycarbonate sheet for the display cover (~68 × 39 mm), bonded with 0.2 mm VHB/OCA tape
- 1 mm thermal pad (~45 × 32 mm) between the CM5 heatsink and the back wall
- Adhesive acoustic vent membrane (IP-rated, ~5 mm) over the mic port, inside
- 3 × 6 × 6 mm tactile switches on small perfboard pieces, glued behind the button holes
- VHB tape for the power boards (bq24074, U3V40F5, Pololu switch) and the Feather
- Lanyard cord, ≤3 mm

## Rugged features

- **3 mm walls/back/lid**, with rounded 7 mm corners to spread impact load.
- **TPU bumper sleeve** with 1.2 mm thicker corners. Its lips stand 1.2 mm proud of the front and back faces, so a face-down drop hits the bumper, not the display.
- **Perimeter gasket** in a groove at the wall midline, compressed by a tongue on the lid.
- **Sealed buttons**: the TPU sleeve covers the button holes and you press through it. The PTT button has 3 raised ribs so you can find it by feel. UP/DOWN are domes.
- **Recessed polycarbonate cover** protects the e-paper glass.
- **USB-C plug**; the mic port sits behind a vent membrane.
- **Thermal path**: the CM5 is mounted flipped, heatsink → thermal pad → 1.5 mm back-wall skin with external fin pockets.
- **Lanyard tab** moulded into the sleeve.

**Splash-resistant intent only.** It is not rated or tested for any IP level.

## Internal layout

| Zone | Back layer (z 0–14) | Front layer (z 14–26) |
|---|---|---|
| Left strip (y 1–20) | 18650 in two printed saddles | PTT switch (above the cell) |
| Right, bottom end | Power boards, stacked 2 high | – |
| Right, top end | CM5 + Nano Base Board (flipped) | Feather ESP32-S3 |
| Full face | – | 2.66" e-paper in the lid frame |

Fit notes:
- Don't fit the 40-pin header on the Nano Base Board. Solder wires directly.
- The Nano board's USB-A port may hit the Feather. Check the clearance; desolder the port if needed.

## Assembly order

1. Press the heat-set inserts into the 4 corner bosses and 4 CM5 standoffs.
2. Fit the thermal pad, then the CM5 stack (heatsink down), then screw it in.
3. Mount the power boards with VHB tape. Wire as in the wiring doc.
4. Seat the 18650 in its saddles. Add a foam strip on top so it can't rattle.
5. Glue the button switch boards behind the holes, plungers in place. Mount the mic against the top wall with the vent membrane.
6. Mount the Feather above the CM5 on 1 mm foam tape.
7. Bond the polycarbonate cover into the lid recess. Drop the display into the lid frame with the FPC exiting at the bottom end.
8. Lay the gasket in the groove. Close the lid and tighten the screws evenly (snug only; don't crush the gasket).
9. Stretch the TPU sleeve on.

## Open items for v0.2

- Replace the estimated keep-outs with measured dimensions and re-check clearances.
- Thermal test: run the LLM continuously for 5 min in the closed case. If the CM5 throttles (~80 °C+), enlarge the fin area or add an aluminium back plate.
- Drop test from 1.2 m onto concrete on each face/corner with a dummy load.
- Spray/splash test before trusting it in rain.
