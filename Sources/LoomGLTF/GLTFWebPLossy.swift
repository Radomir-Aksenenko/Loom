private struct BoolReader {
    private let bytes: [UInt8]
    private let end: Int
    private var cursor: Int
    private var value: UInt64 = 0
    private var range: UInt64 = 254
    private var bits = -8
    private(set) var isOverrun = false

    init(_ bytes: [UInt8], _ chunk: Range<Int>) {
        self.bytes = bytes
        cursor = chunk.lowerBound
        end = chunk.upperBound
    }

    @inline(never)
    private mutating func fill() {
        let c = cursor
        if c &+ 6 <= end {
            let word = UInt64(bytes[c]) << 40
                | UInt64(bytes[c &+ 1]) << 32
                | UInt64(bytes[c &+ 2]) << 24
                | UInt64(bytes[c &+ 3]) << 16
                | UInt64(bytes[c &+ 4]) << 8
                | UInt64(bytes[c &+ 5])
            value |= word << UInt64(8 &- bits)
            cursor = c &+ 6
            bits &+= 48
        } else if c < end {
            let left = end &- c
            var v = value
            var b = bits
            var idx = c
            for _ in 0..<left {
                v |= UInt64(bytes[idx]) << UInt64(48 &- b)
                idx &+= 1
                b &+= 8
            }
            value = v
            cursor = idx
            bits = b
        } else {
            bits &+= 8
            isOverrun = true
        }
    }

    @inline(__always)
    mutating func bit(_ probability: UInt8) -> Bool {
        if bits < 0 { fill() }
        let split = (range &* UInt64(probability)) >> 8
        let big = (split &+ 1) << 56
        let isSet = value >= big
        if isSet {
            value &-= big
            range &-= split
        } else {
            range = split &+ 1
        }
        if range < 128 {
            let shift = range.leadingZeroBitCount &- 56
            range <<= UInt64(shift)
            value <<= UInt64(shift)
            bits &-= shift
        }
        range &-= 1
        return isSet
    }

    @inline(__always)
    mutating func one(_ probability: UInt8) -> Int { bit(probability) ? 1 : 0 }

    mutating func number(_ count: Int) -> Int {
        var total = 0
        for _ in 0..<count { total = total << 1 | one(128) }
        return total
    }

    mutating func signed(_ count: Int) -> Int {
        let size = number(count)
        return bit(128) ? -size : size
    }

    mutating func optional(_ count: Int) -> Int { bit(128) ? signed(count) : 0 }
}

private struct Plane {
    var pixels: [UInt8]
    private var lines = [Line](repeating: .zero, count: 8)
    let stride: Int
    let origin: Int

    init(width: Int, height: Int) {
        stride = width + 8
        origin = stride + 1
        pixels = [UInt8](repeating: 127, count: stride * (height + 1))
        for row in 1...height { pixels[row * stride] = 129 }
    }

    mutating func predict(_ start: Int, size: Int, mode: Int, hasTop: Bool, hasLeft: Bool) {
        let corner = Int(pixels[start - stride - 1])
        var level: UInt8 = 128
        if mode == 0, hasTop || hasLeft {
            var sum = 0
            for index in 0..<size {
                if hasTop { sum += Int(pixels[start - stride + index]) }
                if hasLeft { sum += Int(pixels[start + index * stride - 1]) }
            }
            let count = hasTop && hasLeft ? size * 2 : size
            level = UInt8((sum + count / 2) / count)
        }
        for column in Swift.stride(from: 0, to: size, by: 8) {
            let top: SIMD8<UInt8> = self.row(start - stride + column)
            let change = SIMD8<Int16>(truncatingIfNeeded: top) &- Int16(corner)
            var line = start
            for _ in 0..<size {
                let left = pixels[line - 1]
                switch mode {
                case 0: put(SIMD8(repeating: level), line + column)
                case 1: put(Self.byte(change &+ Int16(left)), line + column)
                case 2: put(top, line + column)
                default: put(SIMD8(repeating: left), line + column)
                }
                line += stride
            }
        }
    }

    @inline(__always)
    private static func avg2(_ a: Int, _ b: Int) -> UInt8 { UInt8(truncatingIfNeeded: (a &+ b &+ 1) >> 1) }

    @inline(__always)
    private static func avg3(_ a: Int, _ b: Int, _ c: Int) -> UInt8 { UInt8(truncatingIfNeeded: (a &+ 2 &* b &+ c &+ 2) >> 2) }

