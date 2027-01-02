import Foundation

extension TradingEngineActor {
    // MARK: - Markets, Candles & Order Book

    public func selectMarket(symbol: String, tickSize: Double) -> TradingSnapshot {
        guard let idx = markets.firstIndex(where: { $0.symbol == symbol }) else {
            return currentSnapshot()
        }
        activeSymbol = symbol
        let selected = markets[idx]
        rawOrderBook = nil
        orderBook = Self.emptyGroupedOrderBook(symbol: selected.symbol, midPrice: selected.markPrice, tickSize: tickSize)
        candleBuffer.clear()
        tickBuffer.clear()
        fundingPoints = []
        if selected.markPrice > 0 {
            tickBuffer.append(selected.markPrice)
        }
        return currentSnapshot()
    }

    public func selectTimeframe(_ timeframe: String) -> TradingSnapshot {
        activeTimeframe = timeframe
        candleBuffer.clear()
        return currentSnapshot()
    }

    public func replaceCandles(_ newCandles: [Candle], timeframe: String) -> TradingSnapshot {
        guard !newCandles.isEmpty, timeframe == activeTimeframe else {
            return currentSnapshot()
        }
        candleBuffer.clear()
        for candle in newCandles {
            candleBuffer.append(candle)
        }
        return currentSnapshot()
    }

    public func applyMarketContexts(_ contexts: [String: MarketContextSnapshot]) -> TradingSnapshot {
        var existingByBase = Dictionary(
            uniqueKeysWithValues: markets.enumerated().map { ($0.element.baseAsset, $0.offset) }
        )

        for (base, ctx) in contexts {
            guard ctx.markPx.isFinite, ctx.markPx > 0 else { continue }
            if ctx.prevDayPx.isFinite, ctx.prevDayPx > 0 {
                prevDayPrices[base] = ctx.prevDayPx
            }
            let daily = dailyChange(base: base, markPx: ctx.markPx)

            if let i = existingByBase[base] {
                markets[i].markPrice = ctx.markPx
                markets[i].oraclePrice = ctx.oraclePx
                markets[i].volume24hUSDC = ctx.volume24hUSDC
                markets[i].openInterestUSDC = ctx.openInterestUSDC
                markets[i].fundingRatePercent = ctx.fundingRatePercent
                if let maxLev = ctx.maxLeverage, maxLev > 0 {
                    markets[i].maxLeverage = maxLev
                }
                if let daily {
                    markets[i].change24h = daily.change24h
                    markets[i].change24hPercent = daily.change24hPercent
                }
            } else if !ctx.isDelisted {
                markets.append(
                    Self.makeMarketTicker(
                        from: ctx,
                        change24h: daily?.change24h ?? 0,
                        change24hPercent: daily?.change24hPercent ?? 0,
                        isFavorite: favoriteSymbols.contains("\(base)-USDC")
                    )
                )
                existingByBase[base] = markets.count - 1
            }
        }

        markets.sort {
            if $0.volume24hUSDC != $1.volume24hUSDC {
                return $0.volume24hUSDC > $1.volume24hUSDC
            }
            return $0.symbol < $1.symbol
        }

        if let pending = pendingSelectedSymbol,
           let match = markets.first(where: { $0.symbol == pending }) {
            pendingSelectedSymbol = nil
            activeSymbol = match.symbol
            let fallbackTick = MarketTicker.fallbackTickSize(forPriceDecimals: match.priceDecimals)
            orderBook = Self.emptyGroupedOrderBook(symbol: match.symbol, midPrice: match.markPrice, tickSize: fallbackTick)
            candleBuffer.clear()
            tickBuffer.clear()
            if match.markPrice > 0 {
                tickBuffer.append(match.markPrice)
            }
        }
        return currentSnapshot()
    }

    private func dailyChange(base: String, markPx: Double) -> (change24h: Double, change24hPercent: Double)? {
        guard let prev = prevDayPrices[base], prev.isFinite, prev > 0 else { return nil }
        let diff = markPx - prev
        return (diff, (diff / prev) * 100.0)
    }

    private static func makeMarketTicker(
        from ctx: MarketContextSnapshot,
        change24h: Double,
        change24hPercent: Double,
        isFavorite: Bool
    ) -> MarketTicker {
        MarketTicker(
            symbol: "\(ctx.coin)-USDC",
            baseAsset: ctx.coin,
            category: CoinCategoryCatalog.category(for: ctx.coin),
            maxLeverage: max(1, ctx.maxLeverage ?? 1),
            markPrice: ctx.markPx,
            oraclePrice: ctx.oraclePx,
            volume24hUSDC: ctx.volume24hUSDC,
            openInterestUSDC: ctx.openInterestUSDC,
            fundingRatePercent: ctx.fundingRatePercent,
            change24h: change24h,
            change24hPercent: change24hPercent,
            priceDecimals: TrimNumberFormatter.hyperliquidPriceDecimals(for: ctx.markPx, szDecimals: ctx.szDecimals ?? 2),
            isFavorite: isFavorite
        )
    }

    public func applyLiveMids(_ mids: [String: Double], tickSize: Double, updateOrderBook: Bool = true) -> TradingSnapshot {
        for i in markets.indices {
            let base = markets[i].baseAsset
            if let mid = mids[base], mid.isFinite, mid > 0 {
                markets[i].markPrice = mid
                markets[i].oraclePrice = mid
                if let daily = dailyChange(base: base, markPx: mid) {
                    markets[i].change24h = daily.change24h
                    markets[i].change24hPercent = daily.change24hPercent
                }
            }
        }
        let ticker = activeTicker
        if updateOrderBook {
            if let rawOrderBook, rawOrderBook.symbol == ticker.symbol {
                orderBook = tickSize > 0 ? rawOrderBook.grouped(by: tickSize) : rawOrderBook
            } else {
                orderBook = Self.emptyGroupedOrderBook(symbol: ticker.symbol, midPrice: ticker.markPrice, tickSize: tickSize)
            }
        }
        for i in positions.indices {
            if let mid = mids[positions[i].baseAsset], mid.isFinite, mid > 0 {
                positions[i].markPrice = mid
            }
        }
        // Update active chart's latest candle in real time
        if let mid = mids[ticker.baseAsset], mid.isFinite, mid > 0 {
            updateLatestCandle(close: mid)
        }
        return currentSnapshot()
    }

