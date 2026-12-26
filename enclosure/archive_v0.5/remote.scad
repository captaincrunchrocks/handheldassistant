// Handheld Assistant v0.5 - REMOTE (push-to-talk mic), draft
// ESP32-S3-1N16R8 dev board (DevKitC-1 clone) + SPH0645 mic + 12 mm push button +
// 6-pad TP4056 USB-C charger + one 802535 pouch cell (650 mAh) + slide switch.
// Print in black PLA. Units mm.
// Values marked [MEASURE] are estimates: measure your parts before printing.
//
// Axes: X = length (+X end has the charging port), Y = width, Z = up (z = 0 is the bottom).
// -Y column, front to back: the cell on edge in its own closed bay, then the charger on edge.
// +Y column: the dev board on standoffs, header pins down, with no opening for its USB ports.
// The talk button is on top at the +X end, the mic hole on top at the -X (front) end.
//
// part = "assembly" | "exploded" | "tub" | "lid" | "cap" | "key" |
//        "proxy_board" | "proxy_cell" | "proxy_tp4056" | "proxy_mic" | "proxy_switch" | "proxy_slide"
part = "assembly";
$fn = 64;

// ---------- parts [MEASURE] ----------
dev   = [69.0, 26.0, 1.6];    // dev board outline (clones vary: 63-70 x 25.5-28.5)
dev_h = 9.5;                  // standoff height: clears header pins (~8.5 mm below the PCB)
dev_top = 3.4;                // tallest part on top (module shield)
dev_end = 1.4;                // room for USB sockets that overhang the board's +X edge
cell  = [35.0, 8.0, 25.0];    // 802535 pouch, on edge: length, thickness, width (nominal, from its code)
bay   = [42.0, 10.5, 29.2];   // cell + its protection board, foam and side flaps, with room to swell
tp    = [26.0, 17.0, 1.6];    // TP4056 module: length, width, board thickness
tp_usb = 3.2;                 // its USB-C socket height above the board
mic   = [16.5, 12.7, 1.6];    // SPH0645 breakout (Adafruit-style), header pins not fitted
sw    = [12.0, 12.0, 7.3];    // 12 x 12 tactile switch incl. stem (without its round cap)
perf  = [32, 32, 1.6];        // perfboard the switch is soldered to, one corner cut 12 mm
slide = [8.6, 3.6, 3.6];      // SS12D00-type slide switch body: length, width, depth

// ---------- case ----------
wall = 2.4; floor_t = 2.0; lid_t = 2.2; clr = 0.4; r_out = 6;   // keep small: a larger radius leaves no wall outside the square inside corners
cav_r = 1; part_t = 1.6;                      // partition between the cell and everything else
Hz = floor_t + bay[2] + lid_t;                // 33.4: the cell on edge sets the height
split = Hz - lid_t - 4;                       // tub/lid parting line (lid has a 4 mm skirt)
L  = wall + bay[0] + part_t + 39.6;           // 85.6: cell bay, then the button and charger
Wd = wall + bay[1] + part_t + dev[1] + 2 * clr + wall;   // 43.7
bay_pos = [wall, wall, floor_t];
dev_pos = [L - wall - dev_end - dev[0], wall + bay[1] + part_t + clr, floor_t + dev_h];
tp_pos  = [L - wall - 0.3 - tp[0], 9.0, floor_t + 0.6];   // inner face of the board is at y + tp[2]; parts face -Y
btn_c   = [L - 22, Wd / 2];                   // talk button centre
pod     = 13.4;                               // button board posts, +/- from the button centre
mic_c   = [14.0, wall + bay[1] + part_t + 0.35 + mic[1] / 2 + 1.8];   // mic sound hole
led_c   = [30, 21];                           // status light hole [MEASURE]: over the board's RGB LED if you can
sl_c    = [23, 18.5];                         // slide switch centre (y, z) in the front (-X) wall, under the mic

