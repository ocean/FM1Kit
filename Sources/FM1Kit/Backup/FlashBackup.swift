public import Foundation

/// The whole of an FM-1's flash, read in download mode or through m-bootloader's MIDI mode: its
/// bootloader, firmware, settings, sounds and the unit's own factory data.
///
/// It's saved as M-Flasher saves backups (a raw 1 MB `.bin` and a `.json` describing it), so
/// either tool can restore it. A backup holds the unit's own factory data, so it's for putting
/// back on the same FM-1: ``uniqueID`` says which.
public struct FlashBackup: Sendable, Hashable {
    /// The flash, exactly as stored.
    public let bytes: [UInt8]
    /// The flash chip's unique ID, which tells one FM-1 from another; `nil` if it has none.
    public let uniqueID: String?
    /// The chip's encryption key.
    public let chipKey: UInt16
    /// The flash chip's JEDEC ID.
    public let flashID: UInt32
    /// What read it: m-bootloader's flash loader's version, such as `1.3`, or a description of
    /// another reader, such as the FM-1 Transporter's loader or `m-bootloader 3.0-cd3eecf's MIDI
    /// mode`.
    public let loaderVersion: String
    /// When it was read.
    public let date: Date

    /// Reads a saved backup: a 1 MB `.bin`, and the `.json` beside it if there is one, as FM1Kit
    /// and M-Flasher save them.
    ///
    /// Without a `.json`, the chip key is taken to be the FM-1's usual one and the unit is unknown.
    ///
    /// - Parameter url: The `.bin` file.
    /// - Throws: ``FlashBackupError/wrongSize(_:)`` when the file isn't 1 MB, or any error reading
    ///   it.
    public init(contentsOf url: URL) throws {
        let flash = try [UInt8](Data(contentsOf: url))
        guard flash.count == Self.flashSize else {
            throw FlashBackupError.wrongSize(flash.count)
        }
        let descriptionURL = url.deletingPathExtension().appendingPathExtension("json")
        let fields =
            (try? Data(contentsOf: descriptionURL))
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        func hex(_ key: String) -> UInt32? {
            (fields[key] as? String).flatMap { UInt32($0.replacingOccurrences(of: "0x", with: ""), radix: 16) }
        }
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        self.init(
            bytes: flash,
            uniqueID: (fields["unit id"] as? String).flatMap { $0 == "–" ? nil : $0 },
            chipKey: hex("chip key").map { UInt16(truncatingIfNeeded: $0) } ?? Self.usualChipKey,
            flashID: hex("flash") ?? 0,
            loaderVersion: (fields["loader"] as? String) ?? "",
            date: attributes?[.modificationDate] as? Date ?? Date()
        )
    }

    /// The FM-1's flash size: 1 MB.
    public static let flashSize = 0x10_0000
    /// The chip key every FM-1 seen so far has.
    public static let usualChipKey: UInt16 = 0x980F

    package init(
        bytes: [UInt8], uniqueID: String?, chipKey: UInt16, flashID: UInt32, loaderVersion: String, date: Date
    ) {
        self.bytes = bytes
        self.uniqueID = uniqueID
        self.chipKey = chipKey
        self.flashID = flashID
        self.loaderVersion = loaderVersion
        self.date = date
    }

    /// The m-bootloader in the boot area, or `nil` for M-VAVE's or another bootloader.
    public var mBootloader: BootloaderImage? {
        Self.storedBootloader(in: bytes).flatMap(BootloaderImage.init(bytes:))
    }

    /// The bootloader in words, such as "m-bootloader 1.2-22e2559" or "M-VAVE's".
    public var bootloaderDescription: String {
        if let mBootloader { return "m-bootloader \(mBootloader.version)" }
        return Self.storedBootloader(in: bytes) == nil ? "unreadable" : "M-VAVE's"
    }

    /// Lower-case hex SHA-256 of the flash.
    public var sha256: String { FwscPackage.sha256Hex(bytes) }

    /// Where the bootloader's container is stored.
    package static let bootloaderOffset = 0xA0
    /// The end of the boot area.
    static let bootAreaLength = 0x4000

