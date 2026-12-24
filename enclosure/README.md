# Enclosure v0.4.1: display + remote (draft, black PLA)

**v0.4.1 changes (reprint these if you printed v0.4):** `remote_tub` and `remote_lid` had corner walls only
0.08 mm thick, inside corners that the square board and holder corners did not fit, and a lid lip that hit the
screw posts. The outer corner radius is now 6 mm (was 11), and the overall size is unchanged. `display_stand` had a
stray 0.01 mm sheet across the bottom of the screen. The other STLs are the same. The pictures in `previews/`
still show the v0.4 corners.

Two separate printed devices:

- **Display:** the EE04 board behind the 5.83" e-ink panel, plus a desk stand.
- **Remote:** the ESP32-S3 dev board, SPH0645 mic, one big push-to-talk button, an
  18650 cell and a TP4056 charger.

![both devices](previews/hero.png)

| | |
|---|---|
| ![display front](previews/display_front.png) | ![display back](previews/display_back.png) |
| ![display exploded](previews/display_exploded.png) | ![on the stand, side](previews/hero_side.png) |
| ![remote](previews/remote.png) | ![remote ports end](previews/remote_ports.png) |
| ![remote exploded](previews/remote_exploded.png) | |

The renders show the parts as they'd print in matte black PLA. The e-ink content is a
sample screen. In the exploded views, the coloured blocks are the bought parts
(EE04, panel, dev board, 18650 holder, TP4056, mic, button perfboard), drawn as
simple boxes.

**Status: draft, not yet printed.** The board and panel outlines come from Seeed's
KiCad file and Waveshare's drawing. The remote's parts are typical clone sizes.
Every value marked `[MEASURE]` in the `.scad` files must be checked against your
own parts before you print (list below). Print one test piece of each first.

## Sizes

| Part | Outside (mm) |
|---|---|
| Display case (shell + back) | **133.0 × 107.1 × 15.0** |
| Desk stand | 108 × 62 × 22, holds the display tilted back 18° |
| Remote | **92.6 × 55.1 × 30** (the 18650 holder sets the length; the dev board on its header pins sets the height) |

## Files

| File | Part | Print orientation | Notes |
|---|---|---|---|
| `stl/display_shell.stl` | Front shell + bezel | Face down | No supports. The window chamfer prints as a 45° overhang |
| `stl/display_back.stl` | Back cover | Outside down | Engraved lines and vent slots face the bed |
| `stl/display_keys.stl` | One key plunger (print 3) | Flange down | Print a spare; 0.12 mm layers |
| `stl/display_stand.stl` | Desk stand | Base down | Supports only inside the thumb cut-outs, if your printer needs them |
| `stl/remote_tub.stl` | Remote bottom | Base down | No supports; the USB slots are bridged |
| `stl/remote_lid.stl` | Remote top | Top down | The domed top edge needs a brim, not supports |
| `stl/remote_cap.stl` | Button cap | Dish up | Hollow; 100 % infill not needed |

Sources: `display.scad` and `remote.scad` (OpenSCAD 2021+). To export one part:

```bash
openscad -o stl/remote_lid.stl -D 'part="lid"' remote.scad
```

The `part` names are listed at the top of each file. The renders are made with
`render/index.html` (three.js) and `render/shoot.js` (Playwright); serve the folder
together with copies of the STLs and the proxy parts.

## Print settings (black PLA)

| Setting | Value |
|---|---|
| Layer | 0.20 mm (0.12 mm for the key plungers and the button cap) |
| Walls | 4 perimeters (the screw bosses need the material) |
| Top / bottom | 5 / 4 layers |
| Infill | 20 % gyroid |
| Nozzle / bed | Follow your filament; typically 205–215 °C / 60 °C |
| Seam | Rear or aligned, away from the front bezel |

PLA softens at about 55–60 °C. **Don't leave either device on a car dashboard or in
direct summer sun in Egypt.** If that's likely, print the same files in PETG
(walls and holes print about 0.1 mm tighter: check the fit test first).

