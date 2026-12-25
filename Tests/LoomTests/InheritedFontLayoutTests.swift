import Foundation
import LoomCompiler
import LoomCore
import XCTest

final class InheritedFontLayoutTests: XCTestCase {
    private final class Measurer: TextMeasurer {
        func measureText(_ element: Element, maxWidth: CGFloat) -> CGSize { .zero }
        func imageSize(_ element: Element) -> CGSize { .zero }
        func measureControl(_ element: Element, maxWidth: CGFloat) -> CGSize? {
            guard element.kind == .segments else { return nil }
            return CGSize(width: (element.effectiveFont.size ?? 10) * 10, height: 40)
        }
    }

    func testSegmentsAreMeasuredAgainWhenTheFontAroundThemChanges() throws {
        let document = try LoomCompiler.compile("""
        state large = false
        VStack { HStack { Segments(titles: ["One", "Two"], selected: 0) } }.font(size: large ? 20 : 12)
        """)
        let session = LoomLayoutSession(document: document, measurer: Measurer())
        func width() -> CGFloat? {
            var found: CGFloat?
            session.layout(in: CGSize(width: 400, height: 100)).forEachDescendant { if $0.kind == .segments { found = $0.frame.width } }
            return found
        }
        XCTAssertEqual(width(), 120)
        session.runtime.set("large", .bool(true))
        XCTAssertEqual(width(), 200)
    }

    func testLoopChildrenAreMeasuredAgainWhenLoopFontChangesDuringListAppend() throws {
        let document = try LoomCompiler.compile("""
        state items = [1]
        state large = false
        component Rows() {
            for item in items key item { Segments(titles: ["One", "Two"], selected: 0) }
        }
        VStack {
            Rows().font(size: large ? 20 : 12)
            Button("Grow") {
                items.append(2)
                large = true
            }.id("grow")
        }
        """)
        let session = LoomLayoutSession(document: document, measurer: Measurer())
        func widths() -> [CGFloat] {
            var found: [CGFloat] = []
            session.layout(in: CGSize(width: 400, height: 200)).forEachDescendant { if $0.kind == .segments { found.append($0.frame.width) } }
            return found
        }
        XCTAssertEqual(widths(), [120])
        var button: Element?
        session.runtime.root.forEachDescendant { if $0.style.id == "grow" { button = $0 } }
        let target = try XCTUnwrap(button)
        session.runtime.perform(action: try XCTUnwrap(target.style.onTap), on: target)
        XCTAssertEqual(widths(), [200, 200])
    }
}
