import XCTest
@testable import HyperTradeCore
import HyperTradeTestSupport

/// Records what would be signed. Nothing is ever signed or sent.
private final class RecordingSigner: HyperliquidExchangeSigning, @unchecked Sendable {
    struct Order: Equatable {
        let coin: String
        let isBuy: Bool
        let limitPx: Double
        let sz: Double
        let reduceOnly: Bool
        let tif: TimeInForce
    }

    struct Stop: Equatable {
        let coin: String
        let isBuy: Bool
        let triggerPx: Double
        let sz: Double
        let reduceOnly: Bool
    }

    private let lock = NSLock()
    private var _orders: [Order] = []
    private var _stops: [Stop] = []
    private var _cancels: [Int64] = []
    private var _modifyCount = 0

    var orderResult: Result<ExchangeOrderOutcome, HyperliquidSignerError> = .success(.unconfirmed)
    var rejectedOids: Set<Int64> = []

    var orders: [Order] { lock.withLock { _orders } }
    var stops: [Stop] { lock.withLock { _stops } }
    var cancels: [Int64] { lock.withLock { _cancels } }
    var modifyCount: Int { lock.withLock { _modifyCount } }

    func placeOrder(
        profile: WalletProfile, privateKey: String, coin: String, isBuy: Bool,
        limitPx: Double, sz: Double, reduceOnly: Bool, tif: TimeInForce
    ) async throws -> ExchangeOrderOutcome {
        lock.withLock {
            _orders.append(Order(coin: coin, isBuy: isBuy, limitPx: limitPx, sz: sz, reduceOnly: reduceOnly, tif: tif))
        }
        return try orderResult.get()
    }

    func cancelOrder(profile: WalletProfile, privateKey: String, coin: String, oid: Int64) async throws -> ExchangeOrderOutcome {
        lock.withLock { _cancels.append(oid) }
        if rejectedOids.contains(oid) {
            throw HyperliquidSignerError.exchangeRejected("Order was never placed, already canceled, or filled.")
        }
        return .success
    }

    func modifyOrder(
        profile: WalletProfile, privateKey: String, oid: Int64, coin: String, isBuy: Bool,
        limitPx: Double, sz: Double, reduceOnly: Bool, tif: TimeInForce
    ) async throws -> ExchangeOrderOutcome {
        lock.withLock { _modifyCount += 1 }
        return .unconfirmed
    }

    func placeTriggerStopOrder(
        profile: WalletProfile, privateKey: String, coin: String, isBuy: Bool,
        triggerPx: Double, sz: Double, reduceOnly: Bool
    ) async throws -> ExchangeOrderOutcome {
        lock.withLock {
            _stops.append(Stop(coin: coin, isBuy: isBuy, triggerPx: triggerPx, sz: sz, reduceOnly: reduceOnly))
        }
        return .resting(oid: 1)
    }
}

/// Fails every request so that store tests never touch the network.
private final class OfflineURLProtocol: URLProtocol {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _hits = 0
    static var hits: Int { lock.withLock { _hits } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.withLock { Self._hits += 1 }
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }
    override func stopLoading() {}
}

final class OrderSafetyTests: XCTestCase {
    // MARK: - Helpers

    private func profile() -> WalletProfile {
        WalletProfile(name: "Test", walletAddress: "0x1111111111111111111111111111111111111111", network: .testnet)
    }