    private func updateLatestCandle(close: Double, volumeDelta: Double = 0) {
        guard let last = candleBuffer.snapshot().last else { return }
        let updated = Candle(
            time: last.time,
            open: last.open,
            high: max(last.high, close),
            low: min(last.low, close),
            close: close,
            volume: last.volume + volumeDelta
        )
        candleBuffer.replaceLast(updated)
    }

    public func applyLiveOrderBook(_ snapshot: OrderBookSnapshot, tickSize: Double = 0) -> TradingSnapshot {
        guard snapshot.symbol == activeSymbol else {
            return currentSnapshot()
        }
        // An aggregated book rounds its best bid and ask outwards, so their centre is not the mid.
        // The ticker price comes from `allMids`.
        let tickerPrice = activeTicker.markPrice
        let book = tickerPrice > 0
            ? OrderBookSnapshot(
                symbol: snapshot.symbol,
                midPrice: tickerPrice,
                asks: snapshot.asks,
                bids: snapshot.bids,
                timestamp: snapshot.timestamp
            )
            : snapshot
        rawOrderBook = book
        orderBook = tickSize > 0 ? book.grouped(by: tickSize) : book
        return currentSnapshot()
    }

    private static func emptyGroupedOrderBook(symbol: String, midPrice: Double, tickSize: Double) -> OrderBookSnapshot {
        let base = OrderBookSnapshot(symbol: symbol, midPrice: midPrice, asks: [], bids: [])
        guard tickSize.isFinite, tickSize > 0, midPrice.isFinite, midPrice > 0 else {
            return base
        }
        return base.grouped(by: tickSize, maxLevels: 5)
    }

    public func regroupOrderBook(tickSize: Double) -> TradingSnapshot {
        if let rawOrderBook, rawOrderBook.symbol == activeSymbol {
            orderBook = tickSize > 0 ? rawOrderBook.grouped(by: tickSize) : rawOrderBook
        } else if !orderBook.asks.isEmpty || !orderBook.bids.isEmpty {
            orderBook = tickSize > 0 ? orderBook.grouped(by: tickSize) : orderBook
        }
        return currentSnapshot()
    }

    public func applyPreferences(
        favoriteSymbols savedFavorites: [String]?,
        activeSymbol savedSymbol: String?,
        activeTimeframe savedTimeframe: String
    ) -> TradingSnapshot {
        if let savedFavorites {
            self.favoriteSymbols = Set(savedFavorites)
            for i in markets.indices {
                markets[i].isFavorite = self.favoriteSymbols.contains(markets[i].symbol)
            }
        }
        self.activeTimeframe = savedTimeframe
        if let savedSymbol {
            if let match = markets.first(where: { $0.symbol == savedSymbol }) {
                self.activeSymbol = match.symbol
                let fallbackTick = MarketTicker.fallbackTickSize(forPriceDecimals: match.priceDecimals)
                self.orderBook = Self.emptyGroupedOrderBook(symbol: match.symbol, midPrice: match.markPrice, tickSize: fallbackTick)
                self.pendingSelectedSymbol = nil
            } else {
                self.pendingSelectedSymbol = savedSymbol
            }
        }
        candleBuffer.clear()
        return currentSnapshot()
    }

    public func currentFavoriteSymbols() -> [String] {
        favoriteSymbols.sorted()
    }

    public func toggleFavorite(symbol: String) -> TradingSnapshot {
        if favoriteSymbols.contains(symbol) {
            favoriteSymbols.remove(symbol)
        } else {
            favoriteSymbols.insert(symbol)
        }
        if let idx = markets.firstIndex(where: { $0.symbol == symbol }) {
            markets[idx].isFavorite = favoriteSymbols.contains(symbol)
        }
        return currentSnapshot()
    }

    public func applyMarketTick(markPrice: Double, tickSize: Double = 0.001) -> TradingSnapshot {
        guard markPrice.isFinite, markPrice > 0 else { return currentSnapshot() }

        if let idx = markets.firstIndex(where: { $0.symbol == activeSymbol }) {
            let oldPrice = markets[idx].markPrice
            let delta = markPrice - oldPrice
            markets[idx].markPrice = markPrice
            markets[idx].oraclePrice = markPrice * 1.0002
            if let daily = dailyChange(base: markets[idx].baseAsset, markPx: markPrice) {
                markets[idx].change24h = daily.change24h
                markets[idx].change24hPercent = daily.change24hPercent
            } else {
                markets[idx].change24h += delta
                let base = max(markPrice - markets[idx].change24h, 0.0001)
                markets[idx].change24hPercent = (markets[idx].change24h / base) * 100.0
            }
        }

        let ticker = activeTicker
        tickBuffer.append(markPrice)
        orderBook = Self.emptyGroupedOrderBook(symbol: ticker.symbol, midPrice: markPrice, tickSize: tickSize)

        for i in positions.indices where positions[i].symbol == ticker.symbol {
            positions[i].markPrice = markPrice
        }

        updateLatestCandle(close: markPrice, volumeDelta: Double.random(in: 2500...18000))

        return currentSnapshot()
    }
}
