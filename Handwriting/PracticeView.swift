import SwiftUI
import PencilKit
import SwiftData
import UIKit
import AVFoundation

/// Live pen values; only the meter views observe them, so the page doesn't re-render at 120 Hz.
@Observable
final class LiveMeters {
    var pressure: CGFloat = 0
    var lettersPerSecond: Double = 0
}

struct SpeedRound: Identifiable {
    let id = UUID()
    let number: Int
    let lettersPerSecond: Double
    let legibility: Double
}

struct PracticeView: View {
    let item: PracticeItem
    var stepLabel: String? = nil
    var nextLabel: String? = nil
    var onNext: (() -> Void)? = nil

    @Environment(\.modelContext) private var context
    @Query(sort: \PracticeRecord.date) private var records: [PracticeRecord]
    @Query private var letterStats: [LetterStat]

    @State private var drawing = PKDrawing()
    @State private var canvasID = UUID()
    @State private var store = TemplateStore()
    @State private var playing = false
    @State private var recentPosture: [CGFloat] = []
    @State private var hookWarning = false
    @State private var lastPostureHaptic = Date.distantPast
    @State private var meters = LiveMeters()
    @State private var tense = false
    @State private var tooFast = false
    @State private var overSince: Date?
    @State private var lastHaptic = Date.distantPast
    @State private var haptics = HapticCoach()
    @State private var baseline = PersonalBaseline.empty
    @State private var feedback: WritingFeedback?
    @State private var recognized: String?
    @State private var evaluating = false
    @State private var showText = true
    @State private var rounds: [SpeedRound] = []
    @State private var speaker = Speaker()
    @State private var stampCount = 0
    @AppStorage(HandStyle.key) private var joinedPreference = false
    @AppStorage(HandStyle.leftHandedKey) private var leftHanded = false

    /// Chapter IV practises joins; everywhere else your chosen style applies.
    private var joined: Bool { item.lessonID.hasPrefix("j") || joinedPreference }