module rrect(l, w, h, r) { hull() for (x = [r, l - r], y = [r, w - r]) translate([x, y, 0]) cylinder(r = r, h = h); }
// soft pebble shape: rounded plan, rounded top and bottom edges
module pebble(l, w, h, r, e = 3) {
  hull() for (x = [r, l - r], y = [r, w - r]) translate([x, y, 0]) {
    translate([0, 0, e]) cylinder(r = r, h = h - 2 * e);
    translate([0, 0, e]) scale([1, 1, e / r]) sphere(r = r);
    translate([0, 0, h - e]) scale([1, 1, e / r]) sphere(r = r);
  }
}

module body_solid() { pebble(L, Wd, Hz, r_out); }
module cavity() { translate([wall, wall, floor_t]) rrect(L - 2 * wall, Wd - 2 * wall, Hz - floor_t - lid_t, cav_r); }
module port(len, wid, h) { hull() for (s = [-1, 1]) translate([0, 0, s * (len - wid) / 2]) rotate([0, 90, 0]) cylinder(d = wid, h = h); }   // upright slot

// Two case screws, both outside the cell bay
function posts() = [[wall + 4.5, Wd - wall - 4.0], [wall + bay[0] + part_t + 5.1, wall + 3.45]];
tg_y = 26.5; tg_w = 12;       // hook at the +X end

// a cell bay wall: tied into the case below the parting line, and 0.15 mm clear of the lid above it
module partition(at, size, tied) {
  t = [for (k = tied) k ? 1 : 0];
  translate([at[0] - 0.1 * t[0], at[1] - 0.1 * t[1], floor_t - 0.01]) cube([size[0] + 0.1 * t[0], size[1] + 0.1 * t[1], split - floor_t]);
  translate([at[0] + 0.15 * t[0], at[1] + 0.15 * t[1], split - 0.1]) cube([size[0] - 0.15 * t[0], size[1] - 0.15 * t[1], Hz - lid_t - 0.3 - split + 0.1]);
}

// Slide switch, drawn from the middle of its face on the inside of the wall: +Y points out of the case.
// It sits on the front wall because a cradle on a side wall would stop the dev board from dropping in.
module at_front() { translate([wall, sl_c[0], sl_c[1]]) rotate([0, 0, 90]) children(); }
module slide_cradle() translate([-5.7, 0, -slide[1] / 2 - 0.1]) {
  rotate([90, 0, 90]) linear_extrude(11.4) polygon([[0.1, 0], [-slide[2] - 0.2, 0], [-slide[2] - 0.2, -0.8], [0.1, -4.4]]);
  for (x = [0, 10.1]) translate([x, -slide[2] - 0.2, -0.01]) cube([1.3, slide[2] + 0.3, slide[1]]);
}
module slide_cut() {   // lever slot, in a shallow recess so that a pocket is less likely to move it
  translate([-3, -1, -1.3]) cube([6, wall + 2, 2.6]);
  translate([0, wall - 1.0, 0]) rotate([-90, 0, 0]) hull() for (s = [-3.5, 3.5]) translate([s, 0, 0]) cylinder(d1 = 5.5, d2 = 7.5, h = 1.01);
}

key_s   = [5.0, 3.4, 17.5];                   // charger key
key_pos = [tp_pos[0] - 0.05 - key_s[0], tp_pos[1] + 0.3, floor_t + 0.02];

