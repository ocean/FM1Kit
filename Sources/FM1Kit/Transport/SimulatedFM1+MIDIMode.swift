import os

/// The simulated FM-1 in m-bootloader's MIDI mode: its info, raw reads and CRC-32s of the flash,
/// and the restart request (its specification, §11.6).
extension SimulatedFM1 {
    /// A 1 MB flash of a repeating pattern, for when no flash is given.
    static let patternFlash = (0..<FlashBackup.flashSize).map { UInt8(truncatingIfNeeded: $0 &* 13 &+ ($0 >> 12)) }

    /// The flash MIDI mode reads from.
    public var currentFlash: [UInt8] {
        state.withLock { $0.flash }
    }

    /// Answers a message in MIDI mode; refuses anything it doesn't know, as m-bootloader does.
    func handleMIDIMode(_ sysex: [UInt8], from connection: SimulatedConnection) {
        if sysex == MIDIModeMessage.restart {
            log("MIDI mode restarts the FM-1.")
            Task { await reboot(into: .firmware(options.installedIdentity)) }
            return
        }
        guard let (command, body) = FM1Message.parseCommand(sysex) else {
            connection.fromHost.deliver(sysex)
            return
        }
        switch command {
        case MIDIModeMessage.infoCommand where body.isEmpty:
            connection.toHost.deliver(FM1Message.command(command, payload: midiModeInfoPayload()))
        case MIDIModeMessage.readCommand, MIDIModeMessage.checksumCommand:
            answerMIDIModeRead(command, body: body, on: connection)
        default:
            connection.toHost.deliver(FM1Message.command(MIDIModeMessage.refusalCommand, payload: [1]))
        }
    }

    /// The info reply's body.
    private func midiModeInfoPayload() -> [UInt8] {
        let info = MIDIModeInfo(
            kind: options.midiModeKind,
            version: installedBootloaderVersion ?? "3.0-cd3eecf",
            chipKey: FlashBackup.usualChipKey,
            capacity: state.withLock { $0.flash.count },
            flashID: FM1FlashChip.p25q80,
            uniqueID: nil
        )
        return info.payload(uniqueIDBytes: options.midiModeUniqueID)
    }

    /// Answers a read or a CRC-32 request, refusing one that isn't 8 bytes or lies outside the
    /// flash, or a read of more than 512 bytes.
    private func answerMIDIModeRead(_ command: UInt8, body: [UInt8], on connection: SimulatedConnection) {
        let refusal = FM1Message.command(MIDIModeMessage.refusalCommand, payload: [1])
        let address = body.count == 8 ? Int(FM1Message.readLittleEndian(body, at: 1, byteCount: 4)) : 0
        let count = body.count == 8 ? Int(FM1Message.readLittleEndian(body, at: 5, byteCount: 3)) : 0
        let isRead = command == MIDIModeMessage.readCommand
        let reads = state.withLock { state in
            if isRead { state.midiModeReads += 1 }
            return state.midiModeReads
        }
        let flash = currentFlash
        if let limit = options.midiModeStopsAnsweringAfter, reads > limit { return }
        guard
            body.count == 8, body[0] == 0, count > 0, address < flash.count, count <= flash.count - address,
            command != MIDIModeMessage.readCommand || count <= MIDIModeMessage.maximumReadLength
        else {
            connection.toHost.deliver(refusal)
            return
        }
        var data = Array(flash[address..<(address + count)])
        if command == MIDIModeMessage.checksumCommand {
            data = FM1Message.littleEndian(CRC32.checksum(data), byteCount: 4)
        } else if spoilsRead(at: address) {
            data[0] ^= 0xFF
            log("Spoilt the read at 0x\(String(address, radix: 16)).")
        }
        connection.toHost.deliver(FM1Message.command(command, payload: body + data))
    }

    /// Whether to spoil this read from `address`, as ``Options/midiModeSpoilsReadsAt`` asks.
    private func spoilsRead(at address: Int) -> Bool {
        state.withLock { state in
            let spoilt = state.spoiltReads[address, default: 0]
            guard spoilt < options.midiModeSpoilsReadsAt[address, default: 0] else { return false }
            state.spoiltReads[address] = spoilt + 1
            return true
        }
    }
}
