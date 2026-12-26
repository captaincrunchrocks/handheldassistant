// Desk assistant v0.6 - REMOTE: push-to-talk microphone. Plastic electronics case, FDM print
// in black PLA. Units mm. ESP32-S3 dev board + SPH0645 mic + 12 mm push button + HW-373 USB-C
// charger + 802535 cell (650 mAh) + slide switch.
// Sizes: [P] measured from photos on a 10 mm grid, [E] estimate: check with the test plate first.
//
// Three layers. Bottom: cell and charger. Then the deck, a closed floor that keeps the dev board's
// solder points away from the cell. On it the dev board, pins down, CUT LEVEL WITH THEIR YELLOW PLASTIC.
// Top: button and mic, in the lid. X = length (charging port at the far end), Z up.
// part = "assembly" | "tub" | "deck" | "lid" | "cap" | "test" | "p_board" | "p_cell" | "p_tp" | "p_mic" | "p_button" | "p_slide"
part = "assembly";
$fn = 48;

dev  = [64.0, 28.2, 1.6];     // dev board with its antenna, largest that fits [E]
pins = 2.5 + 0.5;             // yellow plastic, and tape over the cut pins
cell = [36, 25.5, 8.0];       // 802535 with tape [E]
tp   = [28.2, 17.4, 1.6];     // charger board [P]; its USB socket sticks out 1.6 [P]
mic  = [12.7, 16.7, 1.6];     // SPH0645 breakout, its pins cut off
sw_h = 7.3;                   // 12 mm push button, to the top of its stem
perf = [27, 28, 1.6];         // perfboard under the button
slide = [8.7, 3.7, 3.7];      // slide switch: length, depth, height [E]

wall = 2.4; flr = 2.0; top = 2.2; r = 5;
Li = 72.4; Wi = 28.8; L = Li + 2 * wall; Wd = Wi + 2 * wall;
lay = 9.6;                    // cell 8.0 + 0.5 foam + 1.1 to swell
zd = flr + lay; deck_t = 1.4; zb = zd + deck_t + pins; zbt = zb + dev[2];
zpf = zbt + 2.8; zpt = zpf + perf[2];                        // button board
Hz = zpt + sw_h + 1.9; zl = Hz - top;                        // outside top, inside top
split = 25; ledge = 0.8; sep = [41, 2.0];                   // cell bay is 41 x 27.2; then a 2 mm wall
btn = [41, Wi / 2]; pp = [10.9, 11.6]; cap_d = 22;
tpx = Li - tp[0] - 0.1; tpy = (Wi - tp[1]) / 2; tpz = flr + 0.7;
scr = [[Li - 2.6, 2.6], [Li - 2.6, Wi - 2.6]]; micc = [10.8, Wi / 2]; sx = 55.5; sz = flr + 6.9;

module in() translate([wall, wall, 0]) children();
module pebble(e = 3) hull() for (x = [r, L - r], y = [r, Wd - r], z = [e, Hz - e]) translate([x, y, z]) scale([1, 1, e / r]) sphere(r = r);
module sl(len, wid, dep) rotate([0, 90, 0]) hull() for (s = [-1, 1]) translate([0, s * (len - wid) / 2, 0]) cylinder(d = wid, h = dep);