    /// Reads the bootloader's container from the boot area: its 16-byte header and its code are
    /// each enciphered on their own.
    package static func storedBootloader(in flash: [UInt8]) -> [UInt8]? {
        let start = bootloaderOffset
        guard flash.count >= bootAreaLength else { return nil }
        let header = decipher(flash[start..<(start + 16)])
        let length = Int(header[2]) | Int(header[3]) << 8
        let end = start + 16 + length
        guard header[0] == 1, header[1] == 0, length > 0, end <= bootAreaLength else { return nil }
        let container = header + decipher(flash[(start + 16)..<end])
        let expected = UInt16(header[14]) | UInt16(header[15]) << 8
        return FirmwareContainer.crc16(header[0..<14]) == expected ? container : nil
    }

    /// JieLi's ENC cipher, its own inverse; the boot area uses key `0xFFFF`.
    package static func decipher(_ bytes: ArraySlice<UInt8>, key start: UInt16 = 0xFFFF) -> [UInt8] {
        var key = start
        return bytes.map { byte in
            defer { key = key & 0x8000 == 0 ? key << 1 : (key << 1) ^ 0x1021 }
            return byte ^ UInt8(truncatingIfNeeded: key)
        }
    }

    // MARK: - Saving.

    /// Saves the backup as M-Flasher does, as `fm1-YYYYMMDD-HHMMSS.bin` and a `.json` beside it,
    /// never replacing an earlier backup.
    ///
    /// - Parameter folder: Where to save it; created if needed.
    /// - Returns: The `.bin` file and the `.json` file.
    /// - Throws: Any error creating the folder or writing a file.
    @discardableResult
    public func write(to folder: URL) throws -> (flash: URL, description: URL) {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: date)
        var flashURL = folder.appending(path: "fm1-\(stamp).bin")
        var suffix = 2
        while FileManager.default.fileExists(atPath: flashURL.path)
            || FileManager.default.fileExists(
                atPath: flashURL.deletingPathExtension().appendingPathExtension("json").path)
        {
            flashURL = folder.appending(path: "fm1-\(stamp)-\(suffix).bin")
            suffix += 1
        }
        let descriptionURL = flashURL.deletingPathExtension().appendingPathExtension("json")
        try Data(bytes).write(to: flashURL, options: .withoutOverwriting)
        try Data(description(saved: stamp).utf8).write(to: descriptionURL, options: .withoutOverwriting)
        return (flashURL, descriptionURL)
    }

    /// The loader in words, as the `.json` names it.
    var loaderDescription: String {
        loaderVersion.contains(" ") ? loaderVersion : "m-bootloader's flash loader \(loaderVersion)"
    }

    /// The `.json`, laid out as M-Flasher writes it, which reads the unit ID back from it.
    func description(saved stamp: String) -> String {
        let firmware = firmware
        let fields: [(String, String)] = [
            ("model", "FM-1"),
            ("bootloader", bootloaderDescription),
            ("firmware", firmware.description),
            ("app", firmware.filesDescription),
            ("chip key", String(format: "0x%04X", chipKey)),
            ("flash", String(format: "0x%06X", flashID)),
            ("unit id", uniqueID ?? "–"),
            ("loader", loaderDescription),
            ("sha256", sha256),
            ("saved", stamp),
            ("tool", "FM1Kit"),
        ]
        let lines = fields.map { key, value in
            let escaped = value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(
                of: "\"", with: "\\\"")
            return "  \"\(key)\": \"\(escaped)\""
        }
        return "{\n" + lines.joined(separator: ",\n") + "\n}\n"
    }
}

extension FlashBackup {
    /// Compares this backup with another, part by part: boot area, app table, files, the regions
    /// either firmware declares, the data every firmware keeps from `0xFC000`, the factory data
    /// and the rest.
    ///
    /// - Parameter other: The second backup, perhaps of another FM-1.
    /// - Returns: The comparison.
    public func compared(with other: FlashBackup) -> FlashComparison {
        FlashComparison((bytes, chipKey), (other.bytes, other.chipKey))
    }
}

/// Why a saved flash backup can't be read.
public enum FlashBackupError: Error, Hashable, LocalizedError {
    /// The file holds this many bytes, not the FM-1's 1 MB.
    case wrongSize(Int)

    /// What went wrong, in words suitable for a log or an alert.
    public var errorDescription: String? {
        switch self {
        case .wrongSize(let size):
            "The file holds \(size) bytes, not the 1 MB of an FM-1's flash, so it isn't a flash backup."
        }
    }
}
