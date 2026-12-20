import Foundation

/// Sound files written from rendered samples: WAV for the CI previews, and
/// CAF with µLaw (8 bits, about 38 dB clean) for notifications and Live
/// Activity alerts, which play only files (Linear PCM, IMA4, µLaw or aLaw in
/// aiff, wav or caf, under 30 s).
public enum SoundFile {
    /// Notification sounds: 16 kHz is plenty for these voices, 16 KB a second.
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

    /// µLaw in a CAF file: one byte a frame, mono.
    public static func caf(_ samples: [Float], sampleRate: Double) -> Data {
        var d = Data(Array("caff".utf8))
        d.appendBE(UInt16(1))
        d.appendBE(UInt16(0))
        d.append(contentsOf: Array("desc".utf8))
        d.appendBE(UInt64(32))
        d.appendBE(sampleRate.bitPattern)
        d.append(contentsOf: Array("ulaw".utf8))
        d.appendBE(UInt32(0))
        d.appendBE(UInt32(1))
        d.appendBE(UInt32(1))
        d.appendBE(UInt32(1))
        d.appendBE(UInt32(8))
        d.append(contentsOf: Array("data".utf8))
        d.appendBE(UInt64(4 + samples.count))
        d.appendBE(UInt32(0))
        d.append(contentsOf: samples.map { MuLaw.encode(pcm($0)) })
        return d
    }

    static func pcm(_ s: Float) -> Int16 { Int16((min(max(s, -1), 1) * 32767).rounded()) }
}

/// G.711 µLaw: 16-bit samples in 8 bits on a logarithmic scale.
enum MuLaw {
    static func encode(_ pcm: Int16) -> UInt8 {
        var sample = Int(pcm)
        let sign = sample < 0 ? 0x80 : 0
        sample = min(abs(sample), 32635) + 0x84
        var exponent = 7
        while exponent > 0, sample & (0x80 << exponent) == 0 { exponent -= 1 }
        return ~UInt8(sign | exponent << 4 | (sample >> (exponent + 3)) & 0x0F)
    }

    /// For tests: as a player decodes it.
    static func decode(_ byte: UInt8) -> Int16 {
        let v = Int(~byte), exponent = v >> 4 & 0x07
        let sample = ((v & 0x0F) << 3 + 0x84) << exponent - 0x84
        return Int16(v & 0x80 != 0 ? -sample : sample)
    }
}

extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ v: T) { Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) } }
    mutating func appendBE<T: FixedWidthInteger>(_ v: T) { Swift.withUnsafeBytes(of: v.bigEndian) { append(contentsOf: $0) } }
}
