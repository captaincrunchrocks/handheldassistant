// Desk assistant v0.7 - DISPLAY case: EE04 board + Waveshare 5.83" panel with its extension
// ribbon + 854985 cell (4000 mAh). Plastic electronics case, FDM print in black PLA. Units mm.
// Sizes: [K] Seeed's KiCad file, [D] datasheet, [P] measured from photos on a 10 mm grid,
// [E] estimate, no photo shows it: check before printing.
//
// The modules below are drawn with X right and Y up in FRONT view and Z into the case (0 = front
// face). That is a left-handed system, so everything is mirrored once on output (see the end):
// the real board has USB and buttons on its LEFT edge seen from its component side, USB at the top.
// Inside corner is at (wl, wb).
// Order from the front: shell, panel, 0.5 foam, tray (carries cell and board), back cover.
// part = "assembly" | "shell" | "tray" | "back" | "key" | "stand" | "test" | "fit" | "p_panel" | "p_board" | "p_cell" | "p_ribbon" | "p_heads"
part = "assembly";
$fn = 48;

pw = 125.4; ph = 99.5; pt = 1.18;      // panel [D]
aw = 119.232; ah = 88.32;              // active area [D]
a_bot = 8.18;                          // border on the ribbon edge [D], 8.0 [P]
tail_x = 61.2;                         // middle of the panel's ribbon, from its left edge [P]
win = 0;                               // set to 1 to fit a 1 mm clear polycarbonate window
cell = [50.6, 85.6, 8.5];              // with tape and protection board [P]; thickness from its code [E]
bw = 41.23; bh = 80.0; pcb = 1.6;      // EE04 [K]
holes = [[2.474, 2.544], [38.679, 2.544], [2.474, 77.447], [38.679, 77.447]];   // from control edge, from top [K]
usb_y = 14.38; key_y = [31.59, 40.93, 50.26]; rst_y = 59.59; pwr_y = 69.66;     // from top [K]
act = 1.45;                            // how far the buttons stick out [K]
h_usb = 2.7; h_key = 2.0; h_pwr = 1.75; h_parts = 6.2;                          // above the board [E]

gap = 2.3;                             // free space round the panel, each side (v0.6 had 0.3: too tight for bare glass)
ledge = 1.0;                           // step the tray sits on, so that it never loads the glass
wm = 0.7;                              // window is this much bigger than the active area, each side
wl = 2.6; wb = 2.6; c = gap + ledge;   // walls beside the tray; beside the panel they are 1 mm thicker
face = 2.0; back_t = 3.0; foam = 0.5; tray_t = 2.0; cav = 11.4;
Li = pw + 2 * c; Hi = ph + 2 * c;
W = Li + 2 * wl; H = Hi + wb + wl;
zp = face + win; zt = zp + 1.3 + foam; zc = zt + tray_t;      // panel, tray, tray top
D = zc + cav + back_t;
stand_h = 3.2;                         // board posts: height gives the M2 x 6 screws 4.4 mm of thread
scr = 6;                               // board screw length. LONGER ONES REACH THE GLASS
assert(scr - pcb + 0.3 <= stand_h + tray_t - 0.5, "board screws too long");
bx = Li - act - 0.2 - 0.8 - 0.05;      // board's control edge (inside x): button tip, gap, key flange
by = Hi - 8;                           // board's top edge (inside y)
zb = zc + stand_h + pcb;               // board's component side
cx = 2.2; cy = 8.0; bay_w = 51.2;      // cell bay
rib_h = 3.5;                           // stiffening ribs under the cover
cols = [[bx - 6, 12.6], [bx - 36, 12.6], [bx - 10, Hi - 4.9], [bx - 36, Hi - 4.9]];   // the cover holds the tray down here

module in() translate([wl, wb, 0]) children();
module rb(w, h, d, r) hull() for (x = [r, w - r], y = [r, h - r]) translate([x, y, 0]) cylinder(r = r, h = d);
module sl(len, wid, dep) rotate([0, 90, 0]) hull() for (s = [-1, 1]) translate([0, s * (len - wid) / 2, 0]) cylinder(d = wid, h = dep);  // long in Y, through X
bs = [[4.6, 0], [Li - 4.6, 0], [4.6, Hi], [Li - 4.6, Hi], [70, Hi], [88, 0]];

