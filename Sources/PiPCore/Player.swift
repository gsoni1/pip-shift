import CoreGraphics
import Foundation

/// The window number alone can be reused by WindowServer across processes.
public struct PlayerID: Equatable, Sendable {
    public let pid: pid_t
    public let number: CGWindowID

    public init(pid: pid_t, number: CGWindowID) {
        self.pid = pid
        self.number = number
    }
}

public struct Player: Equatable, Sendable {
    public let id: PlayerID
    public let frame: CGRect

    public init(id: PlayerID, frame: CGRect) {
        self.id = id
        self.frame = frame
    }

    public func matches(_ other: Player) -> Bool {
        id == other.id && Self.close(frame, other.frame)
    }

    /// AX and WindowServer can round differently on scaled external displays.
    public static func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 2 && abs(a.minY - b.minY) <= 2 &&
        abs(a.width - b.width) <= 2 && abs(a.height - b.height) <= 2
    }

    public static func isPiPName(_ name: String?) -> Bool {
        guard let name, name.count < 80 else { return false }
        let normalized = name.lowercased().filter { $0.isLetter || $0.isNumber }
        return normalized == "pictureinpicture" || normalized == "pictureinpicturewindow"
    }

    /// Both a verified Chrome process and a matching AX window are also required.
    public static func isFloatingCandidate(layer: Int, frame: CGRect) -> Bool {
        layer == Int(CGWindowLevelForKey(.floatingWindow)) &&
        frame.width >= 100 && frame.height >= 75 && frame.isFiniteRect
    }
}

private extension CGRect {
    var isFiniteRect: Bool {
        !isInfinite && !isNull && origin.x.isFinite && origin.y.isFinite &&
        width.isFinite && height.isFinite
    }
}

/// Records user intent separately from the last position that we requested.
public struct MovementHistory {
    private var last: Player?
    private var changedAt: TimeInterval?
    public private(set) var preferred: CGPoint?
    public private(set) var manual = false

    public init() {}

    public mutating func observe(_ player: Player, at time: TimeInterval) {
        defer { last = player }
        guard let last, last.id == player.id else {
            preferred = player.frame.origin
            changedAt = nil
            manual = false
            return
        }
        if !last.matches(player) {
            preferred = player.frame.origin
            changedAt = time
            manual = true
        }
    }

    public mutating func didMove(to player: Player, at time: TimeInterval) {
        last = player
        changedAt = time
        manual = false
    }

    public func isHolding(at time: TimeInterval, mode: AdjustmentMode = .standard) -> Bool {
        guard let changedAt else { return false }
        return time < changedAt + (manual ? 12 : mode.moveCooldown)
    }
}

public struct Screen: Equatable, Sendable {
    public let id: CGDirectDisplayID
    public let frame: CGRect
    public let visible: CGRect

    /// AppKit's Y axis points up. AX, ScreenCaptureKit and our layout all point down.
    public init(id: CGDirectDisplayID, appKitFrame: CGRect, visibleFrame: CGRect, primaryHeight: CGFloat) {
        func flip(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
        }
        self.id = id
        frame = flip(appKitFrame)
        visible = flip(visibleFrame)
    }

    public static func containing(_ window: CGRect, in screens: [Screen]) -> Screen? {
        func area(_ screen: Screen) -> CGFloat {
            let overlap = screen.frame.intersection(window)
            return overlap.isNull ? 0 : overlap.width * overlap.height
        }
        guard let best = screens.max(by: { area($0) < area($1) }), area(best) > 0 else { return nil }
        return best
    }
}