    mutating func predictBlock(_ start: Int, mode: Int, topRight: Int, topRightStep: Int) {
        let s = stride
        let topBase = start &- s
        let r0 = start, r1 = start &+ s, r2 = r1 &+ s, r3 = r2 &+ s
        precondition(topBase >= 1 && r3 &+ 3 < pixels.count && topRight >= 0 && topRight &+ topRightStep &* 3 < pixels.count)
        let l0 = Int(pixels[r0 &- 1]), l1 = Int(pixels[r1 &- 1]), l2 = Int(pixels[r2 &- 1]), l3 = Int(pixels[r3 &- 1])
        let t0 = Int(pixels[topBase]), t1 = Int(pixels[topBase &+ 1]), t2 = Int(pixels[topBase &+ 2]), t3 = Int(pixels[topBase &+ 3])
        @inline(__always)
        func putRow(_ p: Int, _ a: UInt8, _ b: UInt8, _ c: UInt8, _ d: UInt8) {
            pixels[p] = a; pixels[p &+ 1] = b; pixels[p &+ 2] = c; pixels[p &+ 3] = d
        }
        switch mode {
        case 0:
            let v = UInt8((l0 &+ l1 &+ l2 &+ l3 &+ t0 &+ t1 &+ t2 &+ t3 &+ 4) >> 3)
            putRow(r0, v, v, v, v); putRow(r1, v, v, v, v); putRow(r2, v, v, v, v); putRow(r3, v, v, v, v)
        case 1:
            let c = Int(pixels[topBase &- 1])
            let d0 = t0 &- c, d1 = t1 &- c, d2 = t2 &- c, d3 = t3 &- c
            putRow(r0, UInt8(clamping: l0 &+ d0), UInt8(clamping: l0 &+ d1), UInt8(clamping: l0 &+ d2), UInt8(clamping: l0 &+ d3))
            putRow(r1, UInt8(clamping: l1 &+ d0), UInt8(clamping: l1 &+ d1), UInt8(clamping: l1 &+ d2), UInt8(clamping: l1 &+ d3))
            putRow(r2, UInt8(clamping: l2 &+ d0), UInt8(clamping: l2 &+ d1), UInt8(clamping: l2 &+ d2), UInt8(clamping: l2 &+ d3))
            putRow(r3, UInt8(clamping: l3 &+ d0), UInt8(clamping: l3 &+ d1), UInt8(clamping: l3 &+ d2), UInt8(clamping: l3 &+ d3))
        case 2:
            let c = Int(pixels[topBase &- 1])
            let tr0 = Int(pixels[topRight])
            let a = Self.avg3(c, t0, t1), b = Self.avg3(t0, t1, t2), d = Self.avg3(t1, t2, t3), e = Self.avg3(t2, t3, tr0)
            putRow(r0, a, b, d, e); putRow(r1, a, b, d, e); putRow(r2, a, b, d, e); putRow(r3, a, b, d, e)
        case 3:
            let c = Int(pixels[topBase &- 1])
            let a = Self.avg3(l1, l0, c), b = Self.avg3(l2, l1, l0), d = Self.avg3(l3, l2, l1), e = Self.avg3(l3, l3, l2)
            putRow(r0, a, a, a, a); putRow(r1, b, b, b, b); putRow(r2, d, d, d, d); putRow(r3, e, e, e, e)
        case 4:
            let c = Int(pixels[topBase &- 1])
            let a = Self.avg3(l3, l2, l1), b = Self.avg3(l2, l1, l0), d = Self.avg3(l1, l0, c), e = Self.avg3(l0, c, t0)
            let f = Self.avg3(c, t0, t1), g = Self.avg3(t0, t1, t2), h = Self.avg3(t1, t2, t3)
            putRow(r0, e, f, g, h); putRow(r1, d, e, f, g); putRow(r2, b, d, e, f); putRow(r3, a, b, d, e)
        case 5:
            let c = Int(pixels[topBase &- 1])
            let a = Self.avg2(c, t0), b = Self.avg2(t0, t1), d = Self.avg2(t1, t2), e = Self.avg2(t2, t3)
            let f = Self.avg3(l0, c, t0), g = Self.avg3(c, t0, t1), h = Self.avg3(t0, t1, t2), i = Self.avg3(t1, t2, t3)
            let j = Self.avg3(l1, l0, c), k = Self.avg3(l2, l1, l0)
            putRow(r0, a, b, d, e); putRow(r1, f, g, h, i); putRow(r2, j, a, b, d); putRow(r3, k, f, g, h)
        case 6:
            let tr0 = Int(pixels[topRight]), tr1 = Int(pixels[topRight &+ topRightStep]), tr2 = Int(pixels[topRight &+ topRightStep &* 2]), tr3 = Int(pixels[topRight &+ topRightStep &* 3])
            let a = Self.avg3(t0, t1, t2), b = Self.avg3(t1, t2, t3), d = Self.avg3(t2, t3, tr0), e = Self.avg3(t3, tr0, tr1)
            let f = Self.avg3(tr0, tr1, tr2), g = Self.avg3(tr1, tr2, tr3), h = Self.avg3(tr2, tr3, tr3)
            putRow(r0, a, b, d, e); putRow(r1, b, d, e, f); putRow(r2, d, e, f, g); putRow(r3, e, f, g, h)
        case 7:
            let tr0 = Int(pixels[topRight]), tr1 = Int(pixels[topRight &+ topRightStep]), tr2 = Int(pixels[topRight &+ topRightStep &* 2]), tr3 = Int(pixels[topRight &+ topRightStep &* 3])
            putRow(r0, Self.avg2(t0, t1), Self.avg2(t1, t2), Self.avg2(t2, t3), Self.avg2(t3, tr0))
            putRow(r1, Self.avg3(t0, t1, t2), Self.avg3(t1, t2, t3), Self.avg3(t2, t3, tr0), Self.avg3(t3, tr0, tr1))
            putRow(r2, Self.avg2(t1, t2), Self.avg2(t2, t3), Self.avg2(t3, tr0), Self.avg3(tr0, tr1, tr2))
            putRow(r3, Self.avg3(t1, t2, t3), Self.avg3(t2, t3, tr0), Self.avg3(t3, tr0, tr1), Self.avg3(tr1, tr2, tr3))
        case 8:
            let c = Int(pixels[topBase &- 1])
            let a = Self.avg2(l0, c), b = Self.avg2(l1, l0), d = Self.avg2(l2, l1), e = Self.avg2(l3, l2)
            let f = Self.avg3(l0, c, t0), g = Self.avg3(c, t0, t1), h = Self.avg3(t0, t1, t2)
            let i = Self.avg3(l1, l0, c), j = Self.avg3(l2, l1, l0), k = Self.avg3(l3, l2, l1)
            putRow(r0, a, f, g, h); putRow(r1, b, i, a, f); putRow(r2, d, j, b, i); putRow(r3, e, k, d, j)
        default:
            let e = UInt8(truncatingIfNeeded: l3)
            putRow(r0, Self.avg2(l1, l0), Self.avg3(l2, l1, l0), Self.avg2(l2, l1), Self.avg3(l3, l2, l1))
            putRow(r1, Self.avg2(l2, l1), Self.avg3(l3, l2, l1), Self.avg2(l3, l2), Self.avg3(l3, l3, l2))
            putRow(r2, Self.avg2(l3, l2), Self.avg3(l3, l3, l2), e, e)
            putRow(r3, e, e, e, e)
        }
    }

