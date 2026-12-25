import Foundation
@testable import LoomCore
import XCTest

final class TextRulesTests: XCTestCase {
    func testTextActionHandlerWalksAncestorsAndChecksIdentity() throws {
        let root = Element(node: 0, kind: .vstack, scope: .empty)
        root.updateStyle { $0.onTextAction = 7 }
        let middle = Element(node: 1, kind: .vstack, scope: .empty)
        middle.parent = root
        let leaf = Element(node: 2, kind: .text, scope: .empty)
        leaf.parent = middle
        let orphan = Element(node: 3, kind: .text, scope: .empty)

        let found = try XCTUnwrap(LoomTextActionRules.handler(of: leaf))
        XCTAssertTrue(found.owner === root)
        XCTAssertEqual(found.action, 7)
        XCTAssertNil(LoomTextActionRules.handler(of: orphan))

        XCTAssertTrue(LoomTextActionRules.isSameHit(element: leaf, index: 1, id: "a", other: (leaf, 1, "a")))
        XCTAssertFalse(LoomTextActionRules.isSameHit(element: leaf, index: 1, id: "a", other: (leaf, 2, "a")))
        XCTAssertFalse(LoomTextActionRules.isSameHit(element: leaf, index: 1, id: "a", other: (leaf, 1, "b")))
        XCTAssertFalse(LoomTextActionRules.isSameHit(element: leaf, index: 1, id: "a", other: (orphan, 1, "a")))
        XCTAssertFalse(LoomTextActionRules.isSameHit(element: nil, index: 1, id: "a", other: (nil, 1, "a")))
        XCTAssertFalse(LoomTextActionRules.isSameHit(element: leaf, index: 1, id: "a", other: nil))
    }

    func testTextActionFirstHitPrefersAreasOverRanges() throws {
        struct Item {
            let isArea: Bool
            let frame: CGRect
        }
        let items = [
            Item(isArea: false, frame: CGRect(x: 0, y: 0, width: 100, height: 20)),
            Item(isArea: true, frame: CGRect(x: 10, y: 0, width: 20, height: 20)),
            Item(isArea: true, frame: CGRect(x: 15, y: 0, width: 20, height: 20))
        ]
        let point = CGPoint(x: 18, y: 10)
        let hit = try XCTUnwrap(LoomTextActionRules.firstHit(in: items, isArea: \.isArea) { _, item in
            item.frame.contains(point) ? item.frame : nil
        })
        XCTAssertEqual(hit.index, 1)
        XCTAssertEqual(hit.frame, items[1].frame)

        let outside = CGPoint(x: 50, y: 10)
        let fallback = try XCTUnwrap(LoomTextActionRules.firstHit(in: items, isArea: \.isArea) { _, item in
            item.frame.contains(outside) ? item.frame : nil
        })
        XCTAssertEqual(fallback.index, 0)
        XCTAssertNil(LoomTextActionRules.firstHit(in: items, isArea: \.isArea) { _, item in
            item.frame.contains(CGPoint(x: 200, y: 10)) ? item.frame : nil
        })
    }

    func testTextActionArgumentsDirectInputAndHoverTransition() throws {
        let frame = CGRect(x: 4, y: 8, width: 20, height: 12)
        XCTAssertEqual(
            LoomTextActionRules.arguments(phase: "tap", id: "mention", payload: .int(42), frame: frame),
            [.string("tap"), .string("mention"), .int(42), .double(4), .double(8), .double(20), .double(12)]
        )
        XCTAssertTrue(LoomTextActionRules.isDirectInput(phase: "tap"))
        XCTAssertFalse(LoomTextActionRules.isDirectInput(phase: "enter"))
        XCTAssertFalse(LoomTextActionRules.isDirectInput(phase: "exit"))
        XCTAssertFalse(LoomTextActionRules.isDirectInput(phase: "menu"))

        XCTAssertNil(LoomTextActionRules.hoverTransition(from: nil as Int?, to: nil, isSame: { $0 == $1 }))
        XCTAssertNil(LoomTextActionRules.hoverTransition(from: 2, to: 2, isSame: { $0 == $1 }))
        let entered = try XCTUnwrap(LoomTextActionRules.hoverTransition(from: nil as Int?, to: 1, isSame: { $0 == $1 }))
        XCTAssertNil(entered.exit)
        XCTAssertEqual(entered.enter, 1)
        let switched = try XCTUnwrap(LoomTextActionRules.hoverTransition(from: 1, to: 2, isSame: { $0 == $1 }))
        XCTAssertEqual(switched.exit, 1)
        XCTAssertEqual(switched.enter, 2)
        let exited = try XCTUnwrap(LoomTextActionRules.hoverTransition(from: 2, to: nil, isSame: { $0 == $1 }))
        XCTAssertEqual(exited.exit, 2)
        XCTAssertNil(exited.enter)
    }

