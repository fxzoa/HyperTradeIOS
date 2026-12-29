import Foundation

public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case en = "en"
    case ja = "ja"
    case zhHans = "zh-Hans"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .en: return "English"
        case .ja: return "日本語"
        case .zhHans: return "简体中文"
        }
    }

    public var shortCode: String {
        switch self {
        case .en: return "EN"
        case .ja: return "JA"
        case .zhHans: return "ZH"
        }
    }
}

public enum L10nKey: String {
    // Bottom tabs
    case tabMarkets, tabTrade, tabAccount
    // Market upper sub-tabs
    case subChart, subOrderBook, subTrades, subFunding
    // Lower ledger sub-tabs
    case ledgerBalances, ledgerPositions, ledgerOpenOrders, ledgerTwap, ledgerTradeHistory, ledgerFundingHistory, ledgerOrderHistory
    // Order entry
    case limitOrder, marketOrder, crossMargin, isolatedMargin
    case buyLong, sellShort, available, priceUSDC, size, mid, reduceOnly, tpSl, tif
    case liqPrice, orderValue, marginRequired, placeOrder
    // Order book
    case obPrice, obSize
    // Actions & filters
    case expandAll, collapseAll, cancelAll, hideSmallBalances, modifyOrder, cancel
    case limitClose, marketClose, trailingStop, reversePosition
    case filterType, filterSide, filterRole, filterMarket
    // Position & order fields
    case market, quantity, pnlRoe, entryPrice, markPrice, positionValue, margin, funding, trigger, tpSlShort
    // Funding chart
    case fundingRate, cumulativeFunding
    // Account
    case unifiedAccountSummary, unifiedAccountRatio, portfolioValue, unrealizedPnl, maintMargin, unifiedLeverage
    case deposit, withdraw
    // Connection status
    case liveConnected, reconnecting, mockMode
}

public enum L10n {
    public static func text(_ key: L10nKey, lang: AppLanguage) -> String {
        switch lang {
        case .en: return en[key] ?? key.rawValue
        case .ja: return ja[key] ?? en[key] ?? key.rawValue
        case .zhHans: return zhHans[key] ?? en[key] ?? key.rawValue
        }
    }

    private static let en: [L10nKey: String] = [
        .tabMarkets: "Markets",
        .tabTrade: "Trade",
        .tabAccount: "Account",
        .subChart: "Chart",
        .subOrderBook: "Order Book",
        .subTrades: "Trades",
        .subFunding: "Funding",
        .ledgerBalances: "Balances",
        .ledgerPositions: "Positions",
        .ledgerOpenOrders: "Open Orders",
        .ledgerTwap: "TWAP",
        .ledgerTradeHistory: "Trade History",
        .ledgerFundingHistory: "Funding History",
        .ledgerOrderHistory: "Order History",
        .limitOrder: "Limit",
        .marketOrder: "Market",
        .crossMargin: "Cross",
        .isolatedMargin: "Isolated",
        .buyLong: "Buy / Long",
        .sellShort: "Sell / Short",
        .available: "Available",
        .priceUSDC: "Price (USDC)",
        .size: "Size",
        .mid: "Mid",
        .reduceOnly: "Reduce Only",
        .tpSl: "TP / SL",
        .tif: "TIF",
        .liqPrice: "Liq. Price",
        .orderValue: "Order Value",
        .marginRequired: "Margin Required",
        .placeOrder: "Place Order",
        .obPrice: "Price",
        .obSize: "Size (USDC)",
        .expandAll: "Expand All",
        .collapseAll: "Collapse All",
        .cancelAll: "Cancel All",
        .hideSmallBalances: "Hide Small",
        .modifyOrder: "Modify",
        .cancel: "Cancel",
        .limitClose: "Limit Close",
        .marketClose: "Market Close",
        .trailingStop: "Trailing",
        .reversePosition: "Reverse",
        .filterType: "Type",
        .filterSide: "Side",
        .filterRole: "Role",
        .filterMarket: "Market",
        .market: "Market",
        .quantity: "Size",
        .pnlRoe: "PNL (ROE %)",
        .entryPrice: "Entry Price",
        .markPrice: "Mark Price",
        .positionValue: "Position Value",
        .margin: "Margin",
        .funding: "Funding",
        .trigger: "Trigger",
        .tpSlShort: "TP/SL",
        .fundingRate: "Funding Rate",
        .cumulativeFunding: "Cumulative",
        .unifiedAccountSummary: "Unified Account Summary",
        .unifiedAccountRatio: "Unified Account Ratio",
        .portfolioValue: "Portfolio Value",
        .unrealizedPnl: "Unrealized PnL",
        .maintMargin: "Perp Maint. Margin",
        .unifiedLeverage: "Unified Leverage",
        .deposit: "Deposit",
        .withdraw: "Withdraw",
        .liveConnected: "LIVE",
        .reconnecting: "SYNC",
        .mockMode: "MOCK"
    ]

