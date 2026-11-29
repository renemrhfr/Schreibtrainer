import PencilKit
import CoreGraphics

struct WritingFeedback {
    /// Trace lessons: mean distance of your ink to the model, in x-heights.
    var formDeviation: Double?
    var matchedStrokes = 0
    /// Strokes written against the model's direction (e.g. o clockwise).
    var reversedStrokes = 0
    /// Strokes added after you had already moved on (late i-dots, t-bars, umlauts, corrections).
    var backtracks = 0
    var strokeCount = 0
    var slantDegrees = 0.0
    var slantDeviation = 0.0
    var pressureP50 = 0.0
    var pressureP95 = 0.0
    /// Mean pressure of the last third of strokes divided by the first third.
    var pressureTrend = 1.0
    /// Pen-down writing speed in letters per second (model letter length).
    var lettersPerSecond = 0.0
    /// Copy/dictation lessons: share of characters the on-device recognizer read correctly.
    var legibility: Double?
    /// Typical gap between words divided by typical gap between letters (model hand: about 4).
    var spacingRatio: Double?
    /// Copy/dictation lessons: target words the recognizer did not read as written.
    var misreadWords: [(expected: String, read: String?)] = []

    /// Form: 0 x-heights deviation = 100, half an x-height or more = 0.
    var formScore: Double? { formDeviation.map { max(0, 1 - $0 / 0.5) * 100 } }

    /// Share of strokes written in model order and direction.
    var flowScore: Double {
        guard strokeCount > 0 else { return 100 }
        return max(0, 1 - Double(backtracks + reversedStrokes) / Double(strokeCount)) * 100
    }

    /// Main result (form when tracing, legibility otherwise) weighted 70 %, stroke flow 30 %.
    var score: Int {
        // Legibility squared: every misread letter costs noticeably (90 % read → 81 points).
        let main = formScore ?? legibility.map { $0 * $0 * 100 } ?? flowScore
        return Int((main * 0.7 + flowScore * 0.3).rounded())
    }

    func hints(baseline: PersonalBaseline) -> [String] {
        var h: [String] = []
        if !misreadWords.isEmpty {
            let list = misreadWords.prefix(4).map { w in
                w.read.map { "„\(w.expected)“ als „\($0)“" } ?? "„\(w.expected)“ nicht erkannt"
            }.joined(separator: ", ")
            h.append("Text weicht ab: \(list). Diese Wörter deutlicher bzw. vollständig schreiben.")
        }
        if backtracks > 0 {
            h.append("\(backtracks) Strich(e) nachträglich gesetzt (i-Punkt, t-Strich, Umlaut oder Korrektur). Direkt nach dem Buchstaben setzen.")
        }
        if reversedStrokes > 0 {
            h.append("\(reversedStrokes) Strich(e) in falscher Richtung. Schau dir „Vorschreiben“ an.")
        }
        if pressureTrend > 1.15 {
            h.append("Dein Druck ist im Lauf der Übung um \(Int((pressureTrend - 1) * 100)) % gestiegen – typisches Zeichen für Verkrampfung. Hand kurz ausschütteln.")
        }
        if let base = baseline.pressureP95, pressureP95 > base * 1.15 {
            h.append("Fester als dein üblicher Druck (+\(Int((pressureP95 / base - 1) * 100)) %).")
        }
        if let limit = baseline.speedLimit, lettersPerSecond > limit {
            h.append(String(format: "Schneller als dein Lesbarkeits-Tempo (%.1f statt max. %.1f Buchst./s).", lettersPerSecond, limit))
        }
        if let r = spacingRatio, r < 2 {
            h.append(String(format: "Wortlücken sind nur %.1f× so groß wie die Lücken zwischen Buchstaben. Buchstaben enger zusammen, zwischen Wörtern Platz für ein o.", r))
        }
        if HandStyle.leftHanded {
            if slantDegrees < -12 {
                h.append("Schrift kippt stark nach links (\(Int(-slantDegrees))°). Für Linkshänder ist aufrecht ideal – Papier bzw. iPad etwas im Uhrzeigersinn drehen.")
            }
        } else if slantDegrees < -2 {
            h.append("Schrift kippt nach links. Vorlage: \(Int(ItalicHand.slantDegrees))° nach rechts.")
        }
        if slantDeviation > (HandStyle.leftHanded ? 16 : 12) {
            h.append("Neigung schwankt stark (±\(Int(slantDeviation))°). Abstriche parallel zu den Hilfslinien.")
        }
        if h.isEmpty { h.append("Sauber – Reihenfolge, Richtung und Druck passen.") }
        return h
    }
}

