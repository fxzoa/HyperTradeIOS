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
        XCTAssertEqual(snap.markets.first?.category, "Perp")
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

    func testLocalizationKeysExistInAllLanguages() {
        for lang in AppLanguage.allCases {
            XCTAssertFalse(L10n.text(.tabTrade, lang: lang).isEmpty)
            XCTAssertFalse(L10n.text(.login, lang: lang).isEmpty)
            XCTAssertFalse(L10n.text(.twoFATitle, lang: lang).isEmpty)
            XCTAssertFalse(L10n.text(.settingsTitle, lang: lang).isEmpty)
        }
    }

    func testTrimNumberFormatterStripsTrailingZeros() {
        XCTAssertEqual(TrimNumberFormatter.format(100.0, maxDecimals: 5), "100")
        XCTAssertEqual(TrimNumberFormatter.format(12.34000, maxDecimals: 5), "12.34")
        XCTAssertEqual(TrimNumberFormatter.format(0.22800, maxDecimals: 5), "0.228")
        XCTAssertEqual(TrimNumberFormatter.format(-0.0, maxDecimals: 2), "0")
        XCTAssertEqual(TrimNumberFormatter.formatUSDC(120.0), "$120")
        XCTAssertEqual(TrimNumberFormatter.formatPercent(10.50, signed: true), "+10.5%")
        XCTAssertEqual(TrimNumberFormatter.formatIntegerUSDC(153710.37, withSymbol: false), "153,710")
        XCTAssertEqual(TrimNumberFormatter.formatIntegerUSDC(3842.76), "$3,843")
        XCTAssertEqual(TrimNumberFormatter.formatSignedIntegerUSDC(2991.16), "+$2,991")
        XCTAssertEqual(TrimNumberFormatter.formatSignedIntegerUSDC(-159.66), "-$160")
        XCTAssertEqual(TrimNumberFormatter.formatChartPrice(94281.8, decimals: 1), "94,282")
        XCTAssertEqual(TrimNumberFormatter.formatChartPrice(100.0, decimals: 2), "100")
        XCTAssertEqual(TrimNumberFormatter.formatChartPrice(4.75435, decimals: 5), "4.75435")
    }

    func testWalletProfileStoreKeepsSecretOutOfMetadata() throws {
        let suiteName = "com.hypertrade.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let keychain = InMemoryKeychainStore()
        let store = WalletProfileStore(defaults: defaults, keychain: keychain)

        let addr = "0x1111111111111111111111111111111111111111"
        let pk = "0x" + String(repeating: "a", count: 64)
        let saved = try store.save(profile: WalletProfile(name: "Test", walletAddress: addr, network: .testnet), privateKey: pk)

        XCTAssertEqual(saved.walletAddress, addr)
        XCTAssertEqual(try store.loadPrivateKey(for: saved), pk)
        XCTAssertTrue(store.hasPrivateKey(for: saved))

        try store.deleteProfile()
        XCTAssertNil(store.loadProfile())
        XCTAssertNil(try keychain.loadPrivateKey(account: addr))
        defaults.removePersistentDomain(forName: suiteName)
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

    func testKeccak256KnownVectors() {
        XCTAssertEqual(
            Keccak256.hash("").hexString,
            "c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470"
        )
        XCTAssertEqual(
            Keccak256.hash("abc").hexString,
            "4e03657aea45a94fc7d47ba826c8d667c0d1e6e33a64a036ec44f58fa12d6c45"
        )
    }

    func testHyperliquidPriceAndSizeFormatting() throws {
        XCTAssertEqual(try HyperliquidExchangeSigner.formatHLPrice(94281.8, szDecimals: 5), "94282")
        XCTAssertEqual(try HyperliquidExchangeSigner.formatHLPrice(0.228436, szDecimals: 0), "0.22844")
        XCTAssertEqual(try HyperliquidExchangeSigner.formatHLSize(1.23000, szDecimals: 3), "1.23")
        XCTAssertEqual(try HyperliquidExchangeSigner.formatHLSize(10.0, szDecimals: 2), "10")
    }

    func testSignL1OrderActionProducesValidSignatureWire() throws {
        let keyHex = "0x" + String(repeating: "1", count: 64)
        let msgpack = HyperliquidExchangeSigner.encodeOrderAction(
            assetId: 0,
            isBuy: true,
            limitPx: "90000",
            sz: "0.1",
            reduceOnly: false,
            tif: "Gtc"
        )
        let sig = try HyperliquidExchangeSigner.signL1Action(
            msgpackAction: msgpack,
            nonce: 1_700_000_000_000,
            network: .testnet,
            privateKeyHex: keyHex
        )
        XCTAssertTrue(sig.r.hasPrefix("0x") && sig.r.count == 66)
        XCTAssertTrue(sig.s.hasPrefix("0x") && sig.s.count == 66)
        XCTAssertTrue(sig.v == 27 || sig.v == 28)
    }
}
