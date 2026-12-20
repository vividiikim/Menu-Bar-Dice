import AppKit

/// 5x7 dot font drawn in code, integer scale, no interpolation (spec §0).
enum DotFont {
    static let glyphs: [String: [String]] = [
        "Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
        "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
        "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
        "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
        "2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
        "3": ["01110", "10001", "00001", "00110", "00001", "10001", "01110"],
        "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
        "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
        "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
        "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
        "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
        "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
        "UP": ["00100", "01110", "10101", "00100", "00100", "00100", "00100"],
        "DOWN": ["00100", "00100", "00100", "00100", "10101", "01110", "00100"],
        "LEFT": ["00010", "00100", "01000", "11111", "01000", "00100", "00010"],
        "RIGHT": ["01000", "00100", "00010", "11111", "00010", "00100", "01000"],
        "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
        "X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
        " ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
    ]

    /// Dice pips only (no border): the square frame is drawn by MenuBarRenderer,
    /// and the menu-bar dice itself is drawn as large pips inside that frame.
    static func diceGlyph(_ face: Int) -> [String] {
        var grid = Array(repeating: Array(repeating: Character("0"), count: 5), count: 7)
        let pips: [Int: [(Int, Int)]] = [
            1: [(2, 3)],
            2: [(1, 1), (3, 5)],
            3: [(1, 1), (2, 3), (3, 5)],
            4: [(1, 1), (3, 1), (1, 5), (3, 5)],
            5: [(1, 1), (3, 1), (2, 3), (1, 5), (3, 5)],
            6: [(1, 1), (3, 1), (1, 3), (3, 3), (1, 5), (3, 5)],
        ]
        for (x, y) in pips[face] ?? [] { grid[y][x] = "1" }
        return grid.map { String($0) }
    }

    static func glyph(for symbol: String) -> [String] {
        if symbol.hasPrefix("D"), let face = Int(symbol.dropFirst()) { return diceGlyph(face) }
        return glyphs[symbol] ?? glyphs[" "]!
    }

    /// Number digits do NOT use this 5x7 dot font: they use the
    /// seven-segment LED font below (see SevenSegmentFont/drawDigits).
    /// The digit glyphs above remain only for dot-font text (About).
}


/// Seven-segment LED digits, drawn in code as pointed segment
/// polygons — no font file is bundled or loaded, so the menu-bar
/// Number digits look the same on every Mac. Used ONLY for the
/// Number mode digits, in every state (rolling, decelerating,
/// settled, idle), so moving and settled digits never differ.
/// Segments are named in the standard layout:
///      a
///    f   b
///      g
///    e   c
///      d
enum SevenSegmentFont {
    enum Segment: Hashable { case a, b, c, d, e, f, g }
    static let segments: [String: Set<Segment>] = [
        "0": [.a, .b, .c, .d, .e, .f],
        "1": [.b, .c],
        "2": [.a, .b, .g, .e, .d],
        "3": [.a, .b, .g, .c, .d],
        "4": [.f, .g, .b, .c],
        "5": [.a, .f, .g, .c, .d],
        "6": [.a, .f, .g, .e, .c, .d],
        "7": [.a, .b, .c],
        "8": [.a, .b, .c, .d, .e, .f, .g],
        "9": [.a, .b, .c, .d, .f, .g],
    ]
}

struct RenderState: Hashable {
    var symbols: [String] = ["Y"]       // 1 or 2 glyphs
    var alpha: Double = 1
    var inverted: Bool = false
    var stripes: Bool = false
    var stripeVertical: Bool = true
    var stripeOffset: Double = 0
    var squashX: Double = 1             // Left/Right card flip (around vertical axis)
    var squashY: Double = 1             // Up/Down card flip (around horizontal axis)
    var pulse: Double = 0             // reaction grow-shrink amount 0...1
    var shakeOffsetX: Double = 0      // stage-effect whole-tile shake (pt)
    var shakeOffsetY: Double = 0
}

