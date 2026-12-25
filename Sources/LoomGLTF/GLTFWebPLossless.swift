struct GLTFWebPBits {
    private let bytes: [UInt8]
    private let end: Int
    private var cursor: Int
    private var window: UInt64 = 0
    private var available = 0
    private(set) var isOverrun = false

    init(_ bytes: [UInt8], _ range: Range<Int>) {
        self.bytes = bytes
        cursor = range.lowerBound
        end = range.upperBound
    }

    @inline(__always)
    private mutating func fill() {
        if cursor <= end - 8, cursor >= 0, end <= bytes.count {
            @inline(__always) func byte(_ index: Int) -> UInt64 { UInt64(bytes[cursor &+ index]) &<< UInt64(index &* 8) }
            let low: UInt64 = byte(0) | byte(1) | byte(2) | byte(3)
            let high: UInt64 = byte(4) | byte(5) | byte(6) | byte(7)
            window |= (low | high) &<< UInt64(available)
            cursor += (63 - available) >> 3
            available |= 56
            return
        }
        while available <= 56, cursor < end {
            window |= UInt64(bytes[cursor]) << UInt64(available)
            cursor += 1
            available += 8
        }
    }

    @inline(__always)
    mutating func peek() -> Int {
        if available < 32 { fill() }
        return Int(truncatingIfNeeded: window & 0xFFFF_FFFF)
    }

    @inline(__always)
    mutating func skip(_ count: Int) {
        if count > available {
            isOverrun = true
            window = 0
            available = 0
            return
        }
        window &>>= UInt64(count)
        available -= count
    }

    @inline(__always)
    mutating func bits(_ count: Int) -> Int {
        let value = peek() & ((1 << count) - 1)
        skip(count)
        return value
    }
}

struct GLTFWebPCode {
    static let onlyOne: UInt32 = 1 << 24
    private static let longest = 16
    private var quick: [UInt32] = []
    private var quickBits = 0
    private var counts: [Int] = []
    private var symbols: [UInt16] = []
    private var firstLongCode = 0
    private var firstLongIndex = 0

    struct Scratch {
        var counts = [Int](repeating: 0, count: 17)
        var next = [Int](repeating: 0, count: 18)
        var orders = [Int](repeating: 0, count: 19)
        var symbols = [UInt16]()
        var quick = [UInt32]()
    }

    init(only symbol: Int) {
        quick = [UInt32(symbol) << 5]
    }

    init?(_ lengths: ArraySlice<Int>, isPartial: Bool = false) {
        var scratch = Scratch()
        guard let code = GLTFWebPCode(lengths, scratch: &scratch, isPartial: isPartial) else { return nil }
        self = code
    }

    init?(_ lengths: ArraySlice<Int>, scratch: inout Scratch, isPartial: Bool = false) {
        for index in 0...Self.longest { scratch.counts[index] = 0 }
        var used = 0
        var maxLength = 0
        for length in lengths {
            if length > 0 {
                scratch.counts[length] &+= 1
                used &+= 1
                if length > maxLength { maxLength = length }
            }
        }
        guard used > 0 || isPartial else { return nil }
        if used == 1, !isPartial {
            self = GLTFWebPCode(only: lengths.firstIndex { $0 > 0 }! - lengths.startIndex)
            return
        }
        var left = 1
        for length in 1...Self.longest {
            left = left * 2 - scratch.counts[length]
            if left < 0 { return nil }
        }
        guard left == 0 || used <= 1 else { return nil }
        scratch.next[1] = 0
        for length in 1...Self.longest { scratch.next[length &+ 1] = scratch.next[length] &+ scratch.counts[length] }
        if scratch.symbols.count < used { scratch.symbols = [UInt16](repeating: 0, count: max(used, 280)) }
        var sym = 0
        for length in lengths {
            if length > 0 {
                let slot = scratch.next[length]
                scratch.symbols[slot] = UInt16(sym)
                scratch.next[length] = slot &+ 1
            }
            sym &+= 1
        }
        quickBits = min(9, maxLength > 0 ? maxLength : 1)
        let quickSize = 1 << quickBits
        if scratch.quick.count < quickSize { scratch.quick = [UInt32](repeating: 0, count: 512) }
        for slot in 0..<quickSize { scratch.quick[slot] = 0 }
        var code = 0
        var index = 0
        for length in 1...quickBits {
            let count = scratch.counts[length]
            let step = 1 << length
            for _ in 0..<count {
                var reversed = 0
                for bit in 0..<length where (code >> bit) & 1 == 1 { reversed |= 1 << (length - 1 - bit) }
                let entry = UInt32(scratch.symbols[index]) << 5 | UInt32(length)
                var slot = reversed
                while slot < quickSize {
                    scratch.quick[slot] = entry
                    slot &+= step
                }
                code &+= 1
                index &+= 1
            }
            code <<= 1
        }
        firstLongCode = code
        firstLongIndex = index
        if maxLength > quickBits {
            counts = Array(scratch.counts)
            symbols = Array(scratch.symbols[0..<used])
        } else {
            quick = Array(scratch.quick[0..<quickSize])
        }
    }