    func testQuoteMetricsAndStripeGeometry() {
        let frame = CGRect(x: 10, y: 20, width: 120, height: 60)
        XCTAssertEqual(TextQuoteMetrics.backgroundAlpha(code: false), 0.1)
        XCTAssertEqual(TextQuoteMetrics.backgroundAlpha(code: true), 0.25)
        XCTAssertEqual(TextQuoteMetrics.headerFillAlpha, 0.2)
        XCTAssertTrue(TextQuoteMetrics.opensHeader(link: "https://example.org", header: "Title"))
        XCTAssertFalse(TextQuoteMetrics.opensHeader(link: "https://example.org", header: ""))
        XCTAssertFalse(TextQuoteMetrics.opensHeader(link: "https://example.org", header: nil))
        XCTAssertFalse(TextQuoteMetrics.opensHeader(link: nil, header: "Title"))
        XCTAssertNil(TextQuoteMetrics.headerFrame(in: frame, hasHeader: false))
        XCTAssertEqual(TextQuoteMetrics.headerFrame(in: frame, hasHeader: true), CGRect(x: 10, y: 20, width: 120, height: TextQuoteMetrics.headerBar))
        XCTAssertEqual(TextQuoteMetrics.barFrame(in: frame), CGRect(x: 10, y: 20, width: TextQuoteMetrics.bar, height: 60))
        XCTAssertEqual(
            TextQuoteMetrics.headerOrigin(in: frame, ascent: 10, height: 14),
            CGPoint(x: 10 + TextQuoteMetrics.headerInset, y: 20 + TextQuoteMetrics.headerBaseline(ascent: 10, height: 14))
        )

        let bar = CGRect(x: 10, y: 20, width: 3, height: 60)
        let stripes = TextQuoteStripes(secondaryAlpha: TextQuoteStripes.monochromeBaseAlpha, hasTertiary: false)
        XCTAssertTrue(stripes.isMonochrome)
        XCTAssertEqual(TextQuoteStripes.radius(CGRect(x: 0, y: 0, width: 3, height: 4)), 2)
        XCTAssertEqual(TextQuoteStripes.radius(bar), TextQuoteMetrics.radius)
        XCTAssertEqual(
            stripes.parallelogram(34, in: bar),
            [CGPoint(x: 10, y: 37), CGPoint(x: 13, y: 34), CGPoint(x: 13, y: 43), CGPoint(x: 10, y: 46)]
        )
        XCTAssertEqual(stripes.shape(34, in: bar), stripes.parallelogram(34, in: bar))
    }

