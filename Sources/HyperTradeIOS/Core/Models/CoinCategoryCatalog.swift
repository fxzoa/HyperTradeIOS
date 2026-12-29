import Foundation

/// Sector mapping for all active Hyperliquid perpetual symbols.
/// Generated from Hyperliquid `meta` (177 active PERPs) and CoinGecko category API
/// (with explicit sector overrides for coins not returned by CoinGecko's top-250 page).
/// Unlisted symbols fall back to `"Perp"`.
public enum CoinCategoryCatalog {
    public static let defaultCategory = "Perp"

    public static let orderedCategories: [String] = [
        "All", "Favorites", "Layer 1", "Layer 2", "DeFi", "AI", "Meme", "Gaming", "Perp"
    ]

    private static let mapping: [String: String] = [
        // Layer 1 (54)
        "0G": "Layer 1", "ADA": "Layer 1", "ALGO": "Layer 1", "APT": "Layer 1",
        "AR": "Layer 1", "ATOM": "Layer 1", "AVAX": "Layer 1", "BCH": "Layer 1",
        "BERA": "Layer 1", "BNB": "Layer 1", "BSV": "Layer 1", "BTC": "Layer 1",
        "CC": "Layer 1", "CFX": "Layer 1", "DASH": "Layer 1", "DYDX": "Layer 1",
        "ETC": "Layer 1", "ETH": "Layer 1", "FIL": "Layer 1", "FOGO": "Layer 1",
        "GALA": "Layer 1", "GAS": "Layer 1", "GRAM": "Layer 1", "HBAR": "Layer 1",
        "HYPE": "Layer 1", "ICP": "Layer 1", "INIT": "Layer 1", "INJ": "Layer 1",
        "IOTA": "Layer 1", "KAS": "Layer 1", "LTC": "Layer 1", "MINA": "Layer 1",
        "MON": "Layer 1", "MOVE": "Layer 1", "NEAR": "Layer 1", "NEO": "Layer 1",
        "NXPC": "Layer 1", "POLYX": "Layer 1", "RUNE": "Layer 1", "S": "Layer 1",
        "SAGA": "Layer 1", "SEI": "Layer 1", "SOL": "Layer 1", "STABLE": "Layer 1",
        "SUI": "Layer 1", "TAO": "Layer 1", "TIA": "Layer 1", "TRX": "Layer 1",
        "XLM": "Layer 1", "XMR": "Layer 1", "XPL": "Layer 1", "XRP": "Layer 1",
        "ZEC": "Layer 1", "ZEN": "Layer 1",
        // Layer 2 (21)
        "ALT": "Layer 2", "ARB": "Layer 2", "AZTEC": "Layer 2", "CELO": "Layer 2",
        "DYM": "Layer 2", "HEMI": "Layer 2", "IMX": "Layer 2", "LAYER": "Layer 2",
        "LINEA": "Layer 2", "MANTA": "Layer 2", "MEGA": "Layer 2", "MERL": "Layer 2",
        "MNT": "Layer 2", "OP": "Layer 2", "POL": "Layer 2", "PROVE": "Layer 2",
        "SOPH": "Layer 2", "STRK": "Layer 2", "STX": "Layer 2", "ZK": "Layer 2",
        "ZORA": "Layer 2",
        // DeFi (43)
        "AAVE": "DeFi", "AERO": "DeFi", "ASTER": "DeFi", "AVNT": "DeFi",
        "BABY": "DeFi", "BANANA": "DeFi", "BIO": "DeFi", "CAKE": "DeFi",
        "CHIP": "DeFi", "COMP": "DeFi", "CRV": "DeFi", "ENA": "DeFi",
        "ENS": "DeFi", "ETHFI": "DeFi", "GMX": "DeFi", "JTO": "DeFi",
        "JUP": "DeFi", "LDO": "DeFi", "LINK": "DeFi", "LIT": "DeFi",
        "MET": "DeFi", "MORPHO": "DeFi", "ONDO": "DeFi", "PAXG": "DeFi",
        "PENDLE": "DeFi", "PUMP": "DeFi", "PYTH": "DeFi", "RESOLV": "DeFi",
        "REZ": "DeFi", "RSR": "DeFi", "SKY": "DeFi", "SNX": "DeFi",
        "SUSHI": "DeFi", "SYRUP": "DeFi", "TRB": "DeFi", "UMA": "DeFi",
        "UNI": "DeFi", "USUAL": "DeFi", "W": "DeFi", "WLFI": "DeFi",
        "XTEN": "DeFi", "ZRO": "DeFi", "kLUNC": "DeFi",
        // AI (14)
        "AIXBT": "AI", "DOT": "AI", "EIGEN": "AI", "FET": "AI",
        "GRASS": "AI", "GRIFFAIN": "AI", "IO": "AI", "KAITO": "AI",
        "NIL": "AI", "RENDER": "AI", "VIRTUAL": "AI", "VVV": "AI",
        "WLD": "AI", "ZETA": "AI",
        // Meme (26)
        "ANIME": "Meme", "BOME": "Meme", "BRETT": "Meme", "CASHCAT": "Meme",
        "DOGE": "Meme", "FARTCOIN": "Meme", "GOAT": "Meme", "MELANIA": "Meme",
        "MEME": "Meme", "MOODENG": "Meme", "NOT": "Meme", "ORDI": "Meme",
        "PENGU": "Meme", "PEOPLE": "Meme", "POPCAT": "Meme", "PURR": "Meme",
        "SPX": "Meme", "TRUMP": "Meme", "TURBO": "Meme", "USELESS": "Meme",
        "WIF": "Meme", "kBONK": "Meme", "kFLOKI": "Meme", "kNEIRO": "Meme",
        "kPEPE": "Meme", "kSHIB": "Meme",
        // Gaming (13)
        "ACE": "Gaming", "APE": "Gaming", "AXS": "Gaming", "BIGTIME": "Gaming",
        "BLUR": "Gaming", "GMT": "Gaming", "HMSTR": "Gaming", "ME": "Gaming",
        "SAND": "Gaming", "SUPER": "Gaming", "TNSR": "Gaming", "XAI": "Gaming",
        "YGG": "Gaming",
    ]

    public static func category(for coin: String) -> String {
        if let exact = mapping[coin] { return exact }
        if let upper = mapping[coin.uppercased()] { return upper }
        return defaultCategory
    }
}
