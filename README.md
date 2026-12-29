# HyperTradeIOS

`/mnt/d/pic` のモバイルパーペチュアルDEX UIをベースに設計した **iOS 17+ / SwiftUI** トレードアプリです。  
UI表示言語は **English (`en`) / 日本語 (`ja`) / 简体中文 (`zh-Hans`)** の3言語にリアルタイム対応しています（ヘッダー右上の地球アイコンから切替可能）。

## アーキテクチャ

1. **データ受信・同期層 (`Core/Network/`)**
   - `MarketStreamProtocol`: ライブ接続とモック配信の共通インターフェース
   - `HyperliquidWebSocket`: `URLSessionWebSocketTask`（`allMids` / `l2Book`）＋指数バックオフ再接続＋JSON ping ハートビート監視
   - `MockMarketStream`: 認証情報不要のオフライン検証用Tickストリーム
2. **高頻度バッファ・描画層 (`Core/Buffer/`, `Features/Markets/`)**
   - `RingBuffer<T>`: 固定長・スレッドセーフなリングバッファ（ローソク足 / Tick 保持）
   - `Canvas` ベースのローソク足＋出来高チャートおよび資金調達率バー（将来 `MTKView` / Metal へ差し替え可能）
3. **状態管理層 (`Core/State/`)**
   - `TradingEngineActor`: Swift Concurrency の `actor` による単一データソース（ポジション・指値注文・USDC残高・ROE計算のアトミック更新）
   - `TradingStore`: `@Observable` / `@MainActor` でUIへリアクティブに反映

## ディレクトリ構成

- `project.yml`: XcodeGen プロジェクト定義
- `Package.swift`: SwiftPM コアロジック・テスト定義
- `Sources/HyperTradeIOS/Theme/DesignTokens.swift`: ダークティール系カラー・等幅数値トークン
- `Sources/HyperTradeIOS/Core/Localization/L10n.swift`: 英語・日本語・簡体字中国語の多言語辞書
- `Sources/HyperTradeIOS/App/`: `HyperTradeApp.swift`, `RootTabView.swift`（共通ヘッダー＋3タブ）
- `Sources/HyperTradeIOS/Features/Trade/`: 分割注文フォーム＋板情報（デプスバー・Tickサイズ切替）
- `Sources/HyperTradeIOS/Features/Markets/`: チャート・板・歩み値・資金調達率
- `Sources/HyperTradeIOS/Features/Account/`: 統合アカウント概要＋入出金CTA
- `Sources/HyperTradeIOS/Features/SharedLedger/`: 折りたたみ式アコーディオン（残高・ポジション・注文・約定履歴・資金調達履歴）

## macOS / Xcode でのビルド手順

```bash
cd HyperTradeIOS
# XcodeGen がある場合
xcodegen generate
open HyperTradeIOS.xcodeproj

# コアロジックの単体テスト
swift test
```
