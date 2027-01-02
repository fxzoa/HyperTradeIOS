import XCTest
@testable import HyperTradeCore
import HyperTradeTestSupport

final class ChartBookAndLedgerTests: XCTestCase {
    private func throwawayDefaults(_ name: String) -> UserDefaults {
        UserDefaults(suiteName: "HyperTradeCoreTests.\(name).\(UUID().uuidString)")!
    }

    /// Never touches the real Keychain, which does not exist on Linux.
    @MainActor
    private func makeStore(defaults: UserDefaults) -> TradingStore {
        TradingStore(
            walletStore: WalletProfileStore(defaults: defaults, keychain: InMemoryKeychainStore()),
            preferencesStore: UserPreferencesStore(defaults: defaults, key: "prefs")
        )
    }

    // MARK: - Chart zoom

    func testChartZoomButtonsWalkTheStepsAndStopAtTheLimits() {
        XCTAssertEqual(ChartZoom.zoomedOut(from: 60), 90)
        XCTAssertEqual(ChartZoom.zoomedIn(from: 60), 45)
        XCTAssertEqual(ChartZoom.zoomedOut(from: 500), 500)
        XCTAssertEqual(ChartZoom.zoomedIn(from: 20), 20)
        // A count between two steps (after a pinch) moves to the neighbouring step.
        XCTAssertEqual(ChartZoom.zoomedIn(from: 77), 60)
        XCTAssertEqual(ChartZoom.zoomedOut(from: 77), 90)
    }

    func testPinchScalesTheCandleCountWithinLimits() {
        XCTAssertEqual(ChartZoom.count(from: 60, magnification: 2), 30)
        XCTAssertEqual(ChartZoom.count(from: 60, magnification: 0.5), 120)
        XCTAssertEqual(ChartZoom.count(from: 60, magnification: 100), ChartZoom.minimumCandles)
        XCTAssertEqual(ChartZoom.count(from: 60, magnification: 0.0001), ChartZoom.maximumCandles)
        XCTAssertEqual(ChartZoom.count(from: 60, magnification: 0), 60)
        XCTAssertEqual(ChartZoom.count(from: 60, magnification: .nan), 60)
    }

    func testEngineKeepsTheFullZoomedOutHistory() async {
        let engine = TradingEngineActor()
        let candles = (0..<600).map { i in
            Candle(time: Date(timeIntervalSince1970: Double(i) * 3600), open: 1, high: 2, low: 0.5, close: 1, volume: 1)
        }
        let snap = await engine.replaceCandles(candles, timeframe: "1H")
        XCTAssertEqual(snap.candles.count, ChartZoom.maximumCandles)
        XCTAssertEqual(snap.candles.last?.time, candles.last?.time)
    }

    @MainActor
    func testChartZoomIsPersisted() {
        let defaults = throwawayDefaults("Zoom")
        let store = makeStore(defaults: defaults)
        XCTAssertEqual(store.chartVisibleCandles, ChartZoom.defaultCandles)

        store.chartVisibleCandles = 200
        XCTAssertEqual(makeStore(defaults: defaults).chartVisibleCandles, 200)
    }

    // MARK: - Category tabs

    func testFavoritesTabComesFirstThenAll() {
        XCTAssertEqual(Array(CoinCategoryCatalog.orderedCategories.prefix(2)), ["Favorites", "All"])
    }

    // MARK: - Settings

    func testPreferencesSavedBeforeCancelConfirmExistedStillLoad() throws {
        var settings = SettingsState()
        settings.orderConfirm = false
        let saved = UserPreferences(favoriteSymbols: ["SOL-USDC"], language: .en, settings: settings)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as? [String: Any])
        var storedSettings = try XCTUnwrap(json["settings"] as? [String: Any])
        XCTAssertNotNil(storedSettings.removeValue(forKey: "cancelConfirm"))
        json["settings"] = storedSettings

        let defaults = throwawayDefaults("Migration")
        defaults.set(try JSONSerialization.data(withJSONObject: json), forKey: "prefs")
        let loaded = UserPreferencesStore(defaults: defaults, key: "prefs").load()

