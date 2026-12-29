import Foundation
import P256K

public struct HyperliquidSignature: Sendable, Equatable {
    public let r: String
    public let s: String
    public let v: Int

    public var jsonDictionary: [String: Any] {
        ["r": r, "s": s, "v": v]
    }
}

public struct AssetMetaInfo: Sendable, Equatable {
    public let assetId: UInt32
    public let szDecimals: Int
}

public enum HyperliquidSignerError: LocalizedError, Sendable {
    case unknownAsset(String)
    case invalidPrice(String)
    case invalidSize(String)
    case invalidPrivateKey
    case exchangeRejected(String)

    public var errorDescription: String? {
        switch self {
        case .unknownAsset(let coin): return "Unknown Hyperliquid perp asset: \(coin)"
        case .invalidPrice(let msg): return "Invalid price: \(msg)"
        case .invalidSize(let msg): return "Invalid size: \(msg)"
        case .invalidPrivateKey: return "Invalid secp256k1 private key."
        case .exchangeRejected(let msg): return "Exchange rejected: \(msg)"
        }
    }
}

private struct RawDigest: Digest {
    let bytes: [UInt8]
    static let byteCount: Int = 32

    func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
        try bytes.withUnsafeBytes(body)
    }
}

/// Concrete Hyperliquid `/exchange` L1 action signer using:
/// - Pure-Swift `MsgPackEncoder` (exact field order)
/// - Pure-Swift `Keccak256` (Ethereum 0x01 padding)
/// - `P256K` (`libsecp256k1` recoverable ECDSA)
public final class HyperliquidExchangeSigner: HyperliquidExchangeSigning, @unchecked Sendable {
    private let session: URLSession
    private let lock = NSLock()
    private var metaCache: [HyperliquidNetwork: [String: AssetMetaInfo]] = [:]

    public init(session: URLSession = .shared) {
        self.session = session
    }

    // MARK: - Formatting rules aligned with hl-trade-rs

    public static func priceDecimals(for px: Double, szDecimals: Int) -> Int {
        guard px.isFinite, px > 0 else { return 2 }
        let maxDecimals = max(0, 6 - szDecimals)
        let mag = Int(floor(log10(abs(px))))
        let sigDecimals = max(0, 4 - mag)
        return min(sigDecimals, maxDecimals)
    }

    public static func formatHLPrice(_ px: Double, szDecimals: Int) throws -> String {
        guard px.isFinite, px > 0 else {
            throw HyperliquidSignerError.invalidPrice("Price must be positive and finite")
        }
        return TrimNumberFormatter.format(px, maxDecimals: priceDecimals(for: px, szDecimals: szDecimals))
    }

    public static func formatHLSize(_ sz: Double, szDecimals: Int) throws -> String {
        guard sz.isFinite, sz > 0 else {
            throw HyperliquidSignerError.invalidSize("Size must be positive and finite")
        }
        let trimmed = TrimNumberFormatter.format(sz, maxDecimals: max(0, szDecimals))
        guard trimmed != "0" else {
            throw HyperliquidSignerError.invalidSize("Order size rounds to 0 with szDecimals=\(szDecimals)")
        }
        return trimmed
    }

    // MARK: - EIP-712 Phantom Agent signing

    public static func computeActionHash(msgpackAction: Data, nonce: UInt64) -> Data {
        var bytes = msgpackAction
        var be = nonce.bigEndian
        withUnsafeBytes(of: &be) { bytes.append(contentsOf: $0) }
        bytes.append(0x00) // no vault address
        return Keccak256.hash(bytes)
    }

    public static func computeAgentEIP712Digest(network: HyperliquidNetwork, connectionId: Data) -> Data {
        let domainTypeHash = Keccak256.hash("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)")
        let nameHash = Keccak256.hash("Exchange")
        let versionHash = Keccak256.hash("1")
        var chainIdWord = Data(repeating: 0, count: 32)
        let chainIdBE = UInt64(1337).bigEndian
        withUnsafeBytes(of: chainIdBE) { ptr in
            chainIdWord.replaceSubrange(24..<32, with: ptr)
        }
        let verifyingContractWord = Data(repeating: 0, count: 32)

        var domainEncoded = Data()
        domainEncoded.append(domainTypeHash)
        domainEncoded.append(nameHash)
        domainEncoded.append(versionHash)
        domainEncoded.append(chainIdWord)
        domainEncoded.append(verifyingContractWord)
        let domainSeparator = Keccak256.hash(domainEncoded)

        let agentTypeHash = Keccak256.hash("Agent(string source,bytes32 connectionId)")
        let sourceHash = Keccak256.hash(network.agentSource)
        var structEncoded = Data()
        structEncoded.append(agentTypeHash)
        structEncoded.append(sourceHash)
        structEncoded.append(connectionId)
        let structHash = Keccak256.hash(structEncoded)

        var digestInput = Data([0x19, 0x01])
        digestInput.append(domainSeparator)
        digestInput.append(structHash)
        return Keccak256.hash(digestInput)
    }

