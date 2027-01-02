import Foundation

/// An order exactly as it will be signed. Built once, shown in the confirmation popup and
/// submitted unchanged, so coin, account, size and limit price cannot drift in between.
public struct OrderRequest: Sendable, Equatable {
    public let coin: String
    public let side: TradeSide
    public let type: OrderType
    public let limitPx: Double
    public let size: Double
    public let orderValueUSDC: Double
    public let reduceOnly: Bool
    public let tif: TimeInForce
    /// `nil` for simulated orders.
    public let walletAddress: String?
    public let network: HyperliquidNetwork?

    public static func slippageLimitPrice(refPrice: Double, isBuy: Bool, slippageBps: Int) -> Double {
        let slippage = min(0.05, Double(max(10, slippageBps)) / 10_000.0)
        return isBuy ? refPrice * (1.0 + slippage) : refPrice * (1.0 - slippage)
    }

    /// A market order is an IOC limit at the live mark plus slippage and ignores `enteredPrice`.
    /// A limit order needs an entered price; there is no silent fallback to the mark.
    public init?(
        coin: String,
        side: TradeSide,
        type: OrderType,
        enteredPrice: Double,
        markPrice: Double,
        notionalUSDC: Double,
        reduceOnly: Bool,
        tif: TimeInForce,
        profile: WalletProfile?
    ) {
        let refPrice = type == .market ? markPrice : enteredPrice
        guard refPrice.isFinite, refPrice > 0, notionalUSDC.isFinite, notionalUSDC > 0 else { return nil }

        self.coin = coin
        self.side = side
        self.type = type
        self.limitPx = type == .market
            ? Self.slippageLimitPrice(refPrice: refPrice, isBuy: side.isLong, slippageBps: profile?.slippageBps ?? 100)
            : refPrice
        self.size = notionalUSDC / refPrice
        self.orderValueUSDC = notionalUSDC
        self.reduceOnly = reduceOnly
        self.tif = type == .market ? .ioc : tif
        self.walletAddress = profile?.walletAddress
        self.network = profile?.network
    }
}

/// Order entry form state. Lives in the store so that switching tabs does not reset it.
public struct OrderFormDraft: Sendable, Equatable {
    public var side: TradeSide = .short
    public var type: OrderType = .limit
    public var priceText: String = ""
    public var sizeText: String = "100"
    public var reduceOnly: Bool = false
    public var tif: TimeInForce = .gtc
    /// Symbol that `priceText` belongs to.
    public private(set) var pricedSymbol: String?

    public init() {}

    /// Fills the price once per symbol. A price entered for one coin is never carried to another.
    public mutating func syncPrice(symbol: String, markPrice: Double, decimals: Int) {
        guard pricedSymbol != symbol else { return }
        guard markPrice.isFinite, markPrice > 0 else {
            priceText = ""
            pricedSymbol = nil
            return
        }
        priceText = TrimNumberFormatter.formatPrice(markPrice, decimals: decimals)
        pricedSymbol = symbol
    }
}
