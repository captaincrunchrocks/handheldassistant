// Handheld Voice Assistant - Rugged Enclosure  v0.1 (DRAFT)
// Parametric OpenSCAD. All units mm.
//
// Render one part:  openscad -D 'part="shell"' -o shell.stl enclosure.scad
// Parts: shell | lid | sleeve | gasket | plunger_ptt | plunger_nav | usb_plug
// Views: assembly | exploded | layout (keep-out volumes only)
//
// Axes: X = length (bottom end x=0 has USB-C, top end has mic)
//       Y = width  (y=0 left side has PTT, y=W right side has UP/DOWN)
//       Z = thickness (z=0 back, display faces +Z)
//
// !!! Every dimension marked [MEASURE] is from a datasheet/estimate.
//     Measure your actual parts with calipers and update before printing.

part = "assembly";

$fn = 48;

// ---------------- Shell ----------------
wall     = 3.0;    // side walls
floor_t  = 3.0;    // back wall
lid_t    = 3.0;    // front lid
r_out    = 7.0;    // outer corner radius
in_x     = 92;     // interior length
in_y     = 62;     // interior width
in_z     = 26;     // interior depth

L  = in_x + 2*wall;     // 96
W  = in_y + 2*wall;     // 68
Hs = floor_t + in_z;    // shell height 29

// ---------------- Seal ----------------
g_w     = 1.6;     // groove width (in shell rim)
g_d     = 1.2;     // groove depth
gasket_h = 1.8;    // TPU gasket height (0.6 mm compression)
tongue_w = 1.0;    // lid tongue presses gasket
tongue_h = 0.8;

// ---------------- Fasteners (M2.5) ----------------
boss_d       = 7.5;
boss_c       = wall + 3.2;   // boss centre from outer edge
insert_d     = 3.6;          // M2.5 heat-set insert hole [MEASURE insert spec]
insert_depth = 5.0;
screw_clear  = 2.8;
cbore_d      = 5.4;          // M2.5 button head
cbore_h      = 1.6;

// ---------------- Components (interior coords) [MEASURE] ----------------
// 18650 cell + protection PCB
bat_d   = 18.5;  bat_len = 70;   bat_pos = [7, 1];
// CM5 + Nano Base Board A stack, mounted FLIPPED: heatsink faces back wall
cm5_sz  = [55, 40, 14];  cm5_pos = [29, 21];
cm5_holes = [[3.5,3.5],[51.5,3.5],[3.5,36.5],[51.5,36.5]];  // [MEASURE]
cm5_so_h  = 6.5;   // standoff height = heatsink + thermal pad [MEASURE]
// Power boards zone (bq24074, U3V40F5, Pololu switch) - VHB tape mount
pwr_sz  = [21.5, 40, 14];  pwr_pos = [7, 21];   // stack 2 boards high
// Feather ESP32-S3 (sits above CM5 stack)
fth_sz  = [52.3, 22.7, 7.2];  fth_pos = [30, 29, 14.6];
// 2.66" e-paper module
dsp_sz  = [83.5, 37, 4.0];    // 4.0 thickness [MEASURE]
dsp_pos = [(in_x-83.5)/2, (in_y-37)/2, in_z-4.0];
act_sz  = [60.1, 30.7];       // active area
act_off = 6.0;   // active-area centre offset from module centre toward +X [MEASURE]
win_m   = 1.0;   // window margin around active area
cover_t = 1.0;   // polycarbonate cover sheet thickness
cover_m = 3.0;   // cover overlap beyond window

// ---------------- I/O openings ----------------
usb_c   = [41, 5];      // [y, z] interior, centre of USB-C on bq24074 [MEASURE]
usb_sz  = [9.8, 4.2];
mic_c   = [41, 20];     // [y, z] on top end wall
mic_d   = 1.6;
ptt_c   = [80, 19];     // [x, z] on left wall (y=0)
ptt_sz  = [11, 7];      // oval
nav_up  = [79, 19];     // [x, z] on right wall
nav_dn  = [65, 19];
nav_d   = 7;