    public static func signL1Action(
        msgpackAction: Data,
        nonce: UInt64,
        network: HyperliquidNetwork,
        privateKeyHex: String
    ) throws -> HyperliquidSignature {
        guard let keyBytes = Data(hexString: privateKeyHex), keyBytes.count == 32 else {
            throw HyperliquidSignerError.invalidPrivateKey
        }
        let privateKey = try P256K.Recovery.PrivateKey(dataRepresentation: keyBytes)
        let connectionId = computeActionHash(msgpackAction: msgpackAction, nonce: nonce)
        let digestData = computeAgentEIP712Digest(network: network, connectionId: connectionId)
        let digest = RawDigest(bytes: Array(digestData))
        let recoverable = try privateKey.signature(for: digest)
        let compact = try recoverable.compactRepresentation
        let rawSig = compact.signature
        guard rawSig.count == 64 else {
            throw HyperliquidSignerError.invalidPrivateKey
        }
        let r = "0x" + rawSig.prefix(32).hexString
        let s = "0x" + rawSig.suffix(32).hexString
        let v = 27 + Int(compact.recoveryId)
        return HyperliquidSignature(r: r, s: s, v: v)
    }

    // MARK: - Wire encoding (exact field order matching hl-trade-rs)

    public static func encodeOrderWire(
        into encoder: inout MsgPackEncoder,
        assetId: UInt32,
        isBuy: Bool,
        limitPx: String,
        sz: String,
        reduceOnly: Bool,
        tif: String
    ) {
        encoder.writeMapHeader(count: 6)
        encoder.writeString("a"); encoder.writeUInt(UInt64(assetId))
        encoder.writeString("b"); encoder.writeBool(isBuy)
        encoder.writeString("p"); encoder.writeString(limitPx)
        encoder.writeString("s"); encoder.writeString(sz)
        encoder.writeString("r"); encoder.writeBool(reduceOnly)
        encoder.writeString("t")
        encoder.writeMapHeader(count: 1)
        encoder.writeString("limit")
        encoder.writeMapHeader(count: 1)
        encoder.writeString("tif"); encoder.writeString(tif)
    }

    public static func encodeOrderAction(
        assetId: UInt32,
        isBuy: Bool,
        limitPx: String,
        sz: String,
        reduceOnly: Bool,
        tif: String
    ) -> Data {
        var enc = MsgPackEncoder()
        enc.writeMapHeader(count: 3)
        enc.writeString("type"); enc.writeString("order")
        enc.writeString("orders")
        enc.writeArrayHeader(count: 1)
        encodeOrderWire(into: &enc, assetId: assetId, isBuy: isBuy, limitPx: limitPx, sz: sz, reduceOnly: reduceOnly, tif: tif)
        enc.writeString("grouping"); enc.writeString("na")
        return enc.buffer
    }

    public static func encodeCancelAction(assetId: UInt32, oid: UInt64) -> Data {
        var enc = MsgPackEncoder()
        enc.writeMapHeader(count: 2)
        enc.writeString("type"); enc.writeString("cancel")
        enc.writeString("cancels")
        enc.writeArrayHeader(count: 1)
        enc.writeMapHeader(count: 2)
        enc.writeString("a"); enc.writeUInt(UInt64(assetId))
        enc.writeString("o"); enc.writeUInt(oid)
        return enc.buffer
    }

    public static func encodeModifyAction(
        oid: UInt64,
        assetId: UInt32,
        isBuy: Bool,
        limitPx: String,
        sz: String,
        reduceOnly: Bool,
        tif: String
    ) -> Data {
        var enc = MsgPackEncoder()
        enc.writeMapHeader(count: 3)
        enc.writeString("type"); enc.writeString("modify")
        enc.writeString("oid"); enc.writeUInt(oid)
        enc.writeString("order")
        encodeOrderWire(into: &enc, assetId: assetId, isBuy: isBuy, limitPx: limitPx, sz: sz, reduceOnly: reduceOnly, tif: tif)
        return enc.buffer
    }

    // MARK: - HyperliquidExchangeSigning

    public func placeOrder(
        profile: WalletProfile,
        privateKey: String,
        coin: String,
        isBuy: Bool,
        limitPx: Double,
        sz: Double,
        reduceOnly: Bool,
        tif: TimeInForce
    ) async throws {
        let meta = try await resolveAssetMeta(coin: coin, network: profile.network)
        let p = try Self.formatHLPrice(limitPx, szDecimals: meta.szDecimals)
        let s = try Self.formatHLSize(sz, szDecimals: meta.szDecimals)
        let tifWire = Self.hlTifString(tif)

        let msgpack = Self.encodeOrderAction(
            assetId: meta.assetId,
            isBuy: isBuy,
            limitPx: p,
            sz: s,
            reduceOnly: reduceOnly,
            tif: tifWire
        )
        let actionJSON: [String: Any] = [
            "type": "order",
            "orders": [[
                "a": meta.assetId,
                "b": isBuy,
                "p": p,
                "s": s,
                "r": reduceOnly,
                "t": ["limit": ["tif": tifWire]]
            ]],
            "grouping": "na"
        ]
        _ = try await postSigned(actionJSON: actionJSON, msgpackAction: msgpack, network: profile.network, privateKey: privateKey)
    }

