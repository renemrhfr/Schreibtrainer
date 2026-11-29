import CoreGraphics
import Foundation

/// One letter of the model hand, as pen strokes in writing order and direction.
/// Unit coordinates: baseline y = 0, x-height y = -1, ascender -1.8, descender +0.8, drawn upright
/// (the 7° slant is applied at layout time).
struct Glyph {
    let width: CGFloat
    let strokes: [[CGPoint]]
    /// Letter ends in an exit hook at the baseline that joins diagonally into the next letter.
    let joinsOut: Bool
}

/// A stroke of the laid-out model text in canvas coordinates.
struct TemplateStroke {
    var points: [CGPoint]
    var line: Int
    var isJoin: Bool
    /// Running index of the letter this stroke belongs to (a join belongs to the letter it leads into).
    var letter: Int = 0
}

/// User preference: model hand with or without joins (chapter IV always joins).
enum HandStyle {
    static let key = "joinedHand"
    static var joined: Bool { UserDefaults.standard.bool(forKey: key) }

    /// Left-handers write upright: the model uses 0° slant and slant direction isn't judged.
    static let leftHandedKey = "leftHanded"
    static var leftHanded: Bool { UserDefaults.standard.bool(forKey: leftHandedKey) }
}

/// Print-italic handwriting model: separate letters with small exit hooks, slightly slanted.
/// Joins are optional (in the tradition of Getty-Dubay / Barchowsky italic).
enum ItalicHand {
    static var slantDegrees: CGFloat { HandStyle.leftHanded ? 0 : 5 }
    static var slant: CGFloat { slantDegrees * .pi / 180 }
    /// Letters are drawn a bit wider and rounder than a calligraphic italic.
    static let widthScale: CGFloat = 1.15
    static let letterGap: CGFloat = 0.2
    static let spaceWidth: CGFloat = 0.8

    static let glyphs: [Character: Glyph] = build()

    static func glyph(_ c: Character) -> Glyph? { glyphs[c] }

    /// Average pen path length of a lowercase letter in x-heights. Converts pt/s into letters/s.
    static let averageLetterLength: CGFloat = {
        let letters = "abcdefghijklmnopqrstuvwxyz".compactMap { glyphs[$0] }
        let total = letters.reduce(0) { $0 + $1.strokes.reduce(0) { $0 + pathLength($1) } }
        return total / CGFloat(letters.count)
    }()

    /// Average advance of a lowercase letter in x-heights.
    static let averageLetterWidth: CGFloat = {
        let letters = "abcdefghijklmnopqrstuvwxyz".compactMap { glyphs[$0] }
        return letters.reduce(0) { $0 + $1.width } / CGFloat(letters.count) + letterGap
    }()

    /// Straight, mostly horizontal stroke (t/f crossbar, bars of A E F H, z top/bottom).
    static func isHorizontalBar(_ pts: [CGPoint]) -> Bool {
        guard let a = pts.first, let b = pts.last else { return false }
        let dx = abs(b.x - a.x), dy = abs(b.y - a.y)
        return dx > 0 && dy < dx * 0.25 && pathLength(pts) < dx * 1.1
    }