enum StrokeAnalyzer {
    static func analyze(_ drawing: PKDrawing, template: [TemplateStroke]?, expectedWords: Int? = nil,
                        xHeight xh: CGFloat = Ruling.xHeight, lineSpacing ls: CGFloat = Ruling.lineSpacing) -> WritingFeedback {
        var fb = WritingFeedback()
        let strokes = drawing.strokes
        guard !strokes.isEmpty else { return fb }
        fb.strokeCount = strokes.count

        // Pressure distribution and speed
        var forces: [Double] = []
        var strokeMeans: [Double] = []
        var totalLength: CGFloat = 0
        var penDown: TimeInterval = 0
        for stroke in strokes {
            var prev: CGPoint?
            var sum = 0.0, n = 0.0
            for p in stroke.path {
                forces.append(Double(p.force)); sum += Double(p.force); n += 1
                if let prev { totalLength += hypot(p.location.x - prev.x, p.location.y - prev.y) }
                prev = p.location
            }
            if n > 0 { strokeMeans.append(sum / n) }
            penDown += stroke.path.last?.timeOffset ?? 0
        }
        forces.sort()
        fb.pressureP50 = percentile(forces, 0.5)
        fb.pressureP95 = percentile(forces, 0.95)
        if strokeMeans.count >= 6 {
            let third = strokeMeans.count / 3
            let first = strokeMeans.prefix(third).reduce(0, +) / Double(third)
            let last = strokeMeans.suffix(third).reduce(0, +) / Double(third)
            if first > 0 { fb.pressureTrend = last / first }
        }
        if penDown > 0 {
            fb.lettersPerSecond = Double(totalLength / CGFloat(penDown) / (ItalicHand.averageLetterLength * xh))
        }

        // Backtracks: a stroke that lands clearly left of where you had already written on that line.
        let backtrackDistance = 2 * ItalicHand.averageLetterWidth * xh
        var rightmost: [Int: CGFloat] = [:]
        for stroke in strokes {
            let b = stroke.renderBounds
            let line = Int(floor((b.midY - ls * 0.75 + ls * 0.6) / ls))
            if let r = rightmost[line], b.maxX < r - backtrackDistance { fb.backtracks += 1 }
            rightmost[line] = max(rightmost[line] ?? -.infinity, b.maxX)
        }

        // Trace lessons: form deviation and stroke direction against the model.
        if let template, !template.isEmpty {
            let boxes = template.map { boundingBox($0.points).insetBy(dx: -xh, dy: -xh) }
            var deviations: [CGFloat] = []
            for stroke in strokes {
                let pts = sample(stroke.path.map(\.location), max: 20)
                guard !pts.isEmpty else { continue }
                let ub = boundingBox(pts)
                var best: (idx: Int, dist: CGFloat)?
                var pointMins = [CGFloat](repeating: .infinity, count: pts.count)
                for (ti, t) in template.enumerated() where boxes[ti].intersects(ub) {
                    var total: CGFloat = 0
                    for (pi, p) in pts.enumerated() {
                        let d = t.points.reduce(CGFloat.infinity) { min($0, hypot($1.x - p.x, $1.y - p.y)) }
                        pointMins[pi] = min(pointMins[pi], d)
                        total += d
                    }
                    let mean = total / CGFloat(pts.count)
                    if mean < (best?.dist ?? .infinity) { best = (ti, mean) }
                }
                deviations.append(contentsOf: pointMins.filter { $0.isFinite })

                // Direction: only for strokes that clearly follow one model stroke of real length.
                guard let best, best.dist < xh * 0.35, ItalicHand.pathLength(pts) > xh * 0.3 else { continue }
                let t = template[best.idx].points
                guard let ts = t.first, let te = t.last, let us = pts.first, let ue = pts.last,
                      ItalicHand.pathLength(t) > xh * 0.4 else { continue }
                fb.matchedStrokes += 1
                // Left-handers may pull or push horizontal bars; both directions count as correct.
                if HandStyle.leftHanded && ItalicHand.isHorizontalBar(t) { continue }
                let forward = dist(us, ts) + dist(ue, te)
                let backward = dist(us, te) + dist(ue, ts)
                if backward < forward * 0.6 { fb.reversedStrokes += 1 }
            }
            if !deviations.isEmpty {
                fb.formDeviation = Double(deviations.reduce(0, +) / CGFloat(deviations.count) / xh)
            }
        }

        // Word vs. letter spacing: merge each line's ink into horizontal clusters and compare the gaps.
        if let words = expectedWords, words >= 2 {
            var ranges: [Int: [(CGFloat, CGFloat)]] = [:]
            for stroke in strokes {
                let b = stroke.renderBounds
                guard max(b.width, b.height) > xh * 0.35 else { continue }   // ignore dots
                let line = Int(floor((b.midY - ls * 0.75 + ls * 0.6) / ls))
                ranges[line, default: []].append((b.minX, b.maxX))
            }
            var gaps: [CGFloat] = []
            for (_, rs) in ranges {
                var clusters: [(CGFloat, CGFloat)] = []
                for r in rs.sorted(by: { $0.0 < $1.0 }) {
                    if let last = clusters.last, r.0 <= last.1 {
                        clusters[clusters.count - 1].1 = max(last.1, r.1)
                    } else {
                        clusters.append(r)
                    }
                }
                for i in 1..<max(1, clusters.count) { gaps.append(clusters[i].0 - clusters[i - 1].1) }
            }
            let wordGaps = words - ranges.count
            if wordGaps > 0, gaps.count >= wordGaps + 3 {
                let sorted = gaps.sorted(by: >)
                let wordMedian = sorted[wordGaps / 2]
                let letters = Array(sorted.dropFirst(wordGaps))
                let letterMedian = letters[letters.count / 2]
                if letterMedian > 0 { fb.spacingRatio = Double(wordMedian / letterMedian) }
            }
        }

        // Slant of downstrokes
        var angles: [Double] = []
        for stroke in strokes {
            let pts = stroke.path.map(\.location)
            guard pts.count > 4 else { continue }
            var i = 0
            while i < pts.count - 1 {
                var j = i + 1
                while j < pts.count && pts[j].y >= pts[j - 1].y { j += 1 }
                let dy = pts[j - 1].y - pts[i].y
                // Only near-straight downstrokes: curves (o, c, s) would inflate the spread.
                let chord = hypot(pts[j - 1].x - pts[i].x, dy)
                let arc = ItalicHand.pathLength(Array(pts[i..<j]))
                if dy > xh * 0.45, arc > 0, chord / arc > 0.92 {
                    let dx = pts[i].x - pts[j - 1].x
                    angles.append(atan2(Double(dx), Double(dy)) * 180 / .pi)
                }
                i = j
            }
        }
        if !angles.isEmpty {
            // Median and scaled median absolute deviation: a few outliers (connectors, flourishes,
            // a turned iPad shifting the whole set) must not read as "unsteady slant".
            let sorted = angles.sorted()
            let median = percentile(sorted, 0.5)
            fb.slantDegrees = median
            fb.slantDeviation = percentile(angles.map { abs($0 - median) }.sorted(), 0.5) * 1.4826
        }
        return fb
    }

