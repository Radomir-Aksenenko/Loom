import Foundation

public enum LoomPopoverEdge: String, Equatable, CaseIterable {
    case above, below, left, right
}

enum LoomPopoverGeometry {
    static func visibleAnchor(_ target: CGRect, clips: [CGRect]) -> CGRect? {
        var frame = target
        for clip in clips {
            frame = frame.intersection(clip)
            if frame.isEmpty { return nil }
        }
        return frame.isEmpty ? nil : frame
    }

    static func arrowPosition(bodyOrigin: CGPoint, arrowOrigin: CGPoint) -> CGPoint {
        CGPoint(x: arrowOrigin.x - bodyOrigin.x, y: arrowOrigin.y - bodyOrigin.y)
    }
}
