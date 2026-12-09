# Installing firmware

Read a package, find the FM-1, install, and recover when an update is cut off.

## Overview

An install has two halves. First the FM-1 checks the package while still running its current
firmware (staging). If it accepts it, it marks itself for update and restarts into its update
loader, which reports itself as `ota-FM-1_…`. An interrupted staging normally leaves the
device on its current firmware. Then the loader reads the package again while writing it. If
that half is interrupted, the device stays in the loader until an update finishes, and
``FM1Updater/resume(_:events:)`` picks up from there.

V15 is believed to refuse a package with its own identity, so the updater doesn't try: it throws
``FM1UpdateError/alreadyInstalled(_:)`` before sending anything but the handshake. Some
firmwares report V15's identity on purpose, though, so that installers treat them as V15:
TransitFM1 does. When the person says the FM-1 is running one of them,
``InstallCheck/canReinstallOfficial`` is true, and ``InstallOptions/confirmsReinstallingOfficial``
installs V15 over it. Custom
firmwares accept their own identity (Felucca's update code doesn't compare it), and some keep one
identity across releases, so installing the identity a custom firmware reports is
``InstallKind/sameIdentity``, which needs confirming with ``InstallOptions/confirmsSameIdentity``.

### Read the package

```swift
let package = try FwscPackage(data: Data(contentsOf: fileURL))
print(package.product)   // e.g. "FM-1_916", what the device will report once installed
print(package.sha256)    // compare with the publisher's checksum before installing
```

``OfficialFirmware/matching(_:)`` says whether a package is one of M-VAVE's own releases. Only
those with ``OfficialFirmware/isRedistributable`` (V15) may be included in an app: download V16
from M-VAVE when the person asks for it, then check it here.

### Check what the install would do

Moving the FM-1 to a different firmware (between V15, M-VAVE's open firmware and custom
firmwares) can erase its projects and samples, so the updater won't do it unless asked.
``FM1Updater/check(_:buildID:)`` says what an install would do without changing the device:

```swift
// CoreMIDITransport is created on the main actor; elsewhere, create it with `await`.
let updater = FM1Updater(transport: try CoreMIDITransport(clientName: "My App"))
let check = try await updater.check(package)
switch check.kind {
case .update: print("A new build of the open firmware \(check.device) is running")
case .switchingFirmware: print("Switching from \(check.device): back up projects and samples first")
case .reinstall: print("\(check.device) is already installed")
case .sameIdentity: print("\(check.device) is running: reinstall it, or update to another release?")
}
```

FM1Kit can't tell custom firmwares apart, so any install other than one open firmware build over
another counts as ``InstallKind/switchingFirmware``. Warn the person updating, and once they've
backed up, confirm it with ``InstallOptions/confirmsSwitchingFirmware``.

### Install it

```swift
let options = InstallOptions(confirmsSwitchingFirmware: true)
let installed = try await updater.install(package, options: options) { event in
    switch event {
    case .staging(let requests): print("Preparing… \(requests)")
    case .writing(let fraction, _): print("Writing \(Int(fraction * 100))%")
    case .checking(let fraction, _): print("Second pass \(Int(fraction * 100))%")
    case .finished(let identity): print("Now running \(identity)")
    default: break
    }
}
```

### Show one progress bar, and plain advice

``UpdateEvent``s follow the protocol closely. ``InstallProgress`` folds them into one bar that
never goes backwards, with four friendly stages: getting ready, installing, checking (only some
firmwares) and restarting. When something goes wrong, ``FM1Advice`` turns any error into a
headline, an explanation, whether the FM-1 is still fine as it is, and the one thing to do next:

```swift
var progress = InstallProgress()
do {
    try await updater.install(package, options: options) { event in
        Task { @MainActor in
            progress.record(event)
            show(progress.stage.title, progress.fraction)
        }
    }
} catch {
    let advice = FM1Advice(for: error)
    // advice.headline: "The install was interrupted"; advice.action: .resume
    showProblem(advice.headline, advice.explanation, button: advice.action)
}
```

The updater only sends SysEx to ports whose names look like an FM-1
(``FM1Updater/isProbeable(_:)``), so other MIDI gear connected at the same time is left alone.

Some firmwares rename their USB port, so the updater leaves the FM-1 alone too. Show the ports
it leaves out (``MIDITransport/ports()`` that ``FM1Updater/isProbeable(_:)`` turns down), and let
the person choose one to try. Then make the updater with that port's name: probing it sends only
the handshake query, which changes nothing.

```swift
let updater = FM1Updater(transport: transport, alsoProbing: [port.name])
let devices = await updater.devices()
```

