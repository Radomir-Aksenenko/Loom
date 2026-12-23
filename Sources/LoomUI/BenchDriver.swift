#if (DEBUG || LOOM_BENCH) && os(macOS)
import Foundation

@_spi(LoomBench) public struct LoomBenchMirrorPass {
    public let walk: Double
    public let encode: Double
    public let submit: Double
    public let visited: Int
    public let drawn: Int
    public let submissions: Int
}

@_spi(LoomBench) public final class LoomBenchDriver {
    private let view: LoomView
    private let clock: LoomFrameClock
    public static var onPresent: ((CFTimeInterval) -> Void)?

    public init(view: LoomView, framesPerSecond: Int, from start: CFTimeInterval) {
        self.view = view
        clock = view.frameClock ?? LoomFrameClock(view: view)
        view.frameClock = clock
        clock.drive(period: LoomBenchDriverPolicy.framePeriod(framesPerSecond: framesPerSecond), from: start)
        LoomGPUIHost.driven = true
    }

    public static var gpuiAvailable: Bool {
        LoomBenchDriverPolicy.isGPUIAvailable(
            enabled: LoomGPUIHost.enabled,
            hasRenderer: LoomGPUIRenderer.shared != nil
        )
    }

    public func advance(to target: CFTimeInterval) {
        clock.advanceManual(to: target)
    }

    public func presentMirror(at time: CFTimeInterval) -> LoomBenchMirrorPass? {
        guard let window = view.window, let surface = LoomGPUIHost.surface(for: window) else { return nil }
        surface.pass(at: time)
        guard let metrics = LoomBenchDriverPolicy.mirrorMetrics(
            showsFrames: surface.showsFrames,
            metrics: { () -> LoomBenchDriverPolicy.MirrorMetrics in
                let statistics = surface.statistics
                return LoomBenchDriverPolicy.mirrorMetrics(
                    walkSeconds: statistics.walkSeconds,
                    uploadSeconds: statistics.uploadSeconds,
                    submitSeconds: surface.submitSeconds,
                    visited: statistics.visited,
                    drawn: statistics.drawn,
                    submissions: surface.submissions
                )
            }()
        ) else { return nil }
        return LoomBenchMirrorPass(walk: metrics.walk, encode: metrics.encode,
                                   submit: metrics.submit, visited: metrics.visited, drawn: metrics.drawn,
                                   submissions: metrics.submissions)
    }

    public func takeEncodingTimes() -> [Double]? { view.window.flatMap(LoomGPUIHost.surface)?.takeEncodingTimes() }
}
#endif
