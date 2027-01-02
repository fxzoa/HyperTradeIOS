import Foundation

/// Range of the funding tab. Hyperliquid settles funding every hour and every range plots those
/// hourly rates; the selection only decides how far back they go.
public enum FundingRange: String, CaseIterable, Identifiable, Sendable {
    case oneHour = "1H"
    case eightHours = "8H"
    case oneDay = "1D"

    public var id: String { rawValue }

    public var lookbackSeconds: TimeInterval {
        switch self {
        case .oneHour: return 24 * 60 * 60
        case .eightHours: return 3 * 24 * 60 * 60
        case .oneDay: return 7 * 24 * 60 * 60
        }
    }

    public var lookbackLabel: String {
        switch self {
        case .oneHour: return "24H"
        case .eightHours: return "3D"
        case .oneDay: return "7D"
        }
    }

    /// The hourly points inside this range, in the order given.
    public func points(from points: [FundingPoint], now: Date = Date()) -> [FundingPoint] {
        let cutoff = now.addingTimeInterval(-lookbackSeconds)
        return points.filter { $0.time > cutoff }
    }
}
