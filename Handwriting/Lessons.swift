import Foundation

enum LessonKind: String, Codable, Hashable {
    case trace      // model hand under the ink, write on top
    case copy       // model shown above, write on empty lines
    case dictation  // text is spoken (and hidden), write from memory
    case speed      // same sentence in rounds, legibility vs. tempo
    case benchmark  // fixed weekly text, samples are kept for comparison

    var label: String {
        switch self {
        case .trace: "Nachspuren"
        case .copy: "Abschreiben"
        case .dictation: "Diktat"
        case .speed: "Tempo"
        case .benchmark: "Wochentest"
        }
    }

    var symbol: String {
        switch self {
        case .trace: "pencil.line"
        case .copy: "doc.on.doc"
        case .dictation: "ear"
        case .speed: "gauge.with.dots.needle.67percent"
        case .benchmark: "calendar"
        }
    }
}

enum TextSource: Hashable {
    case fixed(String)
    case words([String], count: Int)
    case adaptiveWords(count: Int)
    case sentence([String])
}

struct Lesson: Identifiable, Hashable {
    let id: String
    let title: String
    let tip: String
    let kind: LessonKind
    let source: TextSource

    var isGenerated: Bool {
        if case .fixed = source { return false }
        return true
    }

    func makeItem(weak: [Character]) -> PracticeItem {
        let text: String
        switch source {
        case .fixed(let t):
            text = t
        case .words(let pool, let count):
            text = pool.shuffled().prefix(count).joined(separator: " ")
        case .adaptiveWords(let count):
            text = WordBank.adaptive(weak: weak, count: count).joined(separator: " ")
        case .sentence(let pool):
            text = pool.randomElement() ?? ""
        }
        var tip = self.tip
        if case .adaptiveWords = source, !weak.isEmpty {
            tip = "Schwerpunkt auf deinen unsicheren Buchstaben: \(weak.map(String.init).joined(separator: ", ")). " + tip
        }
        return PracticeItem(lessonID: id, title: title, tip: tip, text: text, kind: kind)
    }
}

struct PracticeItem: Identifiable, Hashable {
    let id = UUID()
    let lessonID: String
    let title: String
    let tip: String
    let text: String
    let kind: LessonKind
}

struct LessonGroup: Identifiable {
    let id: String
    let title: String
    let lessons: [Lesson]
}

/// Learning path for a semi-joined italic hand: shapes → letter families → capitals → joins → words → sentences → tempo.
enum Curriculum {
    static let families: [(letters: String, lesson: Lesson)] = [
        ("iltj", Lesson(id: "f1", title: "Abstrich: i l t j", tip: "Gerade Abstriche parallel zu den Hilfslinien. i-Punkt und t-Strich SOFORT setzen.", kind: .trace, source: .fixed("i i i l l l t t t j j j ill tilt"))),
        ("nmhrkbp", Lesson(id: "f2", title: "Bogen: n m h r k b p", tip: "Abstrich, im selben Strich zurück nach oben federn, Bogen oben rund.", kind: .trace, source: .fixed("n n m m h h r r k k b b p p"))),
        ("uy", Lesson(id: "f3", title: "Schale: u y", tip: "Unten rund, rechts wieder gerade hoch und nochmal nach unten.", kind: .trace, source: .fixed("u u u y y y uy yu"))),
        ("adgq", Lesson(id: "f4", title: "Oval-Stiel: a d g q", tip: "Oben rechts beginnen, gegen den Uhrzeigersinn, Oval schließen, dann der Stiel.", kind: .trace, source: .fixed("a a a d d d g g g q q q"))),
        ("oces", Lesson(id: "f5", title: "Oval: o c e s", tip: "Gegen den Uhrzeigersinn. o oben schließen, e mit Querstrich beginnen.", kind: .trace, source: .fixed("o o o c c c e e e s s s"))),
        ("vwxz", Lesson(id: "f6", title: "Diagonal: v w x z", tip: "Klare Geraden, unten spitz, gleiche Breite.", kind: .trace, source: .fixed("v v w w x x z z"))),
        ("fß", Lesson(id: "f7", title: "Lang: f ß", tip: "f reicht von der Ober- bis zur Unterlänge, Querstrich auf der Mittellinie.", kind: .trace, source: .fixed("f f f ß ß ß"))),
    ]

