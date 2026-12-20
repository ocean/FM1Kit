import Foundation

/// Messages m-bootloader's MIDI mode answers outside an install, as its specification gives them
/// (§11.6): what's answering, raw reads of the flash and the chip's CRC-32 of a range.
///
/// They use the update protocol's frame (``FM1Message``). None of them writes. Stock firmware's
/// update service uses the same frame, and on some versions its command `0x21` erases a sector,
/// one bit from the read command `0x23`, without the checksum covering the command. So FM1Kit
/// sends these only to a device that reports MIDI mode's identity, and reads only after the info
/// reply says m-bootloader is answering.
public enum MIDIModeMessage {
    /// The identity MIDI mode answers the handshake with, as firmware update loaders do.
    public static let identity = FM1Identity(model: "ota-FM-1", version: 900)

    /// Asks what's answering: m-bootloader or its RAM stage, and the flash.
    static let infoCommand: UInt8 = 0x12
    /// Reads up to 512 bytes of the flash, as stored.
    static let readCommand: UInt8 = 0x23
    /// Asks for the chip's CRC-32 of a range of the flash.
    static let checksumCommand: UInt8 = 0x24
    /// The command of a refusal, whose body is `01`.
    static let refusalCommand: UInt8 = 0
    /// Restarts the FM-1, which then starts its firmware.
    public static let restart: [UInt8] = [0xF0, 0x22, 0x24, 0x35, 0x7E, 0xF7]
    /// The most one read returns.
    public static let maximumReadLength = 512

    /// The info request.
    static var info: [UInt8] { FM1Message.command(infoCommand) }

    /// A read of `count` bytes from `address`; `count` is 1 to 512.
    static func read(address: Int, count: Int) -> [UInt8] {
        FM1Message.command(readCommand, payload: fields(address: address, count: count))
    }

    /// A request for the chip's CRC-32 of `count` bytes from `address`.
    static func checksum(address: Int, count: Int) -> [UInt8] {
        FM1Message.command(checksumCommand, payload: fields(address: address, count: count))
    }

    /// The provider (0, the flash), the address and the count.
    static func fields(address: Int, count: Int) -> [UInt8] {
        [0] + FM1Message.littleEndian(UInt32(address), byteCount: 4)
            + FM1Message.littleEndian(UInt32(count), byteCount: 3)
    }
}

/// What m-bootloader's MIDI mode says about itself and the flash, in answer to its info request.
public struct MIDIModeInfo: Sendable, Hashable {
    /// What's answering.
    public enum Kind: Sendable, Hashable {
        /// m-bootloader itself, installed in the boot area.
        case bootloader
        /// m-bootloader's RAM stage, which runs without it being installed.
        case ramStage
    }

    /// What's answering.
    public let kind: Kind
    /// m-bootloader's version, such as `3.0-cd3eecf`.
    public let version: String
    /// The chip's encryption key.
    public let chipKey: UInt16
    /// The flash's size in bytes.
    public let capacity: Int
    /// The flash chip's JEDEC ID.
    public let flashID: UInt32
    /// The flash chip's unique ID as hex, which tells one FM-1 from another, as download mode
    /// reports it; `nil` if it has none.
    public let uniqueID: String?

    /// Reads the info reply's body; fails unless it starts with `MBOOT` and protocol 1, names a
    /// kind FM1Kit knows, and ends its version with a zero.
    ///
    /// - Parameter payload: The body of a `0x12` reply.
    init?(payload: [UInt8]) {
        guard
            payload.count > 28, payload.starts(with: Array("MBOOT".utf8)), payload[5] == 1,
            payload.last == 0
        else { return nil }
        switch payload[6] {
        case 1: kind = .bootloader
        case 2: kind = .ramStage
        default: return nil
        }
        let versionBytes = payload[28..<(payload.count - 1)]
        guard versionBytes.allSatisfy({ (0x20...0x7E).contains($0) }) else { return nil }
        version = String(bytes: versionBytes, encoding: .ascii) ?? ""
        chipKey = UInt16(FM1Message.readLittleEndian(payload, at: 8, byteCount: 2))
        capacity = Int(FM1Message.readLittleEndian(payload, at: 10, byteCount: 4))
        flashID = FM1Message.readLittleEndian(payload, at: 14, byteCount: 4)
        let unique = payload[18..<26]
        let isBlank = unique.allSatisfy { $0 == 0xFF } || unique.allSatisfy { $0 == 0 }
        uniqueID = isBlank ? nil : unique.map { ($0 < 0x10 ? "0" : "") + String($0, radix: 16) }.joined()
    }

    /// The info reply's body, as the simulated FM-1 sends it.
    package func payload(uniqueIDBytes: [UInt8]) -> [UInt8] {
        var body = Array("MBOOT".utf8) + [1, kind == .bootloader ? 1 : 2, 1]
        body += FM1Message.littleEndian(UInt32(chipKey), byteCount: 2)
        body += FM1Message.littleEndian(UInt32(capacity), byteCount: 4)
        body += FM1Message.littleEndian(flashID, byteCount: 4)
        body += uniqueIDBytes + [0, 0] + Array(version.utf8) + [0]
        return body
    }

    /// Describes what a simulated FM-1 reports.
    package init(kind: Kind, version: String, chipKey: UInt16, capacity: Int, flashID: UInt32, uniqueID: String?) {
        self.kind = kind
        self.version = version
        self.chipKey = chipKey
        self.capacity = capacity
        self.flashID = flashID
        self.uniqueID = uniqueID
    }
}
