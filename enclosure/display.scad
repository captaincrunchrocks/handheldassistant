// Desk assistant v0.9.1 - DISPLAY case: EE04 board + Waveshare 5.83" panel with its extension
// ribbon + 854985 cell (4000 mAh). Plastic electronics case, FDM print in black PLA. Units mm.
// Sizes: [K] Seeed's KiCad file, [D] datasheet, [P] measured from photos on a 10 mm grid,
// [E] estimate, no photo shows it: check before printing.
//
// The modules below are drawn with X right and Y up in FRONT view and Z into the case (0 = front
// face). That is a left-handed system, so everything is mirrored once on output (see the end):
// the real board has USB and buttons on its LEFT edge seen from its component side, USB at the top.
// Inside corner is at (wl, wb).
// Order from the front: shell, panel, 0.5 foam, tray (carries cell and board), back cover.
// part = "assembly" | "shell" | "tray" | "back" | "key" | "stand" | "test" | "fit" | "clamp" | "clamps" | "p_panel" | "p_board" | "p_cell" | "p_ribbon" | "p_screws" | "joint" | "slider" (k 3.2) | "slider_s" (k 2.8)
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
seat = 0.4;                            // free space at the foot of the sloped rim: the glass slides down the slope and ends up centred, without glue
ledge = 1.0;                           // step the tray sits on, so that it never loads the glass
wm = 0.7;                              // window is this much bigger than the active area, each side
wl = 2.6; wb = 8.0; c = gap + ledge;   // side walls; top and bottom walls, thick enough to carry the case screws. Walls beside the tray; beside the panel they are 1 mm thicker
face = 2.0; back_t = 3.0; foam = 0.5; tray_t = 2.0; cav = 12.4;
Li = pw + 2 * c; Hi = ph + 2 * c;
W = Li + 2 * wl; H = Hi + 2 * wb;
zp = face + win; zt = zp + 1.3 + foam; zc = zt + tray_t;      // panel, tray, tray top
D = zc + cav + back_t;
stand_h = 3.8;                         // board posts
// Every screw is a #4 x 1/2" flat-head wood screw: 2.84 across, 12.7 long, head up to 5.7.
s_d = 2.84; s_l = 12.7; s_head = 6.0; s_free = 3.2; s_pilot = 2.4;   // 2.2 split the PLA
bx = Li - act - 0.2 - 0.8 - 0.05;      // board's control edge (inside x): button tip, gap, key flange
by = Hi - 10;                          // board's top edge (inside y)
zb = zc + stand_h + pcb;               // board's component side
cx = 2.2; cy = 9.9; bay_w = 51.2;      // cell bay
rib_h = 3.5;                           // stiffening ribs under the cover
// The screws are too thick for the EE04's holes, so pegs in the holes locate it and four clamps beside it hold it down.
s_tip = zt + 1.2;                      // the screw stops here: 1.2 of tray and the foam gap stay between it and the glass
cl_top = s_tip + s_l; cl_out = 3.9;    // clamp top, flush with the head; screw's distance outside the board's edge
cl = [for (h = holes) [bx - h[0], h[1] < 40 ? by + cl_out : by - bh - cl_out, h[1] < 40 ? 1 : -1]];
assert(cl_top < zc + cav - 0.2, "clamps touch the cover");