    private static let ja: [L10nKey: String] = [
        .tabMarkets: "マーケット",
        .tabTrade: "トレード",
        .tabAccount: "アカウント",
        .subChart: "チャート",
        .subOrderBook: "板情報",
        .subTrades: "歩み値",
        .subFunding: "資金調達率",
        .ledgerBalances: "残高",
        .ledgerPositions: "ポジション",
        .ledgerOpenOrders: "注文一覧",
        .ledgerTwap: "TWAP",
        .ledgerTradeHistory: "約定履歴",
        .ledgerFundingHistory: "資金調達履歴",
        .ledgerOrderHistory: "注文履歴",
        .limitOrder: "指値",
        .marketOrder: "成行",
        .crossMargin: "クロス",
        .isolatedMargin: "分離",
        .buyLong: "買い / ロング",
        .sellShort: "売り / ショート",
        .available: "利用可能",
        .priceUSDC: "価格 (USDC)",
        .size: "数量",
        .mid: "Mid",
        .reduceOnly: "決済のみ",
        .tpSl: "TP / SL",
        .tif: "TIF",
        .liqPrice: "清算価格",
        .orderValue: "注文価値",
        .marginRequired: "必要証拠金",
        .placeOrder: "注文を出す",
        .obPrice: "価格",
        .obSize: "数量 (USDC)",
        .expandAll: "すべて展開",
        .collapseAll: "すべて閉じる",
        .cancelAll: "すべて取消",
        .hideSmallBalances: "少額を隠す",
        .modifyOrder: "注文変更",
        .cancel: "取消",
        .limitClose: "指値決済",
        .marketClose: "成行決済",
        .trailingStop: "トレール",
        .reversePosition: "ドテン",
        .filterType: "種類",
        .filterSide: "売買",
        .filterRole: "役割",
        .filterMarket: "銘柄",
        .market: "銘柄",
        .quantity: "数量",
        .pnlRoe: "損益 (ROE %)",
        .entryPrice: "平均建値",
        .markPrice: "マーク価格",
        .positionValue: "ポジション価値",
        .margin: "証拠金",
        .funding: "資金調達",
        .trigger: "トリガー",
        .tpSlShort: "TP/SL",
        .fundingRate: "資金調達率",
        .cumulativeFunding: "累計",
        .unifiedAccountSummary: "統合アカウント概要",
        .unifiedAccountRatio: "統合維持率",
        .portfolioValue: "ポートフォリオ価値",
        .unrealizedPnl: "未実現損益",
        .maintMargin: "維持証拠金",
        .unifiedLeverage: "実効レバレッジ",
        .deposit: "入金",
        .withdraw: "出金",
        .liveConnected: "接続中",
        .reconnecting: "再接続",
        .mockMode: "モック"
    ]

    private static let zhHans: [L10nKey: String] = [
        .tabMarkets: "市场",
        .tabTrade: "交易",
        .tabAccount: "账户",
        .subChart: "图表",
        .subOrderBook: "订单簿",
        .subTrades: "最新成交",
        .subFunding: "资金费",
        .ledgerBalances: "余额",
        .ledgerPositions: "仓位",
        .ledgerOpenOrders: "当前委托",
        .ledgerTwap: "TWAP",
        .ledgerTradeHistory: "历史成交",
        .ledgerFundingHistory: "资金费历史",
        .ledgerOrderHistory: "历史委托",
        .limitOrder: "限价",
        .marketOrder: "市价",
        .crossMargin: "全仓",
        .isolatedMargin: "逐仓",
        .buyLong: "买入 / 做多",
        .sellShort: "卖出 / 做空",
        .available: "可用",
        .priceUSDC: "价格 (USDC)",
        .size: "数量",
        .mid: "Mid",
        .reduceOnly: "只减仓",
        .tpSl: "止盈/止损",
        .tif: "TIF",
        .liqPrice: "强平价格",
        .orderValue: "订单价值",
        .marginRequired: "所需保证金",
        .placeOrder: "下单",
        .obPrice: "价格",
        .obSize: "数量 (USDC)",
        .expandAll: "全部展开",
        .collapseAll: "全部关闭",
        .cancelAll: "取消所有",
        .hideSmallBalances: "隐藏小额余额",
        .modifyOrder: "修改订单",
        .cancel: "Cancel",
        .limitClose: "限价 关闭",
        .marketClose: "市价 关闭",
        .trailingStop: "移动止损",
        .reversePosition: "反手",
        .filterType: "类型",
        .filterSide: "方向",
        .filterRole: "角色",
        .filterMarket: "市价",
        .market: "市场",
        .quantity: "数量",
        .pnlRoe: "盈亏 (ROE %)",
        .entryPrice: "开仓价格",
        .markPrice: "标记价格",
        .positionValue: "仓位价值",
        .margin: "保证金",
        .funding: "资金费",
        .trigger: "触发条件",
        .tpSlShort: "止盈/止损",
        .fundingRate: "资金费率",
        .cumulativeFunding: "累计资金费率",
        .unifiedAccountSummary: "统一账户概要",
        .unifiedAccountRatio: "统一账户比率",
        .portfolioValue: "投资组合价值",
        .unrealizedPnl: "未实现盈亏",
        .maintMargin: "合约维持保证金",
        .unifiedLeverage: "统一账户杠杆",
        .deposit: "存款",
        .withdraw: "提款",
        .liveConnected: "实时",
        .reconnecting: "重连",
        .mockMode: "模拟"
    ]
}
