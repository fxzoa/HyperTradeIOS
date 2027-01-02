import Foundation

/// Live Hyperliquid REST client for public market data (`candleSnapshot`, `allMids`)
/// and read-only account queries (`clearinghouseState`, `frontendOpenOrders`).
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
        return try HyperliquidInfoParser.parseCandles(from: data)
    }

    public func fetchAllMids(network: HyperliquidNetwork) async throws -> [String: Double] {
        let data = try await postJSON(url: network.infoURL, body: ["type": "allMids"])
        return try HyperliquidInfoParser.parseAllMids(from: data)
    }

    public func fetchMarketContexts(network: HyperliquidNetwork) async throws -> [String: MarketContextSnapshot] {
        let data = try await postJSON(url: network.infoURL, body: ["type": "metaAndAssetCtxs"])
        return try HyperliquidInfoParser.parseMarketContexts(from: data)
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
            body: ["type": "frontendOpenOrders", "user": userAddress]
        )

        let (rawState, rawOrders) = try await (stateData, ordersData)
        guard let stateObj = try JSONSerialization.jsonObject(with: rawState) as? [String: Any] else {
            throw HyperliquidAPIError.decodingFailed("Expected clearinghouseState object")
        }

        let marginSummary = stateObj["marginSummary"] as? [String: Any]
        let accountValue = Self.parseFiniteDouble(marginSummary, key: "accountValue")
        let totalMarginUsed = Self.parseFiniteDouble(marginSummary, key: "totalMarginUsed")
        let withdrawable = Self.parseFiniteDouble(stateObj, key: "withdrawable")

        let assetPositions = (stateObj["assetPositions"] as? [[String: Any]]) ?? []
        let parsedPositions = Self.parseLivePositions(from: assetPositions, mids: mids)
        let parsedOrders = try Self.parseLiveOpenOrders(from: rawOrders)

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
            let liqPx = Self.parseFiniteDouble(pos, key: "liquidationPx")
            let cumFunding = pos["cumFunding"] as? [String: Any]
            let sinceOpen = Self.parseFiniteDouble(cumFunding, key: "sinceOpen")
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

    static func parseLiveOpenOrders(from rawOrders: Data) throws -> [OpenOrder] {
        // An unreadable response must not be shown as "no open orders".
        guard let ordersArr = (try? JSONSerialization.jsonObject(with: rawOrders)) as? [[String: Any]] else {
            throw HyperliquidAPIError.decodingFailed("Expected frontendOpenOrders array")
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
            let isTrigger = (item["isTrigger"] as? Bool) ?? false
            let triggerPx = isTrigger ? (item["triggerPx"] as? String).flatMap(Double.init) : nil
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
                    exchangeOid: oid,
                    isTrigger: isTrigger,
                    orderTypeLabel: item["orderType"] as? String
                )
            )
        }
        return parsedOrders
    }

    public func fetchUserFills(
        userAddress: String,
        network: HyperliquidNetwork,
        lookbackSeconds: TimeInterval = 24 * 60 * 60,
        now: Date = Date()
    ) async throws -> [TradeFill] {
        let since = now.addingTimeInterval(-max(0, lookbackSeconds))
        let startMs = Int64(since.timeIntervalSince1970 * 1000)
        let endMs = Int64(now.timeIntervalSince1970 * 1000)
        let data = try await postJSON(
            url: network.infoURL,
            body: [
                "type": "userFillsByTime",
                "user": userAddress,
                "startTime": startMs,
                "endTime": endMs
            ]
        )
        return Self.parseUserFills(from: data, since: since)
    }

    static func parseUserFills(
        from rawFills: Data,
        maxCount: Int = 0,
        since: Date? = nil
    ) -> [TradeFill] {
        guard let fillsArr = (try? JSONSerialization.jsonObject(with: rawFills)) as? [[String: Any]] else {
            return []
        }
        var parsed: [TradeFill] = []
        parsed.reserveCapacity(fillsArr.count)
        for item in fillsArr {
            guard let coin = item["coin"] as? String,
                  let pxStr = item["px"] as? String, let px = Double(pxStr), px.isFinite,
                  let szStr = item["sz"] as? String, let sz = Double(szStr), sz.isFinite else {
                continue
            }
            let sideStr = (item["side"] as? String ?? "").uppercased()
            let dir = (item["dir"] as? String) ?? ""
            let isLong: Bool
            if dir.localizedCaseInsensitiveContains("Short") {
                isLong = false
            } else if dir.localizedCaseInsensitiveContains("Long") {
                isLong = true
            } else {
                isLong = (sideStr == "B")
            }
            let fee = Self.parseFiniteDouble(item, key: "fee")
            let closedPnL = (item["closedPnl"] as? String).flatMap(Double.init)
            let crossed = (item["crossed"] as? Bool) ?? true
            let tsMs = (item["time"] as? NSNumber)?.doubleValue ?? (Date().timeIntervalSince1970 * 1000)
            let txHash = item["hash"] as? String
            let tid = (item["tid"] as? NSNumber)?.int64Value
            let actionLabel = dir.isEmpty ? (isLong ? "Buy" : "Sell") : dir

            parsed.append(
                TradeFill(
                    symbol: "\(coin)-USDC",
                    baseAsset: coin,
                    side: isLong ? .long : .short,
                    actionLabel: actionLabel,
                    price: px,
                    size: sz,
                    feeUSDC: fee,
                    closedPnLUSDC: closedPnL,
                    role: crossed ? "Taker" : "Maker",
                    timestamp: Date(timeIntervalSince1970: tsMs / 1000.0),
                    txHash: txHash,
                    exchangeTid: tid
                )
            )
        }
        let filtered = since.map { cutoff in parsed.filter { $0.timestamp >= cutoff } } ?? parsed
        let sorted = filtered.sorted { $0.timestamp > $1.timestamp }
        return maxCount > 0 ? Array(sorted.prefix(maxCount)) : sorted
    }

    public func fetchFundingHistory(
        coin: String,
        network: HyperliquidNetwork,
        lookbackSeconds: TimeInterval = 7 * 24 * 60 * 60,
        now: Date = Date()
    ) async throws -> [FundingPoint] {
        let since = now.addingTimeInterval(-max(0, lookbackSeconds))
        let data = try await postJSON(
            url: network.infoURL,
            body: [
                "type": "fundingHistory",
                "coin": coin,
                "startTime": Int64(since.timeIntervalSince1970 * 1000),
                "endTime": Int64(now.timeIntervalSince1970 * 1000)
            ]
        )
        return Self.parseFundingPoints(from: data)
    }

    static func parseFundingPoints(from rawData: Data) -> [FundingPoint] {
        guard let arr = (try? JSONSerialization.jsonObject(with: rawData)) as? [[String: Any]] else {
            return []
        }
        var items: [(timeMs: Double, ratePercent: Double)] = []
        items.reserveCapacity(arr.count)
        for entry in arr {
            guard let tsMs = (entry["time"] as? NSNumber)?.doubleValue,
                  tsMs.isFinite else {
                continue
            }
            let rate = Self.parseFiniteDouble(entry, key: "fundingRate") * 100.0
            items.append((tsMs, rate.isFinite ? rate : 0))
        }
        items.sort { $0.timeMs < $1.timeMs }
        var cumulative = 0.0
        return items.map { item in
            cumulative += item.ratePercent
            return FundingPoint(
                time: Date(timeIntervalSince1970: item.timeMs / 1000.0),
                ratePercent: item.ratePercent,
                cumulativePercent: cumulative
            )
        }
    }

    public func fetchUserFunding(
        userAddress: String,
        network: HyperliquidNetwork,
        lookbackSeconds: TimeInterval = 7 * 24 * 60 * 60,
        now: Date = Date()
    ) async throws -> [FundingPayment] {
        let since = now.addingTimeInterval(-max(0, lookbackSeconds))
        let data = try await postJSON(
            url: network.infoURL,
            body: [
                "type": "userFunding",
                "user": userAddress,
                "startTime": Int64(since.timeIntervalSince1970 * 1000),
                "endTime": Int64(now.timeIntervalSince1970 * 1000)
            ]
        )
        return Self.parseUserFunding(from: data)
    }

    static func parseUserFunding(from rawData: Data) -> [FundingPayment] {
        guard let arr = (try? JSONSerialization.jsonObject(with: rawData)) as? [[String: Any]] else {
            return []
        }
        var parsed: [FundingPayment] = []
        parsed.reserveCapacity(arr.count)
        for entry in arr {
            guard let tsMs = (entry["time"] as? NSNumber)?.doubleValue,
                  tsMs.isFinite,
                  let delta = entry["delta"] as? [String: Any],
                  let coin = delta["coin"] as? String else {
                continue
            }
            if let type = delta["type"] as? String, type != "funding" {
                continue
            }
            let szi = Self.parseFiniteDouble(delta, key: "szi")
            let payment = Self.parseFiniteDouble(delta, key: "usdc")
            let ratePercent = Self.parseFiniteDouble(delta, key: "fundingRate") * 100.0
            parsed.append(
                FundingPayment(
                    baseAsset: coin,
                    side: szi < 0 ? .short : .long,
                    ratePercent: ratePercent.isFinite ? ratePercent : 0,
                    paymentUSDC: payment,
                    positionSize: abs(szi),
                    timestamp: Date(timeIntervalSince1970: tsMs / 1000.0)
                )
            )
        }
        return parsed.sorted { $0.timestamp > $1.timestamp }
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

    private static func parseFiniteDouble(_ dict: [String: Any]?, key: String, fallback: Double = 0) -> Double {
        guard let str = dict?[key] as? String, let value = Double(str), value.isFinite else {
            return fallback
        }
        return value
    }

    public static func intervalMilliseconds(_ interval: String) -> Int64 {
        if interval == "1m" {
            return 60_000
        }
        return (ChartTimeframe.from(apiOrLabel: interval) ?? .h1).milliseconds
    }

    public static func apiInterval(for uiTimeframe: String) -> String {
        (ChartTimeframe(rawValue: uiTimeframe) ?? .h1).apiInterval
    }
}

