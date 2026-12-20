# ``FM1Kit``

Install firmware on an M-VAVE FM-1 over USB-MIDI, from iOS or macOS.

## Overview

FM1Kit speaks the FM-1's USB-MIDI update protocol: it finds the device, reads `.fwsc` firmware
packages, answers the device's read requests while it stages and writes the new firmware, and
checks the device reports the new firmware once it restarts. It can also finish an update that
was cut off, or one started from USB recovery mode (holding OCT− while switching the FM-1 on,
with a firmware that supports it).

Before an install, it checks exactly one FM-1 answers and says whether the install switches to a
different firmware, which needs confirming. It arms M-VAVE's open firmware before updating it,
and can restore V15's 128 factory voices after installing V15. Before switching away from open
firmware, it can back up its projects and sample bank. It can install m-bootloader, which adds a
recovery menu and download mode, from V15.

For apps aimed at everyone, ``InstallProgress``, ``FM1Advice`` and ``FM1DeviceSummary`` put
progress, problems and the connected FM-1 in plain terms.

It works with CoreMIDI on any class-compliant connection: an iPhone or iPad's USB-C port, a
Lightning device through Apple's camera adapter, or a Mac. For the iOS Simulator and tests,
``SimulatedFM1`` stands in for the device.

FM1Kit isn't affiliated with M-VAVE, and installing custom firmware is at your own risk.

## Topics

### Essentials

- <doc:InstallingFirmware>
- ``FM1Updater``
- ``FwscPackage``
- ``ResourceRegion``
- ``InstallOptions``
- ``InstallCheck``
- ``InstallKind``

### Devices and identities

- ``FM1Identity``
- ``OfficialFirmware``
- ``FoundDevice``
- ``FM1Capability``
- ``FM1BuildID``

### Backups

- ``OpenFirmwareBackup``
- ``OpenFirmwareProject``
- ``FlashBackup``
- ``MIDIModeInfo``

### Checking and comparing packages

- ``PackageCheck``
- ``FlashComparison``

### Switching away from a firmware

- ``LeavingGuide``
- ``LeavingDestination``
- ``LeavingRoute``
- ``UpdateCode``
- ``FM1BootArea``

### m-bootloader

- ``BootloaderInstaller``
- ``BootloaderImage``

### Progress and errors

- ``InstallProgress``
- ``FM1Advice``
- ``FM1Key``
- ``FM1DeviceSummary``
- ``UpdateEvent``
- ``FM1UpdateError``
- ``UpdaterTiming``

### Connections

- ``MIDITransport``
- ``MIDIConnection``
- ``MIDIPortDescriptor``
- ``CoreMIDITransport``
- ``SimulatedFM1``
- ``CoreMIDIVirtualDevice``
- ``SysexInbox``
- ``MIDITransportError``

### Protocol messages

- ``FM1Message``
- ``FM1ReadRequest``
- ``SevenBit``
- ``UMPSysex7``
- ``FM1MessageDescription``
