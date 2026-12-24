// Handheld Assistant v0.4.1 - DISPLAY case (EE04 + Waveshare 5.83" 648x480), draft
// Print in black PLA. Units mm. Values marked [MEASURE] are from datasheets or
// estimates: check them against your parts before printing.
//
// Axes: X = right (front view), Y = up, Z = depth into the case (z = 0 is the front face).
// The EE04 sits behind the panel, flipped (bare side to the panel), with its control edge
// against the RIGHT wall: USB-C, KEY0-2, RST and the power switch are reached from that side.
//
// part = "assembly" | "exploded" | "shell" | "back" | "keys" | "stand" |
//        "proxy_panel" | "proxy_board"   (proxies = non-printed parts, for renders)
part = "assembly";
$fn = 56;

// ---------- panel: Waveshare 5.83" (B/W, 648x480) ----------
pw = 125.40; ph = 99.50; pt = 1.18;          // outline
aw = 119.232; ah = 88.32;                     // active area
a_left = (pw - aw) / 2;                       // 3.08
a_bot  = 8.18;                                // [MEASURE] border on the FPC (bottom) edge
// ---------- EE04 board (from Seeed's KiCad file, see archive_v0.2) ----------
bw = 41.23; bh = 80.00; pcb_t = 1.6;
usb_py = 14.38; key_py = [31.59, 40.93, 50.26]; rst_py = 59.59; pwr_py = 69.66;
ctrl_protrude = 1.45;
h_xiao = 4.0;      // [MEASURE]
h_usb  = 2.6;      // [MEASURE] USB-C centre above the carrier PCB
h_sw   = 1.75;     // [MEASURE] side-switch actuator centre above the PCB

// ---------- case ----------
wall = 3.5; clr = 0.3; r_out = 7;
face = 1.6;        // front skin (bezel)
win  = 1.0;        // optional clear polycarbonate sheet, 1 mm
foam = 0.5;
back_t = 2.0;
W = pw + 2 * clr + 2 * wall;                  // 133.0
H = ph + 2 * clr + 2 * wall;                  // 107.1
D = 15.0;
z_panel = face + win;                         // panel front face
z_board = z_panel + pt + foam;                // board (bare side) face
z_comp  = z_board + pcb_t;                    // component side
// board position: control edge against the right wall
bx1 = W - wall - clr - ctrl_protrude;         // board right edge (x)
bx0 = bx1 - bw;
by1 = H - wall - 8;                           // board top edge (y)
function cy(py) = by1 - py;                   // y of a feature measured from the board top

module rbox(w, h, d, r) {                     // rounded box, front face at z = 0
  hull() for (x = [r, w - r], y = [r, h - r]) translate([x, y, 0]) cylinder(r = r, h = d);
}

// --- front shell ---
bezel = 2.0;                                  // black margin around the active area
module shell() {
  difference() {
    union() {
      difference() {
        rbox(W, H, D - back_t, r_out);
        // interior behind the skin (rounded) and a square pocket for window sheet + panel
        translate([wall, wall, face]) rbox(W - 2 * wall, H - 2 * wall, D, r_out - wall);
        translate([wall, wall, face]) cube([W - 2 * wall, H - 2 * wall, z_board - face + 0.01]);
        // display window: active area + bezel, with a chamfered edge
        translate([wall + clr + a_left - bezel, wall + clr + a_bot - bezel, -1])
          rbox(aw + 2 * bezel, ah + 2 * bezel, face + 2, 1.5);
        translate([wall + clr + a_left - bezel - 0.8, wall + clr + a_bot - bezel - 0.8, -0.01])
          hull() {
            rbox(aw + 2 * bezel + 1.6, ah + 2 * bezel + 1.6, 0.01, 2.3);
            translate([0.8, 0.8, 0.8]) rbox(aw + 2 * bezel, ah + 2 * bezel, 0.01, 1.5);
          }
      }
      // corner screw bosses (behind the panel; they also hold it)
      for (p = boss_xy()) translate([p[0], p[1], z_board]) cylinder(d = 7, h = D - back_t - z_board);
    }
    // screw holes M2 x 6 (self-tapping into PLA)
    for (p = boss_xy()) translate([p[0], p[1], z_board + 1]) cylinder(d = 1.7, h = D);
    // right wall: USB-C, keys, RST, power switch
    translate([W - wall - 1, cy(usb_py), z_comp + h_usb]) rotate([0, 90, 0]) slot(9.4, 3.6, wall + 2);
    for (k = key_py) translate([W - wall - 1, cy(k), z_comp + h_sw]) rotate([0, 90, 0]) cylinder(d = 4.4, h = wall + 2);
    translate([W - wall - 1, cy(rst_py), z_comp + h_sw]) rotate([0, 90, 0]) cylinder(d = 1.8, h = wall + 2);
    translate([W - wall - 1, cy(pwr_py), z_comp + h_sw]) rotate([0, 90, 0]) slot(8.0, 3.0, wall + 2);
    // shallow grip groove over the keys, so they are easy to find without looking
    translate([W + 0.2, cy(key_py[1]), z_comp + h_sw]) rotate([0, 90, 0]) slot(30, 7, 1.2, true);
  }
}
module slot(len, wid, depth, centered = false) {           // rounded slot along local Y... in Z after rotate
  translate([0, 0, centered ? -depth : 0])
    hull() for (s = [-1, 1]) translate([0, s * (len - wid) / 2, 0]) cylinder(d = wid, h = depth);
}
function boss_xy() = [[wall + 7, wall + 7], [W - wall - 7 - bw - 3, wall + 7],
                      [wall + 7, H - wall - 7], [W - wall - 7 - bw - 3, H - wall - 7]];

