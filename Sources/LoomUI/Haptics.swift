import Foundation
import LoomCore

final class LoomHapticState {
    var gate: LoomHapticGate
    var pattern = 0

    init(budget: LoomHapticBudget) {
        gate = LoomHapticGate(budget: budget)
    }
}

public enum LoomHaptics {
    public static var performer: LoomHapticPerformer = LoomSystemHapticPerformer()
    public static var schedule: (Double, @escaping () -> Void) -> Void = { delay, work in
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
    public static var presentedOverride: Bool?

    static let installed: Void = {
        LoomStandardLibrary.pluginActions["haptic.tap"] = { args, call in
            guard let view = call.origin as? LoomView else { return }
            let kind = LoomHapticKind(name: args.first?.asString)
            let timing = (args.count > 1 ? args[1].asString : nil).flatMap(LoomHapticTiming.init(rawValue:)) ?? .now
            view.playHaptic(kind, timing: timing)
        }
        LoomStandardLibrary.pluginActions["haptic.pattern"] = { args, call in
            guard let view = call.origin as? LoomView, let steps = args.first else { return }
            view.playHapticPattern(steps)
        }
    }()

    static var uptime: Double { ProcessInfo.processInfo.systemUptime }

    static func isPresented(_ view: LoomView) -> Bool {
        LoomHapticsPolicy.isPresented(
            override: presentedOverride,
            isActive: LoomApplicationActivity.isActive,
            isVisible: view.loomIsVisible
        )
    }
}

extension LoomView {
    public var hapticBudget: LoomHapticBudget {
        get { storedHapticBudget ?? LoomHapticBudget.of(trust) }
        set {
            storedHapticBudget = newValue
            hapticState = nil
        }
    }

    public var hapticGate: LoomHapticGate? { hapticState?.gate }

    private var hapticStateForBudget: LoomHapticState {
        let budget = hapticBudget
        if let state = hapticState, state.gate.budget == budget { return state }
        let state = LoomHapticState(budget: budget)
        hapticState = state
        return state
    }

    private func admitHapticCall(_ state: LoomHapticState) -> Bool {
        let runtime = self.runtime
        return state.gate.admitCall(
            directInput: runtime.isHandlingDirectInput,
            actions: runtime.userActions,
            actionAge: LoomHapticsPolicy.actionAge(uptime: LoomHaptics.uptime, userActionUptime: runtime.userActionUptime)
        )
    }

    func playHaptic(_ kind: LoomHapticKind, timing: LoomHapticTiming) {
        guard LoomHaptics.isPresented(self) else { return }
        let state = hapticStateForBudget
        guard admitHapticCall(state) else { return }
        performHaptic(kind, timing: timing, state: state)
    }

    func playHapticPattern(_ value: Value) {
        guard LoomHaptics.isPresented(self) else { return }
        let state = hapticStateForBudget
        let steps = LoomHapticGate.steps(value, budget: state.gate.budget)
        guard LoomHapticsPolicy.shouldStartPattern(stepCount: steps.count, admitCall: admitHapticCall(state)) else { return }
        state.pattern = LoomHapticsPolicy.nextPatternGeneration(state.pattern)
        let pattern = state.pattern
        for step in steps {
            guard LoomHapticsPolicy.shouldScheduleStep(delay: step.delay) else {
                performHaptic(step.kind, timing: .now, state: state)
                continue
            }
            LoomHaptics.schedule(step.delay) { [weak self, weak state] in
                guard let self, let state,
                      LoomHapticsPolicy.shouldPerformScheduledStep(
                          isCurrentState: self.hapticState === state,
                          statePattern: state.pattern,
                          scheduledPattern: pattern,
                          isPresented: LoomHaptics.isPresented(self)
                      ) else { return }
                self.performHaptic(step.kind, timing: .now, state: state)
            }
        }
    }

    private func performHaptic(_ kind: LoomHapticKind, timing: LoomHapticTiming, state: LoomHapticState) {
        guard state.gate.admitTap(at: LoomHaptics.uptime) else { return }
        LoomHaptics.performer.perform(kind, timing: timing)
    }
}