    @inline(__always)
    private static func rotate(_ first: Int, _ second: Int, _ third: Int, _ fourth: Int) -> SIMD4<Int> {
        let sum = first &+ third
        let difference = first &- third
        let low = (second &* 35468) >> 16 &- ((fourth &* 20091) >> 16 &+ fourth)
        let high = (second &* 20091) >> 16 &+ second &+ (fourth &* 35468) >> 16
        return SIMD4(sum &+ high, difference &+ low, difference &- low, sum &- high)
    }

    mutating func add(_ values: [Int16], _ offset: Int, at start: Int) {
        precondition(offset >= 0 && offset &+ 15 < values.count)
        let s = stride
        precondition(start >= 0 && start &+ s &* 3 &+ 3 < pixels.count)
        let first = Self.rotate(Int(values[offset]), Int(values[offset &+ 4]), Int(values[offset &+ 8]), Int(values[offset &+ 12]))
        let second = Self.rotate(Int(values[offset &+ 1]), Int(values[offset &+ 5]), Int(values[offset &+ 9]), Int(values[offset &+ 13]))
        let third = Self.rotate(Int(values[offset &+ 2]), Int(values[offset &+ 6]), Int(values[offset &+ 10]), Int(values[offset &+ 14]))
        let fourth = Self.rotate(Int(values[offset &+ 3]), Int(values[offset &+ 7]), Int(values[offset &+ 11]), Int(values[offset &+ 15]))
        var target = start
        for row in 0..<4 {
            let line = Self.rotate(first[row] &+ 4, second[row], third[row], fourth[row])
            pixels[target] = UInt8(clamping: Int(pixels[target]) &+ line[0] >> 3)
            pixels[target &+ 1] = UInt8(clamping: Int(pixels[target &+ 1]) &+ line[1] >> 3)
            pixels[target &+ 2] = UInt8(clamping: Int(pixels[target &+ 2]) &+ line[2] >> 3)
            pixels[target &+ 3] = UInt8(clamping: Int(pixels[target &+ 3]) &+ line[3] >> 3)
            target &+= s
        }
    }

    mutating func filter(_ start: Int, across step: Int, along next: Int, count: Int, limit: Int, inner: Int, sharp: Int, isEdge: Bool) {
        var first = 0
        while first < count {
            let corner = start + first * next - 4 * step
            load(corner)
            let across = (lines[0], lines[1], lines[2], lines[3], lines[4], lines[5], lines[6], lines[7])
            var changed = step == 1 ? Self.turned(across) : across
            if Self.soften(&changed, limit: Int16(limit), inner: Int16(inner), sharp: Int16(sharp), isEdge: isEdge) {
                if step == 1 { changed = Self.turned(changed) }
                (lines[0], lines[1], lines[2], lines[3], lines[4], lines[5], lines[6], lines[7]) = changed
                store(corner, step == 1 ? 0..<8 : isEdge ? 1..<7 : 2..<6)
            }
            first += 8
        }
    }

    @inline(never)
    private mutating func load(_ corner: Int) {
        for index in 0..<8 { lines[index] = row(corner &+ index &* stride) }
    }

    @inline(never)
    private mutating func store(_ corner: Int, _ range: Range<Int>) {
        for index in range { put(lines[index], corner &+ index &* stride) }
    }

    private typealias Line = SIMD8<Int16>
    private typealias Block = (Line, Line, Line, Line, Line, Line, Line, Line)

    @inline(__always)
    private static func turned(_ v: Block) -> Block {
        @inline(__always)
        func line(_ x: Int) -> Line { Line(v.0[x], v.1[x], v.2[x], v.3[x], v.4[x], v.5[x], v.6[x], v.7[x]) }
        return (line(0), line(1), line(2), line(3), line(4), line(5), line(6), line(7))
    }

    @inline(__always)
    private static func soften(_ lines: inout Block, limit: Int16, inner: Int16, sharp: Int16, isEdge: Bool) -> Bool {
        let (p3, p2, p1, p0, q0, q1, q2, q3) = lines
        var isSoft = isBelow(size(p0 &- q0) &* 4 &+ size(p1 &- q1), 2 * limit + 2), isSharp = ~Line.zero
        if inner > 0 {
            let left = size(p1 &- p0), right = size(q1 &- q0)
            isSoft &= isBelow(left, inner + 1) & isBelow(right, inner + 1)
            isSoft &= isBelow(size(p2 &- p1), inner + 1) & isBelow(size(q2 &- q1), inner + 1)
            isSoft &= isBelow(size(p3 &- p2), inner + 1) & isBelow(size(q3 &- q2), inner + 1)
            isSharp = ~(isBelow(left, sharp + 1) & isBelow(right, sharp + 1))
        }
        guard isSoft[0] | isSoft[1] | isSoft[2] | isSoft[3] | isSoft[4] | isSoft[5] | isSoft[6] | isSoft[7] != 0 else { return false }
        let across = limited(p1 &- q1), change = (q0 &- p0) &* 3 &+ (isEdge ? across : across & isSharp), isEven = isSoft & ~isSharp
        let after = limited(change &+ 4) &>> 3, before = limited(change &+ 3) &>> 3
        if isEdge {
            let base = limited(change), isUneven = isSoft & isSharp
            let near = (base &* 27 &+ 63) &>> 7 & isEven, middle = (base &* 18 &+ 63) &>> 7 & isEven, far = (base &* 9 &+ 63) &>> 7 & isEven
            lines = (p3, byte(p2 &+ far), byte(p1 &+ middle), byte(p0 &+ (before & isUneven | near)),
                     byte(q0 &- (after & isUneven | near)), byte(q1 &- middle), byte(q2 &- far), q3)
        } else {
            let outer = (after &+ 1) &>> 1 & isEven
            lines = (p3, p2, byte(p1 &+ outer), byte(p0 &+ (before & isSoft)), byte(q0 &- (after & isSoft)), byte(q1 &- outer), q2, q3)
        }
        return true
    }

