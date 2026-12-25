# Enclosure v0.5: display + remote (draft, black PLA)

**v0.5 changes: the remote is redesigned** around one flat 802535 cell (650 mAh) in place of the 18650.
Print `remote_tub`, `remote_lid` and the new `remote_key`. `remote_cap` and all the display parts are unchanged.

- The cell stands in its own smooth bay, 42 × 10.5 × 29.2 mm, walled off from the screws, charger and boards.
- The charger has its own mount on the case, 14.5 mm from the cell in the drawing.
- The dev board's USB ports have no openings, so the charger is the only USB-C you can reach.
- There's an on/off switch in the front face, and 4 mm between the button board and the dev board (was 0.7).

Two separate printed devices:

- **Display:** the EE04 board behind the 5.83" e-ink panel, plus a desk stand.
- **Remote:** the ESP32-S3 dev board, SPH0645 mic, one big push-to-talk button, an
  650 mAh pouch cell, a TP4056 charger and an on/off switch.

![both devices](previews/hero.png)

| | |
|---|---|
| ![display front](previews/display_front.png) | ![display back](previews/display_back.png) |
| ![display exploded](previews/display_exploded.png) | ![on the stand, side](previews/hero_side.png) |

![remote v0.5, exploded](previews/remote_v0.5_exploded.png)

The top picture and the other `remote*.png` files still show the older v0.4 remote, and `render/` still
expects its parts. The renders show the parts as they'd print in matte black PLA. The e-ink content is a
sample screen. In the exploded views, the coloured blocks are the bought parts
(EE04, panel, dev board, cell, TP4056, mic, button perfboard), drawn as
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
| Remote | **85.6 × 43.7 × 33.4** (the cell on edge sets the height; the dev board sets the length) |

## Files

| File | Part | Print orientation | Notes |
|---|---|---|---|
| `stl/display_shell.stl` | Front shell + bezel | Face down | No supports. The window chamfer prints as a 45° overhang |
| `stl/display_back.stl` | Back cover | Outside down | Engraved lines and vent slots face the bed |
| `stl/display_keys.stl` | One key plunger (print 3) | Flange down | Print a spare; 0.12 mm layers |
| `stl/display_stand.stl` | Desk stand | Base down | Supports only inside the thumb cut-outs, if your printer needs them |
| `stl/remote_tub.stl` | Remote bottom | Base down | No supports; the openings are bridged |
| `stl/remote_lid.stl` | Remote top | Top down | The domed top edge needs a brim, not supports |
| `stl/remote_key.stl` | Charger key | **On its side** | Standing up, it could snap along a layer |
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
| M2 × 5 self-tapping screws | 3 | Remote: button perfboard onto the lid posts |
| 1 mm clear polycarbonate sheet, 125.8 × 99.9 mm (fills the pocket) | 1 | Window in front of the panel. Needed for everyday use: without it the panel's own glass is bare |
| 0.5 mm foam tape | ~30 cm | Behind the panel (it presses the panel to the bezel), and round the remote's cell. 1 mm foam on the front end of its dev board |
| Ø8 mm rubber feet | 4 + 4 | Stand and remote bottom (0.8 mm deep pockets) |
| Kapton tape | — | Over the underside of the button perfboard, and the dev board's header pins |

The 12 mm tactile switch goes in the middle of a 32 × 32 mm piece of perfboard with one corner cut off
(12 mm along each edge) and M2 holes in the other three, 13.4 mm from the switch each way. The button cap sits on it.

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

1. Wire it as in bench Stage 12 and Stage 14 and test it **before** closing it up. The
   charge resistor must already be changed. Finish with the cell disconnected.
2. File or sand the bay smooth. Nothing sharp should be able to touch the cell.
3. Slide switch into its cradle behind the front wall, lever through the slot. A dab of
   hot glue on its edges holds it. Keep glue out of the lever.
4. Charger on its edge in the groove, parts facing the near side wall, USB-C in its
   opening. Push the key down into the socket behind it. Trim its solder joints first.
5. Dev board (pins down): slide the USB end under the catch, then lower the front end.
   Kapton over the header pins.
6. Mic breakout into the cradle under the lid's grille, sound hole towards the grille.
   Trim the joints under the button perfboard, cover them with Kapton, and screw it to the
   three lid posts. Put the cap in first, from inside.
7. Cell last: thin foam round it, wires towards the button, up and out through the
   rounded notch. It must drop in without force. **Never press it in.** Plug it in
   (2-pin plug, fuse on the cell side). Do no soldering with the cell in the case. The plug's
   space isn't modelled yet: check that yours fits before you print.
8. Lid: hook the charging end under the tub's shelf, then lower the front end. No wire may
   be trapped. Fit the 2 × M2 × 16 from below; both screws are outside the cell's bay.
9. Lanyard: in at the front, round the screw post, out at the side.

⚠️ **Charging:** use the USB-C on the end, with the switch off, and don't leave it alone.
**Open the case and unplug the cell before you use the dev board's own USB-C ports.**

The case is meant to keep the cell away from sharp and hot parts. It doesn't make a
damaged cell safe. If the lid ever lifts or the case bulges, stop using it.

## [MEASURE] before printing

| Value | File | Why |
|---|---|---|
| Panel border on the FPC edge (`a_bot` 8.18) | display.scad | Lines the window up with the active area |
| XIAO height, USB-C and side-switch heights on the EE04 | display.scad | Hole positions in the right wall |
| LiPo size (when bought) | display.scad | Battery ribs |
| Dev board size (69 × 26 assumed), pin height (`dev_h` 9.5 standoff) | remote.scad | Ribs, catch and lid clearance |
| RGB LED position (`led_c`) | remote.scad | Light hole |
| Cell with its board, foam and side flaps (`bay` 42 × 10.5 × 29.2) | remote.scad | It must fit loosely, with room to swell |
| Slide switch (`slide` 8.6 × 3.6 × 3.6) | remote.scad | Cradle and lever slot |
| TP4056 module (`tp` 26 × 17 × 1.6) and USB-C height (`tp_usb`) | remote.scad | Charging opening, groove and key |
| Mic breakout size and sound-hole position | remote.scad | Grille over the port |

Smaller remote later: the cell on edge and the dev board on its pins both need the height, so
it would take a smaller dev board to shrink the case much.
