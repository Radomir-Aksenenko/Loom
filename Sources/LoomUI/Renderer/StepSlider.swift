import Foundation
import LoomCore

final class StepThumb {
    public let element: Element
    var state = LoomStepSliderState()
    var waiting: (index: Int, cancel: () -> Void)?
    var lens = ThumbLens()

    init(_ element: Element) { self.element = element }

    func stopWaiting(droppingCommit: Bool = true) {
        waiting?.cancel()
        waiting = nil
        if droppingCommit { state.dropCommit() }
    }
}

extension Screen {
    private func stepThumb(_ e: Element) -> StepThumb {
        if let thumb = painter.stepThumbs[ObjectIdentifier(e)] { return thumb }
        let thumb = StepThumb(e)
        _ = thumb.state.show(currentValue(e.style), count: e.style.stepCount, changed: false, at: clock.now)
        painter.stepThumbs[ObjectIdentifier(e)] = thumb
        return thumb
    }

    func shownStep(_ e: Element) -> Int {
        let value = painter.stepThumbs[ObjectIdentifier(e)].map { Double($0.state.target) } ?? currentValue(e.style)
        return LoomStepSliderGeometry.index(of: value, count: e.style.stepCount)
    }

    func slideStep(_ e: Element, to local: CGPoint) {
        let thumb = stepThumb(e), track = painter.track(e)
        if thumb.state.drag(toX: local.x, in: track) { return moveLens(thumb) }
        guard let from = thumb.state.press(at: local, in: track, lifts: painter.glass.enabled, reduceMotion: reducesMotion, time: clock.now) else { return }
        thumb.stopWaiting()
        moveLens(thumb, from: from)
    }

    private func moveLens(_ thumb: StepThumb, from position: CGFloat? = nil) {
        switch thumb.state.lens(installed: thumb.lens.isInstalled, reduceMotion: reducesMotion, enabled: painter.glass.enabled) {
        case .unchanged: break
        case .remove: thumb.lens = ThumbLens()
        case .update:
            let track = painter.track(thumb.element)
            thumb.lens.aim(thumb.state.lensPose(in: track, from: position.map(track.thumbRect)), LoomStepSliderMotion.fade, animated: position != nil, at: clock.now)
        }
    }

    func releaseStep(_ e: Element) {
        guard !e.style.disabled, !isBusy(e) else {
            painter.stepThumbs.removeValue(forKey: ObjectIdentifier(e))?.stopWaiting()
            return
        }
        guard let thumb = painter.stepThumbs[ObjectIdentifier(e)], let release = thumb.state.release(reduceMotion: reducesMotion, time: clock.now) else { return }
        moveLens(thumb, from: release.from)
        guard release.changes else { return }
        thumb.waiting = (release.index, clock.schedule(LoomStepSliderMotion.applyDelay) { [weak self, weak thumb] in
            if let self, let thumb { self.report(thumb) }
        })
    }

    private func report(_ thumb: StepThumb) {
        guard let index = thumb.waiting?.index else { return }
        thumb.stopWaiting(droppingCommit: false)
        guard !thumb.element.style.disabled, LoomLazyAnchor.isAttached(thumb.element, in: runtime) else { return }
        thumb.state.report(index)
        change(thumb.element, .int(index))
    }

    public func reportSteps() {
        for thumb in painter.stepThumbs.values { report(thumb) }
        for child in nestedScreens { child.reportSteps() }
    }

    func chooseStep(_ step: Double, in e: Element) {
        let thumb = stepThumb(e)
        guard let next = thumb.state.step(to: step) else { return }
        thumb.stopWaiting()
        moveLens(thumb)
        if next.changes { change(e, .int(next.index)) } else { loom_host_redraw() }
    }

    func followSteps(dragged: Element?, at time: Double) {
        for (id, thumb) in painter.stepThumbs {
            let e = thumb.element
            _ = thumb.state.show(currentValue(e.style), count: e.style.stepCount, changed: false, at: time)
            if thumb.lens.isInstalled { moveLens(thumb) }
            let rests = thumb.state.tracking || thumb.waiting == nil && thumb.state.heldUntil == nil && thumb.state.settle(at: time) == nil && thumb.lens.look(at: time) == nil
            if rests && e !== dragged || e.style.disabled || !LoomLazyAnchor.isAttached(e, in: runtime) {
                thumb.stopWaiting()
                painter.stepThumbs[id] = nil
            }
        }
    }
}