    static func pathLength(_ pts: [CGPoint]) -> CGFloat {
        guard pts.count > 1 else { return 0 }
        var l: CGFloat = 0
        for i in 1..<pts.count { l += hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y) }
        return l
    }

    // MARK: Layout

    /// Extra room before a joined letter so the join rises as a visible diagonal.
    static let joinExtra: CGFloat = 0.28

    static func joins(_ prev: Character?, _ ch: Character, joined: Bool) -> Bool {
        guard joined, let prev, let g = glyphs[prev], g.joinsOut, ch.isLowercase, glyphs[ch] != nil else { return false }
        return true
    }

    static func wordWidth<S: StringProtocol>(_ word: S, joined: Bool = HandStyle.joined) -> CGFloat {
        var w: CGFloat = 0
        var prev: Character?
        for (i, ch) in word.enumerated() {
            if i > 0 { w += letterGap }
            if joins(prev, ch, joined: joined) { w += joinExtra }
            w += glyphs[ch]?.width ?? spaceWidth
            prev = glyphs[ch] == nil ? nil : ch
        }
        return w
    }

    /// Lays out text on ruled lines (first baseline at 0.75 × lineSpacing), wrapping at word boundaries.
    static func layout(_ text: String, width: CGFloat, xHeight xh: CGFloat, lineSpacing: CGFloat,
                       margin: CGFloat, maxLines: Int = .max, joined: Bool = HandStyle.joined) -> [TemplateStroke] {
        let available = (width - 2 * margin) / xh - 1   // keep slant overhang inside the ruling
        var lines: [[Substring]] = [[]]
        var lineWidth: CGFloat = 0
        for word in text.split(separator: " ") {
            let ww = wordWidth(word, joined: joined)
            let add = (lines[lines.count - 1].isEmpty ? 0 : spaceWidth) + ww
            if lineWidth + add > available, !lines[lines.count - 1].isEmpty {
                lines.append([word]); lineWidth = ww
            } else {
                lines[lines.count - 1].append(word); lineWidth += add
            }
        }

        let shear = tan(slant)
        var result: [TemplateStroke] = []
        var letterIndex = 0
        for (li, lineWords) in lines.enumerated() where li < maxLines {
            let baseline = lineSpacing * 0.75 + CGFloat(li) * lineSpacing
            func map(_ p: CGPoint) -> CGPoint {
                CGPoint(x: margin + (p.x - p.y * shear) * xh, y: baseline + p.y * xh)
            }
            var cursor: CGFloat = 0
            for (wi, word) in lineWords.enumerated() {
                if wi > 0 { cursor += spaceWidth }
                var prevExit: CGPoint?
                var prev: Character?
                for (ci, ch) in word.enumerated() {
                    if ci > 0 { cursor += letterGap }
                    guard let g = glyphs[ch] else { cursor += spaceWidth; prevExit = nil; prev = nil; continue }
                    let joinsHere = joins(prev, ch, joined: joined)
                    if joinsHere { cursor += joinExtra }
                    prev = ch
                    if joinsHere, let exit = prevExit, let first = g.strokes.first?.first {
                        let target = CGPoint(x: first.x + cursor, y: first.y)
                        result.append(TemplateStroke(points: sampleLine(exit, target).map(map), line: li, isJoin: true, letter: letterIndex))
                    }
                    for s in g.strokes {
                        // Left-handers pull horizontal bars right to left instead of pushing them.
                        let ordered = HandStyle.leftHanded && isHorizontalBar(s) ? Array(s.reversed()) : s
                        result.append(TemplateStroke(points: ordered.map { map(CGPoint(x: $0.x + cursor, y: $0.y)) },
                                                     line: li, isJoin: false, letter: letterIndex))
                    }
                    letterIndex += 1
                    prevExit = g.joinsOut ? g.strokes[0].last.map { CGPoint(x: $0.x + cursor, y: $0.y) } : nil
                    cursor += g.width
                }
            }
        }
        return result
    }

    /// Number of lines `text` needs at the given width.
    static func lineCount(_ text: String, width: CGFloat, xHeight: CGFloat, margin: CGFloat, joined: Bool = HandStyle.joined) -> Int {
        let strokes = layout(text, width: width, xHeight: xHeight, lineSpacing: 100, margin: margin, joined: joined)
        return (strokes.map(\.line).max() ?? 0) + 1
    }

    // MARK: Path mini-language: "M x y L x y C x1 y1 x2 y2 x y", strokes separated by "|"

    private static func parse(_ s: String) -> [[CGPoint]] {
        s.split(separator: "|").map { sampleStroke(String($0)) }
    }

    private static func sampleLine(_ a: CGPoint, _ b: CGPoint) -> [CGPoint] {
        let n = max(2, Int(hypot(b.x - a.x, b.y - a.y) / 0.05))
        return (0...n).map { k in
            let t = CGFloat(k) / CGFloat(n)
            return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
        }
    }

    private static func sampleStroke(_ s: String) -> [CGPoint] {
        let tokens = s.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
        var pts: [CGPoint] = []
        var i = 0
        var cur = CGPoint.zero
        func num() -> CGFloat { defer { i += 1 }; return CGFloat(Double(tokens[i]) ?? 0) }
        while i < tokens.count {
            let cmd = tokens[i]; i += 1
            switch cmd {
            case "M":
                cur = CGPoint(x: num(), y: num()); pts.append(cur)
            case "L":
                let p = CGPoint(x: num(), y: num())
                pts.append(contentsOf: sampleLine(cur, p).dropFirst())
                cur = p
            case "C":
                let c1 = CGPoint(x: num(), y: num()), c2 = CGPoint(x: num(), y: num()), p = CGPoint(x: num(), y: num())
                for k in 1...16 {
                    let t = CGFloat(k) / 16, u = 1 - t
                    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                    pts.append(CGPoint(x: a * cur.x + b * c1.x + c * c2.x + d * p.x,
                                       y: a * cur.y + b * c1.y + c * c2.y + d * p.y))
                }
                cur = p
            default:
                break
            }
        }
        return pts
    }

    // MARK: Glyph definitions

    private static func build() -> [Character: Glyph] {
        var g: [Character: Glyph] = [:]
        func d(_ c: Character, _ w: CGFloat, _ join: Bool, _ path: String) {
            g[c] = Glyph(width: w, strokes: parse(path), joinsOut: join)
        }
        // Bowl shared by a d g q: start top right, counter-clockwise, back up to the top.
        let bowl = "M 0.55 -0.9 C 0.42 -1.05 0.08 -1.0 0.02 -0.5 C -0.02 -0.1 0.3 0.05 0.5 -0.35 L 0.58 -1.0"
        let exitHook = "C 0.5 0.02 0.62 0.02 0.72 -0.08"

        // Lowercase
        d("a", 0.74, true, "\(bowl) L 0.52 -0.15 \(exitHook)")
        d("b", 0.62, false, "M 0.18 -1.8 L 0 0 L 0.04 -0.5 C 0.1 -0.9 0.5 -1.1 0.55 -0.6 C 0.58 -0.15 0.3 0.05 0.02 -0.05")
        d("c", 0.58, true, "M 0.5 -0.88 C 0.38 -1.05 0.05 -1.0 0.02 -0.5 C 0 -0.05 0.35 0.05 0.55 -0.12")
        d("d", 0.74, true, "\(bowl.replacingOccurrences(of: "L 0.58 -1.0", with: "L 0.7 -1.8")) L 0.52 -0.15 \(exitHook)")
        d("e", 0.6, true, "M 0.05 -0.45 L 0.5 -0.62 C 0.55 -0.9 0.4 -1.02 0.28 -1.0 C 0.05 -0.97 -0.02 -0.5 0.05 -0.25 C 0.12 0.02 0.4 0.03 0.58 -0.12")
        d("f", 0.48, false, "M 0.55 -1.65 C 0.45 -1.85 0.18 -1.8 0.16 -1.4 L 0.08 0.6 C 0.05 0.85 -0.15 0.85 -0.22 0.7|M -0.08 -1 L 0.4 -1")
        d("g", 0.66, false, "\(bowl) L 0.5 0.5 C 0.45 0.85 0.1 0.85 0.0 0.6")
        d("h", 0.68, true, "M 0.18 -1.8 L 0 0 L 0.04 -0.55 C 0.1 -0.95 0.5 -1.1 0.5 -0.7 L 0.45 -0.15 C 0.44 0.02 0.56 0.02 0.66 -0.08")
        d("i", 0.34, true, "M 0.12 -0.95 L 0.05 -0.15 C 0.04 0.02 0.18 0.02 0.3 -0.08|M 0.18 -1.42 L 0.19 -1.38")
        d("j", 0.3, false, "M 0.15 -0.95 L 0.05 0.55 C 0.02 0.85 -0.25 0.85 -0.3 0.65|M 0.21 -1.42 L 0.22 -1.38")
        d("k", 0.64, true, "M 0.18 -1.8 L 0 0 L 0.04 -0.5 C 0.15 -0.9 0.5 -1.05 0.48 -0.75 C 0.45 -0.55 0.2 -0.5 0.08 -0.5 L 0.4 -0.15 C 0.45 -0.02 0.55 0.0 0.62 -0.08")
        d("l", 0.36, true, "M 0.2 -1.8 L 0.08 -0.15 C 0.07 0.02 0.2 0.02 0.32 -0.08")
        d("m", 0.98, true, "M 0.08 -1 L 0 0 L 0.04 -0.55 C 0.1 -0.95 0.42 -1.08 0.42 -0.7 L 0.36 0 L 0.4 -0.55 C 0.46 -0.95 0.8 -1.08 0.8 -0.7 L 0.75 -0.15 C 0.74 0.02 0.86 0.02 0.96 -0.08")
        d("n", 0.68, true, "M 0.08 -1 L 0 0 L 0.04 -0.55 C 0.1 -0.95 0.5 -1.1 0.5 -0.7 L 0.45 -0.15 C 0.44 0.02 0.56 0.02 0.66 -0.08")
        d("o", 0.62, false, "M 0.4 -1 C 0.05 -1 -0.02 -0.3 0.12 -0.08 C 0.25 0.08 0.55 0 0.58 -0.5 C 0.6 -0.9 0.5 -1 0.4 -1")
        d("p", 0.62, false, "M 0.1 -1 L -0.02 0.8 L 0.03 -0.5 C 0.1 -0.9 0.5 -1.1 0.55 -0.6 C 0.58 -0.15 0.3 0.05 0.04 -0.08")
        d("q", 0.62, false, "\(bowl) L 0.48 0.8")
        d("r", 0.5, false, "M 0.08 -1 L 0 0 L 0.04 -0.55 C 0.1 -0.95 0.35 -1.05 0.48 -0.9")
        d("s", 0.52, false, "M 0.45 -0.92 C 0.35 -1.05 0.05 -1.0 0.08 -0.78 C 0.1 -0.55 0.48 -0.5 0.48 -0.25 C 0.48 0.02 0.1 0.05 0.0 -0.1")
        d("t", 0.44, true, "M 0.2 -1.45 L 0.08 -0.15 C 0.07 0.02 0.2 0.02 0.34 -0.08|M -0.05 -1 L 0.4 -1")
        d("u", 0.72, true, "M 0.1 -1 L 0.04 -0.3 C 0.02 0.05 0.4 0.05 0.5 -0.45 L 0.56 -1 L 0.5 -0.15 C 0.49 0.02 0.61 0.02 0.71 -0.08")
        d("v", 0.58, false, "M 0 -1 L 0.25 0 L 0.55 -1")
        d("w", 0.86, false, "M 0 -1 L 0.2 0 L 0.42 -0.75 L 0.62 0 L 0.84 -1")
        d("x", 0.56, false, "M 0 -1 L 0.52 0|M 0.52 -1 L 0 0")
        d("y", 0.66, false, "M 0.1 -1 L 0.04 -0.3 C 0.02 0.05 0.4 0.05 0.5 -0.45 L 0.56 -1 L 0.45 0.5 C 0.4 0.85 0.05 0.85 -0.05 0.6")
        d("z", 0.56, false, "M 0.02 -1 L 0.5 -1 L 0 0 L 0.54 0")
        d("ß", 0.7, false, "M 0.05 0.6 L 0.15 -1.4 C 0.2 -1.85 0.62 -1.85 0.6 -1.45 C 0.58 -1.15 0.3 -1.1 0.3 -1.05 C 0.6 -0.95 0.68 -0.6 0.6 -0.3 C 0.52 0 0.25 0.05 0.1 -0.08")

        // Capitals (cap height 1.6)
        d("A", 0.82, false, "M 0 0 L 0.4 -1.6 L 0.8 0|M 0.18 -0.6 L 0.62 -0.6")
        d("B", 0.72, false, "M 0.08 -1.6 L 0 0|M 0.08 -1.6 C 0.6 -1.65 0.65 -0.85 0.05 -0.85 C 0.75 -0.85 0.7 0 0 0")
        d("C", 0.88, false, "M 0.85 -1.4 C 0.6 -1.7 0.05 -1.6 0.02 -0.8 C 0 -0.05 0.6 0.05 0.85 -0.2")
        d("D", 0.86, false, "M 0.08 -1.6 L 0 0|M 0.08 -1.6 C 0.95 -1.6 0.95 0 0 0")
        d("E", 0.68, false, "M 0.65 -1.6 L 0.08 -1.6 L 0 0 L 0.62 0|M 0.04 -0.82 L 0.5 -0.82")
        d("F", 0.66, false, "M 0.65 -1.6 L 0.08 -1.6 L 0 0|M 0.04 -0.82 L 0.5 -0.82")
        d("G", 0.92, false, "M 0.85 -1.4 C 0.6 -1.7 0.05 -1.6 0.02 -0.8 C 0 -0.05 0.6 0.05 0.82 -0.2 L 0.85 -0.7 L 0.5 -0.7")
        d("H", 0.84, false, "M 0.08 -1.6 L 0 0|M 0.78 -1.6 L 0.7 0|M 0.04 -0.82 L 0.74 -0.82")
        d("I", 0.3, false, "M 0.12 -1.6 L 0.04 0")
        d("J", 0.56, false, "M 0.45 -1.6 L 0.38 -0.2 C 0.35 0.05 0.05 0.05 0 -0.2")
        d("K", 0.74, false, "M 0.08 -1.6 L 0 0|M 0.7 -1.6 L 0.04 -0.7 L 0.7 0")
        d("L", 0.64, false, "M 0.08 -1.6 L 0 0 L 0.6 0")
        d("M", 1.0, false, "M 0 0 L 0.12 -1.6 L 0.48 -0.3 L 0.84 -1.6 L 0.92 0")
        d("N", 0.86, false, "M 0 0 L 0.1 -1.6 L 0.7 0 L 0.8 -1.6")
        d("O", 0.9, false, "M 0.45 -1.6 C -0.05 -1.6 -0.05 0 0.4 0 C 0.9 0 0.9 -1.6 0.45 -1.6")
        d("P", 0.72, false, "M 0.08 -1.6 L 0 0|M 0.08 -1.6 C 0.75 -1.6 0.75 -0.75 0.04 -0.75")
        d("Q", 0.92, false, "M 0.45 -1.6 C -0.05 -1.6 -0.05 0 0.4 0 C 0.9 0 0.9 -1.6 0.45 -1.6|M 0.5 -0.3 L 0.9 0.15")
        d("R", 0.74, false, "M 0.08 -1.6 L 0 0|M 0.08 -1.6 C 0.75 -1.6 0.75 -0.75 0.04 -0.75 L 0.35 -0.75 L 0.7 0")
        d("S", 0.76, false, "M 0.7 -1.4 C 0.55 -1.7 0.05 -1.65 0.1 -1.2 C 0.15 -0.8 0.72 -0.85 0.72 -0.4 C 0.72 0.05 0.15 0.05 0 -0.2")
        d("T", 0.84, false, "M 0.42 -1.6 L 0.34 0|M 0 -1.6 L 0.82 -1.6")
        d("U", 0.84, false, "M 0.05 -1.6 L 0.02 -0.5 C 0 0.05 0.7 0.05 0.72 -0.5 L 0.78 -1.6")
        d("V", 0.8, false, "M 0 -1.6 L 0.38 0 L 0.78 -1.6")
        d("W", 1.1, false, "M 0 -1.6 L 0.25 0 L 0.52 -1.2 L 0.78 0 L 1.05 -1.6")
        d("X", 0.76, false, "M 0 -1.6 L 0.7 0|M 0.72 -1.6 L 0 0")
        d("Y", 0.8, false, "M 0 -1.6 L 0.38 -0.8 L 0.78 -1.6|M 0.38 -0.8 L 0.32 0")
        d("Z", 0.8, false, "M 0.05 -1.6 L 0.75 -1.6 L 0 0 L 0.75 0")

        // Punctuation
        d(".", 0.2, false, "M 0.05 -0.04 L 0.06 0")
        d(",", 0.2, false, "M 0.08 -0.06 L 0 0.25")
        d(":", 0.2, false, "M 0.1 -0.84 L 0.11 -0.8|M 0.05 -0.04 L 0.06 0")
        d("-", 0.4, false, "M 0 -0.5 L 0.35 -0.5")
        d("!", 0.3, false, "M 0.15 -1.6 L 0.07 -0.4|M 0.05 -0.04 L 0.06 0")
        d("?", 0.66, false, "M 0 -1.35 C 0.05 -1.75 0.65 -1.75 0.6 -1.3 C 0.55 -0.95 0.25 -0.95 0.22 -0.45|M 0.2 -0.04 L 0.21 0")

        // Umlauts: base letter plus two dots, set right after the letter.
        for (u, base, x1, x2, y) in [("ä", "a", 0.2, 0.45, -1.4), ("ö", "o", 0.18, 0.42, -1.4), ("ü", "u", 0.2, 0.48, -1.4),
                                     ("Ä", "A", 0.25, 0.55, -1.95), ("Ö", "O", 0.28, 0.58, -1.95), ("Ü", "U", 0.25, 0.6, -1.95)] {
            guard let b = g[Character(base)] else { continue }
            let dots = parse("M \(x1) \(y) L \(x1 + 0.01) \(y + 0.04)|M \(x2) \(y) L \(x2 + 0.01) \(y + 0.04)")
            g[Character(u)] = Glyph(width: b.width, strokes: b.strokes + dots, joinsOut: b.joinsOut)
        }
        return g.mapValues { glyph in
            Glyph(width: glyph.width * widthScale,
                  strokes: glyph.strokes.map { $0.map { CGPoint(x: $0.x * widthScale, y: $0.y) } },
                  joinsOut: glyph.joinsOut)
        }
    }
}