// --- key buttons: three printed plungers with an inner flange ---
module key() {
  cylinder(d = 4.0, h = wall + 0.8);           // shaft, 0.8 mm proud of the wall
  cylinder(d = 6.5, h = 0.8);                  // flange (inside)
}
module keys_in_place() {
  for (k = key_py) translate([W - wall - 0.8, cy(k), z_comp + h_sw]) rotate([0, 90, 0]) key();
}

// --- back cover with a battery bay and a stand groove key ---
module back() {
  difference() {
    union() {
      translate([0, 0, D - back_t]) rbox(W, H, back_t, r_out);
      // locating lip
      translate([wall + clr, wall + clr, D - back_t - 1.2])
        difference() {
          rbox(W - 2 * wall - 2 * clr, H - 2 * wall - 2 * clr, 1.2, r_out - wall);
          translate([1.4, 1.4, -1]) rbox(W - 2 * wall - 2 * clr - 2.8, H - 2 * wall - 2 * clr - 2.8, 4, r_out - wall - 1);
        }
      // battery retaining ribs (LiPo goes behind the panel, left of the board) [MEASURE] cell
      for (x = [wall + 14, wall + 14 + 54]) translate([x, H / 2 - 22, D - back_t - 3]) cube([1.6, 44, 3]);
    }
    for (p = boss_xy()) translate([p[0], p[1], D - back_t - 1]) {
      cylinder(d = 2.3, h = 10);
      translate([0, 0, back_t + 1 - 1.4]) cylinder(d1 = 2.3, d2 = 4.4, h = 1.41);   // countersink
    }
    // engraved line pattern: a quiet nod to an e-ink refresh, also hides print lines
    for (i = [0:5]) translate([W / 2 - 30, H - wall - 18 - i * 3.2, D - 0.5]) cube([60 - i * 9, 1.2, 1]);
    // vent / speaker-free grille for the board side
    for (j = [0:5]) translate([bx0 + 8 + j * 5, wall + 12, D - back_t - 1]) slot(18, 2, back_t + 2);
  }
}

// --- desk stand: the display drops into a 15 mm groove leaning back 18 degrees ---
module stand() {
  sw = 108; sd = 62; sh = 22; tilt = 18;
  difference() {
    hull() {
      translate([0, 0, 0]) rbox(sw, sd, 4, 10);
      translate([0, 8, 0]) rbox(sw, sd - 22, sh, 8);
    }
    // groove
    translate([-1, 22, 6]) rotate([-tilt, 0, 0]) translate([0, 0, 0]) cube([sw + 2, D + 0.8, 60]);
    // low front lip: hides only the bottom bezel, never the screen
    intersection() {
      translate([-1, -1, 12]) cube([sw + 2, sd + 2, 40]);                                     // above z = 12
      translate([-1, 22, 6]) rotate([-tilt, 0, 0]) translate([0, -80, -20]) cube([sw + 2, 80 + 0.01, 100]);   // in front of the groove (overlaps it, so no skin is left)
    }
    // thumb cut-outs so the display lifts out easily
    for (x = [14, sw - 14]) translate([x, 30, sh + 2]) rotate([90, 0, 0]) cylinder(d = 16, h = 40, center = true);
    // rubber-foot pockets
    for (x = [12, sw - 12], y = [10, sd - 10]) translate([x, y, -0.01]) cylinder(d = 10.4, h = 1.2);
  }
}

// --- non-printed proxies (for renders) ---
module proxy_panel() { translate([wall + clr, wall + clr, z_panel]) cube([pw, ph, pt]); }
module proxy_board() {
  translate([bx0, by1 - bh, z_board]) {
    cube([bw, bh, pcb_t]);
    translate([bw - 21 - 1, bh - usb_py - 9, pcb_t]) cube([21, 17.8, h_xiao]);     // XIAO
    for (k = key_py) translate([bw - 3, bh - k - 1.5, pcb_t]) cube([3 + ctrl_protrude, 3, 2.4]);
  }
}

if (part == "assembly") {
  color("#1b1b1b") shell(); color("#1b1b1b") back(); color("#1b1b1b") keys_in_place();
  color("#d8d4c8") proxy_panel(); color("#1f6f3f") proxy_board();
} else if (part == "exploded") {
  color("#1b1b1b") shell();
  color("#d8d4c8") translate([0, 0, -18]) proxy_panel();
  color("#1f6f3f") translate([0, 0, 12]) proxy_board();
  color("#1b1b1b") translate([0, 0, 30]) back();
  color("#1b1b1b") translate([14, 0, 0]) keys_in_place();
} else if (part == "shell") shell();
else if (part == "back") back();
else if (part == "keys") key();
else if (part == "stand") stand();
else if (part == "proxy_panel") proxy_panel();
else if (part == "proxy_board") proxy_board();