    static let groups: [LessonGroup] = [
        LessonGroup(id: "warmup", title: "1 · Lockern", lessons: [
            Lesson(id: "w1", title: "Wellen", tip: "Aus dem Arm schreiben, nicht aus den Fingern. Ganz leichter Druck.", kind: .trace, source: .fixed("nnnnn uuuuu nnnnn uuuuu")),
            Lesson(id: "w2", title: "Ovale", tip: "Gegen den Uhrzeigersinn, oben rechts beginnen.", kind: .trace, source: .fixed("ooooo ccccc ooooo")),
            Lesson(id: "w3", title: "Abstriche", tip: "Parallele Abstriche im gleichen Abstand. Rhythmus finden.", kind: .trace, source: .fixed("lllll iiiii lllll")),
        ]),
        LessonGroup(id: "letters", title: "2 · Buchstaben-Familien", lessons: families.map(\.lesson)),
        LessonGroup(id: "caps", title: "3 · Großbuchstaben", lessons: [
            Lesson(id: "c1", title: "Gerade: E F H I L T", tip: "Großbuchstaben bleiben unverbunden. Höhe: knapp unter der Oberlänge.", kind: .trace, source: .fixed("E F H I L T E F H I L T")),
            Lesson(id: "c2", title: "Diagonal: A K M N V W X Y Z", tip: "Gleichmäßige Winkel, Spitzen sauber.", kind: .trace, source: .fixed("A K M N V W X Y Z")),
            Lesson(id: "c3", title: "Rund: B C D G J O P Q R S U", tip: "Runde Formen gegen den Uhrzeigersinn, Bögen voll ausschreiben.", kind: .trace, source: .fixed("B C D G J O P Q R S U")),
        ]),
        LessonGroup(id: "joins", title: "4 · Verbindungen (Aufbau)", lessons: [
            Lesson(id: "j1", title: "Diagonal hoch", tip: "Aus dem Endhaken schräg hoch in den nächsten Buchstaben – ohne abzusetzen.", kind: .trace, source: .fixed("in un an im um am ai au")),
            Lesson(id: "j2", title: "Ins Oval", tip: "Verbindung bis oben, dann das Oval gegen den Uhrzeigersinn.", kind: .trace, source: .fixed("ad ag id ua ed eg ho ic")),
            Lesson(id: "j3", title: "Doppelte", tip: "Gleicher Abstand, gleiche Höhe, gleicher Winkel.", kind: .trace, source: .fixed("ll tt nn mm ee ill mitt")),
            Lesson(id: "j4", title: "Häufige Paare", tip: "Die häufigsten deutschen Buchstabenpaare.", kind: .trace, source: .fixed("ei ie en er ch ck st te")),
            Lesson(id: "j5", title: "Verbindungen frei", tip: "Jetzt ohne Vorlage auf den Linien.", kind: .copy, source: .words(WordBank.joinWords, count: 6)),
        ]),
        LessonGroup(id: "words", title: "5 · Wörter", lessons: [
            Lesson(id: "v1", title: "Deine Schwachstellen", tip: "Wörter mit den Buchstaben, die das iPad bei dir am häufigsten falsch liest.", kind: .copy, source: .adaptiveWords(count: 6)),
            Lesson(id: "v2", title: "Häufige Wörter", tip: "Gleichmäßige x-Höhe, Wortabstand etwa ein o.", kind: .copy, source: .words(WordBank.common, count: 8)),
            Lesson(id: "v3", title: "Business-Wörter", tip: "Großbuchstabe unverbunden, danach fließend weiter.", kind: .copy, source: .words(WordBank.business, count: 6)),
            Lesson(id: "v4", title: "Wort-Diktat", tip: "Hör zu und schreib ohne Vorlage.", kind: .dictation, source: .words(WordBank.business + WordBank.common, count: 5)),
        ]),
        LessonGroup(id: "sentences", title: "6 · Sätze & Notizen", lessons: [
            Lesson(id: "s1", title: "Satz abschreiben", tip: "Ruhig und gleichmäßig. Lesbarkeit vor Tempo.", kind: .copy, source: .sentence(WordBank.sentences)),
            Lesson(id: "s2", title: "Notiz-Diktat", tip: "Wie im Meeting: zuhören, mitschreiben, lesbar bleiben.", kind: .dictation, source: .sentence(WordBank.sentences)),
            Lesson(id: "s3", title: "Tempo-Training", tip: "Derselbe Satz mehrmals, jede Runde etwas zügiger. Die App misst, ab wann deine Lesbarkeit leidet.", kind: .speed, source: .sentence(WordBank.speedSentences)),
        ]),
        LessonGroup(id: "benchmark", title: "7 · Wochentest", lessons: [
            benchmark,
        ]),
    ]

    static let benchmark = Lesson(id: "b1", title: "Wochentest", tip: "Einmal pro Woche, in deinem normalen Notiz-Tempo. Die Proben werden nebeneinander gespeichert.", kind: .benchmark, source: .fixed(WordBank.benchmarkText))

    static func lesson(id: String) -> Lesson? {
        groups.flatMap(\.lessons).first { $0.id == id }
    }