    static func build(_ lengths: ArraySlice<Int>, scratch: inout Scratch, into table: inout [UInt32], codes: inout [GLTFWebPCode], only: inout Int?) -> Place? {
        for index in 0...Self.longest { scratch.counts[index] = 0 }
        var used = 0
        var maxLength = 0
        for length in lengths {
            if length > 0 {
                scratch.counts[length] &+= 1
                used &+= 1
                if length > maxLength { maxLength = length }
            }
        }
        guard used > 0 else { return nil }
        if used == 1 {
            let sym = lengths.firstIndex { $0 > 0 }! - lengths.startIndex
            only = sym
            let start = table.count
            table.append((UInt32(sym) << 5) | Self.onlyOne)
            return Place(start: start, mask: 0, code: 0, entries: 2)
        }
        var left = 1
        for length in 1...Self.longest {
            left = left * 2 - scratch.counts[length]
            if left < 0 { return nil }
        }
        guard left == 0 || used <= 1 else { return nil }
        scratch.next[1] = 0
        for length in 1...Self.longest { scratch.next[length &+ 1] = scratch.next[length] &+ scratch.counts[length] }
        if scratch.symbols.count < used { scratch.symbols = [UInt16](repeating: 0, count: max(used, 280)) }
        var sym = 0
        for length in lengths {
            if length > 0 {
                let slot = scratch.next[length]
                scratch.symbols[slot] = UInt16(sym)
                scratch.next[length] = slot &+ 1
            }
            sym &+= 1
        }
        let qb = min(9, maxLength > 0 ? maxLength : 1)
        let quickSize = 1 << qb
        let start = table.count
        table.append(contentsOf: repeatElement(0, count: quickSize))
        var code = 0
        var index = 0
        for length in 1...qb {
            let count = scratch.counts[length]
            let step = 1 << length
            for _ in 0..<count {
                var reversed = 0
                for bit in 0..<length where (code >> bit) & 1 == 1 { reversed |= 1 << (length - 1 - bit) }
                let entry = UInt32(scratch.symbols[index]) << 5 | UInt32(length)
                var slot = reversed
                while slot < quickSize {
                    table[start &+ slot] = entry
                    slot &+= step
                }
                code &+= 1
                index &+= 1
            }
            code <<= 1
        }
        only = nil
        var codeIndex = 0
        if maxLength > qb {
            var longCode = GLTFWebPCode(only: 0)
            longCode.quick = []
            longCode.quickBits = qb
            longCode.counts = Array(scratch.counts)
            longCode.symbols = Array(scratch.symbols[0..<used])
            longCode.firstLongCode = code
            longCode.firstLongIndex = index
            codeIndex = codes.count
            codes.append(longCode)
        }
        return Place(start: start, mask: quickSize - 1, code: codeIndex, entries: quickSize + used)
    }

    struct Place {
        let start: Int
        let mask: Int
        let code: Int
        let entries: Int
    }

    func read(_ reader: inout GLTFWebPBits) -> Int {
        let window = reader.peek()
        let entry = quick[window & (quick.count - 1)]
        if entry & 31 != 0 || quickBits == 0 {
            reader.skip(Int(entry & 31))
            return Int(entry >> 5)
        }
        return readLong(&reader, window)
    }