    var body: some View {
        VStack(spacing: 0) {
            header
            postureBanner
            if item.kind != .trace { modelArea }
            WritingCanvas(drawing: $drawing,
                          templateText: item.kind == .trace ? repeated(item.text) : nil,
                          joined: joined,
                          leftHanded: leftHanded,
                          animateStrokeCount: firstRepetitionStrokes,
                          playing: $playing,
                          store: store,
                          onPressure: handlePressure,
                          onSpeed: handleSpeed,
                          onPosture: handlePosture,
                          squeezeEnabled: item.kind == .trace)
                .id(canvasID)
                .overlay(RoundedRectangle(cornerRadius: 4)
                    .stroke(tense ? Color.red.opacity(0.6) : tooFast ? Color.orange.opacity(0.6) : .clear, lineWidth: 6))
                .animation(.easeOut(duration: 0.2), value: tense)
                .animation(.easeOut(duration: 0.2), value: tooFast)
                .background(HapticAnchor(coach: haptics))
            if let feedback { resultPanel(feedback) }
        }
        .background(Theme.paper)
        .navigationTitle(stepLabel.map { "\($0) · \(item.title)" } ?? item.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.paperShade, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(stepLabel.map { "\($0) · \(item.title)" } ?? item.title)
                    .font(Theme.serif(.headline, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }
            ToolbarItemGroup {
                if item.kind == .trace {
                    Button { playing.toggle() } label: {
                        Label(playing ? "Stopp" : "Vorschreiben", systemImage: playing ? "stop.circle" : "play.circle")
                    }
                }
                Button { clear() } label: { Label("Löschen", systemImage: "trash") }
                Button { Task { await evaluate() } } label: { Label("Auswerten", systemImage: "checkmark.seal") }
                    .disabled(drawing.strokes.isEmpty || evaluating)
            }
        }
        .onAppear {
            baseline = PersonalBaseline(records: records)
            if item.kind == .dictation {
                showText = false
                speaker.speak(item.text)
            }
        }
        .onDisappear { speaker.stop() }
    }

    // MARK: Header

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                tipLabel.frame(minWidth: 320, alignment: .leading)
                Spacer(minLength: 8)
                meterViews
            }
            VStack(alignment: .leading, spacing: 8) {
                tipLabel
                HStack(spacing: 16) { Spacer(minLength: 0); meterViews }
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 10)
        .background(Theme.paperShade)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.ink.opacity(0.1)).frame(height: 1) }
    }

    @ViewBuilder
    private var postureBanner: some View {
        if hookWarning {
            Label("Hakenhaltung erkannt: Handgelenk unter die Zeile, Stiftende zeigt zu dir.", systemImage: "hand.raised.slash")
                .font(Theme.serif(.callout)).foregroundStyle(Theme.accent)
                .padding(.horizontal, 24).padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.paperShade)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private var tipLabel: some View {
        Label {
            Text(tipText).font(Theme.serif(.callout).italic()).foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "lightbulb.fill").foregroundStyle(Theme.accent).boil(amplitude: 0.7, scale: 6)
        }
    }

    private var tipText: String {
        guard leftHanded, item.lessonID.hasPrefix("w") else { return item.tip }
        return item.tip + " Linkshänder: Handgelenk unter der Zeile statt darüber abknicken, iPad leicht im Uhrzeigersinn drehen, Stift 2–3 cm hinter der Spitze halten."
    }

    private var meterViews: some View {
        HStack(spacing: 16) {
            PressureMeter(meters: meters, baseline: baseline).frame(width: 170)
            SpeedMeter(meters: meters, baseline: baseline).frame(width: 170)
        }
    }

    // MARK: Model text

    private var modelArea: some View {
        HStack(alignment: .top, spacing: 16) {
            if item.kind == .dictation {
                Button { speaker.speak(item.text) } label: { Label("Anhören", systemImage: "speaker.wave.2") }
                    .buttonStyle(.bordered)
            }
            if showText {
                ModelTextView(text: item.text, joined: joined, leftHanded: leftHanded)
            } else {
                Text("Text verborgen – schreib, was du hörst.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
            }
            if item.kind == .dictation {
                Button { showText.toggle() } label: { Image(systemName: showText ? "eye.slash" : "eye") }
            }
            if item.kind == .speed {
                Text("Runde \(rounds.count + 1)").font(.headline.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 48).padding(.vertical, 10)
    }

    // MARK: Results

    private func resultPanel(_ fb: WritingFeedback) -> some View {
        HStack(alignment: .top, spacing: 24) {
            VStack {
                Text("\(fb.score)").font(.system(size: 46, weight: .bold, design: .serif))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 92, height: 92)
                    .overlay(Circle().stroke(Theme.accent, style: StrokeStyle(lineWidth: 2.5, dash: [9, 3]))
                        .boil(amplitude: 1.0, scale: 10))
                    .rotationEffect(.degrees(-8))
                    .wobble(trigger: stampCount)
                Text("Punkte").font(Theme.serif(.caption).italic()).foregroundStyle(Theme.inkSoft)
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(fb.hints(baseline: baseline), id: \.self) {
                    Label($0, systemImage: "arrow.turn.down.right").font(Theme.serif(.callout)).foregroundStyle(Theme.ink)
                }
                HStack(spacing: 20) {
                    if let dev = fb.formDeviation { stat("Formtreue", String(format: "Ø %.2f x-Höhen daneben", dev)) }
                    if let leg = fb.legibility { stat("Lesbarkeit", "\(Int(leg * 100)) %") }
                    stat("Strichfluss", "\(Int(fb.flowScore)) %")
                    stat("Tempo", String(format: "%.1f Buchst./s", fb.lettersPerSecond))
                    if let r = fb.spacingRatio { stat("Wortabstand", String(format: "%.1f× Buchstabenabstand", r)) }
                    stat("Neigung", "\(Int(fb.slantDegrees))° ±\(Int(fb.slantDeviation))")
                    if let base = baseline.pressureP95 {
                        stat("Druck", "\(Int(fb.pressureP95 / base * 100)) % deiner Basis")
                    }
                }.padding(.top, 4)
                if let recognized { Text("iPad liest: „\(recognized)“").font(.caption).foregroundStyle(.secondary) }
                if item.kind == .speed, !rounds.isEmpty { roundsTable }
                HStack {
                    if item.kind == .speed {
                        Button("Nächste Runde – etwas zügiger") { clear() }.buttonStyle(.borderedProminent)
                    }
                    if let onNext, let nextLabel {
                        Button(nextLabel) { onNext() }.buttonStyle(.borderedProminent)
                    }
                }.padding(.top, 6)
            }
            Spacer()
        }
        .padding(20)
        .background(Theme.paperShade)
        .overlay(alignment: .top) { Rectangle().fill(Theme.margin.opacity(0.6)).frame(height: 1.5) }
    }

    private var roundsTable: some View {
        Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 2) {
            GridRow { Text("Runde"); Text("Tempo"); Text("Lesbarkeit") }.font(.caption2).foregroundStyle(.secondary)
            ForEach(rounds) { r in
                GridRow {
                    Text("\(r.number)")
                    Text(String(format: "%.1f Buchst./s", r.lettersPerSecond))
                    Text("\(Int(r.legibility * 100)) %")
                }.font(.caption.monospacedDigit())
            }
        }.padding(.top, 4)
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading) {
            Text(title).font(Theme.serif(.caption2).italic()).foregroundStyle(Theme.inkSoft)
            Text(value).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.ink)
        }
    }

    // MARK: Logic

    private func repeated(_ text: String) -> String {
        Array(repeating: text, count: 8).joined(separator: "   ")
    }

    private var firstRepetitionStrokes: Int {
        ItalicHand.layout(item.text, width: 100_000, xHeight: Ruling.xHeight, lineSpacing: Ruling.lineSpacing, margin: 0, joined: joined).count
    }

    private func clear() {
        playing = false
        drawing = PKDrawing()
        canvasID = UUID()
        feedback = nil
        recognized = nil
        tense = false
        tooFast = false
    }

    /// Warns only when you stay above your own typical peak pressure for a moment (after calibration).
    private func handlePressure(_ value: CGFloat) {
        meters.pressure = value
        guard let p95 = baseline.pressureP95 else { return }
        if Double(value) > p95 {
            let since = overSince ?? Date()
            overSince = since
            if Date().timeIntervalSince(since) > 0.4 {
                if !tense { tense = true }
                if Date().timeIntervalSince(lastHaptic) > 1.5 {
                    lastHaptic = Date()
                    haptics.warn()
                }
            }
        } else {
            overSince = nil
            if tense { tense = false }
        }
    }

    /// Hook grip: the barrel points up the page instead of back towards you. Warn when most of the
    /// last five strokes look like that.
    private func handlePosture(_ dy: CGFloat) {
        recentPosture = Array((recentPosture + [dy]).suffix(5))
        let hooked = recentPosture.count >= 3 && recentPosture.filter { $0 < -0.25 }.count >= 3
        if hooked != hookWarning {
            withAnimation(.easeOut(duration: 0.25)) { hookWarning = hooked }
            if hooked, Date().timeIntervalSince(lastPostureHaptic) > 20 {
                lastPostureHaptic = Date()
                haptics.warn()
            }
        }
    }

    private func handleSpeed(_ ptPerSecond: CGFloat) {
        let lps = Double(ptPerSecond / (ItalicHand.averageLetterLength * Ruling.xHeight))
        meters.lettersPerSecond = lps
        guard let limit = baseline.speedLimit else { return }
        let fast = lps > limit
        if fast != tooFast { tooFast = fast }
    }

    private func evaluate() async {
        evaluating = true
        defer { evaluating = false }
        var fb = StrokeAnalyzer.analyze(drawing, template: item.kind == .trace ? store.strokes : nil,
                                        expectedWords: item.kind == .trace ? nil : item.text.split(separator: " ").count)
        if item.kind != .trace {
            let text = await TextRecognizer.recognize(drawing)
            recognized = text
            fb.legibility = TextRecognizer.similarity(text, item.text)
            fb.misreadWords = TextRecognizer.misreadWords(target: item.text, recognized: text)
            updateLetterStats(recognized: text)
        }
        feedback = fb
        stampCount += 1
        if item.kind == .speed, let leg = fb.legibility {
            rounds.append(SpeedRound(number: rounds.count + 1, lettersPerSecond: fb.lettersPerSecond, legibility: leg))
        }

        let record = PracticeRecord(lessonTitle: item.title, score: fb.score, avgPressure: fb.pressureP50,
                                    lateDots: fb.backtracks, slantDeviation: fb.slantDeviation,
                                    recognitionAccuracy: fb.legibility)
        record.kind = item.kind.rawValue
        record.lessonID = item.lessonID
        record.lettersPerSecond = fb.lettersPerSecond
        record.pressureP50 = fb.pressureP50
        record.pressureP95 = fb.pressureP95
        record.formScore = fb.formScore
        record.reversedStrokes = fb.reversedStrokes
        if item.kind == .benchmark { record.drawingData = drawing.dataRepresentation() }
        context.insert(record)
        try? context.save()
        baseline = PersonalBaseline(records: records.contains(record) ? records : records + [record])
    }

    private func updateLetterStats(recognized: String) {
        var byLetter = Dictionary(letterStats.map { ($0.letter, $0) }, uniquingKeysWith: { a, _ in a })
        for r in TextRecognizer.letterResults(target: item.text, recognized: recognized) {
            let key = String(r.letter)
            let stat: LetterStat
            if let existing = byLetter[key] {
                stat = existing
            } else {
                stat = LetterStat(letter: key)
                context.insert(stat)
                byLetter[key] = stat
            }
            stat.attempts += 1
            if !r.correct { stat.errors += 1 }
        }
    }
}

