# Schreibtrainer

Eine iPad-App, mit der du mit dem Apple Pencil eine **klare, gut lesbare Handschrift** trainierst – für ein Notizbuch, das man gern führt und das auch das iPad lesen kann.

Die App gibt eine Vorlage vor, schreibt sie Strich für Strich vor, misst beim Schreiben Druck, Tempo und Haltung und wertet danach Form, Strichfolge, Abstände und Lesbarkeit aus. Grenzwerte kommen aus deinen eigenen Daten, nicht aus fest eingestellten Zahlen.

![Startseite mit Inhaltsverzeichnis und Leonardo-Zitat](docs/screenshots/start.png)

## Screenshots

| Vorschreiben beim Nachspuren | Satz abschreiben |
|---|---|
| ![Die Vorlage wird in Rötel Strich für Strich vorgeschrieben](docs/screenshots/vorschreiben.png) | ![Abschreib-Übung mit Mustersatz über leeren Linien](docs/screenshots/abschreiben.png) |

| Dunkelmodus |
|---|
| ![Startseite im Dunkelmodus](docs/screenshots/dunkel.png) |

## Funktionen

### Eigene Schrift-Vorlage
- **Strichbasierte Vorlage**: Jeder Buchstabe (a–z, A–Z, Umlaute, ß, Satzzeichen) ist als Folge von Strichen mit Reihenfolge und Richtung hinterlegt – keine Computerschrift.
- **Unverbunden oder verbunden**: Standard ist eine unverbundene Druck-Kursive mit kleinen Endhäkchen. Per Schalter lassen sich Verbindungen einblenden; Kapitel IV übt sie gezielt.
- **Vorschreiben**: Die Vorlage wird animiert in Reihenfolge und Richtung vorgeschrieben, jederzeit stoppbar.

### Übungspfad
| Kapitel | Inhalt |
|---|---|
| I · Lockern | Wellen, Ovale, Abstriche |
| II · Buchstaben-Familien | i l t j · n m h r k b p · u y · a d g q · o c e s · v w x z · f ß |
| III · Großbuchstaben | gerade, diagonale und runde Formen |
| IV · Verbindungen (Aufbau) | diagonale Verbindungen, häufige Buchstabenpaare |
| V · Wörter | eigene Schwachstellen, häufige Wörter, Business-Wörter, Wort-Diktat |
| VI · Sätze & Notizen | Satz abschreiben, Notiz-Diktat (vorgelesen), Tempo-Training |
| VII · Wochentest | fester Text, Proben werden nebeneinander gespeichert |

Die **Tageseinheit** (ca. 10 Minuten) stellt fünf Schritte zusammen und bevorzugt die Buchstaben, die die Texterkennung bei dir am häufigsten falsch liest.

### Auswertung
- **Formtreue** beim Nachspuren: mittlere Abweichung von der Vorlage in x-Höhen
- **Strichfluss**: Striche in falscher Richtung und nachträglich gesetzte Striche (i-Punkte, t-Striche, Umlaute erst am Wortende)
- **Lesbarkeit**: Die Texterkennung auf dem Gerät liest mit; pro Buchstabe wird mitgezählt, was sie falsch liest
- **Wortabstand** im Verhältnis zum Buchstabenabstand
- **Neigung** und deren Schwankung

### Druck, Tempo und Haltung – ohne feste Grenzwerte
- **Druck**: Nach fünf Übungen kennt die App deinen typischen Spitzendruck und warnt nur, wenn du länger darüber liegst oder der Druck im Lauf einer Übung ansteigt.
- **Tempo** in Buchstaben pro Sekunde: Nach acht Messungen berechnet die App, ab welchem Tempo deine Lesbarkeit stärker abfällt als normal, und nutzt das als dein Limit.
- **Haltung**: Aus der Stiftrichtung erkennt die App die Hakenhaltung (Handgelenk über der Zeile) und gibt einen Hinweis.

### Apple Pencil Pro
- **Squeeze** startet und stoppt das Vorschreiben – und zwar ab dem Buchstaben, über dem der Stift gerade schwebt.
- **Haptisches Feedback** im Stift bei anhaltend zu festem Druck.

### Linkshänder-Modus
Vorlage und Hilfslinien stehen aufrecht (0°), die Neigungsrichtung wird nicht bewertet, und es gibt Tipps zu Haltung und Drehung des iPads.

### Fortschritt
Diagramme zu Punkten, Tempo gegen Lesbarkeit (mit deinem persönlichen Limit), die am häufigsten falsch gelesenen Buchstaben und die Wochentest-Proben im Vergleich.

## Datenschutz
Alles bleibt auf dem Gerät: Übungsergebnisse werden lokal mit SwiftData gespeichert, die Texterkennung läuft über Apples Vision-Framework ohne Server.

## Voraussetzungen
- iPad mit iPadOS 18 oder neuer
- Apple Pencil (Squeeze und Schwebeposition nur mit dem Apple Pencil Pro)
- Xcode 16 oder neuer

## Einrichtung
1. Repository klonen und `Handwriting.xcodeproj` öffnen.
2. Für das Signieren `Config/Local.xcconfig.example` nach `Config/Local.xcconfig` kopieren und deine Apple-Team-ID eintragen. Die Datei wird nicht eingecheckt.
3. Dein iPad als Ziel wählen und starten.

## Projektstruktur
| Datei | Inhalt |
|---|---|
| `ItalicHand.swift` | Buchstaben-Definitionen, Layout, Verbindungen |
| `WritingCanvas.swift` | Schreibfläche (PencilKit), Linien, Vorschreiben, Stift-Messung, Squeeze |
| `StrokeAnalyzer.swift` | Auswertung und persönliche Basiswerte |
| `TextRecognizer.swift` | Texterkennung und Buchstaben-Abgleich |
| `Lessons.swift` | Übungspfad, Tageseinheit, Wort- und Satzsammlung |
| `PracticeView.swift` | Übungsansicht, Messanzeigen, Ergebnis |
| `ContentView.swift` | Inhaltsverzeichnis, Startseite, Fortschritt |
| `Theme.swift`, `Boil.metal` | Pergament-Optik und gezeichnetes Zittern der Ränder |

## Gestaltung
Die Optik orientiert sich an Leonardo da Vincis Notizbüchern: Pergament, Sepia-Tinte, Rötel und Palatino. Die Zitate auf der Startseite stammen aus seinen Notizbüchern (gemeinfrei); die deutschen Übersetzungen sind eigene.
