import Foundation

/// Minimal deterministic MessagePack encoder preserving exact map key insertion order,
/// matching `rmp_serde::to_vec_named` used by Hyperliquid L1 action hashing.
public struct MsgPackEncoder {
    public private(set) var buffer = Data()

    public init() {}

    public mutating func writeMapHeader(count: Int) {
        if count <= 15 {
            buffer.append(0x80 | UInt8(count))
        } else if count <= 0xFFFF {
            buffer.append(0xDE)
            writeUInt16BE(UInt16(count))
        } else {
            buffer.append(0xDF)
            writeUInt32BE(UInt32(count))
        }
    }

    public mutating func writeArrayHeader(count: Int) {
        if count <= 15 {
            buffer.append(0x90 | UInt8(count))
        } else if count <= 0xFFFF {
            buffer.append(0xDC)
            writeUInt16BE(UInt16(count))
        } else {
            buffer.append(0xDD)
            writeUInt32BE(UInt32(count))
        }
    }

    public mutating func writeString(_ value: String) {
        let utf8 = Array(value.utf8)
        let len = utf8.count
        if len <= 31 {
            buffer.append(0xA0 | UInt8(len))
        } else if len <= 0xFF {
            buffer.append(0xD9)
            buffer.append(UInt8(len))
        } else if len <= 0xFFFF {
            buffer.append(0xDA)
            writeUInt16BE(UInt16(len))
        } else {
            buffer.append(0xDB)
            writeUInt32BE(UInt32(len))
        }
        buffer.append(contentsOf: utf8)
    }

    public mutating func writeBool(_ value: Bool) {
        buffer.append(value ? 0xC3 : 0xC2)
    }

    public mutating func writeUInt(_ value: UInt64) {
        if value <= 0x7F {
            buffer.append(UInt8(value))
        } else if value <= 0xFF {
            buffer.append(0xCC)
            buffer.append(UInt8(value))
        } else if value <= 0xFFFF {
            buffer.append(0xCD)
            writeUInt16BE(UInt16(value))
        } else if value <= 0xFFFF_FFFF {
            buffer.append(0xCE)
            writeUInt32BE(UInt32(value))
        } else {
            buffer.append(0xCF)
            writeUInt64BE(value)
        }
    }

    private mutating func writeUInt16BE(_ v: UInt16) {
        var be = v.bigEndian
        withUnsafeBytes(of: &be) { buffer.append(contentsOf: $0) }
    }

    private mutating func writeUInt32BE(_ v: UInt32) {
        var be = v.bigEndian
        withUnsafeBytes(of: &be) { buffer.append(contentsOf: $0) }
    }

    private mutating func writeUInt64BE(_ v: UInt64) {
        var be = v.bigEndian
        withUnsafeBytes(of: &be) { buffer.append(contentsOf: $0) }
    }
}