// --- bottom tub ---
module tub() {
  difference() {
    union() {
      difference() {
        intersection() { body_solid(); translate([-1, -1, -1]) cube([L + 2, Wd + 2, split + 1]); }
        cavity();
      }
      // cell bay: side and end partitions, almost up to the lid
      partition([wall, wall + bay[1]], [bay[0] + part_t, part_t], [true, false]);
      partition([wall + bay[0], wall], [part_t, bay[1] + part_t], [false, true]);
      // dev board rests on two end ribs between its header-pin rows, and hooks under a catch at the +X end
      for (x = [0.5, dev[0] - 3.5]) translate([dev_pos[0] + x, dev_pos[1] + 5, floor_t - 0.01]) cube([3, dev[1] - 10, dev_h + 0.01]);
      translate([L - wall, dev_pos[1] + 11.5, dev_pos[2] + dev[2] + 0.3]) rotate([-90, 0, 0]) linear_extrude(3) polygon([[0.1, 0], [-2.9, 0], [-2.9, -1.0], [0.1, -3.9]]);
      // charger: a groove for its lower edge, open beside its lights, and a socket for the key that locks it
      translate([tp_pos[0] + 5, tp_pos[1] + tp[2] + 0.15, floor_t - 0.01]) cube([tp[0] - 5, 1.4, 1.8]);
      for (x = [[5, 4], [21.5, 4.5]]) translate([tp_pos[0] + x[0], tp_pos[1] - 0.15 - 1.4, floor_t - 0.01]) cube([x[1], 1.4, 1.8]);
      translate([key_pos[0] - 1.35, key_pos[1] - 1.35, floor_t - 0.01]) difference() { cube([key_s[0] + 1.4, key_s[1] + 2.7, 3.4]); translate([1.2, 1.2, 0]) cube([10, key_s[1] + 0.3, 4]); }
      for (p = posts()) translate([p[0], p[1], floor_t - 0.01]) cylinder(d = 6.5, h = split - floor_t - 0.02);
      // shelf the lid hooks under
      translate([L - wall - 1.8, tg_y - 1, split - 3.7]) cube([1.9, tg_w + 2, 1.6]);
      at_front() slide_cradle();
    }
    for (p = posts()) translate([p[0], p[1], -1]) { cylinder(d = 2.3, h = split + 2); cylinder(d = 4.4, h = split - 12 + 1); }   // M2 x 16 from below (deep counterbore)
    // the only USB-C opening: the charger. The outer recess lets the plug's body come close enough
    translate([L - wall - 1, tp_pos[1] - tp_usb / 2, tp_pos[2] + tp[1] / 2]) port(9.6, 3.8, 5);
    translate([L - 1.4, tp_pos[1] - tp_usb / 2, tp_pos[2] + tp[1] / 2]) port(13, 7.4, 3);
    // charger lights show through two slots in the side
    for (x = [7.5, 12]) translate([tp_pos[0] + tp[0] - x - 1.1, -1, tp_pos[2] + 0.6]) cube([2.2, wall + 2, 3]);
    // cell wires leave the bay through a round-bottomed notch, high up and away from the screw post
    translate([wall + bay[0] - 1, wall + 7.6, Hz - lid_t - 6]) rotate([0, 90, 0]) { cylinder(d = 4, h = part_t + 2); translate([-10, -2, 0]) cube([10, 4, part_t + 2]); }
    at_front() slide_cut();
    // lanyard: in at the front, round the screw post, out at the side
    translate([-1, posts()[0][1] - 3.25 - 3.8, 5]) cube([wall + 2, 3.2, 3.2]);
    translate([posts()[0][0] + 3.25 + 0.8, Wd - wall - 1, 5]) cube([3.2, wall + 2, 3.2]);
    // grip dimples on the sides
    for (s = [0, 1]) translate([20, s ? Wd + 2.6 : -2.6, 15]) scale([2.6, 1, 1]) sphere(d = 7, $fn = 32);   // 0.9 mm deep
    // feet pockets
    for (x = [16, L - 24], y = [10, Wd - 10]) translate([x, y, -0.01]) cylinder(d = 8.4, h = 0.8);
  }
}

