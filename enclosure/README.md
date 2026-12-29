# Cases: display v0.9.2, remote v0.6 (black PLA)

**v0.9 changes how the display's cover is fixed.** Uses #4 × 1/2" flat-head wood screws (from the 347-piece kit, item 67621). Not printed yet.

| v0.8, printed | v0.9 |
|---|---|
| Edge screws went in sideways, between the layers, into lugs on the cover: the lugs split and broke off | **No lugs.** Six screws go through the cover, straight down the layers of the 8 mm top and bottom walls |
| Lip and lugs tore off the cover: the slicer had left open infill under them | Ribs 2.2 to 2.4 mm wide with a sloped foot, tied to the lip; **print the tray with a solid floor** (settings below) |
| 2.2 mm pilot holes | 2.4 mm, with a lead-in. `1_screw_test` tries 2.2, 2.4 and 2.6 |

| Glass free to move 2.3 mm each way, centred by eye with foam strips | **Sloped rim inside the frame.** The glass goes in with 2.3 mm free all round, slides down the slope and ends up centred with 0.4 mm free. No glue. Its corners touch nothing |
| 0.5 mm foam in a 0.6 mm space: the glass could rattle | 1 mm soft foam, squeezed to about 0.6 mm by the tray; three posts and the middle wall let the cover hold the tray down |

**Shell and cover must both be v0.9.** Tray (better reprinted: wider feet, 2.4 mm holes), keys, clamps and stand of v0.8 fit. The case is 6.8 mm taller.
The old shell and cover are in `archive_v0.8/`. The remote is unchanged.

**v0.9.2: new cover and a power slider, for the printed v0.9.1 shell and tray.** Not printed yet.
- The first cover curled up at its corners and stood off the shell. `single/cover_with_edge` is printed **flat inside face down**, with a hold-down edge built in (12 mm, 9 mm on the long sides so the skirt fits the bed), so any curl left
  is pulled flat by the screws. No ribs or lip; a raised field outside stiffens it. Its holes fit pan-head #4 × 1/2" screws (head 5.4 mm, flat underneath).
- The board sits about 0.8 mm higher than drawn and the switch lever ends inside the wall. `single/power_sliders_with_edge` carries it outside: two with a 3.2 mm
  knob, two with 2.8 mm. The fork is open upwards, so the board's height doesn't matter. Put it in from inside, before the board.

![power slider](previews/display_slider.png)


| First print (v0.6.1) | Since v0.8 |
|---|---|
| Screen too tight: 0.3 mm free on each side | **2.3 mm free on each side.** The tray now sits on a step in the shell, so it doesn't load the glass |
| Board loose on four pegs, so the buttons didn't press properly | **Four screwed clamps.** Pegs in the EE04's corner holes locate it; the screws go beside the board, because they are too thick for its holes |
| Back soft and flexible: plain 2 mm sheet, 5 screws | **3 mm with 3.5 mm ribs** and a deep locating lip, 6 screws |
| Tray 1.2 mm, front face 1.6 mm, walls 2.4 mm | Tray 2 mm, front face 2 mm, side walls 2.6 mm, top and bottom 8 mm (1 mm more beside the glass) |
| Brim built into the plates | **No raft, no brim** |

v0.6 is in `archive_v0.6/`; its keys, stand and back do not fit v0.9. **Don't print v0.5 or older.**

![both devices](previews/hero.png)
![display, exploded](previews/display_exploded.png)
![display, inside: board held by four clamps](previews/display_inside.png)
![sloped rim round the glass, cut through the side](previews/display_rim.png)
![back cover, ribs](previews/display_back_inside.png)
![remote, exploded](previews/remote_exploded.png)

| | v0.5 | v0.6 | |
|---|---|---|---|
| Remote | 85.6 × 43.7 × 33.4 mm | **77.2 × 33.6 × 31.2 mm** (cap 0.8 mm higher) | 35 % less volume |
| Display | 133.0 × 107.1 × 15.0 mm, no usable battery space | 130.8 × 105.7 × 16.6 mm; **v0.9: 137.2 × 122.1 × 21.2 mm** | With the 4000 mAh cell. Its width and height are set by the panel |

