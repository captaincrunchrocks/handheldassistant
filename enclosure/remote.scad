// Handheld Assistant v0.4.1 - REMOTE (push-to-talk mic), draft
// ESP32-S3-1N16R8 dev board (DevKitC-1 clone) + SPH0645 mic + 12 mm push button +
// TP4056 USB-C charger + one 18650 in a holder. Print in black PLA. Units mm.
// Values marked [MEASURE] are estimates: measure your parts before printing.
//
// Axes: X = length (+X end has both USB-C ports), Y = width, Z = up (z = 0 is the bottom).
// The 18650 holder lies along the -Y side, the dev board along the +Y side on standoffs
// (its header pins point down), the TP4056 rides on top of the battery holder.
// The big talk button is on top, the mic hole at the -X (front) end of the top.
//
// part = "assembly" | "exploded" | "tub" | "lid" | "cap" |
//        "proxy_board" | "proxy_holder" | "proxy_tp4056" | "proxy_mic" | "proxy_switch"
part = "assembly";
$fn = 64;

// ---------- parts [MEASURE] ----------
dev   = [69.0, 26.0, 1.6];    // dev board outline (clones vary: 63-70 x 25.5-28.5)
dev_h = 9.5;                  // standoff height: clears header pins (~8.5 mm below the PCB)
dev_top = 3.4;                // tallest part on top (module shield)
usb_dz = 1.7;                 // USB-C centre above the PCB top
usb_dy = [6.5, 19.5];         // the two USB-C ports, from the board's -Y edge [MEASURE]
hold  = [77.0, 21.0, 18.5];   // 18650 single holder, outer
tp    = [26.0, 17.0, 4.5];    // TP4056 module with USB-C, incl. connector height
mic   = [16.5, 12.7, 1.6];    // SPH0645 breakout (Adafruit-style), header pins not fitted
sw    = [12.0, 12.0, 7.3];    // 12 x 12 tactile switch incl. stem (without its round cap)
perf  = [48, 20, 1.6];        // strip of perfboard the switch is soldered to

// ---------- case ----------
wall = 2.4; floor_t = 2.0; lid_t = 2.2; clr = 0.4; r_out = 6;   // keep small: a larger radius leaves no wall outside the square inside corners
cav_r = 1;            // inside corner radius: square board and holder corners must clear it
L  = hold[0] + 2 * clr + 2 * wall + 10;       // ~92.6: 7 mm at the front end for the screw posts
Wd = hold[1] + 2.5 + dev[1] + 2 * clr + 2 * wall;   // ~55.1
Hz = 30.0;                                    // total height
split = Hz - lid_t - 4;                       // tub/lid parting line (lid has a 4 mm skirt)
// placements (interior origin = inside corner at floor level)
ix = wall; iy = wall; iz = floor_t;
hold_pos = [ix + clr + 10, iy + clr, iz];
dev_pos  = [L - wall - clr - dev[0], iy + clr + hold[1] + 2.5, iz + dev_h];
tp_pos   = [L - wall - clr - tp[0], iy + clr + 2, iz + hold[2] + 0.3];
btn_c    = [L * 0.44, Wd - wall - clr - 1.4 - (30 + 2.4) / 2 - 0.6];   // talk button centre (x, y): flange clears the lid lip
mic_c    = [wall + 12.5, Wd / 2 - 6];                      // mic sound hole (x, y)
led_c    = [dev_pos[0] + 8, dev_pos[1] + 5];         // RGB LED light hole [MEASURE]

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

