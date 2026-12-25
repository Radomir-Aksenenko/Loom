import CLoomHost
import Foundation
import LoomCore

final class TextDrag {
    let source: Field
    let pressed: FieldSpot
    let text: String
    let label: String
    let start: CGPoint
    private let edit: LoomTextEdit
    private(set) var isActive = false
    private(set) var pointer: CGPoint
    private(set) var copies = false
    private var isOverItself = false
    private(set) var target: (field: Field, spot: FieldSpot)?
    var cancelScroll: () -> Void = {}

    init(_ source: Field, _ pressed: FieldSpot, from start: CGPoint) {
        (self.source, self.pressed, edit, text) = (source, pressed, source.edit, source.edit.selected)
        (self.start, pointer) = (start, start)
        label = LoomTextDrop.previewLabel(text)
    }

    var cursor: UInt32 {
        guard let target else { return UInt32(isOverItself ? LOOM_CURSOR_ARROW : LOOM_CURSOR_NOT_ALLOWED) }
        return UInt32(moved(in: target.field) == nil ? LOOM_CURSOR_DRAG_COPY : LOOM_CURSOR_ARROW)
    }

    func isCurrent(with focused: Field?) -> Bool {
        source === focused && source.edit == edit
    }

    func lift(at p: CGPoint) -> Bool {
        if !isActive { isActive = LoomTextDrop.hasLifted(from: start, to: p) }
        return isActive
    }

    func leave(at p: CGPoint, copying: Bool) {
        cancelScroll()
        (pointer, copies, isOverItself, target) = (p, copying, false, nil)
    }

    func aim(at spot: FieldSpot, in field: Field) {
        let dragged = edit.selection
        isOverItself = field === source && LoomTextDrop.isInside(spot.offset, dragged: NSRange(location: dragged.lowerBound, length: dragged.count))
        target = isOverItself ? nil : (field, spot)
    }

    func moved(in field: Field) -> Range<Int>? {
        LoomTextDrop.action(offer: LoomTextDropOffer(copy: true, move: !copies), fromSelf: field === source) == .move ? edit.selection : nil
    }

    static func pull(_ p: CGPoint, in area: CGRect) -> CGPoint {
        LoomTextDrop.autoscrollDelta(at: p, in: area)
    }
}