## Hardware

| Item | Qty | Where |
|---|---|---|
| M2 × 6 self-tapping screws (pan head) | 4 | Display back cover → shell bosses |
| M2 × 16 self-tapping screws | 2 | Remote: from underneath, through the tub posts into the lid |
| M2 × 5 self-tapping screws | 2 | Remote: button perfboard onto the lid posts |
| 1 mm clear polycarbonate sheet, 125.8 × 99.9 mm (fills the pocket) | 1 | Optional window in front of the panel. The panel's own glass is the surface without it |
| 0.5 mm foam tape | ~30 cm | Behind the panel (it presses the panel to the bezel), and on top of the remote's dev board |
| Ø8 mm rubber feet | 4 + 4 | Stand and remote bottom (0.8 mm deep pockets) |
| Kapton tape | — | Over the dev board's header pins that face the TP4056 |

The 12 mm tactile switch goes on a 48 × 20 mm piece of perfboard with two M2 holes
20.5 mm either side of it. The button cap sits on it.

## Assembly: display

1. **Fit test first:** lay the panel in the shell's pocket. It should drop in with
   about 0.3 mm all round, and the active area should line up with the window.
2. (Optional) Put the PC window in the pocket, then the panel face down on it.
3. FPC: fold the tail back under the panel and plug it into the EE04's 24-pin
   connector (jumper on 24-pin, as on the bench).
4. EE04 bare side to the back of the panel, on a strip of foam, with its control
   edge against the **right** wall: USB-C, KEY0–2, RST and the power switch line up
   with the holes. Antenna stuck flat on the back cover, away from the FPC.
5. Drop the three key plungers into their holes from inside (flange inward).
6. Later, the LiPo goes between the ribs on the back cover, left of the board.
7. Back cover on with 4 × M2 × 6. Don't over-tighten: PLA strips.

## Assembly: remote

1. Wire it as in bench Stage 12 and Stage 14 and test it **before** closing it up.
2. 18650 holder into the tub between its rails (−Y side), with double-sided tape
   underneath. TP4056 on top of the holder at the +X end, with its USB-C in the slot.
3. Dev board (pins down) across the two end ribs, USB-C ports in the two slots at the
   +X end. Foam tape on top of it, so the lid holds it down.
4. Mic breakout into the cradle under the lid's grille, sound hole up (towards the
   grille). Button perfboard onto the two lid posts; cap through the lid from above.
5. Lid: slide the +X end in first (its tongue goes under the tub's ledge), close the
   −X end, then fit the 2 × M2 × 16 from below.
6. Lanyard through the corner slot if you want one.

⚠️ **Charging:** use the TP4056's USB-C (the port nearest the parting line).
**Take the cell out before plugging into the dev board's USB-C ports** for
programming: on most of these boards the USB 5 V would feed back into the TP4056
output and the cell (bench Stage 14).

## [MEASURE] before printing

| Value | File | Why |
|---|---|---|
| Panel border on the FPC edge (`a_bot` 8.18) | display.scad | Lines the window up with the active area |
| XIAO height, USB-C and side-switch heights on the EE04 | display.scad | Hole positions in the right wall |
| LiPo size (when bought) | display.scad | Battery ribs |
| Dev board size (69 × 26 assumed), pin height (`dev_h` 9.5 standoff), USB-C positions (`usb_dy`) | remote.scad | Port slots line up |
| RGB LED position (`led_c`) | remote.scad | Light hole |
| 18650 holder (77 × 21 × 18.5 assumed) | remote.scad | Tub length and rails |
| TP4056 module size and USB-C height | remote.scad | Charging slot |
| Mic breakout size and sound-hole position | remote.scad | Grille over the port |

Smaller remote later: the height comes from the dev board standing on its pin
headers. Removing the headers and wiring directly to the pads would save about 8 mm,
and that's soldering on the dev board only, never on the XIAO.
