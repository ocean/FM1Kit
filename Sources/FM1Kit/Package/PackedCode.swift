// Unpacking follows m-bootloader's `src/upkr.c` and `tools/pack_stage1.py`
// (https://github.com/jvitkauskas/m-bootloader), ported to Swift. Its Upkr decoder follows upkr's
// c_unpacker (public domain, Dennis Ranke).
//
// MIT License, Copyright (c) 2026 Julius Vitkauskas
//
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software
// and associated documentation files (the "Software"), to deal in the Software without
// restriction, including without limitation the rights to use, copy, modify, merge, publish,
// distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the
// Software is furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all copies or
// substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING
// BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
// NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
// DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

/// Code packed as m-bootloader packs its stage 1 and, from 2.3, its installer (§4.4 of its
/// specification): an 8-byte header, then Upkr with two parity contexts, over code whose relative
/// calls were made absolute.
///
/// From 2.3, an installer package's updater is a small unpacker with the installer packed inside
/// it, so the bootloader it writes can only be found once that's unpacked.
enum PackedCode {
    /// The header: packed length, unpacked length, CRC-16 of the code, zero, each 16 bits.
    static let headerLength = 8
    /// Probability slots the decoder keeps.
    static let probabilityCount = 641
    static let hasOffsetContext = 512
    static let offsetContext = 513
    static let lengthContext = 577
    /// The most code a pack may hold: an installer runs from where a staged updater does, so it's
    /// no longer than the largest updater.
    static let maximumLength = StagedUpdater.maximumLength

    /// Unpacks the code packed at the start of `pack`.
    ///
    /// - Parameter pack: The header and the Upkr stream, possibly followed by other bytes.
    /// - Returns: The code, or `nil` when the header, the stream or the CRC doesn't check out.
    static func unpack(_ pack: ArraySlice<UInt8>) -> [UInt8]? {
        let pack = Array(pack)
        guard pack.count >= headerLength else { return nil }
        let packed = Int(FM1Message.readLittleEndian(pack, at: 0, byteCount: 2))
        let size = Int(FM1Message.readLittleEndian(pack, at: 2, byteCount: 2))
        let crc = UInt16(FM1Message.readLittleEndian(pack, at: 4, byteCount: 2))
        guard
            FM1Message.readLittleEndian(pack, at: 6, byteCount: 2) == 0,
            packed > 0, packed < size, size <= maximumLength, packed <= pack.count - headerLength,
            var code = decode(pack[headerLength..<(headerLength + packed)], size: size)
        else { return nil }
        undoCallFilter(&code)
        return FirmwareContainer.crc16(code) == crc ? code : nil
    }

    /// The first packed code found at an even offset in `bytes`, unpacked.
    ///
    /// - Parameter bytes: Code that carries a pack somewhere inside it, such as a self-extracting
    ///   installer.
    /// - Returns: The unpacked code, or `nil` if no pack checks out.
    static func firstUnpacked(in bytes: [UInt8]) -> [UInt8]? {
        var start = 0
        while start + headerLength <= bytes.count {
            if let code = unpack(bytes[start...]) {
                return code
            }
            start += 2
        }
        return nil
    }

    /// Turns absolute call targets back into relative ones, as the packer's call filter reverses.
    static func undoCallFilter(_ code: inout [UInt8]) {
        var index = 0
        while index + 4 <= code.count {
            guard code[index] == 0xBF, code[index + 1] == 0xEA else {
                index += 2
                continue
            }
            let target = UInt16(code[index + 2]) | UInt16(code[index + 3]) << 8
            let relative = target &- UInt16(truncatingIfNeeded: index >> 1)
            code[index + 2] = UInt8(relative & 0xFF)
            code[index + 3] = UInt8(relative >> 8)
            index += 4
        }
    }

    /// Decodes an Upkr stream into exactly `size` bytes.
    static func decode(_ stream: ArraySlice<UInt8>, size: Int) -> [UInt8]? {
        var decoder = Decoder(stream: Array(stream))
        var output: [UInt8] = []
        output.reserveCapacity(size)
        var offset = 0
        var afterMatch = false
        while true {
            let base = (output.count & 1) << 8
            guard decoder.bit(base) else {
                guard output.count < size else { return nil }
                var byte = 1
                while byte < 256 {
                    byte = byte << 1 | (decoder.bit(base + byte) ? 1 : 0)
                }
                output.append(UInt8(byte & 0xFF))
                afterMatch = false
                continue
            }
            if afterMatch || decoder.bit(hasOffsetContext) {
                guard let distance = decoder.number(offsetContext) else { return nil }
                if distance == 1 {
                    return output.count == size ? output : nil
                }
                offset = distance - 1
            }
            guard let length = decoder.number(lengthContext),
                offset > 0, offset <= output.count, length <= size - output.count
            else { return nil }
            for _ in 0..<length {
                output.append(output[output.count - offset])
            }
            afterMatch = true
        }
    }

    /// Upkr's range decoder.
    struct Decoder {
        let stream: [UInt8]
        var position = 0
        var state: UInt32 = 0
        var probabilities = [UInt8](repeating: 128, count: PackedCode.probabilityCount)

        /// Decodes one bit in `context`, adapting its probability.
        mutating func bit(_ context: Int) -> Bool {
            while state < 4096 {
                if position == stream.count {
                    state = 4096
                } else {
                    state = state << 8 | UInt32(stream[position])
                    position += 1
                }
            }
            let probability = UInt32(probabilities[context])
            let low = state & 255
            let high = state >> 8
            if low < probability {
                state = probability * high + low
                probabilities[context] = UInt8(probability + ((256 - probability + 8) >> 4))
                return true
            }
            state = (256 - probability) * high + low - probability
            probabilities[context] = UInt8(probability - ((probability + 8) >> 4))
            return false
        }

        /// Decodes a number from 1 upwards, or `nil` if it runs past 31 bits.
        mutating func number(_ context: Int) -> Int? {
            var context = context
            var value = 0
            var bitIndex = 0
            while bit(context) {
                guard bitIndex <= 30 else { return nil }
                if bit(context + 1) {
                    value |= 1 << bitIndex
                }
                bitIndex += 1
                context += 2
            }
            return value | 1 << bitIndex
        }
    }
}
