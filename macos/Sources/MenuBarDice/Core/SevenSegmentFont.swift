import AppKit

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