    private func offlineInfoClient() -> HyperliquidInfoClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [OfflineURLProtocol.self]
        return HyperliquidInfoClient(session: URLSession(configuration: configuration))
    }

    @MainActor
    private func makeStore(signer: RecordingSigner) throws -> TradingStore {
        let defaults = UserDefaults(suiteName: "HyperTradeCoreTests.OrderSafety.\(UUID().uuidString)")!
        let walletStore = WalletProfileStore(defaults: defaults, keychain: InMemoryKeychainStore())
        // Same dummy value as the existing storage test; the recording signer never signs with it.
        _ = try walletStore.save(profile: profile(), privateKey: "0x" + String(repeating: "a", count: 64))
        let store = TradingStore(
            walletStore: walletStore,
            preferencesStore: UserPreferencesStore(defaults: defaults, key: "prefs"),
            infoClient: offlineInfoClient(),
            exchangeSigner: signer
        )
        let btc = MarketTicker(
            symbol: "BTC-USDC", baseAsset: "BTC", maxLeverage: 40, markPrice: 100_000,
            change24h: 0, change24hPercent: 0, priceDecimals: 0
        )
        store.markets = [btc]
        store.activeTicker = btc
        store.lastMarketDataAt = Date()
        store.lastAccountSyncAt = Date()
        return store
    }

    private func longPosition(size: Double = 0.5) -> Position {
        Position(
            symbol: "BTC-USDC", baseAsset: "BTC", side: .long, leverage: 10, size: size,
            entryPrice: 90_000, markPrice: 100_000, liquidationPrice: 80_000, fundingPaidUSDC: 0
        )
    }

    @MainActor
    private func settle(_ store: TradingStore) async throws {
        for _ in 0..<500 {
            if !store.isSubmitting { return }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTFail("Signed action did not finish")
    }

    private func sortedJSON(_ object: [String: Any]) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: - Order construction

    func testMarketOrderIsSlippageBoundedIOCAtLiveMarkAndIgnoresEnteredPrice() throws {
        let buy = try XCTUnwrap(OrderRequest(
            coin: "BTC", side: .long, type: .market, enteredPrice: 50_000, markPrice: 100_000,
            notionalUSDC: 1_000, reduceOnly: false, tif: .gtc, profile: profile()
        ))
        XCTAssertEqual(buy.tif, .ioc)
        XCTAssertEqual(buy.limitPx, 101_000, accuracy: 1e-6)
        XCTAssertEqual(buy.size, 0.01, accuracy: 1e-12)

        let sell = try XCTUnwrap(OrderRequest(
            coin: "BTC", side: .short, type: .market, enteredPrice: 500_000, markPrice: 100_000,
            notionalUSDC: 1_000, reduceOnly: false, tif: .alo, profile: profile()
        ))
        XCTAssertEqual(sell.tif, .ioc)
        XCTAssertEqual(sell.limitPx, 99_000, accuracy: 1e-6)
    }

    func testLimitOrderKeepsEnteredPriceAndRequiresOne() throws {
        let order = try XCTUnwrap(OrderRequest(
            coin: "BTC", side: .long, type: .limit, enteredPrice: 90_000, markPrice: 100_000,
            notionalUSDC: 900, reduceOnly: true, tif: .alo, profile: profile()
        ))
        XCTAssertEqual(order.limitPx, 90_000)
        XCTAssertEqual(order.tif, .alo)
        XCTAssertEqual(order.size, 0.01, accuracy: 1e-12)

        XCTAssertNil(OrderRequest(
            coin: "BTC", side: .long, type: .limit, enteredPrice: 0, markPrice: 100_000,
            notionalUSDC: 900, reduceOnly: false, tif: .gtc, profile: profile()
        ))
    }

    func testMarketOrderActionIsExactlyAnIOCLimit() throws {
        let order = try XCTUnwrap(OrderRequest(
            coin: "BTC", side: .long, type: .market, enteredPrice: 50_000, markPrice: 100_000,
            notionalUSDC: 1_000, reduceOnly: false, tif: .gtc, profile: profile()
        ))
        let action = try HyperliquidExchangeSigner.orderAction(
            meta: AssetMetaInfo(assetId: 0, szDecimals: 5), isBuy: order.side.isLong,
            limitPx: order.limitPx, sz: order.size, reduceOnly: order.reduceOnly, tif: order.tif
        )
        XCTAssertEqual(
            try sortedJSON(action.json),
            #"{"grouping":"na","orders":[{"a":0,"b":true,"p":"101000","r":false,"s":"0.01","t":{"limit":{"tif":"Ioc"}}}],"type":"order"}"#
        )
        XCTAssertEqual(
            action.msgpack,
            HyperliquidExchangeSigner.encodeOrderAction(assetId: 0, isBuy: true, limitPx: "101000", sz: "0.01", reduceOnly: false, tif: "Ioc")
        )
    }

    func testStopActionIsExactlyAReduceOnlyStopMarket() throws {
        let action = try HyperliquidExchangeSigner.triggerStopAction(
            meta: AssetMetaInfo(assetId: 0, szDecimals: 5), isBuy: false,
            triggerPx: 95_000, sz: 0.5, reduceOnly: true, slippageBps: 100
        )
        XCTAssertEqual(
            try sortedJSON(action.json),
            #"{"grouping":"na","orders":[{"a":0,"b":false,"p":"94050","r":true,"s":"0.5","t":{"trigger":{"isMarket":true,"tpsl":"sl","triggerPx":"95000"}}}],"type":"order"}"#
        )
        XCTAssertEqual(
            action.msgpack,
            HyperliquidExchangeSigner.encodeTriggerOrderAction(assetId: 0, isBuy: false, limitPx: "94050", sz: "0.5", reduceOnly: true, triggerPx: "95000")
        )
    }

    // MARK: - Exchange responses

    private func parse(_ json: String) throws -> ExchangeOrderOutcome {
        try HyperliquidExchangeSigner.parseExchangeResponse(Data(json.utf8))
    }

    func testResponseStatusesDecideSuccess() throws {
        XCTAssertEqual(
            try parse(#"{"status":"ok","response":{"type":"order","data":{"statuses":[{"resting":{"oid":77738308}}]}}}"#),
            .resting(oid: 77_738_308)
        )
        XCTAssertEqual(
            try parse(#"{"status":"ok","response":{"type":"order","data":{"statuses":[{"filled":{"totalSz":"0.02","avgPx":"1891.4","oid":77747314}}]}}}"#),
            .filled(totalSz: 0.02, avgPx: 1891.4)
        )
        XCTAssertEqual(try parse(#"{"status":"ok","response":{"type":"cancel","data":{"statuses":["success"]}}}"#), .success)
        XCTAssertEqual(try parse(#"{"status":"ok","response":{"type":"default"}}"#), .unconfirmed)
    }

    func testRejectedAndUnreadableResponsesThrow() {
        for body in [
            #"{"status":"ok","response":{"type":"order","data":{"statuses":[{"error":"Order must have minimum value of $10."}]}}}"#,
            #"{"status":"ok","response":{"type":"cancel","data":{"statuses":[{"error":"Order was never placed, already canceled, or filled."}]}}}"#,
            #"{"status":"err","response":"User or API Wallet does not exist."}"#
        ] {
            XCTAssertThrowsError(try parse(body)) { error in
                guard case HyperliquidSignerError.exchangeRejected = error else {
                    return XCTFail("Expected rejection, got \(error)")
                }
            }
        }
        XCTAssertThrowsError(try parse("<html>502</html>")) { error in
            guard case HyperliquidSignerError.outcomeUnknown = error else {
                return XCTFail("Expected unknown outcome, got \(error)")
            }
        }
    }

    // MARK: - Open orders

    func testFrontendOpenOrdersKeepTriggerAndReduceOnly() throws {
        let json = """
        [
          {"coin":"BTC","isPositionTpsl":false,"isTrigger":false,"limitPx":"29792.0","oid":91490942,"orderType":"Limit",
           "origSz":"5.0","reduceOnly":false,"side":"A","sz":"5.0","timestamp":1681247412573,"triggerCondition":"N/A","triggerPx":"0.0"},
          {"coin":"BTC","isPositionTpsl":false,"isTrigger":true,"limitPx":"94050","oid":2,"orderType":"Stop Market",
           "origSz":"0.5","reduceOnly":true,"side":"A","sz":"0.5","timestamp":1681247412573,"triggerCondition":"Price below 95000","triggerPx":"95000.0"}
        ]
        """
        let orders = try HyperliquidInfoClient.parseLiveOpenOrders(from: Data(json.utf8))
        XCTAssertEqual(orders.count, 2)
        XCTAssertFalse(orders[0].isTrigger)
        XCTAssertNil(orders[0].triggerPrice)
        XCTAssertTrue(orders[1].isTrigger)
        XCTAssertTrue(orders[1].reduceOnly)
        XCTAssertEqual(orders[1].triggerPrice, 95_000)
        XCTAssertEqual(orders[1].orderTypeLabel, "Stop Market")

        XCTAssertThrowsError(try HyperliquidInfoClient.parseLiveOpenOrders(from: Data("{}".utf8)))
    }

    // MARK: - Form state and freshness

    func testDraftPriceFollowsSymbolOnly() {
        var draft = OrderFormDraft()
        draft.syncPrice(symbol: "BTC-USDC", markPrice: 100_000, decimals: 0)
        XCTAssertEqual(draft.priceText, "100000")
        draft.priceText = "90000"
        draft.syncPrice(symbol: "BTC-USDC", markPrice: 101_000, decimals: 0)
        XCTAssertEqual(draft.priceText, "90000")
        draft.syncPrice(symbol: "ETH-USDC", markPrice: 0, decimals: 2)
        XCTAssertEqual(draft.priceText, "")
        draft.syncPrice(symbol: "ETH-USDC", markPrice: 1_500, decimals: 2)
        XCTAssertEqual(draft.priceText, "1500")
    }

    func testFreshnessNeedsARecentTimestamp() {
        let now = Date(timeIntervalSince1970: 1_000)
        XCTAssertFalse(TradingStore.isFresh(nil, maxAge: 20, now: now))
        XCTAssertTrue(TradingStore.isFresh(now.addingTimeInterval(-20), maxAge: 20, now: now))
        XCTAssertFalse(TradingStore.isFresh(now.addingTimeInterval(-21), maxAge: 20, now: now))
    }

    // MARK: - Store behaviour

    @MainActor
    func testStoreSignsExactlyTheRequestAndRejectsASecondTap() async throws {
        let signer = RecordingSigner()
        signer.orderResult = .success(.filled(totalSz: 0.01, avgPx: 100_050))
        let store = try makeStore(signer: signer)
        store.orderDraft.type = .market
        store.orderDraft.side = .long
        store.orderDraft.sizeText = "1000"
        let request = try XCTUnwrap(store.makeOrderRequest())

        store.submitOrder(request)
        XCTAssertTrue(store.isSubmitting)
        store.submitOrder(request)
        XCTAssertEqual(store.errorMessage, store.t(.submitInProgress))
        try await settle(store)

        XCTAssertEqual(signer.orders, [
            .init(coin: "BTC", isBuy: true, limitPx: request.limitPx, sz: request.size, reduceOnly: false, tif: .ioc)
        ])
        XCTAssertEqual(store.statusMessage?.hasPrefix(store.t(.orderFilled)), true)
        // The resync after the order fails offline and must be visible.
        XCTAssertGreaterThan(OfflineURLProtocol.hits, 0)
        XCTAssertEqual(store.errorMessage?.contains(store.t(.syncFailed)), true)
    }

    @MainActor
    func testRejectedAndUnknownOutcomesAreNotReportedAsSuccess() async throws {
        let signer = RecordingSigner()
        let store = try makeStore(signer: signer)
        store.orderDraft.priceText = "90000"
        let request = try XCTUnwrap(store.makeOrderRequest())

        signer.orderResult = .failure(.exchangeRejected("Insufficient margin"))
        store.submitOrder(request)
        try await settle(store)
        XCTAssertNil(store.statusMessage)
        XCTAssertEqual(store.errorMessage?.contains("Insufficient margin"), true)

        signer.orderResult = .failure(.outcomeUnknown("timed out"))
        store.submitOrder(request)
        try await settle(store)
        XCTAssertNil(store.statusMessage)
        XCTAssertEqual(store.errorMessage?.contains(store.t(.resultUnknown)), true)
    }

    @MainActor
    func testOrderForAnotherAccountOrNetworkIsNotSent() async throws {
        let signer = RecordingSigner()
        let store = try makeStore(signer: signer)
        var mainnet = profile()
        mainnet.network = .mainnet
        let request = try XCTUnwrap(OrderRequest(
            coin: "BTC", side: .long, type: .limit, enteredPrice: 90_000, markPrice: 100_000,
            notionalUSDC: 900, reduceOnly: false, tif: .gtc, profile: mainnet
        ))
        store.submitOrder(request)
        XCTAssertFalse(store.isSubmitting)
        XCTAssertEqual(store.errorMessage, store.t(.walletChanged))
        XCTAssertTrue(signer.orders.isEmpty)
    }

    @MainActor
    func testStalePricesBlockOpeningMarketOrdersButNotReducing() async throws {
        let signer = RecordingSigner()
        let store = try makeStore(signer: signer)
        store.lastMarketDataAt = nil
        store.orderDraft.type = .market

        store.submitOrder(try XCTUnwrap(store.makeOrderRequest()))
        XCTAssertEqual(store.errorMessage, store.t(.dataStale))
        XCTAssertFalse(store.isSubmitting)

        store.orderDraft.reduceOnly = true
        store.submitOrder(try XCTUnwrap(store.makeOrderRequest()))
        try await settle(store)
        XCTAssertEqual(signer.orders.map(\.reduceOnly), [true])
    }

    @MainActor
    func testReverseNeedsFreshDataAndTheConfirmedSize() async throws {
        let signer = RecordingSigner()
        let store = try makeStore(signer: signer)
        let position = longPosition()
        store.positions = [position]

        store.reversePosition(id: position.id, confirmedSize: 0.4)
        XCTAssertEqual(store.errorMessage, store.t(.positionChanged))

        store.lastAccountSyncAt = nil
        store.reversePosition(id: position.id, confirmedSize: 0.5)
        XCTAssertEqual(store.errorMessage, store.t(.dataStale))
        XCTAssertTrue(signer.orders.isEmpty)

        store.lastAccountSyncAt = Date()
        store.reversePosition(id: position.id, confirmedSize: 0.5)
        try await settle(store)
        XCTAssertEqual(signer.orders.count, 1)
        XCTAssertEqual(signer.orders.first?.sz, 1.0)
        XCTAssertEqual(signer.orders.first?.isBuy, false)
        XCTAssertEqual(signer.orders.first?.reduceOnly, false)
        XCTAssertEqual(signer.orders.first?.tif, .ioc)

        // The resync failed, so the list is not trusted for a second reverse.
        store.reversePosition(id: position.id, confirmedSize: 0.5)
        XCTAssertEqual(store.errorMessage, store.t(.dataStale))
        XCTAssertEqual(signer.orders.count, 1)
    }

    @MainActor
    func testMarketCloseIsReduceOnlyIOCAndAMissingPositionIsReported() async throws {
        let signer = RecordingSigner()
        let store = try makeStore(signer: signer)
        let position = longPosition()
        store.positions = [position]

        store.closePosition(id: position.id)
        try await settle(store)
        XCTAssertEqual(signer.orders, [
            .init(coin: "BTC", isBuy: false, limitPx: 99_000, sz: 0.5, reduceOnly: true, tif: .ioc)
        ])

        store.closePosition(id: UUID())
        XCTAssertEqual(store.errorMessage, store.t(.positionGone))
        XCTAssertEqual(signer.orders.count, 1)
    }

    @MainActor
    func testStopSendsTheDisplayedTriggerOnTheLossSideOnly() async throws {
        let signer = RecordingSigner()
        let store = try makeStore(signer: signer)
        let position = longPosition()
        store.positions = [position]

        store.placeStopOrder(id: position.id, triggerPx: 100_500, callbackPercent: 1.5)
        XCTAssertEqual(store.errorMessage, store.t(.stopWrongSide))
        XCTAssertTrue(signer.stops.isEmpty)

        store.placeStopOrder(id: position.id, triggerPx: 98_500, callbackPercent: 1.5)
        try await settle(store)
        XCTAssertEqual(signer.stops, [.init(coin: "BTC", isBuy: false, triggerPx: 98_500, sz: 0.5, reduceOnly: true)])
        XCTAssertEqual(store.statusMessage, store.t(.stopAccepted))
    }

    @MainActor
    func testModifyIsNotSentForARealAccount() throws {
        let signer = RecordingSigner()
        let store = try makeStore(signer: signer)
        let order = OpenOrder(symbol: "BTC-USDC", baseAsset: "BTC", side: .long, type: .limit, price: 90_000, size: 0.1, exchangeOid: 7)
        store.openOrders = [order]

        store.modifyOrder(id: order.id, newPrice: 91_000, newSize: 0.1)
        XCTAssertEqual(store.errorMessage, store.t(.modifyUnsupported))
        XCTAssertFalse(store.isSubmitting)
        XCTAssertEqual(signer.modifyCount, 0)
    }

    @MainActor
    func testCancelAllContinuesPastARejectedOrderAndReportsTheCount() async throws {
        let signer = RecordingSigner()
        signer.rejectedOids = [1]
        let store = try makeStore(signer: signer)
        store.openOrders = [1, 2, 3].map { oid in
            OpenOrder(symbol: "BTC-USDC", baseAsset: "BTC", side: .long, type: .limit, price: 90_000, size: 0.1, exchangeOid: oid)
        }

        store.cancelAllOrders()
        try await settle(store)
        XCTAssertEqual(signer.cancels, [1, 2, 3])
        XCTAssertNil(store.statusMessage)
        XCTAssertEqual(store.errorMessage?.contains("2 / 3"), true)
    }

    @MainActor
    func testLoggingOutDropsTheAccountAndTheOrderForm() throws {
        let store = try makeStore(signer: RecordingSigner())
        store.positions = [longPosition()]
        store.openOrders = [OpenOrder(symbol: "BTC-USDC", baseAsset: "BTC", side: .long, type: .limit, price: 90_000, size: 0.1)]
        store.orderDraft.priceText = "90000"
        store.orderDraft.reduceOnly = true

        store.unregisterWallet()

        XCTAssertFalse(store.isRealMode)
        XCTAssertTrue(store.positions.isEmpty)
        XCTAssertTrue(store.openOrders.isEmpty)
        XCTAssertEqual(store.orderDraft, OrderFormDraft())
    }

    @MainActor
    func testSliderCeilingUsesOnlyKnownLeverage() throws {
        let store = try makeStore(signer: RecordingSigner())
        store.account.availableUSDC = 100
        XCTAssertEqual(store.maxOrderUSDC, 100)
        store.positions = [longPosition()]
        XCTAssertEqual(store.maxOrderUSDC, 1_000)
    }

    // MARK: - Number input

    func testCommaIsNeverSilentlyDropped() {
        func parse(_ text: String, _ separator: String) -> Double {
            TrimNumberFormatter.parseGrouped(text, decimalSeparator: separator)
        }
        XCTAssertEqual(parse("1,5", "."), 0)
        XCTAssertEqual(parse("0,25", "."), 0)
        XCTAssertEqual(parse("12,3456", "."), 0)
        XCTAssertEqual(parse("1,200.50", "."), 1200.5)
        XCTAssertEqual(parse("1,5", ","), 1.5)
        XCTAssertEqual(parse("1,500", ","), 1.5)
        XCTAssertEqual(parse("48156.5", ","), 48156.5)
        XCTAssertEqual(parse("1.200,5", ","), 0)
    }

    // MARK: - Unreadable key

    @MainActor
    func testUnreadableKeyDoesNotFallThroughToTheSimulator() async throws {
        let signer = RecordingSigner()
        let defaults = UserDefaults(suiteName: "HyperTradeCoreTests.OrderSafety.\(UUID().uuidString)")!
        let keychain = InMemoryKeychainStore()
        let walletStore = WalletProfileStore(defaults: defaults, keychain: keychain)
        let saved = try walletStore.save(profile: profile(), privateKey: "0x" + String(repeating: "a", count: 64))
        try keychain.deletePrivateKey(account: saved.walletAddress)
        XCTAssertFalse(walletStore.hasPrivateKey(for: saved), "precondition: the key must be unreadable")
        let store = TradingStore(
            walletStore: walletStore,
            preferencesStore: UserPreferencesStore(defaults: defaults, key: "prefs"),
            infoClient: offlineInfoClient(),
            exchangeSigner: signer
        )
        store.positions = [longPosition()]

        XCTAssertFalse(store.isRealMode)
        store.closePosition(id: store.positions[0].id)
        XCTAssertEqual(store.errorMessage, store.t(.keyUnavailable))
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertNil(store.statusMessage)
        XCTAssertEqual(store.positions.count, 1)
        XCTAssertTrue(signer.orders.isEmpty)
    }

    // MARK: - Wording

    func testNewMessagesExistInAllLanguages() {
        let keys: [L10nKey] = [
            .maxShort, .leverageShort, .worstPrice, .stopDistance, .transfersUnsupported, .modifyUnsupported,
            .submitting, .submitInProgress, .syncFailed, .dataStale, .walletChanged, .positionGone,
            .positionChanged, .stopWrongSide, .orderFilled, .orderResting, .orderCanceled, .orderUnconfirmed,
            .stopAccepted, .cancelAllResult, .resultUnknown, .keyUnavailable
        ]
        for key in keys {
            XCTAssertNotEqual(L10n.text(key, lang: .en), key.rawValue)
            XCTAssertNotEqual(L10n.text(key, lang: .ja), L10n.text(key, lang: .en))
            XCTAssertNotEqual(L10n.text(key, lang: .zhHans), L10n.text(key, lang: .en))
        }
    }
}