    @inline(__always)
    private func row<Scalar: FixedWidthInteger & SIMDScalar>(_ start: Int) -> SIMD8<Scalar> {
        precondition(start >= 0 && start < pixels.count - 7)
        let last = Scalar(truncatingIfNeeded: pixels[start &+ 7])
        @inline(__always)
        func value(_ index: Int) -> Scalar { Scalar(truncatingIfNeeded: pixels[start &+ index]) }
        return SIMD8(value(0), value(1), value(2), value(3), value(4), value(5), value(6), last)
    }

    @inline(__always)
    private mutating func put<Scalar: FixedWidthInteger & SIMDScalar>(_ line: SIMD8<Scalar>, _ start: Int) {
        precondition(start >= 0 && start < pixels.count - 7)
        let start = start & Int.max, bytes = SIMD8<UInt8>(truncatingIfNeeded: line)
        @inline(__always)
        func set(_ index: Int) { pixels[start &+ index] = bytes[index] }
        set(7)
        set(6)
        set(5)
        set(4)
        set(3)
        set(2)
        set(1)
        set(0)
    }

    @inline(__always)
    private static func byte(_ line: Line) -> Line { limited(line &- 128) &+ 128 }

    @inline(__always)
    private static func size(_ line: Line) -> Line { (line ^ (line &>> 15)) &- (line &>> 15) }

    @inline(__always)
    private static func isBelow(_ line: Line, _ bound: Int16) -> Line { (line &- bound) &>> 15 }

    @inline(__always)
    private static func limited(_ line: Line) -> Line {
        let over = 127 &- line, low = line &+ (over & (over &>> 15)), under = low &+ 128
        return low &- (under & (under &>> 15))
    }
}

struct GLTFWebPLossy {
    private struct Steps {
        var luma = (dc: 0, ac: 0)
        var average = (dc: 0, ac: 0)
        var chroma = (dc: 0, ac: 0)
    }

    private struct Strength {
        var limit = 0
        var inner = 0
        var sharp = 0
    }

    private static let bandsBits: UInt64 = 0x7666_6666_6546_3210
    private static let zigzagBits: UInt64 = 0xFEB7_ADC9_6325_8410

    @inline(__always)
    private static func band(_ index: Int) -> Int { index == 16 ? 0 : Int((bandsBits >> UInt64(index &* 4)) & 15) }

    @inline(__always)
    private static func zigzag(_ index: Int) -> Int { Int((zigzagBits >> UInt64(index &* 4)) & 15) }


    let width: Int
    let height: Int
    private let columns: Int
    private let rows: Int
    private var header: BoolReader
    private var tokens: [BoolReader] = []
    private var steps: [Steps] = []
    private var strengths: [Strength] = []
    private var isSimpleFilter = false
    private var segmentOdds: [UInt8]?
    private var skipOdds: UInt8?
    private var odds = GLTFWebPTables.coefficients
    private var luma = Plane(width: 0, height: 1)
    private var blue = Plane(width: 0, height: 1)
    private var red = Plane(width: 0, height: 1)
    private var values = [Int16](repeating: 0, count: 400)

    init?(_ bytes: [UInt8], _ chunk: Range<Int>, maxSourcePixels: Int) {
        let start = chunk.lowerBound
        guard chunk.count >= 10 else { return nil }
        let tag = GLTFWebP.number(bytes, start, 3)
        guard tag & 1 == 0, tag >> 1 & 7 <= 3, tag >> 4 & 1 == 1, GLTFWebP.number(bytes, start + 3, 3) == 0x2A019D else { return nil }
        width = GLTFWebP.number(bytes, start + 6, 2) & 0x3FFF
        height = GLTFWebP.number(bytes, start + 8, 2) & 0x3FFF
        let body = start + 10
        guard width > 0, height > 0, width * height <= maxSourcePixels, tag >> 5 <= chunk.upperBound - body else { return nil }
        columns = (width + 15) / 16
        rows = (height + 15) / 16
        header = BoolReader(bytes, body..<(body + tag >> 5))
        guard readHeader(bytes, (body + tag >> 5)..<chunk.upperBound) else { return nil }
    }