    func readLong(_ reader: inout GLTFWebPBits, _ window: Int) -> Int {
        var code = 0
        for bit in 0..<quickBits { code = code << 1 | (window >> bit) & 1 }
        var first = firstLongCode
        var index = firstLongIndex
        for length in (quickBits + 1)...Self.longest {
            code = code << 1 | (window >> (length - 1)) & 1
            let count = counts[length]
            if code - first < count {
                reader.skip(length)
                return Int(symbols[index + code - first])
            }
            index &+= count
            first = (first &+ count) << 1
        }
        reader.skip(.max)
        return 0
    }
}

enum GLTFWebPLossless {
    private enum Transform {
        case prediction(bits: Int, modes: [UInt32])
        case crossColor(bits: Int, factors: [UInt32])
        case addGreen
        case palette(width: Int, bits: Int, colors: [UInt32])
    }

    private typealias Place = GLTFWebPCode.Place

    private struct Group {
        let green: Place
        let red: Place
        let blue: Place
        let alpha: Place
        let distance: Place
        let fixedColor: UInt32?
    }

    private struct Codes {
        var groups: [Group] = []
        var table: [UInt32] = []
        var codes: [GLTFWebPCode] = []

        @inline(__always)
        func read(_ place: Place, _ table: [UInt32], _ reader: inout GLTFWebPBits) -> Int {
            let window = reader.peek()
            let entry = table[place.start &+ (window & place.mask)]
            let len = Int(entry & 31)
            if len != 0 {
                reader.skip(len)
                return Int(entry >> 5)
            }
            if entry & GLTFWebPCode.onlyOne != 0 {
                return Int(entry & (GLTFWebPCode.onlyOne - 1)) >> 5
            }
            return codes[place.code].readLong(&reader, window)
        }
    }

    private static let lengthOrder = [17, 18, 0, 1, 2, 3, 4, 5, 16, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]
    private static let maxTableEntries = 1 << 24
    private static let black: UInt32 = 0xFF00_0000

    static func pixels(_ reader: inout GLTFWebPBits, width: Int, height: Int) -> [UInt32]? {
        var transforms: [Transform] = []
        var seenMask = 0
        var packedWidth = width
        while reader.bits(1) == 1 {
            let kind = reader.bits(2)
            let bit = 1 << kind
            guard seenMask & bit == 0 else { return nil }
            seenMask |= bit
            switch kind {
            case 0, 1:
                let bits = reader.bits(3) + 2
                guard let tiles = image(&reader, width: blocks(packedWidth, bits), height: blocks(height, bits), isMain: false) else { return nil }
                transforms.append(kind == 0 ? .prediction(bits: bits, modes: tiles) : .crossColor(bits: bits, factors: tiles))
            case 2:
                transforms.append(.addGreen)
            default:
                let count = reader.bits(8) + 1
                let bits = count > 16 ? 0 : (count > 4 ? 1 : (count > 2 ? 2 : 3))
                guard var colors = image(&reader, width: count, height: 1, isMain: false) else { return nil }
                for index in 1..<count { colors[index] = add(colors[index], colors[index - 1]) }
                let full = 1 << (8 >> bits)
                if full > count {
                    colors.append(contentsOf: repeatElement(0, count: full - count))
                }
                transforms.append(.palette(width: packedWidth, bits: bits, colors: colors))
                packedWidth = blocks(packedWidth, bits)
            }
        }
        guard var pixels = image(&reader, width: packedWidth, height: height, isMain: true) else { return nil }
        for transform in transforms.reversed() {
            switch transform {
            case let .prediction(bits, modes): predict(&pixels, packedWidth, height, bits, modes)
            case let .crossColor(bits, factors): mixColors(&pixels, packedWidth, height, bits, factors)
            case .addGreen:
                for index in pixels.indices {
                    let color = pixels[index]
                    let green = (color >> 8) & 255
                    pixels[index] = (color & 0xFF00_FF00) | (((color & 0x00FF_00FF) &+ (green << 16 | green)) & 0x00FF_00FF)
                }
            case let .palette(width, bits, colors):
                pixels = unpack(pixels, packedWidth, width, height, bits, colors)
                packedWidth = width
            }
        }
        return pixels
    }