    public func cancelOrder(
        profile: WalletProfile,
        privateKey: String,
        coin: String,
        oid: Int64
    ) async throws {
        let meta = try await resolveAssetMeta(coin: coin, network: profile.network)
        let unsignedOid = UInt64(max(0, oid))
        let msgpack = Self.encodeCancelAction(assetId: meta.assetId, oid: unsignedOid)
        let actionJSON: [String: Any] = [
            "type": "cancel",
            "cancels": [[
                "a": meta.assetId,
                "o": unsignedOid
            ]]
        ]
        _ = try await postSigned(actionJSON: actionJSON, msgpackAction: msgpack, network: profile.network, privateKey: privateKey)
    }

    public func modifyOrder(
        profile: WalletProfile,
        privateKey: String,
        oid: Int64,
        coin: String,
        isBuy: Bool,
        limitPx: Double,
        sz: Double,
        reduceOnly: Bool,
        tif: TimeInForce
    ) async throws {
        let meta = try await resolveAssetMeta(coin: coin, network: profile.network)
        let p = try Self.formatHLPrice(limitPx, szDecimals: meta.szDecimals)
        let s = try Self.formatHLSize(sz, szDecimals: meta.szDecimals)
        let tifWire = Self.hlTifString(tif)
        let unsignedOid = UInt64(max(0, oid))

        let msgpack = Self.encodeModifyAction(
            oid: unsignedOid,
            assetId: meta.assetId,
            isBuy: isBuy,
            limitPx: p,
            sz: s,
            reduceOnly: reduceOnly,
            tif: tifWire
        )
        let actionJSON: [String: Any] = [
            "type": "modify",
            "oid": unsignedOid,
            "order": [
                "a": meta.assetId,
                "b": isBuy,
                "p": p,
                "s": s,
                "r": reduceOnly,
                "t": ["limit": ["tif": tifWire]]
            ]
        ]
        _ = try await postSigned(actionJSON: actionJSON, msgpackAction: msgpack, network: profile.network, privateKey: privateKey)
    }

    // MARK: - Networking

    private func resolveAssetMeta(coin: String, network: HyperliquidNetwork) async throws -> AssetMetaInfo {
        lock.lock()
        let cached = metaCache[network]?[coin]
        lock.unlock()
        if let cached { return cached }

        var req = URLRequest(url: network.infoURL)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["type": "meta"])
        req.timeoutInterval = 15

        let (data, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw HyperliquidAPIError.badHTTPStatus(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let universe = obj["universe"] as? [[String: Any]] else {
            throw HyperliquidAPIError.decodingFailed("Expected meta.universe array")
        }

        var map: [String: AssetMetaInfo] = [:]
        for (idx, item) in universe.enumerated() {
            if let name = item["name"] as? String {
                let szDec = (item["szDecimals"] as? NSNumber)?.intValue ?? 2
                map[name] = AssetMetaInfo(assetId: UInt32(idx), szDecimals: szDec)
            }
        }

        lock.lock()
        metaCache[network] = map
        lock.unlock()

        guard let found = map[coin] else {
            throw HyperliquidSignerError.unknownAsset(coin)
        }
        return found
    }

    private func postSigned(
        actionJSON: [String: Any],
        msgpackAction: Data,
        network: HyperliquidNetwork,
        privateKey: String
    ) async throws -> [String: Any] {
        let nonce = UInt64(Date().timeIntervalSince1970 * 1000)
        let signature = try Self.signL1Action(
            msgpackAction: msgpackAction,
            nonce: nonce,
            network: network,
            privateKeyHex: privateKey
        )
        let payload: [String: Any] = [
            "action": actionJSON,
            "nonce": nonce,
            "signature": signature.jsonDictionary
        ]

        var req = URLRequest(url: network.exchangeURL)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)
        req.timeoutInterval = 15

        let (data, response) = try await session.data(for: req)
        let text = String(data: data, encoding: .utf8) ?? ""
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw HyperliquidAPIError.badHTTPStatus(http.statusCode, text)
        }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HyperliquidAPIError.decodingFailed("Invalid JSON from /exchange")
        }
        guard (obj["status"] as? String) == "ok" else {
            throw HyperliquidSignerError.exchangeRejected(text)
        }
        return obj
    }

    private static func hlTifString(_ tif: TimeInForce) -> String {
        switch tif {
        case .gtc: return "Gtc"
        case .ioc: return "Ioc"
        case .alo: return "Alo"
        }
    }
}
