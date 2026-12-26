# Off the bench: final install, then only iPhone and GitHub

Do the steps in order, and don't close a case until its checks pass. After this the PC isn't
needed: changes go to GitHub, and the phone installs them over Bluetooth.

**Needs:** the PC with Chrome or Edge, a USB data cable, both boards, the iPhone with Bluefy,
and a USB wall charger for the display.

⚠️ **Unplug the battery from the remote before its board goes on USB. Never connect a 650 mAh
cell to the display board: it charges at about 2 A.**

## A. Install over USB (once)

Download from the [newest release](https://github.com/captaincrunchrocks/handheldassistant/releases/latest):
`remote-usb-first-time.bin` and `display-p5-usb-first-time.bin` (this screen is PANEL 5; don't use
the `display-p6` file).

For each board, the display first:

1. Close Arduino IDE. Plug in only this board.
2. Open <https://espressif.github.io/esptool-js/>, then **Program → Connect** and pick the port.
   If it doesn't connect: hold BOOT, tap RESET, let go of BOOT, and try again.
3. Flash Address **`0x0`**, choose the file, **Program**. It is 16 MB, so give it several minutes.
4. Press RESET. The display shows "Desk assistant" and the version at the bottom.

This also sets the memory layout that updates need. It can't be changed over Bluetooth later.

## B. Check it from the phone

Move both boards to chargers, away from the PC. Open the page in Bluefy, **Connect display**.

- [ ] Device → Software updates shows a version for **both** Display and Remote
- [ ] An event today at 10:00–11:00 shows in the first column
- [ ] An event tomorrow with an Arabic title: letters joined, reading right to left
- [ ] With a code set on the Device page: KEY3 locks the display, holding the remote and saying the code
      opens it, another word does not, and it locks by itself after 5 minutes.
- [ ] Record note on the Notes page, talk to the remote, Stop and save: it becomes a note, not a task.
- [ ] KEY2 on the display goes from calendar to tasks to notes, KEY1 shows the next page of the same
      thing (the three days after, more tasks, more notes), and the three buttons under
      the preview on the phone change the section too
- [ ] An Arabic task starts at the right edge, with its box on the right
- [ ] Hold the remote's button and speak: a voice command arrives and plays, first word included
- [ ] Tap the remote: a 2-minute meeting arrives and plays
- [ ] Unplug the display and plug it in again: the phone reconnects and the calendar returns

## C. Prove that updates work without the PC

The most important part. Stay on the page with the screen on.

1. Device → **Reinstall** next to Display. When it asks, press **KEY1** on the display.
2. Wait for "Update finished". That takes about 30 s after the restart.
3. **Reinstall** next to Remote. When it asks, press the remote's button (its light blinks blue).
   Wait for "Update finished" again.
4. Start one more display update and unplug the display halfway through the transfer. Plug it in
   again: it must start as before.

- [ ] Display updated from the phone
- [ ] Remote updated from the phone
- [ ] An interrupted update did no harm

**If any of these fail, stop here** and keep the boards on the bench. Device → Log → Copy log.

## D. Power

- **Display:** a USB wall charger. Many power banks switch off at such a low current.
- **Remote:** do Stage 14 of [bench-test.md](bench-test.md) first (charge current, the 3V3 voltage
  under load, the switch). Until it passes, run the remote from a USB charger with no cell connected.
  There is no low-battery warning: the cell's protection board just cuts off. Switch it off after use.

## E. Into the cases

- [ ] KEY1, KEY2 and KEY3 on the display can still be pressed. Every display update needs KEY1.
- [ ] The display's USB-C, BOOT and RESET can be reached, at least by opening the case. That is the way
      back if everything else fails.
- [ ] The remote's button can be pressed, and its battery unplugged, after opening the case
- [ ] Run part B once more with everything assembled

## From then on

1. Change the code on GitHub, or ask Claude to. Raise the number in `VERSION` in the same commit.
2. GitHub builds it and puts it on the page. The firmware part takes roughly 5 minutes.
3. On the phone: Device → **Check for updates** → **Update**, then press the button on the device.

What protects the devices:

- The file is checked before the old software is touched, and somebody must press the button.
- New software is kept only if it runs for 20 s and its Bluetooth link comes back. If it crashes
  before that, the next start uses the old version. If the link stays away for 10 minutes, it
  restarts into the old version by itself. So keep the page open until "Update finished".
- If a board hangs for 90 s it restarts.

What they can't protect against: a fault that shows only later, after the version was accepted.
If that also breaks Bluetooth, the board needs USB again. Try each update on the display first.

To go back to an earlier version, put the old code back and release it under a new, higher number.