    private static func blocks(_ size: Int, _ bits: Int) -> Int { (size + (1 << bits) - 1) >> bits }

    private static func image(_ reader: inout GLTFWebPBits, width: Int, height: Int, isMain: Bool) -> [UInt32]? {
        var cacheBits = 0
        if reader.bits(1) == 1 {
            cacheBits = reader.bits(4)
            guard (1...11).contains(cacheBits) else { return nil }
        }
        var tileBits = 0
        var tiles: [UInt32] = []
        if isMain, reader.bits(1) == 1 {
            tileBits = reader.bits(3) + 2
            guard let found = image(&reader, width: blocks(width, tileBits), height: blocks(height, tileBits), isMain: false) else { return nil }
            tiles = found.map { ($0 >> 8) & 0xFFFF }
        }
        guard let groups = groups(&reader, tiles: &tiles, cacheBits: cacheBits) else { return nil }
        return colors(&reader, width: width, height: height, codes: groups, tiles: tiles, tileBits: tileBits, cacheBits: cacheBits)
    }

    private static func groups(_ reader: inout GLTFWebPBits, tiles: inout [UInt32], cacheBits: Int) -> Codes? {
        let count = Int(tiles.max() ?? 0) + 1
        var isUsed = [Bool](repeating: tiles.isEmpty, count: count)
        for tile in tiles { isUsed[Int(tile)] = true }
        var places = [UInt32](repeating: 0, count: count)
        var codes = Codes()
        codes.groups.reserveCapacity(count)
        var tableEntries = 0
        let greens = 280 + (cacheBits > 0 ? 1 << cacheBits : 0)
        var lengths = [Int](repeating: 0, count: max(256, greens))
        var scratch = GLTFWebPCode.Scratch()
        for index in 0..<count {
            let savedTable = codes.table.count
            let savedCodes = codes.codes.count
            var greenOnly: Int?
            var redOnly: Int?
            var blueOnly: Int?
            var alphaOnly: Int?
            var distOnly: Int?
            guard let green = code(&reader, greens, &lengths, &scratch, into: &codes.table, codes: &codes.codes, only: &greenOnly),
                  let red = code(&reader, 256, &lengths, &scratch, into: &codes.table, codes: &codes.codes, only: &redOnly),
                  let blue = code(&reader, 256, &lengths, &scratch, into: &codes.table, codes: &codes.codes, only: &blueOnly),
                  let alpha = code(&reader, 256, &lengths, &scratch, into: &codes.table, codes: &codes.codes, only: &alphaOnly),
                  let distance = code(&reader, 40, &lengths, &scratch, into: &codes.table, codes: &codes.codes, only: &distOnly) else { return nil }
            guard isUsed[index] else {
                codes.table.removeSubrange(savedTable...)
                codes.codes.removeSubrange(savedCodes...)
                continue
            }
            tableEntries += green.entries + red.entries + blue.entries + alpha.entries + distance.entries
            guard tableEntries <= maxTableEntries else { return nil }
            places[index] = UInt32(codes.groups.count)
            var fixedColor: UInt32?
            if let r = redOnly, let b = blueOnly, let a = alphaOnly {
                fixedColor = UInt32(a) << 24 | UInt32(r) << 16 | UInt32(b)
            }
            codes.groups.append(Group(green: green, red: red, blue: blue, alpha: alpha, distance: distance, fixedColor: fixedColor))
        }
        for index in tiles.indices { tiles[index] = places[Int(tiles[index])] }
        return codes
    }

