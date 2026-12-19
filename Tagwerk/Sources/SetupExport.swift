import SwiftUI

/// Einrichtung für die Übergabe an Anchor. Nur Planung und Einstellungen,
/// keine Aufgaben außer offenen Ausflügen, kein Haushalt, keine Tageslogs, keine Schlüssel.
struct SetupExport: Codable {
    var format = "tagwerk-setup"
    var version = 1
    var appVersion: String
    var exportedAt: Date
    var anchors: [AnchorTemplate]
    var quotas: [WorkQuota]
    var bookings: [QuotaBooking]
    var phase: Phase?
    var prepSamples: [Int]
    var ratios: [Double]
    var companions: [String: Companion]
    var packMemory: [String: [String]]
    var overrides: [String: EventOverride]
    var settings: Settings
    /// Offene Ausflüge mit Halten und Packliste. Anchor fragt beim Import einzeln nach.
    var trips: [TaskItem]
}

extension Store {
    func makeSetupExport() -> SetupExport {
        var s = settings
        // Geheimnisse und Laufzeit-Status gehören nicht in eine Datei
        s.googleKey = nil
        s.clockiStatus = nil
        s.clockiLastSync = nil
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        return SetupExport(appVersion: version, exportedAt: Date(), anchors: anchors, quotas: quotas,
                           bookings: bookings, phase: phase, prepSamples: prepSamples, ratios: ratios,
                           companions: companions, packMemory: packMemory, overrides: overrides,
                           settings: s, trips: tasks.filter { ($0.stops?.isEmpty == false) && !$0.isDone })
    }

    /// Schreibt die Datei in den temporären Ordner und gibt ihren Pfad zurück.
    func writeSetupExport() -> URL? {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(makeSetupExport()) else { return nil }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Tagwerk-Einrichtung-\(df.string(from: Date())).json")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}

/// Abschnitt unter Ich: Einrichtung an Anchor übergeben.
struct SetupExportSection: View {
    @Environment(Store.self) private var store
    @State private var file: URL?

    private var summary: String {
        let e = store.makeSetupExport()
        var parts = ["\(e.anchors.count) Anker"]
        if !e.quotas.isEmpty || !e.bookings.isEmpty { parts.append("Schichten und Nebenjob") }
        if !e.trips.isEmpty { parts.append(e.trips.count == 1 ? "1 offene Besorgung oder Ausflug" : "\(e.trips.count) offene Besorgungen und Ausflüge") }
        if !e.packMemory.isEmpty { parts.append("Packlisten") }
        parts.append("Einstellungen")
        return parts.joined(separator: ", ")
    }

    var body: some View {
        Section {
            if let file {
                ShareLink(item: file) {
                    Label("Datei sichern oder teilen", systemImage: "square.and.arrow.up")
                }
                Text("Am besten in der Dateien-App unter „Auf meinem iPhone“ sichern. Anchor liest sie dort ein und zeigt dir vorher eine Vorschau.")
                    .font(.caption).foregroundStyle(TW.muted)
            } else {
                Button {
                    file = store.writeSetupExport()
                } label: {
                    Label("Einrichtung an Anchor übergeben", systemImage: "arrow.right.doc.on.clipboard")
                }
            }
        } header: {
            Text("Umzug zu Anchor")
        } footer: {
            Text("Enthält: \(summary). Offene Besorgungen und Ausflüge wählst du in Anchor einzeln an oder ab. Keine anderen Aufgaben, kein Haushalt, keine Schlafdaten, kein Google-Schlüssel. Die Clocki-Anmeldung und der Napper-Kurzbefehl werden in Anchor neu eingerichtet.")
        }
    }
}
