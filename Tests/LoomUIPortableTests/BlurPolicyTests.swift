import XCTest
import LoomUI

final class BlurPolicyTests: XCTestCase {
    func testModelAction() {
        XCTAssertEqual(LoomBlurPolicy.modelAction(hasFilters: false), .install)
        XCTAssertEqual(LoomBlurPolicy.modelAction(hasFilters: true), .setValue)
    }

    func testActiveCurveEligibility() {
        XCTAssertEqual(
            LoomBlurPolicy.activeCurve(
                animating: true,
                curve: "ease",
                geometryOnly: false,
                actionsDisabled: false
            ),
            "ease"
        )
        XCTAssertNil(
            LoomBlurPolicy.activeCurve(
                animating: false,
                curve: "ease",
                geometryOnly: false,
                actionsDisabled: false
            )
        )
        XCTAssertNil(
            LoomBlurPolicy.activeCurve(
                animating: true,
                curve: nil as String?,
                geometryOnly: false,
                actionsDisabled: false
            )
        )
        XCTAssertNil(
            LoomBlurPolicy.activeCurve(
                animating: true,
                curve: "ease",
                geometryOnly: true,
                actionsDisabled: false
            )
        )
        XCTAssertNil(
            LoomBlurPolicy.activeCurve(
                animating: true,
                curve: "ease",
                geometryOnly: false,
                actionsDisabled: true
            )
        )
    }

    func testActiveCurveShortCircuits() {
        var curveChecks = 0
        var geometryChecks = 0
        var actionsChecks = 0

        func readCurve(_ value: String?) -> String? {
            curveChecks += 1
            return value
        }

        func readGeometry(_ value: Bool) -> Bool {
            geometryChecks += 1
            return value
        }

        func readActions(_ value: Bool) -> Bool {
            actionsChecks += 1
            return value
        }

        XCTAssertNil(
            LoomBlurPolicy.activeCurve(
                animating: false,
                curve: readCurve("ease"),
                geometryOnly: readGeometry(false),
                actionsDisabled: readActions(false)
            )
        )
        XCTAssertEqual(curveChecks, 0)
        XCTAssertEqual(geometryChecks, 0)
        XCTAssertEqual(actionsChecks, 0)

        curveChecks = 0
        geometryChecks = 0
        actionsChecks = 0
        XCTAssertNil(
            LoomBlurPolicy.activeCurve(
                animating: true,
                curve: readCurve(nil),
                geometryOnly: readGeometry(false),
                actionsDisabled: readActions(false)
            )
        )
        XCTAssertEqual(curveChecks, 1)
        XCTAssertEqual(geometryChecks, 0)
        XCTAssertEqual(actionsChecks, 0)

        curveChecks = 0
        geometryChecks = 0
        actionsChecks = 0
        XCTAssertNil(
            LoomBlurPolicy.activeCurve(
                animating: true,
                curve: readCurve("ease"),
                geometryOnly: readGeometry(true),
                actionsDisabled: readActions(false)
            )
        )
        XCTAssertEqual(curveChecks, 1)
        XCTAssertEqual(geometryChecks, 1)
        XCTAssertEqual(actionsChecks, 0)

        curveChecks = 0
        geometryChecks = 0
        actionsChecks = 0
        XCTAssertNil(
            LoomBlurPolicy.activeCurve(
                animating: true,
                curve: readCurve("ease"),
                geometryOnly: readGeometry(false),
                actionsDisabled: readActions(true)
            )
        )
        XCTAssertEqual(curveChecks, 1)
        XCTAssertEqual(geometryChecks, 1)
        XCTAssertEqual(actionsChecks, 1)

        curveChecks = 0
        geometryChecks = 0
        actionsChecks = 0
        XCTAssertEqual(
            LoomBlurPolicy.activeCurve(
                animating: true,
                curve: readCurve("ease"),
                geometryOnly: readGeometry(false),
                actionsDisabled: readActions(false)
            ),
            "ease"
        )
        XCTAssertEqual(curveChecks, 1)
        XCTAssertEqual(geometryChecks, 1)
        XCTAssertEqual(actionsChecks, 1)
    }

    func testUpdateActionAndLazyRemovalCheck() {
        var removeChecks = 0

        func checkRemove(_ value: Bool) -> Bool {
            removeChecks += 1
            return value
        }

        XCTAssertEqual(
            LoomBlurPolicy.updateAction(
                isUnchanged: true,
                hasCurve: false,
                shouldRemoveBlur: checkRemove(true)
            ),
            .skip
        )
        XCTAssertEqual(removeChecks, 0)

        XCTAssertEqual(
            LoomBlurPolicy.updateAction(
                isUnchanged: true,
                hasCurve: true,
                shouldRemoveBlur: checkRemove(true)
            ),
            .skip
        )
        XCTAssertEqual(removeChecks, 0)

        XCTAssertEqual(
            LoomBlurPolicy.updateAction(
                isUnchanged: false,
                hasCurve: true,
                shouldRemoveBlur: checkRemove(true)
            ),
            .animate
        )
        XCTAssertEqual(removeChecks, 0)

        XCTAssertEqual(
            LoomBlurPolicy.updateAction(
                isUnchanged: false,
                hasCurve: false,
                shouldRemoveBlur: checkRemove(true)
            ),
            .remove
        )
        XCTAssertEqual(removeChecks, 1)

        XCTAssertEqual(
            LoomBlurPolicy.updateAction(
                isUnchanged: false,
                hasCurve: false,
                shouldRemoveBlur: checkRemove(false)
            ),
            .setStatic
        )
        XCTAssertEqual(removeChecks, 2)
    }
}
