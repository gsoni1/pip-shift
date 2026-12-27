import CoreGraphics
import Foundation
import os

/// ScreenCaptureKit pushes frames independently of Vision. Keep one image
/// available to the consumer, replacing it if an even newer frame arrives
/// while the controller is checking the player or doing text detection.
public final class LatestFrame: Sendable {
    private let signals = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    private let pending = OSAllocatedUnfairLock(initialState: Result<CGImage, Error>?.none)

    public init() {}

    public func submit(_ result: Result<CGImage, Error>) {
        pending.withLock {
            // A callback already in flight must not hide a stopped stream.
            if case .failure = $0 { return }
            $0 = result
        }
        signals.continuation.yield(())
    }

    /// On a static desktop the excluded player can disappear without
    /// changing any pixels. Periodically wake the controller to check it.
    public func waitForChange(timeout: Duration = AdjustmentMode.heartbeat) async {
        let timer = Task { [signals] in
            try await Task.sleep(for: timeout)
            signals.continuation.yield(())
        }
        defer { timer.cancel() }
        var iterator = signals.stream.makeAsyncIterator()
        await iterator.next()
    }

    public func takeImage() throws -> CGImage? {
        try pending.withLock { value in
            defer { value = nil }
            return try value?.get()
        }
    }
}