## Part sizes used

| Part | Size (mm) | From |
|---|---|---|
| EE04 board, holes, button and USB positions | 41.2 × 80.0 | Seeed's KiCad file; photo agrees |
| Panel; active area offset | 125.4 × 99.5 × 1.18; 8.2 | Datasheet; photo gives about 8.0 |
| Ribbon joiner / ribbon width / panel tail | 17.1 × 7.7 / 13.2 / 20 long | Photo |
| Cell for the display, marked 854985 | 85.3 × 49.8 with tape | Photo. **Thickness 8.5 from its code only** |
| Charger HW-373 | 27.9 × 17.3, USB sticks out 1.6 | Photo |
| Dev board | room for 64 × 28.2 | **Not measurable: it was tilted in the photo** |
| 650 mAh cell (802535) | room for 36 × 25.5 × 8.0 | **From its code: not in the photos** |
| Slide switch, 12 mm button | 8.7 × 3.7 × 3.7; 7.3 high | **Typical sizes: not in the photos** |

Photo sizes are good to about ±0.5 mm on small parts and ±1.5 mm on large ones. Heights can't be read from photos.

## Print in this order

0. **`single/1_screw_test`**: drive a screw through the small cover piece into each of the three holes (notches: 1 = 2.2, 2 = 2.4, 3 = 2.6 mm). If 2.4 splits or
   strips, change `s_pilot` in `display.scad`. Then try to snap the rib off the cover piece: it must not peel.
1. **`plate_0_screen_fit` first** (front frame and button strip). Lay the glass in the frame: let go of it off-centre: it must slide down
   the sloped rim, lie flat, and move less than 1 mm in total each way. Lies on the slope → `seat` in `display.scad` up by 0.2; moves more → down by 0.2.
   For the remote, `remote_test`: on the plate, lay the dev board (pins up), 650 mAh cell, charger
   and mic in their pockets. Push the slide switch's body into the small slot. The round hole is 2 mm
   smaller than the button cap. Hold the `display_test` strip against the EE04's button edge: USB, three keys,
   reset and switch must line up.
2. With calipers: the 4000 mAh cell must be 8.5 mm thick or less, the 650 mAh cell 8.0 mm or less.
3. Only then the real parts. `remote_test` doesn't fit → change `dev`, `cell`, `tp` or `slide` at the top of
   `remote.scad`; display → `gap` in `display.scad`. Then run `python3 check.py out`: it checks that nothing overlaps and that every
   rigid part can be put in, in order. `python3 export.py out` and `python3 plates.py` then write the display files and the plates.

0.2 mm layers (0.12 for the keys), 4 walls, 5 top and bottom layers, 40 % infill. **Tray: floor thickness 2.0 mm**, so that its posts don't stand on open infill and tear off. Display cover: raft off (its hold-down edge is in the file), floor and roof 1.0 mm. No supports, except under the button cap (`remote_cap`). The files are already the right way up.
### Ready-made plates for a 240 × 150 mm bed (MakerBot Replicator 2)

`stl/plates/`, made by `plates.py`. Parts lie flat on the bed: **raft off, brim off**. Level the bed and clean it first. If the shell's corners
lift, turn on a 5 mm brim in the slicer (there is no room for one on plate 2: use `stl/single/`), or set `BRIM = 5` in `plates.py`.

**If parts lift off an unheated bed:** use `stl/single/` instead: one part per file with a 10 mm brim built in, printed on blue painter's tape
wiped with isopropyl alcohol. Don't print on a textured PEI sheet made for a heated bed: cold PLA doesn't hold on it.

| Plate | Parts | Size (mm) | Layer | Supports |
|---|---|---|---|---|
| 0 | Test: front frame, button strip | 139 × 137 × 18 | 0.2 | Off |
| 1 | Remote tub, lid, deck | 108 × 77 × 25 | 0.2 | Off |
| 2 | Display shell, tray | 234 × 137 × 18 | 0.2 | Off |
| 3 | Display back, stand | 190 × 137 × 25 | 0.2 | Off |
| 4 | 3 keys + 1 spare, 4 clamps + 1 spare | 24 × 61 × 6 | 0.12 | Off |
| 5 | Remote button cap | 24 × 24 × 6 | 0.12 | On |