private enum HyperliquidInfoParser {
    static func parseCandles(from data: Data) throws -> [Candle] {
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

    static func parseAllMids(from data: Data) throws -> [String: Double] {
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

    static func parseMarketContexts(from data: Data) throws -> [String: MarketContextSnapshot] {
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
            let markPx = parseFiniteDouble(ctx, key: "markPx")
            let oraclePx = parseFiniteDouble(ctx, key: "oraclePx", fallback: markPx)
            let prevDayPx = parseFiniteDouble(ctx, key: "prevDayPx")
            let dayNtlVlm = parseFiniteDouble(ctx, key: "dayNtlVlm")
            let openInterest = parseFiniteDouble(ctx, key: "openInterest")
            let funding = parseFiniteDouble(ctx, key: "funding")
            guard markPx > 0 else { continue }

            let oiPx = oraclePx > 0 ? oraclePx : markPx
            let openInterestUSDC = openInterest * oiPx
            let fundingRatePercent = funding * 100.0
            result[coin] = MarketContextSnapshot(
                coin: coin,
                markPx: markPx,
                oraclePx: oiPx,
                prevDayPx: prevDayPx,
                volume24hUSDC: dayNtlVlm,
                openInterestUSDC: openInterestUSDC.isFinite ? openInterestUSDC : 0,
                fundingRatePercent: fundingRatePercent.isFinite ? fundingRatePercent : 0,
                maxLeverage: maxLeverage,
                szDecimals: szDecimals,
                isDelisted: isDelisted
            )
        }
        return result
    }

    private static func parseFiniteDouble(_ dict: [String: Any], key: String, fallback: Double = 0) -> Double {
        if let num = dict[key] as? NSNumber {
            let value = num.doubleValue
            return value.isFinite ? value : fallback
        }
        if let str = dict[key] as? String, let value = Double(str), value.isFinite {
            return value
        }
        return fallback
    }
}
