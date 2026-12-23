import XCTest
import LoomUI

final class HapticsPolicyTests: XCTestCase {
    func testPresentationOverrideAndLazyShortCircuit() {
        var activeChecks = 0
        var visibleChecks = 0

        XCTAssertTrue(
            LoomHapticsPolicy.isPresented(
                override: true,
                isActive: {
                    activeChecks += 1
                    return false
                }(),
                isVisible: {
                    visibleChecks += 1
                    return false
                }()
            )
        )
        XCTAssertEqual(activeChecks, 0)
        XCTAssertEqual(visibleChecks, 0)

        XCTAssertFalse(
            LoomHapticsPolicy.isPresented(
                override: false,
                isActive: {
                    activeChecks += 1
                    return true
                }(),
                isVisible: {
                    visibleChecks += 1
                    return true
                }()
            )
        )
        XCTAssertEqual(activeChecks, 0)
        XCTAssertEqual(visibleChecks, 0)

        XCTAssertFalse(
            LoomHapticsPolicy.isPresented(
                override: nil,
                isActive: {
                    activeChecks += 1
                    return false
                }(),
                isVisible: {
                    visibleChecks += 1
                    return true
                }()
            )
        )
        XCTAssertEqual(activeChecks, 1)
        XCTAssertEqual(visibleChecks, 0)

        XCTAssertTrue(
            LoomHapticsPolicy.isPresented(
                override: nil,
                isActive: {
                    activeChecks += 1
                    return true
                }(),
                isVisible: {
                    visibleChecks += 1
                    return true
                }()
            )
        )
        XCTAssertEqual(activeChecks, 2)
        XCTAssertEqual(visibleChecks, 1)
    }

    func testActionAgeAndPatternStartShortCircuit() {
        XCTAssertEqual(LoomHapticsPolicy.actionAge(uptime: 42.75, userActionUptime: 42.25), 0.5)
        XCTAssertEqual(LoomHapticsPolicy.actionAge(uptime: 10.0, userActionUptime: 12.5), -2.5)

        var admitChecks = 0
        XCTAssertFalse(
            LoomHapticsPolicy.shouldStartPattern(
                stepCount: 0,
                admitCall: {
                    admitChecks += 1
                    return true
                }()
            )
        )
        XCTAssertEqual(admitChecks, 0)

        XCTAssertTrue(
            LoomHapticsPolicy.shouldStartPattern(
                stepCount: 2,
                admitCall: {
                    admitChecks += 1
                    return true
                }()
            )
        )
        XCTAssertEqual(admitChecks, 1)

        XCTAssertFalse(
            LoomHapticsPolicy.shouldStartPattern(
                stepCount: 1,
                admitCall: {
                    admitChecks += 1
                    return false
                }()
            )
        )
        XCTAssertEqual(admitChecks, 2)
    }

    func testPatternGenerationAndStepScheduling() {
        XCTAssertEqual(LoomHapticsPolicy.nextPatternGeneration(0), 1)
        XCTAssertEqual(LoomHapticsPolicy.nextPatternGeneration(4), 5)

        XCTAssertFalse(LoomHapticsPolicy.shouldScheduleStep(delay: 0.0))
        XCTAssertFalse(LoomHapticsPolicy.shouldScheduleStep(delay: -0.05))
        XCTAssertFalse(LoomHapticsPolicy.shouldScheduleStep(delay: .nan))
        XCTAssertTrue(LoomHapticsPolicy.shouldScheduleStep(delay: 0.02))
    }

    func testScheduledStepValidationAndLazyPresentation() {
        var presentationChecks = 0

        XCTAssertFalse(
            LoomHapticsPolicy.shouldPerformScheduledStep(
                isCurrentState: false,
                statePattern: 3,
                scheduledPattern: 3,
                isPresented: {
                    presentationChecks += 1
                    return true
                }()
            )
        )
        XCTAssertEqual(presentationChecks, 0)

        XCTAssertFalse(
            LoomHapticsPolicy.shouldPerformScheduledStep(
                isCurrentState: true,
                statePattern: 4,
                scheduledPattern: 3,
                isPresented: {
                    presentationChecks += 1
                    return true
                }()
            )
        )
        XCTAssertEqual(presentationChecks, 0)

        XCTAssertTrue(
            LoomHapticsPolicy.shouldPerformScheduledStep(
                isCurrentState: true,
                statePattern: 4,
                scheduledPattern: 4,
                isPresented: {
                    presentationChecks += 1
                    return true
                }()
            )
        )
        XCTAssertEqual(presentationChecks, 1)
    }
}
