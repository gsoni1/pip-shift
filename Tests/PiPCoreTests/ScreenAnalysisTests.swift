import AppKit
import CoreText
import XCTest
@testable import PiPCore

final class ScreenAnalysisTests: XCTestCase {
    private let display = CGRect(x: -800, y: 144, width: 800, height: 500)

    func testVisionCoordinatesOnOffsetDisplay() {
        let box = CGRect(x: 0.25, y: 0.75, width: 0.5, height: 0.125)
        XCTAssertEqual(ScreenAnalysis.displayRect(for: box, in: display),
                       CGRect(x: -600, y: 206.5, width: 400, height: 62.5))
    }

    func testSyntheticTextIsLocatedAtTopLeft() throws {
        let image = try screenshot { context in
            let line = CTLineCreateWithAttributedString(NSAttributedString(
                string: "Read this paragraph", attributes: [.font: NSFont.systemFont(ofSize: 24)]))
            context.textPosition = CGPoint(x: 56, y: 420)
            CTLineDraw(line, context)
        }
        let expected = CGRect(x: display.minX + 56, y: display.minY + 60, width: 210, height: 24)
        let result = try ScreenAnalysis.analyze(image, in: display)
        let fallback = try ScreenAnalysis.inspectEdges(image, in: display)
        for boxes in [result.text, result.obstacles, fallback.likelyText] {
            XCTAssertTrue(boxes.contains { $0.intersects(expected) }, "Missing text region in \(boxes)")
            XCTAssertFalse(boxes.contains { $0.midY > display.midY })
        }
    }

    func testPlayerMovesFromDocumentToClearColumnAndStaysThere() throws {
        let image = try screenshot { context in
            let font = NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)
            let sentences = [
                "The ferry leaves the harbor early each morning.",
                "Passengers watch the sun rise over the water."
            ]
            for row in 0..<15 {
                let line = CTLineCreateWithAttributedString(NSAttributedString(
                    string: sentences[row % 2], attributes: [.font: font]))
                context.textPosition = CGPoint(x: 24, y: 466 - row * 32)
                CTLineDraw(line, context)
            }
        }
        let content = try ScreenAnalysis.analyze(image, in: display)
        let initial = CGRect(x: display.minX + 16, y: display.minY + 20, width: 256, height: 144)
        func adjust(_ frame: CGRect) -> CGRect {
            Placement.bestFrame(current: frame, visible: display, text: content.text,
                                obstacles: content.obstacles, pointer: nil, preferred: initial.origin)
        }
        XCTAssertTrue(content.text.contains { $0.intersects(initial) })
        let moved = adjust(initial)
        XCTAssertEqual(moved.size, initial.size)
        XCTAssertTrue(display.contains(moved))
        XCTAssertGreaterThanOrEqual(moved.minX, display.minX + 500)
        XCTAssertFalse(content.text.contains { $0.intersects(moved) })
        XCTAssertEqual(adjust(moved), moved)
    }

    func testSolidBackgroundIsClear() throws {
        let image = try screenshot { _ in }
        let result = try ScreenAnalysis.analyze(image, in: display)
        XCTAssertTrue(result.text.isEmpty)
        XCTAssertTrue(result.obstacles.isEmpty)
    }

    func testDenseArtworkAtBottomRightAndClippedLastTile() throws {
        let image = try screenshot { context in
            context.setFillColor(gray: 0, alpha: 1)
            for x in stride(from: 672, to: 800, by: 8) {
                context.fill(CGRect(x: x, y: 0, width: 4, height: 90))
            }
        }
        let tiles = try ScreenAnalysis.inspectEdges(image, in: display).obstacles
        XCTAssertTrue(tiles.contains { $0.maxX == display.maxX && $0.maxY == display.maxY })
        XCTAssertTrue(tiles.allSatisfy { display.contains($0) && $0.minX > display.midX && $0.minY > display.midY })
    }

    private func screenshot(draw: (CGContext) -> Void) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: Int(display.width), height: Int(display.height),
                                              bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(origin: .zero, size: display.size))
        context.setFillColor(gray: 0, alpha: 1)
        draw(context)
        return try XCTUnwrap(context.makeImage())
    }
}
