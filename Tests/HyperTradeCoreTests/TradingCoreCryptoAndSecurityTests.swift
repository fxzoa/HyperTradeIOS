import XCTest
@testable import HyperTradeCore
import HyperTradeTestSupport

final class TradingCoreCryptoAndSecurityTests: XCTestCase {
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
