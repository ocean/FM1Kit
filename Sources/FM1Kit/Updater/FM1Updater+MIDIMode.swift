import Foundation

/// Backing up an FM-1 through m-bootloader's MIDI mode, on iOS as well as macOS.
///
/// m-bootloader's recovery menu has a MIDI MODE item: hold PLAY while switching the FM-1 on, then
/// choose it. The menu also opens in MIDI mode by itself when no firmware can start. In MIDI mode
/// the FM-1 is a USB-MIDI device that answers raw reads of its flash (m-bootloader's
/// specification, §11.6), so the whole flash can be backed up with nothing written, as download
/// mode does but without root or a Mac.
extension FM1Updater {
    /// Asks the FM-1 in MIDI mode what it is, without reading the flash.
    ///
    /// - Returns: What m-bootloader reports, or `nil` when no FM-1 in MIDI mode answers.
    /// - Throws: ``FM1UpdateError/multipleDevices(count:)`` when more than one answers, or
    ///   ``FM1UpdateError/notMIDIMode(device:)`` when what answers isn't m-bootloader.
    public func midiModeInfo() async throws(FM1UpdateError) -> MIDIModeInfo? {
        guard let device = try await findOnly(where: Self.isMIDIMode) else { return nil }
        defer { device.connection.close() }
        return try await MIDIModeReader(device: device, timing: timing).info()
    }

    /// Reads the whole flash of an FM-1 in m-bootloader's MIDI mode.
    ///
    /// The flash is read in 64 KB blocks, and each block is checked against the chip's own CRC-32
    /// of it and read again if they differ, so a backup is never made from a bad read. Nothing is
    /// written to the FM-1, which stays in MIDI mode afterwards; ``restartFromMIDIMode()`` starts
    /// its firmware. It takes about 20 seconds.
    ///
    /// - Parameter progress: Called with the share read so far (0 to 1); it may be called from
    ///   any task.
    /// - Returns: The backup, ready to ``FlashBackup/write(to:)``.
    /// - Throws: ``FM1UpdateError`` when no FM-1 in MIDI mode answers, more than one does, what
    ///   answers isn't m-bootloader, or reading fails; or `CancellationError`.
    public func backUpInMIDIMode(
        progress: @escaping @Sendable (Double) -> Void = { _ in }
    ) async throws -> FlashBackup {
        guard let device = try await findOnly(where: Self.isMIDIMode) else { throw FM1UpdateError.midiModeNotFound }
        defer { device.connection.close() }
        let reader = MIDIModeReader(device: device, timing: timing)
        let info = try await reader.info()
        guard info.capacity == FlashBackup.flashSize else {
            throw FM1UpdateError.midiModeUnexpectedFlash(capacity: info.capacity)
        }
        progress(0)
        let bytes = try await reader.readFlash(length: info.capacity) { read in
            progress(Double(read) / Double(info.capacity))
        }
        progress(1)
        let source = info.kind == .bootloader ? "MIDI mode" : "RAM stage"
        return FlashBackup(
            bytes: bytes,
            uniqueID: info.uniqueID,
            chipKey: info.chipKey,
            flashID: info.flashID,
            loaderVersion: "m-bootloader \(info.version)'s \(source)",
            date: Date()
        )
    }

    /// Asks the FM-1 in MIDI mode to restart, which starts its firmware, or opens the menu in MIDI
    /// mode again when no firmware can start.
    ///
    /// - Throws: ``FM1UpdateError/midiModeNotFound`` when no FM-1 in MIDI mode answers, or
    ///   another ``FM1UpdateError`` when more than one does or what answers isn't m-bootloader.
    public func restartFromMIDIMode() async throws(FM1UpdateError) {
        guard let device = try await findOnly(where: Self.isMIDIMode) else { throw .midiModeNotFound }
        defer { device.connection.close() }
        _ = try await MIDIModeReader(device: device, timing: timing).info()
        do {
            try device.connection.send(MIDIModeMessage.restart)
        } catch {
            throw .midiModeStalled(bytesRead: 0)
        }
    }

    /// Whether an identity is the one MIDI mode answers with.
    @Sendable static func isMIDIMode(_ identity: FM1Identity) -> Bool {
        identity.text == MIDIModeMessage.identity.text
    }
}

/// Requests to m-bootloader's MIDI mode over one connection.
final class MIDIModeReader {
    /// How a request went.
    enum Reply {
        /// The answer's body after the fields it repeats.
        case answer([UInt8])
        /// m-bootloader refused it.
        case refused
        /// Nothing answered, after every attempt.
        case silent
    }

