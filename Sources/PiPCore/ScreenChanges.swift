/// One accepted background per player session. The caller captures the display
/// without the PiP window, so neither its video nor its position is part of the key.
public struct ScreenChanges: Sendable {
    private struct Background: Equatable, Sendable {
        let player: PlayerID
        let screen: Screen
        let fingerprint: Int
    }

    private var accepted: Background?

    public init() {}

    public func needsCheck(for player: PlayerID, on screen: Screen, fingerprint: Int,
                           force: Bool = false) -> Bool {
        force || accepted != Background(player: player, screen: screen, fingerprint: fingerprint)
    }

    /// Only commit after a clear result or a verified move. A discarded
    /// proposal (for example, due to a foreground app change) can be retried.
    public mutating func accept(for player: PlayerID, on screen: Screen, fingerprint: Int) {
        accepted = Background(player: player, screen: screen, fingerprint: fingerprint)
    }

    public mutating func reset() { accepted = nil }
}
