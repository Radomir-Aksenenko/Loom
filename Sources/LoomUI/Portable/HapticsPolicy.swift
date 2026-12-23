import Foundation

public enum LoomHapticsPolicy {
    public static func isPresented(
        override: Bool?,
        isActive: @autoclosure () -> Bool,
        isVisible: @autoclosure () -> Bool
    ) -> Bool {
        if let override {
            return override
        }
        return isActive() && isVisible()
    }

    public static func actionAge(uptime: Double, userActionUptime: Double) -> Double {
        uptime - userActionUptime
    }

    public static func shouldStartPattern(
        stepCount: Int,
        admitCall: @autoclosure () -> Bool
    ) -> Bool {
        guard stepCount > 0 else {
            return false
        }
        return admitCall()
    }

    public static func nextPatternGeneration(_ current: Int) -> Int {
        current + 1
    }

    public static func shouldScheduleStep(delay: Double) -> Bool {
        delay > 0
    }

    public static func shouldPerformScheduledStep(
        isCurrentState: Bool,
        statePattern: Int,
        scheduledPattern: Int,
        isPresented: @autoclosure () -> Bool
    ) -> Bool {
        guard isCurrentState, statePattern == scheduledPattern else {
            return false
        }
        return isPresented()
    }
}
