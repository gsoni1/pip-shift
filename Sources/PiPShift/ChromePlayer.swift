import ApplicationServices
import Foundation
import PiPCore

enum Lookup: Equatable {
    case none
    case unidentified
    case inaccessible
    case found(Player)
}

/// All synchronous cross-process AX calls happen off the main actor.
actor ChromePlayer {
    private struct Window {
        let player: Player
        let nameMatches: Bool
    }

    private func candidates(in pids: Set<pid_t>) -> [Window] {
        guard !pids.isEmpty, let info = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID
        ) as? [[String: Any]] else { return [] }
        return info.compactMap { entry in
            guard let pid = entry[kCGWindowOwnerPID as String] as? pid_t, pids.contains(pid),
                  let number = entry[kCGWindowNumber as String] as? CGWindowID,
                  let layer = entry[kCGWindowLayer as String] as? Int,
                  let bounds = entry[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds),
                  Player.isFloatingCandidate(layer: layer, frame: frame),
                  (entry[kCGWindowAlpha as String] as? Double ?? 1) > 0 else { return nil }
            let name = entry[kCGWindowName as String] as? String
            return Window(player: Player(id: PlayerID(pid: pid, number: number), frame: frame),
                          nameMatches: Player.isPiPName(name))
        }
    }

    func find(in pids: Set<pid_t>, selected: PlayerID?, under pointer: CGPoint? = nil) -> Lookup {
        var result: Lookup = .none
        for window in candidates(in: pids) {
            let player = window.player
            if let pointer, !player.frame.contains(pointer) { continue }
            // Picking under the pointer is a deliberate, one-window opt-in for
            // localized/untitled players. Never infer PiP from aspect ratio alone.
            let optedIn = pointer != nil || player.id == selected
            guard let ax = element(for: player) else {
                if window.nameMatches || optedIn { result = .inaccessible }
                continue
            }
            let recognized = window.nameMatches || Player.isPiPName(value(ax, kAXTitleAttribute) as? String)
                || Player.isPiPName(value(ax, kAXIdentifierAttribute) as? String)
            guard recognized || optedIn else {
                if result == .none { result = .unidentified }
                continue
            }
            guard movable(ax) else { result = .inaccessible; continue }
            return .found(player)
        }
        return result
    }

    enum Move { case success, stale, denied }

    func move(_ player: Player, to origin: CGPoint, motion: WindowMotion) -> Move {
        guard !Task.isCancelled, AXIsProcessTrusted(),
              let window = candidates(in: [player.id.pid]).first(where: { $0.player.matches(player) }),
              let ax = element(for: window.player), movable(ax),
              let actual = frame(ax), Player.close(player.frame, actual) else { return .stale }
        var destination = origin
        guard let position = AXValueCreate(.cgPoint, &destination) else { return .denied }
        guard !Task.isCancelled, !mouseDown else { return .stale }

        // AppKit can animate AXPosition writes while Chrome has enhanced UI
        // enabled. Restore the application attribute before confirming bounds.
        let enhancedUI = "AXEnhancedUserInterface"
        let app = AXUIElementCreateApplication(player.id.pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        return motion.perform(enhancedUI: {
            value(app, enhancedUI) as? Bool
        }, setEnhancedUI: { enabled in
            AXUIElementSetAttributeValue(app, enhancedUI as CFString, enabled as CFBoolean) == .success
        }, move: {
            guard !Task.isCancelled, !mouseDown else { return .stale }
            let result = AXUIElementSetAttributeValue(ax, kAXPositionAttribute as CFString, position)
            return result == .success ? .success : .denied
        })
    }

    private var mouseDown: Bool {
        CGEventSource.buttonState(.combinedSessionState, button: .left) ||
        CGEventSource.buttonState(.combinedSessionState, button: .right) ||
        CGEventSource.buttonState(.combinedSessionState, button: .center)
    }

    private func element(for player: Player) -> AXUIElement? {
        let app = AXUIElementCreateApplication(player.id.pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        let windows = value(app, kAXWindowsAttribute) as? [AXUIElement] ?? []
        func matches(_ window: AXUIElement) -> Bool {
            var pid: pid_t = 0
            guard AXUIElementGetPid(window, &pid) == .success, pid == player.id.pid,
                  let bounds = frame(window) else { return false }
            return Player.close(player.frame, bounds)
        }
        if let match = windows.first(where: matches) { return match }
        // Some versions omit borderless windows from AXWindows. Resolve a child
        // at the center and re-check its containing window against WindowServer.
        var child: AXUIElement?
        guard AXUIElementCopyElementAtPosition(app, Float(player.frame.midX),
                                                Float(player.frame.midY), &child) == .success,
              let child else { return nil }
        if let owner = value(child, kAXWindowAttribute), CFGetTypeID(owner) == AXUIElementGetTypeID() {
            let window = owner as! AXUIElement
            if matches(window) { return window }
        }
        if value(child, kAXRoleAttribute) as? String == kAXWindowRole, matches(child) { return child }
        return nil
    }

    private func movable(_ element: AXUIElement) -> Bool {
        var settable = DarwinBoolean(false)
        let result = AXUIElementIsAttributeSettable(element, kAXPositionAttribute as CFString, &settable)
        return result == .success && settable.boolValue
    }

    private func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value
    }

    private func frame(_ element: AXUIElement) -> CGRect? {
        var position = CGPoint.zero
        var size = CGSize.zero
        guard let p = value(element, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
              let s = value(element, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID(),
              AXValueGetValue(p as! AXValue, .cgPoint, &position),
              AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: position, size: size)
    }
}
