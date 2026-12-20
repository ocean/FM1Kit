# Testing on a real FM-1

FM1Kit's tests run against a simulated FM-1. This is the plan for checking it against real
hardware, starting with steps that can't change the device.

Each stage only starts once the one before it has passed. Please record every command's output:
it's the evidence for tuning `UpdaterTiming` and for any fixes.

## Before starting

- A Mac with the FM-1 connected by USB.
- Quit anything else that talks MIDI: DAWs, the M-VAVE editor, and browser tabs with a web
  installer or editor open (Chrome's Web MIDI can hold the port).
- In a terminal: `cd ~/code/FM1Kit`.
- Note which firmware the FM-1 is running, and keep its `.fwsc` file to hand.
- **Before any step that may interrupt a write** (pulling the cable, cancelling while writing,
  a firmware that may refuse part-way), make sure there's a way back that doesn't depend on the
  firmware: m-bootloader installed (REC at power-on reaches download mode whatever the firmware),
  or a Transporter (a Raspberry Pi Debug Probe or XIAO RP2040 on the FM-1's USB data lines) to
  hand. With M-VAVE's bootloader and neither, a half-written firmware can't be reached from a
  computer at all (stage W3, 2026-11-07).
- **Never switch the FM-1 off while an update loader is running**, even when the screen stays
  dark and nothing seems to happen: the loader waits as long as it's on, and switching it off
  part-way through writing leaves a firmware that doesn't start.

## Stage A: read-only, firmware running

Nothing here changes the device. The only message `fm1probe` ever sends is the handshake
query, the same one every installer sends to ask the FM-1 what it is.

| Step | Command | What to look for |
|---|---|---|
| A1 | `swift run fm1probe ports` | The FM-1's port, marked `probe`. If it's marked `skip`, FM1Kit's port-name filter misses the real device: note the name. |
| A2 | `swift run fm1probe identify` | The raw reply and the identity, e.g. `FM-1_91036`. If A1 said `skip`, add `--port "NAME"`. |
| A3 | `swift run fm1probe identify --repeat 50` | 50 of 50 answered, with steady reply times. |
| A4 | `swift run fm1probe inspect FILE.fwsc` | The installed firmware's package reports the same identity as A2. |
| A5 | `swift run fm1probe monitor 30`, while playing and turning knobs | Any SysEx the FM-1 sends unprompted (notes and controllers aren't shown). Ideally none. |
| A6 | `swift run fm1probe watch 90`, then unplug and replug, and switch off and on | Each change shows up. Note how long the port takes to come back after switching on. |

What these prove: the port pairing and name filter work on real hardware; the CoreMIDI
event-list path sends and receives SysEx; the reply parser, 7-bit unpacking and checksum agree
with the device; and how quickly the device re-enumerates, which sets the reconnect timings.

## Stage B: read-only, USB recovery mode

This stage also sends only the handshake, but it starts the FM-1 in its update loader. Normally
the FM-1 starts its firmware again the next time it's switched on as usual, but this hasn't
been confirmed with FM1Kit yet. Before starting, have a known-good way to install firmware ready
(M-VAVE's updater, or a web installer) and the official `FM-1.fwsc` downloaded. Skip this stage
if that isn't possible.

Only some firmwares start the loader when OCT− is held at power-on: FM-1-RE names the SLOOP
family and zp12. The firmware checks the key as it starts, so it's not a feature of the chip's
ROM, and it can't rescue a firmware too damaged to start. Neither Felucca 1.6.1 nor
official V15 offers it (see [Results](#results)), so this stage needs a firmware that does. The loader is still
tested in stage D, because every install restarts into it.

| Step | Command | What to look for |
|---|---|---|
| B1 | `swift run fm1probe watch 60`, then switch the FM-1 off and on while holding OCT− | The loader's port name. FM-1-RE reports the loader re-enumerating as USB ID `4d4a:4155`. |
| B2 | `swift run fm1probe ports` | The loader's port is marked `probe`. If not, note the name: `resume` would miss it. |
| B3 | `swift run fm1probe identify` | An identity starting `ota-`, e.g. `ota-FM-1_009`, reported as the update loader. |
| B4 | Switch off, then on as usual; `swift run fm1probe identify` | The firmware's identity again, as in A2. |

## Stage C (optional): read-only on an iPhone or iPad

Install FM-SWITCH on the phone, connect the FM-1 to its USB-C port (or a Lightning device
through Apple's camera adapter), and open the DEVICE tab. It sends only the handshake. This
checks FM1Kit's CoreMIDI transport on iOS, which can differ from macOS.

## Stage D: the first install

Only once stage A has passed, and stage B too if the running firmware supports recovery mode.
`fm1probe install` checks the package and the device first, then asks you to type YES
before anything is written. It prints each step with timestamps and ends with a
summary of the time, the requests and the longest gap between requests in each step. With
`--log FILE` it also writes every message to and from the device to a CSV file, including each
read request's address and length. Run it in
a terminal rather than through an agent, so the progress shows as it happens.

- Install a firmware other than the one running: V15 is believed to refuse its own identity
  (custom firmwares accept theirs; see stage G). The official V15 firmware is the most
  recoverable choice.
- Keep a known-good installer ready (M-VAVE's updater, or a web installer), with the official
  `FM-1.fwsc`.

| Step | Command | What to look for |
|---|---|---|
| D1 | `swift run fm1probe install FM-1.fwsc --simulated` | A rehearsal against the simulated FM-1, which writes nothing. It should finish with `Installed`. |
| D2 | `swift run fm1probe install FM-1.fwsc`, then type `YES` | Staging, the loader, writing and the restart, ending `Installed: the FM-1 is running FM-1_015`. Keep the summary. |
| D3 | `swift run fm1probe identify`, then switch the FM-1 off and on | It reports `FM-1_015` and starts normally. If wanted, try stage B again: V15 may support recovery mode. |
| D4 | `swift run fm1probe install OTHER.fwsc --log d4.csv`, then unplug the cable part-way through writing | It stops while writing. Reconnect, and `fm1probe identify` reports the `ota-` loader. |
| D5 | `swift run fm1probe install OTHER.fwsc --resume --log d5.csv` | The loader writes the package again from the start, ending `Installed`. |

## Stage E: M-VAVE's open firmware

FM1Kit arms open firmware before an update, as M-VAVE's own updater does, but this hasn't been
tried on hardware. M-VAVE marks Open V12 as not yet validated on hardware either, so only do
this stage with V15 ready to install. The Open V12 package is embedded in M-VAVE's
`FM1-Open-V12-Workbench.html` release; `fm1probe inspect` should report it as `FM1 Open V12`.

| Step | Command | What to look for |
|---|---|---|
| E1 | `swift run fm1probe install FM-1_8000012.fwsc --log e1.csv`, from V15 | "switching to a different firmware", then a normal install: V15's firmware needs no arming, and the stock loader reports `ota-FM-1_015`. Ends `Installed: … FM-1_8000012`. |
| E2 | `swift run fm1probe identify` | `FM-1_8000012`. |
| E3 | `swift run fm1probe install FM-1.fwsc --log e3.csv` | An `Open:` line with the running build (`426b7fa5…`) and `ready`, then arming, staging and writing as usual, ending `Installed: … FM-1_015`. The log shows the capability query (`0x31`) and arming request (`0x32`) before the upgrade command. |

| E4 | Play through V15's voices, switching between several in each bank | Whether they're V15's factory sounds. If any are wrong, silent or garbled, note which banks. |

E4 decides whether FM1Kit needs a factory voice restore. M-VAVE's updater rewrites the four voice
banks after installing V15, but on this FM-1 an install of V15 after several custom firmwares
(Ghoulbox, SLOOP, Melodee, Felucca) brought the factory voices back without one, although the
logs show no voice data from the package reaching the device. The likeliest explanation is that
V15 resets banks it can't read to built-in defaults. Open firmware may leave banks that V15 can
read, in which case its voices would stay until restored, and the restore would have a real job.

## Stage F: restoring V15's factory voices

M-VAVE's updater rewrites V15's voice banks after installing V15, and FM1Kit now can too. It
replaces every voice in the four banks and can't read them back, so the only check is listening.
Run it on V15 (`FM-1_015`) with the official `FM-1.fwsc`.

| Step | Command | What to look for |
|---|---|---|
| F1 | `swift run fm1probe restore-voices FM-1.fwsc --simulated` | A rehearsal against a simulated V15: 0% to 100%, then `Restored`. |
| F2 | `swift run fm1probe restore-voices FM-1.fwsc --log f2.csv`, then type `YES` | 0% to 100% in a few seconds, then `Restored V15's factory voices`. The log shows 4 erases (`0x21`) and 32 writes (`0x22`), each acknowledged. |
| F3 | Play voices 000–127, switching between several in each bank | All factory sounds, including 096–127, which held earlier firmwares' voices in stage E. |
| F4 | `swift run fm1probe identify`, then switch the FM-1 off and on and play again | Still `FM-1_015`, and the voices survive a restart. |

If F2 stops part-way, some voices may be silent: run it again.

## Stage G: installing the identity a custom firmware reports

Felucca's update code, which Estampie inherits, doesn't compare the package's identity with its
own, so installing the identity it reports works: it's how a firmware that keeps one identity
across releases is updated (stage G passed on 2026-10-19). FM1Kit calls it
`sameIdentity` and asks to confirm it; `fm1probe` counts typing YES as confirming.

| Step | Command | What to look for |
|---|---|---|
| G1 | `swift run fm1probe identify` | An Estampie build, e.g. `FM-1_378001` (install one first if the FM-1 is on another firmware). |
| G2 | `swift run fm1probe install ESTAMPIE.fwsc --log g2.csv`, with a package of the same identity | `Kind: the identity already running`, then a normal install ending `Installed: … FM-1_378001`. If staging stalls instead, the firmware refuses its own identity after all. |

## Stage H: backing up open firmware, then V15 in one go

Two things on one trip through open firmware. `fm1probe backup` reads open firmware's 16
project slots, the project being edited and the sample bank through its project library. That
library can only read the project being edited, so the backup loads each slot in turn, then
puts the edited project back, unsaved changes included; it never saves a slot or writes the
sample bank. Then V15 goes back on in one go: stage E3 needed `--resume` because FM1Kit didn't
recognise the armed loader's `ota-FM1C_…` identity, which it now does (stage H passed on
2026-10-23). Start on V15.

| Step | Command | What to look for |
|---|---|---|
| H1 | `swift run fm1probe install .artifacts/tmp/fm1open-v12/FM-1_8000012.fwsc --log .artifacts/tmp/h1.csv` | A switch, ending `Installed: … FM-1_8000012`. |
| H2 | On the FM-1, change a project and save it to slot 2, then change its tempo without saving | Note the slot 2 name and the unsaved tempo. |
| H3 | `swift run fm1probe backup .artifacts/tmp/h3-sim --simulated` | A rehearsal: 0% to 100%, slot 1 `SIMULATED`, 4096 bytes of samples. |
| H4 | `swift run fm1probe backup .artifacts/tmp/h4-backup --log .artifacts/tmp/h4.csv`, then type `YES` | 0% to 100%, then the 16 slots with their names (slot 2 as saved) and the sample bank's size. The sample bank is up to 456 KB, read 64 bytes at a time, so this may take a minute. |
| H5 | Look at the FM-1 | The same project as before H4, still with the unsaved tempo. |
| H6 | Open `FM1-Open-V12-Workbench.html` in Chrome, and choose `slot-02.fm1` as a project file and `samples.fm1s` as a sample bank file (don't import or write them) | The workbench accepts both files. |
| H7 | `swift run fm1probe install .artifacts/tmp/fm1open-v12/FM-1_015.fwsc --log .artifacts/tmp/h7.csv` | `Open:` with build `426b7fa5…`, then `Loader answered as ota-FM1C_db1642b2b6fa5c2c; writing`, and `Installed: … FM-1_015` without `--resume`. |
| H8 | `swift run fm1probe restore-voices .artifacts/tmp/fm1open-v12/FM-1_015.fwsc`, then type `YES` | `Restored`, and factory voices in all four banks. |

If H4 stops part-way, the FM-1 may be showing another slot's project: load slot 2 again. Its
saved slots don't change. If H7 stops after staging, `install … --resume` finishes it, as in E3.

## Stage I: a full flash backup in download mode

`fm1probe download-mode` asks V15 to restart into the chip's USB download mode with a MIDI
message, and `fm1probe flash-backup` then reads the whole 1 MB of flash there with
m-bootloader's flash loader, which it uploads into the chip's RAM. Nothing is written to the
flash, and switching the FM-1 off and on leaves download mode. Reading needs root, to take the
FM-1 from macOS's disk driver, so build first and run the built tool with `sudo`. Start on V15.

| Step | Command | What to look for |
|---|---|---|
| I1 | `swift build`, then `swift run fm1probe flash-backup .artifacts/tmp/i1-sim --simulated` | A rehearsal: loader 1.2, chip key `0x980F`, two reads, then a `.bin` and `.json` saved. |
| I2 | `swift run fm1probe download-mode` | `The FM-1 is in download mode`. Its screen may freeze or go blank. If macOS offers to initialise or eject a disk, choose Ignore. |
| I3 | `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/i3-backup` | Loader 1.2, chip key `0x980F`, a 1 MB flash and a unit ID; reading 0% to 100%; `both reads and the chip's CRC-32 match`; `Bootloader: M-VAVE's` (`unreadable` would mean FM1Kit can't parse the stock one yet: note it); the files saved. macOS may ask once to let Terminal use a removable volume: allow it. |
| I4 | `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/i3-backup` again | The loader already running is reused, and a second pair of files with the same SHA-256. |
| I5 | Switch the FM-1 off and on, then `swift run fm1probe identify` | V15 starts as before: `FM-1_015`. |

If I3 stops with an access error, note the message: macOS's rules for taking a USB disk from its
driver are the part not yet tried. M-Flasher's backup of the same FM-1 should have the same
SHA-256, if you have one.

## Stage J: installing m-bootloader over USB-MIDI

`fm1probe install-bootloader` installs [m-bootloader](https://github.com/jvitkauskas/m-bootloader)
from its `fm1-uboot.fwsc` package, as M-VAVE's M-UPGRADE does: V15 stages the package like an
update and restarts, and the installer inside rewrites only the 16 KB boot area, shows
`INSTALLED` and restarts into V15. Start on V15, with m-bootloader 1.2's release files in
`.artifacts/tmp/m-bootloader-release/`.

Before J3, decide whether to take the risk: if the FM-1 loses power while the installer writes
the boot area (a second or two), it may not start, and only a USB_KEY dongle (a Raspberry Pi
Pico on the USB data lines) can recover it. Stage I's full backup means nothing else is lost; an
official V15 install rewrites the same area.

| Step | Command | What to look for |
|---|---|---|
| J1 | `swift run fm1probe inspect .artifacts/tmp/m-bootloader-release/fm1-uboot.fwsc` | `Installs: m-bootloader 1.2-22e2559 for fm1`, and its bootloader's SHA-256 `9e5ec0e3…`, the same as `fm1-uboot.boot`'s. |
| J2 | `swift run fm1probe install-bootloader .artifacts/tmp/m-bootloader-release/fm1-uboot.fwsc --simulated` | A rehearsal: staging, restarting, `back: FM-1_015`. |
| J3 | `swift run fm1probe install-bootloader .artifacts/tmp/m-bootloader-release/fm1-uboot.fwsc --log .artifacts/tmp/j3.csv`, then type `YES` | Staging, then the FM-1's screen: `FM-1 M-BOOTLOADER`, `INSTALLING`, then `INSTALLED` and `RESTARTING`; then `back: FM-1_015`. Note what the screen showed. |
| J4 | Switch the FM-1 off, then hold PLAY while switching it on | m-bootloader's menu, showing version `1.2-22e2559`; choose to boot the firmware, and V15 starts. |
| J5 | `swift run fm1probe identify` | `FM-1_015`, and the same serial number as before. |
| J6 | Switch the FM-1 off, then hold REC while switching it on; then `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/j6-backup` | m-bootloader's download mode, then `Bootloader: m-bootloader 1.2-22e2559`: the flash itself confirms the install. Switch it off and on afterwards. |

If J3 stops while staging, the FM-1 should still start V15 normally. The installer's screen
can also show `ALREADY INSTALLED`, or a failure. `NO FLASH`, `READ FAILED` and
`BOOT AREA UNKNOWN` come before it writes anything, so the FM-1 restarts into V15 with M-VAVE's
bootloader. `WRITE FAILED` means a sector of the boot area couldn't be written after three
tries, so the FM-1 may not start: note everything on the screen and report it.

## Stage K: writing in download mode

`fm1probe flash-install`, `flash-restore` and `flash-bootloader` write the flash in download
mode, whatever the firmware: each reads the flash and saves it to a folder first, shows the
4 KB sectors that would change, and writes only after you type YES. Every changed run is then
checked against the chip's CRC-32, and the FM-1's screen shows the progress. Start with
m-bootloader and V15 (as after stage J), with stage J6's backup in `.artifacts/tmp/j6-backup/`.

K3 and K4 leave the bootloader alone, so if anything goes wrong, holding REC while switching on
still starts download mode to restore a backup. K5 and K6 write the boot area: as in stage J,
losing power then can leave the FM-1 needing a USB_KEY dongle.

| Step | Command | What to look for |
|---|---|---|
| K1 | `swift build`, then `swift run fm1probe flash-install .artifacts/felucca-1.6.1.fwsc .artifacts/tmp/k1 --simulated .artifacts/tmp/j6-backup/fm1-20261023-212740.bin` | A rehearsal: `Installs FM-1_916 (0x04000–0x92FFF)`, 143 sectors, `Written and checked`. |
| K2 | Switch the FM-1 off, then hold REC while switching it on | m-bootloader's download mode: a blank screen. |
| K3 | `sudo .build/debug/fm1probe flash-install .artifacts/felucca-1.6.1.fwsc .artifacts/tmp/k-backups`, then type `YES` | The plan as in K1, a backup saved, the FM-1's screen showing `INSTALL FIRMWARE`, `WRITING`, a bar and then `DONE - VERIFIED`; `Written and checked`. Switch it off and on: Felucca starts, and `fm1probe identify` reports `FM-1_916`. |
| K4 | REC at power-on again, then `sudo .build/debug/fm1probe flash-restore .artifacts/tmp/j6-backup/fm1-20261023-212740.bin .artifacts/tmp/k-backups`, then `YES` | `The whole flash is restored; the boot area already matches`, with no sectors below `0x04000`. Switch off and on: V15 starts, and `identify` reports `FM-1_015`. |
| K5 | `swift run fm1probe download-mode` (or REC at power-on), then `sudo .build/debug/fm1probe flash-bootloader .artifacts/FM-1.fwsc .artifacts/tmp/k-backups`, then `YES` | `Installs M-VAVE's bootloader`, 4 sectors from `0x00000`. Switch off and on: V15 starts without m-bootloader's green screen, and holding PLAY doesn't open its menu. |
| K6 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-bootloader .artifacts/tmp/m-bootloader-release/fm1-uboot.boot .artifacts/tmp/k-backups`, then `YES` | `Installs m-bootloader 1.2-22e2559`. Switch off and on: the green screen, then V15; PLAY opens the menu. |
| K7 | REC at power-on, then `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/k7-backup` | `Bootloader: m-bootloader 1.2-22e2559`, `Firmware: V15 (FM-1_015), files OK`. The SHA-256 should be J6's `a5720057…`, unless V15 has saved settings since. |

If a write stops with `didn't read back as written`, don't switch the FM-1 off: run the same
command again, or restore the backup it saved, with another cable or port.

## Stage L: switching firmware over USB-MIDI with m-bootloader

Which firmwares take which packages while m-bootloader is installed. A firmware built on
Felucca's platform checks only packages that bring M-VAVE's update loader (V15 and open
firmware): their boot area must equal the FM-1's. Packages with Felucca's own loader (AMB-1,
DUB-1, Felucca, Estampie, LOF-1) aren't checked, and that loader writes only the application, so
m-bootloader stays. Open V12's package brings a boot area of its own, different from V15's, so
those firmwares should refuse it whatever the bootloader. Start on V15 with m-bootloader. If
anything goes wrong, hold REC while switching on and `flash-install` V15 or `flash-restore` a
backup.

| Step | Command | What to look for |
|---|---|---|
| L1 | `swift run fm1probe install .artifacts/dub-1.3.0.fwsc --log .artifacts/tmp/l1-dub.csv` | DUB-1 installs; the green screen still shows at power-on (m-bootloader kept). |
| L2 | `swift run fm1probe install .artifacts/amb-1.3.fwsc --log .artifacts/tmp/l2-amb.csv` | DUB-1 takes AMB-1 (no `CHECK HEAD` failure); green screen at power-on. |
| L3 | `swift run fm1probe install .artifacts/tmp/fm1open-v12/FM-1_8000012.fwsc --log .artifacts/tmp/l3-open.csv` | AMB-1 refuses Open V12: `FAILED` on screen, and fm1probe reports the bootloader mismatch. AMB-1 carries on. |
| L4 | `swift run fm1probe install .artifacts/estampie-0.1.fwsc --log .artifacts/tmp/l4-estampie.csv` | AMB-1 takes Estampie; green screen at power-on. |
| L5 | `swift run fm1probe install .artifacts/FM-1.fwsc --log .artifacts/tmp/l5-v15.csv` | Either Estampie refuses V15 with the bootloader mismatch (it shares Felucca's update code), or it takes it and M-VAVE's bootloader replaces m-bootloader (no green screen). |
| L6 | Hold REC while switching on, then `sudo .build/debug/fm1probe flash-install .artifacts/tmp/fm1open-v12/FM-1_8000012.fwsc .artifacts/tmp/l-backups`, then `YES` | Open V12 written in download mode, keeping m-bootloader: the green screen, then Open V12. (Skip if L5 installed V15: install m-bootloader again first.) |
| L7 | `swift run fm1probe install .artifacts/FM-1.fwsc --log .artifacts/tmp/l7-v15.csv` | Open V12 is armed and takes V15; M-VAVE's bootloader replaces m-bootloader (no green screen). `install-bootloader` then puts m-bootloader back, as in stage J. |

## Stage M: a firmware with Felucca's fixed update code, on m-bootloader

Charles Vestal's fix to the platform's update code (felucca-bsp `afd83ed`, in fm1-base from
`6c0b47e`) no longer needs the package's boot area to equal the FM-1's, only to be a bootable
FM-1 one. LOOM-8 0.8 is built on it. Start on V15 with m-bootloader.

| Step | Command | What to look for |
|---|---|---|
| M1 | `swift run fm1probe identify` | `FM-1_015`. |
| M2 | `swift run fm1probe install .artifacts/tmp/fixed-pkgs/charlesvestal_fm1-loom/loom-0.8.fwsc --log .artifacts/tmp/m2-loom.csv` | LOOM-8 installs; m-bootloader kept. |
| M3 | `swift run fm1probe identify` | `FM-1_10000800`. |
| M4 | `swift run fm1probe install ~/Downloads/FM-1/FM-1.fwsc --log .artifacts/tmp/m4-v15.csv` | LOOM-8 takes V15, where DUB-1 refused it; M-VAVE's bootloader replaces m-bootloader. |
| M5 | `swift run fm1probe install-bootloader .artifacts/tmp/m-bootloader-release/fm1-uboot.fwsc --log .artifacts/tmp/m5.csv` | m-bootloader back, as in stage J. |

## Stage N: m-bootloader's installer from other firmwares

The original check refuses any package whose update loader is neither M-VAVE's nor Felucca's.
m-bootloader's installer has no flash.bin, so it's refused even earlier (−3), straight after the
package header. The fixed check takes any well-made loader. `--from-any-firmware` lets
`install-bootloader` send the installer to a firmware other than V15. DUB-1 1.3.0 has Felucca
0.8-beta's update code, Felucca 1.6.1 its own, and ESTAMPIE (`6693d4a`) the fixed code. Start on
V15 with m-bootloader.

| Step | Command | What to look for |
|---|---|---|
| N1 | `swift run fm1probe install .artifacts/dub-1.3.0.fwsc --log .artifacts/tmp/n1.csv` | DUB-1 installs; m-bootloader kept. |
| N2 | `swift run fm1probe install-bootloader .artifacts/tmp/m-bootloader-release/fm1-uboot.fwsc --from-any-firmware --log .artifacts/tmp/n2.csv` | Refused after about 2 requests (the package header); fm1probe stops as stalled; DUB-1 carries on. Note the screen. |
| N3 | `swift run fm1probe install .artifacts/felucca-1.6.1.fwsc --log .artifacts/tmp/n3.csv` | Felucca 1.6.1 installs. |
| N4 | As N2, logging to `.artifacts/tmp/n4.csv` | Refused the same way. |
| N5 | `swift run fm1probe install ~/code/estampie/build/estampie.fwsc --log .artifacts/tmp/n5.csv` | ESTAMPIE installs. |
| N6 | As N2, logging to `.artifacts/tmp/n6.csv` | Taken: `INSTALLED` on the screen, back on `FM-1_378000`. |
| N7 | `swift run fm1probe install ~/Downloads/FM-1/FM-1.fwsc --log .artifacts/tmp/n7.csv` | ESTAMPIE takes V15; M-VAVE's bootloader replaces m-bootloader. |

## Stage O: M-VAVE's open firmware's boot area

Installing Open V12 or V14 with M-VAVE's loader writes Open's boot area, which differs from V15's
(V12's and V14's are byte for byte the same, so V12 stands in for both). A Felucca-based
firmware installed after it keeps that boot area. The original check should then refuse V15 but
take Open again, unless the firmware has Felucca 1.6.1's size check (Open V12's flash.bin is
0x6F000 bytes, not 0x93000). LOOM-8 0.8 has Charles Vestal's fix as released. Start where stage
N ends: V15 with M-VAVE's bootloader.

| Step | Command | What to look for |
|---|---|---|
| O1 | `swift run fm1probe install .artifacts/tmp/fm1open-v12/FM-1_8000012.fwsc --log .artifacts/tmp/o1.csv` | Open V12 installs (`FM-1_8000012`). |
| O2 | `swift run fm1probe install .artifacts/dub-1.3.0.fwsc --log .artifacts/tmp/o2.csv` | Open V12 takes DUB-1. |
| O3 | `swift run fm1probe install ~/Downloads/FM-1/FM-1.fwsc --log .artifacts/tmp/o3.csv` | DUB-1 refuses V15 after 4 requests (`CHECK HEAD`, `FAILED`). |
| O4 | `swift run fm1probe install .artifacts/tmp/fm1open-v12/FM-1_8000012.fwsc --log .artifacts/tmp/o4.csv` | DUB-1 takes Open V12: the boot areas match. |
| O5 | `swift run fm1probe install .artifacts/felucca-1.6.1.fwsc --log .artifacts/tmp/o5.csv` | Open V12 takes Felucca 1.6.1. |
| O6 | As O4, logging to `.artifacts/tmp/o6.csv` | Felucca refuses Open V12 after about 2 requests, before `CHECK HEAD` (−15, the size check). |
| O7 | As O3, logging to `.artifacts/tmp/o7.csv` | Felucca refuses V15 after 4 requests: no way off over USB. |
| O8 | `swift run fm1probe install .artifacts/tmp/fixed-pkgs/charlesvestal_fm1-loom/loom-0.8.fwsc --log .artifacts/tmp/o8.csv` | Felucca takes LOOM-8 (Felucca's loader). |
| O9 | As O4, logging to `.artifacts/tmp/o9.csv` | LOOM-8 takes Open V12: Open's bootloader passes the fixed check. |
| O10 | As O8, logging to `.artifacts/tmp/o10.csv` | Open V12 takes LOOM-8. |
| O11 | As O3, logging to `.artifacts/tmp/o11.csv` | LOOM-8 takes V15 over Open's boot area; M-VAVE's bootloader comes back. |
| O12 | `swift run fm1probe install-bootloader .artifacts/tmp/m-bootloader-release/fm1-uboot.fwsc --log .artifacts/tmp/o12.csv` | m-bootloader back on V15, where stage N started. |

## Stage P: a way out through a firmware with the fixed check

A firmware with the original check takes any package with Felucca's own loader, so it should
take a firmware with the fixed check, which then takes V15 or Open. That would be a way out over
USB-MIDI alone, from a phone too. MIDIMON 0.4 (ignis32/midimonitor_fm1, a MIDI monitor) is the
simplest such firmware: it has LOOM-8's fm1-base update code and loader, byte for byte. Felucca
1.6.1 is the hardest firmware to leave: it has the size check as well. P3 is trapped on
m-bootloader's boot area, and P7 on Open's. Start on V15 with m-bootloader: with M-VAVE's
bootloader, Felucca 1.6.1 takes V15 and P3 tests nothing.

| Step | Command | What to look for |
|---|---|---|
| P0 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/p-backups`; switch the FM-1 off and on | A backup to go back to. It must say `Bootloader: m-bootloader`; if it says M-VAVE's, do P9 first. |
| P1 | `swift run fm1probe identify` | `FM-1_015`. |
| P2 | `swift run fm1probe install .artifacts/felucca-1.6.1.fwsc --log .artifacts/tmp/p2.csv` | Felucca 1.6.1 installs; m-bootloader kept. |
| P3 | `swift run fm1probe install ~/Downloads/FM-1/FM-1.fwsc --log .artifacts/tmp/p3.csv` | Refused after 4 requests (`FAILED -5`): trapped. |
| P4 | `swift run fm1probe install .artifacts/tmp/hops/ignis32_midimonitor_fm1/midimon-0.4.fwsc --log .artifacts/tmp/p4.csv` | Felucca takes MIDIMON (`FM-1_88000400`). |
| P5 | `swift run fm1probe install .artifacts/tmp/fm1open-v12/FM-1_8000012.fwsc --log .artifacts/tmp/p5.csv` | MIDIMON takes Open V12 over m-bootloader. |
| P6 | As P2, logging to `.artifacts/tmp/p6.csv` | Open V12 takes Felucca 1.6.1. |
| P7 | As P4, logging to `.artifacts/tmp/p7.csv` | Felucca takes MIDIMON over Open's boot area. |
| P8 | As P3, logging to `.artifacts/tmp/p8.csv` | MIDIMON takes V15; M-VAVE's bootloader comes back. |
| P9 | `swift run fm1probe install-bootloader .artifacts/tmp/m-bootloader-release/fm1-uboot.fwsc --log .artifacts/tmp/p9.csv` | m-bootloader back on V15. |

## Stage Q: TransitFM1 over m-bootloader

TransitFM1 (Quixotic7) installs every package with a loader of its own and has no boot-area
compare, so it should take other firmwares over m-bootloader. It reports V15's identity
(`FM-1_015`) on purpose, so V15 over it needs `--reinstall-official`. Start on a firmware with
Felucca's original check, with m-bootloader.

| Step | Command | What to look for |
|---|---|---|
| Q0 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/q-backups`; switch the FM-1 off and on | `Bootloader: m-bootloader`. |
| Q1 | `swift run fm1probe install .artifacts/tmp/transit/transit-0.1.3.fwsc --log .artifacts/tmp/q1.csv` | TransitFM1 installs and reports `FM-1_015`. |
| Q2 | Hold PLAY while switching on | m-bootloader's menu: TransitFM1 kept it. |
| Q3 | `swift run fm1probe install ~/Downloads/FM-1/FM-1.fwsc --reinstall-official --log .artifacts/tmp/q3.csv` | TransitFM1 takes V15; M-VAVE's bootloader comes back. |

## Stage R: M-VAVE's V16

V16 (`FM-1_016`, 718,196 bytes, SHA-256 `d017fb65…`) has the same update loader as V15 but a
different boot area: 12,655 of its first 16,384 bytes differ from V15's. It has no `USR` part:
its voices come with the firmware, as the file `DX7.bin` (73,226 bytes, the size of V15's `USR`
part but a different set), and it keeps nothing at V15's voice banks, where its `SEQ64` and
`BTIF` regions are. Like Open in stage O, installing it with M-VAVE's loader should write its
boot area, and a Felucca-based firmware installed after it should keep that. A firmware with the
original check should then refuse V15, as Felucca does in O7, while MIDIMON 0.4 should take it,
as in P8. Nobody has tried V16 over anything but V15, nor anything over V16. V16 isn't licensed
for redistribution: download it from M-VAVE into `.artifacts/tmp/v16/`. V15 is the copy bundled
with FM-SWITCH, since M-VAVE's downloads page now serves V16. Start on V15 with M-VAVE's
bootloader.

| Step | Command | What to look for |
|---|---|---|
| R0 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/r-backups`; switch the FM-1 off and on | A backup to go back to, with `Bootloader: M-VAVE's`. |
| R1 | `swift run fm1probe identify` | `FM-1_015`. |
| R2 | `swift run fm1probe install .artifacts/tmp/v16/FM-1-v16.fwsc --log .artifacts/tmp/r2.csv` | V15 takes V16 (`FM-1_016`). Play presets from every bank and check the eight-voice mode: V16 should use its own voices, not V15's. |
| R3 | `swift run fm1probe install ../FM-SWITCH/App/Resources/Firmware/FM-1_015.fwsc --log .artifacts/tmp/r3.csv`, then `swift run fm1probe restore-voices ../FM-SWITCH/App/Resources/Firmware/FM-1_015.fwsc` | V16 takes V15 straight back. |
| R4 | As R2, logging to `.artifacts/tmp/r4.csv` | V16 again. |
| R5 | `swift run fm1probe install .artifacts/felucca-1.6.1.fwsc --log .artifacts/tmp/r5.csv` | V16 takes Felucca 1.6.1 (Felucca's loader). |
| R6 | As R3's install, logging to `.artifacts/tmp/r6.csv` | Felucca refuses V15 after 4 requests (`CHECK HEAD`, `FAILED`): V16's boot area was kept. If it takes V15, it wasn't. |
| R7 | `swift run fm1probe install .artifacts/tmp/hops/ignis32_midimonitor_fm1/midimon-0.4.fwsc --log .artifacts/tmp/r7.csv` | Felucca takes MIDIMON. |
| R8 | As R3, logging to `.artifacts/tmp/r8.csv` | MIDIMON takes V15 over V16's boot area; M-VAVE's V15 bootloader comes back. Restore the voices. |
| R9 | As R5, then as R2, logging to `.artifacts/tmp/r9.csv` | Felucca on V15's boot area refuses V16 after 4 requests. Then go back with R7 and R8. |
| R10 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-install .artifacts/tmp/v16/FM-1-v16.fwsc .artifacts/tmp/r-backups --erase-saved-data` | `Erases saved data (0xA9000–0xFBFFF)`. V16 starts fresh over erased data. Play presets from every bank: V16 carries its own voices (`DX7.bin`), so none should be silent. |
| R11 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-install ../FM-SWITCH/App/Resources/Firmware/FM-1_015.fwsc .artifacts/tmp/r-backups --erase-saved-data --with-bootloader` | V15 starts fresh, with its factory voices written by the same plan: play presets from all four banks without restoring voices. |

If anything goes wrong, `flash-restore` the R0 backup in download mode.

## Stage S: V16 over TransitFM1

V16's firmware image (`flash.bin`) is 0xA9000 bytes, against V15's 0x93000. TransitFM1 0.1.3
writes the next firmware with its own loader, which by its source refuses an image of any size but
V15's, so it should refuse V16 before writing anything. Nobody has tried it. TransitFM1 reports
V15's identity, so installing it over V15 needs `--reinstall-official`. Start on V15 with M-VAVE's
bootloader.

| Step | Command | What to look for |
|---|---|---|
| S0 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/s-backups`; switch the FM-1 off and on | A backup to go back to, with `Bootloader: M-VAVE's`. |
| S1 | `swift run fm1probe install .artifacts/tmp/transit/transit-0.1.3.fwsc --reinstall-official --log .artifacts/tmp/s1.csv` | V15 takes TransitFM1. The screen shows `TRANSIT` and "READY FOR THE NEXT FIRMWARE". |
| S2 | `swift run fm1probe install .artifacts/tmp/v16/FM-1-v16.fwsc --log .artifacts/tmp/s2.csv` | TransitFM1 refuses V16 before writing, and its screen says why. If it takes V16, play presets from every bank. |
| S3 | If S2 was refused: `swift run fm1probe install ../FM-SWITCH/App/Resources/Firmware/FM-1_015.fwsc --reinstall-official --log .artifacts/tmp/s3.csv` | TransitFM1 takes V15, as in Q3. If S2 took V16: R11's erasing `flash-install` of V15 instead, since V16 leaves V15 mono. |

If anything goes wrong, `flash-restore` the S0 backup in download mode.

## Stage T: V16 over another firmware's saved data

V16's voices come with the firmware (`DX7.bin`), so any install of V16 brings them, but its
saved-data regions (`SEQ64` and `BTIF` among them) overlap where V15 and other firmwares keep
theirs: V15's voice banks at `0xEA000`, which CLEANSWEEP also writes back. R9 and C11 only checked
that V16's voices play after Felucca's and CLEANSWEEP's data. This stage checks the rest of V16
after each, against a fresh V16 over erased data, to settle whether V16 ever needs the data
cleared first. Start on V15 with M-VAVE's bootloader.

At each **V16 check**: play presets from every bank; play an eight-note chord; open the sequencer
and look at a few patterns you never wrote (they should be empty, not noise); look through the
settings for anything odd; change one setting, switch off and on, and check V16 kept it; pair
Bluetooth MIDI if you use it.

| Step | Command | What to look for |
|---|---|---|
| T0 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/t-backups`; switch the FM-1 off and on | A backup to go back to, with `Bootloader: M-VAVE's`. |
| T1 | `swift run fm1probe install .artifacts/felucca-1.6.1.fwsc --log .artifacts/tmp/t1.csv`; play, change a setting and save a pattern | V15 takes Felucca, and Felucca has written saved data. |
| T2 | `swift run fm1probe install .artifacts/tmp/hops/ignis32_midimonitor_fm1/midimon-0.4.fwsc --log .artifacts/tmp/t2.csv` | Felucca takes MIDIMON. |
| T3 | `swift run fm1probe install .artifacts/tmp/v16/FM-1-v16.fwsc --log .artifacts/tmp/t3.csv`, then the V16 check | MIDIMON takes V16, and V16 passes the check over Felucca's data. |
| T4 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/t-backups`; switch the FM-1 off and on | A backup of V16 over Felucca's data, to compare with T7's. |
| T5 | `swift run fm1probe install ../cleansweep/build/cleansweep.fwsc --log .artifacts/tmp/t5.csv`; wait for "Done" | V16 takes CLEANSWEEP, and the reset runs to the end. |
| T6 | `swift run fm1probe install .artifacts/tmp/v16/FM-1-v16.fwsc --log .artifacts/tmp/t6.csv`, then the V16 check | CLEANSWEEP takes V16, and V16 passes the check over V15's data. |
| T7 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-install .artifacts/tmp/v16/FM-1-v16.fwsc .artifacts/tmp/t-backups --erase-saved-data --with-bootloader`, then the V16 check | A fresh V16 over erased data: the baseline. The plan saves the flash first, a backup of V16 over CLEANSWEEP's data. |
| T8 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/t-backups`; switch the FM-1 off and on | A backup of the fresh V16, to compare with T4's and T7's saved one. |
| T9 | As R11, saving to `.artifacts/tmp/t-backups` | Back to V15, polyphonic, with every bank. |

Report any difference between the three V16 checks. If anything goes wrong, `flash-restore` the T0
backup in download mode.

## Stage U: M-VAVE's open firmware and back

Open V14 (`FM-1_8000014`, 492,084 bytes, SHA-256 `7e7b6d26…`) is probably the firmware people try
most after the stock ones, and M-UPGRADE 3.11 can't find an FM-1 running it (fm1_open#20), so
FM1Kit's arming is the way back for most. Stage E went from Open V12 to V15 only with
`install --resume`, before the fix, and stage O tested boot areas, not saved data. Nobody has
tried V14 on this FM-1, V16 from Open, or Open from V16. Open keeps projects and samples in flash
(V14: VM at `0x73000`, about 446 KB of samples), across where V15's code and V16's saved data go.
Start on V15 with M-VAVE's bootloader, where stage T ends.

At each **Open check**: play a few sounds and a sample, save a project, switch off and on, and
check the project and samples are still there. The **V15 check** is R11's: every bank, chords,
not one note at a time. The **V16 check** is stage T's.

| Step | Command | What to look for |
|---|---|---|
| U0 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/u-backups`; switch the FM-1 off and on | A backup to go back to, with `Bootloader: M-VAVE's`. |
| U1 | `swift run fm1probe install .artifacts/tmp/fm1open-v14/FM-1_8000014.fwsc --log .artifacts/tmp/u1.csv`, then the Open check | V15 takes Open V14 (`FM-1_8000014`). |
| U2 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/u-backups`; switch the FM-1 off and on | A backup showing where Open saved its project. |
| U3 | `swift run fm1probe install ../FM-SWITCH/App/Resources/Firmware/FM-1_015.fwsc --log .artifacts/tmp/u3.csv`, then `swift run fm1probe restore-voices ../FM-SWITCH/App/Resources/Firmware/FM-1_015.fwsc` and the V15 check | An `Open:` line and arming, then V15 in one go, with no `--resume`. Note whether V15 is mono before you restore the voices, and after. |
| U4 | As U1, logging to `.artifacts/tmp/u4.csv`, then the Open check | V15 takes Open again. Note whether U1's project survived V15. |
| U5 | `swift run fm1probe install .artifacts/tmp/v16/FM-1-v16.fwsc --log .artifacts/tmp/u5.csv`, then the V16 check | Open takes V16, and V16 passes the check over Open's data. |
| U6 | As U1, logging to `.artifacts/tmp/u6.csv`, then the Open check | V16 takes Open, and Open's samples and sounds aren't noise from V16's data. |
| U7 | `swift run fm1probe install ../cleansweep/build/cleansweep.fwsc --log .artifacts/tmp/u7.csv`; wait for "Done" | Open takes CLEANSWEEP, and the reset runs to the end. |
| U8 | `swift run fm1probe install ../FM-SWITCH/App/Resources/Firmware/FM-1_015.fwsc --log .artifacts/tmp/u8.csv`, then the V15 check without restoring the voices | CLEANSWEEP takes V15, with its factory voices and chords. |

If a step fails, go back to V15 with R11's erasing `flash-install`, or `flash-restore` the U0
backup in download mode.

## Stage V: m-bootloader 2.1 and V16's boot area

V16's bootloader is larger than V15's, so its boot configuration starts at `0x3938`, not
`0x38D0`, and asks for 320 MHz, which m-bootloader 1.2 refuses with `BAD CONFIG`. FM1Kit now
installs m-bootloader after either bootloader, keeping the configuration where it is, refuses 1.2
over V16's, and puts M-VAVE's bootloader back with the package's whole boot area, as an official
update does. Nothing of this has run on hardware. m-bootloader 2.1 (`2.1-861e43d`, from its
release, in `.artifacts/tmp/mboot-v2.1/`) doesn't read the configuration; M-Flasher would cut it
to 96 bytes, but FM1Kit keeps it whole. Start on V15 with M-VAVE's bootloader, where stage U
ends.

| Step | Command | What to look for |
|---|---|---|
| V0 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/v-backups`; switch the FM-1 off and on | A backup to go back to, with `Bootloader: M-VAVE's` and `Flash: 0x856014`. |
| V1 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-bootloader .artifacts/tmp/mboot-v2.1/fm1-uboot.boot .artifacts/tmp/v-backups` | Installs `m-bootloader 2.1-861e43d`. V15 starts. Hold PLAY while switching on: the menu shows 2.1 and `Boot app` starts V15. Hold REC: download mode. |
| V2 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-bootloader ../FM-SWITCH/App/Resources/Firmware/FM-1_015.fwsc .artifacts/tmp/v-backups` | "with the package's boot configuration"; V15 starts with M-VAVE's bootloader. |
| V3 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-install .artifacts/tmp/v16/FM-1-v16.fwsc .artifacts/tmp/v-backups --with-bootloader --erase-saved-data` | V16 with its own boot area. |
| V4 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-bootloader .artifacts/tmp/m-bootloader-release/fm1-uboot.boot .artifacts/tmp/v-backups` | Refused: 1.2 "would stop at BAD CONFIG… Install m-bootloader 1.3 or newer. Nothing was written." |
| V5 | As V1 | m-bootloader 2.1 after V16's bootloader. V16 starts; the menu and download mode work, as in V1. |
| V6 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-bootloader .artifacts/tmp/v16/FM-1-v16.fwsc .artifacts/tmp/v-backups` | V16 starts with its own bootloader again. |
| V7 | As R11, saving to `.artifacts/tmp/v-backups` | Back to V15, polyphonic, with every bank. |

If anything goes wrong, `flash-restore` the V0 backup in download mode.

## Stage W: an install that ends without the loader asking to finish

FM-SWITCH installed AMB-1, which then started and played, but the app stayed on "installing"
and then failed. FM1Kit now also counts an install as done when the package's firmware answers
while the loader is quiet near the end of writing, or when the FM-1 goes away near the end and
comes back running firmware rather than its loader. A cut near the end still leaves the write to
resume. Start on V15, where stage V ends.

| Step | Command | What to look for |
|---|---|---|
| W1 | `swift run fm1probe install .artifacts/amb-1.3.fwsc --log .artifacts/tmp/w1-amb.csv` | "Now running" AMB-1's identity within about 10 s of the FM-1 restarting, not after a minute. Note whether the log ends with the finish request (`0x8FFFFFF8`). |
| W2 | `swift run fm1probe install ../FM-SWITCH/App/Resources/Firmware/FM-1_015.fwsc --log .artifacts/tmp/w2-v15.csv` | Back to V15, finished as promptly. |
| W3 | **Don't repeat this step as first written.** Pulling the cable at 97% of the first pass left the FM-1 dark (see the 2026-11-07 results): Felucca's loader writes in its *second* pass. Only pull the cable with a recovery route ready (m-bootloader installed, or a Transporter), and plug straight back in without switching off. | fm1probe stops with "disconnected… without switching it off"; `--resume` finishes the update. |

## Stage Y: the FM-1 Transporter from fm1probe

`fm1probe transporter` backs up, installs and restores through the FM-1 Transporter's data port,
without its web app. It starts m-bootloader's flash loader by default, which needs Transporter
firmware whose loader request takes an address and size, or jl-uboot-tool's `wl82loader.bin`
with `--loader`, which any Transporter firmware takes. The Transporter writes only
`0x4000`–`0x92FFF`, so an install that changes firmware leaves the old firmware's saved data,
and download mode clears it afterwards. Start on any firmware, with m-bootloader installed and a
Transporter wired to the FM-1 as in [RECOVERY.md](RECOVERY.md).

| Step | Command | What to look for |
|---|---|---|
| Y1 | `swift run fm1probe transporter check`, switching the FM-1 on when asked | The chip key (`0x980F`) and the flash chip. |
| Y2 | `swift run fm1probe transporter backup .artifacts/tmp/y-mflr` | A backup naming the bootloader and firmware. |
| Y3 | As Y2, saving to `.artifacts/tmp/y-wl82`, with `--loader wl82loader.bin` | The same SHA-256 as Y2's. |
| Y4 | `swift run fm1probe transporter install FM-1.fwsc .artifacts/tmp/y-install` | The flash saved first, the sectors it writes, then "Written and read back". Over another firmware, a warning about its saved data and an afterwards step. |
| Y5 | `swift run fm1probe transporter start` | The FM-1 leaves boot mode and starts V15. |
| Y6 | `swift run fm1probe restore-voices FM-1.fwsc`, then R11's V15 check | V15's voices. Note anything wrong left by the old firmware's saved data. |
| Y7 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-install FM-1.fwsc .artifacts/tmp/y-erase --erase-saved-data`, then the V15 check | V15 polyphonic, with every bank, over erased saved data. |
| Y8 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/y-clean` | A backup of the clean V15, to go back to. |
| Y9 | Hold REC while switching on, then `sudo .build/debug/fm1probe flash-restore` Y2's backup `.artifacts/tmp/y-restore` | The starting firmware again, with its saved data. |
| Y10 | As Y9 with Y8's backup | Back to the clean V15. |

If anything goes wrong, `transporter restore` Y2's backup.

## Stage Z: a firmware's resources

fm1-base firmwares keep samples in a resource region from `0x97000`. They take it over USB-MIDI
once running (`write-resources`), their update loader writes it from a package's part of type
101, and `flash-install` writes it in download mode where that flash is blank past any resources
already there. The Transporter never writes it. The files are WOODSHED's CORES builds in
`../woodshed/audition/cores/build/`: `cores-0.1.0.fwsc` has no resources part, `cores.fwsc`
(the current build) has one, and `cores-0.1.0-res.bin` and `cores-res.bin` hold the same
resources. Start on V15,
with m-bootloader installed and the Transporter to hand. CORES doesn't take `download-mode`, so
reach download mode from it by holding REC while switching on.

| Step | Command | What to look for |
|---|---|---|
| Z1 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/z-start` | A backup of V15 to come back to. Switch off and on. |
| Z2 | `swift run fm1probe install ../woodshed/audition/cores/build/cores-0.1.0.fwsc --log .artifacts/tmp/z2.csv` | CORES 0.1.0 running (`FM-1_745000100`). Note what it plays and shows without its resources. |
| Z3 | `swift run fm1probe write-resources ../woodshed/audition/cores/build/cores-0.1.0-res.bin --log .artifacts/tmp/z3.csv` | The YES prompt, progress, then "The resources are on the FM-1". Note the time and what the screen shows. CORES now plays its samples. |
| Z4 | Z3 again, logging to `z4.csv` | Done at once, with no progress steps: the firmware holds them already. |
| Z5 | `swift run fm1probe write-resources .artifacts/tmp/z5-other-res.bin`, a copy of `cores-0.1.0-res.bin` with its last byte changed and its CRC-32s made again (WOODSHED's own `woodshed-res.bin` is the same as CORES's) | "These resources belong to another build". The samples still play. |
| Z6 | Start CORES playing, then Z3 again | Done at once: a firmware holding its resources says so before it checks for playing. Z12 checks playing. |
| Z7 | Press STOP, then `swift run fm1probe install ../woodshed/audition/cores/build/cores.fwsc --log .artifacts/tmp/z7.csv` | The loader within a few seconds, then "Installed" with CORES running and its samples. The flash already holds the same resources, so its update loader reads their header and leaves them: the log's reads stop short of the resources part. |
| Z8 | Hold REC while switching on, then `sudo .build/debug/fm1probe flash-install ../woodshed/audition/cores/build/cores.fwsc .artifacts/tmp/z8` | Nothing to write: the same build and resources are there. Switch off and on. |
| Z9 | Hold REC while switching on, then `sudo .build/debug/fm1probe flash-restore` Z1's backup `.artifacts/tmp/z9` | V15 again, as Z1 saved it. |
| Z10 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-install ../woodshed/audition/cores/build/cores.fwsc .artifacts/tmp/z10` | "Writes its resources (0x97000–0xDAFFF)" among the sectors. After switching off and on, CORES plays its samples with no USB-MIDI step. If V15 left data there, it says to install again over USB-MIDI instead: note which. |
| Z11 | As Z9, back to V15, then `swift run fm1probe transporter install ../woodshed/audition/cores/build/cores.fwsc .artifacts/tmp/z11` and `swift run fm1probe transporter start` | The afterwards step saying its resources aren't written. CORES starts with "No piano bank". |
| Z12 | Start CORES playing, then `swift run fm1probe write-resources ../woodshed/audition/cores/build/cores-res.bin --log .artifacts/tmp/z12.csv` | "The FM-1 is playing. Press STOP" (code 10), with no glitch. Then stop the band with PLAY, let the notes die away, and run it again: written. Switch off and on for the samples. |
| Z13 | As Z9, back to V15, then `swift run fm1probe install ../woodshed/audition/cores/build/cores.fwsc --log .artifacts/tmp/z13.csv` | CORES with its samples straight away. Its update loader reads the whole package this time, to `0xDA700`, writing the resources; progress shows 100% while it does. |
| Z14 | As Z9 | Back to V15. |

If CORES doesn't start, hold REC while switching on and `flash-restore` Z1's backup; failing
that, `transporter restore` it.

## Stage AA: resources after an install, and Melodee's

After a USB-MIDI install of a package that carries fm1-base resources, FM1Kit now asks the new
firmware for them, as its update loader can leave them out. Download mode never writes Melodee's
sounds, which only its update loader writes. Start on V15 with m-bootloader 2.1 and the
Transporter to hand, with stage Z's CORES files, WOODSHED's CORES test builds (`e4bef65`) in
`../woodshed/app/build/audition/cores/`, and Melodee 1.5.1 and 1.6.1 packages from Melodee's
releases. Melodee refuses V15 over USB-MIDI while m-bootloader is installed, so go back
to V15 with `flash-restore`. Watch the output's styling throughout: section headings, bold labels,
dim progress and green when something finishes.

| Step | Command | What to look for |
|---|---|---|
| AA1 | `swift run fm1probe download-mode`, then `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/aa-start` | A backup of V15 to come back to. Switch off and on. |
| AA2 | `swift run fm1probe install ../woodshed/audition/cores/build/cores.fwsc --log .artifacts/tmp/aa2.csv` | As Z13: CORES plays its piano straight away. No "Firmware writing resources" step: the loader wrote them, so the firmware answers at once. |
| AA3 | Hold REC while switching on, then `sudo .build/debug/fm1probe flash-install ../woodshed/audition/cores/build/cores.fwsc .artifacts/tmp/aa3` | Nothing to write, with no "Writes its resources" line, and the firmware named `FM-1_74500`. Switch off and on. |
| AA4 | Hold REC while switching on, then `sudo .build/debug/fm1probe flash-restore` AA1's backup `.artifacts/tmp/aa4`; then `swift run fm1probe transporter install ../woodshed/audition/cores/build/cores.fwsc .artifacts/tmp/aa4-t` and `swift run fm1probe transporter start` | One afterwards step for the resources: over another firmware, installing again in download mode with `--erase-saved-data`, which writes them too. CORES starts with "No piano bank". |
| AA5 | `swift run fm1probe write-resources ../woodshed/audition/cores/build/cores.fwsc` | The resources read from the `.fwsc`, progress, then "The resources are on the FM-1". After switching off and on, CORES plays its piano. |
| AA6 | `swift run fm1probe install ../woodshed/app/build/audition/cores/cores-aa8-old.fwsc --log .artifacts/tmp/aa6.csv`, and let it start | WOODSHED's test build: at its first start it saves its settings at `0xDA000`, inside the resources, and objects at `0xDE000` and `0xDF000`. "Installed", with no "Firmware writing resources": the firmware checked its resources before saving over them, so it answers that it holds them. The piano plays until it's switched off; from its second start, "No piano bank". |
| AA7 | `swift run fm1probe install ../woodshed/audition/cores/build/cores.fwsc --log .artifacts/tmp/aa7.csv` | The loader's reads stop at about `0x96900`: it leaves the resources over saved data. CORES starts its band at once, so the firmware refuses them as playing (code 10): "Installed", a yellow warning and a Next step. Press STOP and run that step, logging to `aa7-w.csv`: written, and the piano plays. |
| AA8 | AA6 again, logging to `aa8.csv` | As AA6. The objects at `0xDE000` and `0xDF000` are still there from AA6. |
| AA9 | `swift run fm1probe install ../woodshed/app/build/audition/cores/cores-aa8-pool.fwsc --log .artifacts/tmp/aa9.csv`, then press STOP and `swift run fm1probe write-resources ../woodshed/app/build/audition/cores/cores-aa8-pool.fwsc --log .artifacts/tmp/aa9-w.csv` | The loader leaves the resources again, and the install refuses them as playing, as AA7. Stopped, `write-resources` gets code 21: "still moving its projects". This build's move into the store's pool never finishes, so it says so after every restart. |
| AA10 | AA7 again, logging to `aa10.csv` | As AA7. The objects at `0xDE000` and `0xDF000` stay until AA16. |
| AA11 | As AA4, back to V15, then `swift run fm1probe install melodee-1.5.1.fwsc --log .artifacts/tmp/aa11.csv`; save a preset bank | Melodee 1.5.1 (`FM-1_91051`), holding a saved preset. |
| AA12 | `swift run fm1probe install melodee-1.6.1.fwsc --log .artifacts/tmp/aa12.csv` | "Installed" (`FM-1_91061`). The FM-1 shows "Setup unfinished": its loader left the sounds while the old presets sat there. |
| AA13 | AA12 again, logging to `aa13.csv` | "Kind: the identity already running", a confirm, then "Installed". The factory sounds play, and the preset is still there. |
| AA14 | Hold REC while switching on, then `sudo .build/debug/fm1probe flash-install melodee-1.6.1.fwsc .artifacts/tmp/aa14` | The plan writes nothing for Melodee's sounds and says a normal install over USB-MIDI writes them. Switch off and on: the sounds still play. |
| AA15 | AA14 with `--erase-saved-data`, saving to `.artifacts/tmp/aa15`; type NO at the prompt | The plan says the erase clears Melodee's sounds and that installing over USB-MIDI puts them back. Nothing is written. Switch off and on. |
| AA16 | Hold REC while switching on, then `sudo .build/debug/fm1probe flash-restore` AA1's backup `.artifacts/tmp/aa16` | Back to V15. |

If AA7 or AA9's update loader writes the resources itself (its reads run to `0xDA700`), it
didn't find the saved settings: back up in download mode and look for `X0X0` at `0xDA000`.

If a firmware doesn't start, hold REC while switching on and `flash-restore` AA1's backup;
failing that, `transporter restore` it.

## Stage AB: m-bootloader 2.4 and backups through its MIDI mode

m-bootloader 2.4's installer is packed behind a small unpacker, which FM1Kit now reads, and its
MIDI mode (hold PLAY while switching on, choose MIDI MODE) answers reads of the whole flash.
`midi-backup` asks what's answering first and reads only from m-bootloader. Start on V15 with
2.4's release files in `.artifacts/tmp/mbl-v2.4/release` (check them against `SHA256SUMS`),
and keep everything in `.artifacts/tmp/mb/`.

| Step | Command | What to look for |
|---|---|---|
| AB1 | `.build/debug/fm1probe identify` | V15 (`FM-1_015`). |
| AB2 | Hold REC while switching on, then `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/mb/before` | A backup to come back to. Switch off and on. |
| AB3 | `.build/debug/fm1probe midi-backup .artifacts/tmp/mb/none --log .artifacts/tmp/mb/none.csv`, with V15 running | "No FM-1 in MIDI mode answers". The log holds only handshakes and V15's identity: no `0x23` or `0x24`, as stock firmware's command one bit from `0x23` erases a sector. |
| AB4 | `.build/debug/fm1probe install-bootloader .artifacts/tmp/mbl-v2.4/release/fm1-uboot.fwsc` | INSTALLED on screen, V15 back. Holding PLAY while switching on shows `2.4-395e6cc` and MIDI MODE. |
| AB5 | Hold REC while switching on, then `sudo .build/debug/fm1probe flash-backup .artifacts/tmp/mb/after`, and `diff` it with AB2's | m-bootloader 2.4-395e6cc; only the boot area differs, apart from V15's settings in VM. |
| AB6 | Choose MIDI MODE, then `.build/debug/fm1probe midi-backup .artifacts/tmp/mb/m1 --log .artifacts/tmp/mb/m1.csv` | m-bootloader 2.4's MIDI mode, chip key `0x980F`, 1024 KB, the unit ID; about 16–20 s, every 64 KB matching the chip's CRC-32; the same SHA-256 as AB5's backup. |
| AB7 | Choose MIDI MODE, then `.build/debug/fm1probe midi-backup .artifacts/tmp/mb/m2 --restart` | The same SHA-256, and V15 starts by itself. |
| AB8 | In MIDI mode, a backup stopped with Ctrl-C at about 30%, then another; then one with the cable pulled at about 30% | The second backup finishes without switching off and on. The pulled cable stops it with how far it got, saving nothing, and V15 starts after switching off and on. |

If a firmware doesn't start, hold REC while switching on and `flash-restore` AB2's backup.

## What to report

For each stage: the commands' output, the FM-1's firmware before and after, the host (Mac
model and macOS version, or iPhone model and iOS version) and the cable or adapter used.

## Results

### 2026-10-16: Mac15,6, macOS 26.6.2, FM-1 running Felucca 1.6.1 (`FM-1_916`)

- **Stage A: passed.**
  - The port is named `Felucca` and is marked `probe`.
  - `identify` answered 50 of 50, averaging 7 to 12 ms (2 to 81 ms).
  - `inspect` on the Felucca 1.6.1 package reports `FM-1_916`, as the device does.
  - No unprompted SysEx arrived during 30 s of playing and turning knobs.
  - `watch` saw every unplug, replug and power cycle. The port returns under 3 s after power-on.
- **Stage B: not possible on this firmware.** Holding OCT− at power-on (for 6 s the second time)
  made no difference: Felucca started normally and no loader port appeared.
- **Stage D1: passed.** The simulated rehearsal installed `FM-1_015` in 34.6 s.
- **Stage D2: passed.** `fm1probe install` took the FM-1 from Felucca 1.6.1 (`FM-1_916`) to
  official V15 (`FM-1_015`) in 34.7 s:
  - Staging: 4.2 s, 75 requests, with at most 121 ms between requests.
  - The loader answered as `ota-FM-1_015` (the incoming version, not `ota-FM-1_009` as in
    FM-1-RE's recording) on the first scan after the 3 s pause.
  - Writing: 24.4 s, 1167 requests, with at most 350 ms between requests. 1167 reads of at most
    512 bytes can't cover the 699,936-byte image, so the loader doesn't read all of it.
  - The firmware answered on the first scan after the 3 s restart pause.
  - Writing progress jumped from 0% to 80% within 14 requests and then stayed there until the
    end, so the loader doesn't read the image in order. Progress based on the furthest offset
    read is wrong for the real device.
- **Stage D3: passed.** After the install, `identify` reported `FM-1_015` (port name `FM-1`),
  answering in 1 ms. Holding OCT− while switching on did nothing on V15 either: the official
  firmware doesn't offer USB recovery mode.
- **Stage D4: passed.** Installing Felucca 1.6.1 over V15, the cable was pulled after 116 write
  requests. `install` stopped with "The update loader disconnected", and after replugging the
  loader answered as `ota-FM-1_900` on a port named `Felucca Update`, with a blank screen and
  the red light on. Staging took only 22 requests this time, against 75 for V15.
- **Stage D5: passed.** `install --resume` finished the update in 57.1 s, and the FM-1 reported
  `FM-1_916`. The log shows the loader making two passes over the image after a few header
  reads (`0x0`–`0x400`, then 32 bytes at `0x4400`):
  - first `0x400`–`0x93400` (1176 reads, 22.7 s);
  - then `0x4400`–`0x93400` again (1144 reads, 29.2 s), probably checking what it wrote.
  Progress reached 90% at the end of the first pass, then showed nothing during the second.
- **Logged installs (2026-10-16): V15 over Felucca, then Felucca over V15.** Each package
  seems to bring its own loader: it reported `ota-FM-1_015` for V15 and `ota-FM-1_900` for
  Felucca every time, and the two read differently. Both write the region `0x4400`–`0x93400`
  whatever the package's size; the rest of the image is read only while staging.
  - V15's loader: one pass, backwards from `0x93400` to `0x4400` (1144 reads, 21 s), then a
    few reads of 10 to 16 bytes from the header. Writing reads about 84% of the image.
  - Felucca's loader: forwards from `0x400` to `0x93400` (1176 reads), then forwards again
    from `0x4400` (1144 reads), 55 s in all. It did the same after the D5 resume.
  - So FM1Kit now measures writing as the share of the image read in any order, and reports
    the second pass as a separate checking step. Replaying the three logs through the new
    rules gives steady progress for both loaders, with checking only for Felucca's.
  - Reading the packages' containers (2026-10-17) explains the region: both packages' firmware
    image (`flash.bin`) runs from `0x400` to `0x93400`, and `0x4400` onwards is its application
    area, after a 16 KB boot area. V15's loader writes only the application area; Felucca's
    rewrites the boot area first. Progress now counts the application area, so replaying the
    logs takes both loaders' writing (and Felucca's checking) steadily to 100%.

### 2026-10-17: the same Mac and FM-1, with no pauses and the package checks

Two logged installs, V15 over Felucca 1.6.1 and then Felucca 1.6.1 over V15, with FM1Kit's
pauses removed (no delay before each reply, none after the upgrade commands), the container
checks, careful finish handling, and progress counted over the application area. Both
finished, and progress looked right throughout. Times run from typing YES to the new firmware
answering:

| | V15 over Felucca | Felucca over V15 |
|---|---|---|
| Staging | 1.3 s, 75 requests (was 4.2 s) | 0.3 s, 22 requests |
| Loader answered | `ota-FM-1_015` after 5.5 s | `ota-FM-1_900` after 5.5 s |
| Writing | 9.6 s, 1167 requests (was 24.4 s) | 27.7 s, 2323 requests over both passes |
| Longest gap between requests | 338 ms | 72 ms |
| Whole install | 20.3 s (was 34.7 s) | 37.2 s (was about 55 s) |

- Each log shows its loader reading every byte of the application area (`0x4400`–`0x93400`).
- Each half ended with a single finish request; no repeats arrived during the settle.
- The firmware answered with the new identity (`FM-1_015`, then `FM-1_916`) on the first
  scan after the restart.

### 2026-10-17: stage E, M-VAVE's open firmware

The same Mac and FM-1, starting from our own custom firmware Estampie (`FM-1_37801`).

- **Estampie → V15:** 20.8 s, as fast as the morning's installs.
- **E1: V15 → Open V12 passed** in 20.8 s. Staging took 47 requests; the stock loader answered
  as `ota-FM-1_015` and wrote Open V12's smaller application area in 900 requests.
- **E2 passed:** the FM-1 reported `FM-1_8000012` on a port named `FM1 Community`, and played,
  with sounds and sequencer tracks already set up.
- **E3: Open → V15 failed, then resumed.**
  - Open answered the capability query (build `426b7fa5…`, ready) and accepted arming.
  - Staging took 47 requests, and the loader appeared about 6 s later on `USB Composite Device`.
  - It reported `ota-FM1C_db1642b2b6fa5c2c`: `ota-FM1C_` and the first 16 hex digits of the build
    it was armed with (V15's SHA-256). FM1Kit only recognised loaders reporting digits after the
    underscore, so it gave up after 30 s with "The update loader didn't appear". The screen was
    blank and the FM-1 waited in the loader.
  - FM1Kit now reads that identity as an FM-1 update loader, and on an install checks the build
    it names. `install --resume` then wrote V15 in 14.5 s (1192 requests, rewriting the boot area
    backwards before the application area) and the FM-1 reported `FM-1_015`.
  - A full Open → V15 install in one go, with the fix, hasn't been tried yet.
- **E4: bank 4 wasn't restored.** On V15, voices 000–095 were factory sounds, but 096–127 (the
  fourth bank of 32) were odd: some from an early Baudgirl voice set, and at least 12 silent or
  making only a ringing noise. So V15 doesn't reset every bank an earlier firmware left behind,
  and FM1Kit needs a factory voice restore, as M-VAVE's updater does after installing V15.

### 2026-10-17: stage F, restoring V15's factory voices

The same Mac and FM-1, on V15 with the fourth voice bank still holding earlier firmwares' voices
(stage E4).

- **F1 and F2 passed.** `fm1probe restore-voices` restored the voices in 0.7 s: 4 erases and 32
  writes of 512 bytes, each acknowledged with 0, and the FM-1 reported `FM-1_015` before and
  after. Writes were acknowledged within 4 ms; the slowest acknowledgements (139 and 386 ms) were
  probably flash erases.
- **F3 passed.** All the voices sounded right afterwards, including 096–127.

### 2026-10-19: stage G, installing the identity a custom firmware reports

The same Mac and FM-1, starting on V15.

- **G1 passed.** Installing Estampie 0.1 (`FM-1_378001`) over V15 was a firmware switch, as
  expected: 37.3 s in all (staging 2.8 s, writing 10.5 s, checking 18.0 s), ending
  `Installed: the FM-1 is running FM-1_378001.`
- **G2 passed.** Installing the same package over `FM-1_378001` showed `Kind: the identity
  already running`, and Estampie staged it normally: 31.3 s in all (staging 3.2 s, writing
  10.5 s, checking 11.4 s), ending `Installed: the FM-1 is running FM-1_378001.` So Estampie,
  like Felucca, doesn't compare identities, and `sameIdentity` installs work.

### 2026-10-23: stage H, backing up open firmware, then V15 in one go

The same Mac and FM-1, starting on V15.

- **H1 passed.** Installing Open V12 over V15 was a firmware switch, and the FM-1 reported
  `FM-1_8000012` 22.4 s after the start.
- **H2:** a factory preset song was edited and saved to user slot 2 as `H2 TEST` at tempo 146,
  then its tempo was changed to 100 without saving.
- **H3 passed.** The rehearsal wrote the workspace, slot 1 (`SIMULATED`), 4096 bytes of samples
  and `backup.json`.
- **H4 passed** in 0.3 s. All 16 slots were read: slot 2 `H2 TEST`, the rest empty. The sample
  bank was empty, so there was no `samples.fm1s`. The saved workspace and `slot-02.fm1` differed
  in one byte only, the tempo: 100 against 146. Putting the workspace back reloaded slot 2 and
  wrote the unsaved workspace over it (64 writes), and the firmware accepted its CRC-32.
- **H5 passed.** The FM-1 still showed `H2 TEST` with the unsaved tempo of 100.
- **H6 passed.** M-VAVE's V12 workbench read `slot-02.fm1` as `H2 TEST`; it shows no further
  details. It also wrote it back to the FM-1, which accepted it, so the workbench can restore
  FM1Kit's project files. There was no sample bank to try.
- **H7 passed.** Installing V15 over Open V12 needed no `--resume`: the armed loader answered as
  `ota-FM1C_db1642b2b6fa5c2c`, and the FM-1 reported `FM-1_015` 24.3 s after the start.
- **H8 passed.** `restore-voices` restored V15's factory voices in 0.7 s.

Twice that day, a single `identify` soon after connecting or switching got no answer, on V15
and on open firmware, while repeats all answered within 2 ms. Installs retry the handshake, so
they weren't affected.

### 2026-10-23: stage I, a full flash backup in download mode

The same Mac and FM-1. The first runs were made on SikkenWorks' B1 drawbar organ firmware
(based on Felucca, reporting `FM-1_2147` on a port named `FM-1 ESTAMPIE`), which had been
installed with M-VAVE's updater; the rest on V15.

- **B1 refused every install** with its own update screen: `STAGE 9`, `RESULT -25`. B1 brings
  its own update code, which accepts only stock V15 (pinned by SHA-256) and its own app-only
  packages; −25 means it couldn't read the staged package back. It fails before writing
  anything, so the FM-1 still started B1. It was left by holding OCT− while switching it on,
  which starts the chip's download mode.
- **The first I3 failed** with `command 0xfb06: an invalid status block`. IOUSBHost reports a
  stalled pipe as `0xE0005000`, not the older `0xE000404F` FM1Kit looked for, so the status of
  each refused command was left unread and answered the next one. Fixed, and `--trace` added.
- **I3 passed on B1:** loader 1.2 at 96 MHz, chip key `0x980F`, flash `0x856014`, unit ID
  `4150353835313708`, both reads and the chip's CRC-32 matched in 3.1 s, `Bootloader: M-VAVE's`.
  M-Flasher 0.5.1's backup of the same flash nine minutes later, just before it wrote V15 back,
  had the same SHA-256 (`b6b8a8ab…`).
- **I2 passed on V15:** `download-mode` switched it with the MIDI message.
- **I3 passed on V15** in 3.2 s, SHA-256 `25091df3…`. **I4 passed** in 3.1 s with the same
  SHA-256.
- **I5 passed:** V15 started as before, `FM-1_015`, with the same serial number.

Firmwares that haven't been tried on a real FM-1 shouldn't be offered for installing: B1 can only
be left through download mode.

### 2026-10-23: stage J, installing m-bootloader over USB-MIDI

The same Mac and FM-1, starting on V15 with M-VAVE's bootloader.

- **J1 passed:** `Installs: m-bootloader 1.2-22e2559 for fm1`, bootloader SHA-256 `9e5ec0e3…`.
- **J2 passed:** the rehearsal was back on `FM-1_015` after 4.1 s.
- **J3 passed.** V15 read the 18 KB package in 37 requests of 512 bytes (fm1probe's `staging`
  figures count requests), asked to finish and restarted. The FM-1 showed m-bootloader's green
  start-up screen, then V15's home screen; `back: FM-1_015` 5.7 s after the start.
- **J4 passed:** holding PLAY opened m-bootloader's menu, showing `1.2-22e2559`, and V15 started
  from it.
- **J5 passed:** `FM-1_015`, with the same serial number.
- **J6 passed.** Holding REC started download mode with a blank screen, and the backup read
  `Bootloader: m-bootloader 1.2-22e2559` in 3.2 s.

Against stage I's V15 backup, the flash differed in three places: the boot area (14,104 bytes
between `0x20` and `0x38CF`); the staged installer, left in V15's empty staging area at
`0xE3000`–`0xE80AC`; and 50 bytes of V15's settings at `0x93000`, which V15 rewrote while
starting the update, after copying the sector to `0xE8000`. The firmware itself was untouched.

### 2026-10-25: stage K, writing in download mode

The same Mac and FM-1, with m-bootloader 1.2-22e2559. Before K3 the FM-1 held AMB-1
(<https://charlesvestal.github.io/fm1-amb/>), not V15 as K1's rehearsal assumed; the backup
describes it as `unknown, naming FM-1_015 and FM-1_7010300`.

- **K1 passed:** against J6's backup, `Installs FM-1_916 (0x04000–0x92FFF)`, 143 sectors, written
  and checked in 1.4 s.
- **K2 passed:** holding REC started download mode.
- **K3 passed.** The flash read in 2.5 s and the backup was saved. Only 125 sectors differed
  from what was installed (`0x04000`–`0x80FFF`, one run); the rest of Felucca's image already
  matched. Written and checked in 8.6 s. The FM-1's screen showed the progress and then
  `DONE - VERIFIED` and `125 SECTORS OK`, and Felucca started after switching off and on.
- **K4 passed.** Restoring J6's backup over Felucca wrote 152 sectors in three runs
  (`0x04000`–`0x93FFF`, `0xE0000`–`0xE1FFF`, `0xE3000`–`0xE8FFF`), none in the boot area, in
  10.3 s, and V15 started. The plan's note then said "the bootloader included" although the boot
  area matched; it now says the bootloader isn't written. The backup named Felucca only as
  `unknown, naming FM-1_015 and FM-1_916`, and AMB-1 as `FM-1_015 and FM-1_7010300`; both are
  now named.
- **K5 passed.** M-VAVE's bootloader from `FM-1.fwsc` replaced m-bootloader: 4 sectors
  (`0x00000`–`0x03FFF`), written and checked in 1.3 s. V15 then started without m-bootloader's
  green screen, and holding PLAY didn't open its menu.
- **K6 passed.** From M-VAVE's bootloader (download mode through V15), m-bootloader
  1.2-22e2559 went back in the same 4 sectors in 1.4 s, the FM-1's screen ending on
  `4 SECTORS OK`. The green screen and V15 followed.
- **K7 passed.** The final backup read `Bootloader: m-bootloader 1.2-22e2559` and
  `Firmware: V15 (FM-1_015), files OK`, with SHA-256 `a5720057…`: byte for byte J6's backup,
  after installing Felucca over AMB-1, restoring V15 and swapping the bootloader both ways.

### 2026-10-25: Felucca-platform firmwares refuse V15 over m-bootloader

The same Mac and FM-1. HYP-1, AMB-1 and DUB-1 share Felucca's update code, which installs M-VAVE's
package only after comparing its boot area with the FM-1's, 512 bytes at a time.

- With m-bootloader, HYP-1 (`FM-1_7010554`) refused V15 from FM-SWITCH on an iPhone: the screen
  showed `UPDATE`, `CHECK HEAD` and `FAILED`, and HYP-1 carried on. A download-mode restore
  brought the FM-1 back.
- With M-VAVE's bootloader back (`flash-bootloader`), DUB-1 1.3.0 (`FM-1_8010300`) took V15 in
  23.4 s. Its 75 staging requests read the package's header (`0x0`, `0x200`), the update loader's
  header (`0xA5F00`) and then the whole boot area (`0x400`–`0x43FF`) before the loader. Before
  the fix, FM1Kit took `FM-1_8010300` for M-VAVE's open firmware and stopped with
  `capabilityUnavailable`.
- After installing m-bootloader again over USB-MIDI (6.5 s) and DUB-1, V15 was refused after
  4 requests: the header, the loader's header and the first 512 bytes of the boot area (`0x400`),
  where m-bootloader's record differs. fm1probe stopped as stalled after 8.4 s, and DUB-1 carried
  on. FM1Kit now reports this as `bootloaderMismatch`.
- `flash-install .artifacts/FM-1.fwsc` in download mode then put V15 back in 8.8 s (143 sectors),
  keeping m-bootloader.

### 2026-10-25: stage L, switching firmware over USB-MIDI with m-bootloader

The same Mac and FM-1, starting on V15 with m-bootloader 1.2-22e2559 (installed again over
USB-MIDI). m-bootloader shows only a brief flash at power-on before starting the firmware.

- **L1 passed:** V15 took DUB-1 1.3.0 (`FM-1_8010300`) in 28.8 s; m-bootloader kept.
- **L2 passed:** DUB-1 took AMB-1 1.3 (`FM-1_7010300`) in 33.5 s, with no boot-area check:
  Felucca's own loader isn't checked, and it read the image a second time after writing (14 s).
  m-bootloader kept.
- **L3 passed:** AMB-1 refused Open V12 after 4 requests (`UPDATE`, `CHECK HEAD`, `FAILED`):
  the package header, the loader's header at `0x6F400` and the boot area's first block at
  `0x400`. fm1probe reported the bootloader mismatch.
- **L4 passed:** AMB-1 took Estampie 0.1 (`FM-1_378001`) in 38.7 s; m-bootloader kept.
- **L5:** Estampie refused V15 at the same point, after 4 requests, without showing anything on
  its screen: it shares Felucca's update code.
- **L6 passed:** Open V12 written in download mode with `--erase-settings` (120 sectors, 7.9 s),
  keeping m-bootloader; it started. The plan still warned about settings kept elsewhere, which
  it no longer does when they're erased.
- **L7 passed:** Open V12 was armed and took V15 in 20.7 s. M-VAVE's loader put M-VAVE's
  bootloader back: no flash at power-on.
- **L8 passed:** `install-bootloader` put m-bootloader back from V15 in 5.8 s.

So with m-bootloader, firmwares built on Felucca's platform (AMB-1, DUB-1, HYP-1, Estampie) take
each other's packages over USB-MIDI but refuse M-VAVE's (V15 and open firmware), whose boot area
must match the FM-1's. V15 and Open V12 took every package tried, and installing either of
M-VAVE's packages replaces the boot area, m-bootloader included.

### 2026-10-26: stage M, a firmware with Felucca's fixed update code, on m-bootloader

The same Mac and FM-1, starting on V15 with m-bootloader 1.2-22e2559.

- **M1 passed:** `FM-1_015`.
- **M2 passed:** V15 took LOOM-8 0.8 (`FM-1_10000800`) in about 39 s; m-bootloader kept. LOOM-8's
  USB-MIDI port is named `FM-1 ESTAMPIE`.
- **M3 passed:** `FM-1_10000800`.
- **M4 passed:** LOOM-8 took V15 in 20.8 s (staging 3.5 s, 73 requests; writing 11.2 s). After
  the package header and the loader's header at `0xA5F00`, it read 64 bytes at `0x400` (the boot
  area's headers) and then the bootloader from `0x4A0`, checking it's bootable rather than
  comparing it: DUB-1 stopped at its first read of `0x400`. M-VAVE's loader put M-VAVE's
  bootloader back.
- **M5 passed:** `install-bootloader` put m-bootloader back from V15 in about 9 s (logged to
  `m6.csv`; `m5.csv` is from a first attempt that logged nothing).

So firmwares built on the fixed update code take V15 over USB-MIDI with m-bootloader installed.
Their code holds the fixed check's text `AC79BLID`; firmwares with the old check don't.

### 2026-10-27: stage O, M-VAVE's open firmware's boot area

The same Mac and FM-1, starting on Melodee (`FM-1_91060`, built on Felucca's platform) with
m-bootloader 1.2-22e2559. Stage N hasn't been run yet.

- **Melodee refused V15** after 4 requests (`0x0`, `0x200`, the loader's header at `0xA5F00`,
  `0x400`), as DUB-1 did: one more firmware with the original check.
- **V15 in download mode:** `flash-install` wrote it in 9.9 s (143 sectors), keeping m-bootloader.
  The backup before it named the firmware unknown, "naming FM-1_015 and FM-1_91060": Melodee's
  code holds V15's identity text as well as its own.
- **O0 passed:** `FM-1_015`.
- **O1 passed:** V15 took Open V12 in 18.0 s. M-VAVE's loader wrote Open's boot area over
  m-bootloader.
- **O2 passed:** Open V12 took DUB-1 1.3.0 in 27.6 s.
- **O3 passed:** DUB-1 refused V15 after the same 4 requests: Open's boot area traps it as
  m-bootloader does. fm1probe reported `bootloaderMismatch`, whose text names only m-bootloader.
- **O4 passed:** DUB-1 took Open V12 in 18.1 s (staging read the whole boot area, 75 requests):
  the boot areas match, and Felucca 0.8-beta's code has no size check.
- **O5 passed:** Open V12 took Felucca 1.6.1 (`FM-1_916`) in 37.4 s.
- **O6 passed:** Felucca refused Open V12 after 2 requests (`0x0`, `0x200`), showing `FAILED -15`
  briefly: the size check, as Open V12's flash.bin is 0x6F000 bytes. fm1probe reported
  `stalled(.staging)`, whose advice (try again, recovery mode) doesn't fit.
- **O7 passed:** Felucca refused V15 after 4 requests, showing `FAILED -5`. After Open, a
  firmware with Felucca 1.6.1's code has no way off over USB-MIDI but another Felucca-platform
  firmware.
- **O8 passed:** Felucca took LOOM-8 0.8 in 37.8 s.
- **O9 passed:** LOOM-8 took Open V12 in 18.1 s: Open's bootloader passes the fixed check.
- **O10 passed:** Open V12 took LOOM-8 in 35.3 s.
- **O11 passed:** LOOM-8 took V15 over Open's boot area in 21.5 s; M-VAVE's loader put M-VAVE's
  bootloader back.
- **O12 passed:** `install-bootloader` put m-bootloader back from V15 in 5.7 s.

So Open V12's boot area (V14's is the same) traps firmwares with the original check much as
m-bootloader does: they refuse V15. Copies before Felucca 1.6.1 still take Open again, and Open
takes V15; copies of 1.6.1 refuse Open too. The fixed check takes both.

### 2026-10-27: stage N, m-bootloader's installer from other firmwares

The same Mac and FM-1, starting on V15 with m-bootloader 1.2-22e2559, with FM1Kit 0.4.4's
`install-bootloader --from-any-firmware`.

- **N1 passed:** V15 took DUB-1 1.3.0 in 26.5 s; m-bootloader kept.
- **N2 passed:** DUB-1 refused the installer after 2 requests (`0x0`, `0x200`, the package header)
  and carried on. This run's fm1probe was built part-way through the 0.4.4 changes, so it reported
  a stalled install rather than `packageRefused`.
- **N3 passed:** DUB-1 took Felucca 1.6.1 in 38.0 s.
- **N4 passed:** Felucca refused the installer after the same 2 requests, with nothing on its
  screen; fm1probe reported `packageRefused`.
- **N5 passed:** Felucca took ESTAMPIE (`FM-1_378000`, a development build of `6693d4a`, the
  code released as 0.3.7) in 32.7 s.
- **N6 passed:** ESTAMPIE took the installer (about 30 staging requests) and restarted into it.
  The installer showed `ALREADY INSTALLED`, as m-bootloader 1.2 was there already, and the FM-1
  came back on ESTAMPIE after 8.9 s.
- **N7 passed:** ESTAMPIE took V15 over m-bootloader in 18.0 s; M-VAVE's loader put M-VAVE's
  bootloader back.
- **N8 passed:** `install-bootloader` put m-bootloader back from V15 in 5.7 s.

So firmwares with Felucca's original update check refuse m-bootloader's installer straight after
its header (Felucca 0.8-beta's code and 1.6.1's alike), and one with the updated check takes it.

### 2026-10-28: stage P, a way out through a firmware with the fixed check

The same Mac and FM-1, starting on V15. The P0 backup (`fm1-20261028-103036.bin`) showed
M-VAVE's bootloader, not m-bootloader (V15 had been installed again after stage N), so the
first run tested nothing:

- **P2 passed:** V15 took Felucca 1.6.1 in 37.7 s.
- **P3 took V15:** with M-VAVE's bootloader, Felucca's original check passes. The loader
  (`ota-FM-1_015`) sent its identity unasked part-way through writing (139 requests, about
  0x84400), and FM1Kit stopped with "The update loader disconnected". The longest gap between
  requests was 206 ms, and nothing like it has happened before. `install --resume` wrote V15 in
  13.7 s.
- `install-bootloader` put m-bootloader back in 5.7 s; P1 showed `FM-1_015`.

Then, with m-bootloader 1.2-22e2559:

- **P2 passed:** V15 took Felucca 1.6.1 in 39.6 s.
- **P3 passed:** Felucca refused V15 after 4 requests; fm1probe reported `bootloaderMismatch`.
- **P4 passed:** Felucca took MIDIMON 0.4 (`FM-1_88000400`) in 35.3 s.
- **P5 passed:** MIDIMON took Open V12 over m-bootloader in 16.6 s.
- **P6 passed:** Open V12 took Felucca 1.6.1 in 37.4 s.
- **P7 passed:** Felucca took MIDIMON over Open's boot area in 37.5 s.
- **P8 passed:** MIDIMON took V15 in 21.9 s (1192 requests, the boot area included); M-VAVE's
  loader put M-VAVE's bootloader back.
- **P9 passed:** `install-bootloader` put m-bootloader back from V15 in 6.4 s.

So a firmware with Felucca's original check, even Felucca 1.6.1 on m-bootloader's or Open's boot
area, takes MIDIMON, and MIDIMON takes V15 or Open. That is a way out over USB-MIDI alone, with
two installs.

### 2026-10-28: stage Q, TransitFM1 over m-bootloader

The same Mac and FM-1, starting on Melodee 1.5.0 (`FM-1_91051`) with m-bootloader 1.2-22e2559
(Q0 backup `fm1-20261028-222626.bin`).

- **Q1 passed:** Melodee took TransitFM1 0.1.3 in 26.6 s. Its loader answered as
  `ota-FM-1_900` and read the boot area and the application area, as Felucca's loader does.
- **V15 over TransitFM1 couldn't start:** TransitFM1 reports `FM-1_015`, so FM1Kit took it for
  V15 and refused a reinstall. `--reinstall-official` was added for this.
- **TransitFM1 took MIDIMON 0.4** (`FM-1_88000400`) in 23.4 s, through its own loader
  (`ota-FM-1_900`, 1180 requests), and **MIDIMON took V15** in 18.7 s.
- The PLAY menu was checked only after V15, which puts M-VAVE's bootloader back, so it wasn't
  seen whether m-bootloader was still there under TransitFM1. Felucca's loader, which read the
  flash the same way, kept it in stages L to P.

Then again, from V15 (logs `v1.csv` to `v5.csv`):

- `install-bootloader` put m-bootloader back in 5.4 s, and V15 took Felucca 1.6.1 in 37.4 s.
- **Q1 passed:** Felucca took TransitFM1 in 25.1 s.
- **Q2 passed:** m-bootloader's PLAY menu opened under TransitFM1, so it kept m-bootloader.
- Without `--reinstall-official`, fm1probe refused V15 as a reinstall, as it should.
- **Q3 passed:** with `--reinstall-official`, TransitFM1 took V15 in 27.6 s. It wrote V15 with its
  own loader (`ota-FM-1_900`, 1180 requests, reading the flash as in Q1), not V15's
  (`ota-FM-1_015`), so this V15 install probably kept m-bootloader too, unlike M-VAVE's loader.
- V15 and TransitFM1 answer the identity query with the same bytes, so FM1Kit can't tell them
  apart: the person has to say which is running.

So TransitFM1 takes V15 and other firmwares over m-bootloader, and keeps it.

### 2026-11-02: stage R, M-VAVE's V16

The same Mac and FM-1, starting on Melodee 1.5.1 (`FM-1_91051`) with m-bootloader 1.2-22e2559
(R0 backup `fm1-20261101-160748.bin`). Melodee took MIDIMON 0.4 in 37.5 s and MIDIMON took V15
in 18.9 s, which put M-VAVE's V15 bootloader back; R1 showed `FM-1_015`.

- **R2 passed:** V15 took V16 in 21.1 s (`ota-FM-1_015`, 1372 requests). Every bank plays, and V16
  has new screens and overlays. The eight-voice mode wasn't checked.
- **R3 passed, with a fault:** V16 took V15 in 20.7 s. Its loader answered as `ota-FM-1_016`,
  though both packages bring the same loader, but its requests matched V15's own loader's
  exactly, and a backup showed V15's boot area byte for byte, so V16's update code writes the
  package's boot area. Straight after, V15's voices were broken; `restore-voices` fixed them,
  but **V15 played one note at a time**.
- **The mono, isolated in download mode:** V16 writes outside the regions it declares, into V15's
  `USR` region past the voice banks (`0xF2000`–`0xFBFFF`). Restoring the mono backup with that
  part set to V15's factory data, or with only `0xFA000`–`0xFBFFF` set, made it polyphonic;
  restoring the mono backup itself made it mono again; leaving the part blank kept it mono. The
  cause is V15's live settings record at `0xFBD80`–`0xFBE09` (zeros in the factory data): in the
  mono state `0xFBD83`–`0xFBD84` and `0xFBDF4`–`0xFBDF5` read `FFFF`, probably a mono flag for
  each track. V15 keeps those values when the rest is blank. V15's voice commands acknowledged
  writes to all 18 banks of the region but stored nothing past the four voice banks, and V15's
  own MONO and POLY keys couldn't clear it (MONO flashes in EDIT; POLY does nothing). An
  erasing `flash-install` of V15 fixed it each time.
- **R4 passed:** V15 took V16 again in 21.6 s; V16 plays polyphonically.
- **R5 passed:** V16 took Felucca 1.6.1 in 38.0 s (`ota-FM-1_900`); Felucca plays fine.
- **R6 passed:** Felucca refused V15 after 4 requests (`bootloaderMismatch`): V16's boot area was
  kept under Felucca.
- **R7 passed:** Felucca took MIDIMON in 35.6 s.
- **R8 passed, with the same fault:** MIDIMON took V15 in 20.8 s (`ota-FM-1_015`), and a backup
  showed V15's boot area again. Before `restore-voices` there was no voice name (`001 c`) and a
  rising whine; after it, `PIANO 1` was back, but V15 played one note at a time, with the same
  settings record.
- **R9 passed, differently from expected:** V15 took Felucca in 37.3 s, and Felucca refused V16
  after only 2 requests, at the header (`packageRefused`), as it refuses open firmware: probably
  Felucca 1.6.1's size check, so it refuses V16 whichever bootloader the FM-1 has. Then Felucca
  took MIDIMON in 37.0 s and **MIDIMON took V16** in 22.2 s (`ota-FM-1_015`): a firmware with the
  fixed check takes V16. V16 played its own voices (`PIANO 3` first). It had erased
  `0xEA000`–`0xEBFFF` (in its `SEQ64`), V15's first voice banks, but left the settings record.
- **R10 passed:** an erasing `flash-install` of V16 wrote 2 sectors; it erased only what V15 and
  V16 declared, `0xBA000`–`0xECFFF`, leaving V15's old record. `erasingSavedData` now erases
  everything up to `0xFBFFF` instead.
- **R11 passed:** an erasing `flash-install` of V15 with its bootloader wrote 183 sectors in
  10.5 s; V15 is polyphonic, with every bank, without restoring the voices.

So V16 installs and leaves cleanly over USB-MIDI in both directions, with M-VAVE's loader writing
each firmware's boot area, but V15 installed after V16, by any route over USB-MIDI, plays one note
at a time until it's installed fresh in download mode. Felucca 1.6.1 refuses V16 outright and
V15 over V16's boot area; MIDIMON 0.4 takes both.

### 2026-11-03: stage S, V16 over TransitFM1

The same Mac and FM-1, starting on V15 with M-VAVE's bootloader.

- **S0 passed:** a flash backup read twice, matching, showed V15 (`FM-1_015`) with M-VAVE's
  bootloader.
- **S1 passed:** V15 took TransitFM1 0.1.3 with `--reinstall-official` in 27.5 s, through
  TransitFM1's own loader (`ota-FM-1_900`, 1180 requests). The screen showed `TRANSIT` and "READY
  FOR THE NEXT FIRMWARE".
- **S2 passed:** TransitFM1 refused V16 after 2 requests, at the header (`packageRefused`), with
  nothing written. Its screen showed only "UPDATE FAILED"; after switching off and on it was back
  on its ready screen.
- **S3 passed:** TransitFM1 took V15 with `--reinstall-official` in 27.6 s (`ota-FM-1_900`). V15
  played polyphonically with `PIANO 1`, without restoring the voices: TransitFM1 stores nothing
  and V16 never ran, so V15's voices and settings were as before.

So TransitFM1 refuses V16, as its code refuses any firmware image of a size other than V15's
(V16's is 0xA9000 bytes, V15's 0x93000). From TransitFM1, V16 needs MIDIMON 0.4 or LOOM-8 first,
as from Felucca 1.6.1.

### 2026-11-07: stages X (`--wait`), T, U, V and W

The same Mac and FM-1 (flash `0x856014`), starting on Aisling (`FM-1_353000501`, a DUB-1
build), taken to V15 over USB-MIDI first.

- **X1 passed:** `flash-backup --wait 60` caught the FM-1 the moment `download-mode` put it
  there and read it (this was also T0). Its "Read the flash twice in 20.5 s" counted the wait;
  fm1probe now times from the catch.
- **X2 passed:** `--wait 5` with nothing in download mode stopped after 5 s, "Nothing was written".
- **T1–T2 passed:** V15 took Felucca 1.6.1 (presets saved in it), Felucca took MIDIMON 0.4.
- **T3:** MIDIMON took V16 in 22.5 s. **V16 played V15's voices (`PIANO 1` first), not its own
  (`PIANO 3`).** All banks and chords worked; unused patterns were empty; a saved pattern survived
  a restart. Settings changed without SAVE → ALL were lost, which is how V16 works (T6 and T7
  kept them after SAVE → ALL), so that wasn't a fault.
- **T4:** the backup shows V16's voice store (records starting `D7R2` from `0xED000`) built from
  V15-format banks: five records, `PIANO 1`, `GUITAR 1`, `BRASS 1`… In stage R (V16 over MIDIMON
  without Felucca's presets) it held one record and V16 used its own `DX7.bin` voices.
- **T5–T6 passed:** V16 took CLEANSWEEP (`e2abd87`), and CLEANSWEEP took V16, which then had **its
  own voices**, kept settings and patterns after SAVE → ALL. The screen went black for about 10 s
  between CLEANSWEEP's staging and V16's loader answering (filed for CLEANSWEEP as h3k6; its
  next build shows its install screen throughout, seen in U7).
- **T7–T8 passed:** a fresh V16 over erased data (27 sectors) had its own voices and kept
  settings and patterns after SAVE → ALL.
- **T9 passed:** V15 with its bootloader over erased data, polyphonic, every bank.
- **U0–U2 passed:** V15 took Open V14 in 17.1 s; Open kept a saved project across a restart.
  Open saves at `0x73000`–`0x7CFFF` and `0x8C000`, inside V15's image, and also changed
  `0xFE000`, above the area FM1Kit's erase covers.
- **U3 passed:** Open was already `ready`; its armed loader (`ota-FM1C_db1642b2b6fa5c2c`) took V15
  in one go (19.1 s). V15 was polyphonic with `PIANO 1` before restoring the voices.
- **U4:** V15 took Open again; U1's project was gone, as V15's image overwrites where Open keeps it.
- **U5:** Open took V16 (21.7 s); **V16 again took V15's voices** (`PIANO 1`), with settings and
  patterns kept after SAVE → ALL. Before it, `0xE4000`–`0xE9FFF` held an earlier update's staged
  loader and a record starting `55 AA AA 55`; after a clean V15 install that area is blank.
- **U6–U8 passed:** V16 took Open (`ota-FM-1_016`), Open took CLEANSWEEP, CLEANSWEEP took V15
  (polyphonic, `PIANO 1`, every bank, without restoring the voices).
- **U9 (added):** V15 took V16 directly, as M-UPGRADE does: **V16 kept V15's voices** (`PIANO 1`).
  So V16 keeps the voices it finds after V15, Felucca or Open, and has its own only over
  CLEANSWEEP's data or erased flash.
- **V0–V7 passed:** m-bootloader 2.1 installed over V15's and V16's boot areas with each
  configuration kept; its menu and REC download mode worked on both. M-VAVE's bootloader went back
  from the V15 and V16 packages with their boot configurations. 1.2 over V16's was refused:
  "would stop at BAD CONFIG… Install m-bootloader 1.3 or newer. Nothing was written."
- **W1–W2 passed:** AMB-1 1.3's loader **did** ask to finish (`Writing finished` at the end of
  both passes), and the FM-1 reported AMB-1 3.5 s later; back to V15 likewise. The quiet-loader
  check never ran.
- **W3 failed, and the FM-1 was left dark.** The cable was pulled at the end of the first pass
  (1179 reads) and 16 reads into the second. The logs of W1 and T1 show the first pass has no
  pauses and the second a 60 ms pause every 4 KB (142 of them): **Felucca's loader checks the
  package in its first pass and erases and writes in its second**, which FM1Kit had called
  "checking". The loader stayed up on the battery and answered again when the cable went back in
  (12 s later), but FM1Kit stopped with "disconnected… it stays in update mode until one
  finishes". With the screen dark and nothing happening, the FM-1 was then switched off and on,
  which is what anyone would try; `--resume` found nothing. AMB-1's loader (felucca-bsp
  `6b087c2`, through fm1-base `15dff6d`) would have waited as long as it was on, but it clears
  its RAM record when it starts and the chip's start-up code doesn't start it from the flash
  record on a cold boot, so the power cycle ran a firmware that was AMB-1 up to `0x5FFF` and V15
  after it. After that the FM-1 showed nothing on USB at all (no MIDI,
  no download mode, with `--wait 120` across several power cycles, with OCT− held, or with a
  different cable), nor on 2026-11-08 with OCT−, OCT+ and HOME held at or after power-on, OCT+,
  HOME, REC or REC with OCT− (`--wait 300`); the charging LED was lit. M-VAVE's bootloader was
  intact (Felucca's loader
  never writes `0x0000`–`0x3FFF`). The way back is the FM-1 Transporter (an RP2040 on D+/D−).

Changed in FM1Kit after W3: fm1probe and FM1Kit's errors say the screen stays dark and not to
switch the FM-1 off, rather than that the loader waits until an update finishes; the second pass
is no longer called checking (`InstallProgress` reports it as installing); and only the pass
under way counts as nearly written. Carrying on by itself when the loader answers again after a
lost connection is held back until it can be tried on an FM-1 with a recovery route.

### 2026-11-11: the FM-1 left dark by W3, through the Transporter's web app

The FM-1 from W3, which showed nothing on USB, was backed up through a Raspberry Pi Debug Probe
running the Transporter's v0.1.0 firmware and its web app with `wl82loader.bin`. V15 was written
and checked, and it started again. [RECOVERY.md](RECOVERY.md) follows what worked.

### 2026-11-13: stage Y, the FM-1 Transporter from fm1probe

The same FM-1 (flash `0x856014`), starting on Jiant FM (reporting `FM-1_909`) with m-bootloader
2.1, and the Debug Probe running Transporter firmware whose loader request takes an address and
size. fm1probe started m-bootloader's flash loader 1.3.

- **Y1–Y3 passed:** chip key `0x980F`, flash `0x856014`. Backups with m-bootloader's loader and
  with `wl82loader.bin` were identical (SHA-256 `ffcb52af…`).
- **Y4–Y5 passed:** 143 sectors (`0x04000`–`0x92FFF`) written and read back in 22.6 s; the FM-1
  started V15.
- **Y6:** V15's sounds were scrambled before the voices were restored, and after restoring them
  notes slid into each other (portamento). The backups showed Jiant FM's bytes in V15's settings
  record at `0xFBD80`, above what the Transporter writes. FM1Kit's Transporter plans now warn
  about this when the firmware changes, and say to install again in download mode, erasing saved
  data.
- **Y7–Y8 passed:** the erasing `flash-install` wrote 21 sectors in 1.8 s; V15 played normally.
  The clean V15 backup's SHA-256 is `7a618b3c…`.
- **Y9–Y10 passed:** `flash-restore` put Jiant FM back (172 sectors, 10.1 s), which ran and
  answered as `FM-1_909` on its port, still called "FM-1" by macOS. Restoring Y8's backup (173
  sectors, 9.6 s) brought back the clean V15.
- Not tried: `--port` with a port that's really been renamed, and fm1probe with the Transporter's
  v0.1.0 firmware.

### 2026-11-15: stage Z, a firmware's resources

Mac15,6, macOS 26.7. The same FM-1 (flash `0x856014`), starting on V15 with m-bootloader 2.1,
and the Debug Probe Transporter. CORES builds from WOODSHED, reporting `FM-1_745000100`,
`FM-1_745000101` and `FM-1_74500`; their resources are 277,058 bytes at `0x97000`–`0xDAFFF`.

- **Z1 passed:** V15 backed up (SHA-256 `2d721751…`).
- **Z2 passed, after a fix:** CORES 0.1.0 installed, but fm1probe lost the FM-1 each time it
  restarted: "The update loader didn't appear" after staging (`--resume` finished it), then "The
  FM-1 didn't come back" once it was running CORES. `watch` saw nothing when the cable was pulled.
  From 0.7.0, fm1probe made its CoreMIDI client off the main thread, where CoreMIDI never told it
  about devices coming and going. `CoreMIDITransport`'s initialiser is now `@MainActor`; `watch`
  then saw the FM-1 go and come back. Without its resources, CORES played its band and showed
  "No piano bank".
- **Z3 passed:** `write-resources` took 9.9 s. The firmware erased the 68 sectors in 1.2 s before
  its first read, then made 541 reads. CORES loaded the piano bank once switched off and on.
- **Z4 passed:** written again, the firmware answered at once.
- **Z5 passed:** another build's resources were refused before anything was erased.
- **Z6:** with the band playing, the firmware answered at once, holding the resources already.
- **Z7 passed:** CORES 0.1.1, then a newer build, installed over USB-MIDI in 24.2 s and 21.7 s,
  the loader answering after 3.2 s and the firmware after 3.2 s, with no `--resume`. The update
  loader read only to `0x96900`: finding the same resources' header in flash, it left them.
- **Z8 passed:** download mode found nothing to write. It still printed "Writes its resources",
  and named the firmware "unknown, naming FM-1_015 and FM-1_74500": the code holds
  `ota-FM-1_015`, the identity V15's update loader shows, which fm1-base firmwares write into
  the update record.
- **Z9 passed:** V15 restored (216 sectors, 10.7 s).
- **Z10 passed:** `flash-install` wrote 211 sectors, firmware and resources, in 14.1 s; CORES
  played its piano at once.
- **Z11 passed:** the Transporter wrote 143 sectors in 23.0 s and CORES said "No piano bank". Its
  afterwards steps gave both reinstalling over USB-MIDI and reinstalling in download mode with
  "Erase saved data", which overlap.
- **Z12 passed, after a fix in CORES:** the first CORES build wrote its resources with the band
  playing, with a slight glitch: its `app_backup_playing()` always said no. WOODSHED's fix
  (`51e0be3`) gave "The FM-1 is playing. Press STOP" at once; with the band stopped, it wrote in
  9.8 s. A run that found no FM-1 left its empty `--log` file, so the next run refused that name.
- **Z13 passed:** from V15 with no resources, CORES installed over USB-MIDI in 28.8 s and played
  its piano at once. Its update loader read the whole package, to `0xDA700` (1689 requests in the
  second pass rather than 1144), and fm1probe showed 100% for the last 6.5 s of it.
- **Z14 passed:** back to V15.

### 2026-11-16: stage AA, resources after an install, and Melodee's

Mac15,6, macOS 27.2. The same FM-1 (flash `0x856014`) with m-bootloader 2.1, starting on
another firmware (`FM-1_52000101`), and the Debug Probe Transporter. CORES builds from
WOODSHED, all reporting `FM-1_74500`; Melodee 1.5.1 (`FM-1_91051`) and 1.6.1 (`FM-1_91061`) from
Melodee's releases.

- **AA1 passed:** the starting firmware backed up (SHA-256 `fd66b210…`). That firmware didn't
  answer `identify`, so V15 went on from the clean V15 backup of 2026-11-13 before AA2, and AA4,
  AA11 and AA16 restored that instead of AA1's backup.
- **macOS 27.2:** `identify` said "no answer" on V15, though `devices` found it. With
  `--repeat 5`, the first query went unanswered and the other four were answered in 1 ms. The
  first message after opening a port is lost; the library's handshake retries, but
  `identify` sent it only once. Installs weren't affected.
- **AA2 passed:** CORES installed over V15 in 33.5 s. fm1probe showed the update loader writing
  the resources (543 requests, 6.4 s), where Z13 sat at 100%. FM1Kit's resource request went 20 ms
  after the firmware answered, and the firmware answered at once.
- **AA3 passed:** nothing to write, with no "Writes its resources", and the firmware named
  `FM-1_74500` alone.
- **AA4 passed:** V15 restored, then the Transporter wrote 143 sectors in 23.0 s. Over V15, one
  afterwards step: install again in download mode, erasing saved data. CORES said "No piano bank".
- **AA5 passed:** `write-resources` from the `.fwsc` was refused at first, as CORES's band starts
  on its own ("The FM-1 is playing"); with the band stopped, it wrote in 9.9 s.
- **AA6 passed:** the test build that saves over its resources installed in 22.5 s. Its firmware
  had already found its resources whole, so it answered the request at once; the piano played
  until it was switched off, then "No piano bank".
- **AA7 passed, but not the path planned:** the update loader read only to `0x968FF`, leaving the
  resources over the saved data. The firmware had started its band, so it refused them as playing
  (code 10): "Installed", the warning, and the Next step, which wrote them in 10.0 s once the
  band was stopped. The firmware writing them straight after an install wasn't seen, as CORES
  always plays by then.
- **AA8 passed:** as AA6.
- **AA9 passed:** the install refused the resources as playing, as AA7. Stopped, `write-resources`
  got code 21 twice: "The FM-1 is still moving its projects into their new place".
- **AA10 passed:** as AA7, then written in 9.5 s, and the piano played.
- **AA11 passed:** V15 restored (213 sectors, including the test builds' objects at
  `0xDE000`–`0xDFFFF`), then Melodee 1.5.1 installed in 29.0 s, and a preset bank saved.
- **AA12 passed:** Melodee 1.6.1 installed in 26.2 s. Its update loader read only to `0x956FF`,
  leaving its sounds over the old presets, and the FM-1 showed "Setup unfinished". FM1Kit sent no
  resource request. fm1probe called 1.5.1 to 1.6.1 switching firmware, with the warning that it
  can erase projects.
- **AA13 passed:** installed again as the same identity in 21.5 s. The loader wrote the sounds
  (111 requests, 2.3 s), shown as writing resources, and the saved preset stayed.
- **AA14 passed, with a wrong step:** nothing to write, but Next still said the sounds aren't
  written and to install again, though AA13 had written them.
- **AA15 failed:** with `--erase-saved-data` the plan erases Melodee's sounds (`0xCB000`–`0xD8FFF`
  among its sectors) without saying so before the prompt; the step to install again comes only
  after writing. Nothing was written.
- **AA16 passed:** V15 restored (166 sectors, 10.6 s), with all its sounds.

### 2026-12-20: stage AB, m-bootloader 2.4 and backups through its MIDI mode

Mac15,6, macOS 27.2.1. The same FM-1 (flash `0x856014`, unit ID `4150353835313708`) on V15,
with m-bootloader 1.2 at the start.

- **AB1 passed:** V15. A release build from before 0.8.0 said "no answer", as it asks only once.
- **AB2 passed:** backed up with m-bootloader 1.2 (SHA-256 `83c35d3a…`).
- **AB3 passed:** refused. The log holds three handshakes, the first unanswered, and V15's two
  identity replies, and nothing else.
- **AB4 passed:** the installer staged in about 1 s, and V15 was back after 6.4 s.
- **AB5 passed:** m-bootloader 2.4-395e6cc and V15's files whole (SHA-256 `b6471c2f…`). The
  whole boot area changed, with the clock settings now in its last 96 bytes, and 28 KB of VM.
- **AB6 passed:** read in 20.4 s, every 64 KB matching, with the same SHA-256 as AB5's and the
  same unit ID. The log holds 2 info requests, 2,048 reads of 512 bytes and 16 CRC checks, with
  no block read twice.
- **AB7 passed:** 19.7 s, the same SHA-256, and V15 restarted.
- **AB8 passed:** after Ctrl-C, the next backup finished in 20.0 s with the same SHA-256. With the
  cable pulled, it stopped after 357 KB, saving nothing, and V15 started after switching off and on.
