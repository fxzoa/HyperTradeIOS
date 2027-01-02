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
    case outcomeUnknown(String)

    public var errorDescription: String? {
        switch self {
        case .unknownAsset(let coin): return "Unknown Hyperliquid perp asset: \(coin)"
        case .invalidPrice(let msg): return "Invalid price: \(msg)"
        case .invalidSize(let msg): return "Invalid size: \(msg)"
        case .invalidPrivateKey: return "Invalid secp256k1 private key."
        case .exchangeRejected(let msg): return "Exchange rejected: \(msg)"
        case .outcomeUnknown(let msg): return "Result unknown: \(msg)"
        }
    }
}

struct RawDigest: Digest {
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



    public func placeOrder(
        profile: WalletProfile,
        privateKey: String,
        coin: String,
        isBuy: Bool,
        limitPx: Double,
        sz: Double,
        reduceOnly: Bool,
        tif: TimeInForce
    ) async throws -> ExchangeOrderOutcome {
        let meta = try await resolveAssetMeta(coin: coin, network: profile.network)
        let action = try Self.orderAction(meta: meta, isBuy: isBuy, limitPx: limitPx, sz: sz, reduceOnly: reduceOnly, tif: tif)
        return try await postSigned(actionJSON: action.json, msgpackAction: action.msgpack, network: profile.network, privateKey: privateKey)
    }

    public func cancelOrder(
        profile: WalletProfile,
        privateKey: String,
        coin: String,
        oid: Int64
    ) async throws -> ExchangeOrderOutcome {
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
        return try await postSigned(actionJSON: actionJSON, msgpackAction: msgpack, network: profile.network, privateKey: privateKey)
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
    ) async throws -> ExchangeOrderOutcome {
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
        return try await postSigned(actionJSON: actionJSON, msgpackAction: msgpack, network: profile.network, privateKey: privateKey)
    }

    public func placeTriggerStopOrder(
        profile: WalletProfile,
        privateKey: String,
        coin: String,
        isBuy: Bool,
        triggerPx: Double,
        sz: Double,
        reduceOnly: Bool
    ) async throws -> ExchangeOrderOutcome {
        let meta = try await resolveAssetMeta(coin: coin, network: profile.network)
        let action = try Self.triggerStopAction(
            meta: meta,
            isBuy: isBuy,
            triggerPx: triggerPx,
            sz: sz,
            reduceOnly: reduceOnly,
            slippageBps: profile.slippageBps
        )
        return try await postSigned(actionJSON: action.json, msgpackAction: action.msgpack, network: profile.network, privateKey: privateKey)
    }

    // MARK: - Action building

    static func orderAction(
        meta: AssetMetaInfo,
        isBuy: Bool,
        limitPx: Double,
        sz: Double,
        reduceOnly: Bool,
        tif: TimeInForce
    ) throws -> (json: [String: Any], msgpack: Data) {
        let p = try formatHLPrice(limitPx, szDecimals: meta.szDecimals)
        let s = try formatHLSize(sz, szDecimals: meta.szDecimals)
        let tifWire = hlTifString(tif)

        let msgpack = encodeOrderAction(
            assetId: meta.assetId,
            isBuy: isBuy,
            limitPx: p,
            sz: s,
            reduceOnly: reduceOnly,
            tif: tifWire
        )
        let json: [String: Any] = [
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
        return (json, msgpack)
    }

    static func triggerStopAction(
        meta: AssetMetaInfo,
        isBuy: Bool,
        triggerPx: Double,
        sz: Double,
        reduceOnly: Bool,
        slippageBps: Int
    ) throws -> (json: [String: Any], msgpack: Data) {
        let tPx = try formatHLPrice(triggerPx, szDecimals: meta.szDecimals)
        let execPx = OrderRequest.slippageLimitPrice(refPrice: triggerPx, isBuy: isBuy, slippageBps: slippageBps)
        let p = try formatHLPrice(execPx, szDecimals: meta.szDecimals)
        let s = try formatHLSize(sz, szDecimals: meta.szDecimals)

        let msgpack = encodeTriggerOrderAction(
            assetId: meta.assetId,
            isBuy: isBuy,
            limitPx: p,
            sz: s,
            reduceOnly: reduceOnly,
            triggerPx: tPx
        )
        let json: [String: Any] = [
            "type": "order",
            "orders": [[
                "a": meta.assetId,
                "b": isBuy,
                "p": p,
                "s": s,
                "r": reduceOnly,
                "t": [
                    "trigger": [
                        "isMarket": true,
                        "triggerPx": tPx,
                        "tpsl": "sl"
                    ]
                ]
            ]],
            "grouping": "na"
        ]
        return (json, msgpack)
    }

    // MARK: - Response

    /// Shapes follow the order and cancel examples of the official `/exchange` documentation.
    /// A top-level "ok" alone is not success: rejections arrive in `response.data.statuses`.
    static func parseExchangeResponse(_ data: Data) throws -> ExchangeOrderOutcome {
        let text = String(data: data, encoding: .utf8) ?? ""
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let status = obj["status"] as? String else {
            throw HyperliquidSignerError.outcomeUnknown("Unreadable response from /exchange: \(text.prefix(200))")
        }
        guard status == "ok" else {
            throw HyperliquidSignerError.exchangeRejected((obj["response"] as? String) ?? text)
        }

        let body = (obj["response"] as? [String: Any])?["data"] as? [String: Any]
        let statuses = (body?["statuses"] as? [Any]) ?? []
        if let message = statuses.compactMap({ ($0 as? [String: Any])?["error"] as? String }).first {
            throw HyperliquidSignerError.exchangeRejected(message)
        }

        if let first = statuses.first as? String {
            return first == "success" ? .success : .unconfirmed
        }
        guard let first = statuses.first as? [String: Any] else { return .unconfirmed }
        if let filled = first["filled"] as? [String: Any],
           let totalSz = (filled["totalSz"] as? String).flatMap(Double.init),
           let avgPx = (filled["avgPx"] as? String).flatMap(Double.init) {
            return .filled(totalSz: totalSz, avgPx: avgPx)
        }
        if let resting = first["resting"] as? [String: Any],
           let oid = (resting["oid"] as? NSNumber)?.int64Value {
            return .resting(oid: oid)
        }
        return .unconfirmed
    }

    // MARK: - Networking

    private func resolveAssetMeta(coin: String, network: HyperliquidNetwork) async throws -> AssetMetaInfo {
        lock.lock()
        let cached = metaCache[network]?[coin]
        lock.unlock()
        if let cached { return cached }

        let data = try await HyperliquidInfoClient.postJSON(
            url: network.infoURL,
            body: ["type": "meta"],
            session: session
        )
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
    ) async throws -> ExchangeOrderOutcome {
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

        // A failure from here on does not prove that the exchange never received the action.
        let data: Data
        do {
            data = try await HyperliquidInfoClient.postJSON(
                url: network.exchangeURL,
                body: payload,
                session: session
            )
        } catch {
            throw HyperliquidSignerError.outcomeUnknown(error.localizedDescription)
        }
        return try Self.parseExchangeResponse(data)
    }

    private static func hlTifString(_ tif: TimeInForce) -> String {
        switch tif {
        case .gtc: return "Gtc"
        case .ioc: return "Ioc"
        case .alo: return "Alo"
        }
    }
}
