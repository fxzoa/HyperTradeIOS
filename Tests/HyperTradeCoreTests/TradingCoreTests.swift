import XCTest
@testable import HyperTradeCore
import HyperTradeTestSupport

final class TradingCoreTests: XCTestCase {
    func testRingBufferOverwritesOldestInOrder() {
        var buffer = RingBuffer<Int>(capacity: 3)
        buffer.append(1)
        buffer.append(2)
        buffer.append(3)
        buffer.append(4)
        XCTAssertEqual(buffer.count, 3)
        XCTAssertEqual(buffer.snapshot(), [2, 3, 4])
    }

    func testPositionShortPnLAndROE() {
        let pos = Position(
            symbol: "INIT-USDC",
            baseAsset: "INIT",
            side: .short,
            leverage: 3,
            size: 9433,
            entryPrice: 0.23322,
            markPrice: 0.22764,
            liquidationPrice: 0.76892,
            fundingPaidUSDC: -120.0
        )
        XCTAssertEqual(pos.unrealizedPnL, 52.63614, accuracy: 0.01)
        XCTAssertGreaterThan(pos.roePercent, 7.0)
    }

    func testApplyMarketContextsComputes24hChangeFromPrevDayPx() async {
        let engine = SeedFixtures.makeEngine()
        let snap1 = await engine.applyMarketContexts([
            "VVV": MarketContextSnapshot(
                coin: "VVV",
                markPx: 11.70,
                oraclePx: 11.71,
                prevDayPx: 10.00,
                volume24hUSDC: 55_000_000,
                openInterestUSDC: 21_000_000,
                fundingRatePercent: 0.0025
            )
        ])
        guard let vvv1 = snap1.markets.first(where: { $0.baseAsset == "VVV" }) else {
            return XCTFail("Expected VVV market")
        }
        XCTAssertEqual(vvv1.change24h, 1.70, accuracy: 0.0001)
        XCTAssertEqual(vvv1.change24hPercent, 17.0, accuracy: 0.001)
        XCTAssertEqual(vvv1.volume24hUSDC, 55_000_000, accuracy: 0.01)
        XCTAssertEqual(vvv1.openInterestUSDC, 21_000_000, accuracy: 0.01)
        XCTAssertEqual(vvv1.fundingRatePercent, 0.0025, accuracy: 0.00001)

        // Subsequent WebSocket mid update must keep change24hPercent anchored to prevDayPx (10.00)
        let snap2 = await engine.applyLiveMids(["VVV": 12.00], tickSize: 0.001, updateOrderBook: false)
        guard let vvv2 = snap2.markets.first(where: { $0.baseAsset == "VVV" }) else {
            return XCTFail("Expected VVV market")
        }
        XCTAssertEqual(vvv2.change24h, 2.00, accuracy: 0.0001)
        XCTAssertEqual(vvv2.change24hPercent, 20.0, accuracy: 0.001)
    }

    func testApplyMarketContextsAddsAllPerpsExcludesDelistedAndSortsByVolume() async {
        let engine = SeedFixtures.makeEngine()
        let before = await engine.currentSnapshot()
        let snap = await engine.applyMarketContexts([
            "ARB": MarketContextSnapshot(
                coin: "ARB",
                markPx: 1.25,
                oraclePx: 1.25,
                prevDayPx: 1.00,
                volume24hUSDC: 9_999_999_999,
                openInterestUSDC: 120_000_000,
                fundingRatePercent: 0.0012,
                maxLeverage: 20,
                szDecimals: 1,
                isDelisted: false
            ),
            "OLD": MarketContextSnapshot(
                coin: "OLD",
                markPx: 0.50,
                oraclePx: 0.50,
                prevDayPx: 0.50,
                volume24hUSDC: 500_000,
                openInterestUSDC: 100_000,
                fundingRatePercent: 0.0,
                maxLeverage: 3,
                szDecimals: 0,
                isDelisted: true
            ),
            "BTC": MarketContextSnapshot(
                coin: "BTC",
                markPx: 95000,
                oraclePx: 95010,
                prevDayPx: 94000,
                volume24hUSDC: 3_000_000_000,
                openInterestUSDC: 2_500_000_000,
                fundingRatePercent: 0.0015,
                maxLeverage: 50,
                szDecimals: 5,
                isDelisted: false
            )
        ])

        XCTAssertEqual(snap.markets.count, before.markets.count + 1)
        XCTAssertNil(snap.markets.first(where: { $0.baseAsset == "OLD" }))
        XCTAssertEqual(snap.markets.first?.baseAsset, "ARB")
        XCTAssertEqual(snap.markets.first?.category, "Layer 2")
        XCTAssertEqual(snap.markets.first?.maxLeverage, 20)
        XCTAssertEqual(snap.markets.first?.priceDecimals, 4)

        // Existing seed market keeps its category/favorite while updating maxLeverage
        let btc = snap.markets.first(where: { $0.baseAsset == "BTC" })
        XCTAssertEqual(btc?.category, "Layer 1")
        XCTAssertEqual(btc?.isFavorite, true)
        XCTAssertEqual(btc?.maxLeverage, 50)
    }

