import AppKit
import LoomCore

extension LoomView {
    public static var busyLoadingText = "Loading"
    public static var busyDoneText = "Done"
    public static var busyAnnouncementDelay: Double = 0.25

    static func containsBusy(_ e: Element) -> Bool {
        if e.style.hidden { return false }
        if e.style.busy { return true }
        for c in e.children where containsBusy(c) { return true }
        return false
    }

    func isBusy(_ e: Element) -> Bool { runtime.hasBusy && e.isInBusySubtree }

    public var hasBusyElement: Bool { runtime.hasBeenBusy && LoomView.containsBusy(runtime.root) }

    func syncBusyAnnouncement() {
        busyAnnouncement.seenGeneration = runtime.busyGeneration
        let busy = runtime.hasBeenBusy && LoomView.containsBusy(runtime.root)
        if let generation = busyAnnouncement.beginTransition(busy: busy) {
            DispatchQueue.main.asyncAfter(deadline: .now() + LoomView.busyAnnouncementDelay) { [weak self] in
                guard let self, self.busyAnnouncement.markSpoken(generation: generation) else { return }
                self.announceBusy(LoomView.busyLoadingText)
            }
        } else if busyAnnouncement.finishIfSpoken(hasAttachedSheet: window?.attachedSheet != nil, isKeyWindow: NSApp.keyWindow == nil || NSApp.keyWindow === window) {
            announceBusy(LoomView.busyDoneText)
        }
    }

    private func announceBusy(_ text: String) {
        if let busyAnnouncer {
            busyAnnouncer(text)
            return
        }
        guard NSWorkspace.shared.isVoiceOverEnabled else { return }
        NSAccessibility.post(element: window ?? NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}

public final class LoomSpinnerBinding {
    private let update: (Bool) -> Void
    private var counter = LoomSpinnerCounter()
    private var cancellations: [() -> Void] = []

    public init(_ update: @escaping (Bool) -> Void) {
        self.update = update
    }

    public var isActive: Bool { counter.isActive }

    public func holdToken() -> () -> Void {
        assert(Thread.isMainThread)
        if counter.acquire() { update(true) }
        var held: LoomSpinnerBinding? = self
        return {
            let release = {
                guard let binding = held else { return }
                held = nil
                if binding.counter.release() { binding.update(false) }
            }
            if Thread.isMainThread { release() } else { DispatchQueue.main.async(execute: release) }
        }
    }

    public static let control: Double = 0.25
    public static let link: Double = 0.1
    public static var presentToast: ((NSWindow, Bool, @escaping () -> Void) -> (() -> Void)?)?
    public private(set) static var current: LoomSpinnerBinding?

    public static func during<Result>(_ progress: LoomSpinnerBinding?, perform action: () throws -> Result) rethrows -> Result {
        let previous = current
        current = progress
        defer { current = previous }
        return try action()
    }

    public func bindCancel(_ cancel: @escaping () -> Void) {
        assert(Thread.isMainThread)
        cancellations.append(cancel)
    }

    public func cancel() {
        assert(Thread.isMainThread)
        let pending = cancellations
        cancellations = []
        for item in pending { item() }
    }
}
