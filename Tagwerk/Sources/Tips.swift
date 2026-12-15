import Foundation

struct Tip: Identifiable {
    let id = UUID()
    let title: String
    let text: String
}

enum Tips {
    static let all: [Tip] = [
        Tip(title: "Nur anfangen, nicht fertig werden",
            text: "Stell dir 5 Minuten. Danach darfst du aufhören. Meistens machst du weiter – der Start ist der schwerste Teil."),
        Tip(title: "Wenn-Dann-Pläne",
            text: "„Wenn ich vom Frühstück aufstehe, dann räume ich die Spülmaschine aus.“ Solche Pläne helfen nachweislich beim Umsetzen."),
        Tip(title: "Zeit sichtbar machen",
            text: "Zeit fühlt sich mit ADHS oft unsichtbar an. Ein Timer, der schrumpft, macht sie greifbar."),
        Tip(title: "Rechne mit Puffer",
            text: "Fast alle unterschätzen, wie lange Dinge dauern – mit ADHS noch mehr. Plane 50 % mehr Zeit ein."),
        Tip(title: "Body Doubling",
            text: "Arbeite neben jemandem – im selben Raum oder per Videocall. Die bloße Anwesenheit hilft vielen beim Dranbleiben."),
        Tip(title: "Bewegung ist Medizin fürs Gehirn",
            text: "Schon 10–20 Minuten Bewegung können Aufmerksamkeit und Stimmung kurzfristig verbessern."),
        Tip(title: "Alles aus dem Kopf",
            text: "Dein Arbeitsgedächtnis ist kein Notizbuch. Schreib jeden Gedanken sofort auf – der Plus-Knopf ist dafür da."),
        Tip(title: "Die Umgebung arbeitet für dich",
            text: "Lege Dinge dorthin, wo du sie brauchst: Schlüssel an die Tür, Tabletten neben die Kaffeemaschine."),
        Tip(title: "Belohnung sofort",
            text: "Das ADHS-Gehirn reagiert stark auf unmittelbare Belohnungen. Gönn dir nach einer Aufgabe direkt etwas Kleines."),
        Tip(title: "Schlaf schützt Fokus",
            text: "Zu wenig Schlaf verstärkt Unaufmerksamkeit und Impulsivität. Eine feste Abendroutine hilft beim Runterfahren."),
        Tip(title: "Selbstmitgefühl statt Druck",
            text: "Sprich mit dir wie mit einer guten Freundin oder einem guten Freund. Scham lähmt, Freundlichkeit bringt dich weiter."),
        Tip(title: "Eiweiß am Morgen",
            text: "Ein Frühstück mit Eiweiß hält länger satt – und Medikamente wirken oft besser, wenn du nicht hungrig bist."),
        Tip(title: "Langweiliges koppeln",
            text: "Kombiniere ungeliebte Aufgaben mit etwas Schönem: Wäsche falten mit Lieblingspodcast."),
        Tip(title: "Drei Dinge reichen",
            text: "Wähle pro Tag höchstens drei wichtige Aufgaben. Alles darüber hinaus ist Bonus."),
        Tip(title: "Zu große Aufgabe?",
            text: "Wenn du eine Aufgabe immer wieder schiebst, ist sie zu groß. Teile sie in Schritte, die unter 5 Minuten dauern.")
    ]
}