    func testUserPreferencesPersistenceAndDynamicFavoriteRestoration() async {
        let suiteName = "com.hypertrade.prefs.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefsStore = UserPreferencesStore(defaults: defaults)
        var settings = SettingsState()
        settings.orderConfirm = false
        settings.showPnl = false
        let saved = UserPreferences(
            favoriteSymbols: ["ARB-USDC", "SOL-USDC"],
            language: .en,
            isDarkMode: false,
            settings: settings,
            activeTimeframe: "4H",
            chartStyle: .heikinAshi,
            showMA: true,
            showBB: true,
            lastSelectedSymbol: "ARB-USDC"
        )
        prefsStore.save(saved)
        let loaded = prefsStore.load()
        XCTAssertEqual(loaded, saved)

        let engine = SeedFixtures.makeEngine()
        let before = await engine.applyPreferences(
            favoriteSymbols: loaded.favoriteSymbols,
            activeSymbol: loaded.lastSelectedSymbol,
            activeTimeframe: loaded.activeTimeframe
        )
        XCTAssertEqual(before.activeTimeframe, "4H")
        XCTAssertEqual(before.markets.first(where: { $0.symbol == "SOL-USDC" })?.isFavorite, true)
        XCTAssertEqual(before.markets.first(where: { $0.symbol == "BTC-USDC" })?.isFavorite, false)

        // When dynamic PERPs arrive later, both favorite flag and pending active symbol apply
        let after = await engine.applyMarketContexts([
            "ARB": MarketContextSnapshot(
                coin: "ARB",
                markPx: 1.25,
                oraclePx: 1.25,
                prevDayPx: 1.00,
                volume24hUSDC: 500_000_000,
                openInterestUSDC: 90_000_000,
                fundingRatePercent: 0.001,
                maxLeverage: 20,
                szDecimals: 1,
                isDelisted: false
            )
        ])
        XCTAssertEqual(after.markets.first(where: { $0.symbol == "ARB-USDC" })?.isFavorite, true)
        XCTAssertEqual(after.activeTicker.symbol, "ARB-USDC")
    }

    func testActorSwitchesMarketAndCancelsOrder() async {
        let engine = SeedFixtures.makeEngine()
        let switched = await engine.selectMarket(symbol: "BTC-USDC", tickSize: 1.0)
        XCTAssertEqual(switched.activeTicker.symbol, "BTC-USDC")
        XCTAssertTrue(switched.candles.isEmpty)

        let beforeCount = switched.openOrders.count
        let afterPlace = await engine.placeOrder(
            side: .long,
            type: .limit,
            price: 90000,
            size: 0.1,
            reduceOnly: false,
            tif: .gtc
        )
        XCTAssertEqual(afterPlace.openOrders.count, beforeCount + 1)

        if let newestId = afterPlace.openOrders.first?.id {
            let afterCancel = await engine.cancelOrder(id: newestId)
            XCTAssertEqual(afterCancel.openOrders.count, beforeCount)
            XCTAssertEqual(afterCancel.orderHistory.first?.status, "Canceled")
        } else {
            XCTFail("Expected inserted order")
        }
    }