// --- bottom tub ---
module tub() {
  difference() {
    union() {
      difference() {
        intersection() { body_solid(); translate([-1, -1, -1]) cube([L + 2, Wd + 2, split + 1]); }
        cavity();
      }
      // dev board rests on two end ribs between its header-pin rows (DevKitC boards have
      // no mounting holes); a strip of foam tape on the lid side keeps it down
      for (x = [0.5, dev[0] - 3.5]) translate([dev_pos[0] + x, dev_pos[1] + 5, floor_t]) cube([3, dev[1] - 10, dev_h]);
      // holder rails, front screw posts
      for (y = [hold_pos[1] - 1.6, hold_pos[1] + hold[1]]) translate([hold_pos[0] + 10, y, floor_t]) cube([hold[0] - 20, 1.6, 5]);
      for (p = posts()) translate([p[0], p[1], floor_t]) cylinder(d = 6.5, h = split - floor_t);
      // ledge at the +X end: the lid's tongue hooks under it
      translate([L - wall - 1.6, tg_y - 1, split - 4.5]) cube([1.6, 16, 2.0]);
    }
    for (p = posts()) translate([p[0], p[1], -1]) { cylinder(d = 2.3, h = split + 2); cylinder(d = 4.4, h = 13); }   // M2 x 16 from below (deep counterbore)
    // +X end: dev board USB-C (native + UART) and TP4056 USB-C
    for (dy = usb_dy) translate([L - wall - 1, dev_pos[1] + dy, dev_pos[2] + dev[2] + usb_dz]) rotate([0, 90, 0]) port(9.6, 3.8);
    // TP4056 USB-C: the slot straddles the parting line, so cut it in the tub too
    translate([L - wall - 1, tp_pos[1] + tp[1] / 2, tp_pos[2] + 1.6 + 1.6]) rotate([0, 90, 0]) port(9.6, 3.8);
    // lanyard slot through the -X/-Y corner
    translate([5, -1, 6]) cube([3.2, 10, 3.2]);
    translate([-1, 5, 6]) cube([10, 3.2, 3.2]);
    // grip dimples on the sides
    for (s = [0, 1]) translate([L * 0.42, s ? Wd + 2.6 : -2.6, split * 0.55]) scale([2.6, 1, 1]) sphere(d = 7, $fn = 32);   // 0.9 mm deep
    // feet pockets
    for (x = [14, L - 14], y = [12, Wd - 12]) translate([x, y, -0.01]) cylinder(d = 8.4, h = 0.8);
  }
}
// two screws at the front (-X) end; the +X end is held by a tongue on the lid under a tub ledge
function posts() = [[wall + 4.5, wall + 6], [wall + 4.5, Wd - wall - 6]];
module port(len, wid) { hull() for (s = [-1, 1]) translate([0, s * (len - wid) / 2, 0]) cylinder(d = wid, h = wall + 2); }

