import SwiftUI
import SwiftData
import Charts
import PencilKit

enum Destination: Hashable {
    case session
    case lesson(Lesson)
}

struct ContentView: View {
    @State private var selection: Destination?
    @State private var showProgress = false

    var body: some View {
        NavigationSplitView {
            TableOfContents(selection: $selection, showProgress: $showProgress)
                .toolbar(.hidden, for: .navigationBar)
                .navigationSplitViewColumnWidth(min: 320, ideal: 360, max: 400)
        } detail: {
            ZStack {
                Parchment().ignoresSafeArea()
                switch selection {
                case .session:
                    SessionView().id("session")
                case .lesson(let lesson):
                    LessonHost(lesson: lesson).id(lesson.id)
                case nil:
                    EmptyPage()
                }
            }
        }
        .tint(Theme.accent)
        .sheet(isPresented: $showProgress) { ProgressScreen() }
    }
}

/// Sidebar styled like the contents page of a notebook.
struct TableOfContents: View {
    @Binding var selection: Destination?
    @Binding var showProgress: Bool
    @AppStorage(HandStyle.key) private var joined = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Schreibtrainer").font(Theme.serif(.largeTitle, weight: .semibold))
                        MirrorSubtitle()
                    }
                    Spacer()
                    Button { showProgress = true } label: {
                        Image(systemName: "chart.line.uptrend.xyaxis").font(.title3)
                    }
                    .accessibilityLabel("Fortschritt")
                }
                .padding(.top, 24).padding(.bottom, 8)

                VitruvianSketch()
                    .frame(height: 84)
                    .boil(amplitude: 1.0, scale: 12)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 14)

                Picker("Schriftstil", selection: $joined) {
                    Text("Unverbunden").tag(false)
                    Text("Mit Verbindungen").tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.bottom, 18)

                todayCard.padding(.bottom, 28)

                Text("Inhalt").font(Theme.serif(.title3, weight: .semibold))
                    .padding(.bottom, 6)
                Rectangle().fill(Theme.ink.opacity(0.7)).frame(height: 1).padding(.bottom, 14)

                ForEach(Curriculum.groups) { group in
                    chapter(group).padding(.bottom, 18)
                }
            }
            .padding(.leading, 34).padding(.trailing, 20)
            .foregroundStyle(Theme.ink)
        }
        .overlay(alignment: .leading) { spine }
        .background(Parchment(base: UIColor(Theme.cover)).ignoresSafeArea())
    }

    /// Stitched spine on the left edge.
    /// Bound spine on the left edge: darker leather strip, stitching and a soft fold shadow.
    private var spine: some View {
        HStack(spacing: 0) {
            ZStack {
                Theme.ink.opacity(0.78)
                VLine()
                    .stroke(style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [7, 6]))
                    .foregroundStyle(Theme.cover.opacity(0.9))
                    .frame(width: 2)
            }
            .frame(width: 14)
            LinearGradient(colors: [Theme.ink.opacity(0.28), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: 16)
        }
        .ignoresSafeArea(edges: .vertical)
        .allowsHitTesting(false)
    }

    private var todayCard: some View {
        let selected = selection == .session
        return Button { selection = .session } label: {
            HStack(spacing: 14) {
                Image(systemName: "sun.max.fill").font(.title2).foregroundStyle(Theme.accent).boil(amplitude: 0.8, scale: 7)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Tageseinheit").font(Theme.serif(.headline, weight: .semibold))
                    Text("10 Minuten · nach deinen Schwächen zusammengestellt")
                        .font(.caption).foregroundStyle(Theme.inkSoft)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(Theme.paper, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(selected ? Theme.accent : Theme.ink.opacity(0.25), lineWidth: selected ? 2 : 1.2)
                .boil(amplitude: 0.9, scale: 16))
            .shadow(color: .black.opacity(0.08), radius: 6, y: 3)
            .rotationEffect(.degrees(-1))
        }
        .buttonStyle(.plain)
    }

    private func chapter(_ group: LessonGroup) -> some View {
        let parts = group.title.components(separatedBy: " · ")
        let numeral = Int(parts.first ?? "").map(roman) ?? (parts.first ?? "")
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(numeral).font(Theme.serif(.title3, weight: .bold)).foregroundStyle(Theme.accent)
                    .frame(minWidth: 30, alignment: .leading)
                Text(parts.last ?? "").font(Theme.serif(.headline, weight: .semibold))
            }
            ForEach(group.lessons) { lesson in
                tocRow(lesson)
            }
        }
    }

    private func tocRow(_ lesson: Lesson) -> some View {
        let selected = selection == .lesson(lesson)
        return Button { selection = .lesson(lesson) } label: {
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                Text(lesson.title)
                    .font(Theme.serif(.body, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Theme.accent : Theme.ink)
                    .lineLimit(1)
                    .layoutPriority(1)
                // dotted leader like in a printed table of contents
                Line().stroke(style: StrokeStyle(lineWidth: 1, dash: [1, 4]))
                    .foregroundStyle(Theme.inkSoft.opacity(0.6))
                    .frame(height: 1)
                    .frame(minWidth: 12)
                Image(systemName: lesson.kind.symbol).font(.caption)
                    .foregroundStyle(selected ? Theme.accent : Theme.inkSoft)
                    .frame(width: 18)
                    .accessibilityLabel(lesson.kind.label)
            }
            .padding(.vertical, 5)
            .padding(.leading, 14)
            .overlay(alignment: .leading) {
                if selected {
                    Capsule().fill(Theme.accent).frame(width: 4, height: 18)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private func roman(_ n: Int) -> String {
    let table: [(Int, String)] = [(10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")]
    var n = n, out = ""
    for (v, s) in table { while n >= v { out += s; n -= v } }
    return out
}

/// Subtitle in mirror writing, as in Leonardo's notebooks. Tap to turn it around.
private struct MirrorSubtitle: View {
    @State private var mirrored = true
    var body: some View {
        Text("Quaderno · Übungsheft")
            .font(Theme.serif(.subheadline).italic())
            .foregroundStyle(Theme.inkSoft)
            .rotation3DEffect(.degrees(mirrored ? 180 : 0), axis: (x: 0, y: 1, z: 0))
            .onTapGesture { withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) { mirrored.toggle() } }
            .accessibilityLabel("Übungsheft für eine klare Kursive")
    }
}

/// Construction sketch in red chalk: circle and square with proportion lines.
private struct VitruvianSketch: View {
    var body: some View {
        Canvas { ctx, size in
            let h = size.height, cx = size.width / 2, cy = h / 2
            let r = h * 0.46
            var circle = Path(); circle.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r))
            let side = r * 1.62
            var square = Path(); square.addRect(CGRect(x: cx - side / 2, y: cy + r - side, width: side, height: side))
            var lines = Path()
            lines.move(to: CGPoint(x: cx, y: cy - r - 4)); lines.addLine(to: CGPoint(x: cx, y: cy + r + 4))
            lines.move(to: CGPoint(x: cx - r - 30, y: cy)); lines.addLine(to: CGPoint(x: cx + r + 30, y: cy))
            lines.move(to: CGPoint(x: cx - side / 2, y: cy + r)); lines.addLine(to: CGPoint(x: cx + side / 2, y: cy + r - side))
            lines.move(to: CGPoint(x: cx + side / 2, y: cy + r)); lines.addLine(to: CGPoint(x: cx - side / 2, y: cy + r - side))
            let chalk = Theme.accent.opacity(0.55)
            ctx.stroke(circle, with: .color(chalk), lineWidth: 1.2)
            ctx.stroke(square, with: .color(chalk), lineWidth: 1)
            ctx.stroke(lines, with: .color(chalk.opacity(0.6)), style: StrokeStyle(lineWidth: 0.7, dash: [3, 3]))
            // the model hand's 7° slant as a small reference
            var slant = Path()
            let dx = tan(7 * .pi / 180) * r * 2
            slant.move(to: CGPoint(x: cx + r + 46, y: cy + r)); slant.addLine(to: CGPoint(x: cx + r + 46 + dx, y: cy - r))
            ctx.stroke(slant, with: .color(Theme.ink.opacity(0.5)), lineWidth: 1)
            ctx.draw(Text("7°").font(Theme.serif(.caption2).italic()).foregroundStyle(Theme.inkSoft),
                     at: CGPoint(x: cx + r + 62 + dx, y: cy - r + 8))
        }
        .accessibilityHidden(true)
    }
}

private struct VLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in p.move(to: CGPoint(x: rect.midX, y: 0)); p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY)) }
    }
}

