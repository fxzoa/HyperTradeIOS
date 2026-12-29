import Foundation

public enum HyperliquidAPIError: LocalizedError, Sendable {
    case badHTTPStatus(Int, String)
    case decodingFailed(String)
    case signerNotConfigured

    public var errorDescription: String? {
        switch self {
        case .badHTTPStatus(let code, let body):
            return "Hyperliquid API HTTP \(code): \(body.prefix(200))"
        case .decodingFailed(let detail):
            return "Hyperliquid response decode failed: \(detail)"
        case .signerNotConfigured:
            return "REAL order signing engine is not attached in this build. Register your API/Agent key in Keychain and link the secp256k1/keccak256/msgpack signer package in Xcode."
        }
    }
}

/// Optional L1 action signer contract aligned with Hyperliquid `/exchange`.
/// Attach a concrete signer (secp256k1 + Keccak256 + MessagePack EIP-712 phantomAgent)
/// in the iOS Xcode target to broadcast live signed orders.
public protocol HyperliquidExchangeSigning: Sendable {
    func placeOrder(
        profile: WalletProfile,
        privateKey: String,
        coin: String,
        isBuy: Bool,
        limitPx: Double,
        sz: Double,
        reduceOnly: Bool,
        tif: TimeInForce
    ) async throws

    func cancelOrder(
        profile: WalletProfile,
        privateKey: String,
        coin: String,
        oid: Int64
    ) async throws

    func modifyOrder(
        profile: WalletProfile,
        privateKey: String,
        oid: Int64,
        coin: String,
        isBuy: Bool,
        limitPx: Double,
        sz: Double,
        reduceOnly: Bool,
        tif: TimeInForce
    ) async throws
}

public struct LiveAccountSnapshot: Sendable {
    public let positions: [Position]
    public let openOrders: [OpenOrder]
    public let accountValueUSDC: Double
    public let withdrawableUSDC: Double
    public let totalMarginUsedUSDC: Double
}

public struct MarketContextSnapshot: Sendable, Equatable {
    public let coin: String
    public let markPx: Double
    public let oraclePx: Double
    public let prevDayPx: Double
    public let volume24hUSDC: Double
    public let openInterestUSDC: Double
    public let fundingRatePercent: Double
    public let maxLeverage: Int?
    public let szDecimals: Int?
    public let isDelisted: Bool

    public init(
        coin: String,
        markPx: Double,
        oraclePx: Double,
        prevDayPx: Double,
        volume24hUSDC: Double,
        openInterestUSDC: Double,
        fundingRatePercent: Double,
        maxLeverage: Int? = nil,
        szDecimals: Int? = nil,
        isDelisted: Bool = false
    ) {
        self.coin = coin
        self.markPx = markPx
        self.oraclePx = oraclePx
        self.prevDayPx = prevDayPx
        self.volume24hUSDC = volume24hUSDC
        self.openInterestUSDC = openInterestUSDC
        self.fundingRatePercent = fundingRatePercent
        self.maxLeverage = maxLeverage
        self.szDecimals = szDecimals
        self.isDelisted = isDelisted
    }
}