macOS keeps the name it first saw for a USB device's IDs and socket, so a firmware that shares
another's USB IDs can show under the other's name. On macOS,
``MIDIPortDescriptor/usbProductName`` is the name the device reports now; show it when it differs
from ``MIDIPortDescriptor/name``.

### Choose a device when more than one is connected

People may connect more than one FM-1, or other M-VAVE devices, at the same time. An updater
made without a device refuses to start while more than one answers
(``FM1UpdateError/multipleDevices(count:)``, whose advice is
``FM1Advice/Action/chooseDevice``), so it can't update the wrong one. ``FM1Updater/devices()``
asks every port that looks like an FM-1's, sending only the handshake, and lists what answered.
Let the person choose, then make an updater for that device alone:

```swift
let devices = await updater.devices()
let chosen = try await askWhichDevice(devices)   // your list: identity, firmwareName, serialNumber
let updater = FM1Updater(transport: transport, device: chosen)
try await updater.install(package, options: options) { event in /* ... */ }
```

That updater leaves the other devices alone, and follows the chosen one as it restarts into its
update loader and back, when it comes back on a new port.

### M-VAVE's open firmware

M-VAVE's open firmware (identities such as `FM-1_8000012`, see ``FM1Identity/isOpenFirmware``)
must be armed with the incoming package's build ID before it will update. The updater asks it
for its ``FM1Capability`` and arms it, using the build IDs of ``OfficialFirmware/known``, or the
one given in ``InstallOptions/buildID``. After an install of known build, it checks the open
firmware reports that build.

### Describe the connected FM-1

``FM1Updater/summary()`` says what's connected in a person's terms, sending only the handshake:
the firmware's name and version for those FM1Kit knows (V15 and M-VAVE's open firmware),
whether it's waiting part-way through an update, and its USB serial number when its firmware
reports one, so an app can remember things about each FM-1:

```swift
if let summary = try await updater.summary() {
    print(summary.firmwareName ?? summary.identity.text)   // "M-VAVE V15"
    if summary.isWaitingMidUpdate { print("Offer to finish the update") }
    print(summary.serialNumber ?? "no serial number")
}
```

### Install m-bootloader

