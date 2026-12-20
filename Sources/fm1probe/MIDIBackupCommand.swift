import FM1Kit
import Foundation

/// Reads the whole flash of an FM-1 in m-bootloader's MIDI mode (or a simulated one) and saves
/// it to a folder, as `flash-backup` does.
func backUpInMIDIMode(folderPath: String, isSimulated: Bool, restarts: Bool, logPath: String?) async throws {
    let device: any MIDITransport
    if isSimulated {
        var options = SimulatedFM1.Options()
        options.startsInMIDIMode = true
        options.installedIdentity = .officialV15
        options.requestInterval = .zero
        device = SimulatedFM1(options: options)
    } else {
        device = try await CoreMIDITransport(clientName: "fm1probe")
    }
    if let logPath, FileManager.default.fileExists(atPath: logPath) {
        stop("\(logPath) already exists. Choose a new name for the log, so an earlier one isn't lost.")
    }
    let transport: any MIDITransport = logPath.map { LoggingTransport(device, log: MessageLog(path: $0)) } ?? device
    let updater = await chosenUpdater(transport)
    let info: MIDIModeInfo
    do {
        guard let found = try await updater.midiModeInfo() else { throw FM1UpdateError.midiModeNotFound }
        info = found
    } catch {
        stop(error.localizedDescription)
    }
    printSummary(of: info)
    Style.heading("Reading")
    if let logPath { print("Logging every message to \(logPath).") }
    let start = ContinuousClock.now
    let progress = TenthsPrinter(label: "reading")
    let backup: FlashBackup
    do {
        backup = try await updater.backUpInMIDIMode { progress.show($0) }
    } catch {
        stop(error.localizedDescription)
    }
    let files = try backup.write(to: URL(fileURLWithPath: folderPath))
    let seconds = milliseconds(ContinuousClock.now - start) / 1000
    print(
        "\n"
            + Style.done(
                "Read the flash in \(String(format: "%.1f", seconds)) s: every 64 KB matches the chip's CRC-32.")
    )
    Style.heading("Backup")
    print(Style.bold("Bootloader:") + " \(backup.bootloaderDescription)")
    print(Style.bold("Firmware:") + "   \(describeFirmware(backup))")
    print(Style.bold("SHA-256:") + "    \(backup.sha256)")
    print(Style.bold("Saved:") + "      \(files.flash.path)")
    print("            \(files.description.path)")
    print("\nNothing was written to the FM-1.")
    guard restarts else {
        Style.nextSteps(["Switch the FM-1 off and on to start its firmware, or press a key for m-bootloader's menu."])
        return
    }
    do {
        try await updater.restartFromMIDIMode()
        print("The FM-1 is restarting into its firmware.")
    } catch {
        stop(error.localizedDescription)
    }
}

/// Prints what m-bootloader's MIDI mode reports.
private func printSummary(of info: MIDIModeInfo) {
    Style.heading("FM-1")
    let source = info.kind == .bootloader ? "MIDI mode" : "MIDI mode, from its RAM stage"
    print(Style.bold("Reader:") + "   m-bootloader \(info.version)'s \(source)")
    let keyNote = info.chipKey == FlashBackup.usualChipKey ? "" : " (0x980F expected)"
    print(Style.bold("Chip key:") + " " + String(format: "0x%04X", info.chipKey) + keyNote)
    print(Style.bold("Flash:") + "    " + String(format: "0x%06X", info.flashID) + ", \(info.capacity / 1024) KB")
    print(Style.bold("Unit ID:") + "  \(info.uniqueID ?? "none")")
}