module tub() difference() {
  union() {
    difference() {
      intersection() { pebble(); cube([L, Wd, split]); }
      in() translate([0, ledge, flr]) cube([Li, Wi - 2 * ledge, Hz]);
      in() translate([0, 0, zd]) cube([Li, Wi, Hz]);
    }
    in() {
      translate([sep[0], -0.1, flr - 0.1]) cube([sep[1], Wi + 0.2, lay + 0.1]);
      for (y = [tpy - 1.4, tpy + tp[1] + 0.2]) translate([tpx + 1, y, flr - 0.1]) cube([22, 1.2, 3.1]);    // charger fences
      for (x = [4, 14]) translate([tpx + x, tpy, flr - 0.1]) cube([1.6, tp[1], 0.8]);
      for (p = scr) intersection() { translate([p[0], p[1], flr - 0.1]) { cylinder(d = 6, h = split - flr + 0.1); translate([0, p[1] < 9 ? -4 : -0.01, 0]) cube([4, 4.01, split - flr + 0.1]); } translate([0, -0.2, 0]) cube([Li + 0.2, Wi + 0.4, 99]); }
      translate([sx - 5.9, Wi, sz - slide[2] / 2 - 0.1]) rotate([90, 0, 90]) linear_extrude(11.8) polygon([[0.1, 0], [-4, 0], [-4, -0.7], [0.1, -4.7]]);
      for (x = [-5.9, 4.5]) translate([sx + x, Wi - 4, sz - slide[2] / 2 - 0.2]) cube([1.4, 4.1, slide[2]]);
      translate([-0.1, Wi / 2 - 5, 24.9]) rotate([-90, 0, 0]) linear_extrude(10) polygon([[0, 0], [1.7, 0], [1.7, 0.8], [0, 2.6]]);   // shelf for the lid's hook
    }
  }
  in() translate([sx - 4.5, Wi - ledge - 0.1, sz - slide[2] / 2 - 0.1]) cube([9, ledge + 0.1, 9]);         // slide switch sits against the wall
  in() translate([sx, Wi, sz]) { translate([-2.6, -1, -1.2]) cube([5.2, 9, 2.4]); hull() { translate([-2.8, 1.2, -1.4]) cube([5.6, 0.01, 2.8]); translate([-5, wall, -3]) cube([10, 0.1, 6]); } }
  in() translate([Li - 1, Wi / 2, tpz + tp[2] + 1.6]) sl(12.8, 7, 9);                                    // charging: the plug's body fits through
  in() for (x = [8.5, 14]) translate([Li - x - 1.2, -9, tpz + 1]) cube([2.4, 10, 3]);                    // charger lights
  in() for (p = scr) translate([p[0], p[1], -1]) { cylinder(d = 2.3, h = 40); cylinder(d = 4.1, h = split - 12 + 1); }   // M2 x 16 from below
  for (s = [-1.9, Wd + 1.9]) translate([24, s, 12]) scale([2.6, 1, 1]) sphere(d = 5.6);
}
module deck() in() difference() {
  union() {
    translate([0.25, 0.25, zd]) cube([Li - 0.5, Wi - 0.5, deck_t]);
    translate([Li - 6, Wi / 2 - 3, tpz + tp[2] + 3.3]) cube([5, 6, zd - tpz - tp[2] - 3.2]);           // holds the charger down
  }
  for (p = scr) translate([p[0] - 3.3, p[1] - 3.3, 0]) cube([9, 6.6, 99]);
  translate([-1, Wi / 2 - 5.5, 0]) cube([2.9, 11, 99]);                                                      // to pass the shelf
  hull() { translate([37.5, 3.6, zd - 1]) cylinder(d = 5, h = 9); translate([37.5, 0, zd - 1]) cylinder(d = 5, h = 9); }        // cell wires
  hull() for (y = [8, Wi - 8]) translate([sep[0] + 6, y, zd - 1]) cylinder(d = 5, h = 9);                    // charger wires
  hull() for (x = [-3, 3]) translate([sx + x, Wi - 3, zd - 1]) cylinder(d = 3.4, h = 9);                    // switch wires
}
module lid() difference() {
  union() {
    difference() {
      intersection() { pebble(); translate([0, 0, split]) cube([L, Wd, Hz]); }
      in() translate([0, 0, split - 1]) cube([Li, Wi, zl - split + 1]);
    }
    in() {
      translate([btn[0], btn[1], zl - 1.8]) cylinder(d = cap_d + 3.4, h = 2);
      for (x = [-1, 1], y = [-1, 1]) translate([btn[0] + x * pp[0], btn[1] + y * pp[1], zpt]) cylinder(d = 5, h = zl - zpt + 0.1);
      translate([micc[0] - mic[0] / 2 - 1.5, micc[1] - mic[1] / 2 - 1.5, zl - 2.8]) difference() { cube([mic[0] + 3, mic[1] + 3, 2.9]); translate([1.3, 1.3, -1]) cube([mic[0] + 0.4, mic[1] + 0.4, 9]); }
      translate([22, Wi / 2, zbt + 4.0]) cylinder(d = 4.5, h = zl - zbt - 3.9);                               // over the radio module
      translate([58.5, Wi / 2, zbt + 0.8]) cylinder(d = 3.6, h = zl - zbt - 0.7);                              // between the USB sockets
      translate([dev[0] + 1.4, Wi / 2 - 2, zb]) cube([1.4, 4, zl - zb + 0.1]);                                // behind the board
      for (p = scr) intersection() { translate([p[0], p[1], split]) { cylinder(d = 6, h = zl - split + 0.1); translate([0, p[1] < 9 ? -4 : 0, 0]) cube([4, 4, zl - split + 0.1]); } translate([0, -0.2, 0]) cube([Li + 0.2, Wi + 0.4, 99]); }
      for (y = [0.25, Wi - 1.45]) translate([20, y, split - 1.6]) cube([44, 1.2, zl - split + 1.7]);           // lip
      translate([0, Wi / 2 - 4.5, 0]) { translate([1.9, 0, 21.6]) cube([1.8, 9, zl - 21.5]); translate([0, 9, 0]) rotate([90, 0, 0]) linear_extrude(9) polygon([[0.4, 21.6], [2, 21.6], [2, 24.0], [1.7, 23.85], [0.4, 22.45]]); }   // hook
    }
  }
  in() translate([btn[0], btn[1], 0]) { translate([0, 0, zl - 9]) cylinder(d = cap_d + 0.6, h = 20); translate([0, 0, Hz - 1]) cylinder(d1 = cap_d + 0.6, d2 = cap_d + 4, h = 1.01); translate([0, 0, zpt]) cylinder(d = cap_d + 2.8, h = zl - 1.8 - zpt); }
  in() for (x = [-1, 1], y = [-1, 1]) translate([btn[0] + x * pp[0], btn[1] + y * pp[1], zpt - 1]) cylinder(d = 1.7, h = zl - zpt + 0.5);
  in() translate([micc[0], micc[1], zl - 1]) { cylinder(d = 1.3, h = 9); for (a = [0:60:300]) rotate(a) translate([2.6, 0, 0]) cylinder(d = 1.3, h = 9); }
  in() translate([24, 23.5, zl - 1]) cylinder(d = 2.5, h = 9);                                              // status light
  in() for (p = scr) translate([p[0], p[1], split - 1]) cylinder(d = 1.7, h = Hz - 1.2 - split + 1);
}
module cap() in() translate([btn[0], btn[1], 0]) difference() {
  union() { translate([0, 0, zl - 3.4]) cylinder(d = cap_d, h = 6.4); translate([0, 0, zl - 3.4]) cylinder(d = cap_d + 2, h = 1.3); }
  translate([0, 0, Hz + 0.8 + 40 - 0.9]) sphere(r = 40, $fn = 160);
  translate([0, 0, 0]) cylinder(d = 18, h = zpt + sw_h - 1);
  translate([0, 0, 0]) cylinder(d = 7.6, h = zpt + sw_h + 0.1);
}
// --- bought parts ---
module p_board() in() { translate([0.4, (Wi - dev[1]) / 2, zb]) cube(dev); translate([0.4, Wi / 2 - 9, zbt]) cube([25.5, 18, 3.3]);
  for (y = [6.5, 21.9]) translate([dev[0] - 7, y - 4.5, zbt]) cube([7.6, 9, 3.2]); for (y = [1.6, Wi - 4.1]) translate([5, y, zb - pins]) cube([56, 2.5, pins]); }