enum MenuBarRenderer {
    // Every mode is the same square tile: one square frame, Number
    // included (seven-segment LED digits fit the square). The dice face is
    // only large pips inside that square frame. The image is 24pt
    // wide (frame still 19pt, centered) purely so the stage shake
    // (max offset 0.9pt on either axis) has room to travel without
    // clipping; at rest the extra width is transparent margin.
    static let imageSize = NSSize(width: 24, height: 22)
    static let frameSide: CGFloat = 19

    // Image cache: the render tick runs at 60 fps, but in most
    // modes the visible symbol only changes 8-28 times a second
    // (and not at all while idle/settled). Discrete states —
    // symbol, inversion, shake offset — repeat exactly, so their
    // images are cached and reused instead of redrawn every tick.
    // Continuous effects (reaction pulse, arrow squash, penalty
    // blink alpha) take a new value every frame; those bypass the
    // cache and draw fresh, so every effect looks exactly as
    // before. Main-thread only (all rendering happens there).
    private static var imageCache: [RenderState: NSImage] = [:]
    private static let imageCacheLimit = 512

    static func image(_ state: RenderState) -> NSImage {
        var state = state
        if state.symbols.isEmpty { state.symbols = [" "] }
        // Stripe fields only matter when stripes are on (they are
        // currently always off); normalize them so the ever-moving
        // stripeOffset cannot defeat the cache key.
        if !state.stripes {
            state.stripeOffset = 0
            state.stripeVertical = true
        }
        // Stripes move continuously, so they must never enter
        // the discrete-state cache (one image per frame).
        let cacheable = !state.stripes && state.pulse == 0 && state.alpha == 1
            && state.squashX == 1 && state.squashY == 1
        if cacheable, let cached = imageCache[state] { return cached }
        let size = imageSize
        let image = NSImage(size: size)
        image.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .none

        // Reaction pulse: the whole square tile grows then shrinks back.
        // No shaking, no other reaction motion.
        let pulse = CGFloat(min(1, max(0, state.pulse)))
        let border: CGFloat = 1.5 + 1.0 * pulse // pulse thickens the border hard
        let glyphCount = max(1, state.symbols.count)
        var side = frameSide + 2.8 * pulse // grows almost to the 22pt tile edge
        // Keep the whole tile inside the image while shaking
        // instead of clipping the border (travel stays exact).
        if state.shakeOffsetX != 0 || state.shakeOffsetY != 0 {
            side = min(side,
                       size.width - 2 * abs(CGFloat(state.shakeOffsetX)) - 0.2,
                       size.height - 2 * abs(CGFloat(state.shakeOffsetY)) - 0.2)
        }
        // Content margin: in every mode the inner glyphs keep a
        // small clear gap from the border, even at the pulse peak
        // (where the border thickens). The dot-glyph scale is
        // capped so a 5x7 glyph always fits inside the border
        // with at least `contentMargin` to spare on each side.
        let contentMargin: CGFloat = 1.2
        let innerSide = side - 2 * border
        let glyphScale: CGFloat = min(2 * (1 + 0.25 * pulse),
                                      (innerSide - 2 * contentMargin) / 7,
                                      (innerSide - 2 * contentMargin) / 5)
        // Stage-effect shake moves the whole tile (frame and glyph
        // together), not just the border, so it is clearly visible.
        let frame = NSRect(x: (size.width - side) / 2 + CGFloat(state.shakeOffsetX),
                           y: (size.height - side) / 2 + CGFloat(state.shakeOffsetY),
                           width: side, height: side)
        let inner = frame.insetBy(dx: border, dy: border)

        let isDigits = glyphCount > 1
        let contentDotsW: CGFloat = isDigits ? 7 : 5
        let contentRows: CGFloat = 7
        let contentW = contentDotsW * glyphScale * CGFloat(state.squashX)
        let contentH = contentRows * glyphScale * CGFloat(state.squashY)
        let originX = frame.midX - contentW / 2
        let originY = frame.midY - contentH / 2

        func dot(_ dx: Int, _ dy: Int, alpha: Double) {
            // dy 0 = top row
            let x = originX + CGFloat(dx) * glyphScale * CGFloat(state.squashX)
            let w = max(0.8, glyphScale * CGFloat(state.squashX))
            let y = originY + (contentRows - 1 - CGFloat(dy)) * glyphScale * CGFloat(state.squashY)
            NSColor.black.withAlphaComponent(alpha).setFill()
            NSRect(x: x, y: y, width: w, height: glyphScale * CGFloat(state.squashY)).fill()
        }

        // Number digits in a seven-segment LED font
        // (SevenSegmentFont, pointed segment polygons drawn in
        // code). This is the single drawing path for Number in
        // every state: rolling, decelerating, settled and idle
        // all pass two digit symbols through here, so the moving
        // digits and the settled digits are the same font. Fixed
        // digit size keeps both reels the same width while
        // moving, so the pair does not jitter sideways. Same
        // color/alpha as the border; sized to keep a clear
        // margin inside the square frame (pair 12.8x11pt in the
        // 16pt interior at rest, ~1.6pt side margin), growing
        // slightly with the reaction pulse. In inverted frames
        // the destinationOut pass below punches the digits out.
        func drawDigits(alpha: Double) {
            let grow = 1 + 0.05 * pulse
            let digitW: CGFloat = 5.6 * grow
            let digitH: CGFloat = 11 * grow
            let gap: CGFloat = 1.6 * grow
            let thickness: CGFloat = 1.35 * grow
            let totalW = digitW * 2 + gap
            let originX = frame.midX - totalW / 2
            let originY = frame.midY - digitH / 2
            NSColor.black.withAlphaComponent(alpha).setFill()

            func polygon(_ points: [NSPoint]) {
                let path = NSBezierPath()
                path.move(to: points[0])
                for point in points.dropFirst() { path.line(to: point) }
                path.close()
                path.fill()
            }
            // Horizontal segment with pointed ends, occupying
            // x...x+w and y...y+thickness.
            func horizontal(x: CGFloat, y: CGFloat) {
                let t = thickness
                polygon([
                    NSPoint(x: x + 0.15, y: y + t / 2),
                    NSPoint(x: x + t * 0.65, y: y + t),
                    NSPoint(x: x + digitW - t * 0.65, y: y + t),
                    NSPoint(x: x + digitW - 0.15, y: y + t / 2),
                    NSPoint(x: x + digitW - t * 0.65, y: y),
                    NSPoint(x: x + t * 0.65, y: y),
                ])
            }
            // Vertical segment with pointed ends, occupying
            // x...x+thickness and y...y+h.
            func vertical(x: CGFloat, y: CGFloat, h: CGFloat) {
                let t = thickness
                polygon([
                    NSPoint(x: x + t / 2, y: y + 0.15),
                    NSPoint(x: x + t, y: y + t * 0.65),
                    NSPoint(x: x + t, y: y + h - t * 0.65),
                    NSPoint(x: x + t / 2, y: y + h - 0.15),
                    NSPoint(x: x, y: y + h - t * 0.65),
                    NSPoint(x: x, y: y + t * 0.65),
                ])
            }

            for (gi, symbol) in state.symbols.enumerated() {
                guard let lit = SevenSegmentFont.segments[symbol] else { continue }
                let x = originX + CGFloat(gi) * (digitW + gap)
                let y = originY
                let halfH = digitH / 2
                if lit.contains(.a) { horizontal(x: x, y: y + digitH - thickness) }
                if lit.contains(.g) { horizontal(x: x, y: y + halfH - thickness / 2) }
                if lit.contains(.d) { horizontal(x: x, y: y) }
                if lit.contains(.f) { vertical(x: x, y: y + halfH, h: halfH) }
                if lit.contains(.b) { vertical(x: x + digitW - thickness, y: y + halfH, h: halfH) }
                if lit.contains(.e) { vertical(x: x, y: y, h: halfH) }
                if lit.contains(.c) { vertical(x: x + digitW - thickness, y: y, h: halfH) }
            }
        }

        if state.inverted {
            // Fill the frame interior, then punch the content out of it.
            // The square border itself always stays.
            NSColor.black.withAlphaComponent(state.alpha).setFill()
            inner.fill()
            NSGraphicsContext.current?.compositingOperation = .destinationOut
        }

        let diceFace: Int? = (glyphCount == 1 && state.symbols[0].hasPrefix("D"))
            ? Int(state.symbols[0].dropFirst()) : nil

        if state.stripes {
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: inner).setClip()
            drawStripes(originX: inner.minX, originY: inner.minY,
                        width: inner.width, height: inner.height,
                        vertical: state.stripeVertical, offset: state.stripeOffset,
                        scale: glyphScale, alpha: state.alpha)
            NSGraphicsContext.restoreGraphicsState()
        } else if let face = diceFace {
            drawDicePips(face: face, frame: frame,
                         pipSize: 3 + 1.5 * pulse, alpha: state.alpha)
        } else if glyphCount == 1, ["UP", "DOWN", "LEFT", "RIGHT"].contains(state.symbols[0]) {
            drawTriangleArrow(state.symbols[0], in: inner, squashX: CGFloat(state.squashX),
                              squashY: CGFloat(state.squashY), alpha: state.alpha)
        } else if glyphCount == 1, state.symbols[0] == "O" || state.symbols[0] == "X" {
            drawOX(state.symbols[0], in: inner, alpha: state.alpha, pulse: pulse)
        } else if isDigits {
            drawDigits(alpha: state.alpha)
        } else {
            for (gi, symbol) in state.symbols.enumerated() {
                let rows = DotFont.glyph(for: symbol)
                for (dy, row) in rows.enumerated() {
                    for (dx, ch) in row.enumerated() where ch == "1" {
                        dot(gi * 6 + dx, dy, alpha: state.alpha)
                    }
                }
            }
        }

