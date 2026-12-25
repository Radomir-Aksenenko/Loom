import Foundation

public enum LoomFindTextRules {
    public static let defaultMaximumGlyphs = 262_144
    public static let hardMaximumGlyphs = 1_048_576
    public static let objectReplacement: UInt16 = 0xfffc

    @inlinable
    public static func clampedBudget(_ requested: Int) -> Int {
        min(max(0, requested), hardMaximumGlyphs)
    }

    @inlinable
    public static func spend(_ count: Int, from budget: inout Int) -> Bool {
        budget = count <= budget ? budget - count : -1
        return budget >= 0
    }

    @inlinable
    public static func isElementVisible(hidden: Bool, opacity: CGFloat) -> Bool {
        !hidden && opacity > 0
    }

    @inlinable
    public static func isSpanHidden(isImage: Bool, isSpoiler: Bool, revealed: Bool, alpha: Double) -> Bool {
        isImage || (isSpoiler ? !revealed : alpha <= 0)
    }

    @inlinable
    public static func hasNonEmptyRange(_ range: NSRange, inLength length: Int) -> Bool {
        range.location >= 0 && range.length > 0 && range.location <= length && range.length <= length - range.location
    }

    @inlinable
    public static func isValidGlyphRange(start: Int, end: Int, length: Int) -> Bool {
        start >= 0 && end > start && end <= length
    }

    @inlinable
    public static func isObjectReplacement(_ unit: UInt16) -> Bool {
        unit == objectReplacement
    }

    @inlinable
    public static func glyphRect(
        left: CGFloat,
        right: CGFloat,
        baseline: CGFloat,
        ascent: CGFloat,
        descent: CGFloat
    ) -> CGRect? {
        let minX = min(left, right)
        let maxX = max(left, right)
        let rect = CGRect(x: minX, y: baseline - ascent, width: maxX - minX, height: ascent + descent)
        guard rect.minX.isFinite, rect.minY.isFinite, rect.width.isFinite, rect.height.isFinite, rect.height > 0 else { return nil }
        return rect
    }
}
