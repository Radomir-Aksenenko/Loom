#if (DEBUG || LOOM_BENCH) && os(macOS)
import QuartzCore

enum LoomMotionReach: Equatable {
    case bounded(scale: CGFloat?, positions: CGRect?)
    case anywhere

    init(_ layer: CALayer, keys: [String]) {
        var scale: CGFloat?
        var positions: CGRect?
        for key in keys {
            guard let animation = layer.animation(forKey: key) as? CAPropertyAnimation, let path = animation.keyPath, animation.valueFunction == nil else {
                self = .anywhere
                return
            }
            switch LoomMotionReachBounds.classify(keyPath: path) {
            case .inPlace:
                continue
            case .rotation:
                scale = max(scale ?? 1, 1)
                continue
            case .scale:
                guard let peaks = Self.values(animation, as: NSNumber.self) else { break }
                scale = LoomMotionReachBounds.mergeScale(scale, peaks: peaks.map(\.doubleValue))
                continue
            case .position:
                guard let points = Self.values(animation, as: CGPoint.self) else { break }
                positions = LoomMotionReachBounds.mergePositions(positions, points: points)
                continue
            case .unsupported:
                break
            }
            self = .anywhere
            return
        }
        self = .bounded(scale: scale, positions: positions)
    }

    private static func values<T>(_ animation: CAPropertyAnimation, as type: T.Type) -> [T]? {
        guard !animation.isAdditive, !animation.isCumulative, staysBetween(animation.timingFunction) else { return nil }
        let values: [Any?]
        if let frames = animation as? CAKeyframeAnimation {
            guard frames.path == nil, frames.calculationMode == .linear || frames.calculationMode == .discrete,
                  let all = frames.values, !all.isEmpty, frames.timingFunctions?.allSatisfy(staysBetween) ?? true else { return nil }
            values = all
        } else if let basic = animation as? CABasicAnimation, !(basic is CASpringAnimation), basic.byValue == nil {
            values = [basic.fromValue, basic.toValue]
        } else {
            return nil
        }
        let typed = values.compactMap { $0 as? T }
        return typed.count == values.count ? typed : nil
    }

    private static func staysBetween(_ function: CAMediaTimingFunction?) -> Bool {
        guard let function else { return true }
        var first: [Float] = [0, 0], second: [Float] = [0, 0]
        function.getControlPoint(at: 1, values: &first)
        function.getControlPoint(at: 2, values: &second)
        return LoomMotionReachBounds.staysBetween(controlPoint1Y: first[1], controlPoint2Y: second[1])
    }
}
#endif