private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in p.move(to: CGPoint(x: 0, y: rect.midY)); p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
    }
}

/// Start page: a line from Leonardo's notebooks (changes weekly) and the Jobs calligraphy story.
private struct EmptyPage: View {
    /// Leonardo's own words (Italian originals are public domain; German renderings are ours).
    static let quotes: [(it: String, de: String, source: String)] = [
        ("Il ferro si arrugginisce sanza essere esercitato.", "Eisen rostet, wenn man es nicht gebraucht.", "Codex Atlanticus"),
        ("Chi poco pensa, molto erra.", "Wer wenig denkt, irrt viel.", "Notizbücher"),
        ("Ogni nostra cognizione principia da' sentimenti.", "Alles, was wir erkennen, beginnt bei den Sinnen.", "Codex Trivulzianus"),
        ("Sì come una giornata bene spesa dà lieto dormire, così una vita bene usata dà lieto morire.",
         "Wie ein gut verbrachter Tag ruhigen Schlaf schenkt, so schenkt ein gut genutztes Leben ein ruhiges Ende.", "Codex Trivulzianus"),
        ("Non si può avere maggior né minor signoria che quella di se medesimo.",
         "Es gibt keine größere und keine kleinere Herrschaft als die über sich selbst.", "Manuskript H"),
    ]