    func testReduceOnlyRejectsSameSideAndClampsOppositeSide() async {
        let engine = SeedFixtures.makeEngine()
        let before = await engine.currentSnapshot()
        let initialOrderCount = before.openOrders.count

        // INIT-USDC seeded position is SHORT 9433; same-side reduceOnly SHORT must be rejected
        let afterRejected = await engine.placeOrder(
            side: .short,
            type: .limit,
            price: 0.25,
            size: 100,
            reduceOnly: true,
            tif: .gtc
        )
        XCTAssertEqual(afterRejected.openOrders.count, initialOrderCount)

        // Opposite-side reduceOnly LONG larger than 9433 must clamp to 9433
        let afterClamped = await engine.placeOrder(
            side: .long,
            type: .limit,
            price: 0.21,
            size: 20000,
            reduceOnly: true,
            tif: .gtc
        )
        XCTAssertEqual(afterClamped.openOrders.count, initialOrderCount + 1)
        XCTAssertEqual(afterClamped.openOrders.first?.size ?? 0, 9433, accuracy: 0.0001)
    }

    func testTimeframeSwitchAndPositionOrderActions() async {
        let engine = SeedFixtures.makeEngine()
        let basePrice = 0.22843
        _ = await engine.selectTimeframe("1H")
        let snap1H = await engine.replaceCandles(SeedFixtures.candles(basePrice: basePrice, timeframe: "1H"), timeframe: "1H")
        _ = await engine.selectTimeframe("1D")
        let snap1D = await engine.replaceCandles(SeedFixtures.candles(basePrice: basePrice, timeframe: "1D"), timeframe: "1D")
        XCTAssertEqual(snap1D.activeTimeframe, "1D")
        XCTAssertNotEqual(snap1H.candles.first?.close, snap1D.candles.first?.close)

        guard let pos = snap1D.positions.first else {
            return XCTFail("Expected seeded position")
        }
        let afterLimitClose = await engine.limitClosePosition(id: pos.id, price: pos.markPrice * 1.05, size: 100)
        XCTAssertTrue(afterLimitClose.openOrders.first?.reduceOnly ?? false)

        let afterTrailing = await engine.setTrailingStop(id: pos.id, callbackPercent: 2.0)
        XCTAssertNotNil(afterTrailing.openOrders.first?.triggerPrice)

        let afterReverse = await engine.reversePosition(id: pos.id)
        XCTAssertEqual(afterReverse.positions.first?.side, pos.side == .long ? .short : .long)

        if let order = afterReverse.openOrders.first {
            let afterModify = await engine.modifyOrder(id: order.id, newPrice: 999.5, newSize: 42.0)
            let updated = afterModify.openOrders.first(where: { $0.id == order.id })
            XCTAssertEqual(updated?.price, 999.5)
            XCTAssertEqual(updated?.size, 42.0)
        }
    }

