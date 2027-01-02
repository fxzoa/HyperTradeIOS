import Foundation

public enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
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
    case filledSize, status, closedPnl, fee, time, direction, rate, payment, tradeValue
    // Funding chart
    case fundingRate, cumulativeFunding
    // Account
    case unifiedAccountSummary, unifiedAccountRatio, portfolioValue, unrealizedPnl, maintMargin, unifiedLeverage
    case deposit, withdraw
    // Connection status
    case liveConnected, reconnecting, mockMode
    // Market stats header
    case markOracle, vol24h, openInterest, fundingCountdown
    // Pair selector
    case searchPair, favorites, allMarkets, perps, spot, volOI, lastPrice24h
    // Settings drawer
    case settingsTitle, settingsTrading, settingsOrderBook, settingsDisplay, settingsNotifications
    case keepAlive, orderConfirm, closeConfirm, reverseConfirm, clickBookSetSize, animateBook, showChartTrades, showPnl
    case bgFillNotify, playSoundOnFill, termsOfUse, privacyPolicy
    // 2FA login
    case login, logout, twoFATitle, twoFAEmailSubtitle, twoFAGoogleSubtitle, emailPlaceholder, sendCode, verifyCode, methodEmail, methodAuthenticator
    // Chart styles
    case chartCandles, chartHeikinAshi
    // Shared ledger & wallet modals
    case totalUnrealizedPnl, estimatedPnl
    case confirmMarketCloseTitle, confirmReverseTitle, confirmCancelAllTitle, back
    case enterRecipientAddress, invalidAddressFormat, recipientAddress, youReceive, estimatedTime
    case walletRemovedFromKeychain, profileName, masterWalletAddress, apiAgentPrivateKey, apiAgentKeyNotice, saveToKeychainAndConnect, apiAgentKeyTitle
    case confirmMarketCloseBody, confirmReverseBody, confirmCancelAllBody
    // Order safety and result reporting
    case maxShort, leverageShort, worstPrice, stopDistance, transfersUnsupported, modifyUnsupported
    case submitting, submitInProgress, syncFailed, dataStale, walletChanged, positionGone, positionChanged, stopWrongSide
    case orderFilled, orderResting, orderCanceled, orderUnconfirmed, stopAccepted, cancelAllResult, resultUnknown, keyUnavailable
    // Cancel confirmation
    case cancelConfirm, confirmCancelTitle, confirmCancelBody, confirmCancelAction, orderGone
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
        .tabMarkets: "Markets", .tabTrade: "Trade", .tabAccount: "Account",
        .subChart: "Chart", .subOrderBook: "Order Book", .subTrades: "Trades", .subFunding: "Funding",
        .ledgerBalances: "Balances", .ledgerPositions: "Positions", .ledgerOpenOrders: "Orders",
        .ledgerTwap: "TWAP", .ledgerTradeHistory: "Trades", .ledgerFundingHistory: "Funds", .ledgerOrderHistory: "Order History",
        .limitOrder: "Limit", .marketOrder: "Market", .crossMargin: "Cross", .isolatedMargin: "Isolated",
        .buyLong: "Buy / Long", .sellShort: "Sell / Short", .available: "Available", .priceUSDC: "Price (USDC)",
        .size: "Size", .mid: "Mid", .reduceOnly: "Reduce Only", .tpSl: "TP / SL", .tif: "TIF",
        .liqPrice: "Liq. Price", .orderValue: "Order Value", .marginRequired: "Margin Required", .placeOrder: "Place Order",
        .obPrice: "Price", .obSize: "Size (USDC)",
        .expandAll: "Expand All", .collapseAll: "Collapse All", .cancelAll: "Cancel All", .hideSmallBalances: "Hide Small",
        .modifyOrder: "Modify", .cancel: "Cancel", .limitClose: "Limit Close", .marketClose: "Market Close",
        .trailingStop: "Stop", .reversePosition: "Reverse",
        .filterType: "Type", .filterSide: "Side", .filterRole: "Role", .filterMarket: "Market",
        .market: "Market", .quantity: "Size", .pnlRoe: "PNL (ROE %)", .entryPrice: "Entry Price",
        .markPrice: "Mark Price", .positionValue: "Position Value", .margin: "Margin", .funding: "Funding",
        .trigger: "Trigger", .tpSlShort: "TP/SL", .filledSize: "Filled", .status: "Status",
        .closedPnl: "Closed PnL", .fee: "Fee", .time: "Time", .direction: "Direction", .rate: "Rate", .payment: "Payment", .tradeValue: "Trade Value",
        .fundingRate: "Funding Rate", .cumulativeFunding: "Cumulative",
        .unifiedAccountSummary: "Unified Account Summary", .unifiedAccountRatio: "Unified Account Ratio",
        .portfolioValue: "Portfolio Value", .unrealizedPnl: "Unrealized PnL", .maintMargin: "Perp Maint. Margin",
        .unifiedLeverage: "Unified Leverage", .deposit: "Deposit", .withdraw: "Withdraw",
        .liveConnected: "LIVE", .reconnecting: "SYNC", .mockMode: "MOCK",
        .markOracle: "Mark / Oracle", .vol24h: "24h Volume", .openInterest: "Open Interest", .fundingCountdown: "Funding / Countdown",
        .searchPair: "Search", .favorites: "Favorites", .allMarkets: "All", .perps: "Perps", .spot: "Spot",
        .volOI: "Vol / OI", .lastPrice24h: "Last / 24h",
        .settingsTitle: "Settings", .settingsTrading: "Trading", .settingsOrderBook: "Order Book",
        .settingsDisplay: "Display", .settingsNotifications: "Notifications & Sound",
        .keepAlive: "Keep Trade Connection", .orderConfirm: "Order Confirmation", .closeConfirm: "Close Confirmation",
        .reverseConfirm: "Reverse Confirmation", .clickBookSetSize: "Click Book to Set Size", .animateBook: "Animate Order Book",
        .showChartTrades: "Show Orders on Chart", .showPnl: "Show PnL",
        .bgFillNotify: "Background Fill Notifications", .playSoundOnFill: "Sound on Fill",
        .termsOfUse: "Terms of Use", .privacyPolicy: "Privacy Policy",
        .login: "Log In", .logout: "Log Out",
        .twoFATitle: "Enter verification code",
        .twoFAEmailSubtitle: "Enter the 6-digit code sent to your email address.",
        .twoFAGoogleSubtitle: "Enter the 6-digit code generated from Google Authenticator.",
        .emailPlaceholder: "you@example.com", .sendCode: "Send Code", .verifyCode: "Verify & Sign In",
        .methodEmail: "Email", .methodAuthenticator: "Google Auth",
        .chartCandles: "Candles", .chartHeikinAshi: "Heikin Ashi",
        .totalUnrealizedPnl: "Total uPnL", .estimatedPnl: "Est. PnL",
        .confirmMarketCloseTitle: "Confirm Market Close", .confirmReverseTitle: "Confirm Reverse Position", .confirmCancelAllTitle: "Confirm Cancel All", .back: "Back",
        .enterRecipientAddress: "Enter Recipient Address", .invalidAddressFormat: "Invalid Address",
        .recipientAddress: "Recipient Address", .youReceive: "You Receive", .estimatedTime: "Est. Time",
        .walletRemovedFromKeychain: "Removed from Keychain.",
        .profileName: "Profile Name", .masterWalletAddress: "Master Wallet Address (0x...)",
        .apiAgentPrivateKey: "API / Agent Private Key (Keychain)",
        .apiAgentKeyNotice: "Stored in iOS Keychain with kSecAttrAccessibleWhenUnlockedThisDeviceOnly (never plaintext). Only register a trade-only API/Agent key.",
        .saveToKeychainAndConnect: "Save to Keychain & Connect",
        .apiAgentKeyTitle: "API / Agent Key (REAL)",
        .confirmMarketCloseBody: "Close %@ %@ (%@ %@ / %@) at market. Est. PnL: %@",
        .confirmReverseBody: "Reverse %@ from %@ to %@ with size %@ (%@).",
        .confirmCancelAllBody: "Cancel all open orders (%ld).",
        .maxShort: "Max", .leverageShort: "Lev.", .worstPrice: "Worst Price (IOC)",
        .stopDistance: "Distance from Mark (%)",
        .transfersUnsupported: "Deposits and withdrawals are not supported in this app.",
        .modifyUnsupported: "Modifying orders is not supported. Cancel and place a new order.",
        .submitting: "Sending…", .submitInProgress: "Another request is still being sent.",
        .syncFailed: "Account sync failed. Positions and orders shown may be out of date.",
        .dataStale: "Prices or positions are out of date. Nothing was sent.",
        .walletChanged: "Account or network changed. Nothing was sent.",
        .positionGone: "Position not found. It may have been closed or changed. Nothing was sent.",
        .positionChanged: "Position size changed. Nothing was sent — please confirm again.",
        .stopWrongSide: "The trigger is no longer on the loss side of the current price. Nothing was sent.",
        .orderFilled: "Filled", .orderResting: "Order is resting on the book",
        .orderCanceled: "Order canceled",
        .orderUnconfirmed: "Sent, but the result is not confirmed. Check open orders and positions.",
        .stopAccepted: "Stop order accepted", .cancelAllResult: "Canceled",
        .resultUnknown: "Result unknown. The exchange may have received it — check orders and positions before retrying.",
        .keyUnavailable: "The private key cannot be read, so nothing was sent. Restart the app or register the wallet again.",
        .cancelConfirm: "Cancel Confirmation", .confirmCancelTitle: "Confirm Cancel Order",
        .confirmCancelBody: "This order will be canceled.", .confirmCancelAction: "Cancel Order",
        .orderGone: "This order is no longer open. It may have been filled or canceled."
    ]

    private static let ja: [L10nKey: String] = [
        .tabMarkets: "マーケット", .tabTrade: "トレード", .tabAccount: "アカウント",
        .subChart: "チャート", .subOrderBook: "板情報", .subTrades: "歩み値", .subFunding: "資金調達率",
        .ledgerBalances: "残高", .ledgerPositions: "ポジション", .ledgerOpenOrders: "注文",
        .ledgerTwap: "TWAP", .ledgerTradeHistory: "約定履歴", .ledgerFundingHistory: "資金調達", .ledgerOrderHistory: "注文履歴",
        .limitOrder: "指値", .marketOrder: "成行", .crossMargin: "クロス", .isolatedMargin: "分離",
        .buyLong: "買い / ロング", .sellShort: "売り / ショート", .available: "利用可能", .priceUSDC: "価格 (USDC)",
        .size: "数量", .mid: "Mid", .reduceOnly: "決済のみ", .tpSl: "TP / SL", .tif: "TIF",
        .liqPrice: "清算価格", .orderValue: "注文価値", .marginRequired: "必要証拠金", .placeOrder: "注文を出す",
        .obPrice: "価格", .obSize: "数量 (USDC)",
        .expandAll: "すべて展開", .collapseAll: "すべて閉じる", .cancelAll: "すべて取消", .hideSmallBalances: "少額を隠す",
        .modifyOrder: "注文変更", .cancel: "取消", .limitClose: "指値決済", .marketClose: "成行決済",
        .trailingStop: "ストップ", .reversePosition: "ドテン",
        .filterType: "種類", .filterSide: "売買", .filterRole: "役割", .filterMarket: "銘柄",
        .market: "銘柄", .quantity: "数量", .pnlRoe: "損益 (ROE %)", .entryPrice: "平均建値",
        .markPrice: "マーク価格", .positionValue: "ポジション価値", .margin: "証拠金", .funding: "資金調達",
        .trigger: "トリガー", .tpSlShort: "TP/SL", .filledSize: "約定数量", .status: "状態",
        .closedPnl: "確定損益", .fee: "手数料", .time: "時刻", .direction: "方向", .rate: "利率", .payment: "支払額", .tradeValue: "約定金額",
        .fundingRate: "資金調達率", .cumulativeFunding: "累計",
        .unifiedAccountSummary: "統合アカウント概要", .unifiedAccountRatio: "統合維持率",
        .portfolioValue: "ポートフォリオ価値", .unrealizedPnl: "未実現損益", .maintMargin: "維持証拠金",
        .unifiedLeverage: "実効レバレッジ", .deposit: "入金", .withdraw: "出金",
        .liveConnected: "接続中", .reconnecting: "再接続", .mockMode: "モック",
        .markOracle: "マーク / オラクル", .vol24h: "24h 出来高", .openInterest: "建玉 (OI)", .fundingCountdown: "資金調達率 / 残時間",
        .searchPair: "銘柄を検索", .favorites: "お気に入り", .allMarkets: "すべて", .perps: "無期限", .spot: "現物",
        .volOI: "出来高 / OI", .lastPrice24h: "価格 / 24h",
        .settingsTitle: "設定", .settingsTrading: "取引", .settingsOrderBook: "板情報",
        .settingsDisplay: "表示", .settingsNotifications: "通知・サウンド",
        .keepAlive: "取引接続を維持", .orderConfirm: "発注確認", .closeConfirm: "決済確認",
        .reverseConfirm: "ドテン確認", .clickBookSetSize: "板クリックで数量入力", .animateBook: "板アニメーション",
        .showChartTrades: "チャートに注文表示", .showPnl: "損益を表示",
        .bgFillNotify: "バックグラウンド約定通知", .playSoundOnFill: "約定サウンド",
        .termsOfUse: "利用規約", .privacyPolicy: "プライバシーポリシー",
        .login: "ログイン", .logout: "ログアウト",
        .twoFATitle: "認証コードを入力",
        .twoFAEmailSubtitle: "メール宛に送信された6桁のコードを入力してください。",
        .twoFAGoogleSubtitle: "Google Authenticator の6桁コードを入力してください。",
        .emailPlaceholder: "you@example.com", .sendCode: "コード送信", .verifyCode: "認証してログイン",
        .methodEmail: "メール", .methodAuthenticator: "Google認証",
        .chartCandles: "ローソク足", .chartHeikinAshi: "平均足 (Heikin Ashi)",
        .totalUnrealizedPnl: "合計未実現PnL", .estimatedPnl: "想定損益",
        .confirmMarketCloseTitle: "成行決済の確認", .confirmReverseTitle: "ドテン（反転）の確認", .confirmCancelAllTitle: "全注文取消の確認", .back: "戻る",
        .enterRecipientAddress: "受取アドレスを入力", .invalidAddressFormat: "無効なアドレス形式",
        .recipientAddress: "受取アドレス", .youReceive: "受取内容", .estimatedTime: "処理時間",
        .walletRemovedFromKeychain: "Keychain から削除しました。",
        .profileName: "プロファイル名", .masterWalletAddress: "マスターウォレットアドレス (0x...)",
        .apiAgentPrivateKey: "API / Agent 秘密鍵 (Keychain 保存)",
        .apiAgentKeyNotice: "※ 秘密鍵は iOS Keychain (kSecAttrAccessibleWhenUnlockedThisDeviceOnly) に暗号化保存されます。平文保存はしません。出金権限のない API/Agent 鍵のみ登録してください。",
        .saveToKeychainAndConnect: "Keychain に保存して接続",
        .apiAgentKeyTitle: "API / Agent 鍵 (REAL)",
        .confirmMarketCloseBody: "%@ %@ (%@ %@ / %@) を成行で全決済します。想定損益: %@",
        .confirmReverseBody: "%@ を %@ → %@ に同数量 (%@ / %@) で反転します。",
        .confirmCancelAllBody: "未約定の注文 %ld 件をすべて取り消します。",
        .maxShort: "最大", .leverageShort: "レバ", .worstPrice: "許容価格 (IOC)",
        .stopDistance: "現在値からの幅 (%)",
        .transfersUnsupported: "このアプリは入金・出金に未対応です。",
        .modifyUnsupported: "注文の変更は未対応です。取り消してから出し直してください。",
        .submitting: "送信中…", .submitInProgress: "前の操作を送信中です。",
        .syncFailed: "アカウントの同期に失敗しました。表示中のポジションと注文は古い可能性があります。",
        .dataStale: "価格またはポジションが最新ではありません。何も送信していません。",
        .walletChanged: "アカウントまたはネットワークが変わりました。何も送信していません。",
        .positionGone: "ポジションが見つかりません。決済済みか変更された可能性があります。何も送信していません。",
        .positionChanged: "ポジション数量が変わりました。何も送信していません。もう一度確認してください。",
        .stopWrongSide: "トリガーが現在値の損切り側ではなくなりました。何も送信していません。",
        .orderFilled: "約定", .orderResting: "注文は板に残っています",
        .orderCanceled: "注文を取り消しました",
        .orderUnconfirmed: "送信しましたが結果は未確認です。注文とポジションを確認してください。",
        .stopAccepted: "ストップ注文を受け付けました", .cancelAllResult: "取消",
        .resultUnknown: "結果不明。取引所に届いた可能性があります。再操作の前に注文とポジションを確認してください。",
        .keyUnavailable: "秘密鍵を読み出せないため、何も送信していません。アプリを再起動するか、ウォレットを登録し直してください。",
        .cancelConfirm: "キャンセル確認", .confirmCancelTitle: "注文取消の確認",
        .confirmCancelBody: "次の注文を取り消します。", .confirmCancelAction: "この注文を取り消す",
        .orderGone: "この注文はもう残っていません。約定または取消済みの可能性があります。"
    ]

    private static let zhHans: [L10nKey: String] = [
        .tabMarkets: "市场", .tabTrade: "交易", .tabAccount: "账户",
        .subChart: "图表", .subOrderBook: "订单簿", .subTrades: "最新成交", .subFunding: "资金费",
        .ledgerBalances: "余额", .ledgerPositions: "仓位", .ledgerOpenOrders: "委托",
        .ledgerTwap: "TWAP", .ledgerTradeHistory: "成交记录", .ledgerFundingHistory: "资金费率", .ledgerOrderHistory: "历史委托",
        .limitOrder: "限价", .marketOrder: "市价", .crossMargin: "全仓", .isolatedMargin: "逐仓",
        .buyLong: "买入 / 做多", .sellShort: "卖出 / 做空", .available: "可用", .priceUSDC: "价格 (USDC)",
        .size: "数量", .mid: "Mid", .reduceOnly: "只减仓", .tpSl: "止盈/止损", .tif: "TIF",
        .liqPrice: "强平价格", .orderValue: "订单价值", .marginRequired: "所需保证金", .placeOrder: "下单",
        .obPrice: "价格", .obSize: "数量 (USDC)",
        .expandAll: "全部展开", .collapseAll: "全部关闭", .cancelAll: "取消所有", .hideSmallBalances: "隐藏小额余额",
        .modifyOrder: "修改订单", .cancel: "取消", .limitClose: "限价 关闭", .marketClose: "市价 关闭",
        .trailingStop: "止损", .reversePosition: "反手",
        .filterType: "类型", .filterSide: "方向", .filterRole: "角色", .filterMarket: "市场",
        .market: "市场", .quantity: "数量", .pnlRoe: "盈亏 (ROE %)", .entryPrice: "开仓价格",
        .markPrice: "标记价格", .positionValue: "仓位价值", .margin: "保证金", .funding: "资金费",
        .trigger: "触发条件", .tpSlShort: "止盈/止损", .filledSize: "成交大小", .status: "状态",
        .closedPnl: "已关闭盈亏", .fee: "费用", .time: "时间", .direction: "方向", .rate: "利率", .payment: "支付", .tradeValue: "成交金额",
        .fundingRate: "资金费率", .cumulativeFunding: "累计资金费率",
        .unifiedAccountSummary: "统一账户概要", .unifiedAccountRatio: "统一账户比率",
        .portfolioValue: "投资组合价值", .unrealizedPnl: "未实现盈亏", .maintMargin: "合约维持保证金",
        .unifiedLeverage: "统一账户杠杆", .deposit: "存款", .withdraw: "提款",
        .liveConnected: "实时", .reconnecting: "重连", .mockMode: "模拟",
        .markOracle: "标记/预言机", .vol24h: "24小时成交量", .openInterest: "合约持仓量", .fundingCountdown: "资金费/倒计时",
        .searchPair: "搜索", .favorites: "收藏夹", .allMarkets: "所有", .perps: "合约", .spot: "现货",
        .volOI: "成交量 / 持仓量", .lastPrice24h: "最后价格 / 24h",
        .settingsTitle: "设置", .settingsTrading: "交易", .settingsOrderBook: "订单簿",
        .settingsDisplay: "显示", .settingsNotifications: "通知与声音",
        .keepAlive: "保持交易连接", .orderConfirm: "下单确认", .closeConfirm: "平仓确认",
        .reverseConfirm: "反向仓位确认", .clickBookSetSize: "点击订单簿设置数量", .animateBook: "动画订单簿",
        .showChartTrades: "在图表上显示订单", .showPnl: "显示盈亏",
        .bgFillNotify: "显示后台成交通知", .playSoundOnFill: "成交时播放声音",
        .termsOfUse: "使用条款", .privacyPolicy: "隐私政策",
        .login: "登录", .logout: "退出登录",
        .twoFATitle: "输入验证码",
        .twoFAEmailSubtitle: "请输入发送至您邮箱的6位验证码。",
        .twoFAGoogleSubtitle: "请输入 Google Authenticator 生成的6位验证码。",
        .emailPlaceholder: "you@example.com", .sendCode: "发送验证码", .verifyCode: "验证并登录",
        .methodEmail: "邮箱", .methodAuthenticator: "谷歌验证器",
        .chartCandles: "K线图", .chartHeikinAshi: "平均K线 (Heikin Ashi)",
        .totalUnrealizedPnl: "总未实现盈亏", .estimatedPnl: "预计盈亏",
        .confirmMarketCloseTitle: "确认市价平仓", .confirmReverseTitle: "确认反手", .confirmCancelAllTitle: "确认取消所有订单", .back: "返回",
        .enterRecipientAddress: "请输入收款地址", .invalidAddressFormat: "地址格式无效",
        .recipientAddress: "收款地址", .youReceive: "您将收到", .estimatedTime: "处理时间",
        .walletRemovedFromKeychain: "已从 Keychain 删除。",
        .profileName: "配置文件名称", .masterWalletAddress: "主钱包地址 (0x...)",
        .apiAgentPrivateKey: "API / Agent 私钥 (Keychain)",
        .apiAgentKeyNotice: "※ 私钥将加密存储在 iOS Keychain (kSecAttrAccessibleWhenUnlockedThisDeviceOnly) 中，不会明文保存。请仅注册仅用于交易的 API/Agent 密钥。",
        .saveToKeychainAndConnect: "保存至 Keychain 并连接",
        .apiAgentKeyTitle: "API / Agent 密钥 (REAL)",
        .confirmMarketCloseBody: "按市价全平 %@ %@ (%@ %@ / %@)。预计盈亏: %@",
        .confirmReverseBody: "将 %@ 从 %@ 反手至 %@，数量 %@ (%@)。",
        .confirmCancelAllBody: "将取消全部 %ld 个未成交订单。",
        .maxShort: "最大", .leverageShort: "杠杆", .worstPrice: "最差价格 (IOC)",
        .stopDistance: "距标记价幅度 (%)",
        .transfersUnsupported: "本应用不支持存款和提款。",
        .modifyUnsupported: "暂不支持修改订单，请撤销后重新下单。",
        .submitting: "发送中…", .submitInProgress: "上一个操作仍在发送中。",
        .syncFailed: "账户同步失败。显示的持仓和订单可能不是最新的。",
        .dataStale: "价格或持仓不是最新的。未发送任何内容。",
        .walletChanged: "账户或网络已变更。未发送任何内容。",
        .positionGone: "未找到持仓，可能已平仓或变化。未发送任何内容。",
        .positionChanged: "持仓数量已变化。未发送任何内容，请重新确认。",
        .stopWrongSide: "触发价已不在当前价格的止损一侧。未发送任何内容。",
        .orderFilled: "已成交", .orderResting: "订单已挂单",
        .orderCanceled: "订单已撤销",
        .orderUnconfirmed: "已发送，但结果未确认。请检查订单和持仓。",
        .stopAccepted: "止损单已受理", .cancelAllResult: "已撤销",
        .resultUnknown: "结果未知。请求可能已到达交易所，重试前请检查订单和持仓。",
        .keyUnavailable: "无法读取私钥，未发送任何内容。请重启应用或重新添加钱包。",
        .cancelConfirm: "撤单确认", .confirmCancelTitle: "确认撤单",
        .confirmCancelBody: "将撤销以下订单。", .confirmCancelAction: "撤销此订单",
        .orderGone: "该订单已不存在，可能已成交或撤销。"
    ]
}