    private mutating func readHeader(_ bytes: [UInt8], _ rest: Range<Int>) -> Bool {
        _ = header.number(2)
        var isAbsolute = false
        var quantizers = [0, 0, 0, 0]
        var levels = [0, 0, 0, 0]
        if header.bit(128) {
            let hasMap = header.bit(128)
            isAbsolute = true
            if header.bit(128) {
                isAbsolute = header.bit(128)
                for index in 0..<4 { quantizers[index] = header.optional(7) }
                for index in 0..<4 { levels[index] = header.optional(6) }
            }
            if hasMap {
                var found: [UInt8] = []
                for _ in 0..<3 { found.append(header.bit(128) ? UInt8(header.number(8)) : 255) }
                segmentOdds = found
            }
        }
        isSimpleFilter = header.bit(128)
        let level = header.number(6)
        let sharpness = header.number(3)
        var keyChange = 0
        var blockChange = 0
        if header.bit(128), header.bit(128) {
            for index in 0..<8 {
                let change = header.optional(6)
                if index == 0 { keyChange = change }
                if index == 4 { blockChange = change }
            }
        }
        let count = 1 << header.number(2)
        var cursor = rest.lowerBound + 3 * (count - 1)
        guard cursor < rest.upperBound else { return false }
        for index in 0..<count {
            var size = rest.upperBound - cursor
            if index < count - 1 { size = min(size, GLTFWebP.number(bytes, rest.lowerBound + index * 3, 3)) }
            tokens.append(BoolReader(bytes, cursor..<(cursor + size)))
            cursor += size
        }
        let base = header.number(7)
        let changes = (0..<5).map { _ in header.optional(4) }
        for index in 0..<4 {
            let quantizer = isAbsolute ? quantizers[index] : base + quantizers[index]
            func dc(_ change: Int, _ top: Int = 127) -> Int { GLTFWebPTables.dcSteps[min(top, max(0, quantizer + change))] }
            func ac(_ change: Int) -> Int { GLTFWebPTables.acSteps[min(127, max(0, quantizer + change))] }
            steps.append(Steps(luma: (dc(changes[0]), ac(0)), average: (dc(changes[1]) * 2, max(8, ac(changes[2]) * 155 / 100)),
                               chroma: (dc(changes[3], 117), ac(changes[4]))))
            for isDetailed in [false, true] {
                let total = min(63, max(0, (isAbsolute ? levels[index] : level + levels[index]) + keyChange + (isDetailed ? blockChange : 0)))
                guard level > 0, total > 0 else {
                    strengths.append(Strength())
                    continue
                }
                var inner = total
                if sharpness > 0 { inner = min(inner >> (sharpness > 4 ? 2 : 1), 9 - sharpness) }
                inner = max(1, inner)
                strengths.append(Strength(limit: 2 * total + inner, inner: inner, sharp: total >= 40 ? 2 : (total >= 15 ? 1 : 0)))
            }
        }
        _ = header.bit(128)
        for index in odds.indices where header.bit(GLTFWebPTables.coefficientUpdates[index]) { odds[index] = UInt8(header.number(8)) }
        if header.bit(128) { skipOdds = UInt8(header.number(8)) }
        return !header.isOverrun
    }

    mutating func decode() -> Bool {
        luma = Plane(width: columns * 16, height: rows * 16)
        blue = Plane(width: columns * 8, height: rows * 8)
        red = blue
        var topModes = [UInt8](repeating: 0, count: columns * 4)
        var topFilled = [UInt16](repeating: 0, count: columns)
        var filters: [(strength: Strength, isInner: Bool)] = []
        filters.reserveCapacity(rows * columns)
        let mask = tokens.count - 1
        for row in 0..<rows {
            var leftModes = SIMD4<UInt8>.zero
            var leftFilled: UInt16 = 0
            var reader = tokens[row & mask]
            for column in 0..<columns {
                var segment = 0
                if let odds = segmentOdds { segment = header.bit(odds[0]) ? 2 &+ header.one(odds[2]) : header.one(odds[1]) }
                let isSkipped = skipOdds.map { header.bit($0) } ?? false
                let isDetailed = !header.bit(145)
                var modes: UInt64 = 0
                let modeBase = column &* 4
                if isDetailed {
                    for index in 0..<16 {
                        let col = index & 3, r = index >> 2
                        let mode = blockMode(Int(topModes[modeBase &+ col]) &* 90 &+ Int(leftModes[r]) &* 9)
                        modes |= UInt64(mode) << UInt64(index &* 4)
                        topModes[modeBase &+ col] = UInt8(mode)
                        leftModes[r] = UInt8(mode)
                    }
                } else {
                    let mode = header.bit(156) ? (header.bit(128) ? 1 : 3) : (header.bit(163) ? 2 : 0)
                    modes = UInt64(mode)
                    let m = UInt8(mode)
                    topModes[modeBase] = m
                    topModes[modeBase &+ 1] = m
                    topModes[modeBase &+ 2] = m
                    topModes[modeBase &+ 3] = m
                    leftModes = SIMD4(repeating: m)
                }
                let chromaMode = !header.bit(142) ? 0 : (!header.bit(114) ? 2 : (header.bit(183) ? 1 : 3))
                guard !header.isOverrun else { return false }
                var filled: UInt32 = 0
                if isSkipped {
                    if isDetailed {
                        topFilled[column] &= 0x100
                        leftFilled &= 0x100
                    } else {
                        topFilled[column] = 0
                        leftFilled = 0
                    }
                } else {
                    filled = readValues(&reader, steps[segment], isDetailed: isDetailed, &topFilled[column], &leftFilled)
                    guard !reader.isOverrun else { return false }
                }
                draw(row, column, isDetailed: isDetailed, modes: modes, chromaMode: chromaMode, filled: filled)
                filters.append((strengths[segment &* 2 &+ (isDetailed ? 1 : 0)], isDetailed || filled != 0))
            }
            tokens[row & mask] = reader
        }
        var filterIndex = 0
        for row in 0..<rows {
            for column in 0..<columns {
                let entry = filters[filterIndex]
                if entry.strength.limit > 0 { soften(row, column, entry.strength, isInner: entry.isInner) }
                filterIndex &+= 1
            }
        }
        return true
    }

    private mutating func blockMode(_ start: Int) -> Int {
        func odds(_ index: Int) -> UInt8 { GLTFWebPTables.blockModes[start + index] }
        if !header.bit(odds(0)) { return 0 }
        if !header.bit(odds(1)) { return 1 }
        if !header.bit(odds(2)) { return 2 }
        if !header.bit(odds(3)) {
            if !header.bit(odds(4)) { return 3 }
            return header.bit(odds(5)) ? 5 : 4
        }
        if !header.bit(odds(6)) { return 6 }
        if !header.bit(odds(7)) { return 7 }
        return header.bit(odds(8)) ? 9 : 8
    }