// MARK: - Meters

struct PressureMeter: View {
    let meters: LiveMeters
    let baseline: PersonalBaseline

    var body: some View {
        let base = baseline.pressureP95
        let scale = base.map { $0 * 1.6 } ?? 4.17
        let over = base.map { Double(meters.pressure) > $0 } ?? false
        VStack(alignment: .leading, spacing: 2) {
            Text(base == nil
                 ? "Druck · Kalibrierung \(baseline.pressureSessions)/\(PersonalBaseline.pressureSessionsNeeded)"
                 : over ? "Fester als sonst" : "Druck")
                .font(.caption2).foregroundStyle(over ? .red : .secondary)
            MeterBar(value: Double(meters.pressure) / scale, marker: base.map { $0 / scale }, color: over ? .red : .green)
        }
    }
}

struct SpeedMeter: View {
    let meters: LiveMeters
    let baseline: PersonalBaseline

    var body: some View {
        let limit = baseline.speedLimit
        let scale = max((limit ?? 0) * 1.6, 5)
        let over = limit.map { meters.lettersPerSecond > $0 } ?? false
        VStack(alignment: .leading, spacing: 2) {
            Group {
                if limit != nil {
                    Text(over ? "Langsamer!" : String(format: "Tempo %.1f Buchst./s", meters.lettersPerSecond))
                } else if baseline.speedSamples < PersonalBaseline.speedSamplesNeeded {
                    Text("Tempo · Messung \(baseline.speedSamples)/\(PersonalBaseline.speedSamplesNeeded)")
                } else {
                    Text(String(format: "Tempo %.1f · kein Limit nötig", meters.lettersPerSecond))
                }
            }
            .font(.caption2).foregroundStyle(over ? .orange : .secondary)
            MeterBar(value: meters.lettersPerSecond / scale, marker: limit.map { $0 / scale }, color: over ? .orange : .teal)
        }
    }
}