// --- lid with button well, mic grille, LED window ---
btn_d = 30;           // talk button cap diameter
post_dx = 20.5;       // switch-pod screw posts, either side of the button
tg_y = Wd * 0.62;     // tongue / ledge position along the +X end (board side, above the board)
module lid() {
  difference() {
    union() {
      difference() {
        intersection() { body_solid(); translate([-1, -1, split]) cube([L + 2, Wd + 2, Hz]); }
        translate([wall, wall, split - 1]) rrect(L - 2 * wall, Wd - 2 * wall, Hz - lid_t - split + 1, cav_r);
      }
      // button guide tube
      translate([btn_c[0], btn_c[1], Hz - lid_t - 5]) cylinder(d = btn_d + 4.4, h = 5);
      // switch pod posts (perfboard screws on with 2 x M2)
      for (s = [-1, 1]) translate([btn_c[0] + s * post_dx, btn_c[1], Hz - lid_t - 9.2]) cylinder(d = 5, h = 9.2);
      // mic cradle: holds the breakout with its sound hole under the grille
      translate([mic_c[0] - mic[0] / 2 - 1.8, mic_c[1] - mic[1] / 2 - 1.8, Hz - lid_t - 3]) difference() {
        cube([mic[0] + 3.6, mic[1] + 3.6, 3]);
        translate([1.6, 1.6, -1]) cube([mic[0] + 0.4, mic[1] + 0.4, 5]);
      }
      // lip that locates in the tub
      translate([wall + clr, wall + clr, split - 2]) difference() {
        rrect(L - 2 * wall - 2 * clr, Wd - 2 * wall - 2 * clr, 2.01, cav_r - clr);
        translate([1.4, 1.4, -1]) rrect(L - 2 * wall - 2 * clr - 2.8, Wd - 2 * wall - 2 * clr - 2.8, 5, 0.8);
        // clear the tub's front screw posts
        for (p = posts()) translate([p[0] - wall - clr, p[1] - wall - clr, -1]) cylinder(d = 7.1, h = 2.99);
      }
    }
    // button well: a shallow dish so the thumb finds it without looking
    translate([btn_c[0], btn_c[1], Hz - 1.2]) cylinder(d1 = btn_d + 1, d2 = btn_d + 8, h = 1.3);
    translate([btn_c[0], btn_c[1], Hz - lid_t - 6]) cylinder(d = btn_d + 0.6, h = 10);
    for (s = [-1, 1]) translate([btn_c[0] + s * post_dx, btn_c[1], Hz - lid_t - 10]) cylinder(d = 1.7, h = 8);
    // mic grille: 7 holes over the sound port
    for (a = [0:60:300]) translate([mic_c[0] + 2.6 * cos(a), mic_c[1] + 2.6 * sin(a), Hz - lid_t - 1]) cylinder(d = 1.2, h = 5);
    translate([mic_c[0], mic_c[1], Hz - lid_t - 1]) cylinder(d = 1.2, h = 5);
    // LED window (fill with a drop of clear glue or leave open)
    translate([led_c[0], led_c[1], Hz - lid_t - 1]) cylinder(d = 2.4, h = 5);
    // clearance around the TP4056 (the lid lip would sit on it)
    translate([tp_pos[0] - 0.4, tp_pos[1] - 0.4, tp_pos[2] - 0.4]) cube([tp[0] + 2, tp[1] + 0.8, tp[2] + 0.8]);
    // +X end: TP4056 USB-C (charging)
    translate([L - wall - 1, tp_pos[1] + tp[1] / 2, tp_pos[2] + 1.6 + 1.6]) rotate([0, 90, 0]) port(9.6, 3.8);
    // posts' threads
    for (p = posts()) translate([p[0], p[1], split - 3]) cylinder(d = 1.7, h = 8);
  }
  // tongue at the +X end: slide this end in first, then fit the two screws at the front
  translate([L - wall - 3.4, tg_y, split - 2.4]) cube([1.6, 14, 2.41]);
  translate([L - wall - 3.4, tg_y, split - 2.4]) cube([3.4 - 1.7, 14, 0.8]);
  // post sockets that meet the tub posts
  for (p = posts()) translate([p[0], p[1], split]) difference() { cylinder(d = 6.5, h = Hz - lid_t - split); cylinder(d = 1.7, h = 20); }
}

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
    for (dy = usb_dy) translate([dev[0] - 7.3, dy - 4.5, dev[2]]) cube([7.5, 9, 3.2]); }
}
module proxy_holder() {
  translate(hold_pos) difference() { cube(hold); translate([2, 1.2, 1.2]) cube([hold[0] - 4, hold[1] - 2.4, hold[2]]); }
  translate([hold_pos[0] + 6, hold_pos[1] + hold[1] / 2, hold_pos[2] + 9.6]) rotate([0, 90, 0]) cylinder(d = 18.4, h = 65);
}
module proxy_tp4056() { translate(tp_pos) { cube([tp[0], tp[1], 1.6]); translate([tp[0] - 7.5, tp[1] / 2 - 4.5, 1.6]) cube([7.6, 9, 3.2]); } }
module proxy_mic() { translate([mic_c[0] - mic[0] / 2, mic_c[1] - mic[1] / 2, Hz - lid_t - 1.6]) cube(mic); }
module proxy_switch() {
  translate([btn_c[0], btn_c[1], Hz - lid_t - 9.2 - perf[2]]) {
    translate([-perf[0] / 2, -perf[1] / 2, 0]) cube(perf);
    translate([-sw[0] / 2, -sw[1] / 2, perf[2]]) cube([sw[0], sw[1], 3.6]);
    translate([0, 0, perf[2]]) cylinder(d = 6.4, h = sw[2] - 0.1);
  }
}

if (part == "assembly") {
  color("#1b1b1b") { tub(); lid(); cap_in_place(); }
} else if (part == "exploded") {
  color("#1b1b1b") tub();
  color("#2e6b3a") proxy_board(); color("#3a5fa8") proxy_holder(); color("#2a7a46") translate([0, 0, 8]) proxy_tp4056();
  color("#1b1b1b") translate([0, 0, 28]) lid();
  color("#7a2a8a") translate([0, 0, 28]) proxy_mic();
  color("#2e6b3a") translate([0, 0, 22]) proxy_switch();
  color("#1b1b1b") cap_in_place(40);
} else if (part == "tub") tub();
else if (part == "lid") lid();
else if (part == "cap") cap();
else if (part == "proxy_board") proxy_board();
else if (part == "proxy_holder") proxy_holder();
else if (part == "proxy_tp4056") proxy_tp4056();
else if (part == "proxy_mic") proxy_mic();
else if (part == "proxy_switch") proxy_switch();

echo(str("Remote outer size: ", L, " x ", Wd, " x ", Hz, " mm"));
