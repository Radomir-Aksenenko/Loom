import Foundation

public enum LoomSecretFieldPolicy {
    public static func shouldAttachSecretField(named name: String) -> Bool {
        !name.isEmpty
    }

    public static func matchesBoundName(_ elementSecretField: String, boundName: String) -> Bool {
        elementSecretField == boundName
    }

    public static func matchesBoundCodeField(
        isCodeField: Bool,
        elementSecretField: @autoclosure () -> String,
        boundName: String
    ) -> Bool {
        isCodeField && elementSecretField() == boundName
    }

    public static func resolveFocus(
        isPassivePreview: Bool,
        isAlreadyFocused: @autoclosure () -> Bool,
        requestFocus: @autoclosure () -> Bool
    ) -> Bool {
        guard !isPassivePreview else { return false }
        return isAlreadyFocused() || requestFocus()
    }

    public static func canAutomationType(
        isVisible: @autoclosure () -> Bool,
        isDisabled: @autoclosure () -> Bool,
        isTextField: @autoclosure () -> Bool,
        isCodeField: @autoclosure () -> Bool
    ) -> Bool {
        guard isVisible(), !isDisabled() else { return false }
        return isTextField() || isCodeField()
    }

    public static func appendedSecretText(existing: String, input: String) -> String {
        existing + input
    }
}
