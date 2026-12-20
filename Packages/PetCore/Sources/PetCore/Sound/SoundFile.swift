import Foundation

/// Sound files written from rendered samples: WAV for the CI previews, and
/// CAF with IMA4 (4:1) for notifications and Live Activity alerts, which play
/// only files (Linear PCM, IMA4, µLaw or aLaw in aiff, wav or caf, under 30 s).
public enum SoundFile {
    /// Notification sounds: 16 kHz is plenty for these voices, about 8.5 KB a second.
    public static let notificationRate = 16_000.0

    /// 16-bit PCM, mono.
    public static func wav(_ samples: [Float], sampleRate: Int) -> Data {
        var d = Data()
        let bytes = UInt32(samples.count * 2)
        d.append(contentsOf: Array("RIFF".utf8))
        d.appendLE(36 + bytes)
        d.append(contentsOf: Array("WAVEfmt ".utf8))
        d.appendLE(UInt32(16))
        d.appendLE(UInt16(1))
        d.appendLE(UInt16(1))
        d.appendLE(UInt32(sampleRate))
        d.appendLE(UInt32(sampleRate * 2))
        d.appendLE(UInt16(2))
        d.appendLE(UInt16(16))
        d.append(contentsOf: Array("data".utf8))
        d.appendLE(bytes)
        for s in samples { d.appendLE(UInt16(bitPattern: pcm(s))) }
        return d
    }

    /// Apple IMA4 in a CAF file: 64 frames in 34 bytes, mono.
    public static func caf(_ samples: [Float], sampleRate: Double) -> Data {
        let packets = IMA4.encode(samples.map(pcm))
        var d = Data(Array("caff".utf8))
        d.appendBE(UInt16(1))
        d.appendBE(UInt16(0))
        d.append(contentsOf: Array("desc".utf8))
        d.appendBE(UInt64(32))
        d.appendBE(sampleRate.bitPattern)
        d.append(contentsOf: Array("ima4".utf8))
        d.appendBE(UInt32(0))
        d.appendBE(UInt32(IMA4.packetBytes))
        d.appendBE(UInt32(IMA4.packetFrames))
        d.appendBE(UInt32(1))
        d.appendBE(UInt32(0))
        d.append(contentsOf: Array("data".utf8))
        d.appendBE(UInt64(4 + packets.count))
        d.appendBE(UInt32(0))
        d.append(packets)
        return d
    }

    static func pcm(_ s: Float) -> Int16 { Int16((min(max(s, -1), 1) * 32767).rounded()) }
}

/// Apple's IMA ADPCM: each packet starts from its own header (the top 9 bits
/// of the predictor and the step index), then 64 nibbles, low nibble first.
enum IMA4 {
    static let packetFrames = 64, packetBytes = 34

    static let steps: [Int] = [
        7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97,
        107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796,
        876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428,
        4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350,
        22385, 24623, 27086, 29794, 32767,
    ]
    static let indexShift: [Int] = [-1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8]

    static func encode(_ samples: [Int16]) -> Data {
        var out = Data()
        var predictor = 0, index = 0
        let count = (samples.count + packetFrames - 1) / packetFrames
        for packet in 0..<count {
            // The decoder restarts from the header: so does the encoder.
            let header = UInt16(truncatingIfNeeded: predictor) & 0xFF80 | UInt16(index)
            predictor = Int(Int16(bitPattern: header & 0xFF80))
            out.appendBE(header)
            var byte: UInt8 = 0
            for i in 0..<packetFrames {
                let n = packet * packetFrames + i
                let sample = n < samples.count ? Int(samples[n]) : 0
                var diff = sample - predictor, code = 0
                if diff < 0 {
                    code = 8
                    diff = -diff
                }
                var step = steps[index], delta = step >> 3
                for bit in [4, 2, 1] {
                    if diff >= step {
                        code |= bit
                        diff -= step
                        delta += step
                    }
                    step >>= 1
                }
                predictor = min(max(predictor + (code & 8 != 0 ? -delta : delta), -32768), 32767)
                index = min(max(index + indexShift[code], 0), 88)
                if i % 2 == 0 {
                    byte = UInt8(code)
                } else {
                    out.append(byte | UInt8(code) << 4)
                }
            }
        }
        return out
    }

    /// For tests: decodes packets as a player does.
    static func decode(_ data: Data) -> [Int16] {
        let bytes = [UInt8](data)
        var out: [Int16] = []
        for start in stride(from: 0, to: bytes.count - packetBytes + 1, by: packetBytes) {
            let header = UInt16(bytes[start]) << 8 | UInt16(bytes[start + 1])
            var predictor = Int(Int16(bitPattern: header & 0xFF80)), index = min(Int(header & 0x7F), 88)
            for k in 0..<packetFrames {
                let code = Int(k % 2 == 0 ? bytes[start + 2 + k / 2] & 0x0F : bytes[start + 2 + k / 2] >> 4)
                let step = steps[index]
                var delta = step >> 3
                if code & 4 != 0 { delta += step }
                if code & 2 != 0 { delta += step >> 1 }
                if code & 1 != 0 { delta += step >> 2 }
                predictor = min(max(predictor + (code & 8 != 0 ? -delta : delta), -32768), 32767)
                index = min(max(index + indexShift[code], 0), 88)
                out.append(Int16(predictor))
            }
        }
        return out
    }
}

extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ v: T) { Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) } }
    mutating func appendBE<T: FixedWidthInteger>(_ v: T) { Swift.withUnsafeBytes(of: v.bigEndian) { append(contentsOf: $0) } }
}