// ---------------- Sleeve (TPU 95A) ----------------
sl_t    = 1.8;    // side thickness
sl_lip  = 2.5;    // lip reach over front/back faces
sl_lip_t= 1.2;    // lip thickness (raised bezel protects display)
sl_fit  = 0.3;    // interference: sleeve inner is 0.3 smaller than shell

// ======================================================================
module rr2d(sz, r) {   // rounded rectangle, origin at corner
    r2 = max(r, 0.01);
    translate([r2, r2]) offset(r = r2) square([sz[0]-2*r2, sz[1]-2*r2]);
}
module outline(inset = 0) {   // outer profile inset by 'inset'
    translate([inset, inset]) rr2d([L-2*inset, W-2*inset], r_out-inset);
}
module ring(i_out, i_in) { difference() { outline(i_out); outline(i_in); } }

boss_pts = [[boss_c, boss_c], [L-boss_c, boss_c],
            [boss_c, W-boss_c], [L-boss_c, W-boss_c]];
gm = wall/2;   // seal line = wall midline

// ---------------- SHELL ----------------
module shell() {
    difference() {
        union() {
            difference() {
                linear_extrude(Hs) outline(0);
                translate([0,0,floor_t]) linear_extrude(Hs) outline(wall);
            }
            // screw bosses
            for (p = boss_pts) translate([p[0], p[1], 0]) cylinder(d = boss_d, h = Hs);
            // battery saddles
            for (x = [bat_pos[0]+10, bat_pos[0]+bat_len-14])
                translate([wall+x, wall, floor_t]) difference() {
                    cube([4, bat_d+2, bat_d*0.55]);
                    translate([-1, bat_pos[1]+bat_d/2, bat_d/2+0.3])
                        rotate([0,90,0]) cylinder(d = bat_d+0.6, h = 6);
                }
            // CM5 standoffs
            for (h = cm5_holes)
                translate([wall+cm5_pos[0]+h[0], wall+cm5_pos[1]+h[1], floor_t])
                    cylinder(d = 5.5, h = cm5_so_h);
            // mic mounting pocket ribs (top end, inside)
            translate([L-wall-2, wall+mic_c[0]-8, floor_t+mic_c[1]-9]) cube([2, 1.2, 14]);
            translate([L-wall-2, wall+mic_c[0]+6.8, floor_t+mic_c[1]-9]) cube([2, 1.2, 14]);
        }
        // seal groove in rim
        translate([0,0,Hs-g_d]) linear_extrude(g_d+1) ring(gm-g_w/2, gm+g_w/2);
        // heat-set insert holes
        for (p = boss_pts) translate([p[0], p[1], Hs-insert_depth]) cylinder(d = insert_d, h = insert_depth+1);
        // CM5 standoff pilot holes (M2.5 self-tap / insert)
        for (h = cm5_holes)
            translate([wall+cm5_pos[0]+h[0], wall+cm5_pos[1]+h[1], floor_t+cm5_so_h-5])
                cylinder(d = insert_d, h = 6);
        // thermal fins: pockets from outside under CM5, leave 1.5 mm skin
        for (i = [0:7])
            translate([wall+cm5_pos[0]+3 + i*6.5, wall+cm5_pos[1]+3, -0.01])
                cube([3.5, cm5_sz[1]-6, floor_t-1.5]);
        // USB-C (bottom end, x=0)
        translate([-1, wall+usb_c[0], floor_t+usb_c[1]]) rotate([0,90,0])
            linear_extrude(wall+2) hull() for (s=[-1,1]) translate([0, s*(usb_sz[0]-usb_sz[1])/2]) circle(d = usb_sz[1]);
        // USB plug recess on outside
        translate([-0.01, wall+usb_c[0], floor_t+usb_c[1]]) rotate([0,90,0])
            linear_extrude(1.2) hull() for (s=[-1,1]) translate([0, s*(usb_sz[0]+3-usb_sz[1]-3)/2]) circle(d = usb_sz[1]+3);
        // mic port (top end)
        translate([L-wall-1, wall+mic_c[0], floor_t+mic_c[1]]) rotate([0,90,0]) cylinder(d = mic_d, h = wall+2);
        // PTT (left side, y=0) oval
        translate([wall+ptt_c[0], -1, floor_t+ptt_c[1]]) rotate([-90,0,0])
            linear_extrude(wall+2) hull() for (s=[-1,1]) translate([s*(ptt_sz[0]-ptt_sz[1])/2, 0]) circle(d = ptt_sz[1]);
        // UP / DOWN (right side)
        for (b = [nav_up, nav_dn])
            translate([wall+b[0], W-wall-1, floor_t+b[1]]) rotate([-90,0,0]) cylinder(d = nav_d, h = wall+2);
    }
}

