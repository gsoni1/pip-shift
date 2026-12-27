/// Window motion is independent of the screen-check frequency.
public enum WindowMotion: Sendable {
    case system, instant

    public init(instantSnap: Bool, voiceOver: Bool, switchControl: Bool) {
        self = instantSnap && !voiceOver && !switchControl ? .instant : .system
    }

    /// Scope the Chrome accessibility override to a single synchronous position
    /// write. Unsupported or already-disabled attributes are left alone.
    public func perform<Result>(enhancedUI: () -> Bool?, setEnhancedUI: (Bool) -> Bool,
                                move: () throws -> Result) rethrows -> Result {
        guard self == .instant, enhancedUI() == true else { return try move() }
        _ = setEnhancedUI(false)
        defer {
            // An unacknowledged write can still have reached the other process.
            if !setEnhancedUI(true), enhancedUI() == false { _ = setEnhancedUI(true) }
        }
        return try move()
    }

    /// Verify snaps immediately. If Chrome animates anyway, give it the
    /// same overall time to settle as an ordinary move.
    public func confirmationDelays(for mode: AdjustmentMode) -> [Int] {
        if self == .instant { return [0, 16, 24, 60, 80, 100, 140, 360, 500] }
        return mode == .realTime ? [40, 60, 80, 100, 140, 360, 500] : [180, 240, 360, 500]
    }
}
