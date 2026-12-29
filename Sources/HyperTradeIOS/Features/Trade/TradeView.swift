import SwiftUI

struct TradeView: View {
    @Bindable var store: TradingStore
    @State private var selectedSide: TradeSide = .long
    @State private var orderType: OrderType = .limit
    @State private var marginMode: MarginMode = .cross
    @State private var priceText: String = "0.22782"
    @State private var sizeText: String = "100"
    @State private var sliderPercent: Double = 0
    @State private var reduceOnly: Bool = false
    @State private var tif: TimeInForce = .gtc

    private let tickOptions: [Double] = [0.00001, 0.0001, 0.001, 0.01]

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                PairHeaderView(store: store, showSwitch: true)

                // Split Order Entry (left ~55%) + Order Book (right ~45%)
                HStack(alignment: .top, spacing: 8) {
                    orderEntryColumn
                        .frame(maxWidth: .infinity)
                        .layoutPriority(1.2)

                    orderBookColumn
                        .frame(width: 158)
                }
                .padding(.horizontal, 10)

                SharedLedgerView(store: store)
                    .padding(.bottom, 16)
            }
        }
    }

    private var orderEntryColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                pickerPill(orderType == .limit ? store.t(.limitOrder) : store.t(.marketOrder)) {
                    orderType = orderType == .limit ? .market : .limit
                }
                pickerPill(marginMode == .cross ? store.t(.crossMargin) : store.t(.isolatedMargin)) {
                    marginMode = marginMode == .cross ? .isolated : .cross
                }
                pickerPill("\(store.activeTicker.maxLeverage)x") {}
            }

            // Segmented Buy/Sell
            HStack(spacing: 0) {
                sideSegment(.long, store.t(.buyLong))
                sideSegment(.short, store.t(.sellShort))
            }
            .background(DesignTokens.surfaceInput)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.controlRadius))

            HStack {
                Text(store.t(.available))
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.textSecondary)
                Spacer()
                Text(String(format: "%.2f USDC", store.account.availableUSDC))
                    .font(.system(size: 11, weight: .medium))
                    .tabularNumber()
                    .foregroundStyle(DesignTokens.textPrimary)
            }

            // Price input with Mid button
            if orderType == .limit {
                HStack {
                    TextField(store.t(.priceUSDC), text: $priceText)
                        .keyboardType(.decimalPad)
                        .font(.system(size: 13))
                        .tabularNumber()
                        .foregroundStyle(DesignTokens.textPrimary)
                    Button(store.t(.mid)) {
                        priceText = String(format: "%.\(store.activeTicker.priceDecimals)f", store.orderBook.midPrice)
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DesignTokens.accentTeal)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(DesignTokens.surfaceInput)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.controlRadius))
                .overlay(RoundedRectangle(cornerRadius: DesignTokens.controlRadius).stroke(DesignTokens.border, lineWidth: 1))
            }

            // Size input
            HStack {
                TextField(store.t(.size), text: $sizeText)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 13))
                    .tabularNumber()
                    .foregroundStyle(DesignTokens.textPrimary)
                Text(store.activeTicker.baseAsset)
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.textSecondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(DesignTokens.surfaceInput)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.controlRadius))
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.controlRadius).stroke(DesignTokens.border, lineWidth: 1))

            // Percentage slider
            HStack(spacing: 8) {
                Slider(value: $sliderPercent, in: 0...100, step: 25)
                    .tint(selectedSide.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                Text("\(Int(sliderPercent))%")
                    .font(.system(size: 11))
                    .tabularNumber()
                    .foregroundStyle(DesignTokens.textPrimary)
                    .frame(width: 34)
            }

            HStack {
                Toggle(store.t(.reduceOnly), isOn: $reduceOnly)
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.textSecondary)
                    .tint(DesignTokens.accentTeal)
            }

            HStack {
                Text(store.t(.tif))
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.textSecondary)
                Spacer()
                Menu(tif.rawValue) {
                    ForEach(TimeInForce.allCases, id: \.self) { item in
                        Button(item.rawValue) { tif = item }
                    }
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(DesignTokens.textPrimary)
            }

            // Order summary metrics
            let parsedPrice = Double(priceText) ?? store.activeTicker.markPrice
            let parsedSize = Double(sizeText) ?? 0
            let orderVal = parsedPrice * parsedSize
            let reqMargin = orderVal / Double(max(store.activeTicker.maxLeverage, 1))
            let liq = selectedSide.isLong ? parsedPrice * 0.72 : parsedPrice * 1.35

            VStack(spacing: 4) {
                summaryRow(store.t(.liqPrice), String(format: "%.5f", liq), valueColor: DesignTokens.accentCoral)
                summaryRow(store.t(.orderValue), String(format: "$%.2f", orderVal))
                summaryRow(store.t(.marginRequired), String(format: "$%.2f", reqMargin))
            }

            // Submit CTA
            Button {
                store.submitOrder(
                    side: selectedSide,
                    type: orderType,
                    price: parsedPrice,
                    size: parsedSize,
                    reduceOnly: reduceOnly,
                    tif: tif
                )
            } label: {
                Text(store.t(.placeOrder))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(parsedSize > 0 ? DesignTokens.background : DesignTokens.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        parsedSize > 0
                            ? (selectedSide.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                            : (selectedSide.isLong ? DesignTokens.accentTealMuted : DesignTokens.accentCoralMuted)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.controlRadius))
            }
            .disabled(parsedSize <= 0)
        }
    }

    private var orderBookColumn: some View {
        VStack(spacing: 4) {
            HStack {
                Text(store.t(.obPrice))
                Spacer()
                Text(store.t(.obSize))
            }
            .font(.system(size: 10))
            .foregroundStyle(DesignTokens.textSecondary)

            ForEach(store.orderBook.asks) { level in
                orderBookRow(level)
            }

            Text(String(format: "$%.\(store.activeTicker.priceDecimals)f", store.orderBook.midPrice))
                .font(.system(size: 14, weight: .bold))
                .tabularNumber()
                .foregroundStyle(DesignTokens.textPrimary)
                .padding(.vertical, 4)

            ForEach(store.orderBook.bids) { level in
                orderBookRow(level)
            }

            HStack {
                Menu {
                    ForEach(tickOptions, id: \.self) { opt in
                        Button(String(format: "%g", opt)) {
                            store.updateTickSize(opt)
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(String(format: "%g", store.selectedTickSize))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8))
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(DesignTokens.textPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(DesignTokens.surfaceInput)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                Spacer()
            }
            .padding(.top, 4)
        }
        .padding(8)
        .tradingCardStyle()
    }

    private func orderBookRow(_ level: OrderBookLevel) -> some View {
        ZStack(alignment: .trailing) {
            GeometryReader { geo in
                let barWidth = max(4, geo.size.width * level.depthRatio)
                Rectangle()
                    .fill(level.side.isLong ? DesignTokens.accentTealMuted : DesignTokens.accentCoralMuted)
                    .frame(width: barWidth)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            HStack {
                Text(String(format: "%.\(store.activeTicker.priceDecimals)f", level.price))
                    .foregroundStyle(level.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                Spacer()
                Text(String(format: "%.0f", level.sizeUSDC))
                    .foregroundStyle(DesignTokens.textPrimary)
            }
            .font(.system(size: 11))
            .tabularNumber()
            .padding(.horizontal, 2)
        }
        .frame(height: 19)
    }

    private func sideSegment(_ side: TradeSide, _ title: String) -> some View {
        Button {
            selectedSide = side
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(
                    selectedSide == side
                        ? (side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                        : DesignTokens.textSecondary
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(
                    selectedSide == side
                        ? (side.isLong ? DesignTokens.accentTealMuted : DesignTokens.accentCoralMuted)
                        : .clear
                )
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.controlRadius))
        }
    }

    private func pickerPill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Text(title)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8))
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(DesignTokens.textPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(DesignTokens.surfaceInput)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(DesignTokens.border, lineWidth: 1))
        }
    }

    private func summaryRow(_ label: String, _ value: String, valueColor: Color = DesignTokens.textPrimary) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(DesignTokens.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 10, weight: .medium))
                .tabularNumber()
                .foregroundStyle(valueColor)
        }
    }
}
