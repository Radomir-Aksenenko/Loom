import Foundation

enum LoomPassThroughGeometry {
    static let maxSkipCount = 16

    static func containsRoundedRect(_ point: CGPoint, in rect: CGRect, cornerRadius: CGFloat) -> Bool {
        guard rect.contains(point) else { return false }
        let radius = min(max(0, cornerRadius), min(rect.width, rect.height) / 2)
        guard radius > 0 else { return true }
        let dx: CGFloat
        if point.x < rect.minX + radius {
            dx = rect.minX + radius - point.x
        } else if point.x > rect.maxX - radius {
            dx = point.x - (rect.maxX - radius)
        } else {
            return true
        }
        let dy: CGFloat
        if point.y < rect.minY + radius {
            dy = rect.minY + radius - point.y
        } else if point.y > rect.maxY - radius {
            dy = point.y - (rect.maxY - radius)
        } else {
            return true
        }
        return dx * dx + dy * dy <= radius * radius
    }

    static func exceedsSkipLimit(_ skips: Int) -> Bool {
        skips > maxSkipCount
    }
}
