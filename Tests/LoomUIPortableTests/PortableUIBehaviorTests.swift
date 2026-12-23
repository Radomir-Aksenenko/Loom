import Foundation
import XCTest
@testable import LoomUI

final class PortableUIBehaviorTests: XCTestCase {
    func testBusyAnnouncementTransitionsAndSuppression() throws {
        var state = LoomBusyAnnouncement()
        XCTAssertNil(state.beginTransition(busy: false))
        let first = try XCTUnwrap(state.beginTransition(busy: true))
        XCTAssertEqual(first, 1)
        XCTAssertNil(state.beginTransition(busy: true))
        XCTAssertFalse(state.markSpoken(generation: 0))
        XCTAssertTrue(state.markSpoken(generation: 1))
        XCTAssertFalse(state.finishIfSpoken(hasAttachedSheet: false, isKeyWindow: true))
        XCTAssertNil(state.beginTransition(busy: false))
        XCTAssertFalse(state.finishIfSpoken(hasAttachedSheet: true, isKeyWindow: true))
        XCTAssertEqual(state.beginTransition(busy: true), 3)
        XCTAssertTrue(state.markSpoken(generation: 3))
        XCTAssertNil(state.beginTransition(busy: false))
        XCTAssertTrue(state.finishIfSpoken(hasAttachedSheet: false, isKeyWindow: true))
        XCTAssertFalse(state.finishIfSpoken(hasAttachedSheet: false, isKeyWindow: true))
    }

    func testSpinnerCounterAcquiresAndReleasesOnce() {
        var counter = LoomSpinnerCounter()
        XCTAssertFalse(counter.isActive)
        XCTAssertTrue(counter.acquire())
        XCTAssertTrue(counter.isActive)
        XCTAssertFalse(counter.acquire())
        XCTAssertFalse(counter.release())
        XCTAssertTrue(counter.isActive)
        XCTAssertTrue(counter.release())
        XCTAssertFalse(counter.isActive)
        XCTAssertFalse(counter.release())
    }

    func testPassThroughRoundedRectMatchesCornerCircles() {
        let rect = CGRect(x: 10, y: 20, width: 100, height: 60)
        XCTAssertTrue(LoomPassThroughGeometry.containsRoundedRect(CGPoint(x: 60, y: 50), in: rect, cornerRadius: 20))
        XCTAssertTrue(LoomPassThroughGeometry.containsRoundedRect(CGPoint(x: 10, y: 50), in: rect, cornerRadius: 20))
        XCTAssertFalse(LoomPassThroughGeometry.containsRoundedRect(CGPoint(x: 11, y: 21), in: rect, cornerRadius: 20))
        XCTAssertTrue(LoomPassThroughGeometry.containsRoundedRect(CGPoint(x: 11, y: 21), in: rect, cornerRadius: 0))
        XCTAssertTrue(LoomPassThroughGeometry.containsRoundedRect(CGPoint(x: 30, y: 40), in: rect, cornerRadius: 20))
        let cornerCenter = CGPoint(x: 30, y: 40)
        let exact = CGPoint(x: cornerCenter.x - 12, y: cornerCenter.y - 16)
        XCTAssertTrue(LoomPassThroughGeometry.containsRoundedRect(exact, in: rect, cornerRadius: 20))
        let justOutside = CGPoint(x: cornerCenter.x - 12.1, y: cornerCenter.y - 16)
        XCTAssertFalse(LoomPassThroughGeometry.containsRoundedRect(justOutside, in: rect, cornerRadius: 20))
        XCTAssertFalse(LoomPassThroughGeometry.exceedsSkipLimit(16))
        XCTAssertTrue(LoomPassThroughGeometry.exceedsSkipLimit(17))
    }

    func testMotionReachClassificationAndBoundsMerging() {
        XCTAssertEqual(LoomMotionReachBounds.classify(keyPath: "opacity"), .inPlace)
        XCTAssertEqual(LoomMotionReachBounds.classify(keyPath: "transform.rotation.z"), .rotation)
        XCTAssertEqual(LoomMotionReachBounds.classify(keyPath: "transform.scale"), .scale)
        XCTAssertEqual(LoomMotionReachBounds.classify(keyPath: "position"), .position)
        XCTAssertEqual(LoomMotionReachBounds.classify(keyPath: "bounds"), .unsupported)
        XCTAssertTrue(LoomMotionReachBounds.staysBetween(controlPoint1Y: 0, controlPoint2Y: 1))
        XCTAssertFalse(LoomMotionReachBounds.staysBetween(controlPoint1Y: -0.1, controlPoint2Y: 0.5))
        XCTAssertFalse(LoomMotionReachBounds.staysBetween(controlPoint1Y: 0.2, controlPoint2Y: 1.2))
        XCTAssertEqual(LoomMotionReachBounds.mergeScale(nil, peaks: [-2.5, 1.2]), 2.5)
        XCTAssertEqual(LoomMotionReachBounds.mergeScale(3.0, peaks: [1.5]), 3.0)
        let merged = LoomMotionReachBounds.mergePositions(nil, points: [CGPoint(x: 2, y: 4), CGPoint(x: 10, y: 12)])
        XCTAssertEqual(merged, CGRect(x: 2, y: 4, width: 8, height: 8))
    }

    func testPopoverGeometryClipsVisibleAnchorAndComputesArrowOffset() {
        let target = CGRect(x: 10, y: 10, width: 100, height: 40)
        XCTAssertEqual(
            LoomPopoverGeometry.visibleAnchor(target, clips: [CGRect(x: 0, y: 0, width: 60, height: 100), CGRect(x: 20, y: 20, width: 100, height: 100)]),
            CGRect(x: 20, y: 20, width: 40, height: 30)
        )
        XCTAssertNil(LoomPopoverGeometry.visibleAnchor(target, clips: [CGRect(x: 200, y: 0, width: 50, height: 50)]))
        XCTAssertEqual(LoomPopoverGeometry.arrowPosition(bodyOrigin: CGPoint(x: 30, y: 40), arrowOrigin: CGPoint(x: 42, y: 32)), CGPoint(x: 12, y: -8))
        XCTAssertEqual(LoomPopoverEdge.allCases, [.above, .below, .left, .right])
    }
}
