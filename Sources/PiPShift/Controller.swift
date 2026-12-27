import AppKit
import ApplicationServices
import Observation
import PiPCore

enum Activity: Equatable {
    case setup, paused, waiting, unidentified, inaccessible, inspecting, clear, moved
    case adjusting, hovering, captureError, moveError, choosing(Int), missed

    var title: String {
        switch self {
        case .setup: "Permissions needed"
        case .paused: "Auto-adjust is paused"
        case .waiting: "Waiting for Picture in Picture"
        case .unidentified: "Choose your Chrome player"
        case .inaccessible: "Chrome player unavailable"
        case .inspecting: "Checking for open space"
        case .clear: "Player is in place"
        case .moved: "Moved to a clearer spot"
        case .adjusting: "Keeping your position for 12 seconds"
        case .hovering: "Waiting for you to finish"
        case .captureError: "Screen check unavailable"
        case .moveError: "Chrome didn’t move the player"
        case .choosing(let seconds): "Point at your player · \(seconds)s"
        case .missed: "No floating Chrome window found"
        }
    }

    var detail: String {
        switch self {
        case .waiting: "Play a YouTube video in Chrome and press ⌥P."
        case .unidentified, .missed: "Use Choose Player, then point at the floating video."
        case .inaccessible, .moveError: "Check Accessibility, then close and reopen Chrome’s player."
        case .captureError: "Check Screen Recording, then quit and reopen PiP Shift."
        case .choosing: "Keep the pointer over the floating video until the timer ends."
        case .hovering: "Move the pointer away from the video and release the mouse."
        case .paused: "Turn on Auto-adjust or use Check Now for a single move."
        case .adjusting: "Drag or resize the video at any time to override a move."
        case .setup: "Allow both permissions to start automatic placement."
        default: "Drag the video to keep it in place for 12 seconds."
        }
    }

    var warning: Bool {
        switch self {
        case .captureError, .moveError, .inaccessible, .missed, .unidentified: true
        default: false
        }
    }
}

@Observable @MainActor
final class Controller {
    private(set) var accessibility = false
    private(set) var recording = false
    private(set) var activity = Activity.setup
    private(set) var playerInfo = ""
    private(set) var lastMove = ""
    private(set) var automatic = UserDefaults.standard.object(forKey: "automatic") as? Bool ?? true
    private(set) var realTime = UserDefaults.standard.bool(forKey: "realTime")
    private(set) var instantSnap = UserDefaults.standard.bool(forKey: "instantSnap")
    private var mode: AdjustmentMode { realTime ? .realTime : .standard }
    var ready: Bool { accessibility && recording }
    var choosing: Bool { if case .choosing = activity { return true }; return false }

    private let chrome = ChromePlayer()
    private let reader = ScreenReader()
    private var history = MovementHistory()
    private var changes = ScreenChanges()
    private var checkedFrame: CGRect?
    private var selection: PlayerID?
    private var moving = false
    private var loop: Task<Void, Error>?
    private var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private var chromePIDs: Set<pid_t> {
        Set(NSRunningApplication.runningApplications(withBundleIdentifier: "com.google.Chrome")
            .filter { !$0.isTerminated }.map(\.processIdentifier))
    }

    init() { refreshAccess() }

    func refreshAccess() {
        accessibility = AXIsProcessTrusted()
        recording = CGPreflightScreenCaptureAccess()
        if !ready { activity = .setup }
        else if activity == .setup { activity = automatic ? .waiting : .paused }
    }

