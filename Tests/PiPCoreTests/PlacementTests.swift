import CoreGraphics
import XCTest
import PiPCore

final class PlacementTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 30, width: 1200, height: 760)
    private let video = CGRect(x: 866, y: 596, width: 320, height: 180)

    func testKeepsManuallyPlacedVideoWhenClearEvenUnderPointer() {
        let placed = CGRect(x: 365, y: 142, width: 320, height: 180)
        let result = Placement.bestFrame(current: placed, visible: screen, text: [video], obstacles: [],
                                         pointer: placed.origin, preferred: video.origin)
        XCTAssertEqual(result, placed)
    }

    func testFindsExactInteriorOpeningWhenAllEdgesContainText() {
        let opening = CGRect(x: 237, y: 306, width: 320, height: 180)
        let text = [
            CGRect(x: 0, y: 30, width: 1200, height: 276),
            CGRect(x: 0, y: 486, width: 1200, height: 304),
            CGRect(x: 0, y: 306, width: 237, height: 180),
            CGRect(x: 557, y: 306, width: 643, height: 180)
        ]
        let result = Placement.bestFrame(current: video, visible: screen, text: text,
                                         obstacles: [], pointer: nil)
        XCTAssertEqual(result, opening)
    }

    func testAvoidsTextEvenIfOnlyAlternativeIsVisuallyBusy() {
        let lines = [CGRect(x: 320, y: 30, width: 880, height: 760)]
        let busy = [CGRect(x: 0, y: 30, width: 320, height: 760)]
        let result = Placement.bestFrame(current: video, visible: screen, text: lines,
                                         obstacles: busy, pointer: nil)
        XCTAssertEqual(result.maxX, 320)
    }

    func testPrefersBlankSpaceAndAvoidsPointerWhenMoving() {
        let cursor = CGPoint(x: 120, y: 120)
        let result = Placement.bestFrame(current: video, visible: screen, text: [],
                                         obstacles: [video], pointer: cursor, preferred: .zero)
        XCTAssertFalse(result.contains(cursor))
        XCTAssertTrue(result.intersection(video).isEmpty)
        XCTAssertEqual(result.size, video.size)
        XCTAssertTrue(screen.contains(result))
    }

    func testDensePageMovesForSubstantialImprovementThenStaysPut() {
        // Every position obscures some text, but the left side has fewer lines.
        var lines = stride(from: 30, to: 790, by: 40).map {
            CGRect(x: 0, y: $0, width: 1200, height: 12)
        }
        lines += stride(from: 50, to: 790, by: 40).map {
            CGRect(x: 600, y: $0, width: 600, height: 12)
        }
        let moved = Placement.bestFrame(current: video, visible: screen, text: lines,
                                        obstacles: [], pointer: nil)
        XCTAssertLessThanOrEqual(moved.maxX, 600)
        let again = Placement.bestFrame(current: moved, visible: screen, text: lines,
                                        obstacles: [], pointer: nil, preferred: video.origin)
        XCTAssertEqual(moved, again)
    }

    func testIgnoresSmallChangesInVisualDensity() {
        let busy = [CGRect(x: 866, y: 596, width: 32, height: 32)]
        XCTAssertEqual(Placement.bestFrame(current: video, visible: screen, text: [],
                                           obstacles: busy, pointer: nil), video)
    }

    func testUsesDisplayOriginAndRespectsDockOnSecondaryDisplay() {
        let second = screen.offsetBy(dx: -1200, dy: -400)
        let placed = video.offsetBy(dx: -1200, dy: -400)
        let result = Placement.bestFrame(current: placed, visible: second, text: [placed],
                                         obstacles: [], pointer: nil)
        XCTAssertTrue(second.contains(result))
        XCTAssertEqual(result.size, placed.size)
        XCTAssertTrue(result.intersection(placed).isEmpty)
    }

    func testClampsToVisibleFrameWithoutResizing() {
        let clipped = video.offsetBy(dx: 150, dy: 145)
        let result = Placement.bestFrame(current: clipped, visible: screen, text: [],
                                         obstacles: [], pointer: nil)
        XCTAssertEqual(result.maxX, screen.maxX)
        XCTAssertEqual(result.maxY, screen.maxY)
        XCTAssertEqual(result.size, clipped.size)

        let tiny = CGRect(x: -50, y: 31, width: 200, height: 130)
        let oversized = Placement.bestFrame(current: video, visible: tiny, text: [],
                                            obstacles: [], pointer: nil)
        XCTAssertEqual(oversized, CGRect(origin: tiny.origin, size: video.size))
    }
}
