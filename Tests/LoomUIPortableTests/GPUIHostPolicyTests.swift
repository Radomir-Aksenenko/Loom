import XCTest
import LoomGeometry
@testable import LoomUI

final class GPUIHostPolicyTests: XCTestCase {
    func testBundlePathQuietFramesAndSurfaceChecks() {
        XCTAssertTrue(LoomGPUIHostPolicy.isValidBundlePath("/Library/Loom.bundle"))
        XCTAssertFalse(LoomGPUIHostPolicy.isValidBundlePath("relative/Loom.bundle"))
        XCTAssertFalse(LoomGPUIHostPolicy.isValidBundlePath(nil))

        XCTAssertEqual(LoomGPUIHostPolicy.nextQuietCount(changed: true, animates: false, currentQuiet: 15), 0)
        XCTAssertEqual(LoomGPUIHostPolicy.nextQuietCount(changed: false, animates: true, currentQuiet: 15), 0)
        XCTAssertEqual(LoomGPUIHostPolicy.nextQuietCount(changed: false, animates: false, currentQuiet: 15), 16)
        XCTAssertTrue(LoomGPUIHostPolicy.shouldKeepRunning(quietCount: 19))
        XCTAssertFalse(LoomGPUIHostPolicy.shouldKeepRunning(quietCount: 20))

        let pixels = LoomGPUIHostPolicy.pixelSize(boundsSize: CGSize(width: 100.4, height: 50.6), scale: 2)
        XCTAssertEqual(pixels, CGSize(width: 201, height: 101))
        XCTAssertTrue(LoomGPUIHostPolicy.isValidSurfaceSize(pixels))
        XCTAssertFalse(LoomGPUIHostPolicy.isValidSurfaceSize(CGSize(width: 0.5, height: 10)))

        XCTAssertTrue(LoomGPUIHostPolicy.needsInsertBelowRoot(siblingIndex: 0, previousIsSurface: true))
        XCTAssertTrue(LoomGPUIHostPolicy.needsInsertBelowRoot(siblingIndex: 2, previousIsSurface: false))
        XCTAssertFalse(LoomGPUIHostPolicy.needsInsertBelowRoot(siblingIndex: 2, previousIsSurface: true))

        XCTAssertTrue(LoomGPUIHostPolicy.isValidHandle(42))
        XCTAssertFalse(LoomGPUIHostPolicy.isValidHandle(0))
        XCTAssertFalse(LoomGPUIHostPolicy.isValidHandle(nil))
    }
}