    /// Ten-minute daily session: warm-up, a letter family (weakest first, else rotating), joins, words, sentence.
    static func dailySession(weak: [Character], day: Int = Calendar.current.ordinality(of: .day, in: .era, for: .now) ?? 0) -> [PracticeItem] {
        let warmups = groups[0].lessons
        let joins = groups[3].lessons.filter { $0.kind == .trace }
        let family = families.max { a, b in
            a.letters.filter(weak.contains).count < b.letters.filter(weak.contains).count
        }.flatMap { $0.letters.contains(where: weak.contains) ? $0.lesson : nil }
            ?? families[day % families.count].lesson
        let steps: [Lesson] = [
            warmups[day % warmups.count],
            family,
            HandStyle.joined ? joins[day % joins.count] : families[(day + 3) % families.count].lesson,
            Lesson(id: "v1", title: "Wörter", tip: "Ohne Vorlage auf den Linien.", kind: .copy, source: .adaptiveWords(count: 5)),
            Lesson(id: "s1", title: "Satz", tip: "Ruhig und gleichmäßig. Lesbarkeit vor Tempo.", kind: .copy, source: .sentence(WordBank.sentences)),
        ]
        return steps.map { $0.makeItem(weak: weak) }
    }
}

enum WordBank {
    static let common = ["und", "nicht", "auch", "noch", "nach", "aber", "hier", "dann", "heute", "morgen", "immer", "gut", "viel", "neu", "klein", "groß", "Zeit", "Jahr", "Woche", "Tag", "Monat", "Frage", "Antwort", "Idee", "Ziel", "Plan", "Liste", "Notiz", "Beispiel", "wichtig", "schnell", "langsam", "später", "zuerst", "danach", "gemeinsam", "einfach", "richtig", "möglich", "vielleicht", "wirklich", "deutlich", "schreiben", "lesen", "denken", "machen", "finden", "halten", "bringen", "zeigen"]

    static let business = ["Termin", "Kunde", "Projekt", "Team", "Angebot", "Vertrag", "Budget", "Umsatz", "Kosten", "Preis", "Strategie", "Meeting", "Entscheidung", "Prioritäten", "Aufgabe", "Ergebnis", "Bericht", "Analyse", "Markt", "Wachstum", "Risiko", "Chance", "Feedback", "Gespräch", "Partner", "Prozess", "Qualität", "Lösung", "Rechnung", "Deadline", "Freigabe", "Abstimmung", "Präsentation", "Konzept", "Ablauf", "Prinzip", "Initiative", "Investition", "Kalender", "Vision", "Führung", "Verantwortung", "Fokus", "Leistung", "Quartal", "Hinweis", "Planung", "Zielbild", "Kennzahlen", "Agenda"]

    static let joinWords = ["mein", "dein", "nun", "auf", "ein", "die", "ich", "mit", "Zeit", "Team", "hallo", "immer", "mitten", "wann", "teilen", "Leitung", "Mittel", "Ende"]

    static var all: [String] { common + business + joinWords }

    static func adaptive(weak: [Character], count: Int) -> [String] {
        guard !weak.isEmpty else { return Array(all.shuffled().prefix(count)) }
        let scored = all.map { w in (w, w.lowercased().filter(weak.contains).count) }
            .filter { $0.1 > 0 }
            .shuffled()
            .sorted { $0.1 > $1.1 }
        let picks = scored.prefix(count * 2).shuffled().prefix(count).map(\.0)
        return picks.count >= count ? Array(picks) : Array(picks) + all.shuffled().prefix(count - picks.count)
    }

    static let sentences = [
        "Franz jagt im komplett verwahrlosten Taxi quer durch Bayern",
        "Victor jagt zwölf Boxkämpfer quer über den großen Sylter Deich",
        "Termin mit dem Team am Montag vorbereiten",
        "Angebot prüfen und bis Freitag freigeben",
        "Die wichtigste Aufgabe zuerst erledigen",
        "Feedback vom Kunden in die Planung aufnehmen",
        "Budget für das nächste Quartal klären",
        "Ideen sammeln, bewerten und priorisieren",
        "Ruhig schreiben ist schneller als zweimal lesen",
        "Gute Notizen sparen später viel Zeit",
        "Wer klar schreibt, denkt klar",
        "Entscheidung dokumentieren und kommunizieren",
        "Nächste Schritte mit allen Beteiligten abstimmen",
        "Risiken früh benennen und Lösungen vorschlagen",
        "Heute drei Dinge, die wirklich zählen",
        "Präsentation am Donnerstag noch einmal durchgehen",
        "Weniger, aber besser",
        "Rückruf bei der Bank wegen der Finanzierung",
        "Zielbild für das Projekt gemeinsam schärfen",
        "Jede Seite im Notizbuch beginnt mit dem Datum",
    ]

    static let speedSentences = [
        "Gute Notizen sparen später viel Zeit",
        "Wer klar schreibt, denkt klar",
        "Die wichtigste Aufgabe zuerst erledigen",
    ]

    static let benchmarkText = "Klare Notizen helfen mir, klar zu denken und gut zu entscheiden"
}