// --- lid with button well, mic grille, light hole ---
btn_d = 30;           // talk button cap diameter
function pods() = [[pod, pod], [pod, -pod], [-pod, pod]];   // three posts: the fourth corner makes room for a case screw
module lid() {
  difference() {
    union() {
      difference() {
        intersection() { body_solid(); translate([-1, -1, split]) cube([L + 2, Wd + 2, Hz]); }
        translate([wall, wall, split - 1]) rrect(L - 2 * wall, Wd - 2 * wall, Hz - lid_t - split + 1, cav_r);
      }
      // button guide tube
      translate([btn_c[0], btn_c[1], Hz - lid_t - 5]) cylinder(d = btn_d + 4.4, h = 5.01);
      // button board posts (perfboard screws on with 3 x M2)
      for (p = pods()) translate([btn_c[0] + p[0], btn_c[1] + p[1], Hz - lid_t - 9.2]) cylinder(d = 5, h = 9.21);
      // mic cradle: holds the breakout with its sound hole under the grille
      translate([mic_c[0] - mic[0] / 2 - 1.8, mic_c[1] - mic[1] / 2 - 1.8, Hz - lid_t - 3]) difference() {
        cube([mic[0] + 3.6, mic[1] + 3.6, 3.01]);
        translate([1.6, 1.6, -1]) cube([mic[0] + 0.4, mic[1] + 0.4, 4]);
      }
      // hold-down for the front of the dev board (1 mm foam pad on its end)
      translate([dev_pos[0] + 3.2, dev_pos[1] + 21.3, dev_pos[2] + dev[2] + 1]) cylinder(d = 6, h = Hz - lid_t - dev_pos[2] - dev[2] - 0.99);
      // lip that locates in the tub, left out along the whole cell bay so nothing points at the cell
      difference() {
        difference() {
          union() {
            translate([wall + clr, wall + clr, split - 2]) rrect(L - 2 * wall - 2 * clr, Wd - 2 * wall - 2 * clr, Hz - lid_t - split + 2.01, cav_r - clr);
            translate([wall - 0.1, wall - 0.1, split]) rrect(L - 2 * wall + 0.2, Wd - 2 * wall + 0.2, Hz - lid_t - split + 0.01, cav_r);   // joined to the skirt and the top
          }
          translate([wall + clr + 1.4, wall + clr + 1.4, split - 3]) rrect(L - 2 * wall - 2 * clr - 2.8, Wd - 2 * wall - 2 * clr - 2.8, 12, 0.8);
        }
        translate([0, 0, split - 3]) translate([wall, wall, 0]) cube([bay[0] + part_t + 2.4, bay[1] + part_t + 0.35, 12]);   // 2.4: the lid slides in by 1.5 to hook under the shelf
        for (p = posts()) translate([p[0], p[1], split - 3]) cylinder(d = 9.5, h = 2.99);
      }
      // hook at the +X end: this end goes in first, under the tub's shelf
      translate([L - wall - 3.4, tg_y, split - 5.3]) cube([1.4, tg_w, 5.31]);
      translate([L - wall - 3.4, tg_y, split - 5.3]) cube([2.9, tg_w, 1.3]);
      // screw sockets that meet the tub posts
      for (p = posts()) translate([p[0], p[1], split]) cylinder(d = 6.5, h = Hz - lid_t - split + 0.01);
    }
    // room round the tub's screw posts, for the lid to slide in
    for (p = posts()) translate([p[0], p[1], split - 12]) cylinder(d = 9.5, h = 11.99);
    // button well: a shallow dish so the thumb finds it without looking
    translate([btn_c[0], btn_c[1], Hz - 1.2]) cylinder(d1 = btn_d + 1, d2 = btn_d + 8, h = 1.3);
    translate([btn_c[0], btn_c[1], Hz - lid_t - 12]) cylinder(d = btn_d + 0.6, h = 16);
    translate([btn_c[0], btn_c[1], Hz - lid_t - 12]) cylinder(d = btn_d + 3.4, h = 7);   // room for the cap's flange
    for (p = pods()) translate([btn_c[0] + p[0], btn_c[1] + p[1], Hz - lid_t - 10]) cylinder(d = 1.7, h = 8);
    // mic grille: 7 holes over the sound port
    for (a = [0:60:300]) translate([mic_c[0] + 2.6 * cos(a), mic_c[1] + 2.6 * sin(a), Hz - lid_t - 1]) cylinder(d = 1.2, h = 5);
    translate([mic_c[0], mic_c[1], Hz - lid_t - 1]) cylinder(d = 1.2, h = 5);
    // status light hole (fill with clear glue or a bit of clear filament)
    translate([led_c[0], led_c[1], Hz - lid_t - 1]) cylinder(d = 3, h = 5);
    // screw pilots, stopping 1.2 mm below the outside
    for (p = posts()) translate([p[0], p[1], split - 1]) cylinder(d = 1.7, h = Hz - 1.2 - split + 1);
  }
}

// --- charger key: drops in behind the charger so that a plug cannot push it inwards ---
// It backs up the board's end face only, so the wires can leave from the pads on the -Y side.
// The button board sits 0.9 mm above it, which is meant to keep it in its socket.
module key() cube(key_s);   // origin: lower corner
module key_in_place() { translate(key_pos) key(); }