    func testOrderBookGroupingAndRegroupPreservesLevels() async {
        let raw = OrderBookSnapshot(
            symbol: "BTC-USDC",
            midPrice: 48156,
            asks: [
                OrderBookLevel(side: .short, price: 48161, sizeUSDC: 1000, depthRatio: 0.5),
                OrderBookLevel(side: .short, price: 48169, sizeUSDC: 2000, depthRatio: 1.0),
                OrderBookLevel(side: .short, price: 48172, sizeUSDC: 500, depthRatio: 0.25)
            ],
            bids: [
                OrderBookLevel(side: .long, price: 48155, sizeUSDC: 1200, depthRatio: 0.6),
                OrderBookLevel(side: .long, price: 48151, sizeUSDC: 800, depthRatio: 0.4),
                OrderBookLevel(side: .long, price: 48149, sizeUSDC: 900, depthRatio: 0.45)
            ]
        )
        let engine = TradingEngineActor(
            markets: [
                MarketTicker(
                    symbol: "BTC-USDC", baseAsset: "BTC", category: "Layer 1", maxLeverage: 40,
                    markPrice: 48156, oraclePrice: 48156, volume24hUSDC: 1_000_000,
                    openInterestUSDC: 500_000, fundingRatePercent: 0.01,
                    change24h: 0, change24hPercent: 0, priceDecimals: 0, isFavorite: false
                )
            ],
            activeSymbol: "BTC-USDC"
        )
        let grouped10 = await engine.applyLiveOrderBook(raw, tickSize: 10).orderBook
        XCTAssertEqual(grouped10.asks.count, 5)
        XCTAssertEqual(grouped10.asks.last?.price, 48170)
        XCTAssertEqual(grouped10.asks.last?.sizeUSDC, 3000)
        XCTAssertEqual(grouped10.asks.first?.price, 48210)
        XCTAssertEqual(grouped10.asks.first?.sizeUSDC, 0)
        XCTAssertEqual(grouped10.bids.count, 5)
        XCTAssertEqual(grouped10.bids.first?.price, 48150)
        XCTAssertEqual(grouped10.bids.first?.sizeUSDC, 2000)
        XCTAssertEqual(grouped10.bids.last?.price, 48110)
        XCTAssertEqual(grouped10.bids.last?.sizeUSDC, 0)

        let regrouped1 = await engine.regroupOrderBook(tickSize: 1).orderBook
        XCTAssertEqual(regrouped1.asks.count, 5)
        XCTAssertEqual(regrouped1.bids.count, 5)
    }

    func testLiveAccountSeparatesWithdrawableFromFreeMarginFallback() async {
        let engine = TradingEngineActor()
        let live = LiveAccountSnapshot(
            positions: [],
            openOrders: [],
            accountValueUSDC: 1000,
            withdrawableUSDC: 0,
            totalMarginUsedUSDC: 250
        )
        let snapshot = await engine.applyLiveAccount(live)
        XCTAssertEqual(snapshot.account.availableUSDC, 750, accuracy: 0.001)
        XCTAssertEqual(snapshot.account.withdrawableUSDC, 0, accuracy: 0.001)
    }

    func testL10nLedgerTabsLocalizedWithoutEnglishFallback() {
        XCTAssertEqual(L10n.text(.ledgerOpenOrders, lang: .ja), "注文")
        XCTAssertEqual(L10n.text(.ledgerTradeHistory, lang: .ja), "約定履歴")
        XCTAssertEqual(L10n.text(.ledgerFundingHistory, lang: .ja), "資金調達")
        XCTAssertEqual(L10n.text(.ledgerOpenOrders, lang: .zhHans), "委托")
        XCTAssertEqual(L10n.text(.ledgerTradeHistory, lang: .zhHans), "成交记录")
        XCTAssertEqual(L10n.text(.ledgerFundingHistory, lang: .zhHans), "资金费率")
        XCTAssertEqual(L10n.text(.cancel, lang: .zhHans), "取消")
        XCTAssertEqual(L10n.text(.filterMarket, lang: .zhHans), "市场")
    }

    func testParseGroupedHandlesCommaAndInvalidInputs() {
        XCTAssertEqual(TrimNumberFormatter.parseGrouped("1,200.50"), 1200.5, accuracy: 0.0001)
        XCTAssertEqual(TrimNumberFormatter.parseGrouped("48,156"), 48156, accuracy: 0.0001)
        XCTAssertEqual(TrimNumberFormatter.parseGrouped(" 99.25 "), 99.25, accuracy: 0.0001)
        XCTAssertEqual(TrimNumberFormatter.parseGrouped(""), 0)
        XCTAssertEqual(TrimNumberFormatter.parseGrouped("abc"), 0)
    }

    func testPriceFlashDirectionDetection() {
        XCTAssertEqual(PriceFlashDirection.detect(previous: nil, current: 100), .none)
        XCTAssertEqual(PriceFlashDirection.detect(previous: 100, current: 100), .none)
        XCTAssertEqual(PriceFlashDirection.detect(previous: 100, current: 101.5), .up)
        XCTAssertEqual(PriceFlashDirection.detect(previous: 100, current: 99.5), .down)
        XCTAssertEqual(PriceFlashDirection.detect(previous: 0, current: 100), .none)
        XCTAssertEqual(PriceFlashDirection.detect(previous: 100, current: 0), .none)
        XCTAssertEqual(PriceFlashDirection.detect(previous: 100, current: .nan), .none)
        XCTAssertEqual(PriceFlashConfig.durationNanoseconds, 600_000_000)
    }

