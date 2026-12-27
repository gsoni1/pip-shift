import Foundation

public enum AdjustmentMode: Sendable {
    case standard, realTime

    public static let liveFrameRate: Int32 = 20

    // In real-time mode ScreenCaptureKit paces active checks. A quiet display
    // still needs periodic checks for player and permission changes.
    public static let heartbeat: Duration = .milliseconds(300)
    public var moveCooldown: TimeInterval { self == .realTime ? 0.35 : 5 }

    public func delay(active: Bool, waitingForPlayer: Bool, warning: Bool,
                      checkNow: Bool) -> Duration {
        if warning { return .seconds(4) }
        if self == .standard || !active {
            return checkNow ? .seconds(4) : .milliseconds(1800)
        }
        if waitingForPlayer { return Self.heartbeat }
        return .milliseconds(80)
    }
}
