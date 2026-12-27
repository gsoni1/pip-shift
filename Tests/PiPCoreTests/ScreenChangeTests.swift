import CoreGraphics
import XCTest
import PiPCore

final class ScreenChangeTests: XCTestCase {
    private let player = PlayerID(pid: 123, number: 4)
    private let bounds = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private var screen: Screen {
        Screen(id: 1, appKitFrame: bounds, visibleFrame: bounds, primaryHeight: bounds.height)
    }

    func testAcceptedMoveSkipsIdenticalBackgroundUntilContentChanges() {
        var changes = ScreenChanges()
        XCTAssertTrue(changes.needsCheck(for: player, on: screen, fingerprint: 10))
        changes.accept(for: player, on: screen, fingerprint: 10)
        for _ in 0..<3 {
            XCTAssertFalse(changes.needsCheck(for: player, on: screen, fingerprint: 10))
        }
        XCTAssertTrue(changes.needsCheck(for: player, on: screen, fingerprint: 11))
    }

    func testUnacceptedFrameIsRetried() {
        var changes = ScreenChanges()
        changes.accept(for: player, on: screen, fingerprint: 10)
        XCTAssertTrue(changes.needsCheck(for: player, on: screen, fingerprint: 11))
        XCTAssertTrue(changes.needsCheck(for: player, on: screen, fingerprint: 11))
        changes.accept(for: player, on: screen, fingerprint: 11)
        XCTAssertFalse(changes.needsCheck(for: player, on: screen, fingerprint: 11))
    }

    func testPlayerDisplayAndVisibleBoundsInvalidateAcceptedBackground() {
        var changes = ScreenChanges()
        changes.accept(for: player, on: screen, fingerprint: 10)
        let other = Screen(id: 2, appKitFrame: bounds, visibleFrame: bounds, primaryHeight: bounds.height)
        let dock = Screen(id: 1, appKitFrame: bounds, visibleFrame: bounds.insetBy(dx: 0, dy: 40),
                          primaryHeight: bounds.height)
        for id in [PlayerID(pid: 123, number: 5), PlayerID(pid: 456, number: 4)] {
            XCTAssertTrue(changes.needsCheck(for: id, on: screen, fingerprint: 10))
        }
        XCTAssertTrue(changes.needsCheck(for: player, on: other, fingerprint: 10))
        XCTAssertTrue(changes.needsCheck(for: player, on: dock, fingerprint: 10))
    }

    func testForceAndResetAllowRecheckingIdenticalContent() {
        var changes = ScreenChanges()
        changes.accept(for: player, on: screen, fingerprint: 10)
        XCTAssertTrue(changes.needsCheck(for: player, on: screen, fingerprint: 10, force: true))
        XCTAssertFalse(changes.needsCheck(for: player, on: screen, fingerprint: 10))
        changes.reset()
        XCTAssertTrue(changes.needsCheck(for: player, on: screen, fingerprint: 10))
    }
}