/// Live Hyperliquid REST client for public market data (`candleSnapshot`, `allMids`)
/// and read-only account queries (`clearinghouseState`, `openOrders`).
public final class HyperliquidInfoClient: @unchecked Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func fetchCandles(
        coin: String,
        interval: String,
        lookbackCount: Int = 60,
        network: HyperliquidNetwork
    ) async throws -> [Candle] {
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        let stepMs = Self.intervalMilliseconds(interval)
        let startMs = nowMs - stepMs * Int64(max(lookbackCount, 20))
        let body: [String: Any] = [
            "type": "candleSnapshot",
            "req": [
                "coin": coin,
                "interval": interval,
                "startTime": startMs,
                "endTime": nowMs
            ]
        ]
        let data = try await postJSON(url: network.infoURL, body: body)
        guard let arr = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw HyperliquidAPIError.decodingFailed("Expected candle array")
        }
        return arr.compactMap { item in
            guard let tMs = (item["t"] as? NSNumber)?.doubleValue,
                  let oStr = item["o"] as? String, let open = Double(oStr),
                  let hStr = item["h"] as? String, let high = Double(hStr),
                  let lStr = item["l"] as? String, let low = Double(lStr),
                  let cStr = item["c"] as? String, let close = Double(cStr),
                  let vStr = item["v"] as? String, let vol = Double(vStr) else {
                return nil
            }
            return Candle(
                time: Date(timeIntervalSince1970: tMs / 1000.0),
                open: open,
                high: high,
                low: low,
                close: close,
                volume: vol
            )
        }
    }

    public func fetchAllMids(network: HyperliquidNetwork) async throws -> [String: Double] {
        let data = try await postJSON(url: network.infoURL, body: ["type": "allMids"])
        guard let dict = try JSONSerialization.jsonObject(with: data) as? [String: String] else {
            throw HyperliquidAPIError.decodingFailed("Expected allMids dictionary")
        }
        var result: [String: Double] = [:]
        result.reserveCapacity(dict.count)
        for (k, v) in dict {
            if let d = Double(v), d.isFinite {
                result[k] = d
            }
        }
        return result
    }

    public func fetchMarketContexts(network: HyperliquidNetwork) async throws -> [String: MarketContextSnapshot] {
        let data = try await postJSON(url: network.infoURL, body: ["type": "metaAndAssetCtxs"])
        guard let arr = try JSONSerialization.jsonObject(with: data) as? [Any],
              arr.count >= 2,
              let meta = arr[0] as? [String: Any],
              let universe = meta["universe"] as? [[String: Any]],
              let ctxs = arr[1] as? [[String: Any]] else {
            throw HyperliquidAPIError.decodingFailed("Expected metaAndAssetCtxs 2-element array")
        }

        let count = min(universe.count, ctxs.count)
        var result: [String: MarketContextSnapshot] = [:]
        result.reserveCapacity(count)

        for i in 0..<count {
            let metaEntry = universe[i]
            guard let coin = metaEntry["name"] as? String else { continue }
            let isDelisted = (metaEntry["isDelisted"] as? Bool) ?? false
            let maxLeverage = (metaEntry["maxLeverage"] as? NSNumber)?.intValue
            let szDecimals = (metaEntry["szDecimals"] as? NSNumber)?.intValue
            let ctx = ctxs[i]
            let markPx = Double((ctx["markPx"] as? String) ?? "") ?? 0
            let oraclePx = Double((ctx["oraclePx"] as? String) ?? "") ?? markPx
            let prevDayPx = Double((ctx["prevDayPx"] as? String) ?? "") ?? 0
            let dayNtlVlm = Double((ctx["dayNtlVlm"] as? String) ?? "") ?? 0
            let openInterest = Double((ctx["openInterest"] as? String) ?? "") ?? 0
            let funding = Double((ctx["funding"] as? String) ?? "") ?? 0
            guard markPx.isFinite, markPx > 0 else { continue }

            let oiPx = (oraclePx.isFinite && oraclePx > 0) ? oraclePx : markPx
            result[coin] = MarketContextSnapshot(
                coin: coin,
                markPx: markPx,
                oraclePx: oiPx,
                prevDayPx: prevDayPx.isFinite ? prevDayPx : 0,
                volume24hUSDC: dayNtlVlm.isFinite ? dayNtlVlm : 0,
                openInterestUSDC: (openInterest * oiPx).isFinite ? (openInterest * oiPx) : 0,
                fundingRatePercent: (funding * 100.0).isFinite ? (funding * 100.0) : 0,
                maxLeverage: maxLeverage,
                szDecimals: szDecimals,
                isDelisted: isDelisted
            )
        }
        return result
    }

    public func fetchLiveAccount(
        userAddress: String,
        network: HyperliquidNetwork,
        mids: [String: Double] = [:]
    ) async throws -> LiveAccountSnapshot {
        async let stateData = postJSON(
            url: network.infoURL,
            body: ["type": "clearinghouseState", "user": userAddress]
        )
        async let ordersData = postJSON(
            url: network.infoURL,
            body: ["type": "openOrders", "user": userAddress]
        )

        let (rawState, rawOrders) = try await (stateData, ordersData)
        guard let stateObj = try JSONSerialization.jsonObject(with: rawState) as? [String: Any] else {
            throw HyperliquidAPIError.decodingFailed("Expected clearinghouseState object")
        }

        let marginSummary = stateObj["marginSummary"] as? [String: Any]
        let accountValue = Double((marginSummary?["accountValue"] as? String) ?? "") ?? 0
        let totalMarginUsed = Double((marginSummary?["totalMarginUsed"] as? String) ?? "") ?? 0
        let withdrawable = Double((stateObj["withdrawable"] as? String) ?? "") ?? 0

        let assetPositions = (stateObj["assetPositions"] as? [[String: Any]]) ?? []
        let parsedPositions = Self.parseLivePositions(from: assetPositions, mids: mids)
        let parsedOrders = Self.parseLiveOpenOrders(from: rawOrders)

        return LiveAccountSnapshot(
            positions: parsedPositions,
            openOrders: parsedOrders,
            accountValueUSDC: accountValue,
            withdrawableUSDC: withdrawable,
            totalMarginUsedUSDC: totalMarginUsed
        )
    }

    private static func parseLivePositions(from assetPositions: [[String: Any]], mids: [String: Double]) -> [Position] {
        var parsedPositions: [Position] = []
        for entry in assetPositions {
            guard let pos = entry["position"] as? [String: Any],
                  let coin = pos["coin"] as? String,
                  let sziStr = pos["szi"] as? String, let szi = Double(sziStr), abs(szi) > 0,
                  let entryStr = pos["entryPx"] as? String, let entryPx = Double(entryStr) else {
                continue
            }
            let levObj = pos["leverage"] as? [String: Any]
            let levVal = (levObj?["value"] as? NSNumber)?.intValue ?? 1
            let levType = (levObj?["type"] as? String) ?? "cross"
            let liqPx = Double((pos["liquidationPx"] as? String) ?? "") ?? 0
            let cumFunding = pos["cumFunding"] as? [String: Any]
            let sinceOpen = Double((cumFunding?["sinceOpen"] as? String) ?? "") ?? 0
            let markPx = mids[coin] ?? entryPx
            parsedPositions.append(
                Position(
                    symbol: "\(coin)-USDC",
                    baseAsset: coin,
                    side: szi >= 0 ? .long : .short,
                    leverage: max(1, levVal),
                    marginMode: levType.lowercased() == "isolated" ? .isolated : .cross,
                    size: abs(szi),
                    entryPrice: entryPx,
                    markPrice: markPx,
                    liquidationPrice: liqPx,
                    fundingPaidUSDC: -sinceOpen
                )
            )
        }
        return parsedPositions
    }

    private static func parseLiveOpenOrders(from rawOrders: Data) -> [OpenOrder] {
        guard let ordersArr = (try? JSONSerialization.jsonObject(with: rawOrders)) as? [[String: Any]] else {
            return []
        }
        var parsedOrders: [OpenOrder] = []
        for item in ordersArr {
            guard let coin = item["coin"] as? String,
                  let sideStr = item["side"] as? String,
                  let pxStr = item["limitPx"] as? String, let px = Double(pxStr),
                  let szStr = item["sz"] as? String, let sz = Double(szStr) else {
                continue
            }
            let reduceOnly = (item["reduceOnly"] as? Bool) ?? false
            let triggerPx = (item["triggerPx"] as? String).flatMap(Double.init)
            let oid = (item["oid"] as? NSNumber)?.int64Value
            let tsMs = (item["timestamp"] as? NSNumber)?.doubleValue ?? (Date().timeIntervalSince1970 * 1000)
            parsedOrders.append(
                OpenOrder(
                    symbol: "\(coin)-USDC",
                    baseAsset: coin,
                    side: sideStr.uppercased() == "B" ? .long : .short,
                    type: .limit,
                    price: px,
                    size: sz,
                    reduceOnly: reduceOnly,
                    tif: .gtc,
                    triggerPrice: triggerPx,
                    createdAt: Date(timeIntervalSince1970: tsMs / 1000.0),
                    exchangeOid: oid
                )
            )
        }
        return parsedOrders
    }

    static func postJSON(url: URL, body: [String: Any], session: URLSession = .shared) async throws -> Data {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 15

        let (data, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw HyperliquidAPIError.badHTTPStatus(http.statusCode, text)
        }
        return data
    }

    private func postJSON(url: URL, body: [String: Any]) async throws -> Data {
        try await Self.postJSON(url: url, body: body, session: session)
    }

    public static func intervalMilliseconds(_ interval: String) -> Int64 {
        switch interval.lowercased() {
        case "1m": return 60_000
        case "5m": return 5 * 60_000
        case "15m": return 15 * 60_000
        case "1h": return 60 * 60_000
        case "4h": return 4 * 60 * 60_000
        case "1d": return 24 * 60 * 60_000
        case "1w": return 7 * 24 * 60 * 60_000
        default: return 60 * 60_000
        }
    }

    public static func apiInterval(for uiTimeframe: String) -> String {
        switch uiTimeframe {
        case "5m": return "5m"
        case "15m": return "15m"
        case "1H": return "1h"
        case "4H": return "4h"
        case "1D": return "1d"
        case "1W": return "1w"
        default: return "1h"
        }
    }
}
