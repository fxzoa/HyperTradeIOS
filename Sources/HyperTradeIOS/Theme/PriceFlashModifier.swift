import SwiftUI

public enum PriceFlashDirection: Sendable, Equatable {
    case none
    case up
    case down

    public static func detect(previous: Double?, current: Double) -> PriceFlashDirection {
        guard let previous,
              previous.isFinite,
              current.isFinite,
              previous > 0,
              current > 0,
              current != previous else {
            return .none
        }
        return current > previous ? .up : .down
    }
}

public enum PriceFlashConfig {
    public static let durationNanoseconds: UInt64 = 600_000_000
}

private struct PriceFlashModifier: ViewModifier {
    let price: Double
    let identity: String?
    let cornerRadius: CGFloat

    @State private var previousPrice: Double?
    @State private var previousIdentity: String?
    @State private var flash: PriceFlashDirection = .none
    @State private var clearTask: Task<Void, Never>?

    private var flashBackground: Color {
        switch flash {
        case .up:
            return DesignTokens.priceFlashUp
        case .down:
            return DesignTokens.priceFlashDown
        case .none:
            return .clear
        }
    }

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(flashBackground)
                    .padding(.horizontal, -3)
                    .padding(.vertical, -1)
            )
            .onAppear {
                previousPrice = price
                previousIdentity = identity
            }
            .onChange(of: identity) { _, newIdentity in
                guard newIdentity != previousIdentity else { return }
                clearTask?.cancel()
                previousIdentity = newIdentity
                previousPrice = price
                flash = .none
            }
            .onChange(of: price) { _, newPrice in
                guard identity == previousIdentity else {
                    previousIdentity = identity
                    previousPrice = newPrice
                    return
                }
                let direction = PriceFlashDirection.detect(previous: previousPrice, current: newPrice)
                previousPrice = newPrice
                guard direction != .none else { return }

                clearTask?.cancel()
                flash = direction
                clearTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: PriceFlashConfig.durationNanoseconds)
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeOut(duration: 0.16)) {
                        flash = .none
                    }
                }
            }
            .onDisappear {
                clearTask?.cancel()
            }
    }
}

extension View {
    func priceFlash(_ price: Double, identity: String? = nil, cornerRadius: CGFloat = 4) -> some View {
        modifier(PriceFlashModifier(price: price, identity: identity, cornerRadius: cornerRadius))
    }
}
