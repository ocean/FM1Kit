import Foundation
import Testing
import os

@_spi(Testing) @testable import FM1Kit

/// Backing up the whole flash through m-bootloader's MIDI mode.
struct MIDIModeBackupTests {
    static let flash = (0..<FlashBackup.flashSize).map { UInt8(truncatingIfNeeded: ($0 &* 31) ^ ($0 >> 9)) }

    static func device(_ change: (inout SimulatedFM1.Options) -> Void = { _ in }) -> SimulatedFM1 {
        var options = UpdaterTests.fastOptions
        options.startsInMIDIMode = true
        options.midiModeFlash = flash
        change(&options)
        return SimulatedFM1(options: options)
    }

    static func updater(_ device: SimulatedFM1) -> FM1Updater {
        var timing = UpdaterTests.fastTiming
        timing.midiModeReadWait = .milliseconds(200)
        timing.midiModeChecksumWait = .milliseconds(500)
        return FM1Updater(transport: device, timing: timing)
    }

    @Test func framesRequestsAsTheSpecificationGives() throws {
        let read = try #require(FM1Message.parseCommand(MIDIModeMessage.read(address: 0x1_2345, count: 512)))
        #expect(read.command == 0x23)
        #expect(read.payload == [0, 0x45, 0x23, 0x01, 0x00, 0x00, 0x02, 0x00])
        let info = try #require(FM1Message.parseCommand(MIDIModeMessage.info))
        #expect(info.command == 0x12)
        #expect(info.payload.isEmpty)
        #expect(MIDIModeMessage.restart == [0xF0, 0x22, 0x24, 0x35, 0x7E, 0xF7])
    }

    @Test func readsTheInfoReply() throws {
        let sent = MIDIModeInfo(
            kind: .bootloader,
            version: "3.0-cd3eecf",
            chipKey: 0x980F,
            capacity: 0x10_0000,
            flashID: 0x85_6014,
            uniqueID: nil
        )
        let payload = sent.payload(uniqueIDBytes: [0x0A, 1, 2, 3, 4, 5, 6, 7])
        #expect(payload.count == 28 + 12)
        let info = try #require(MIDIModeInfo(payload: payload))
        #expect(info.kind == .bootloader)
        #expect(info.version == "3.0-cd3eecf")
        #expect(info.chipKey == 0x980F)
        #expect(info.capacity == 0x10_0000)
        #expect(info.flashID == 0x85_6014)
        #expect(info.uniqueID == "0a01020304050607")

        // Only m-bootloader's own reply, protocol 1, counts.
        var other = payload
        other[0] = UInt8(ascii: "X")
        #expect(MIDIModeInfo(payload: other) == nil)
        other = payload
        other[5] = 2
        #expect(MIDIModeInfo(payload: other) == nil)
        #expect(MIDIModeInfo(payload: sent.payload(uniqueIDBytes: [UInt8](repeating: 0xFF, count: 8)))?.uniqueID == nil)
    }

    @Test func backsUpTheWholeFlash() async throws {
        let device = Self.device()
        let fractions = OSAllocatedUnfairLock(initialState: [Double]())
        let backup = try await Self.updater(device).backUpInMIDIMode { fraction in
            fractions.withLock { $0.append(fraction) }
        }
        let values = fractions.withLock { $0 }
        #expect(backup.bytes == Self.flash)
        #expect(backup.uniqueID == "e4605874132c412e")
        #expect(backup.chipKey == 0x980F)
        #expect(backup.flashID == 0x85_6014)
        #expect(backup.loaderVersion == "m-bootloader 3.0-cd3eecf's MIDI mode")
        #expect(values.first == 0)
        #expect(values.last == 1)
        #expect(values == values.sorted())
    }

    @Test func readsABlockAgainWhenItsChecksumDiffers() async throws {
        let device = Self.device { $0.midiModeSpoilsReadsAt = [0x4_3200: 1] }
        let backup = try await Self.updater(device).backUpInMIDIMode()
        #expect(backup.bytes == Self.flash)
        #expect(device.events.contains("Spoilt the read at 0x43200."))
    }

    @Test func savesNothingWhenReadsKeepDiffering() async throws {
        let device = Self.device { $0.midiModeSpoilsReadsAt = [0x2_0200: MIDIModeReader.blockAttempts] }
        await #expect(throws: FM1UpdateError.midiModeReadsDiffer(address: 0x2_0000)) {
            try await Self.updater(device).backUpInMIDIMode()
        }
    }

    @Test func saysHowFarItGotWhenTheFM1StopsAnswering() async throws {
        let device = Self.device { $0.midiModeStopsAnsweringAfter = 300 }
        await #expect(throws: FM1UpdateError.midiModeStalled(bytesRead: 300 * 512)) {
            try await Self.updater(device).backUpInMIDIMode()
        }
    }

    @Test func namesTheRAMStage() async throws {
        let device = Self.device { $0.midiModeKind = .ramStage }
        let backup = try await Self.updater(device).backUpInMIDIMode()
        #expect(backup.loaderVersion == "m-bootloader 3.0-cd3eecf's RAM stage")
    }

    @Test func leavesFirmwareAlone() async throws {
        // Nothing but MIDI mode's identity is asked what it is.
        var options = UpdaterTests.fastOptions
        options.installedIdentity = .officialV15
        let firmware = SimulatedFM1(options: options)
        await #expect(throws: FM1UpdateError.midiModeNotFound) {
            try await Self.updater(firmware).backUpInMIDIMode()
        }
        #expect(try await Self.updater(firmware).midiModeInfo() == nil)
    }

    @Test func reportsWhatIsAnswering() async throws {
        let info = try #require(try await Self.updater(Self.device()).midiModeInfo())
        #expect(info.kind == .bootloader)
        #expect(info.version == "3.0-cd3eecf")
        #expect(info.capacity == FlashBackup.flashSize)
    }

    @Test func restartsIntoTheFirmware() async throws {
        let device = Self.device { $0.installedIdentity = .officialV15 }
        try await Self.updater(device).restartFromMIDIMode()
        // The simulator restarts in a task of its own, which a busy CI runner can hold up for seconds.
        let deadline = ContinuousClock.now + .seconds(30)
        while device.currentIdentity != .officialV15, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(device.currentIdentity == .officialV15)
    }

    @Test func savesABackupThatReadsBack() async throws {
        let backup = try await Self.updater(Self.device()).backUpInMIDIMode()
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = try backup.write(to: folder)
        let description = try String(contentsOf: files.description, encoding: .utf8)
        #expect(description.contains("\"loader\": \"m-bootloader 3.0-cd3eecf's MIDI mode\""))
        let read = try FlashBackup(contentsOf: files.flash)
        #expect(read.bytes == Self.flash)
        #expect(read.uniqueID == backup.uniqueID)
    }
}