// ---------------- LID ----------------
win = [act_sz[0]+2*win_m, act_sz[1]+2*win_m];
win_c = [wall + in_x/2 + act_off, W/2];

module lid() {
    difference() {
        union() {
            linear_extrude(lid_t) outline(0);
            // tongue presses gasket
            translate([0,0,-tongue_h]) linear_extrude(tongue_h) ring(gm-tongue_w/2, gm+tongue_w/2);
            // display retaining frame (underside); gap left at -X end for FPC
            translate([wall+dsp_pos[0]-1.4, wall+dsp_pos[1]-1.4, -3])
                difference() {
                    cube([dsp_sz[0]+2.8, dsp_sz[1]+2.8, 3]);
                    translate([1.4, 1.4, -1]) cube([dsp_sz[0]+0.2, dsp_sz[1]+0.2, 5]);
                    translate([-1, 6, -1]) cube([4, dsp_sz[1]-9, 5]);   // FPC exit
                }
        }
        // display window
        translate([win_c[0]-win[0]/2, win_c[1]-win[1]/2, -5]) cube([win[0], win[1], 20]);
        // cover-sheet recess (outside face)
        translate([win_c[0]-win[0]/2-cover_m, win_c[1]-win[1]/2-cover_m, lid_t-cover_t-0.2])
            linear_extrude(5) rr2d([win[0]+2*cover_m, win[1]+2*cover_m], 2);
        // screw holes + counterbores
        for (p = boss_pts) {
            translate([p[0], p[1], -5]) cylinder(d = screw_clear, h = 20);
            translate([p[0], p[1], lid_t-cbore_h]) cylinder(d = cbore_d, h = 5);
        }
    }
}

// ---------------- GASKET (TPU 85A-95A, or 1.5 mm silicone cord) ----------------
module gasket() {
    linear_extrude(gasket_h) ring(gm-(g_w-0.15)/2, gm+(g_w-0.15)/2);
}

// ---------------- SLEEVE (TPU 95A bumper) ----------------
H_tot = Hs + lid_t;
module corner_squares() {
    k = r_out + 5;
    for (c = [[-10,-10],[L-k+10,-10],[-10,W-k+10],[L-k+10,W-k+10]])
        translate(c) square(k);
}
module sleeve() {
    ii = sl_fit;
    Ht = H_tot + 2*sl_lip_t;
    difference() {
        union() {
            // side band + lips
            translate([0,0,-sl_lip_t]) linear_extrude(Ht) outline(-sl_t);
            // thicker corners (+1.2 mm) for drop protection
            translate([0,0,-sl_lip_t]) linear_extrude(Ht)
                intersection() { outline(-sl_t-1.2); corner_squares(); }
            // PTT pad: 3 raised ribs for blind identification
            for (i=[-1,0,1])
                translate([wall+ptt_c[0]+i*3.2, -sl_t+0.01, floor_t+ptt_c[1]]) rotate([90,0,0])
                    hull() for (s=[-1,1]) translate([0, s*2]) cylinder(d = 1.8, h = 1.2);
            // UP/DOWN domes
            for (b = [nav_up, nav_dn])
                translate([wall+b[0], W+sl_t-0.01, floor_t+b[1]]) rotate([-90,0,0])
                    cylinder(d1 = nav_d+1, d2 = nav_d-1.5, h = 1.0);
            // lanyard tab (bottom end, left)
            translate([-sl_t-4.5, 10, H_tot/2-4]) difference() {
                cube([5, 12, 8]);
                translate([-1, 6, 4]) rotate([0,90,0]) cylinder(d = 3.2, h = 8);
            }
        }
        // body cavity (interference fit) - through
        translate([0,0,-5]) linear_extrude(H_tot+10) outline(ii);
        // front/back openings leave a lip of sl_lip
        translate([0,0,-5]) linear_extrude(H_tot+10) outline(sl_lip);
        // USB-C opening
        translate([-sl_t-6, wall+usb_c[0]-(usb_sz[0]+4)/2, floor_t+usb_c[1]-(usb_sz[1]+4)/2])
            cube([sl_t+7, usb_sz[0]+4, usb_sz[1]+4]);
        // mic opening
        translate([L-1, wall+mic_c[0], floor_t+mic_c[1]]) rotate([0,90,0]) cylinder(d = 3, h = sl_t+6);
    }
    // re-add lips (the cavity cut above removed them)
    for (z = [-sl_lip_t, H_tot])
        translate([0,0,z]) linear_extrude(sl_lip_t)
            difference() { union() { outline(-sl_t); intersection() { outline(-sl_t-1.2); corner_squares(); } } outline(sl_lip); }
}

