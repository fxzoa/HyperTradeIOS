import Foundation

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
