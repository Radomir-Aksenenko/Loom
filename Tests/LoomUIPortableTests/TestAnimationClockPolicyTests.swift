import XCTest
import LoomUI

final class TestAnimationClockPolicyTests: XCTestCase {
    func testFramesPerSecondValidationBounds() {
        XCTAssertEqual(LoomTestAnimationClockPolicy.supportedFramesPerSecond, 1...240)
        XCTAssertFalse(LoomTestAnimationClockPolicy.isValidFramesPerSecond(-60))
        XCTAssertFalse(LoomTestAnimationClockPolicy.isValidFramesPerSecond(0))
        XCTAssertTrue(LoomTestAnimationClockPolicy.isValidFramesPerSecond(1))
        XCTAssertTrue(LoomTestAnimationClockPolicy.isValidFramesPerSecond(60))
        XCTAssertTrue(LoomTestAnimationClockPolicy.isValidFramesPerSecond(240))
        XCTAssertFalse(LoomTestAnimationClockPolicy.isValidFramesPerSecond(241))
    }

    func testCanInitializeShortCircuitsWhenFramesPerSecondOutOfRange() {
        var committedEvaluations = 0
        let invalidLow = LoomTestAnimationClockPolicy.canInitialize(
            framesPerSecond: 0,
            viewCommitted: {
                committedEvaluations += 1
                return false
            }()
        )
        let invalidHigh = LoomTestAnimationClockPolicy.canInitialize(
            framesPerSecond: 241,
            viewCommitted: {
                committedEvaluations += 1
                return false
            }()
        )
        XCTAssertFalse(invalidLow)
        XCTAssertFalse(invalidHigh)
        XCTAssertEqual(committedEvaluations, 0)

        XCTAssertTrue(
            LoomTestAnimationClockPolicy.canInitialize(
                framesPerSecond: 60,
                viewCommitted: {
                    committedEvaluations += 1
                    return false
                }()
            )
        )
        XCTAssertFalse(
            LoomTestAnimationClockPolicy.canInitialize(
                framesPerSecond: 60,
                viewCommitted: {
                    committedEvaluations += 1
                    return true
                }()
            )
        )
        XCTAssertEqual(committedEvaluations, 2)
    }

    func testCanAttachClockRequiresNonManualClock() {
        XCTAssertTrue(LoomTestAnimationClockPolicy.canAttachClock(manual: false))
        XCTAssertFalse(LoomTestAnimationClockPolicy.canAttachClock(manual: true))
    }

    func testFrameTimingAndAdvancementCalculations() {
        XCTAssertEqual(LoomTestAnimationClockPolicy.framePeriod(framesPerSecond: 60), 1.0 / 60.0, accuracy: 1e-12)
        XCTAssertEqual(LoomTestAnimationClockPolicy.framePeriod(framesPerSecond: 120), 1.0 / 120.0, accuracy: 1e-12)
        XCTAssertEqual(LoomTestAnimationClockPolicy.elapsedTime(frame: 0, framesPerSecond: 60), 0.0, accuracy: 1e-12)
        XCTAssertEqual(LoomTestAnimationClockPolicy.elapsedTime(frame: 15, framesPerSecond: 60), 0.25, accuracy: 1e-12)
        let nextFrame = LoomTestAnimationClockPolicy.advancedFrame(from: 0)
        XCTAssertEqual(nextFrame, 1)
        let nextElapsed = LoomTestAnimationClockPolicy.elapsedTime(frame: nextFrame, framesPerSecond: 4)
        XCTAssertEqual(LoomTestAnimationClockPolicy.presentationTimestamp(elapsedTime: nextElapsed), 1.25, accuracy: 1e-12)
    }
}