    private let connection: any MIDIConnection
    private let identity: FM1Identity
    private let timing: UpdaterTiming
    /// True once the info reply has shown m-bootloader is answering; nothing is read before.
    private var isConfirmed = false
    /// How much of the flash has been read so far, for a stall.
    private var bytesRead = 0

    /// The size of each block checked against the chip's CRC-32.
    static let blockLength = 0x1_0000
    /// How many times a block is read before its reads count as unreliable.
    static let blockAttempts = 3
    /// How many times a request is sent before the FM-1 counts as stopped.
    static let attempts = 3

    init(device: FoundDevice, timing: UpdaterTiming) {
        connection = device.connection
        identity = device.identity
        self.timing = timing
    }

    /// Asks what's answering, and checks it's m-bootloader.
    func info() async throws(FM1UpdateError) -> MIDIModeInfo {
        let reply = await request(
            MIDIModeMessage.info, command: MIDIModeMessage.infoCommand, echo: [], wait: timing.midiModeReadWait)
        guard case .answer(let body) = reply, let info = MIDIModeInfo(payload: body) else {
            throw .notMIDIMode(device: identity.text)
        }
        isConfirmed = true
        return info
    }

    /// Reads `length` bytes of the flash from its start, block by block, each checked against the
    /// chip's CRC-32.
    func readFlash(length: Int, progress: (Int) -> Void) async throws -> [UInt8] {
        precondition(isConfirmed, "MIDI mode is read only after its info reply.")
        var flash: [UInt8] = []
        flash.reserveCapacity(length)
        for start in stride(from: 0, to: length, by: Self.blockLength) {
            flash += try await readBlock(at: start, count: min(Self.blockLength, length - start), progress: progress)
        }
        return flash
    }

    /// Reads one block until a read matches the chip's CRC-32 of it.
    private func readBlock(at start: Int, count: Int, progress: (Int) -> Void) async throws -> [UInt8] {
        for _ in 0..<Self.blockAttempts {
            var block: [UInt8] = []
            block.reserveCapacity(count)
            while block.count < count {
                try Task.checkCancellation()
                let part = min(MIDIModeMessage.maximumReadLength, count - block.count)
                let data = try await ask(MIDIModeMessage.readCommand, address: start + block.count, count: part)
                guard data.count == part else { throw FM1UpdateError.midiModeStalled(bytesRead: bytesRead) }
                block += data
                bytesRead = start + block.count
                progress(bytesRead)
            }
            let checksum = try await ask(MIDIModeMessage.checksumCommand, address: start, count: count)
            guard checksum.count == 4 else { throw FM1UpdateError.midiModeStalled(bytesRead: bytesRead) }
            if CRC32.checksum(block) == FM1Message.readLittleEndian(checksum, at: 0, byteCount: 4) {
                return block
            }
        }
        throw FM1UpdateError.midiModeReadsDiffer(address: start)
    }

    /// Reads part of the flash (`0x23`), or asks for the chip's CRC-32 of it (`0x24`).
    private func ask(_ command: UInt8, address: Int, count: Int) async throws(FM1UpdateError) -> [UInt8] {
        let isRead = command == MIDIModeMessage.readCommand
        let message =
            isRead
            ? MIDIModeMessage.read(address: address, count: count)
            : MIDIModeMessage.checksum(address: address, count: count)
        let echo = MIDIModeMessage.fields(address: address, count: count)
        let wait = isRead ? timing.midiModeReadWait : timing.midiModeChecksumWait
        switch await request(message, command: command, echo: echo, wait: wait) {
        case .answer(let body): return body
        case .refused: throw .midiModeRefused(address: address)
        case .silent: throw .midiModeStalled(bytesRead: bytesRead)
        }
    }

    /// Sends a request and waits for its answer, sending it again if none comes.
    ///
    /// - Parameters:
    ///   - message: The request.
    ///   - command: The command its answer carries.
    ///   - echo: The fields the answer starts with, repeated from the request.
    ///   - wait: How long to wait for each answer.
    /// - Returns: The answer, a refusal, or silence.
    private func request(_ message: [UInt8], command: UInt8, echo: [UInt8], wait: Duration) async -> Reply {
        connection.drain()
        for _ in 0..<Self.attempts {
            guard (try? connection.send(message)) != nil else { break }
            let deadline = ContinuousClock.now + wait
            while ContinuousClock.now < deadline, !connection.isLost {
                guard let reply = await connection.receive(timeout: deadline - ContinuousClock.now),
                    let (answered, body) = FM1Message.parseCommand(reply)
                else { continue }
                if answered == MIDIModeMessage.refusalCommand, body == [1] { return .refused }
                guard answered == command, body.starts(with: echo) else { continue }
                return .answer(Array(body.dropFirst(echo.count)))
            }
            if connection.isLost { break }
        }
        return .silent
    }
}
