import Foundation

/// Static sector mapping for common Hyperliquid perpetual symbols.
/// Hyperliquid's `metaAndAssetCtxs` endpoint does not expose sector categories,
/// so unlisted symbols fall back to `"Perp"`.
public enum CoinCategoryCatalog {
    public static let defaultCategory = "Perp"

    public static let orderedCategories: [String] = [
        "All",
        "Favorites",
        "Layer 1",
        "Layer 2",
        "DeFi",
        "AI",
        "Meme",
        "Gaming",
        "Perp"
    ]

    private static let mapping: [String: String] = [
        // Layer 1
        "BTC": "Layer 1",
        "ETH": "Layer 1",
        "SOL": "Layer 1",
        "AVAX": "Layer 1",
        "SUI": "Layer 1",
        "APT": "Layer 1",
        "ADA": "Layer 1",
        "DOT": "Layer 1",
        "ATOM": "Layer 1",
        "NEAR": "Layer 1",
        "TON": "Layer 1",
        "TRX": "Layer 1",
        "XRP": "Layer 1",
        "LTC": "Layer 1",
        "BCH": "Layer 1",
        "HYPE": "Layer 1",
        "SEI": "Layer 1",
        "INJ": "Layer 1",
        "TIA": "Layer 1",
        "FTM": "Layer 1",
        "S": "Layer 1",
        "INIT": "Layer 1",
        "BERA": "Layer 1",
        "IP": "Layer 1",
        "KAIA": "Layer 1",
        "ALGO": "Layer 1",
        "HBAR": "Layer 1",
        "KAS": "Layer 1",
        "BNB": "Layer 1",
        "ZEC": "Layer 1",

        // Layer 2
        "ARB": "Layer 2",
        "OP": "Layer 2",
        "STRK": "Layer 2",
        "ZK": "Layer 2",
        "POL": "Layer 2",
        "MATIC": "Layer 2",
        "MNT": "Layer 2",
        "METIS": "Layer 2",
        "BLAST": "Layer 2",
        "SCROLL": "Layer 2",
        "SCR": "Layer 2",
        "STX": "Layer 2",
        "LINEA": "Layer 2",

        // DeFi
        "AAVE": "DeFi",
        "UNI": "DeFi",
        "MKR": "DeFi",
        "CRV": "DeFi",
        "LDO": "DeFi",
        "SNX": "DeFi",
        "COMP": "DeFi",
        "SUSHI": "DeFi",
        "PENDLE": "DeFi",
        "ENA": "DeFi",
        "JUP": "DeFi",
        "RAY": "DeFi",
        "DYDX": "DeFi",
        "GMX": "DeFi",
        "LINK": "DeFi",
        "PYTH": "DeFi",
        "ONDO": "DeFi",
        "RUNE": "DeFi",
        "CAKE": "DeFi",
        "MORPHO": "DeFi",
        "ETHFI": "DeFi",
        "EIGEN": "DeFi",
        "JTO": "DeFi",
        "DRIFT": "DeFi",
        "COW": "DeFi",
        "AERO": "DeFi",
        "PURR": "DeFi",

        // AI
        "TAO": "AI",
        "RENDER": "AI",
        "RNDR": "AI",
        "FET": "AI",
        "WLD": "AI",
        "ARKM": "AI",
        "VIRTUAL": "AI",
        "AI16Z": "AI",
        "AIXBT": "AI",
        "GRT": "AI",
        "AKT": "AI",
        "IO": "AI",
        "GRASS": "AI",
        "VVV": "AI",
        "KAITO": "AI",
        "GOAT": "AI",

        // Meme
        "DOGE": "Meme",
        "SHIB": "Meme",
        "kSHIB": "Meme",
        "PEPE": "Meme",
        "kPEPE": "Meme",
        "WIF": "Meme",
        "BONK": "Meme",
        "kBONK": "Meme",
        "FLOKI": "Meme",
        "kFLOKI": "Meme",
        "MEME": "Meme",
        "BOME": "Meme",
        "POPCAT": "Meme",
        "MEW": "Meme",
        "BRETT": "Meme",
        "NEIRO": "Meme",
        "kNEIRO": "Meme",
        "PENGU": "Meme",
        "TRUMP": "Meme",
        "MELANIA": "Meme",
        "FARTCOIN": "Meme",
        "PUMP": "Meme",
        "MOODENG": "Meme",
        "PNUT": "Meme",
        "SPX": "Meme",
        "CHILLGUY": "Meme",

        // Gaming
        "IMX": "Gaming",
        "AXS": "Gaming",
        "SAND": "Gaming",
        "MANA": "Gaming",
        "GALA": "Gaming",
        "PIXEL": "Gaming",
        "BEAM": "Gaming",
        "PRIME": "Gaming",
        "SUPER": "Gaming",
        "HMSTR": "Gaming",
        "NOT": "Gaming",
        "BLUR": "Gaming",
        "NFT": "Gaming",
        "MAGIC": "Gaming"
    ]

    public static func category(for coin: String) -> String {
        if let exact = mapping[coin] {
            return exact
        }
        if let upper = mapping[coin.uppercased()] {
            return upper
        }
        return defaultCategory
    }
}
