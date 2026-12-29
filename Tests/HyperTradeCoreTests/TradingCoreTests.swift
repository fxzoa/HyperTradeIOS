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

    func testActorPlacesAndCancelsLimitOrder() async {
        let engine = TradingEngineActor()
        let before = await engine.currentSnapshot()
        let initialCount = before.openOrders.count

        let afterPlace = await engine.placeOrder(
            side: .long,
            type: .limit,
            price: 0.21,
            size: 100,
            reduceOnly: false,
            tif: .gtc
        )
        XCTAssertEqual(afterPlace.openOrders.count, initialCount + 1)

        if let newestId = afterPlace.openOrders.first?.id {
            let afterCancel = await engine.cancelOrder(id: newestId)
            XCTAssertEqual(afterCancel.openOrders.count, initialCount)
        } else {
            XCTFail("Expected inserted order")
        }
    }

    func testLocalizationKeysExistInAllLanguages() {
        for lang in AppLanguage.allCases {
            XCTAssertFalse(L10n.text(.tabTrade, lang: lang).isEmpty)
            XCTAssertFalse(L10n.text(.placeOrder, lang: lang).isEmpty)
            XCTAssertFalse(L10n.text(.unifiedAccountSummary, lang: lang).isEmpty)
        }
    }
}
