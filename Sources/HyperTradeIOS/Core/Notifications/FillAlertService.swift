import Foundation
#if canImport(AudioToolbox)
import AudioToolbox
#endif
#if canImport(UserNotifications)
import UserNotifications
#endif

/// Plays a system sound and posts local notifications for new exchange fills.
public struct FillAlertService: Sendable {
    /// Built-in iOS system sound "Tink" (not a bundled asset; audible check pending on device).
    private static let fillSystemSoundID: UInt32 = 1057

    public init() {}

    public func requestAuthorizationIfNeeded() {
        #if canImport(UserNotifications)
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        #endif
    }

    public func playFillSound() {
        #if canImport(AudioToolbox)
        AudioServicesPlaySystemSound(SystemSoundID(Self.fillSystemSoundID))
        #endif
    }

    public func postFillNotification(for fill: TradeFill, withSound: Bool) {
        #if canImport(UserNotifications)
        let content = UNMutableNotificationContent()
        content.title = "\(fill.baseAsset) · \(fill.actionLabel)"
        content.body = "\(TrimNumberFormatter.formatSize(fill.size, maxDecimals: 5)) @ \(TrimNumberFormatter.formatPriceGrouped(fill.price, decimals: 5))"
        if withSound {
            content.sound = .default
        }
        let identifier = "fill-\(fill.exchangeTid.map(String.init) ?? fill.id.uuidString)"
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { _ in }
        #endif
    }
}