        // Square app frame, always on top and always square for single modes.
        NSGraphicsContext.current?.compositingOperation = .sourceOver
        NSColor.black.withAlphaComponent(state.alpha).setStroke()
        let framePath = NSBezierPath(rect: frame.insetBy(dx: border / 2, dy: border / 2))
        framePath.lineWidth = border
        framePath.stroke()

        image.unlockFocus()
        image.isTemplate = true // alpha-only, follows system appearance
        if cacheable {
            // Bounded: every discrete combination (symbols x
            // inversion x shake positions) is only a few hundred
            // small images; clear rather than grow without limit.
            if imageCache.count >= imageCacheLimit { imageCache.removeAll() }
            imageCache[state] = image
        }
        return image
    }

    /// Large dice pips inside the square frame. Pip centers sit on a 3x3 grid
    /// across the 19pt frame, so the face fills the tile instead of shrinking
    /// into a small 5x7 glyph.
    private static func drawDicePips(face: Int, frame: NSRect, pipSize: CGFloat, alpha: Double) {
        let patterns: [Int: [(Int, Int)]] = [ // (column, row from top)
            1: [(1, 1)],
            2: [(0, 0), (2, 2)],
            3: [(0, 0), (1, 1), (2, 2)],
            4: [(0, 0), (2, 0), (0, 2), (2, 2)],
            5: [(0, 0), (2, 0), (1, 1), (0, 2), (2, 2)],
            6: [(0, 0), (2, 0), (0, 1), (2, 1), (0, 2), (2, 2)],
        ]
        let offsets: [CGFloat] = [0.30, 0.5, 0.70].map { frame.width * $0 } // inset: pips never touch the border
        NSColor.black.withAlphaComponent(alpha).setFill()
        for (col, row) in patterns[face] ?? [] {
            let cx = frame.minX + offsets[col]
            let cy = frame.maxY - offsets[row]
            NSRect(x: cx - pipSize / 2, y: cy - pipSize / 2,
                   width: pipSize, height: pipSize).fill()
        }
    }

    private static func drawStripes(originX: CGFloat, originY: CGFloat, width: CGFloat, height: CGFloat,
                                    vertical: Bool, offset: Double, scale: CGFloat, alpha: Double) {
        NSColor.black.withAlphaComponent(alpha).setFill()
        let period = scale * 2
        let shift = CGFloat(offset.truncatingRemainder(dividingBy: 2)) * scale
        if vertical {
            var x = originX - period + shift
            while x < originX + width {
                NSRect(x: max(x, originX), y: originY,
                       width: min(scale, originX + width - max(x, originX)), height: height).fill()
                x += period
            }
        } else {
            var y = originY - period + shift
            while y < originY + height {
                NSRect(x: originX, y: max(y, originY), width: width,
                       height: min(scale, originY + height - max(y, originY))).fill()
                y += period
            }
        }
    }

    /// O as a perfect circle (not the tall 5x7 oval glyph), X as diagonals
    /// of the same square, so the pair matches in size and weight.
    private static func drawOX(_ symbol: String, in rect: NSRect, alpha: Double,
                               pulse: CGFloat) {
        let side = min(rect.width, rect.height) * 0.72 // clear margin from the border
        let box = NSRect(x: rect.midX - side / 2, y: rect.midY - side / 2,
                         width: side, height: side)
        // Grow with the reaction pulse like border/pips/digits.
        let lineWidth: CGFloat = 2 + 0.5 * pulse
        NSColor.black.withAlphaComponent(alpha).setStroke()
        if symbol == "O" {
            let circle = NSBezierPath(ovalIn: box.insetBy(dx: lineWidth / 2, dy: lineWidth / 2))
            circle.lineWidth = lineWidth
            circle.stroke()
        } else {
            let inset = box.insetBy(dx: lineWidth / 2, dy: lineWidth / 2)
            let cross = NSBezierPath()
            cross.move(to: NSPoint(x: inset.minX, y: inset.minY))
            cross.line(to: NSPoint(x: inset.maxX, y: inset.maxY))
            cross.move(to: NSPoint(x: inset.minX, y: inset.maxY))
            cross.line(to: NSPoint(x: inset.maxX, y: inset.minY))
            cross.lineWidth = lineWidth
            cross.lineCapStyle = .butt
            cross.stroke()
        }
    }

    /// Arrow as a filled triangle head plus a thinner shaft.
    /// Left/Right compresses horizontally (squashX, flipping around a
    /// vertical axis); Up/Down compresses vertically (squashY, flipping
    /// around a horizontal axis) for the same rotating-card feel.
    private static func drawTriangleArrow(_ symbol: String, in rect: NSRect,
                                          squashX: CGFloat, squashY: CGFloat, alpha: Double) {
        let cx = rect.midX, cy = rect.midY
        let w = rect.width * squashX, h = rect.height * squashY
        NSColor.black.withAlphaComponent(alpha).setFill()
        let head = NSBezierPath()
        let shaft: NSRect
        switch symbol {
        case "UP":
            head.move(to: NSPoint(x: cx, y: cy + h * 0.38))
            head.line(to: NSPoint(x: cx - w * 0.27, y: cy + h * 0.02))
            head.line(to: NSPoint(x: cx + w * 0.27, y: cy + h * 0.02))
            shaft = NSRect(x: cx - w * 0.08, y: cy - h * 0.38, width: w * 0.16, height: h * 0.46)
        case "DOWN":
            head.move(to: NSPoint(x: cx, y: cy - h * 0.38))
            head.line(to: NSPoint(x: cx - w * 0.27, y: cy - h * 0.02))
            head.line(to: NSPoint(x: cx + w * 0.27, y: cy - h * 0.02))
            shaft = NSRect(x: cx - w * 0.08, y: cy - h * 0.04, width: w * 0.16, height: h * 0.46)
        case "LEFT":
            head.move(to: NSPoint(x: cx - w * 0.38, y: cy))
            head.line(to: NSPoint(x: cx - w * 0.02, y: cy + h * 0.27))
            head.line(to: NSPoint(x: cx - w * 0.02, y: cy - h * 0.27))
            shaft = NSRect(x: cx - w * 0.04, y: cy - h * 0.08, width: w * 0.46, height: h * 0.16)
        default: // RIGHT
            head.move(to: NSPoint(x: cx + w * 0.38, y: cy))
            head.line(to: NSPoint(x: cx + w * 0.02, y: cy + h * 0.27))
            head.line(to: NSPoint(x: cx + w * 0.02, y: cy - h * 0.27))
            shaft = NSRect(x: cx - w * 0.38, y: cy - h * 0.08, width: w * 0.46, height: h * 0.16)
        }
        head.close()
        head.fill()
        shaft.fill()
    }

    /// Large dice face for the About window, drawn exactly like the
    /// current menu-bar tile scaled up: same square border thickness
    /// ratio (1.5pt on the 19pt frame) and the same big pips inside.
    static func diceImage(face: Int = 5, side: CGFloat = 96) -> NSImage {
        let image = NSImage(size: NSSize(width: side, height: side))
        image.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .none
        let frame = NSRect(x: 2, y: 2, width: side - 4, height: side - 4)
        drawDicePips(face: face, frame: frame, pipSize: side * 0.16, alpha: 1)
        NSColor.black.setStroke()
        let lineWidth = frame.width * 1.5 / frameSide // menu border, scaled
        let border = NSBezierPath(rect: frame.insetBy(dx: lineWidth / 2, dy: lineWidth / 2))
        border.lineWidth = lineWidth
        border.stroke()
        image.unlockFocus()
        image.isTemplate = true
        return image
    }

    /// Dot-font text image for the About window (spec §9).
    static func textImage(_ text: String, scale: Int = 2) -> NSImage {
        let chars = Array(text.uppercased())
        let w = CGFloat(max(1, chars.count * 6 - 1) * scale)
        let h = CGFloat(7 * scale)
        let image = NSImage(size: NSSize(width: w, height: h))
        image.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .none
        // Letters beyond the menu glyph set fall back to a simple block pattern via hash,
        // so About text uses only characters we define below.
        for (i, ch) in chars.enumerated() {
            let rows = DotFont.glyphs[String(ch)] ?? DotFont.letterGlyph(ch)
            for (dy, row) in rows.enumerated() {
                for (dx, c) in row.enumerated() where c == "1" {
                    NSColor.black.setFill()
                    NSRect(x: CGFloat((i * 6 + dx) * scale), y: CGFloat((6 - dy) * scale),
                           width: CGFloat(scale), height: CGFloat(scale)).fill()
                }
            }
        }
        image.unlockFocus()
        image.isTemplate = true
        return image
    }
}

extension DotFont {
    static func letterGlyph(_ ch: Character) -> [String] {
        let letters: [Character: [String]] = [
            "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
            "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
            "C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
            "D": ["11100", "10010", "10001", "10001", "10001", "10010", "11100"],
            "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
            "F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
            "G": ["01110", "10001", "10000", "10111", "10001", "10001", "01111"],
            "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
            "I": ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
            "J": ["00111", "00010", "00010", "00010", "00010", "10010", "01100"],
            "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
            "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
            "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
            "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
            "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
            "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
            "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
            "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
            "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
            "V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
            "W": ["10001", "10001", "10001", "10101", "10101", "10101", "01010"],
            "X": ["10001", "01010", "00100", "00100", "00100", "01010", "10001"],
            ".": ["00000", "00000", "00000", "00000", "00000", "00000", "00100"],
            "-": ["00000", "00000", "00000", "01110", "00000", "00000", "00000"],
        ]
        return letters[ch] ?? glyphs[" "]!
    }
}