sd = D - back_t - 3.6;                 // screw height
// The screws go in through the top and bottom edges, into lugs on the back cover. Nothing may stick
// out inside the shell: the panel is as big as the opening and has to pass on its way in.
module lug(p) translate([p[0] - 2.6, p[1] < 9 ? 0.25 : Hi - 5.65, D - back_t - 6.8]) cube([5.2, 5.4, 6.9]);
module edge(p) translate([p[0], p[1] < 9 ? -wb : Hi + wl, sd]) rotate([p[1] < 9 ? -90 : 90, 0, 0]) children();   // from outside, inwards
module shell() difference() {
  union() {
    difference() {
      rb(W, H, D - back_t, 5.5);
      in() translate([ledge, ledge, zp]) cube([Li - 2 * ledge, Hi - 2 * ledge, D]);             // panel, with room all round
      in() translate([0, 0, zt]) rb(Li, Hi, D, 1.5);                                            // tray and electronics
      if (win > 0) in() translate([ledge, ledge, face]) cube([Li - 2 * ledge, Hi - 2 * ledge, 2]);
      in() translate([c + (pw - aw) / 2 - wm, c + a_bot - wm, -1]) rb(aw + 2 * wm, ah + 2 * wm, 9, 1);
      in() translate([c + (pw - aw) / 2 - wm, c + a_bot - wm, 0]) hull() { translate([0, 0, 1.2]) rb(aw + 2 * wm, ah + 2 * wm, 0.1, 1); translate([-1.2, -1.2, -0.01]) rb(aw + 2 * wm + 2.4, ah + 2 * wm + 2.4, 0.01, 2.2); }
      in() translate([c + tail_x - 11, 0, zp]) cube([22, 3, D]);                                // no ledge where the ribbon folds
    }
  }
  in() for (p = bs) edge(p) { translate([0, 0, -1]) cylinder(d = 2.3, h = 6); translate([0, 0, -0.01]) cylinder(d1 = 4.6, d2 = 2.3, h = 1.3); }
  in() translate([Li - 1, 0, 0]) {
    translate([0, by - usb_y, zb + h_usb]) sl(13, 7.2, 9);                              // the plug's body fits through
    for (k = key_y) translate([0, by - k, zb + h_key]) rotate([0, 90, 0]) cylinder(d = 4.5, h = 9);
    translate([0, by - rst_y, zb + h_key]) rotate([0, 90, 0]) cylinder(d = 2.2, h = 9);
    translate([0, by - pwr_y, zb + h_pwr]) sl(9.5, 4, 9);
    translate([wl, by - pwr_y, zb + h_pwr]) hull() { sl(9.5, 4, 0.1); translate([1.1, 0, 0]) sl(13, 7, 0.1); }
  }
}
module tray() difference() {
  union() {
    in() translate([0.3, 0.3, zt]) rb(Li - 0.6, Hi - 0.6, tray_t, 1.3);
    in() translate([0, 0, zc - 0.01]) {
      translate([cx + bay_w, 8, 0]) cube([1.6, Hi - 16, cav - 0.15]);                          // wall between cell and ribbon
      for (x = [12, 34]) { translate([x, cy - 1.2, 0]) cube([10, 1.2, 8]); translate([x, cy + 87, 0]) cube([10, 1.6, 8]); }
      for (h = holes) translate([bx - h[0], by - h[1], 0]) { cylinder(d1 = 8, d2 = 6, h = 1.2); cylinder(d = 6, h = stand_h); }   // screw posts
      for (y = [30, 62]) translate([bx - 25, by - y, 0]) cylinder(d = 5, h = 0.6);
      for (p = cols) translate(p) cylinder(d = 5, h = cav - 0.15);
    }
  }
  in() translate([c + tail_x - 10, -1, 0]) cube([20, 6, D]);
  in() for (h = holes) translate([bx - h[0], by - h[1], zt + 0.5]) { cylinder(d = 1.7, h = D); translate([0, 0, tray_t + stand_h - 1]) cylinder(d1 = 1.7, d2 = 2.3, h = 0.51); }
  in() for (x = [61, 80], y = [40, 74]) translate([x, y, 0]) rb(2.4, 8, D, 1);                // tape or ties for the ribbon
}
module back() difference() {
  union() {
    translate([0, 0, D - back_t]) rb(W, H, back_t, 5.5);
    in() for (p = bs) lug(p);
    in() translate([0, 0, D - back_t - rib_h]) {
      for (r = [[8.5, 0.3, 74, 1.6], [92, 0.3, Li - 101, 1.6], [8.5, Hi - 1.9, 57, 1.6], [74.5, Hi - 1.9, Li - 83.5, 1.6], [0.3, 8, 1.4, Hi - 16]]) translate([r[0], r[1], 0]) cube([r[2], r[3], rib_h + 0.1]);   // locating lip
      for (x = [57, 71, 85.5]) translate([x, 7, 0]) cube([1.6, Hi - 14, rib_h + 0.1]);                  // ribs over the ribbon strip
      translate([57, 7, 0]) cube([Li - 58, 1.6, rib_h + 0.1]);
    }
  }
  in() for (p = bs) edge(p) cylinder(d = 1.7, h = 8);
  in() for (j = [0:5]) translate([bx - 34 + j * 5, by - 62, 0]) rb(1.6, 26, D + 1, 0.79);
  for (i = [0:4]) translate([14, H - 24 - i * 3.2, D - 0.5]) cube([52 - i * 9, 1.2, 1]);
}
module key() { cylinder(d = 6.6, h = 0.8); cylinder(d = 4.0, h = 0.8 + wl + 0.8); }
module keys() in() for (k = key_y) translate([Li - 0.8, by - k, zb + h_key]) rotate([0, 90, 0]) key();
module stand() {
  sw = 104; sd = 62; sh = 25; t = 18;
  difference() {
    hull() { rb(sw, sd, 4, 9); translate([0, 6, 0]) rb(sw, sd - 18, sh, 8); }
    translate([-1, 18, 9]) rotate([-t, 0, 0]) cube([sw + 2, D + 0.7, 60]);
    intersection() { translate([-1, -1, 14]) cube([sw + 2, sd + 2, 40]); translate([-1, 18, 9]) rotate([-t, 0, 0]) translate([0, -80, -20]) cube([sw + 2, 80.01, 100]); }
    for (x = [12, sw - 12], y = [10, sd - 10]) translate([x, y, -0.01]) cylinder(d = 8.6, h = 1);
  }
}
module p_panel() in() translate([c, c, zp]) cube([pw, ph, pt]);
module p_cell() in() translate([cx + 0.2, cy + 0.7, zc + 0.5]) cube(cell);
module p_board() in() difference() {
  union() {
    translate([bx - bw, by - bh, zc + stand_h]) cube([bw, bh, pcb]);
    translate([bx - 21, by - usb_y - 8.9, zb]) cube([21, 17.8, 4.4]); translate([bx - 6, by - usb_y - 4.5, zb + 1.1]) cube([7.5, 9, 3.2]);
    for (k = concat(key_y, [rst_y])) { translate([bx - 4.5, by - k - 2.25, zb]) cube([4.5, 4.5, 4]); translate([bx - 1, by - k, zb + h_key]) rotate([0, 90, 0]) cylinder(d = 1.8, h = 1 + act); }
    translate([bx - 4, by - pwr_y - 4.5, zb]) cube([4, 9, 3.5]); translate([bx - 1, by - pwr_y - 3, zb + 1]) cube([3.1, 1.5, 1.5]);
    translate([bx - 33, by - 9, zb]) cube([9, 8.5, h_parts]);                              // battery socket
    translate([bx - 38.7, by - 37.8, zb]) cube([5, 15.5, 2]); translate([bx - 38, by - 69.3, zb]) cube([5, 28.6, 2]);
  }
  for (h = holes) translate([bx - h[0], by - h[1], 0]) cylinder(d = 2.5, h = D);
}
module p_ribbon() in() {               // panel tail folded round the tray's edge, and the joiner board
  translate([c + tail_x - 7, 1.4, zp + 0.4]) cube([14, 1.2, zc - zp + 0.4]); translate([c + tail_x - 7, 1.4, zc + 0.1]) cube([14, 13, 0.3]);
  translate([c + tail_x - 8.7, 14, zc + 0.1]) cube([17.4, 9, 3.4]);
}
module p_heads() in() for (h = holes) translate([bx - h[0], by - h[1], zb + 0.01]) cylinder(d = 4, h = 1.7);   // board screw heads
translate([W, 0, 0]) mirror([1, 0, 0]) {
if (part == "assembly") { color("#222") { shell(); keys(); } color("#555") tray(); color("#333") %back(); p_panel(); color("green") p_board(); color("gold") p_cell(); p_ribbon(); }
else if (part == "shell") shell(); else if (part == "tray") tray(); else if (part == "back") back();
else if (part == "key") key(); else if (part == "keys") keys(); else if (part == "stand") stand();
else if (part == "test") intersection() { shell(); translate([W - 11, 0, 0]) cube([20, H, D]); }      // the wall with all the holes
else if (part == "fit") intersection() { shell(); cube([W, H, zt + 1.6]); }      // just the front frame: try the glass in it
else if (part == "p_heads") p_heads(); else if (part == "p_panel") p_panel(); else if (part == "p_board") p_board(); else if (part == "p_cell") p_cell(); else if (part == "p_ribbon") p_ribbon();
}
echo(size = [W, H, D]);
