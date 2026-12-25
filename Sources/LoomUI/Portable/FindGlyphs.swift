import Foundation
import LoomCore

struct LoomGlyphClusters {
    private let indices: [Int]
    private let end: Int
    private let ends: [Int: Int]?

    init(_ indices: [Int], in run: Range<Int>) {
        self.indices = indices
        end = run.upperBound
        let isOrdered = indices.allSatisfy(run.contains) && zip(indices, indices.dropFirst()).allSatisfy { $0 < $1 }
        ends = isOrdered ? nil : Self.ends(of: indices, in: run)
    }

    func end(ofGlyph index: Int) -> Int? {
        if let ends { return ends[indices[index]] }
        return index + 1 < indices.count ? indices[index + 1] : end
    }

    static func ends(of indices: [Int], in run: Range<Int>) -> [Int: Int] {
        let boundaries = Set(indices + [run.upperBound]).sorted()
        return Dictionary(uniqueKeysWithValues: zip(boundaries, boundaries.dropFirst()))
    }
}

struct LoomFindGlyphSource {
    struct Ink {
        let position: CGPoint
        let advance: CGFloat
        let ascent: CGFloat
        let descent: CGFloat
    }

    private static let replacement = "\u{fffc}"

    private let string: NSString
    private let excluded: IndexSet

    init(_ string: NSString, without ranges: [NSRange]) {
        self.string = string
        var excluded = IndexSet()
        for range in ranges {
            let clipped = NSIntersectionRange(range, NSRange(location: 0, length: string.length))
            if clipped.length > 0 { excluded.insert(integersIn: clipped.location..<NSMaxRange(clipped)) }
        }
        self.excluded = excluded
    }

    func glyph(from start: Int, to end: Int?, ink: Ink, origin: CGPoint, line: Int) -> LoomFindGlyph? {
        guard let end, LoomFindTextRules.isValidGlyphRange(start: start, end: end, length: string.length), excluded.isEmpty || !excluded.intersects(integersIn: start..<end) else { return nil }
        let range = NSRange(location: start, length: end - start)
        let isReplacement = range.length == 1 ? LoomFindTextRules.isObjectReplacement(string.character(at: start)) : string.range(of: Self.replacement, range: range).location != NSNotFound
        guard !isReplacement,
              let rect = LoomFindTextRules.glyphRect(left: origin.x + ink.position.x, right: origin.x + ink.position.x + ink.advance,
                                                     baseline: origin.y - ink.position.y, ascent: ink.ascent, descent: ink.descent) else { return nil }
        return LoomFindGlyph(range: range, rect: rect, line: line)
    }
}
