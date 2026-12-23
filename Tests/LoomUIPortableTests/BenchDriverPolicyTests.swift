import XCTest
import LoomUI

final class BenchDriverPolicyTests: XCTestCase {
    func testClampedFramesPerSecondAndFramePeriod() {
        XCTAssertEqual(LoomBenchDriverPolicy.clampedFramesPerSecond(-30), 1)
        XCTAssertEqual(LoomBenchDriverPolicy.clampedFramesPerSecond(0), 1)
        XCTAssertEqual(LoomBenchDriverPolicy.clampedFramesPerSecond(60), 60)
        XCTAssertEqual(LoomBenchDriverPolicy.framePeriod(framesPerSecond: 0), 1.0, accuracy: 1e-12)
        XCTAssertEqual(LoomBenchDriverPolicy.framePeriod(framesPerSecond: -15), 1.0, accuracy: 1e-12)
        XCTAssertEqual(LoomBenchDriverPolicy.framePeriod(framesPerSecond: 60), 1.0 / 60.0, accuracy: 1e-12)
        XCTAssertEqual(LoomBenchDriverPolicy.framePeriod(framesPerSecond: 120), 1.0 / 120.0, accuracy: 1e-12)
    }

    func testGPUIAvailabilityShortCircuitsWhenDisabled() {
        var rendererChecked = false
        let unavailable = LoomBenchDriverPolicy.isGPUIAvailable(
            enabled: false,
            hasRenderer: {
                rendererChecked = true
                return true
            }()
        )
        XCTAssertFalse(unavailable)
        XCTAssertFalse(rendererChecked)

        let missingRenderer = LoomBenchDriverPolicy.isGPUIAvailable(
            enabled: true,
            hasRenderer: {
                rendererChecked = true
                return false
            }()
        )
        XCTAssertFalse(missingRenderer)
        XCTAssertTrue(rendererChecked)
        XCTAssertTrue(LoomBenchDriverPolicy.isGPUIAvailable(enabled: true, hasRenderer: true))
    }

    func testMirrorMetricsConvertsSecondsToMilliseconds() {
        let metrics = LoomBenchDriverPolicy.mirrorMetrics(
            walkSeconds: 0.00125,
            uploadSeconds: 0.0025,
            submitSeconds: 0.0005,
            visited: 42,
            drawn: 18,
            submissions: 3
        )
        XCTAssertEqual(metrics.walk, 1.25, accuracy: 1e-12)
        XCTAssertEqual(metrics.encode, 2.5, accuracy: 1e-12)
        XCTAssertEqual(metrics.submit, 0.5, accuracy: 1e-12)
        XCTAssertEqual(metrics.visited, 42)
        XCTAssertEqual(metrics.drawn, 18)
        XCTAssertEqual(metrics.submissions, 3)
    }

    func testMirrorMetricsGateShortCircuitsWhenFramesHidden() {
        var evaluated = false
        let hidden = LoomBenchDriverPolicy.mirrorMetrics(
            showsFrames: false,
            metrics: {
                evaluated = true
                return LoomBenchDriverPolicy.mirrorMetrics(
                    walkSeconds: 0.01, uploadSeconds: 0.02, submitSeconds: 0.03,
                    visited: 5, drawn: 4, submissions: 1
                )
            }()
        )
        XCTAssertNil(hidden)
        XCTAssertFalse(evaluated)

        let visible = LoomBenchDriverPolicy.mirrorMetrics(
            showsFrames: true,
            metrics: {
                evaluated = true
                return LoomBenchDriverPolicy.mirrorMetrics(
                    walkSeconds: 0.01, uploadSeconds: 0.02, submitSeconds: 0.03,
                    visited: 5, drawn: 4, submissions: 1
                )
            }()
        )
        XCTAssertTrue(evaluated)
        XCTAssertEqual(
            visible,
            LoomBenchDriverPolicy.MirrorMetrics(walk: 10, encode: 20, submit: 30, visited: 5, drawn: 4, submissions: 1)
        )
    }
}
