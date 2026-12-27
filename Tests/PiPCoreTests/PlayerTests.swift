import XCTest
import PiPCore

final class PlayerTests: XCTestCase {
    private let id = PlayerID(pid: 123, number: 4)
    private let rect = CGRect(x: 125, y: 600, width: 300, height: 170)

    func testNameIsExactAfterNormalizing() {
        XCTAssertTrue(Player.isPiPName("Picture in Picture"))
        XCTAssertTrue(Player.isPiPName("Picture-in-Picture"))
        XCTAssertTrue(Player.isPiPName("PictureInPictureWindow"))
        XCTAssertFalse(Player.isPiPName("Picture in Picture - YouTube"))
        XCTAssertFalse(Player.isPiPName("PiP"))
        XCTAssertFalse(Player.isPiPName(nil))
    }

    func testOrdinaryWindowsAndPopupsAreExcluded() {
        XCTAssertFalse(Player.isFloatingCandidate(layer: 0, frame: rect))
        XCTAssertFalse(Player.isFloatingCandidate(layer: Int(CGWindowLevelForKey(.popUpMenuWindow)), frame: rect))
        let floating = Int(CGWindowLevelForKey(.floatingWindow))
        XCTAssertTrue(Player.isFloatingCandidate(layer: floating, frame: rect))
        XCTAssertFalse(Player.isFloatingCandidate(layer: floating, frame: .zero))
        XCTAssertFalse(Player.isFloatingCandidate(layer: floating, frame: .infinite))
    }

    func testPositionAndIdentityRevalidation() {
        let player = Player(id: id, frame: rect)
        XCTAssertTrue(player.matches(Player(id: id, frame: rect.offsetBy(dx: 1, dy: -1))))
        XCTAssertFalse(player.matches(Player(id: id, frame: rect.offsetBy(dx: 3, dy: -1))))
        XCTAssertFalse(player.matches(Player(id: PlayerID(pid: 456, number: 4), frame: rect)))
    }

    func testMovingAndResizingRespected() {
        var history = MovementHistory()
        let start = Player(id: id, frame: rect)
        history.observe(start, at: 0)
        XCTAssertFalse(history.isHolding(at: 0))
        let placed = Player(id: id, frame: rect.offsetBy(dx: 500, dy: 0))
        history.didMove(to: placed, at: 1)
        history.observe(placed, at: 2)
        XCTAssertEqual(history.preferred, rect.origin)
        XCTAssertTrue(history.isHolding(at: 5))
        XCTAssertFalse(history.isHolding(at: 6))
        XCTAssertFalse(history.manual)
        history.observe(start, at: 10)
        XCTAssertTrue(history.manual)
        history.observe(start, at: 20)
        XCTAssertTrue(history.isHolding(at: 21))
        XCTAssertFalse(history.isHolding(at: 22))
        history.observe(Player(id: id, frame: rect.insetBy(dx: 5, dy: 5)), at: 23)
        XCTAssertTrue(history.isHolding(at: 24))
        history.observe(Player(id: PlayerID(pid: 123, number: 5), frame: rect), at: 25)
        XCTAssertFalse(history.isHolding(at: 25))
    }

    func testDisplaysAndVisibleAreasAreInGlobalTopLeftPoints() {
        let primary = Screen(id: 1, appKitFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
                             visibleFrame: CGRect(x: 0, y: 40, width: 1440, height: 830), primaryHeight: 900)
        let left = Screen(id: 2, appKitFrame: CGRect(x: -1920, y: 0, width: 1920, height: 1080),
                          visibleFrame: CGRect(x: -1870, y: 0, width: 1870, height: 1050), primaryHeight: 900)
        XCTAssertEqual(primary.visible.minY, 30)
        XCTAssertEqual(left.frame.minY, -180)
        XCTAssertEqual(left.visible.minY, -150)
        XCTAssertEqual(left.visible.minX, -1870)
        let crossing = CGRect(x: -180, y: 500, width: 300, height: 180)
        XCTAssertEqual(Screen.containing(crossing, in: [primary, left]), left)
        XCTAssertEqual(Screen.containing(rect, in: [primary, left]), primary)
        XCTAssertNil(Screen.containing(rect.offsetBy(dx: 3000, dy: 0), in: [primary, left]))
    }
}