    func testFindTextRules() {
        XCTAssertEqual(LoomFindTextRules.clampedBudget(-5), 0)
        XCTAssertEqual(LoomFindTextRules.clampedBudget(100), 100)
        XCTAssertEqual(LoomFindTextRules.clampedBudget(2_000_000), LoomFindTextRules.hardMaximumGlyphs)

        var budget = 5
        XCTAssertTrue(LoomFindTextRules.spend(3, from: &budget))
        XCTAssertEqual(budget, 2)
        XCTAssertFalse(LoomFindTextRules.spend(3, from: &budget))
        XCTAssertEqual(budget, -1)

        XCTAssertTrue(LoomFindTextRules.isElementVisible(hidden: false, opacity: 0.1))
        XCTAssertFalse(LoomFindTextRules.isElementVisible(hidden: true, opacity: 1))
        XCTAssertFalse(LoomFindTextRules.isElementVisible(hidden: false, opacity: 0))

        XCTAssertTrue(LoomFindTextRules.isSpanHidden(isImage: true, isSpoiler: false, revealed: true, alpha: 1))
        XCTAssertTrue(LoomFindTextRules.isSpanHidden(isImage: false, isSpoiler: true, revealed: false, alpha: 1))
        XCTAssertFalse(LoomFindTextRules.isSpanHidden(isImage: false, isSpoiler: true, revealed: true, alpha: 0))
        XCTAssertTrue(LoomFindTextRules.isSpanHidden(isImage: false, isSpoiler: false, revealed: true, alpha: 0))
        XCTAssertFalse(LoomFindTextRules.isSpanHidden(isImage: false, isSpoiler: false, revealed: false, alpha: 1))

        XCTAssertTrue(LoomFindTextRules.hasNonEmptyRange(NSRange(location: 1, length: 3), inLength: 4))
        XCTAssertFalse(LoomFindTextRules.hasNonEmptyRange(NSRange(location: 1, length: 0), inLength: 4))
        XCTAssertFalse(LoomFindTextRules.hasNonEmptyRange(NSRange(location: 2, length: 3), inLength: 4))
        XCTAssertFalse(LoomFindTextRules.hasNonEmptyRange(NSRange(location: -1, length: 2), inLength: 4))

        XCTAssertTrue(LoomFindTextRules.isValidGlyphRange(start: 0, end: 1, length: 1))
        XCTAssertFalse(LoomFindTextRules.isValidGlyphRange(start: 1, end: 1, length: 2))
        XCTAssertFalse(LoomFindTextRules.isValidGlyphRange(start: 0, end: 3, length: 2))
        XCTAssertTrue(LoomFindTextRules.isObjectReplacement(0xfffc))
        XCTAssertFalse(LoomFindTextRules.isObjectReplacement(0x0041))

        XCTAssertEqual(
            LoomFindTextRules.glyphRect(left: 14, right: 6, baseline: 20, ascent: 10, descent: 3),
            CGRect(x: 6, y: 10, width: 8, height: 13)
        )
        XCTAssertEqual(
            LoomFindTextRules.glyphRect(left: 8, right: 8, baseline: 20, ascent: 10, descent: 3),
            CGRect(x: 8, y: 10, width: 0, height: 13)
        )
        XCTAssertNil(LoomFindTextRules.glyphRect(left: 8, right: 12, baseline: 20, ascent: 0, descent: 0))
        XCTAssertNil(LoomFindTextRules.glyphRect(left: .infinity, right: 12, baseline: 20, ascent: 10, descent: 3))
    }

    func testTextDropHelpers() {
        XCTAssertFalse(LoomTextDrop.hasLifted(from: .zero, to: CGPoint(x: 2, y: 1)))
        XCTAssertTrue(LoomTextDrop.hasLifted(from: .zero, to: CGPoint(x: 3, y: 0)))

        let long = "a\n" + String(repeating: "b", count: 70)
        let label = LoomTextDrop.previewLabel(long)
        XCTAssertEqual(label.count, LoomTextDrop.previewLabelLength + 1)
        XCTAssertTrue(label.hasPrefix("a b"))
        XCTAssertTrue(label.hasSuffix("\u{2026}"))
        XCTAssertEqual(LoomTextDrop.previewLabel("short"), "short")

        let area = CGRect(x: 10, y: 20, width: 100, height: 40)
        XCTAssertEqual(LoomTextDrop.autoscrollDelta(at: CGPoint(x: 50, y: 40), in: area), .zero)
        XCTAssertEqual(LoomTextDrop.autoscrollDelta(at: CGPoint(x: 12, y: 22), in: area), CGPoint(x: -10, y: -8))
        XCTAssertEqual(LoomTextDrop.autoscrollDelta(at: CGPoint(x: 108, y: 58), in: area), CGPoint(x: 10, y: 8))
    }
}