// --- talk button cap (origin = lid top surface) ---
// Hollow underneath: the switch sits inside it; a short stem presses the switch.
// Travel is limited by the flange meeting the guide tube (0.4 mm).
module cap() {
  difference() {
    union() {
      translate([0, 0, -7.6]) cylinder(d = btn_d, h = 8.8);        // body + top (1.2 mm proud)
      translate([0, 0, -8.8]) cylinder(d = btn_d + 2.4, h = 1.2);  // retaining flange
    }
    translate([0, 0, 1.2 + 40 - 1.0]) sphere(r = 40, $fn = 120);   // concave thumb dish
    translate([0, 0, -9]) cylinder(d = 22, h = 6.5);                // hollow for the switch
  }
  translate([0, 0, -4.0]) cylinder(d = 5, h = 1.6);                // stem
  translate([0, 0, 0.15]) difference() { cylinder(d = 8, h = 0.9); translate([0, 0, -1]) cylinder(d = 5, h = 3); }   // tactile ring
}
module cap_in_place(dz = 0) { translate([btn_c[0], btn_c[1], Hz + dz]) cap(); }

// --- proxies (not printed) ---
module proxy_board() {
  translate(dev_pos) { cube(dev); translate([16, 3.5, dev[2]]) cube([25.5, 18, dev_top]);
    for (dy = [6.5, 19.5]) translate([dev[0] - 7.3, dy - 4.5, dev[2]]) cube([7.5, 9, 3.2]); }
}
module proxy_cell() { translate([bay_pos[0] + 1, bay_pos[1] + (bay[1] - cell[1]) / 2, bay_pos[2] + (bay[2] - cell[2]) / 2]) cube(cell); }
module proxy_tp4056() { translate(tp_pos) { cube([tp[0], tp[2], tp[1]]); translate([tp[0] - 7.5, -tp_usb, tp[1] / 2 - 4.5]) cube([7.6, tp_usb, 9]); } }
module proxy_mic() { translate([mic_c[0] - mic[0] / 2, mic_c[1] - mic[1] / 2, Hz - lid_t - 1.6]) cube(mic); }
module proxy_switch() {
  translate([btn_c[0], btn_c[1], Hz - lid_t - 9.2 - perf[2]]) {
    linear_extrude(perf[2]) polygon([[-4, -16], [16, -16], [16, 16], [-16, 16], [-16, -4]]);
    translate([-sw[0] / 2, -sw[1] / 2, perf[2]]) cube([sw[0], sw[1], 3.6]);
    translate([0, 0, perf[2]]) cylinder(d = 6.4, h = sw[2] - 0.1);
  }
}
module proxy_slide() { at_front() { translate([-slide[0] / 2, -slide[2] - 0.05, -slide[1] / 2]) cube([slide[0], slide[2], slide[1]]); translate([-2, -0.05, -0.75]) cube([2, 4, 1.5]); } }

if (part == "assembly") {
  color("#1b1b1b") { tub(); lid(); cap_in_place(); }
} else if (part == "exploded") {
  color("#1b1b1b") { tub(); translate([0, 0, 20]) key_in_place(); }
  color("#2e6b3a") proxy_board(); color("#b9bdc2") translate([0, 0, 30]) proxy_cell(); color("#2a5a9a") translate([0, 0, 20]) proxy_tp4056(); color("#888") proxy_slide();
  color("#1b1b1b") translate([0, 0, 45]) lid();
  color("#7a2a8a") translate([0, 0, 38]) proxy_mic();
  color("#c8a46b") translate([0, 0, 32]) proxy_switch();
  color("#1b1b1b") cap_in_place(58);
} else if (part == "tub") tub();
else if (part == "lid") lid();
else if (part == "cap") cap();
else if (part == "key") key();
else if (part == "proxy_board") proxy_board();
else if (part == "proxy_cell") proxy_cell();
else if (part == "proxy_tp4056") proxy_tp4056();
else if (part == "proxy_mic") proxy_mic();
else if (part == "proxy_switch") proxy_switch();
else if (part == "proxy_slide") proxy_slide();

echo(str("Remote outer size: ", L, " x ", Wd, " x ", Hz, " mm"));
echo(dev_pos = dev_pos, tp_pos = tp_pos, btn_c = btn_c, mic_c = mic_c, split = split, posts = posts());