extension Painter {
    private func markers(_ e: Element) -> [TextBlock] {
        LoomStepOption.markers(e.style.markers).map { type.line("A", palette.face(FontSpec(size: $0)), Ink(0, 0, 0)) }
    }

    private func track(_ e: Element, _ markers: [TextBlock]) -> LoomStepSliderGeometry {
        let s = e.style
        return LoomStepSliderGeometry(size: e.frame.size, count: s.stepCount, insets: s.logicalPadding, titled: s.stepsTitled, markerWidths: markers.map(\.size.width), scale: CGFloat(scale))
    }

    func track(_ e: Element) -> LoomStepSliderGeometry { track(e, markers(e)) }

    func steps(_ e: Element, _ canvas: Canvas) {
        let s = e.style, markers = markers(e), track = track(e, markers)
        guard track.count > 0 else { return }
        let width = e.frame.width, mirrored = s.flipsForRightToLeft
        var c = canvas
        if mirrored { c.t = Affine.scale(-1, 1).then(.translation(Double(width), 0)).then(canvas.t) }
        func place(_ r: CGRect) -> CGRect { mirrored ? CGRect(x: width - r.maxX, y: r.minY, width: r.width, height: r.height) : r }
        func write(_ block: TextBlock, _ frame: CGRect, _ ink: Ink, on c: Canvas) {
            let r = place(frame)
            c.text(block, x: Double(r.minX), y: Double(r.minY), width: Double(r.width), align: .start, tint: ink)
        }
        func upright(_ draw: (Canvas) -> Void) {
            let area = c.t.area(CGRect(origin: .zero, size: e.frame.size))
            guard c.t.isMirrored, c.turned(area, { canvas, _ in draw(canvas) }) else { return draw(c) }
        }
        let thumb = stepThumbs[ObjectIdentifier(e)]?.state
        if thumb?.settle(at: time) != nil { again(1.0 / 60) }
        if let end = thumb?.heldUntil { again(max(0, end - time)) }
        let position = thumb?.position(at: time) ?? CGFloat(LoomStepSliderGeometry.index(of: s.value, count: s.stepCount))
        let knob = track.thumbRect(at: position), line = track.lineRect, marks = track.marks
        let on = palette.ink(s.tint, "accent"), off = palette.ink(s.offTint, "secondary"), card = palette.ink(.token("card"), "card")
        c.fill(place(CGRect(x: line.minX, y: line.minY, width: knob.midX - line.minX, height: line.height)), on)
        c.fill(place(CGRect(x: knob.midX, y: line.minY, width: line.maxX - knob.midX, height: line.height)), off)
        for step in marks { c.fill(place(track.squareRect(step)), card) }
        for step in marks {
            c.fill(place(track.dotRect(step)), Radii(Double(LoomStepSliderGeometry.dot) / 2), LoomStepSliderGeometry.isPassed(step, at: position) ? on : off)
        }
        upright { c in
            let text = palette.ink(.token("text"), "text")
            for (index, block) in markers.enumerated() { write(block, track.markerRect(index, size: block.size), text, on: c) }
            let options = s.stepsTitled ? LoomStepOption.read(s.steps) : []
            let labels = LoomStepSliderLabels(titles: options.count, options: options, in: track)
            guard labels.titles != .none else { return }
            let face = palette.face(FontSpec(size: 12)), secondary = palette.ink(.token("secondary"), "secondary")
            let blocks = labels.steps.map { type.line(options[$0].title, face, Ink(0, 0, 0)) }
            let placed = labels.frames(in: track, titles: blocks.map(\.size), pictures: labels.pictures.map(images.size))
            for (name, frame) in zip(labels.pictures, placed.pictures) where !frame.isEmpty {
                image(e, self.face(e, name), c, place(frame), Radii())
            }
            for (block, frame) in zip(blocks, placed.titles) { write(block, frame, secondary, on: c) }
        }
        func drawThumb(_ c: Canvas) { c.fill(place(knob), Radii(10), Ink(1, 1, 1), border: 0.5, borderInk: palette.ink(.token("separator"), "separator")) }
        guard let lens = stepThumbs[ObjectIdentifier(e)]?.lens.look(at: time) else { return drawThumb(c) }
        drawThumb(c.opaque(c.alpha * lens.thumb))
        if !drawsLens(lens, of: e, c, at: place(lens.glass.frame)) { drawThumb(c) }
    }
}