![Plates](previews/plates.png)

PLA softens at about 55–60 °C: **never leave either device in a car or in direct summer sun.** PETG is better if that's likely.

## Hardware

Display: 10 × #4 × 1/2" (12.7 mm) flat-head wood screws: 6 through the cover into the shell, 4 for the clamps. **Never longer: past the tips are the glass and the battery.** Remote: 2 × M2 × 16 from below, 4 × M2 × 5 for the button board.
Perfboard 27 × 28 mm, holes 21.8 × 23.2 mm apart, button in the middle. 0.5 and 1 mm foam tape, Kapton tape.

## Remote

Finish every bench test first: step 1 can't be undone.

1. Cut the dev board's pins level with their yellow plastic, and the mic's pins flush. Solder thin wires
   to the stubs. Two layers of Kapton over the cut ends.
2. Slide switch in its shelf, charger between its fences with the USB in the opening (lights towards the
   two slots). Solder all battery wiring outside the case, with the cell unplugged.
3. Cell last into its bay, with 0.5 mm foam below. **It must drop in; never press it.** Wires up through the round notch.
4. Deck on top: it is the wall between the cell and the solder points. Never leave it out.
5. Dev board on the deck, radio end under the small shelf at the front. Foam at the ends stops it moving.
   Fuse, plug and diode go beside it at the charging end.
6. Cap into the lid from inside, then the button board. Mic in its frame, sound hole to the grille.
7. Hook the lid in at the front, lower it, two screws from below. If it doesn't close by itself, a wire is trapped.

**Off to charge.** Slide the switch off before every charge, stay nearby, and unplug when it's full. With the switch
on, the charger never sees the current fall low enough to stop. Write "OFF TO CHARGE" on tape beside the port.

Its own USB ports are inside: open the case and **unplug the cell** before using them.

## Display

1. Panel face down in the shell, ribbon in the notch in the lower wall. Let it slide down the sloped rim until it lies flat; tap the shell
   lightly, never push the glass. From the front the picture must be centred. No glue.
2. Strips of **1 mm soft foam** on the underside of the tray, 5 mm wide, 3 to 8 mm in from its edges: whole left, right and top edge, and the bottom edge
   except within 20 mm of the ribbon. The sticky side goes on the tray, never on the glass. Tray in, resting on the step in the shell, ribbon folded round its notch, joiner lying flat. Tape its corners.
3. Three keys and the power slider into their holes from inside, fork open upwards, then the EE04 on its four pegs. Put a clamp at each corner, its foot on the board
   round the hole, and drive in one screw each until the head is level with the clamp. Stop there, then press each key: it must click and spring back. Fold the long ribbon once at 45° and lay it
   in the middle strip. No sharp creases.
4. **Stop: is the 4000 mAh cell cleared?** Its seller's data must allow at least 2.04 A charging and list a built-in
   protection board (over-charge, over-current, short circuit). If not, leave the cell out and run from USB.
   Then: cell on 0.5 mm foam, wires at the top. Antenna flat on the cover above the ribbon, not over the cell.
5. Cover on, then six screws through it, three along the top and three along the bottom. By hand; stop when the head is level.

**The 4000 mAh cell has bare wires.** Before it goes near the EE04: tape each end, fit a JST-PH plug, and do bench Stage 5
(polarity with a meter, then the charge current). The EE04 may charge at about 2 A, 0.5 C for this cell; its label doesn't give a limit.
A swapped plug can destroy the board.

There is about 1 mm in the remote and 2 mm in the display for a cell to swell. If a case bulges or its lid lifts, stop using and charging it.

## Not used

The battery level indicator (47 × 23 mm) would make the remote longer. The ESP32 board with the
18650 holder and OLED (about 118 × 30 mm) is longer than the whole remote and runs different firmware.