    private mutating func readValues(_ reader: inout BoolReader, _ steps: Steps, isDetailed: Bool, _ top: inout UInt16, _ left: inout UInt16) -> UInt32 {
        for index in values.indices { values[index] = 0 }
        let table = odds
        precondition(table.count == 1056)
        var filled: UInt32 = 0
        var kind = 3
        var first = 0
        var localValues = [Int16]()
        swap(&localValues, &values)
        defer { swap(&localValues, &values) }
        if !isDetailed {
            let ctx = Int((top >> 8) & 1) &+ Int((left >> 8) & 1)
            let count = Self.readBlock(&reader, table, &localValues, kind: 1, context: ctx, first: 0, steps.average, at: 384)
            let bit: UInt16 = count > 0 ? 0x100 : 0
            top = (top & ~0x100) | bit
            left = (left & ~0x100) | bit
            if count > 0 { Self.spreadAverages(&localValues) }
            kind = 0
            first = 1
        }
        for block in 0..<24 {
            let isLuma = block < 16
            let above: UInt16
            let beside: UInt16
            if isLuma {
                above = UInt16(block & 3)
                beside = UInt16(block >> 2)
            } else {
                let c = block &- 16
                let base = 4 &+ (c >> 2) &* 2
                above = UInt16(base &+ (c & 1))
                beside = UInt16(base &+ ((c >> 1) & 1))
            }
            let ctx = Int((top >> above) & 1) &+ Int((left >> beside) & 1)
            let blockStart = block &* 16
            let count = Self.readBlock(&reader, table, &localValues, kind: isLuma ? kind : 2, context: ctx, first: isLuma ? first : 0, isLuma ? steps.luma : steps.chroma, at: blockStart)
            let isFilled = count > (isLuma ? first : 0)
            let topMask: UInt16 = 1 << above
            let leftMask: UInt16 = 1 << beside
            if isFilled {
                top |= topMask
                left |= leftMask
            } else {
                top &= ~topMask
                left &= ~leftMask
            }
            if count > 1 || localValues[blockStart] != 0 { filled |= 1 << UInt32(block) }
        }
        return filled
    }

    @inline(__always)
    private static func readBlock(_ reader: inout BoolReader, _ odds: [UInt8], _ values: inout [Int16], kind: Int, context: Int, first: Int, _ steps: (dc: Int, ac: Int), at start: Int) -> Int {
        var index = first
        let kindBase = kind &* 264
        var place = kindBase &+ (band(index) &* 3 &+ context) &* 11
        while index < 16 {
            if !reader.bit(odds[place]) { return index }
            while !reader.bit(odds[place &+ 1]) {
                index &+= 1
                if index == 16 { return 16 }
                place = kindBase &+ band(index) &* 33
            }
            let next = kindBase &+ band(index &+ 1) &* 33
            var value = 1
            if reader.bit(odds[place &+ 2]) {
                value = largeValue(&reader, odds, place)
                place = next &+ 22
            } else {
                place = next &+ 11
            }
            if reader.bit(128) { value = -value }
            values[start &+ zigzag(index)] = Int16(truncatingIfNeeded: value &* (index > 0 ? steps.ac : steps.dc))
            index &+= 1
        }
        return 16
    }

    @inline(__always)
    private static func largeValue(_ reader: inout BoolReader, _ odds: [UInt8], _ place: Int) -> Int {
        if !reader.bit(odds[place &+ 3]) {
            if !reader.bit(odds[place &+ 4]) { return 2 }
            return 3 &+ reader.one(odds[place &+ 5])
        }
        if !reader.bit(odds[place &+ 6]) {
            if !reader.bit(odds[place &+ 7]) { return 5 &+ reader.one(159) }
            let high = reader.one(165)
            return 7 &+ 2 &* high &+ reader.one(145)
        }
        let high = reader.one(odds[place &+ 8])
        let kind = high &* 2 &+ reader.one(odds[place &+ 9 &+ high])
        let value: Int
        switch kind {
        case 0:
            value = reader.one(173) << 2 | reader.one(148) << 1 | reader.one(140)
        case 1:
            value = reader.one(176) << 3 | reader.one(155) << 2 | reader.one(140) << 1 | reader.one(135)
        case 2:
            value = reader.one(180) << 4 | reader.one(157) << 3 | reader.one(141) << 2 | reader.one(134) << 1 | reader.one(130)
        default:
            var v = reader.one(254)
            v = v << 1 | reader.one(254)
            v = v << 1 | reader.one(243)
            v = v << 1 | reader.one(230)
            v = v << 1 | reader.one(196)
            v = v << 1 | reader.one(177)
            v = v << 1 | reader.one(153)
            v = v << 1 | reader.one(140)
            v = v << 1 | reader.one(133)
            v = v << 1 | reader.one(130)
            value = v << 1 | reader.one(129)
        }
        return value &+ 3 &+ 8 << kind
    }

    private static func spreadAverages(_ values: inout [Int16]) {
        let r0 = SIMD4<Int>(Int(values[384]), Int(values[385]), Int(values[386]), Int(values[387]))
        let r1 = SIMD4<Int>(Int(values[388]), Int(values[389]), Int(values[390]), Int(values[391]))
        let r2 = SIMD4<Int>(Int(values[392]), Int(values[393]), Int(values[394]), Int(values[395]))
        let r3 = SIMD4<Int>(Int(values[396]), Int(values[397]), Int(values[398]), Int(values[399]))
        let m0 = r0 &+ r3 &+ r1 &+ r2
        let m1 = r0 &- r3 &+ r1 &- r2
        let m2 = r0 &+ r3 &- r1 &- r2
        let m3 = r0 &- r3 &- r1 &+ r2
        @inline(__always)
        func store(_ m: SIMD4<Int>, _ offset: Int) {
            let base = m[0] &+ 3
            let outer = m[3]
            let sum = m[1] &+ m[2]
            let diff = m[1] &- m[2]
            values[offset] = Int16(truncatingIfNeeded: (base &+ outer &+ sum) >> 3)
            values[offset &+ 16] = Int16(truncatingIfNeeded: (base &- outer &+ diff) >> 3)
            values[offset &+ 32] = Int16(truncatingIfNeeded: (base &+ outer &- sum) >> 3)
            values[offset &+ 48] = Int16(truncatingIfNeeded: (base &- outer &- diff) >> 3)
        }
        store(m0, 0)
        store(m1, 64)
        store(m2, 128)
        store(m3, 192)
    }