    func allowAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) { openPrivacy("Accessibility") }
        refreshAccess()
    }

    func allowRecording() {
        if !CGRequestScreenCaptureAccess() { openPrivacy("ScreenCapture") }
        refreshAccess()
    }

    private func openPrivacy(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    func setAutomatic(_ value: Bool) {
        automatic = value
        UserDefaults.standard.set(value, forKey: "automatic")
        activity = ready ? (value ? .waiting : .paused) : .setup
        start()
    }

    func setRealTime(_ value: Bool) {
        guard !choosing, value != realTime else { return }
        realTime = value
        UserDefaults.standard.set(value, forKey: "realTime")
        // A canceled AX confirmation would look like a hand-positioned player.
        // The running loop picks up the new mode when the move completes.
        if automatic && ready && !moving { start() }
    }

    func setInstantSnap(_ value: Bool) {
        instantSnap = value
        UserDefaults.standard.set(value, forKey: "instantSnap")
    }

    func start(checkNow: Bool = false, choose: Bool = false) {
        let previous = loop
        previous?.cancel()
        loop = Task { [weak self] in
            guard let self else { return }
            // Finish the previous capture before a new check, pause or pick.
            _ = await previous?.result
            try Task.checkCancellation()
            await reader.stopLiveCapture()
            try Task.checkCancellation()
            if choose {
                for remaining in (1...4).reversed() {
                    activity = .choosing(remaining)
                    try await Task.sleep(for: .seconds(1))
                }
                guard !Task.isCancelled else { return }
                let result = await chrome.find(in: chromePIDs, selected: nil, under: pointer)
                guard !Task.isCancelled else { return }
                switch result {
                case .found(let player):
                    selection = player.id
                    activity = .hovering
                default:
                    activity = result == .inaccessible ? .inaccessible : .missed
                    try await Task.sleep(for: .seconds(4))
                }
            }
            var force = checkNow
            while !Task.isCancelled {
                refreshAccess()
                if ready && (automatic || force) {
                    await check(force: force)
                } else if ready {
                    activity = .paused
                }
                try Task.checkCancellation()
                // Wait before sampling the foreground app, pointer and player
                // so that each new frame is checked against current state.
                if realTime && !force && activity == .clear {
                    await reader.waitForChange()
                    continue
                }
                await reader.stopLiveCapture()
                let delay = mode.delay(active: ready && automatic, waitingForPlayer: activity == .waiting,
                                       warning: activity.warning, checkNow: force)
                force = false
                try await Task.sleep(for: delay, tolerance: .milliseconds(realTime ? 5 : 200))
            }
        }
    }

    private var pointer: CGPoint? {
        guard let primary = NSScreen.screens.first else { return nil }
        let point = NSEvent.mouseLocation
        return CGPoint(x: point.x, y: primary.frame.height - point.y)
    }

    private func interacting(with frame: CGRect) -> Bool {
        NSEvent.pressedMouseButtons != 0 ||
            (pointer.map { frame.insetBy(dx: -6, dy: -6).contains($0) } ?? false)
    }

    private func display(for frame: CGRect) -> Screen? {
        let screens = NSScreen.screens
        guard let primary = screens.first else { return nil }
        return Screen.containing(frame, in: screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32
            else { return nil }
            return Screen(id: number, appKitFrame: screen.frame,
                          visibleFrame: screen.visibleFrame, primaryHeight: primary.frame.height)
        })
    }

    private func check(force: Bool) async {
        let started = uptime
        let result = await chrome.find(in: chromePIDs, selected: selection)
        guard !Task.isCancelled else { return }
        let player: Player
        switch result {
        case .none:
            selection = nil
            history = MovementHistory()
            changes.reset()
            checkedFrame = nil
            playerInfo = ""
            lastMove = ""
            activity = .waiting
            return
        case .inaccessible: activity = .inaccessible; return
        case .unidentified: activity = .unidentified; return
        case .found(let found): player = found
        }
        playerInfo = describe(player.frame)
        history.observe(player, at: uptime)
        if !force, history.isHolding(at: uptime, mode: mode) {
            activity = history.manual ? .adjusting : .moved
            return
        }
        guard !interacting(with: player.frame) else { activity = .hovering; return }
        guard let screen = display(for: player.frame) else { activity = .waiting; return }
        let frontApp = NSWorkspace.shared.frontmostApplication?.processIdentifier
        if force || activity != .clear { activity = .inspecting }
        do {
            // Standard mode rechecks the player after a drag. Real-time mode
            // waits for changes outside PiP, even across capture restarts.
            let recheck = force || (!realTime && checkedFrame != player.frame)
            let decision = try await reader.destination(for: player, on: screen, pointer: pointer,
                                                         preferred: history.preferred, force: recheck,
                                                         mode: mode, changes: changes)
            guard !Task.isCancelled else { return }
            guard frontApp == NSWorkspace.shared.frontmostApplication?.processIdentifier,
                  display(for: player.frame) == screen else { activity = .waiting; return }
            guard let decision else { activity = .clear; return }
            let next = decision.frame
            if Player.close(next, player.frame) {
                changes.accept(for: player.id, on: screen, fingerprint: decision.fingerprint)
                checkedFrame = player.frame
                activity = .clear
                return
            }
            guard !interacting(with: player.frame), !interacting(with: next) else {
                activity = .hovering
                return
            }
            moving = true
            defer { moving = false }
            let motion = WindowMotion(instantSnap: instantSnap, voiceOver: NSWorkspace.shared.isVoiceOverEnabled,
                                      switchControl: NSWorkspace.shared.isSwitchControlEnabled)
            let requested = uptime
            let response = await chrome.move(player, to: next.origin, motion: motion)
            guard !Task.isCancelled else { return }
            switch response {
            case .stale: activity = .waiting
            case .denied: activity = .moveError
            case .success:
                try await confirmMove(from: player, to: next, started: started, requested: requested, motion: motion)
                if activity == .moved {
                    changes.accept(for: player.id, on: screen, fingerprint: decision.fingerprint)
                    checkedFrame = nil
                }
            }
        } catch ScreenReader.Failure.vanished {
            if !Task.isCancelled { activity = .waiting }
        } catch {
            if !Task.isCancelled { activity = .captureError }
        }
    }

    private func describe(_ rect: CGRect) -> String {
        "\(Int(rect.width)) × \(Int(rect.height)) at (\(Int(rect.minX)), \(Int(rect.minY)))"
    }

    // AX can acknowledge a write before the Chrome animation finishes. Only
    // treat it as a successful move after reading back the new window bounds.
    private func confirmMove(from player: Player, to destination: CGRect,
                             started: TimeInterval, requested: TimeInterval, motion: WindowMotion) async throws {
        for delay in motion.confirmationDelays(for: mode) {
            if delay > 0 { try await Task.sleep(for: .milliseconds(delay)) }
            let observed = await chrome.find(in: chromePIDs, selected: selection)
            try Task.checkCancellation()
            guard case .found(let actual) = observed, actual.id == player.id else { continue }
            playerInfo = describe(actual.frame)
            if Player.close(actual.frame, destination) {
                history.didMove(to: actual, at: uptime)
                let checkMS = Int((requested - started) * 1000)
                let moveMS = Int((uptime - requested) * 1000)
                lastMove = "Last move from \(describe(player.frame)) to \(describe(actual.frame))."
                    + " Check took \(checkMS) ms. Move confirmed in \(moveMS) ms."
                activity = .moved
                return
            }
            if NSEvent.pressedMouseButtons != 0 {
                activity = .hovering
                return
            }
        }
        activity = .moveError
    }
}