// ---------------- Button plungers (PETG) ----------------
module plunger_ptt() {   // oval, flange inside
    linear_extrude(1.0) hull() for (s=[-1,1]) translate([s*(ptt_sz[0]-ptt_sz[1])/2, 0]) circle(d = ptt_sz[1]+3);
    linear_extrude(1.0 + wall + 0.2) hull() for (s=[-1,1]) translate([s*(ptt_sz[0]-ptt_sz[1])/2, 0]) circle(d = ptt_sz[1]-0.4);
}
module plunger_nav() {
    cylinder(d = nav_d+3, h = 1.0);
    cylinder(d = nav_d-0.4, h = 1.0 + wall + 0.2);
}

// ---------------- USB-C plug (TPU) ----------------
module usb_plug() {
    linear_extrude(1.2) hull() for (s=[-1,1]) translate([s*(usb_sz[0]-usb_sz[1])/2, 0]) circle(d = usb_sz[1]+2.6);
    translate([0,0,1.2]) linear_extrude(3.5) hull() for (s=[-1,1]) translate([s*(usb_sz[0]-usb_sz[1])/2, 0]) circle(d = usb_sz[1]+0.1);
}

// ---------------- Keep-out volumes (preview only) ----------------
module keepouts() {
    translate([wall, wall, floor_t]) {
        color("orange", 0.8) translate([bat_pos[0], bat_pos[1]+bat_d/2, bat_d/2+0.3]) rotate([0,90,0]) cylinder(d = bat_d, h = bat_len);
        color("green", 0.8) translate([cm5_pos[0], cm5_pos[1], 0]) cube(cm5_sz);
        color("silver", 0.9) translate([cm5_pos[0]+4, cm5_pos[1]+4, 0]) cube([cm5_sz[0]-8, cm5_sz[1]-8, cm5_so_h]);
        color("red", 0.8) translate([pwr_pos[0], pwr_pos[1], 0]) cube(pwr_sz);
        color("blue", 0.8) translate(fth_pos) cube(fth_sz);
        color("white", 0.95) translate(dsp_pos) cube(dsp_sz);
    }
}

// ---------------- Views ----------------
module assembly(gap = 0) {
    color("#3a3f44") shell();
    color("#2b2f33") translate([0,0,Hs+gap]) lid();
    color("#e6b800", 0.9) translate([0,0,-gap*0.0]) sleeve();
    if (gap > 0) keepouts();
}

if (part == "shell")       shell();
if (part == "lid")         rotate([180,0,0]) lid();        // print face-down
if (part == "gasket")      gasket();
if (part == "sleeve")      sleeve();
if (part == "plunger_ptt") plunger_ptt();
if (part == "plunger_nav") plunger_nav();
if (part == "usb_plug")    usb_plug();
if (part == "assembly")    assembly(0);
if (part == "layout")      { color("#3a3f44", 0.35) shell(); keepouts(); }
if (part == "exploded") {
    color("#3a3f44") shell();
    keepouts();
    color("#c0392b") translate([0,0,Hs+8]) gasket();
    color("#2b2f33") translate([0,0,Hs+22]) lid();
    color("#e6b800", 0.85) translate([0, W+25, 0]) sleeve();
}