    private var quote: (it: String, de: String, source: String) {
        let week = Calendar.current.component(.weekOfYear, from: .now)
        return Self.quotes[week % Self.quotes.count]
    }

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 12) {
                Image(systemName: "pencil.and.scribble").font(.system(size: 52)).foregroundStyle(Theme.accent).boil(amplitude: 1.1, scale: 10).sway()
                Text("Schlag eine Übung auf").font(Theme.serif(.title, weight: .semibold)).foregroundStyle(Theme.ink)
                Text("Am besten jeden Tag mit der Tageseinheit beginnen.").font(Theme.serif(.body).italic())
                    .foregroundStyle(Theme.inkSoft)
            }

            VStack(spacing: 8) {
                Text("„\(quote.it)“").font(Theme.serif(.title3).italic()).foregroundStyle(Theme.ink)
                Text(quote.de).font(Theme.serif(.body)).foregroundStyle(Theme.inkSoft)
                Text("— Leonardo da Vinci, \(quote.source)").font(Theme.serif(.caption).italic()).foregroundStyle(Theme.accent)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 520)

            VStack(alignment: .leading, spacing: 8) {
                Label("Wusstest du?", systemImage: "seal").font(Theme.serif(.headline, weight: .semibold)).foregroundStyle(Theme.accent)
                Text("Steve Jobs brach 1972 sein Studium am Reed College ab, blieb aber als Gasthörer – unter anderem im Kalligrafie-Kurs. Serifen, Abstände zwischen Buchstaben, was gute Typografie ausmacht: Jahre später floss genau das in die Schriften des ersten Macintosh ein. Gute Schrift ist kein Selbstzweck. Sie macht Gedanken lesbar.")
                    .font(Theme.serif(.callout)).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)
            .frame(maxWidth: 520, alignment: .leading)
            .background(Theme.paper.opacity(0.6), in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Theme.accent.opacity(0.5), lineWidth: 1.2)
                .boil(amplitude: 0.9, scale: 18))
            .rotationEffect(.degrees(0.8))
        }
        .padding(32)
    }
}

