import XCTest
@testable import HyperTradeCore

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

    func testActorSwitchesMarketAndCancelsOrder() async {
        let engine = TradingEngineActor()
        let switched = await engine.selectMarket(symbol: "BTC-USDC", tickSize: 1.0)
        XCTAssertEqual(switched.activeTicker.symbol, "BTC-USDC")
        XCTAssertFalse(switched.candles.isEmpty)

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
        let engine = TradingEngineActor()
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
}
