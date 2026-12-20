#if os(macOS)
public import FM1Kit
import Foundation

extension FlashSession {
    /// Reads the whole flash twice and checks both reads against each other and against the
    /// chip's own CRC-32 of the flash, so a backup is never saved from a bad read.
    ///
    /// Nothing is written to the FM-1. Reading takes a few seconds on most USB ports.
    ///
    /// - Parameter progress: Called with the share read so far (0 to 1).
    /// - Returns: The backup, ready to ``FlashBackup/write(to:)``.
    /// - Throws: ``DownloadModeError/readsDiffer`` when the reads don't match, or another
    ///   ``DownloadModeError`` when the device stops answering.
    public func backUp(progress: (Double) -> Void = { _ in }) throws(DownloadModeError) -> FlashBackup {
        let size = Self.flashSize
        progress(0)
        let first = try read(0..<size) { progress(Double($0) / Double(size * 2)) }
        let second = try read(0..<size) { progress(0.5 + Double($0) / Double(size * 2)) }
        let checksum = try crc32(of: 0..<size)
        guard first == second, ChipChecksum.crc32(first) == checksum else { throw .readsDiffer }
        progress(1)
        return FlashBackup(
            bytes: first,
            uniqueID: uniqueID,
            chipKey: chipKey,
            flashID: flashID,
            loaderVersion: loaderVersion,
            date: Date()
        )
    }
}
#endif
