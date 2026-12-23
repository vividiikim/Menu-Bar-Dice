import Foundation

// MARK: - Pure dot bitmap (glyph geometry, no drawing)
//
// The Claude build modeled glyphs as a pure bitmap with
// scale/flip/rotate/invert/text operations, separately from
// image rendering. This app keeps its cached NSImage
// renderer and seven-segment Number digits exactly as they
// are; DotBitmap is the same pure geometry layer for the
// 5x7 dot glyphs, used by tests and available to any future
// renderer work. Out-of-bounds reads are false and writes
// are ignored, so composition never traps.

struct DotBitmap: Equatable {
    let width: Int
    let height: Int
    private(set) var pixels: [Bool]

    init(width: Int, height: Int) {
        self.width = max(0, width)
        self.height = max(0, height)
        self.pixels = Array(repeating: false, count: self.width * self.height)
    }

    init(rows: [String]) {
        let h = rows.count
        let w = rows.map { $0.count }.max() ?? 0
        self.init(width: w, height: h)
        for (y, row) in rows.enumerated() {
            for (x, ch) in row.enumerated() where ch == "1" {
                self[x, y] = true
            }
        }
    }

    subscript(x: Int, y: Int) -> Bool {
        get {
            guard x >= 0, y >= 0, x < width, y < height else { return false }
            return pixels[y * width + x]
        }
        set {
            guard x >= 0, y >= 0, x < width, y < height else { return }
            pixels[y * width + x] = newValue
        }
    }

    var onCount: Int { pixels.filter { $0 }.count }
    var isEmpty: Bool { onCount == 0 }

    /// OR-composite another bitmap at an offset; parts that
    /// fall outside are clipped.
    mutating func blit(_ other: DotBitmap, atX ox: Int, atY oy: Int) {
        for y in 0..<other.height {
            for x in 0..<other.width where other[x, y] {
                self[ox + x, oy + y] = true
            }
        }
    }

    func scaled(by factor: Int) -> DotBitmap {
        let f = max(1, factor)
        var out = DotBitmap(width: width * f, height: height * f)
        for y in 0..<height {
            for x in 0..<width where self[x, y] {
                for dy in 0..<f {
                    for dx in 0..<f {
                        out[x * f + dx, y * f + dy] = true
                    }
                }
            }
        }
        return out
    }

    func rotatedClockwise() -> DotBitmap {
        var out = DotBitmap(width: height, height: width)
        for y in 0..<height {
            for x in 0..<width where self[x, y] {
                out[height - 1 - y, x] = true
            }
        }
        return out
    }

    func flippedVertically() -> DotBitmap {
        var out = DotBitmap(width: width, height: height)
        for y in 0..<height {
            for x in 0..<width where self[x, y] {
                out[x, height - 1 - y] = true
            }
        }
        return out
    }

    func flippedHorizontally() -> DotBitmap {
        var out = DotBitmap(width: width, height: height)
        for y in 0..<height {
            for x in 0..<width where self[x, y] {
                out[width - 1 - x, y] = true
            }
        }
        return out
    }

    func inverted() -> DotBitmap {
        var out = DotBitmap(width: width, height: height)
        out.pixels = pixels.map { !$0 }
        return out
    }

    /// Tight bounding box of lit dots, nil when empty.
    func boundingBox() -> (x: Int, y: Int, w: Int, h: Int)? {
        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            for x in 0..<width where self[x, y] {
                minX = min(minX, x); minY = min(minY, y)
                maxX = max(maxX, x); maxY = max(maxY, y)
            }
        }
        guard maxX >= 0 else { return nil }
        return (minX, minY, maxX - minX + 1, maxY - minY + 1)
    }

    /// Alpha inversion: fill the bounding box (plus padding,
    /// clipped to the canvas) and punch the glyph out of it.
    /// An empty bitmap inverts to itself.
    func alphaInverted(padding: Int) -> DotBitmap {
        guard let box = boundingBox() else { return self }
        var out = DotBitmap(width: width, height: height)
        let x0 = max(0, box.x - padding)
        let y0 = max(0, box.y - padding)
        let x1 = min(width - 1, box.x + box.w - 1 + padding)
        let y1 = min(height - 1, box.y + box.h - 1 + padding)
        for y in y0...y1 {
            for x in x0...x1 where !self[x, y] {
                out[x, y] = true
            }
        }
        return out
    }

    /// 5x7 dot text: glyph width 5, one blank column between
    /// letters, height 7. Lowercase maps to uppercase;
    /// unknown characters fall back to a blank glyph.
    static func textWidth(_ text: String, scale: Int = 1,
                          spacing: Int = 1) -> Int {
        let count = text.count
        guard count > 0 else { return 0 }
        return (count * 5 + (count - 1) * spacing) * max(1, scale)
    }

    static func text(_ text: String, scale: Int = 1,
                     spacing: Int = 1) -> DotBitmap {
        let chars = Array(text.uppercased())
        guard !chars.isEmpty else { return DotBitmap(width: 0, height: 7) }
        var out = DotBitmap(width: textWidth(text, spacing: spacing),
                            height: 7)
        for (i, ch) in chars.enumerated() {
            let glyph = DotBitmap(rows: DotFont.glyphs[String(ch)] ?? DotFont.letterGlyph(ch))
            out.blit(glyph, atX: i * (5 + spacing), atY: 0)
        }
        return scale > 1 ? out.scaled(by: scale) : out
    }
}

extension DotFont {
    /// Pure bitmap form of a menu glyph ("Y", "UP", "D6", ...).
    static func bitmap(for symbol: String) -> DotBitmap {
        DotBitmap(rows: glyph(for: symbol))
    }
    static func supports(_ symbol: String) -> Bool {
        glyphs[symbol] != nil
            || (symbol.hasPrefix("D") && Int(symbol.dropFirst()) != nil)
    }
}