/// Generates a concrete exercise from a lesson (new words/sentences on demand).
struct LessonHost: View {
    let lesson: Lesson
    @Query private var stats: [LetterStat]
    @State private var item: PracticeItem?

    var body: some View {
        ZStack {
            Color.clear
            if let item {
                PracticeView(item: item,
                             nextLabel: lesson.isGenerated ? "Neue Übung" : nil,
                             onNext: lesson.isGenerated ? { regenerate() } : nil)
                    .id(item.id)
            }
        }
        .onAppear { if item == nil { regenerate() } }
    }

    private func regenerate() {
        item = lesson.makeItem(weak: LetterStat.weakLetters(stats))
    }
}

/// Daily session: a fixed sequence of steps, built once when opened.
struct SessionView: View {
    @Query private var stats: [LetterStat]
    @State private var steps: [PracticeItem] = []
    @State private var index = 0
    @State private var finished = false

    var body: some View {
        ZStack {
            Color.clear
            if finished {
                ContentUnavailableView {
                    Label("Geschafft für heute", systemImage: "checkmark.circle")
                } description: {
                    Text("Deine Ergebnisse sind im Fortschritt gespeichert. Morgen geht's weiter.")
                } actions: {
                    Button("Nochmal") { start() }
                }
            } else if index < steps.count {
                PracticeView(item: steps[index],
                             stepLabel: "Schritt \(index + 1)/\(steps.count)",
                             nextLabel: index + 1 < steps.count ? "Weiter" : "Fertig",
                             onNext: {
                                 if index + 1 < steps.count { index += 1 } else { finished = true }
                             })
                    .id(steps[index].id)
            }
        }
        .onAppear { if steps.isEmpty { start() } }
    }

    private func start() {
        steps = Curriculum.dailySession(weak: LetterStat.weakLetters(stats))
        index = 0
        finished = false
    }
}

// MARK: - Progress

