import Foundation

public enum LoomBlurPolicy {
    public enum ModelAction: Equatable {
        case install
        case setValue
    }

    public enum UpdateAction: Equatable {
        case skip
        case remove
        case setStatic
        case animate
    }

    public static func modelAction(hasFilters: Bool) -> ModelAction {
        hasFilters ? .setValue : .install
    }

    public static func activeCurve<Curve>(
        animating: Bool,
        curve: @autoclosure () -> Curve?,
        geometryOnly: @autoclosure () -> Bool,
        actionsDisabled: @autoclosure () -> Bool
    ) -> Curve? {
        guard animating, let candidate = curve(), !geometryOnly(), !actionsDisabled() else {
            return nil
        }
        return candidate
    }

    public static func updateAction(
        isUnchanged: Bool,
        hasCurve: Bool,
        shouldRemoveBlur: @autoclosure () -> Bool
    ) -> UpdateAction {
        if isUnchanged {
            return .skip
        }
        guard hasCurve else {
            return shouldRemoveBlur() ? .remove : .setStatic
        }
        return .animate
    }
}