m-bootloader (<https://github.com/jvitkauskas/m-bootloader>, MIT) replaces the bootloader
M-VAVE ships: holding PLAY while switching on opens its recovery menu, holding REC starts the
chip's USB download mode, and it opens the menu by itself when the firmware fails its checksum.
Its `fm1-uboot.fwsc` installs it over USB-MIDI: V15 takes the package like an update, and the
installer inside rewrites only the boot area and restarts into V15.

```swift
let installer = try BootloaderInstaller(package: FwscPackage(data: Data(contentsOf: installerURL)))
print(installer.bootloader.version)   // e.g. "1.2-22e2559"
try await updater.installBootloader(installer)
```

FM1Kit can't read the bootloader back over USB-MIDI, so ask the person what the screen showed,
or to hold PLAY while switching on and look for the menu. Installing V15 later puts M-VAVE's
bootloader back. Download mode needs a computer: restoring an FM-1 from it isn't possible from
an iPhone or iPad.

Firmwares with Felucca's original update check, such as AMB-1, HYP-1, DUB-1 and Felucca itself,
install M-VAVE's packages only when the FM-1 has the bootloader the package brings. Once the
bootloader has been changed, by m-bootloader or by M-VAVE's open firmware, they refuse V15, and
the install stops with ``FM1UpdateError/bootloaderMismatch(requests:)``. They refuse
m-bootloader's installer, update loaders they don't recognise and, in copies of Felucca 1.6.1,
open firmware and V16 straight after the header, with ``FM1UpdateError/packageRefused(requests:)``.
TransitFM1, which installs with a loader of its own, refuses open firmware and V16 the same way:
it takes only firmware images the size of V15's (V16 tested on hardware in November 2026).
``FwscPackage/refusesV15OverOtherBootloaders`` says whether a package is one of them, so apps
can tell people before they install it.

Firmwares built on the platform's fixed update code, such as MIDIMON 0.4 and LOOM-8 0.8, take
V15 and open firmware over any bootloader, and the original check lets them in, because they
bring Felucca's own loader. So the way back to V15 from an iPhone or iPad is two installs:
MIDIMON 0.5 first, then V15 (tested on hardware in October 2026, from Felucca 1.6.1 over both
m-bootloader and the open firmware's bootloader, with MIDIMON 0.4 and LOOM-8 0.8). FM1Kit
suggests MIDIMON 0.5, the first MIDIMON that knows the newer flash chip: on an FM-1 with that
chip, a firmware that knows only the first often can't install the next one. It doesn't suggest
LOOM-8, whose sounds from 0.8 need files that only its own installer sends. The advice for both
errors is ``FM1Advice/Action/chooseAnotherFirmware``. Download mode, from a Mac, also
installs V15, and keeps the FM-1's bootloader unless told to install V15's.

V16 leaves its data in V15's voice area, including V15's settings record (`0xFBD80`), which no
install over USB-MIDI clears. V15 installed after V16, however it gets there, plays one note at a
time until that record is cleared: install it from a Mac in download mode with its bootloader,
erasing saved data (tested on hardware in November 2026). V15's voice commands and its own
MONO and POLY keys don't clear it.

### Telling people how to switch away later

``LeavingGuide`` works this out for any firmware before it's installed. Make one when the person
picks a firmware, passing the bootloader the FM-1 has if the app knows it, and show its
``LeavingGuide/warnings`` before installing. Save it with the FM-1 once the install succeeds, and
pass its ``LeavingGuide/updateCode`` as `installedBy` when making the next one. When the person
wants to switch away, ``LeavingGuide/route(to:)`` says whether the firmware takes the destination
directly, only through MIDIMON 0.5, or isn't known to, and
``LeavingGuide/instructions(to:)`` gives the steps in words.

```swift
let guide = LeavingGuide(package: package, name: "Felucca 1.6.1", bootArea: .mBootloader)
guide?.route(to: .v15)          // .throughFixedFirmware
guide?.instructions(to: .v15)   // "Felucca 1.6.1 can't install V15 directly: …"
```

### Restore V15's factory voices

Installing V15 over other firmware can leave voice banks holding the earlier firmware's voices,
some of them silent. M-VAVE's updater rewrites all four banks after installing V15, from the V15
package; ``FM1Updater/restoreFactoryVoices(from:progress:)`` does the same, on an FM-1 running
V15 (``FM1Identity/officialV15``), with the official package (``FwscPackage/hasFactoryVoices``):

```swift
if await updater.identify() == .officialV15, package.hasFactoryVoices {
    try await updater.restoreFactoryVoices(from: package) { fraction in
        print("Restoring voices \(Int(fraction * 100))%")
    }
}
```

It replaces every voice in the four banks, including any the person made, and V15 can't read
them back, so warn first. If it's interrupted, some voices may be wrong or silent until it's run
again.

### Write a firmware's resources

Some firmwares built with fm1-base keep data they don't need to start, such as samples, in a
resource region of the flash. A package that carries its resources (``FwscPackage/resources``)
needs nothing more: its update loader writes them after the firmware. fm1-base's loader can leave
them out without failing the install, such as while an older build's projects are still to move,
so ``FM1Updater/install(_:options:events:)`` then asks the new firmware for them. If it can't
write them, the install still finishes, after ``UpdateEvent/resourcesNotWritten(_:)``: tell the
person their samples are missing until the resources are written. Melodee's packages carry
resources in another form (``FwscPackage/carriesOtherResources``), which only their update loader
writes; it can leave them out, and installing the package again writes them. Others publish
them beside the package as `NAME-res.bin`, as LOOM-8 does from 0.12. Once the firmware is running,
``FM1Updater/writeResources(_:progress:)`` sends that file, or a package's resources, to it:

```swift
let resources = try ResourceRegion(bytes: [UInt8](try Data(contentsOf: url)))
try await updater.writeResources(resources) { fraction in
    print("Writing resources \(Int(fraction * 100))%")
}
```

The firmware takes only its own build's resources, and refuses while it's playing. It writes
their header last, so if the write is interrupted it does without them until they're written
again; its projects and settings stay as they are.

### Resume an interrupted update

When ``FM1UpdateError/disconnected(phase:requests:)`` or
``FM1UpdateError/stalled(phase:requests:)`` is thrown in the `.writing` phase, or the device
turns up reporting an identity whose ``FM1Identity/isLoader`` is `true` (for example after
being switched on with OCT− held, on a firmware that supports USB recovery), install the
package again with
``FM1Updater/resume(_:events:)``:

```swift
if let identity = await updater.identify(), identity.isLoader {
    try await updater.resume(package)
}
```

### Keep the update running on iOS

An update takes a minute or two. iOS suspends apps that leave the foreground, so keep the app
open while it runs: set `UIApplication.shared.isIdleTimerDisabled` to stop the screen locking,
and ask the person to stay in the app. If the update is cut off anyway, the device waits in
its loader and ``FM1Updater/resume(_:events:)`` finishes it.

### Test without a device

``SimulatedFM1`` speaks the same protocol in software. Tell it which package to expect, then
use it as the transport:

```swift
let device = SimulatedFM1()
device.prepare(for: package)
let updater = FM1Updater(transport: device)
try await updater.install(package)
```

Its ``SimulatedFM1/Options`` can start it in recovery mode, or pull the cable part-way through
writing, to exercise the resume path.
