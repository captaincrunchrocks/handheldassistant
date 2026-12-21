// Handheld Assistant: EE04 enclosure v0.2 (draft)
// --------------------------------------------------------------
// Board outline and the positions of the switches, USB-C, connectors and
// J4 come from Seeed's EE04 V1.2 KiCad PCB file. Values marked [MEASURE]
// are estimates (component heights, panel active-area offset, mic
// breakout): check them on the real parts before the final print.
//
// Coordinates, seen from the FRONT (screen side):
//   X → right, Y → up (top end), Z → into the device (z = 0 is the front face).
// The EE04 is mounted FLIPPED: its bare back faces the panel, and its
// components face the back cover. Its controls (USB-C, KEY0-2, RST, power
// switch) all sit on one long edge, which ends up on the RIGHT when seen
// from the front.
//
// part = "assembly" | "exploded" | "shell" | "back" | "plunger" | "bumper" | "layout"
part = "assembly";
$fn = 48;

// ---------- EE04 board (from the KiCad file) ----------
bw = 41.23;      // board width  (KiCad x)
bh = 80.00;      // board length (KiCad y)
pcb_t = 1.6;
// Positions along the control edge, measured from the board's top edge (KiCad y - 96.10)
usb_py  = 14.38;   // XIAO USB-C centre
key_py  = [31.59, 40.93, 50.26];   // KEY0 (talk), KEY1, KEY2
rst_py  = 59.59;   // RST
pwr_py  = 69.66;   // battery slide switch
ctrl_protrude = 1.45;  // switch actuators stick out past the board edge (courtyard)
// Heights above the board's component side
h_xiao   = 4.0;    // [MEASURE] XIAO + shield
h_usb_z  = 2.6;    // [MEASURE] USB-C centre above the carrier PCB
h_sw_z   = 1.75;   // [MEASURE] side-switch actuator centre
h_low    = 2.8;    // [MEASURE] tallest part under the battery (J5 jumper)

// ---------- Panel: Waveshare 2.9" raw, 296x128 ----------
pn_w = 36.7; pn_l = 79.0; pn_t = 1.05;
aa_w = 29.06; aa_l = 66.89;   // active area
aa_off_y = 3.0;   // [MEASURE] active area start, measured from the panel end WITHOUT the FPC
aa_off_x = 0.0;   // [MEASURE] active area offset across the width

// ---------- Battery: flat pouch on the component side ----------
bat = [30, 40, 4.2];   // [MEASURE] e.g. a 403040-class cell; pick it to fit
bat_py = 30;           // battery top edge, measured from the board's top edge

// ---------- Mic: Adafruit SPH0645 breakout ----------
mic = [16.5, 12.7, 2.6];   // [MEASURE] board 0.65 x 0.5 in, height without header pins
mic_port = [8.25, 4.0];    // [MEASURE] sound-hole position on the breakout

// ---------- Case ----------
wall = 2.0; r_out = 4.0; clr = 0.3;
gap_fpc  = 4.0;   // left gap (front view): room for the FFC to fold round to J2
gap_ctrl = 1.9;   // right gap: switch protrusion + clearance
bay_top  = 7.0;   // top bay: panel FPC tail, adapter, screw bosses
win_t = 1.0;      // polycarbonate window sheet
face  = 1.2;      // front skin in front of the window
foam  = 0.5;      // foam tape between panel and PCB
back_t = 1.6;

in_x = gap_ctrl + bw + gap_fpc;
in_y = clr + bh + bay_top;
OX = in_x + 2*wall;
OY = in_y + 2*wall;

z_win   = face;                    // window recess starts here
z_panel = face + win_t;
z_pcb   = z_panel + pn_t + foam;   // board's bare side
z_comp  = z_pcb + pcb_t;           // board's component side
cav     = max(h_xiao + 0.6 + mic[2], h_low + bat[2]) + 0.4;
D_shell = z_comp + cav;            // shell depth (open back)
D_total = D_shell + back_t;