struct ProgressScreen: View {
    @Query(sort: \PracticeRecord.date) private var records: [PracticeRecord]
    @Query private var stats: [LetterStat]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let baseline = PersonalBaseline(records: records)
        NavigationStack {
            List {
                if records.isEmpty {
                    Text("Noch keine Übungen gespeichert.").foregroundStyle(.secondary)
                } else {
                    Section("Punkte") { scoreChart }
                    Section("Tempo und Lesbarkeit") { speedSection(baseline) }
                    Section("Deine Basis") { baselineSection(baseline) }
                    Section("Buchstaben, die das iPad bei dir oft falsch liest") { lettersSection }
                    Section("Wochentests") { benchmarkSection }
                    Section("Verlauf") { historySection }
                }
            }
            .navigationTitle("Fortschritt")
            .toolbar { Button("Fertig") { dismiss() } }
        }
    }

    private var scoreChart: some View {
        Chart(records.suffix(80)) { r in
            PointMark(x: .value("Datum", r.date), y: .value("Punkte", r.score))
                .foregroundStyle(by: .value("Art", LessonKind(rawValue: r.kind)?.label ?? "Älter"))
        }
        .chartYScale(domain: 0...100)
        .frame(height: 200)
    }

    @ViewBuilder
    private func speedSection(_ b: PersonalBaseline) -> some View {
        if b.speedPoints.isEmpty {
            Text("Noch keine Messungen. Wörter, Sätze und Diktate liefern Tempo und Lesbarkeit.").foregroundStyle(.secondary)
        } else {
            Chart {
                ForEach(Array(b.speedPoints.enumerated()), id: \.offset) { _, p in
                    PointMark(x: .value("Tempo", p.speed), y: .value("Lesbarkeit", p.legibility * 100))
                }
                if let limit = b.speedLimit {
                    RuleMark(x: .value("Limit", limit))
                        .foregroundStyle(.orange)
                        .annotation(position: .top, alignment: .leading) {
                            Text(String(format: "dein Limit %.1f", limit)).font(.caption2).foregroundStyle(.orange)
                        }
                }
            }
            .chartXAxisLabel("Buchstaben pro Sekunde")
            .chartYAxisLabel("Lesbarkeit %")
            .chartYScale(domain: 0...100)
            .frame(height: 220)
            Text(speedExplanation(b)).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func speedExplanation(_ b: PersonalBaseline) -> String {
        if b.speedSamples < PersonalBaseline.speedSamplesNeeded {
            return "Noch \(PersonalBaseline.speedSamplesNeeded - b.speedSamples) Messungen, dann berechnet die App, ab welchem Tempo deine Lesbarkeit abfällt."
        }
        if let limit = b.speedLimit {
            return String(format: "Oberhalb von etwa %.1f Buchstaben/s liegt deine Lesbarkeit mehr als die normale Schwankung unter deinem ruhigen Niveau.", limit)
        }
        return "In deinen bisherigen Daten sinkt die Lesbarkeit mit höherem Tempo nicht – derzeit kein Limit."
    }

    @ViewBuilder
    private func baselineSection(_ b: PersonalBaseline) -> some View {
        LabeledContent("Druck") {
            if let p = b.pressureP95 {
                Text(String(format: "typische Spitze %.2f (aus deinen letzten %d Übungen)", p, b.pressureSessions))
            } else {
                Text("Kalibrierung \(b.pressureSessions)/\(PersonalBaseline.pressureSessionsNeeded)")
            }
        }
        LabeledContent("Tempo-Limit") {
            if let l = b.speedLimit { Text(String(format: "%.1f Buchst./s", l)) } else { Text("noch keins") }
        }
    }

    @ViewBuilder
    private var lettersSection: some View {
        let weak = stats.filter { $0.attempts >= 3 }.sorted { $0.errorRate > $1.errorRate }.prefix(10)
        if weak.isEmpty {
            Text("Noch zu wenige Daten. Jeder Buchstabe braucht mindestens 3 Versuche in Wörtern oder Sätzen.").foregroundStyle(.secondary)
        } else {
            Chart(Array(weak)) { s in
                BarMark(x: .value("Fehlerquote", s.errorRate * 100), y: .value("Buchstabe", s.letter))
            }
            .chartXAxisLabel("falsch gelesen in %")
            .frame(height: CGFloat(weak.count) * 26 + 30)
        }
    }

    @ViewBuilder
    private var benchmarkSection: some View {
        let samples = records.filter { $0.drawingData != nil }
        if samples.isEmpty {
            Text("Mach einmal pro Woche den Wochentest – hier siehst du die Proben dann nebeneinander.").foregroundStyle(.secondary)
        } else {
            ScrollView(.horizontal) {
                HStack(spacing: 16) {
                    ForEach(samples) { r in
                        VStack(alignment: .leading) {
                            if let data = r.drawingData, let d = try? PKDrawing(data: data) {
                                Image(uiImage: d.image(from: d.bounds.insetBy(dx: -10, dy: -10), scale: 1))
                                    .resizable().scaledToFit()
                                    .frame(width: 320, height: 160)
                                    .background(Color.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            Text(r.date, format: .dateTime.day().month().year()).font(.caption)
                            if let acc = r.recognitionAccuracy { Text("lesbar \(Int(acc * 100)) %").font(.caption2).foregroundStyle(.secondary) }
                        }
                    }
                }
            }
        }
    }

    private var historySection: some View {
        ForEach(records.reversed().prefix(50)) { r in
            HStack {
                VStack(alignment: .leading) {
                    Text(r.lessonTitle).font(.headline)
                    Text(r.date, format: .dateTime.day().month().hour().minute()).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text("\(r.score)").font(.title3.bold()).foregroundStyle(r.score >= 80 ? .green : r.score >= 60 ? .orange : .red)
                    if let acc = r.recognitionAccuracy { Text("lesbar \(Int(acc * 100)) %").font(.caption) }
                }
            }
        }
    }
}