struct MeterBar: View {
    let value: Double
    let marker: Double?
    let color: Color
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.2))
                Capsule().fill(color).frame(width: geo.size.width * min(1, max(0, value)))
                if let marker {
                    Rectangle().fill(Color.primary.opacity(0.5)).frame(width: 2).offset(x: geo.size.width * min(1, marker))
                }
            }
        }.frame(height: 8)
    }
}

// MARK: - Model text in the model hand

struct ModelTextView: View {
    let text: String
    var joined = false
    var leftHanded = false   // part of the view's identity so the slant redraws on change
    var xHeight: CGFloat = 13
    @State private var width: CGFloat = 600

    var body: some View {
        let ls = xHeight * 3.4
        let lines = ItalicHand.lineCount(text, width: width, xHeight: xHeight, margin: 6, joined: joined)
        Canvas { ctx, size in
            for s in ItalicHand.layout(text, width: size.width, xHeight: xHeight, lineSpacing: ls, margin: 6, joined: joined) where s.points.count > 1 {
                var p = Path()
                p.addLines(s.points)
                ctx.stroke(p, with: .color(.primary), style: StrokeStyle(lineWidth: xHeight * 0.13, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: CGFloat(lines) * ls)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

// MARK: - Speech, haptics

final class Speaker {
    private let synth = AVSpeechSynthesizer()
    func speak(_ text: String) {
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "de-DE")
        u.rate = 0.42
        synth.speak(u)
    }
    func stop() { synth.stopSpeaking(at: .immediate) }
}

/// Haptic warning. Apple Pencil Pro gets feedback in the pencil itself via UICanvasFeedbackGenerator.
@Observable
final class HapticCoach {
    @ObservationIgnored fileprivate weak var view: UIView?
    @ObservationIgnored private var canvasGen: UICanvasFeedbackGenerator?
    @ObservationIgnored private let fallback = UINotificationFeedbackGenerator()

    fileprivate func attach(_ v: UIView) {
        view = v
        canvasGen = UICanvasFeedbackGenerator(view: v)
    }

    func warn() {
        if let gen = canvasGen, let v = view {
            gen.alignmentOccurred(at: CGPoint(x: v.bounds.midX, y: v.bounds.midY))
        } else {
            fallback.notificationOccurred(.warning)
        }
    }
}

private struct HapticAnchor: UIViewRepresentable {
    let coach: HapticCoach
    func makeUIView(context: Context) -> UIView {
        let v = UIView(); v.isUserInteractionEnabled = false
        coach.attach(v)
        return v
    }
    func updateUIView(_ uiView: UIView, context: Context) {}
}