        XCTAssertEqual(loaded.favoriteSymbols, ["SOL-USDC"])
        XCTAssertEqual(loaded.language, .en)
        XCTAssertFalse(loaded.settings.orderConfirm)
        XCTAssertTrue(loaded.settings.cancelConfirm)
    }

    func testCancelConfirmCanBeSwitchedOffAndStaysOff() throws {
        var settings = SettingsState()
        settings.cancelConfirm = false
        let decoded = try JSONDecoder().decode(SettingsState.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(decoded, settings)
    }

    func testCancelConfirmationWordingExistsInAllLanguages() {
        let keys: [L10nKey] = [.cancelConfirm, .confirmCancelTitle, .confirmCancelBody, .confirmCancelAction, .orderGone]
        for key in keys {
            XCTAssertNotEqual(L10n.text(key, lang: .en), key.rawValue)
            XCTAssertNotEqual(L10n.text(key, lang: .ja), L10n.text(key, lang: .en))
            XCTAssertNotEqual(L10n.text(key, lang: .zhHans), L10n.text(key, lang: .en))
        }
    }

    // MARK: - Prices

    func testPriceShowsAtMostFiveDigitsAndFourDecimals() {
        func text(_ value: Double) -> String { TrimNumberFormatter.formatFiveDigitPrice(value) }
        XCTAssertEqual(text(1492.85), "1,492.8")
        XCTAssertEqual(text(94281.8), "94,282")
        XCTAssertEqual(text(123456.7), "123,457")
        XCTAssertEqual(text(1234.567), "1,234.6")
        XCTAssertEqual(text(123.4567), "123.46")
        XCTAssertEqual(text(56.96153), "56.962")
        XCTAssertEqual(text(4.753521), "4.7535")
        XCTAssertEqual(text(0.065432), "0.0654")
        XCTAssertEqual(text(2000), "2,000")
        XCTAssertEqual(text(0), "0")
    }

    // MARK: - Order book

    /// The steps were measured on the public `l2Book` endpoint: at a BTC price in the tens of
    /// thousands, nSigFigs 2, 3 and 4 give steps of 1000, 100 and 10.
    func testAggregationMatchesTheDisplayedTick() {
        XCTAssertEqual(OrderBookAggregation.significantFigures(tick: 1000, price: 46_899), 2)
        XCTAssertEqual(OrderBookAggregation.significantFigures(tick: 100, price: 46_899), 3)
        XCTAssertEqual(OrderBookAggregation.significantFigures(tick: 10, price: 46_899), 4)
        XCTAssertNil(OrderBookAggregation.significantFigures(tick: 1, price: 46_899))
        XCTAssertEqual(OrderBookAggregation.significantFigures(tick: 0.00001, price: 0.003409), 3)
        XCTAssertEqual(OrderBookAggregation.significantFigures(tick: 10_000, price: 46_899), 2)
        XCTAssertNil(OrderBookAggregation.significantFigures(tick: 10, price: 0))
    }

    func testBookSubscriptionMessageCarriesTheAggregation() throws {
        func fields(_ message: String) throws -> [String: Any] {
            let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(message.utf8)) as? [String: Any])
            return try XCTUnwrap(object["subscription"] as? [String: Any])
        }
        let aggregated = try fields(HyperliquidWebSocket.BookSubscription(coin: "BTC", nSigFigs: 3).message(method: "subscribe"))
        XCTAssertEqual(aggregated["coin"] as? String, "BTC")
        XCTAssertEqual(aggregated["nSigFigs"] as? Int, 3)

        let full = try fields(HyperliquidWebSocket.BookSubscription(coin: "kPEPE", nSigFigs: nil).message(method: "unsubscribe"))
        XCTAssertEqual(full["coin"] as? String, "kPEPE")
        XCTAssertNil(full["nSigFigs"])
    }

    func testAggregatedBookKeepsTheTickerPriceAsMid() async throws {
        let engine = SeedFixtures.makeEngine()
        let ticker = await engine.currentSnapshot().activeTicker
        // An aggregated book rounds best bid and ask outwards, so its centre drifts from the mid.
        let raw = OrderBookSnapshot(
            symbol: ticker.symbol,
            midPrice: ticker.markPrice * 1.01,
            asks: [OrderBookLevel(side: .short, price: ticker.markPrice * 1.02, sizeUSDC: 10, depthRatio: 1)],
            bids: [OrderBookLevel(side: .long, price: ticker.markPrice, sizeUSDC: 10, depthRatio: 1)]
        )
        let snap = await engine.applyLiveOrderBook(raw)
        XCTAssertEqual(snap.orderBook.midPrice, ticker.markPrice)
    }

    @MainActor
    func testDefaultTickIsTheSecondMenuEntryOnceThePriceIsKnown() async {
        let store = makeStore(defaults: throwawayDefaults("Tick"))
        let engine = TradingEngineActor()
        store.apply(await engine.currentSnapshot())

        // A 1,500 coin named like the placeholder: the tick picked for the placeholder (0.1) is still
        // on its menu as the finest entry and must not survive.
        let priced = await engine.applyMarketContexts([
            "BTC": MarketContextSnapshot(
                coin: "BTC", markPx: 1500, oraclePx: 1500, prevDayPx: 1500, volume24hUSDC: 1,
                openInterestUSDC: 1, fundingRatePercent: 0, maxLeverage: 10, szDecimals: 4, isDelisted: false
            )
        ])
        store.apply(priced)

        XCTAssertEqual(store.selectedTickSize, store.tickOptions(for: store.activeTicker)[1], accuracy: 1e-9)
        XCTAssertEqual(store.selectedTickSize, 1, accuracy: 1e-9)
    }

    // MARK: - Funding

    func testFundingRangeKeepsOnlyItsHourlyWindow() {
        let now = Date(timeIntervalSince1970: 1_800_000_000 + 1800)
        let points = (0..<168).reversed().map { hoursAgo in
            FundingPoint(
                time: Date(timeIntervalSince1970: 1_800_000_000 - Double(hoursAgo) * 3600 + 0.07),
                ratePercent: 0.00125,
                cumulativePercent: 0
            )
        }
        XCTAssertEqual(FundingRange.oneHour.points(from: points, now: now).count, 24)
        XCTAssertEqual(FundingRange.eightHours.points(from: points, now: now).count, 72)
        XCTAssertEqual(FundingRange.oneDay.points(from: points, now: now).count, 168)
        XCTAssertEqual(FundingRange.oneHour.points(from: points, now: now).last, points.last)
    }

    func testSwitchingMarketDropsThePreviousCoinsFunding() async {
        let engine = SeedFixtures.makeEngine()
        let before = await engine.currentSnapshot()
        XCTAssertFalse(before.fundingPoints.isEmpty)
        let after = await engine.selectMarket(symbol: "BTC-USDC", tickSize: 1)
        XCTAssertTrue(after.fundingPoints.isEmpty)
    }
}
