import Foundation

/// Pure-Swift Keccak-256 (Ethereum padding 0x01, NOT NIST SHA3-256 0x06).
public enum Keccak256 {
    private static let rateBytes = 136 // (1600 - 2*256) / 8

    private static let roundConstants: [UInt64] = [
        0x0000000000000001, 0x0000000000008082, 0x800000000000808A, 0x8000000080008000,
        0x000000000000808B, 0x0000000080000001, 0x8000000080008081, 0x8000000000008009,
        0x000000000000008A, 0x0000000000000088, 0x0000000080008009, 0x000000008000000A,
        0x000000008000808B, 0x800000000000008B, 0x8000000000008089, 0x8000000000008003,
        0x8000000000008002, 0x8000000000000080, 0x000000000000800A, 0x800000008000000A,
        0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008
    ]

    private static let rotationOffsets: [Int] = [
        0, 1, 62, 28, 27,
        36, 44, 6, 55, 20,
        3, 10, 43, 25, 39,
        41, 45, 15, 21, 8,
        18, 2, 61, 56, 14
    ]

    public static func hash(_ data: Data) -> Data {
        var state = [UInt64](repeating: 0, count: 25)
        var bytes = [UInt8](data)

        // Absorb full blocks
        var offset = 0
        while offset + rateBytes <= bytes.count {
            absorbBlock(bytes: bytes, offset: offset, state: &state)
            keccakF1600(&state)
            offset += rateBytes
        }

        // Pad remaining bytes with Keccak domain 0x01 ... 0x80
        var block = [UInt8](repeating: 0, count: rateBytes)
        let rem = bytes.count - offset
        for i in 0..<rem {
            block[i] = bytes[offset + i]
        }
        block[rem] ^= 0x01
        block[rateBytes - 1] ^= 0x80
        absorbBlock(bytes: block, offset: 0, state: &state)
        keccakF1600(&state)

        // Squeeze 32 bytes
        var out = Data(count: 32)
        for i in 0..<4 {
            let lane = state[i].littleEndian
            for b in 0..<8 {
                out[i * 8 + b] = UInt8((lane >> (b * 8)) & 0xFF)
            }
        }
        return out
    }

    public static func hash(_ string: String) -> Data {
        hash(Data(string.utf8))
    }

    private static func absorbBlock(bytes: [UInt8], offset: Int, state: inout [UInt64]) {
        let lanes = rateBytes / 8
        for i in 0..<lanes {
            var lane: UInt64 = 0
            for b in 0..<8 {
                lane |= UInt64(bytes[offset + i * 8 + b]) << (b * 8)
            }
            state[i] ^= lane
        }
    }

    private static func rotl(_ x: UInt64, _ n: Int) -> UInt64 {
        if n == 0 { return x }
        return (x << n) | (x >> (64 - n))
    }

    private static func keccakF1600(_ state: inout [UInt64]) {
        var b = [UInt64](repeating: 0, count: 25)
        var c = [UInt64](repeating: 0, count: 5)
        var d = [UInt64](repeating: 0, count: 5)

        for rc in roundConstants {
            // Theta
            for x in 0..<5 {
                c[x] = state[x] ^ state[x + 5] ^ state[x + 10] ^ state[x + 15] ^ state[x + 20]
            }
            for x in 0..<5 {
                d[x] = c[(x + 4) % 5] ^ rotl(c[(x + 1) % 5], 1)
            }
            for i in 0..<25 {
                state[i] ^= d[i % 5]
            }

            // Rho and Pi
            for x in 0..<5 {
                for y in 0..<5 {
                    let src = x + 5 * y
                    let dstX = y
                    let dstY = (2 * x + 3 * y) % 5
                    b[dstX + 5 * dstY] = rotl(state[src], rotationOffsets[src])
                }
            }

            // Chi
            for y in 0..<5 {
                let base = 5 * y
                for x in 0..<5 {
                    state[base + x] = b[base + x] ^ ((~b[base + (x + 1) % 5]) & b[base + (x + 2) % 5])
                }
            }

            // Iota
            state[0] ^= rc
        }
    }
}

public extension Data {
    init?(hexString: String) {
        let trimmed = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        let raw = (trimmed.hasPrefix("0x") || trimmed.hasPrefix("0X"))
            ? String(trimmed.dropFirst(2))
            : trimmed
        guard raw.count % 2 == 0 else { return nil }
        var data = Data()
        data.reserveCapacity(raw.count / 2)
        var index = raw.startIndex
        while index < raw.endIndex {
            let next = raw.index(index, offsetBy: 2)
            guard let byte = UInt8(raw[index..<next], radix: 16) else { return nil }
            data.append(byte)
            index = next
        }
        self = data
    }

    var hexString: String {
        map { String(format: "%02x", $0) }.joined()
    }
}
