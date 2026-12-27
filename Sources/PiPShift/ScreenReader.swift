import Foundation
import PiPCore
import ScreenCaptureKit

actor ScreenReader {
    enum Failure: Error { case vanished, fingerprint }
    struct Decision: Sendable {
        let frame: CGRect
        let fingerprint: Int
    }
    private var live: LiveCapture?

    func waitForChange() async {
        await live?.frames.waitForChange()
    }

    func stopLiveCapture() async {
        guard let capture = live else { return }
        live = nil
        await capture.stop()
    }

    private func image(for player: PlayerID, on screen: Screen, streaming: Bool) async throws -> CGImage? {
        if let live, streaming, live.player == player, live.screen == screen {
            return try live.frames.takeImage()
        }
        await stopLiveCapture()
        try Task.checkCancellation()
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let window = content.windows.first(where: {
            $0.windowID == player.number && $0.owningApplication?.processID == player.pid
        }), let display = content.displays.first(where: { $0.displayID == screen.id })
        else { throw Failure.vanished }
        try Task.checkCancellation()
        let filter = SCContentFilter(display: display, excludingWindows: [window])
        func configuration() -> SCStreamConfiguration {
            let config = SCStreamConfiguration()
            config.width = Int(screen.frame.width)
            config.height = Int(screen.frame.height)
            config.showsCursor = false
            config.capturesAudio = false
            return config
        }
        if streaming {
            let capture = try await LiveCapture(player: player, screen: screen, filter: filter,
                                                configuration: configuration())
            live = capture
            try Task.checkCancellation()
            await capture.frames.waitForChange()
            try Task.checkCancellation()
            if let first = try capture.frames.takeImage() { return first }
            // Some stationary displays send no initial update. Establish a
            // baseline with a single still, then keep listening for changes.
        }
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration())
    }

    func destination(for player: Player, on screen: Screen, pointer: CGPoint?,
                     preferred: CGPoint?, force: Bool, mode: AdjustmentMode,
                     changes: ScreenChanges) async throws -> Decision? {
        // Check Now starts with a fresh capture. Use the same pixel format as
        // subsequent live frames so it cannot introduce a spurious change.
        guard let image = try await image(for: player.id, on: screen, streaming: mode == .realTime)
        else { return nil }
        if force { await stopLiveCapture() }
        try Task.checkCancellation()

        return try autoreleasepool {
            guard let key = fingerprint(image) else { throw Failure.fingerprint }
            guard changes.needsCheck(for: player.id, on: screen, fingerprint: key, force: force)
            else { return nil }
            let content = try ScreenAnalysis.analyze(image, in: screen.frame)
            try Task.checkCancellation()
            let next = Placement.bestFrame(
                current: player.frame, visible: screen.visible,
                text: content.text.map { $0.insetBy(dx: -4, dy: -3) },
                obstacles: content.obstacles, pointer: pointer, preferred: preferred
            )
            let rounded = CGRect(x: next.minX.rounded(), y: next.minY.rounded(),
                                 width: player.frame.width, height: player.frame.height)
            return Decision(frame: rounded, fingerprint: key)
        }
    }

    private func fingerprint(_ image: CGImage) -> Int? {
        let width = 192, height = 120
        guard let context = CGContext(data: nil, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let pixels = context.data else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        var hash = Hasher()
        withExtendedLifetime(context) {
            hash.combine(bytes: UnsafeRawBufferPointer(start: pixels, count: width * height))
        }
        return hash.finalize()
    }
}