    static func percentile(_ sorted: [Double], _ q: Double) -> Double {
        guard !sorted.isEmpty else { return 0 }
        return sorted[min(sorted.count - 1, Int(Double(sorted.count - 1) * q))]
    }

    private static func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    private static func sample(_ pts: [CGPoint], max n: Int) -> [CGPoint] {
        guard pts.count > n else { return pts }
        return (0..<n).map { pts[$0 * (pts.count - 1) / (n - 1)] }
    }

    private static func boundingBox(_ pts: [CGPoint]) -> CGRect {
        guard let f = pts.first else { return .null }
        var r = CGRect(origin: f, size: .zero)
        for p in pts { r = r.union(CGRect(origin: p, size: .zero)) }
        return r
    }
}

/// Your own reference values, derived from your practice history instead of fixed thresholds.
struct PersonalBaseline {
    static let pressureSessionsNeeded = 5
    static let speedSamplesNeeded = 8

    /// Your typical peak pressure (median of per-exercise 95th percentiles). nil while calibrating.
    var pressureP95: Double?
    var pressureSessions = 0
    /// Speed (letters/s) above which your legibility drops beyond its normal spread. nil if not (yet) found.
    var speedLimit: Double?
    var speedSamples = 0
    /// Points for the speed/legibility chart.
    var speedPoints: [(speed: Double, legibility: Double)] = []

    static let empty = PersonalBaseline()

    init() {}

    init(records: [PracticeRecord]) {
        let pressured = records.filter { $0.pressureP95 > 0 }.suffix(20)
        pressureSessions = pressured.count
        if pressured.count >= Self.pressureSessionsNeeded {
            pressureP95 = StrokeAnalyzer.percentile(pressured.map(\.pressureP95).sorted(), 0.5)
        }

        let samples = records.compactMap { r -> (Double, Double)? in
            guard let acc = r.recognitionAccuracy, r.lettersPerSecond > 0 else { return nil }
            return (r.lettersPerSecond, acc)
        }
        speedPoints = samples.map { (speed: $0.0, legibility: $0.1) }
        speedSamples = samples.count
        guard samples.count >= Self.speedSamplesNeeded else { return }

        // Linear fit legibility ~ speed. If legibility falls with speed, the limit is where the fit drops
        // one residual standard deviation below your average legibility at your slower half of samples.
        let n = Double(samples.count)
        let mx = samples.map(\.0).reduce(0, +) / n
        let my = samples.map(\.1).reduce(0, +) / n
        let sxy = samples.reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) }
        let sxx = samples.reduce(0) { $0 + pow($1.0 - mx, 2) }
        guard sxx > 0 else { return }
        let slope = sxy / sxx
        let intercept = my - slope * mx
        guard slope < 0 else { return }
        let residualSD = sqrt(samples.reduce(0) { $0 + pow($1.1 - (intercept + slope * $1.0), 2) } / n)
        let slow = samples.sorted { $0.0 < $1.0 }.prefix(samples.count / 2)
        let slowLegibility = slow.map(\.1).reduce(0, +) / Double(slow.count)
        let limit = (slowLegibility - residualSD - intercept) / slope
        let speeds = samples.map(\.0)
        if let lo = speeds.min(), let hi = speeds.max() {
            speedLimit = min(max(limit, lo), hi * 1.5)
        }
    }
}
