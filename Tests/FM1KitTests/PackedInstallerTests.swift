import Foundation
import Testing

@_spi(Testing) @testable import FM1Kit

/// m-bootloader's installers from 2.3 on, packed behind an unpacker.
struct PackedInstallerTests {
    static func release24() throws -> FwscPackage {
        let url = try #require(Bundle.module.url(forResource: "m-bootloader-2.4-fm1-uboot", withExtension: "fwsc"))
        return try FwscPackage(data: Data(contentsOf: url))
    }

    @Test func findsTheBootloaderInsideAPackedInstaller() throws {
        let installer = try BootloaderInstaller(package: try Self.release24())
        #expect(installer.bootloader.version == "2.4-395e6cc")
        #expect(installer.bootloader.board == BootloaderImage.fm1Board)
        // The release's fm1-uboot.boot, byte for byte.
        #expect(installer.bootloader.bytes.count == 13_760)
        #expect(installer.bootloader.sha256 == "677ae52a11721b1811b2688b45f6f0cfae51882810e0a4f4b409da08ce5b49e4")
    }

    @Test func refusesAPackWhoseCodeDoesNotMatchItsChecksum() throws {
        let package = try Self.release24()
        let code = try #require(StagedUpdater.decode(package.logicalImage[package.container.loader.range]))
        let start = try #require((0..<code.count).first { PackedCode.unpack(code[$0...]) != nil })
        var damaged = Array(code[start...])
        damaged[4] ^= 0x01
        #expect(PackedCode.unpack(damaged[...]) == nil)
    }

    @Test func undoesTheCallFilter() {
        // At byte 8, a call's target was made absolute by adding 8 / 2.
        var code: [UInt8] = [0, 0, 0, 0, 0, 0, 0, 0, 0xBF, 0xEA, 0x14, 0x00, 0xBF, 0xEA, 0x03, 0x00]
        PackedCode.undoCallFilter(&code)
        #expect(Array(code[10...11]) == [0x10, 0x00])
        #expect(Array(code[14...15]) == [0xFD, 0xFF])
    }
}
