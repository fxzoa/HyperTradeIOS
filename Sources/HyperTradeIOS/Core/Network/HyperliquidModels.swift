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

    func placeTriggerStopOrder(
        profile: WalletProfile,
        privateKey: String,
        coin: String,
        isBuy: Bool,
        triggerPx: Double,
        sz: Double,
        reduceOnly: Bool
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