// Board placement. The model is built looking at the BACK (component side),
// so KiCad x maps straight to model x (no mirror): the control edge (KiCad
// x = 0) sits at the low-x wall. Seen from the front, that wall is on the RIGHT.
bx0 = wall + gap_ctrl;
by0 = wall + clr;
function fx(px) = bx0 + px;          // KiCad x from the control edge
function fy(py) = by0 + bh - py;     // KiCad y from the board's top edge

ctrl_x = 0;   // outside face of the control wall

echo(str("Outer size: ", OX, " x ", OY, " x ", D_total, " mm"));

// ---------- helpers ----------
module rbox(x, y, z, r) {
    translate([r, r, 0]) linear_extrude(z) offset(r) square([x - 2*r, y - 2*r]);
}
module rslot(w, h, d) {   // rounded slot, centred, along X (through a wall)
    rotate([0, 90, 0]) linear_extrude(d, center = true)
        hull() for (s = [-1, 1]) translate([0, s*(w - h)/2]) circle(d = h);
}

// ---------- shell: front + walls, open at the back ----------
key_hole = 3.2;
module shell() {
    difference() {
        rbox(OX, OY, D_shell, r_out);
        // cavity
        translate([wall, wall, z_panel]) rbox(in_x, in_y, D_shell, max(r_out - wall, 0.5));
        // window recess (PC sheet 1 mm larger than the panel on each side)
        translate([fx(bw/2) - pn_w/2 - 1, by0 + 0.5 - 1, z_win])
            cube([pn_w + 2, pn_l + 2, win_t + 0.01]);
        // viewing opening (active area + 0.6 mm)
        translate([fx(bw/2) - aa_w/2 - 0.6 + aa_off_x, by0 + 0.5 + aa_off_y - 0.6, -1])
            cube([aa_w + 1.2, aa_l + 1.2, face + 2]);
        // USB-C (9.4 x 3.6 port) + plug recess outside
        translate([ctrl_x + wall/2, fy(usb_py), z_comp + h_usb_z]) {
            rslot(9.6, 3.8, wall + 2);
            translate([-wall/2 - 0.4, 0, 0]) rslot(12.5, 6.5, 1.6);
        }
        // talk / up / down plungers
        for (p = key_py) translate([ctrl_x + wall/2, fy(p), z_comp + h_sw_z])
            rotate([0, 90, 0]) cylinder(d = key_hole, h = wall + 2, center = true);
        // reset: pinhole only
        translate([ctrl_x + wall/2, fy(rst_py), z_comp + h_sw_z])
            rotate([0, 90, 0]) cylinder(d = 1.6, h = wall + 2, center = true);
        // battery slide switch: slot for a fingernail / pen tip
        translate([ctrl_x + wall/2, fy(pwr_py), z_comp + h_sw_z]) rslot(7.0, 2.6, wall + 2);
        // slot for the back cover's bottom tongue
        translate([wall + 6, wall - 0.01 - 1.2, D_shell - back_t - 0.2]) cube([in_x - 12, 1.21, 1.4]);
        // lanyard hole through the bottom corner opposite the controls
        translate([OX - 7, 5, D_shell/2]) rotate([0, 90, 0]) cylinder(d = 2.6, h = 8);
        translate([OX - 5, -1, D_shell/2]) rotate([-90, 0, 0]) cylinder(d = 2.6, h = 8);
        // grip grooves on the side opposite the controls
        for (i = [0:4]) translate([OX - 0.5, OY*0.32 + i*4.2, D_shell*0.3])
            cube([0.9, 1.6, D_shell*0.45]);
    }
    // board ledge: the board's bare side rests on this around its edges
    difference() {
        translate([bx0, by0, z_panel]) cube([bw, bh, z_pcb - z_panel]);
        translate([fx(bw/2) - pn_w/2 - 0.3, by0 + 0.2, z_panel - 1]) cube([pn_w + 0.6, pn_l + 0.6 + 10, 10]);
    }
    // screw bosses in the top bay (M2 heat-set inserts)
    for (x = [wall + 4, OX - wall - 4]) translate([x, OY - wall - 3.5, z_panel])
        difference() {
            cylinder(d = 6.2, h = D_shell - z_panel);
            cylinder(d = 3.2, h = D_shell);   // insert hole (M2 x 3 insert)
        }
    // plunger guides inside the right wall
    for (p = key_py) translate([wall, fy(p), z_comp + h_sw_z])
        rotate([0, 90, 0]) difference() {
            cylinder(d = 6.0, h = 0.8);
            translate([0, 0, -1]) cylinder(d = key_hole, h = 3);
        }
}

