import SwiftUI

struct ScienceItem: Identifiable {
    let id = UUID()
    let emoji: String
    let feature: String
    let why: String
    let source: String
}

enum Science {
    static let items: [ScienceItem] = [
        ScienceItem(emoji: "⏳", feature: "Visueller Timer",
                    why: "ADHS geht häufig mit Schwierigkeiten in der Zeitwahrnehmung und -einschätzung einher. Barkley beschreibt ADHS als Störung der Selbstregulation, bei der zukünftige Ereignisse (und damit Zeit) schwächer das Verhalten steuern. Eine schrumpfende Fläche macht Zeit äußerlich sichtbar.",
                    source: "Barkley (1997), Psychological Bulletin; Toplak, Dockstader & Tannock (2006), Übersichtsarbeit zur Zeitwahrnehmung bei ADHS"),
        ScienceItem(emoji: "🎉", feature: "Sofortige Belohnung (XP, Konfetti, Abzeichen)",
                    why: "Nach dem Dual-Pathway-Modell reagieren viele Menschen mit ADHS besonders stark auf Verzögerung von Belohnung („delay aversion“). Kleine, sofortige Belohnungen überbrücken die Lücke bis zum eigentlichen Nutzen einer Aufgabe.",
                    source: "Sonuga-Barke (2002/2003), Dual-Pathway-Modell"),
        ScienceItem(emoji: "🔀", feature: "Wenn-Dann-Pläne",
                    why: "Implementierungsintentionen verknüpfen eine Handlung mit einer konkreten Situation. Das verbessert in vielen Studien die Umsetzung von Vorsätzen – und auch bei Kindern mit ADHS zeigten sich Vorteile für Handlungskontrolle.",
                    source: "Gollwitzer (1999), American Psychologist; Gawrilow & Gollwitzer (2008); Gawrilow, Gollwitzer & Oettingen (2011)"),
        ScienceItem(emoji: "👣", feature: "Mini-Schritte & „Nur 5 Minuten“",
                    why: "Große Aufgaben in kleine, konkrete Schritte zu zerlegen und den Start so leicht wie möglich zu machen, ist ein Kernbaustein kognitiver Verhaltenstherapie (KVT) für Erwachsene mit ADHS (Organisation, Planung, Umgang mit Aufschieben).",
                    source: "Safren et al. (2005, 2010; JAMA) – KVT für Erwachsene mit ADHS"),
        ScienceItem(emoji: "🔔", feature: "Externe Erinnerungen & Nachfassen",
                    why: "Schwächen im Arbeitsgedächtnis und prospektiven Gedächtnis machen es schwer, im richtigen Moment an Vorhaben zu denken. Externe Hinweise „am Ort der Handlung“ sind eine zentrale Kompensationsstrategie.",
                    source: "Barkley (Prinzip der externen Hinweisreize); NICE-Leitlinie NG87 (2018)"),
        ScienceItem(emoji: "🔁", feature: "Routinen",
                    why: "Gewohnheiten entstehen durch Wiederholung im gleichen Kontext und laufen dann mit weniger bewusster Steuerung ab. Das entlastet die exekutiven Funktionen.",
                    source: "Lally et al. (2010), European Journal of Social Psychology – Gewohnheitsbildung"),
        ScienceItem(emoji: "🏃", feature: "Bewegungspausen",
                    why: "Meta-Analysen zeigen, dass körperliche Aktivität kurzfristig Aufmerksamkeit und exekutive Funktionen bei ADHS verbessern kann.",
                    source: "Cerrillo-Urbina et al. (2015), Child: Care, Health and Development – Meta-Analyse"),
        ScienceItem(emoji: "🪞", feature: "Check-in (Energie, Schlaf, Basics)",
                    why: "Selbstbeobachtung ist Teil vieler Therapieprogramme. Schlafprobleme sind bei ADHS häufig und verstärken die Symptome. Wer seine Energie kennt, kann passende Aufgaben wählen.",
                    source: "NICE NG87; Übersichtsarbeiten zu Schlaf und ADHS"),
        ScienceItem(emoji: "💙", feature: "Verzeihende Serie & freundliche Sprache",
                    why: "Viele Erwachsene mit ADHS haben jahrelang Kritik erlebt. Alles-oder-nichts-Mechaniken („Serie verloren!“) können Scham auslösen und zum Abbruch führen. Darum zählt ein einzelner verpasster Tag nicht.",
                    source: "Klinischer Konsens; KVT-Ansätze zu dysfunktionalen Gedanken bei ADHS"),
        ScienceItem(emoji: "🎯", feature: "Eine Sache im Fokus („Jetzt dran“)",
                    why: "Lange Listen erhöhen die Entscheidungslast. Die App zeigt dir deshalb nur die nächste Aufgabe – passend zu deiner Energie.",
                    source: "Prinzip der Reizreduktion aus der ADHS-Psychoedukation")
    ]
}

struct ScienceView: View {
    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Tagwerk ist kein Ersatz für Diagnose, Therapie oder Medikation. Die App setzt Strategien um, die in Forschung und Leitlinien zu ADHS beschrieben werden.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                    ForEach(Science.items) { item in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                Text(item.emoji).font(.title)
                                Text(item.feature).font(.headline)
                            }
                            Text(item.why).font(.subheadline)
                            Label(item.source, systemImage: "book.closed")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    }
                }
                .padding()
            }
        }
        .navigationTitle("Wissenschaft")
    }
}

struct HelpView: View {
    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    helpCard(emoji: "🩺", title: "Ärztliche Hilfe",
                             text: "Bei Verdacht auf ADHS oder Fragen zur Behandlung: Hausarztpraxis, Psychiatrie oder Psychotherapie. Medikamente nur nach ärztlicher Verordnung einnehmen oder ändern.")
                    helpCard(emoji: "🤝", title: "ADHS Deutschland e.V.",
                             text: "Selbsthilfeverband mit Gruppen und Beratung in ganz Deutschland.\nadhs-deutschland.de")
                    helpCard(emoji: "🧭", title: "zentrales adhs-netz",
                             text: "Informationen für Betroffene, Angehörige und Fachleute.\nzentrales-adhs-netz.de")
                    helpCard(emoji: "📞", title: "TelefonSeelsorge (24/7, kostenlos)",
                             text: "0800 111 0 111 oder 0800 111 0 222\nWenn es dir richtig schlecht geht, bist du nicht allein.")
                    helpCard(emoji: "🚨", title: "Notfall",
                             text: "In akuter Gefahr: Notruf 112.")
                }
                .padding()
            }
        }
        .navigationTitle("Hilfe")
    }

    private func helpCard(emoji: String, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(emoji).font(.title)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .card()
    }
}