    func testUserPreferencesPersistsMarketSortSettings() {
        let suiteName = "HyperTradeCoreTests.SortPrefs.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Failed to create isolated UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = UserPreferencesStore(defaults: defaults, key: "testPrefs")
        var prefs = store.load()
        XCTAssertNil(prefs.marketSortColumn)
        XCTAssertNil(prefs.marketSortAscending)

        prefs.marketSortColumn = .change24h
        prefs.marketSortAscending = true
        store.save(prefs)

        let reloaded = store.load()
        XCTAssertEqual(reloaded.marketSortColumn, .change24h)
        XCTAssertEqual(reloaded.marketSortAscending, true)
    }

    @MainActor
    func testDynamicTickOptionsAndDefault() {
        let store = TradingStore()
        func makeTicker(_ symbol: String, _ base: String, price: Double, decimals: Int) -> MarketTicker {
            MarketTicker(
                symbol: symbol, baseAsset: base, category: "Layer 1", maxLeverage: 20,
                markPrice: price, oraclePrice: price, volume24hUSDC: 1_000_000,
                openInterestUSDC: 500_000, fundingRatePercent: 0.01,
                change24h: 0, change24hPercent: 0, priceDecimals: decimals, isFavorite: false
            )
        }

        let btc = makeTicker("BTC-USDC", "BTC", price: 90000, decimals: 1)
        let btcTicks = store.tickOptions(for: btc)
        XCTAssertEqual(btcTicks.count, 3)
        XCTAssertEqual(btcTicks[0], 1000, accuracy: 1e-9)
        XCTAssertEqual(btcTicks[1], 100, accuracy: 1e-9)
        XCTAssertEqual(btcTicks[2], 10, accuracy: 1e-9)
        XCTAssertEqual(store.defaultTickSize(for: btc), 100, accuracy: 1e-9)

        let eth = makeTicker("ETH-USDC", "ETH", price: 1570, decimals: 2)
        let ethTicks = store.tickOptions(for: eth)
        XCTAssertEqual(ethTicks[0], 10, accuracy: 1e-9)
        XCTAssertEqual(ethTicks[1], 1, accuracy: 1e-9)
        XCTAssertEqual(ethTicks[2], 0.1, accuracy: 1e-9)

        let doge = makeTicker("DOGE-USDC", "DOGE", price: 0.22, decimals: 5)
        let dogeTicks = store.tickOptions(for: doge)
        XCTAssertEqual(dogeTicks[0], 0.001, accuracy: 1e-9)
        XCTAssertEqual(dogeTicks[1], 0.0001, accuracy: 1e-9)
        XCTAssertEqual(dogeTicks[2], 0.00001, accuracy: 1e-9)

        XCTAssertEqual(store.tickDecimals(for: 0.000001), 6)
    }

    func testParseUserFillsMapsFieldsAndSortsNewestFirst() {
        let json = """
        [
          {
            "coin": "STRK",
            "px": "0.06530",
            "sz": "12311.1",
            "side": "A",
            "time": 1798622677000,
            "dir": "Open Short",
            "closedPnl": "-0.12",
            "fee": "0.12",
            "crossed": true,
            "hash": "0xabc123",
            "tid": 1001
          },
          {
            "coin": "ETH",
            "px": "2000.0",
            "sz": "0.5",
            "side": "B",
            "time": 1798623000000,
            "dir": "Open Long",
            "closedPnl": "0.0",
            "fee": "0.05",
            "crossed": false,
            "hash": "0xdef456",
            "tid": 1002
          }
        ]
        """.data(using: .utf8)!

        let fills = HyperliquidInfoClient.parseUserFills(from: json)
        XCTAssertEqual(fills.count, 2)
        XCTAssertEqual(fills[0].baseAsset, "ETH")
        XCTAssertEqual(fills[0].side, .long)
        XCTAssertEqual(fills[0].role, "Maker")
        XCTAssertEqual(fills[0].txHash, "0xdef456")
        XCTAssertEqual(fills[0].exchangeTid, 1002)

        XCTAssertEqual(fills[1].baseAsset, "STRK")
        XCTAssertEqual(fills[1].side, .short)
        XCTAssertEqual(fills[1].actionLabel, "Open Short")
        XCTAssertEqual(fills[1].role, "Taker")
        XCTAssertEqual(fills[1].closedPnLUSDC ?? 0, -0.12, accuracy: 0.001)
        XCTAssertEqual(fills[1].feeUSDC, 0.12, accuracy: 0.001)

        let capped = HyperliquidInfoClient.parseUserFills(from: json, maxCount: 1)
        XCTAssertEqual(capped.count, 1)
        XCTAssertEqual(capped[0].baseAsset, "ETH")

        let cutoff = Date(timeIntervalSince1970: 1_798_622_900)
        let filtered = HyperliquidInfoClient.parseUserFills(from: json, since: cutoff)
        XCTAssertEqual(filtered.count, 1)
        XCTAssertEqual(filtered[0].baseAsset, "ETH")
    }