// ---------- back cover ----------
module back_cover() {
    lip = 1.5;
    difference() {
        union() {
            rbox(OX, OY, back_t, r_out);
            // locating lip inside the walls
            translate([wall + clr, wall + clr, -lip]) difference() {
                rbox(in_x - 2*clr, in_y - 2*clr, lip, max(r_out - wall - clr, 0.5));
                translate([1.2, 1.2, -1]) rbox(in_x - 2*clr - 2.4, in_y - 2*clr - 2.4, lip + 2, 0.5);
            }
            // bottom tongue into the shell slot
            translate([wall + 6.3, wall - 1.0, -0.2 - 1.2]) cube([in_x - 12.6, 1.6, 1.2]);
        }
        // screw holes (M2 countersunk)
        for (x = [wall + 4, OX - wall - 4]) translate([x, OY - wall - 3.5, -5]) {
            cylinder(d = 2.3, h = 10);
            translate([0, 0, 5 + back_t - 1.2]) cylinder(d1 = 2.3, d2 = 4.4, h = 1.21);
        }
        // mic port, with a recess for an acoustic mesh patch inside
        translate([mic_x() + mic_port[0], mic_y() + mic_port[1], -5]) cylinder(d = 1.4, h = 10);
        translate([mic_x() + mic_port[0], mic_y() + mic_port[1], -0.01]) cylinder(d = 6, h = 0.4);
        // grip texture
        for (i = [0:8]) translate([OX/2 - 14, OY*0.18 + i*3.0, back_t - 0.4]) cube([28, 1.2, 1]);
    }
    // mic pocket walls (mic glued face-down over the XIAO)
    translate([mic_x() - 1, mic_y() - 1, -1.2]) difference() {
        cube([mic[0] + 2, mic[1] + 2, 1.2]);
        translate([1 - 0.2, 1 - 0.2, -1]) cube([mic[0] + 0.4, mic[1] + 0.4, 3]);
        translate([-1, mic[1]/2 - 2, -1]) cube([4, 4, 3]);   // wire exit
    }
    // battery fence
    translate([bat_x() - 1.2, bat_y() - 1.2, -1.6]) difference() {
        cube([bat[0] + 2.4, bat[1] + 2.4, 1.6]);
        translate([1.2 - 0.3, 1.2 - 0.3, -1]) cube([bat[0] + 0.6, bat[1] + 0.6, 4]);
    }
}
// mic over the XIAO, near J4 / D9 (where GPIO41, 42 and 8 are)
function mic_x() = fx(4);
function mic_y() = fy(4 + mic[1]);
function bat_x() = fx(bw/2) - bat[0]/2;
function bat_y() = fy(bat_py + bat[1]);

// ---------- plunger (print 3) ----------
module plunger() {
    // shaft through the wall + flange inside to stop it falling out
    cylinder(d = key_hole - 0.4, h = wall + 0.8 + 0.7);   // 0.7 proud of the wall
    cylinder(d = 5.4, h = 0.7);                          // flange (inside)
}

