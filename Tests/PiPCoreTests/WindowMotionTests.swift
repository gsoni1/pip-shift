import XCTest
import PiPCore

final class WindowMotionTests: XCTestCase {
    func testInstantChecksImmediatelyWithoutShorteningFallback() {
        for mode in [AdjustmentMode.standard, .realTime] {
            let regular = WindowMotion.system.confirmationDelays(for: mode)
            let snap = WindowMotion.instant.confirmationDelays(for: mode)
            XCTAssertEqual(snap.first, 0)
            XCTAssertNotEqual(regular.first, 0)
            XCTAssertEqual(snap.reduce(0, +), regular.reduce(0, +))
        }
    }

    func testSystemModeAndAssistiveFeaturesLeaveChromeAlone() {
        for (enabled, voiceOver, switchControl) in [(false, false, false), (true, true, false), (true, false, true)] {
            let motion = WindowMotion(instantSnap: enabled, voiceOver: voiceOver, switchControl: switchControl)
            XCTAssertEqual(motion, .system)
            let result = motion.perform(enhancedUI: { XCTFail(); return nil },
                                        setEnhancedUI: { _ in XCTFail(); return false }, move: { 42 })
            XCTAssertEqual(result, 42)
        }
    }

    func testUnavailableOrDisabledAttributeIsNeverEnabled() {
        for setting: Bool? in [nil, false] {
            let result = WindowMotion.instant.perform(enhancedUI: { setting },
                                                      setEnhancedUI: { _ in XCTFail(); return false }, move: { 42 })
            XCTAssertEqual(result, 42)
        }
    }

    func testRestoreOnFailureEvenIfChromeDidNotAcknowledgeTheWrite() {
        let motion = WindowMotion(instantSnap: true, voiceOver: false, switchControl: false)
        var enabled = true
        var writes = [Bool]()
        XCTAssertThrowsError(try motion.perform(enhancedUI: { enabled }, setEnhancedUI: { value in
            writes.append(value)
            enabled = value
            return false
        }, move: { () throws -> Void in
            XCTAssertFalse(enabled)
            throw CancellationError()
        }))
        XCTAssertEqual(writes, [false, true])
        XCTAssertTrue(enabled)
    }
}