module in() translate([wl, wb, 0]) children();
module rb(w, h, d, r) hull() for (x = [r, w - r], y = [r, h - r]) translate([x, y, 0]) cylinder(r = r, h = d);
module sl(len, wid, dep) rotate([0, 90, 0]) hull() for (s = [-1, 1]) translate([0, s * (len - wid) / 2, 0]) cylinder(d = wid, h = dep);  // long in Y, through X
// Case screws go through the cover, straight down the layers of the top and bottom walls. In v0.8 they went in
// sideways, into lugs on the cover: they wedged the layers apart and the lugs broke off.
bs = [for (y = [-wb / 2, Hi + wb / 2], x = [5.4, Li / 2, Li - 5.4]) [x, y]];
module case_screw() in() for (p = bs) translate([p[0], p[1], D]) mirror([0, 0, 1]) children();   // from outside, inwards
module csk() { translate([0, 0, -0.01]) cylinder(d = s_head, h = 0.31); translate([0, 0, 0.29]) cylinder(d1 = s_head, d2 = s_free, h = 1.6); }   // flat head, 82 degrees
module shell() difference() {
  union() {
    difference() {
      rb(W, H, D - back_t, 5.5);
      in() hull() {                                                                             // sloped rim: gap wide where the glass goes in, seat wide at the bottom
        translate([c - seat, c - seat, zp]) cube([pw + 2 * seat, ph + 2 * seat, 0.01]);
        translate([ledge, ledge, zt]) cube([Li - 2 * ledge, Hi - 2 * ledge, 0.01]);
      }
      in() for (x = [c, c + pw], y = [c, c + ph]) translate([x, y, zp]) cylinder(d = 4, h = D);   // nothing touches the glass's corners
      in() translate([0, 0, zt]) rb(Li, Hi, D, 1.5);                                            // tray and electronics
      if (win > 0) in() translate([c - seat, c - seat, face]) cube([pw + 2 * seat, ph + 2 * seat, 1.01]);
      in() translate([c + (pw - aw) / 2 - wm, c + a_bot - wm, -1]) rb(aw + 2 * wm, ah + 2 * wm, 9, 1);
      in() translate([c + (pw - aw) / 2 - wm, c + a_bot - wm, 0]) hull() { translate([0, 0, 1.2]) rb(aw + 2 * wm, ah + 2 * wm, 0.1, 1); translate([-1.2, -1.2, -0.01]) rb(aw + 2 * wm + 2.4, ah + 2 * wm + 2.4, 0.01, 2.2); }
      in() translate([c + tail_x - 11, 0, zp]) cube([22, c + 0.2, D]);                                // no ledge where the ribbon folds
    }
  }
  case_screw() { cylinder(d = s_pilot, h = s_l + 1.5); translate([0, 0, back_t]) translate([0, 0, -0.01]) cylinder(d1 = 3.8, d2 = s_pilot, h = 0.7); }   // pilot with a lead-in, so the rim doesn't swell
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
      for (p = [[3, 2.8], [3, Hi - 6.8], [Li - 7, 2.8]]) translate([p[0], p[1], 0]) cube([4, 4, cav - 0.15]);   // the cover holds the tray down on the foam
      for (x = [12, 34]) { translate([x, cy - 1.2, 0]) cube([10, 1.2, 8]); translate([x, cy + 87, 0]) cube([10, 1.6, 8]); }
      for (h = holes) translate([bx - h[0], by - h[1], 0]) { cylinder(d1 = 8, d2 = 6, h = 1.2); cylinder(d = 6, h = stand_h); cylinder(d = 2.2, h = stand_h + 1.4); }   // locating pegs
      for (y = [30, 62]) translate([bx - 25, by - y, 0]) cylinder(d = 5, h = 0.6);
      for (p = cl) translate([p[0], p[1], 0]) { cylinder(d = 7, h = stand_h + pcb - 0.4); cylinder(d1 = 9, d2 = 7, h = 1); }          // the clamps screw into these
    }
  }
  in() translate([c + tail_x - 10, -1, 0]) cube([20, 6, D]);
  in() for (p = cl) translate([p[0], p[1], s_tip - 0.3]) cylinder(d = s_pilot, h = D);
  in() for (x = [61, 80], y = [40, 74]) translate([x, y, 0]) rb(2.4, 8, D, 1);                // tape or ties for the ribbon
}
// Cover, second design (the first one curled up at its corners and stood off the shell). Fits the v0.9.1 shell and tray.
// Printed with its FLAT INSIDE face on the bed: if it curls, the corners now lift away from the shell, so the six screws
// pull it flat and press the middle of the sides onto the shell. The raised field outside stiffens it; the stand needs the lower part thin.
cov_t = 3.2; zi = D - back_t;          // sheet; inside face
pan_seat = 1.6; pan_l = 10.5;          // pan-head screw [P]: head 5.4 x 1.7, thread 2.9, 10.5 under the head; plastic under the head
module pan() { translate([0, 0, -1]) cylinder(d = 3.4, h = 9); translate([0, 0, pan_seat]) cylinder(d = 6.4, h = 9); }
module back() difference() {
  union() {
    translate([0, 0, zi]) rb(W, H, cov_t, 5.5);
    translate([9, 32, zi + cov_t - 0.01]) hull() { rb(W - 18, H - 32 - 11, 0.01, 6); translate([1.6, 1.6, 1.6]) rb(W - 21.2, H - 32 - 14.2, 0.01, 4.4); }
  }
  in() for (p = bs) translate([p[0], p[1], zi]) pan();
  in() translate([0, 0, zi - 1]) {     // pockets in the inside face
    translate([bx - 34.5, by - 10.5, 0]) cube([12, 12, 2.4]);                                   // battery socket: the board sits higher than drawn
    translate([cx + bay_w - 0.8, 6, 0]) cube([3.2, Hi - 12, 1.8]);                              // tray wall
    for (q = [[3, 2.8], [3, Hi - 6.8], [Li - 7, 2.8]]) translate([q[0] - 0.8, q[1] - 0.8, 0]) cube([5.6, 5.6, 1.8]);   // tray posts
  }
  in() for (j = [0:5]) translate([bx - 34 + j * 5, by - 62, 0]) rb(1.6, 26, D + 9, 0.79);
}
// Power slider: goes in from inside before the board. Its fork is open towards the cover, so the lever drops in at any
// height; the knob comes out through the shell's slot. k = knob height across the slot (4.0 drawn).
lift = 0.8;                            // the board really sits this much higher than drawn [P]
trav = 1.15;                           // lever's middle, each side of the switch's middle [P]
module slider(k = 3.2) difference() {
  union() {
    translate([Li - 1.9, -5.5, -1.3]) cube([1.6, 11, 7.1]);
    translate([Li - 1, 0, h_pwr]) sl(4.6, k, 1 + wl + 1);
  }
  translate([Li - 3, -0.95, 0.7]) cube([3.6, 1.9, 9]);
  translate([Li - 3, -1.5, 4.6]) hull() { translate([0, 0.55, 0]) cube([3.6, 1.9, 0.1]); translate([0, 0, 1.3]) cube([3.6, 3, 0.1]); }   // lead-in for the lever
  for (y = [-1.2, 0, 1.2]) translate([Li + wl + 0.6, y - 0.25, -3]) cube([2, 0.5, 9]);          // grip
}
module slider_at(s = 0) in() translate([0, by - pwr_y + s * trav, zb]) slider();
// Ten-minute test of the screw joint: a piece of wall with three pilot holes (2.2, 2.4, 2.6; one, two, three notches) and a piece of cover.
module joint() {
  difference() { cube([36, wb, D - back_t - 4]); for (i = [0:2]) translate([6 + 12 * i, wb / 2, 0]) { translate([0, 0, 2.5]) cylinder(d = 2.2 + 0.2 * i, h = 30); translate([0, 0, D - back_t - 4 - 0.6]) cylinder(d1 = 2.4, d2 = 3.8, h = 0.61);
    for (k = [0:i]) translate([(k - i / 2) * 2 - 0.5, -wb / 2 - 0.01, 3]) cube([1, 0.6, 9]); } }
  translate([0, wb + 5, 0]) difference() { union() { cube([36, 14, back_t]); translate([2, 10, 0]) cube([32, 2.2, back_t + rib_h]); }
    for (i = [0:2]) translate([6 + 12 * i, 5, 0]) pan(); }
}
module key() { cylinder(d = 6.6, h = 0.8); cylinder(d = 4.0, h = 0.8 + wl + 0.8); }
module keys() in() for (k = key_y) translate([Li - 0.8, by - k, zb + h_key]) rotate([0, 90, 0]) key();
// One clamp: block outside the board, foot on the bare corner round the board's hole. Printed flat, countersink up.
module clamp() difference() {
  union() { translate([-3.7, -3.6, 0]) cube([7.4, 7.1, cl_top - zb]); translate([-2.2, -8.45, 0]) cube([4.4, 6, cl_top - zb]); }
  translate([0, 0, -1]) cylinder(d = s_free, h = 20);
  translate([0, 0, cl_top - zb]) mirror([0, 0, 1]) csk();
}
module clamps() in() for (p = cl) translate([p[0], p[1], zb + 0.01]) mirror([0, p[2] > 0 ? 0 : 1, 0]) clamp();
module scr() { cylinder(d = s_d, h = s_l); cylinder(d1 = 5.7, d2 = s_d, h = 1.65); }
module p_screws() in() { for (p = cl) translate([p[0], p[1], cl_top]) mirror([0, 0, 1]) scr(); } 
module p_case() in() for (p = bs) translate([p[0], p[1], zi + pan_seat]) { cylinder(d = 5.4, h = 1.7); translate([0, 0, 1.5 - pan_l]) cylinder(d = 2.9, h = pan_l - 1.5); translate([0, 0, -pan_l]) cylinder(d1 = 0.5, d2 = 2.9, h = 1.51); }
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
    translate([bx - 4, by - pwr_y - 4.5, zb]) cube([4, 9, 3.5]); translate([bx - 1, by - pwr_y + trav - 0.75, zb + 1.2]) cube([3.1, 1.5, 1.5]);
    translate([bx - 33, by - 9, zb]) cube([9, 8.5, h_parts]);                              // battery socket
    translate([bx - 38.7, by - 37.8, zb]) cube([5, 15.5, 2]); translate([bx - 38, by - 69.3, zb]) cube([5, 28.6, 2]);
  }
  for (h = holes) translate([bx - h[0], by - h[1], 0]) cylinder(d = 2.5, h = D);
}
module p_ribbon() in() {               // panel tail folded round the tray's edge, and the joiner board
  translate([c + tail_x - 7, 1.4, zp + 0.4]) cube([14, 1.2, zc - zp + 0.4]); translate([c + tail_x - 7, 1.4, zc + 0.1]) cube([14, 13, 0.3]);
  translate([c + tail_x - 8.7, 14, zc + 0.1]) cube([17.4, 9, 3.4]);
}
translate([W, 0, 0]) mirror([1, 0, 0]) {
if (part == "assembly") { color("#222") { shell(); keys(); clamps(); } color("#555") tray(); color("#333") %back(); p_panel(); color("green") p_board(); color("gold") p_cell(); p_ribbon(); }
else if (part == "shell") shell(); else if (part == "tray") tray(); else if (part == "back") back();
else if (part == "key") key(); else if (part == "keys") keys(); else if (part == "stand") stand();
else if (part == "test") intersection() { shell(); translate([W - 11, 0, 0]) cube([20, H, D]); }      // the wall with all the holes
else if (part == "fit") intersection() { shell(); cube([W, H, zt + 1.6]); }      // just the front frame: try the glass in it
else if (part == "clamp") clamp(); else if (part == "clamps") clamps(); else if (part == "p_screws") { p_screws(); p_case(); } else if (part == "joint") joint(); else if (part == "slider") slider_at(1); else if (part == "slider_off") slider_at(-1); else if (part == "slider_s") in() translate([0, by - pwr_y, zb]) slider(2.8); else if (part == "p_panel") p_panel(); else if (part == "p_board") p_board(); else if (part == "p_cell") p_cell(); else if (part == "p_ribbon") p_ribbon();
}
echo(size = [W, H, D]);
