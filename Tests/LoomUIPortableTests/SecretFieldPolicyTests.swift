import XCTest
import LoomUI

final class SecretFieldPolicyTests: XCTestCase {
    func testAttachmentAndBindingMatching() {
        XCTAssertFalse(LoomSecretFieldPolicy.shouldAttachSecretField(named: ""))
        XCTAssertTrue(LoomSecretFieldPolicy.shouldAttachSecretField(named: "password"))

        XCTAssertTrue(LoomSecretFieldPolicy.matchesBoundName("password", boundName: "password"))
        XCTAssertFalse(LoomSecretFieldPolicy.matchesBoundName("pin", boundName: "password"))
        XCTAssertTrue(LoomSecretFieldPolicy.matchesBoundName("", boundName: ""))

        var fieldNameEvaluations = 0
        let nonCodeMatch = LoomSecretFieldPolicy.matchesBoundCodeField(
            isCodeField: false,
            elementSecretField: {
                fieldNameEvaluations += 1
                return "otp"
            }(),
            boundName: "otp"
        )
        XCTAssertFalse(nonCodeMatch)
        XCTAssertEqual(fieldNameEvaluations, 0)

        let codeMatch = LoomSecretFieldPolicy.matchesBoundCodeField(
            isCodeField: true,
            elementSecretField: {
                fieldNameEvaluations += 1
                return "otp"
            }(),
            boundName: "otp"
        )
        XCTAssertTrue(codeMatch)
        XCTAssertEqual(fieldNameEvaluations, 1)
    }

    func testResolveFocusShortCircuitsPassiveAndAlreadyFocused() {
        var alreadyFocusedChecks = 0
        var focusRequests = 0

        let passiveResult = LoomSecretFieldPolicy.resolveFocus(
            isPassivePreview: true,
            isAlreadyFocused: {
                alreadyFocusedChecks += 1
                return true
            }(),
            requestFocus: {
                focusRequests += 1
                return true
            }()
        )
        XCTAssertFalse(passiveResult)
        XCTAssertEqual(alreadyFocusedChecks, 0)
        XCTAssertEqual(focusRequests, 0)

        let alreadyFocusedResult = LoomSecretFieldPolicy.resolveFocus(
            isPassivePreview: false,
            isAlreadyFocused: {
                alreadyFocusedChecks += 1
                return true
            }(),
            requestFocus: {
                focusRequests += 1
                return false
            }()
        )
        XCTAssertTrue(alreadyFocusedResult)
        XCTAssertEqual(alreadyFocusedChecks, 1)
        XCTAssertEqual(focusRequests, 0)

        let requestedResult = LoomSecretFieldPolicy.resolveFocus(
            isPassivePreview: false,
            isAlreadyFocused: {
                alreadyFocusedChecks += 1
                return false
            }(),
            requestFocus: {
                focusRequests += 1
                return true
            }()
        )
        XCTAssertTrue(requestedResult)
        XCTAssertEqual(alreadyFocusedChecks, 2)
        XCTAssertEqual(focusRequests, 1)
    }

    func testCanAutomationTypeEligibilityAndShortCircuit() {
        var steps = 0

        let hidden = LoomSecretFieldPolicy.canAutomationType(
            isVisible: { steps += 1; return false }(),
            isDisabled: { steps += 10; return false }(),
            isTextField: { steps += 100; return true }(),
            isCodeField: { steps += 1000; return true }()
        )
        XCTAssertFalse(hidden)
        XCTAssertEqual(steps, 1)

        steps = 0
        let disabled = LoomSecretFieldPolicy.canAutomationType(
            isVisible: { steps += 1; return true }(),
            isDisabled: { steps += 10; return true }(),
            isTextField: { steps += 100; return true }(),
            isCodeField: { steps += 1000; return true }()
        )
        XCTAssertFalse(disabled)
        XCTAssertEqual(steps, 11)

        steps = 0
        let textField = LoomSecretFieldPolicy.canAutomationType(
            isVisible: { steps += 1; return true }(),
            isDisabled: { steps += 10; return false }(),
            isTextField: { steps += 100; return true }(),
            isCodeField: { steps += 1000; return false }()
        )
        XCTAssertTrue(textField)
        XCTAssertEqual(steps, 111)

        XCTAssertTrue(
            LoomSecretFieldPolicy.canAutomationType(
                isVisible: true,
                isDisabled: false,
                isTextField: false,
                isCodeField: true
            )
        )
        XCTAssertFalse(
            LoomSecretFieldPolicy.canAutomationType(
                isVisible: true,
                isDisabled: false,
                isTextField: false,
                isCodeField: false
            )
        )
    }

    func testAppendedSecretText() {
        XCTAssertEqual(LoomSecretFieldPolicy.appendedSecretText(existing: "", input: "1234"), "1234")
        XCTAssertEqual(LoomSecretFieldPolicy.appendedSecretText(existing: "ab", input: "cd"), "abcd")
        XCTAssertEqual(LoomSecretFieldPolicy.appendedSecretText(existing: "secret", input: ""), "secret")
    }
}
