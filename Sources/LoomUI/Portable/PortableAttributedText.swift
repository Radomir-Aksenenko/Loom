import Foundation
import LoomCore
#if LOOM_PORTABLE
import LoomNavigation
#else
import AppKit
#endif

public final class LoomAttributedText: LoomPlatformView {
    private let registry: LoomHostText
    private let loom: LoomView
    private let alignment: TextSystem.AttributedTextAlignment
    private let usesNativeFontSmoothing: Bool
    private var source: (text: LoomCoreTextBackend.Label, width: CGFloat, lineLimit: Int, alignment: TextSystem.AttributedTextAlignment)?
    private var linkValues: [Any] = []

    public var displayedText: String? { source?.text.string }

    public var onLink: ((Any) -> Void)? {
        didSet { refreshAccessibility() }
    }

    #if LOOM_PORTABLE
    public required convenience init(frame frameRect: CGRect) {
        self.init(frame: frameRect, alignment: .natural, usesNativeFontSmoothing: false)
    }
    #else
    public override convenience init(frame frameRect: NSRect) {
        self.init(frame: frameRect, alignment: .natural, usesNativeFontSmoothing: false)
    }
    #endif

    public init(frame frameRect: CGRect, alignment: TextSystem.AttributedTextAlignment, usesNativeFontSmoothing: Bool) {
        self.alignment = alignment
        self.usesNativeFontSmoothing = usesNativeFontSmoothing
        let registry = LoomHostText(limit: 1, keepsTextForRegistration: true)
        self.registry = registry
        loom = LoomView(document: LoomAttributedTextDocument.document, frame: .zero, trust: .app, rendersInitially: false, hostTextRegistry: registry)
        super.init(frame: frameRect)
        #if LOOM_PORTABLE
        masksToBounds = false
        #else
        wantsLayer = true
        layer?.masksToBounds = false
        if #available(macOS 14.0, *) {
            clipsToBounds = false
        }
        #endif
        loom.acceptsFocus = false
        loom.backgroundToken = "clear"
        addSubview(loom)
        loom.onEmit = { [weak self] name, arguments in
            guard let self, let index = LoomAttributedTextDocument.link(event: name, arguments: arguments, count: self.linkValues.count) else { return }
            self.onLink?(self.linkValues[index])
        }
    }

    #if !LOOM_PORTABLE
    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    #endif

    public func setContentFilter(_ filter: LoomHostTextContentFilter?) {
        guard loom.theme.hostTextContentFilter?.id != filter?.id else { return }
        loom.theme.hostTextContentFilter = filter
    }

    public func update(_ text: LoomCoreTextBackend.Label, width: CGFloat, lineLimit: Int) {
        update(text, width: width, lineLimit: lineLimit, alignment: alignment)
    }

    public func update(_ text: LoomCoreTextBackend.Label, width: CGFloat, lineLimit: Int, alignment: TextSystem.AttributedTextAlignment) {
        if let source, source.text == text, source.width == width, source.lineLimit == lineLimit, source.alignment == alignment { return }
        source = (text, width, lineLimit, alignment)
        let linked = text.extractingLinks()
        linkValues = linked.values
        let layout = linked.label.layout(width: max(width, CGFloat.leastNonzeroMagnitude), lineLimit: lineLimit, alignment: alignment)
        let content: Value
        if let layout {
            let generation = registry.register("text", layout.withLinks(linked.links, paletteIdentity: loom.theme.identity))
            content = LoomHostText.spans(id: "text", generation: generation, text: text.string)
        } else {
            registry.unregister("text")
            content = .list([])
        }
        loom.performPresentationUpdate {
            let size = layout?.size ?? .zero
            #if LOOM_PORTABLE
            frame.size = size
            #else
            setFrameSize(size)
            #endif
            loom.frame = layout == nil ? .zero : LoomAttributedTextDocument.frame(in: bounds)
            loom.runtime.set(LoomAttributedTextDocument.Slot.content, content)
            loom.runtime.set(LoomAttributedTextDocument.Slot.role, accessibilityRoleValue)
            loom.updateNow()
        }
    }

    public func resize(_ width: CGFloat) {
        guard let source else { return }
        update(source.text, width: width, lineLimit: source.lineLimit, alignment: source.alignment)
    }

    private var hasLinks: Bool { LoomAttributedTextDocument.hasLinks(isHandled: onLink != nil, count: linkValues.count) }

    private var accessibilityRoleValue: Value {
        LoomAttributedTextDocument.role(hasLinks: hasLinks)
    }

    private func refreshAccessibility() {
        guard loom.runtime.value(of: LoomAttributedTextDocument.Slot.role) != accessibilityRoleValue else { return }
        loom.runtime.set(LoomAttributedTextDocument.Slot.role, accessibilityRoleValue)
        if source != nil { loom.updateNow() }
    }

    #if !LOOM_PORTABLE
    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refreshFontSmoothing()
    }

    public override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        refreshFontSmoothing()
    }

    private func refreshFontSmoothing() {
        guard usesNativeFontSmoothing else { return }
        let scale = window?.loomRasterScale ?? NSScreen.main?.backingScaleFactor ?? 1
        let smoothing = LoomAttributedTextDocument.smoothing(scale: scale)
        guard loom.runtime.value(of: LoomAttributedTextDocument.Slot.smooth) != smoothing else { return }
        loom.runtime.set(LoomAttributedTextDocument.Slot.smooth, smoothing)
        if source != nil { loom.updateNow() }
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        guard hasLinks, let superview, !isHidden else { return nil }
        return loom.link(at: loom.convert(point, from: superview)) == nil ? nil : loom
    }

    public override func isAccessibilityElement() -> Bool {
        false
    }
    #endif
}