    func testParseFundingPointsSortsAscendingAndComputesCumulative() {
        let json = """
        [
          { "coin": "STRK", "fundingRate": "0.00002", "time": 1798632000000 },
          { "coin": "STRK", "fundingRate": "-0.00001", "time": 1798628400000 }
        ]
        """.data(using: .utf8)!

        let points = HyperliquidInfoClient.parseFundingPoints(from: json)
        XCTAssertEqual(points.count, 2)
        XCTAssertEqual(points[0].ratePercent, -0.001, accuracy: 1e-6)
        XCTAssertEqual(points[0].cumulativePercent, -0.001, accuracy: 1e-6)
        XCTAssertEqual(points[1].ratePercent, 0.002, accuracy: 1e-6)
        XCTAssertEqual(points[1].cumulativePercent, 0.001, accuracy: 1e-6)
    }

    func testFreshFillsReturnsOnlyUnknownRecentFillsOldestFirst() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func fill(tid: Int64?, ageSeconds: TimeInterval) -> TradeFill {
            TradeFill(
                symbol: "ETH-USDC",
                baseAsset: "ETH",
                side: .long,
                actionLabel: "Open Long",
                price: 2000,
                size: 1,
                feeUSDC: 0.1,
                role: "Taker",
                timestamp: now.addingTimeInterval(-ageSeconds),
                exchangeTid: tid
            )
        }
        let fills = [
            fill(tid: 1, ageSeconds: 10),
            fill(tid: 2, ageSeconds: 20),
            fill(tid: 3, ageSeconds: 4000),
            fill(tid: nil, ageSeconds: 5)
        ]

        let fresh = TradingStore.freshFills(from: fills, known: [1], now: now, window: 300)
        XCTAssertEqual(fresh.compactMap(\.exchangeTid), [2])
    }

    func testParseUserFundingMapsFieldsAndSortsNewestFirst() {
        let json = """
        [
          {
            "time": 1798628400000,
            "hash": "0x111",
            "delta": { "type": "funding", "coin": "ALGO", "usdc": "0.05", "szi": "-8197.0", "fundingRate": "0.0000125" }
          },
          {
            "time": 1798632000000,
            "hash": "0x222",
            "delta": { "type": "funding", "coin": "ZEC", "usdc": "0.1908", "szi": "-15.15", "fundingRate": "0.000013" }
          }
        ]
        """.data(using: .utf8)!

        let payments = HyperliquidInfoClient.parseUserFunding(from: json)
        XCTAssertEqual(payments.count, 2)
        XCTAssertEqual(payments[0].baseAsset, "ZEC")
        XCTAssertEqual(payments[0].side, .short)
        XCTAssertEqual(payments[0].positionSize, 15.15, accuracy: 1e-6)
        XCTAssertEqual(payments[0].paymentUSDC, 0.1908, accuracy: 1e-6)
        XCTAssertEqual(payments[0].ratePercent, 0.0013, accuracy: 1e-6)
        XCTAssertEqual(payments[1].baseAsset, "ALGO")
    }

}