    private mutating func draw(_ row: Int, _ column: Int, isDetailed: Bool, modes: UInt64, chromaMode: Int, filled: UInt32) {
        let start = luma.origin &+ (row &* luma.stride &+ column) &* 16
        if !isDetailed { luma.predict(start, size: 16, mode: Int(modes & 0xF), hasTop: row > 0, hasLeft: column > 0) }
        let lumaStride = luma.stride
        for block in 0..<16 {
            let place = start &+ (block >> 2) &* 4 &* lumaStride &+ (block & 3) &* 4
            if isDetailed {
                let isLast = (block & 3) == 3 && row > 0 && column == columns &- 1
                let topRight = (block & 3) == 3 ? start &- lumaStride &+ (isLast ? 15 : 16) : place &- lumaStride &+ 4
                let mode = Int((modes >> UInt64(block &* 4)) & 0xF)
                luma.predictBlock(place, mode: mode, topRight: topRight, topRightStep: isLast ? 0 : 1)
            }
            if filled >> UInt32(block) & 1 == 1 { luma.add(values, block &* 16, at: place) }
        }
        let chromaStride = blue.stride
        let chroma = blue.origin &+ (row &* chromaStride &+ column) &* 8
        blue.predict(chroma, size: 8, mode: chromaMode, hasTop: row > 0, hasLeft: column > 0)
        red.predict(chroma, size: 8, mode: chromaMode, hasTop: row > 0, hasLeft: column > 0)
        for block in 0..<4 {
            let place = chroma &+ (block >> 1) &* 4 &* chromaStride &+ (block & 1) &* 4
            if filled >> UInt32(16 &+ block) & 1 == 1 { blue.add(values, (16 &+ block) &* 16, at: place) }
            if filled >> UInt32(20 &+ block) & 1 == 1 { red.add(values, (20 &+ block) &* 16, at: place) }
        }
    }

    private mutating func soften(_ row: Int, _ column: Int, _ strength: Strength, isInner: Bool) {
        let start = luma.origin + (row * luma.stride + column) * 16
        let chroma = blue.origin + (row * blue.stride + column) * 8
        let inner = isSimpleFilter ? 0 : strength.inner
        for isVertical in [false, true] {
            let step = isVertical ? luma.stride : 1
            let next = isVertical ? 1 : luma.stride
            let chromaStep = isVertical ? blue.stride : 1
            let chromaNext = isVertical ? 1 : blue.stride
            if isVertical ? row > 0 : column > 0 {
                luma.filter(start, across: step, along: next, count: 16, limit: strength.limit + 4, inner: inner, sharp: strength.sharp, isEdge: true)
                if !isSimpleFilter {
                    blue.filter(chroma, across: chromaStep, along: chromaNext, count: 8, limit: strength.limit + 4, inner: inner, sharp: strength.sharp, isEdge: true)
                    red.filter(chroma, across: chromaStep, along: chromaNext, count: 8, limit: strength.limit + 4, inner: inner, sharp: strength.sharp, isEdge: true)
                }
            }
            guard isInner else { continue }
            for offset in 1..<4 {
                luma.filter(start + offset * 4 * step, across: step, along: next, count: 16, limit: strength.limit, inner: inner, sharp: strength.sharp, isEdge: false)
            }
            if !isSimpleFilter {
                blue.filter(chroma + 4 * chromaStep, across: chromaStep, along: chromaNext, count: 8, limit: strength.limit, inner: inner, sharp: strength.sharp, isEdge: false)
                red.filter(chroma + 4 * chromaStep, across: chromaStep, along: chromaNext, count: 8, limit: strength.limit, inner: inner, sharp: strength.sharp, isEdge: false)
            }
        }
    }

    func image(opacity: [UInt8], maxDimension: Int) -> GLTFPNG.Image {
        let lastRow = (height - 1) / 2
        var line = GLTFWebPLine(width: width, isOpaque: opacity.isEmpty)
        return GLTFPNG.Image.render(width: width, height: height, maxDimension: maxDimension) { row, pixels, start in
            let near = blue.origin + row / 2 * blue.stride
            let far = blue.origin + min(lastRow, max(0, row / 2 + (row % 2 == 0 ? -1 : 1))) * blue.stride
            line.read(luma: luma.pixels, luma.origin + row * luma.stride)
            line.read(blue: blue.pixels, red: red.pixels, near, far)
            if !opacity.isEmpty { line.read(alpha: opacity, row * width) }
            line.mix()
            line.store(to: &pixels, at: start)
        }
    }
}

private struct GLTFWebPLine {
    private typealias Lanes = SIMD8<UInt16>

    private struct Chroma {
        var level: [Lanes]
        var base: [Lanes]
        var sums: [Lanes]
        var line: [Lanes]

        init(blocks: Int) {
            level = [Lanes](repeating: .zero, count: blocks)
            (base, sums, line) = (level, level + [.zero], level + level)
        }

        @inline(never)
        mutating func read(_ bytes: [UInt8], _ near: Int, _ far: Int) {
            for block in level.indices {
                let close: Lanes = GLTFWebPLine.row(bytes, near &+ block &* 8), distant: Lanes = GLTFWebPLine.row(bytes, far &+ block &* 8)
                level[block] = close
                base[block] = close &+ distant &* 3 &+ 8
                sums[block] = close &* 3 &+ distant
            }
        }

