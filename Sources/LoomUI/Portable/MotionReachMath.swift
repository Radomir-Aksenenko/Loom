import Foundation

enum LoomMotionReachKeyKind: Equatable {
    case inPlace
    case rotation
    case scale
    case position
    case unsupported
}

enum LoomMotionReachBounds: Equatable {
    case bounded(scale: CGFloat?, positions: CGRect?)
    case anywhere

    static func classify(keyPath: String) -> LoomMotionReachKeyKind {
        switch keyPath {
        case "opacity", "backgroundColor", "borderColor":
            return .inPlace
        case "transform.rotation.z", "transform.rotation":
            return .rotation
        case "transform.scale":
            return .scale
        case "position":
            return .position
        default:
            return .unsupported
        }
    }

    static func staysBetween(controlPoint1Y: Float, controlPoint2Y: Float) -> Bool {
        (0 ... 1).contains(controlPoint1Y) && (0 ... 1).contains(controlPoint2Y)
    }

    static func mergeScale(_ current: CGFloat?, peaks: [Double]) -> CGFloat {
        peaks.reduce(current ?? 1) { max($0, abs(CGFloat($1))) }
    }

    static func mergePositions(_ current: CGRect?, points: [CGPoint]) -> CGRect? {
        points.reduce(current) { $0?.union(CGRect(origin: $1, size: .zero)) ?? CGRect(origin: $1, size: .zero) }
    }
}