    private static func code(_ reader: inout GLTFWebPBits, _ count: Int, _ lengths: inout [Int], _ scratch: inout GLTFWebPCode.Scratch,
                             into table: inout [UInt32], codes: inout [GLTFWebPCode], only: inout Int?) -> Place? {
        let isSimple = reader.bits(1) == 1
        let hasTwo = isSimple && reader.bits(1) == 1
        let first = isSimple ? reader.bits(reader.bits(1) == 1 ? 8 : 1) : 0
        if isSimple, !hasTwo {
            guard !reader.isOverrun, first < count else { return nil }
            only = first
            let start = table.count
            table.append((UInt32(first) << 5) | GLTFWebPCode.onlyOne)
            return Place(start: start, mask: 0, code: 0, entries: 2)
        }
        if isSimple {
            let clearEnd = max(256, count)
            for index in 0..<clearEnd { lengths[index] = 0 }
            lengths[first] = 1
            lengths[reader.bits(8)] = 1
        } else {
            for index in 0..<count { lengths[index] = 0 }
            for index in 0..<19 { scratch.orders[index] = 0 }
            let orderCount = reader.bits(4) + 4
            for index in 0..<orderCount { scratch.orders[lengthOrder[index]] = reader.bits(3) }
            guard let order = GLTFWebPCode(scratch.orders[...], scratch: &scratch) else { return nil }
            var remaining = count
            if reader.bits(1) == 1 {
                remaining = 2 + reader.bits(2 + 2 * reader.bits(3))
                guard remaining <= count else { return nil }
            }
            var symbol = 0
            var previous = 8
            while symbol < count, remaining > 0 {
                guard !reader.isOverrun else { return nil }
                remaining -= 1
                let length = order.read(&reader)
                if length < 16 {
                    lengths[symbol] = length
                    symbol &+= 1
                    if length > 0 { previous = length }
                } else {
                    let times = length == 16 ? 3 + reader.bits(2) : (length == 17 ? 3 + reader.bits(3) : 11 + reader.bits(7))
                    guard symbol + times <= count else { return nil }
                    if length == 16 { for index in symbol..<(symbol + times) { lengths[index] = previous } }
                    symbol &+= times
                }
            }
        }
        return reader.isOverrun ? nil : GLTFWebPCode.build(lengths[..<count], scratch: &scratch, into: &table, codes: &codes, only: &only)
    }

    @inline(__always)
    private static func span(_ symbol: Int, _ reader: inout GLTFWebPBits) -> Int {
        if symbol < 4 { return symbol + 1 }
        let extra = (symbol - 2) >> 1
        return ((2 + (symbol & 1)) << extra) + reader.bits(extra) + 1
    }

    private static func colors(_ reader: inout GLTFWebPBits, width: Int, height: Int, codes: Codes, tiles: [UInt32], tileBits: Int, cacheBits: Int) -> [UInt32]? {
        let count = width * height
        var pixels = [UInt32](repeating: 0, count: count)
        let hasCache = cacheBits > 0
        var cache = [UInt32](repeating: 0, count: hasCache ? 1 << cacheBits : 0)
        let cacheShift = UInt32(32 - cacheBits)
        let hasTiles = !tiles.isEmpty
        let tileColumns = blocks(width, tileBits)
        let tileMask = hasTiles ? (1 << tileBits) - 1 : Int.max
        var place = 0
        var column = 0
        var row = 0
        let groups = codes.groups
        let table = codes.table
        var group = groups[hasTiles ? Int(tiles[0]) : 0]
        var needsGroup = false
        while place < count {
            if needsGroup || (hasTiles && (column & tileMask == 0)) {
                if hasTiles { group = groups[Int(tiles[(row >> tileBits) * tileColumns + (column >> tileBits)])] }
                needsGroup = false
            }
            let symbol = codes.read(group.green, table, &reader)
            if symbol >= 256, symbol < 280 {
                let length = span(symbol - 256, &reader)
                let code = span(codes.read(group.distance, table, &reader), &reader)
                var distance = code - 120
                if code <= 120 {
                    let nearby = GLTFWebPTables.nearbyPixels[code - 1]
                    distance = max(1, (nearby >> 4) * width + 8 - (nearby & 15))
                }
                guard !reader.isOverrun, distance <= place, length <= count - place else { return nil }
                if hasCache {
                    for index in place..<(place &+ length) {
                        let px = pixels[index &- distance]
                        pixels[index] = px
                        cache[Int((px &* 0x1E35_A7BD) &>> cacheShift)] = px
                    }
                } else {
                    for index in place..<(place &+ length) { pixels[index] = pixels[index &- distance] }
                }
                place &+= length
                column &+= length
                if column >= width {
                    row &+= column / width
                    column %= width
                }
                needsGroup = hasTiles
                continue
            }
            let color: UInt32
            if symbol < 256 {
                if let fixed = group.fixedColor {
                    color = fixed | UInt32(symbol) << 8
                } else {
                    let red = codes.read(group.red, table, &reader)
                    let blue = codes.read(group.blue, table, &reader)
                    let alpha = codes.read(group.alpha, table, &reader)
                    color = UInt32(alpha) << 24 | UInt32(red) << 16 | UInt32(symbol) << 8 | UInt32(blue)
                }
            } else {
                color = cache[symbol - 280]
            }
            guard !reader.isOverrun else { return nil }
            pixels[place] = color
            if hasCache { cache[Int((color &* 0x1E35_A7BD) &>> cacheShift)] = color }
            place &+= 1
            column &+= 1
            if column == width {
                column = 0
                row &+= 1
            }
        }
        return pixels
    }

