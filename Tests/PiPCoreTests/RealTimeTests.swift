import CoreVideo
import XCTest
import PiPCore

final class RealTimeTests: XCTestCase {
    private let player = Player(id: PlayerID(pid: 10, number: 12),
                                frame: CGRect(x: 25, y: 50, width: 320, height: 180))

    func testModeSwitchReevaluatesAutomaticCooldown() {
        var history = MovementHistory()
        history.observe(player, at: 0)
        history.didMove(to: player, at: 1)
        XCTAssertTrue(history.isHolding(at: 1.34, mode: .realTime))
        XCTAssertFalse(history.isHolding(at: 1.35, mode: .realTime))
        XCTAssertTrue(history.isHolding(at: 1.35, mode: .standard))
        XCTAssertFalse(history.isHolding(at: 6, mode: .standard))
    }

    func testRealTimePreservesDragAndResizeHolds() {
        var history = MovementHistory()
        history.observe(player, at: 0)
        history.observe(Player(id: player.id, frame: player.frame.offsetBy(dx: 30, dy: 0)), at: 1)
        XCTAssertTrue(history.isHolding(at: 12.9, mode: .realTime))
        history.observe(Player(id: player.id, frame: player.frame.insetBy(dx: 10, dy: 10)), at: 13)
        XCTAssertTrue(history.manual)
        XCTAssertTrue(history.isHolding(at: 24.9, mode: .realTime))
        XCTAssertFalse(history.isHolding(at: 25, mode: .realTime))
    }

    func testOnlyActiveRealTimeChecksSpeedUp() {
        func delay(_ mode: AdjustmentMode, active: Bool = true, waiting: Bool = false,
                   warning: Bool = false, forced: Bool = false) -> Duration {
            mode.delay(active: active, waitingForPlayer: waiting, warning: warning, checkNow: forced)
        }
        XCTAssertEqual(delay(.standard), .milliseconds(1800))
        XCTAssertEqual(delay(.standard, forced: true), .seconds(4))
        XCTAssertEqual(delay(.realTime, active: false), delay(.standard, active: false))
        XCTAssertEqual(delay(.realTime, active: false, forced: true), .seconds(4))
        XCTAssertEqual(delay(.realTime, warning: true), .seconds(4))
        XCTAssertEqual(delay(.realTime, waiting: true), .milliseconds(300))
        XCTAssertLessThanOrEqual(delay(.realTime, forced: true), .milliseconds(100))
    }

    func testNewerFrameReplacesUnprocessedImage() async throws {
        let frames = LatestFrame()
        frames.submit(.success(try image(width: 10)))
        await frames.waitForChange()
        frames.submit(.success(try image(width: 20)))
        frames.submit(.success(try image(width: 30)))
        XCTAssertEqual(try frames.takeImage()?.width, 30)
        XCTAssertNil(try frames.takeImage())
    }

    func testLuminanceCopiesTheFullResolutionPlaneBeforeBufferReuse() throws {
        var storage: CVPixelBuffer?
        let status = CVPixelBufferCreate(nil, 66, 32, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                                         nil, &storage)
        XCTAssertEqual(status, kCVReturnSuccess)
        let buffer = try XCTUnwrap(storage)
        func fill(_ value: Int32) throws {
            XCTAssertEqual(CVPixelBufferLockBaseAddress(buffer, []), kCVReturnSuccess)
            defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
            let pixels = try XCTUnwrap(CVPixelBufferGetBaseAddressOfPlane(buffer, 0))
            memset(pixels, value, CVPixelBufferGetBytesPerRowOfPlane(buffer, 0) * 32)
        }
        try fill(195)
        let frame = try XCTUnwrap(ScreenAnalysis.luminance(buffer))
        try fill(0)
        XCTAssertEqual(frame.width, 66)
        XCTAssertEqual(frame.height, 32)
        XCTAssertEqual(frame.bitsPerPixel, 8)
        let saved = try XCTUnwrap(frame.dataProvider?.data)
        XCTAssertEqual(CFDataGetBytePtr(saved)[31 * frame.bytesPerRow + 65], 195)
    }

    func testStreamFailureWinsOverLateFrame() async throws {
        let frames = LatestFrame()
        frames.submit(.success(try image(width: 10)))
        frames.submit(.failure(CocoaError(.fileReadUnknown)))
        frames.submit(.success(try image(width: 20)))
        await frames.waitForChange()
        XCTAssertThrowsError(try frames.takeImage())
    }

    func testIdleWakeDoesNotReplayLastImage() async throws {
        let frames = LatestFrame()
        frames.submit(.success(try image(width: 10)))
        await frames.waitForChange()
        XCTAssertNotNil(try frames.takeImage())
        await frames.waitForChange(timeout: .milliseconds(5))
        XCTAssertNil(try frames.takeImage())
    }

    private func image(width: Int) throws -> CGImage {
        let context = CGContext(data: nil, width: width, height: 10, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        return try XCTUnwrap(context?.makeImage())
    }
}