        @inline(never)
        mutating func spread(last: Int) {
            sums[(last + 1) / 8][(last + 1) % 8] = sums[last / 8][last % 8]
            var before = sums[0][0]
            for block in level.indices {
                let sum = sums[block], after = sums[block + 1][0]
                let left = Lanes(before, sum[0], sum[1], sum[2], sum[3], sum[4], sum[5], sum[6])
                let right = Lanes(sum[1], sum[2], sum[3], sum[4], sum[5], sum[6], sum[7], after)
                let even = (base[block] &+ left) &>> 3 &+ level[block], odd = (base[block] &+ right) &>> 3 &+ level[block]
                line[block &* 2] = Lanes(even[0], odd[0], even[1], odd[1], even[2], odd[2], even[3], odd[3]) &>> 1
                line[block &* 2 &+ 1] = Lanes(even[4], odd[4], even[5], odd[5], even[6], odd[6], even[7], odd[7]) &>> 1
                before = sum[7]
            }
        }
    }

    private let width: Int
    private var luma: [Lanes]
    private var alpha: [Lanes]
    private var blue: Chroma
    private var red: Chroma
    private var pairs: [Lanes]

    init(width: Int, isOpaque: Bool) {
        self.width = width
        luma = [Lanes](repeating: .zero, count: (width + 7) / 8)
        alpha = isOpaque ? [] : luma
        blue = Chroma(blocks: (width + 15) / 16)
        red = blue
        pairs = luma + luma
    }

    @inline(never)
    mutating func read(luma bytes: [UInt8], _ start: Int) {
        for block in luma.indices { luma[block] = Self.share(Self.row(bytes, start &+ block &* 8), 74, 133) }
    }

    @inline(never)
    mutating func read(alpha bytes: [UInt8], _ start: Int) {
        for block in 0..<(width / 8) { alpha[block] = Self.row(bytes, start &+ block &* 8) }
        for column in (width / 8 * 8)..<width { alpha[column / 8][column % 8] = UInt16(bytes[start + column]) }
    }

    mutating func read(blue blueBytes: [UInt8], red redBytes: [UInt8], _ near: Int, _ far: Int) {
        blue.read(blueBytes, near, far)
        red.read(redBytes, near, far)
        blue.spread(last: (width - 1) / 2)
        red.spread(last: (width - 1) / 2)
    }

    @inline(never)
    mutating func mix() {
        let isOpaque = alpha.isEmpty
        for block in luma.indices {
            let light = luma[block], blues = blue.line[block], reds = red.line[block]
            var red = Self.channel(light &+ Self.share(reds, 102, 37) &- 14234)
            var green = Self.channel(light &- Self.share(blues, 25, 19) &- Self.share(reds, 52, 8) &+ 8708)
            var blue = Self.channel(light &+ Self.share(blues, 129, 26) &- 17685)
            var opacity = Lanes(repeating: 127)
            if !isOpaque {
                let cover = alpha[block]
                (red, green, blue, opacity) = (Self.covered(red, cover), Self.covered(green, cover), Self.covered(blue, cover), cover &+ 128)
            }
            let warm = red & 255 | green &<< 8, cold = blue & 255 | opacity &<< 8
            pairs[block &* 2] = Lanes(warm[0], cold[0], warm[1], cold[1], warm[2], cold[2], warm[3], cold[3]) ^ 0x8080
            pairs[block &* 2 &+ 1] = Lanes(warm[4], cold[4], warm[5], cold[5], warm[6], cold[6], warm[7], cold[7]) ^ 0x8080
        }
    }

    @inline(never)
    func store(to pixels: inout [UInt8], at start: Int) {
        for index in 0..<(width / 4) { Self.put(pairs[index], to: &pixels, at: start &+ index &* 16) }
        for index in (width / 4 * 8)..<(width * 2) {
            let pair = pairs[index / 8][index % 8]
            pixels[start + index * 2] = UInt8(truncatingIfNeeded: pair)
            pixels[start + index * 2 + 1] = UInt8(truncatingIfNeeded: pair >> 8)
        }
    }

    @inline(__always)
    private static func share(_ value: Lanes, _ whole: UInt16, _ rest: UInt16) -> Lanes { value &* whole &+ (value &* rest) &>> 8 }

    @inline(__always)
    private static func channel(_ value: Lanes) -> Lanes {
        let level = SIMD8<Int16>(truncatingIfNeeded: value &- 8192) &>> 6
        let over = 127 &- level, low = level &+ (over & (over &>> 15)), under = low &+ 128
        return Lanes(truncatingIfNeeded: low &- (under & (under &>> 15)))
    }

    @inline(__always)
    private static func covered(_ color: Lanes, _ cover: Lanes) -> Lanes {
        let whole = (color &+ 128) &* cover &+ 127
        return (whole &+ 1 &+ whole &>> 8) &>> 8 &+ 128
    }

    @inline(__always)
    private static func row(_ bytes: [UInt8], _ start: Int) -> Lanes {
        precondition(start >= 0 && start < bytes.count - 7)
        let last = UInt16(bytes[start &+ 7])
        @inline(__always)
        func value(_ index: Int) -> UInt16 { UInt16(bytes[start &+ index]) }
        return Lanes(value(0), value(1), value(2), value(3), value(4), value(5), value(6), last)
    }

    @inline(__always)
    private static func put(_ pairs: Lanes, to bytes: inout [UInt8], at start: Int) {
        precondition(start >= 0 && start < bytes.count - 15)
        let start = start & Int.max
        @inline(__always)
        func set(_ index: Int) {
            bytes[start &+ index &* 2 &+ 1] = UInt8(truncatingIfNeeded: pairs[index] &>> 8)
            bytes[start &+ index &* 2] = UInt8(truncatingIfNeeded: pairs[index])
        }
        set(7)
        set(6)
        set(5)
        set(4)
        set(3)
        set(2)
        set(1)
        set(0)
    }
}