    @inline(__always)
    private static func add(_ first: UInt32, _ second: UInt32) -> UInt32 {
        (((first & 0xFF00_FF00) &+ (second & 0xFF00_FF00)) & 0xFF00_FF00) | (((first & 0x00FF_00FF) &+ (second & 0x00FF_00FF)) & 0x00FF_00FF)
    }

    @inline(__always)
    private static func average(_ first: UInt32, _ second: UInt32) -> UInt32 {
        (((first ^ second) & 0xFEFE_FEFE) >> 1) &+ (first & second)
    }

    @inline(__always)
    private static func clampByte(_ value: Int) -> UInt32 {
        UInt32(value < 0 ? 0 : (value > 255 ? 255 : value))
    }

    @inline(__always)
    private static func select(_ first: UInt32, _ second: UInt32, _ third: UInt32) -> UInt32 {
        let a = Int(first & 255) &+ Int(second & 255) &- Int(third & 255)
        let b = Int((first >> 8) & 255) &+ Int((second >> 8) & 255) &- Int((third >> 8) & 255)
        let c = Int((first >> 16) & 255) &+ Int((second >> 16) & 255) &- Int((third >> 16) & 255)
        let d = Int((first >> 24) & 255) &+ Int((second >> 24) & 255) &- Int((third >> 24) & 255)
        return clampByte(a) | clampByte(b) << 8 | clampByte(c) << 16 | clampByte(d) << 24
    }

    @inline(__always)
    private static func clampAddSubtractHalf(_ first: UInt32, _ second: UInt32) -> UInt32 {
        let a0 = Int(first & 255), a1 = Int(second & 255)
        let b0 = Int((first >> 8) & 255), b1 = Int((second >> 8) & 255)
        let c0 = Int((first >> 16) & 255), c1 = Int((second >> 16) & 255)
        let d0 = Int((first >> 24) & 255), d1 = Int((second >> 24) & 255)
        return clampByte(a0 &+ (a0 &- a1) / 2)
            | clampByte(b0 &+ (b0 &- b1) / 2) << 8
            | clampByte(c0 &+ (c0 &- c1) / 2) << 16
            | clampByte(d0 &+ (d0 &- d1) / 2) << 24
    }

    @inline(__always)
    private static func closest(_ top: UInt32, _ left: UInt32, _ corner: UInt32) -> UInt32 {
        let c0 = Int(corner & 255), c1 = Int((corner >> 8) & 255), c2 = Int((corner >> 16) & 255), c3 = Int((corner >> 24) & 255)
        let balance = (abs(Int(left & 255) &- c0) &- abs(Int(top & 255) &- c0))
            &+ (abs(Int((left >> 8) & 255) &- c1) &- abs(Int((top >> 8) & 255) &- c1))
            &+ (abs(Int((left >> 16) & 255) &- c2) &- abs(Int((top >> 16) & 255) &- c2))
            &+ (abs(Int((left >> 24) & 255) &- c3) &- abs(Int((top >> 24) & 255) &- c3))
        return balance <= 0 ? top : left
    }

