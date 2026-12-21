# Enclosure v0.2: EE04 build (draft)

> **Obsolete for the current design.** This v0.2 case was drawn around the 2.9"
> panel. The project now uses the 5.83" 648×480 panel (125.4 × 99.5 mm), so the
> case grows to about 133 × 108 × 15 mm. Enclosure v0.3 will be drawn after the
> bench tests, from the real panel, FPC and mic measurements. The files below are
> kept for reference: the board coordinates, control positions and print notes
> carry over.

The board outline and the positions of the USB-C, buttons, reset, power switch and
FPC connectors are taken from **Seeed's EE04 V1.2 KiCad PCB file**. Component
heights, the panel's active-area offset, the battery and the mic breakout are
estimates, marked `[MEASURE]` in `enclosure.scad`. Measure them on the real parts
and print a test shell before the final one.

![assembly](previews/assembly_back.png)

## Size

| | mm |
|---|---|
| Case (shell + back cover) | **51.1 × 91.3 × 14.6** |
| With TPU bumper | 54.9 × 95.1 × 17.6 |
| Panel window (active area + 0.6 mm) | 30.3 × 68.1 |

For comparison, a king-size cigarette pack is about 55 × 88 × 22 mm.

## Stack (front → back)

| Layer | Thickness (mm) |
|---|---|
| Front skin | 1.2 |
| Polycarbonate window, 1 mm, in a recess | 1.0 |
| e-paper panel | 1.05 |
| Foam tape | 0.5 |
| EE04 PCB, **mounted flipped**: bare side to the panel | 1.6 |
| Component cavity: XIAO + mic, or jumper + battery | 7.6 |
| Back cover | 1.6 |

The EE04 has no mounting holes. It's clamped between a ledge in the shell (on the
front) and the battery and mic stack, with foam, on the back.

## Controls

The EE04's on-board side buttons are all on one long edge, so every control is
on one side of the case (the right edge when you look at the screen):

| From top | Feature |
|---|---|
| USB-C | Charging + flashing, with a recess for the plug |
| KEY0 | Hold to talk, via a plunger |
| KEY1 | Up, via a plunger |
| KEY2 | Down / select, via a plunger |
| RST | 1.6 mm pinhole, so it can't be pressed by accident |
| Battery switch | Slot, needs a fingernail or pen tip |

## Parts

| File | Material | Qty | Print |
|---|---|---|---|
| `stl/shell.stl` | PETG or ASA | 1 | Front face down; supports only in the USB recess |
| `stl/back.stl` | PETG or ASA | 1 | Outside face down |
| `stl/plunger.stl` | PETG | 3 | Flange down |
| `stl/bumper.stl` | TPU 95A | 1 | Upright, no supports. Optional |

Hardware: 2 × M2×3 heat-set inserts, 2 × M2×6 countersunk screws, a 1 mm clear
polycarbonate sheet cut to 38.7 × 81 mm, foam tape, and an acoustic mesh patch
(Ø6 mm) for the mic port.

## Inside

![inside](previews/inside_from_back.png)

- **Mic** (purple): glued face-down in a pocket on the back cover, over the XIAO,
  next to the pins it uses (J4 + D9). Its sound hole lines up with the port in the
  back cover.
- **Battery** (blue): flat pouch in a fence on the back cover, over the
  low-profile area. The model assumes 30 × 40 × 4.2 mm; change `bat` to suit
  your cell.
- **Top bay** (7 mm): the panel's FPC tail, Seeed's 24-pin adapter and the FFC
  extension, plus the two screw bosses. The FFC folds round to J2 through a 4 mm
  side gap.
- **Antenna**: stick it to the inside of the back cover, top-right, at least 5 mm
  from the battery.

## Before printing, measure

1. Height of the XIAO shield and of the USB-C centre above the EE04 PCB.
2. Height of the side-switch actuators above the PCB, and how far they stick out
   past the edge.
3. The panel's active-area offset from its non-FPC end.
4. Your battery's size.
5. The sound-hole position on the mic breakout.

Edit those values at the top of `enclosure.scad`, then re-export:

```bash
for p in shell back plunger bumper; do openscad -D "part=\"$p\"" -o stl/$p.stl enclosure.scad; done
```

## Ruggedness: what this draft does and doesn't do

- Does: corner-thickened TPU bumper, recessed window (glass panel never touches
  the face), plungers instead of exposed switches, recessed reset, lanyard hole.
- Doesn't: it isn't sealed. Splash resistance is limited; the mic port and USB
  are open. A drop test comes after the first print.
