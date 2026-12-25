import Foundation

package struct LoomGestureTarget {
    weak var element: Element?
    private let anchor: LoomLazyAnchor?

    init(_ element: Element, in runtime: LoomRuntime) {
        self.element = element
        anchor = LoomLazyAnchor.capture(for: element, in: runtime)
    }

    mutating func current(in runtime: LoomRuntime) -> Element? {
        if let anchor { element = anchor.resolve(current: element, in: runtime) }
        return element
    }
}

package struct LoomGestureState {
    package var drag: LoomDragGesture?
    package var press: LoomGestureTarget?
    package var pressedPoint: CGPoint = .zero
    package weak var magnifyTarget: Element?
    package var magnifyResolved = false
    package weak var rotateTarget: Element?
    package var rotateResolved = false
    package var pinchMonitor: LoomEventMonitor?
    package var scroll = LoomScrollRoute()
    var scrollPoint: CGPoint = .zero
    var pinchPoint: CGPoint = .zero

    package init() {}

    package var isActive: Bool { drag?.active == true || magnifyTarget != nil || rotateTarget != nil }
}

package protocol LoomGestureHost: AnyObject {
    var runtime: LoomRuntime { get }
    var gestures: LoomGestureState { get set }
    var dragThreshold: CGFloat { get }
    var heldModifiers: LoomModifierFlags { get }
    var directInputEvents: Bool { get }
    var resolvesPinchWithoutBegan: Bool { get }
    var isInWindow: Bool { get }
    var tracksPointer: Bool { get set }

    func hit(_ e: Element, _ p: CGPoint, _ match: (Element) -> Bool) -> (Element, CGPoint)?
    func isInteractive(_ e: Element) -> Bool
    func rect(of e: Element) -> CGRect
    func deferOffscreenRows()
    func dragDidEnd()
    func updateIfPending()
    func updateNow()
    func monitorPinches(_ handle: @escaping (LoomPinchEvent) -> Bool) -> LoomEventMonitor
    func isBusy(_ e: Element) -> Bool
    func logicalX(_ x: CGFloat, in e: Element) -> CGFloat
    func localPoint(_ p: CGPoint, in e: Element) -> CGPoint
    func endTrackingPointer()
    func pointerPinchTarget(_ kind: LoomEventKind) -> Element?
}

package extension LoomGestureHost {
    var directInputEvents: Bool { false }
    var resolvesPinchWithoutBegan: Bool { true }

    func isBusy(_ e: Element) -> Bool { runtime.hasBusy && e.isInBusySubtree }

    func logicalX(_ x: CGFloat, in e: Element) -> CGFloat { e.rightToLeft ? e.frame.width - x : x }

    func localPoint(_ p: CGPoint, in e: Element) -> CGPoint {
        let origin = rect(of: e).origin
        return CGPoint(x: logicalX(p.x - origin.x, in: e), y: p.y - origin.y)
    }

    func endTrackingPointer() { tracksPointer = false }

    func pointerPinchTarget(_ kind: LoomEventKind) -> Element? {
        activePointerTarget { LoomPinchRule.action(kind, on: $0) != nil }
    }

    func followGestureTargets() {
        _ = gestures.drag?.target.current(in: runtime)
        _ = gestures.press?.current(in: runtime)
    }
}
