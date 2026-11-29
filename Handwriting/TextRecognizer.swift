import Vision
import PencilKit
import UIKit

enum TextRecognizer {
    /// Renders the drawing and runs on-device Vision text recognition (German).
    static func recognize(_ drawing: PKDrawing) async -> String {
        guard !drawing.strokes.isEmpty else { return "" }
        let bounds = drawing.bounds.insetBy(dx: -20, dy: -20)
        var image = UIImage()
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            image = drawing.image(from: bounds, scale: 2)
        }
        guard let cg = flattened(image).cgImage else { return "" }

        return await withCheckedContinuation { cont in
            let request = VNRecognizeTextRequest { req, _ in
                let lines = (req.results as? [VNRecognizedTextObservation] ?? [])
                    .sorted { $0.boundingBox.minY > $1.boundingBox.minY }
                    .compactMap { $0.topCandidates(1).first?.string }
                cont.resume(returning: lines.joined(separator: " "))
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["de-DE"]
            request.usesLanguageCorrection = false   // judge the writing, not the dictionary
            DispatchQueue.global(qos: .userInitiated).async {
                do { try VNImageRequestHandler(cgImage: cg).perform([request]) }
                catch { cont.resume(returning: "") }
            }
        }
    }

    /// Ink on white background (Vision prefers opaque images).
    private static func flattened(_ image: UIImage) -> UIImage {
        let r = UIGraphicsImageRenderer(size: image.size, format: { let f = UIGraphicsImageRendererFormat(); f.scale = image.scale; f.opaque = true; return f }())
        return r.image { ctx in
            UIColor.white.setFill(); ctx.fill(CGRect(origin: .zero, size: image.size))
            image.draw(at: .zero)
        }
    }

    /// Character-level similarity 0…1 (Levenshtein, case-insensitive).
    static func similarity(_ a: String, _ b: String) -> Double {
        let x = Array(a.lowercased().filter { !$0.isWhitespace })
        let y = Array(b.lowercased().filter { !$0.isWhitespace })
        if x.isEmpty && y.isEmpty { return 1 }
        var prev = Array(0...y.count)
        for i in 1...max(1, x.count) where !x.isEmpty {
            var cur = [i] + Array(repeating: 0, count: y.count)
            for j in stride(from: 1, through: y.count, by: 1) {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1))
            }
            prev = cur
        }
        let dist = x.isEmpty ? y.count : prev[y.count]
        return max(0, 1 - Double(dist) / Double(max(x.count, y.count)))
    }

    /// Target words that were not read as written, paired with what the recognizer read in their place.
    static func misreadWords(target: String, recognized: String) -> [(expected: String, read: String?)] {
        func norm(_ w: Substring) -> String { w.lowercased().filter { $0.isLetter || $0.isNumber } }
        let t = target.split(whereSeparator: \.isWhitespace).filter { !norm($0).isEmpty }
        let r = recognized.split(whereSeparator: \.isWhitespace).filter { !norm($0).isEmpty }
        if t.count == r.count {
            return zip(t, r).compactMap { norm($0) == norm($1) ? nil : (String($0), String($1)) }
        }
        var pool = r.map(norm)
        var out: [(expected: String, read: String?)] = []
        for w in t {
            if let i = pool.firstIndex(of: norm(w)) { pool.remove(at: i) } else { out.append((String(w), nil)) }
        }
        return out
    }

    /// Aligns target and recognized text (letters only) and reports per target letter whether it was read correctly.
    static func letterResults(target: String, recognized: String) -> [(letter: Character, correct: Bool)] {
        let x = Array(target.lowercased().filter(\.isLetter))
        let y = Array(recognized.lowercased().filter(\.isLetter))
        guard !x.isEmpty else { return [] }
        let n = x.count, m = y.count
        var dp = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in 0...n { dp[i][0] = i }
        for j in 0...m { dp[0][j] = j }
        if n > 0 && m > 0 {
            for i in 1...n {
                for j in 1...m {
                    dp[i][j] = min(dp[i - 1][j] + 1, dp[i][j - 1] + 1, dp[i - 1][j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1))
                }
            }
        }
        var result: [(Character, Bool)] = []
        var i = n, j = m
        while i > 0 {
            if j > 0, dp[i][j] == dp[i - 1][j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1) {
                result.append((x[i - 1], x[i - 1] == y[j - 1])); i -= 1; j -= 1
            } else if j > 0, dp[i][j] == dp[i][j - 1] + 1 {
                j -= 1
            } else {
                result.append((x[i - 1], false)); i -= 1
            }
        }
        return result.reversed().map { (letter: $0.0, correct: $0.1) }
    }
}