// ---------- TPU bumper ----------
bump_t = 1.5;
module bumper() {
    lip = 2.0;
    difference() {
        translate([-bump_t, -bump_t, -bump_t]) union() {
            rbox(OX + 2*bump_t, OY + 2*bump_t, D_total + 2*bump_t, r_out + bump_t);
            // thicker corners
            for (x = [0, OX + 2*bump_t - 9], y = [0, OY + 2*bump_t - 9])
                translate([x, y, 0]) intersection() {
                    translate([-0.8, -0.8, 0]) cube([9.8, 9.8, D_total + 2*bump_t]);
                    translate([-x - 0.8, -y - 0.8, 0])
                        rbox(OX + 2*bump_t + 1.6, OY + 2*bump_t + 1.6, D_total + 2*bump_t, r_out + bump_t + 0.8);
                }
        }
        // device
        translate([-0.1, -0.1, 0]) rbox(OX + 0.2, OY + 0.2, D_total, r_out);  // slight stretch fit
        // front + back openings (lips hold the case)
        translate([lip, lip, -10]) rbox(OX - 2*lip, OY - 2*lip, D_total + 20, max(r_out - lip, 0.5));
        // right side: controls
        translate([-4, fy(usb_py) - 7, z_comp + h_usb_z - 4.5]) cube([5, 14, 9]);
        translate([-4, fy(rst_py) - 3, z_comp + h_sw_z - 3]) cube([5, 6, 6]);
        for (p = key_py) translate([-4, fy(p), z_comp + h_sw_z]) rotate([0, 90, 0]) cylinder(d = 5.0, h = 5);
        translate([-4, fy(pwr_py) - 5, z_comp + h_sw_z - 3]) cube([5, 10, 6]);
        // lanyard
        translate([OX - 3, 5, D_shell/2]) rotate([0, 90, 0]) cylinder(d = 2.6, h = 8);
        translate([OX - 5, -5, D_shell/2]) rotate([-90, 0, 0]) cylinder(d = 2.6, h = 8);
    }
}

// ---------- dummy parts for the layout view ----------
module dummies() {
    // panel
    color("WhiteSmoke") translate([fx(bw/2) - pn_w/2, by0 + 0.5, z_panel]) cube([pn_w, pn_l, pn_t]);
    color([0.15, 0.15, 0.15]) translate([fx(bw/2) - aa_w/2, by0 + 0.5 + aa_off_y, z_panel - 0.01]) cube([aa_w, aa_l, 0.02]);
    // board
    color("DarkGreen") translate([bx0, by0, z_pcb]) cube([bw, bh, pcb_t]);
    // XIAO (px 0..21, py 5.6..23.4)
    color("Silver") translate([fx(0), fy(23.4), z_comp]) cube([21, 17.8, h_xiao]);
    // switches on the control edge
    for (p = concat(key_py, [rst_py])) color("Black")
        translate([fx(-ctrl_protrude), fy(p) - 2.25, z_comp]) cube([4.5 + ctrl_protrude, 4.5, 3.5]);
    color("Gold") translate([fx(36.3), fy(37.8), z_comp]) cube([4.9, 15.5, 2]);   // J2 24-pin FPC
    // battery
    color("SteelBlue") translate([bat_x(), bat_y(), z_comp + h_low]) cube(bat);
    // mic breakout
    color("Purple") translate([mic_x(), mic_y(), D_shell - mic[2]]) cube(mic);
}

// ---------- views ----------
if (part == "shell") shell();
else if (part == "back") translate([0, 0, back_t]) rotate([180, 0, 0]) translate([0, -OY, 0]) back_cover();
else if (part == "plunger") plunger();
else if (part == "bumper") bumper();
else if (part == "layout") {
    color("LightGray", 0.25) shell();
    dummies();
}
else if (part == "exploded") {
    color("DimGray") shell();
    dummies();
    color("Gray") translate([0, 0, D_shell + 18]) back_cover();
    color("OrangeRed", 0.5) translate([OX + 25, 0, 0]) bumper();
}
else {   // assembly
    color("DimGray") shell();
    dummies();
    color("Gray") translate([0, 0, D_shell]) back_cover();
    color("OrangeRed") bumper();
}
