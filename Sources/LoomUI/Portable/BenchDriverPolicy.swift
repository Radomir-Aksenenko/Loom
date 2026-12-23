import Foundation

public enum LoomBenchDriverPolicy {
    public struct MirrorMetrics: Equatable, Sendable {
        public let walk: Double
        public let encode: Double
        public let submit: Double
        public let visited: Int
        public let drawn: Int
        public let submissions: Int

        public init(walk: Double, encode: Double, submit: Double, visited: Int, drawn: Int, submissions: Int) {
            self.walk = walk
            self.encode = encode
            self.submit = submit
            self.visited = visited
            self.drawn = drawn
            self.submissions = submissions
        }
    }

    public static func clampedFramesPerSecond(_ framesPerSecond: Int) -> Int {
        max(1, framesPerSecond)
    }

    public static func framePeriod(framesPerSecond: Int) -> Double {
        1 / Double(clampedFramesPerSecond(framesPerSecond))
    }

    public static func isGPUIAvailable(enabled: Bool, hasRenderer: @autoclosure () -> Bool) -> Bool {
        enabled && hasRenderer()
    }

    public static func milliseconds(fromSeconds seconds: Double) -> Double {
        seconds * 1000
    }

    public static func mirrorMetrics(
        showsFrames: Bool,
        metrics: @autoclosure () -> MirrorMetrics
    ) -> MirrorMetrics? {
        guard showsFrames else { return nil }
        return metrics()
    }

    public static func mirrorMetrics(
        walkSeconds: Double, uploadSeconds: Double, submitSeconds: Double,
        visited: Int, drawn: Int, submissions: Int
    ) -> MirrorMetrics {
        MirrorMetrics(
            walk: milliseconds(fromSeconds: walkSeconds),
            encode: milliseconds(fromSeconds: uploadSeconds),
            submit: milliseconds(fromSeconds: submitSeconds),
            visited: visited, drawn: drawn, submissions: submissions
        )
    }
}