    private static func predict(_ pixels: inout [UInt32], _ width: Int, _ height: Int, _ bits: Int, _ modes: [UInt32]) {
        let tileColumns = blocks(width, bits)
        pixels[0] = add(pixels[0], black)
        for index in 1..<width { pixels[index] = add(pixels[index], pixels[index &- 1]) }
        for row in 1..<height {
            let start = row &* width
            pixels[start] = add(pixels[start], pixels[start &- width])
            var left = pixels[start]
            var column = 1
            let above = start &- width
            let rowTile = (row >> bits) &* tileColumns
            while column < width {
                let stop = min(width, ((column >> bits) &+ 1) << bits)
                let columns = column..<stop
                @inline(__always) func fill(_ guess: (UInt32, Int) -> UInt32) {
                    for col in columns {
                        left = add(pixels[start &+ col], guess(left, above &+ col))
                        pixels[start &+ col] = left
                    }
                }
                switch (modes[rowTile &+ (column >> bits)] >> 8) & 15 {
                case 1: fill { left, _ in left }
                case 2: fill { pixels[$1] }
                case 3: fill { pixels[$1 &+ 1] }
                case 4: fill { pixels[$1 &- 1] }
                case 5: fill { average(average($0, pixels[$1 &+ 1]), pixels[$1]) }
                case 6: fill { average($0, pixels[$1 &- 1]) }
                case 7: fill { average($0, pixels[$1]) }
                case 8: fill { average(pixels[$1 &- 1], pixels[$1]) }
                case 9: fill { average(pixels[$1], pixels[$1 &+ 1]) }
                case 10: fill { average(average($0, pixels[$1 &- 1]), average(pixels[$1], pixels[$1 &+ 1])) }
                case 11: fill { closest(pixels[$1], $0, pixels[$1 &- 1]) }
                case 12: fill { select($0, pixels[$1], pixels[$1 &- 1]) }
                case 13: fill { clampAddSubtractHalf(average($0, pixels[$1]), pixels[$1 &- 1]) }
                default: fill { _, _ in black }
                }
                column = stop
            }
        }
    }

    private static func mixColors(_ pixels: inout [UInt32], _ width: Int, _ height: Int, _ bits: Int, _ factors: [UInt32]) {
        let columns = blocks(width, bits)
        let tileWidth = 1 << bits
        @inline(__always)
        func share(_ factor: Int32, _ color: UInt32) -> UInt32 {
            UInt32(bitPattern: (factor &* Int32(Int8(truncatingIfNeeded: color))) >> 5)
        }
        for row in 0..<height {
            let rowStart = row &* width
            let rowEnd = rowStart &+ width
            let rowTile = (row >> bits) &* columns
            for tile in 0..<columns {
                let factor = factors[rowTile &+ tile]
                let gToR = Int32(Int8(truncatingIfNeeded: factor))
                let gToB = Int32(Int8(truncatingIfNeeded: factor >> 8))
                let rToB = Int32(Int8(truncatingIfNeeded: factor >> 16))
                let start = rowStart &+ (tile << bits)
                let end = min(start &+ tileWidth, rowEnd)
                for index in start..<end {
                    let color = pixels[index]
                    let green = color >> 8
                    let red = ((color >> 16) &+ share(gToR, green)) & 255
                    let blue = (color &+ share(gToB, green) &+ share(rToB, red)) & 255
                    pixels[index] = (color & 0xFF00_FF00) | (red << 16) | blue
                }
            }
        }
    }

    private static func unpack(_ pixels: [UInt32], _ packedWidth: Int, _ width: Int, _ height: Int, _ bits: Int, _ colors: [UInt32]) -> [UInt32] {
        var result = [UInt32](repeating: 0, count: width * height)
        let depth = 8 >> bits
        let mask = UInt32((1 << depth) - 1)
        if bits == 0 {
            for index in result.indices { result[index] = colors[Int((pixels[index] >> 8) & 255)] }
            return result
        }
        let tileWidth = 1 << bits
        for row in 0..<height {
            let rowStart = row &* width
            let rowEnd = rowStart &+ width
            let packedRow = row &* packedWidth
            for place in 0..<packedWidth {
                var packed = (pixels[packedRow &+ place] >> 8) & 255
                let start = rowStart &+ (place << bits)
                let end = min(start &+ tileWidth, rowEnd)
                for index in start..<end {
                    result[index] = colors[Int(packed & mask)]
                    packed &>>= UInt32(depth)
                }
            }
        }
        return result
    }
}