module p_cell() in() translate([1.5, (Wi - cell[1]) / 2, flr + 0.5]) cube(cell);
module p_tp() in() translate([tpx, tpy, tpz]) { cube(tp); translate([tp[0] - 6, tp[1] / 2 - 4.5, tp[2]]) cube([7.6, 9, 3.2]); translate([3, 3, tp[2]]) cube([17, 11.4, 1.5]); }
module p_mic() in() translate([micc[0] - mic[0] / 2, micc[1] - mic[1] / 2, zl - 1.7]) { cube(mic); translate([4, 6, -1.1]) cube([4, 4, 1.1]); }
module p_button() in() translate([btn[0], btn[1], 0]) { translate([-perf[0] / 2, -perf[1] / 2, zpf]) cube(perf); translate([-6, -6, zpt + 0.01]) cube([12, 12, 3.6]); translate([0, 0, zpt]) cylinder(d = 7, h = sw_h); translate([-6, -6, zpf - 1.2]) cube([12, 12, 1.2]); }
module p_slide() in() translate([sx - slide[0] / 2, Wi - slide[1] - 0.05, sz - slide[2] / 2]) { cube(slide); translate([slide[0] / 2 - 1.8, slide[1], 1.1]) cube([1.6, 4, 1.5]); translate([1, -3, 1.6]) cube([6.7, 3, 0.5]); }

// flat plate with the outlines of the parts: 20 minutes of printing before the real thing
module test() difference() {
  cube([104, 63, 3]);
  translate([2, 2, 1]) cube([dev[0] + 0.6, Wi, 9]);
  translate([2, 33.4, 1]) cube([41, 27.2, 9]);
  translate([46, 34, 1]) cube([tp[0] + 0.2, tp[1] + 0.3, 9]); translate([74, 38.2, 1]) cube([99, 9.4, 9]);
  translate([70, 2, 1]) cube([mic[1] + 0.4, mic[0] + 0.4, 9]);
  translate([70, 18, -1]) cube([9, 3.9, 9]);
  translate([92, 26, -1]) cylinder(d = cap_d - 2, h = 9);
  translate([47, 55.5, 1]) cube([24, 5, 9]);
}
if (part == "assembly") { color("#222") tub(); color("#666") deck(); color("green") p_board(); color("gold") p_cell(); color("blue") p_tp(); color("#2a5a9a") p_mic(); p_button(); p_slide(); color("#e60") cap(); %lid(); }
else if (part == "tub") tub(); else if (part == "deck") deck(); else if (part == "lid") lid(); else if (part == "cap") cap(); else if (part == "test") test();
else if (part == "p_board") p_board(); else if (part == "p_cell") p_cell(); else if (part == "p_tp") p_tp(); else if (part == "p_mic") p_mic(); else if (part == "p_button") p_button(); else if (part == "p_slide") p_slide();
echo(size = [L, Wd, Hz]);
