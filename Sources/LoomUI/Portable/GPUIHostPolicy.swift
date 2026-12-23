import Foundation
import LoomGeometry

enum LoomGPUIHostPolicy {
    static let quietFrameLimit = 20
    static let afterCommitOrder = 2_000_001

    static func isValidBundlePath(_ path: String?) -> Bool {
        guard let path else { return false }
        return path.hasPrefix("/")
    }

    static func nextQuietCount(changed: Bool, animates: Bool, currentQuiet: Int) -> Int {
        changed || animates ? 0 : currentQuiet + 1
    }

    static func shouldKeepRunning(quietCount: Int) -> Bool {
        quietCount < quietFrameLimit
    }

    static func pixelSize(boundsSize: CGSize, scale: CGFloat) -> CGSize {
        CGSize(width: (boundsSize.width * scale).rounded(), height: (boundsSize.height * scale).rounded())
    }

    static func isValidSurfaceSize(_ size: CGSize) -> Bool {
        size.width >= 1 && size.height >= 1
    }

    static func needsInsertBelowRoot(siblingIndex: Int, previousIsSurface: Bool) -> Bool {
        siblingIndex == 0 || !previousIsSurface
    }

    static func isValidHandle(_ value: UInt64?) -> Bool {
        guard let value else { return false }
        return value != 0
    }
}
