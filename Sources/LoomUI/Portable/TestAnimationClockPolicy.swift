import Foundation

public enum LoomTestAnimationClockPolicy {
    public static let minimumFramesPerSecond: Int = 1
    public static let maximumFramesPerSecond: Int = 240
    public static let baseTimestampOffset: Double = 1

    public static var supportedFramesPerSecond: ClosedRange<Int> {
        minimumFramesPerSecond...maximumFramesPerSecond
    }

    public static func isValidFramesPerSecond(_ framesPerSecond: Int) -> Bool {
        supportedFramesPerSecond.contains(framesPerSecond)
    }

    public static func canInitialize(
        framesPerSecond: Int,
        viewCommitted: @autoclosure () -> Bool
    ) -> Bool {
        guard isValidFramesPerSecond(framesPerSecond) else {
            return false
        }
        return !viewCommitted()
    }

    public static func canAttachClock(manual: Bool) -> Bool {
        !manual
    }

    public static func framePeriod(framesPerSecond: Int) -> Double {
        1 / Double(framesPerSecond)
    }

    public static func elapsedTime(frame: Int, framesPerSecond: Int) -> Double {
        Double(frame) / Double(framesPerSecond)
    }

    public static func advancedFrame(from frame: Int) -> Int {
        frame + 1
    }

    public static func presentationTimestamp(elapsedTime: Double) -> Double {
        baseTimestampOffset + elapsedTime
    }
}
