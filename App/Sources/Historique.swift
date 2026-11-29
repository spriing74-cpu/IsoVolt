import SwiftUI
import SwiftData

/// Un relevé enregistré sur le terrain (stocké en local avec SwiftData).
@Model
final class Releve {
    var date: Date = Date.now
    var modeleBrut: String = ""
    var source: Int = 0
    var u: Double = 0
    var ut: Double = 0
    var un: Double = 0
    var rv: Double = 0
    var riso: Double = 0
    var rhoPlus: Double = 0
    var rhoMoins: Double = 0
    var conforme: Bool = false
    var repere: String = ""

    init(modele: Voltmetre, source: Source, mesure m: Mesure, repere: String, date: Date = .now) {
        self.date = date
        self.modeleBrut = modele.rawValue
        self.source = source.rawValue
        self.u = m.u; self.ut = m.ut; self.un = m.un; self.rv = m.rv
        self.riso = m.riso; self.rhoPlus = m.rhoPlus; self.rhoMoins = m.rhoMoins
        self.conforme = m.conforme
        self.repere = repere.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var nomModele: String { Voltmetre(rawValue: modeleBrut)?.nom ?? modeleBrut }
}

struct HistoriqueView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var contexte
    @Query(sort: \Releve.date, order: .reverse) private var releves: [Releve]
    @State private var recherche = ""

    private var filtres: [Releve] {
        let q = recherche.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return releves }
        return releves.filter { $0.repere.localizedCaseInsensitiveContains(q) || $0.nomModele.localizedCaseInsensitiveContains(q) }
    }

    /// Relevés regroupés par jour, du plus récent au plus ancien.
    private var parJour: [(jour: Date, releves: [Releve])] {
        let cal = Calendar.current
        let groupes = Dictionary(grouping: filtres) { cal.startOfDay(for: $0.date) }
        return groupes.keys.sorted(by: >).map { ($0, groupes[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if releves.isEmpty {
                    ContentUnavailableView("Aucun relevé",
                                           systemImage: "list.bullet.clipboard",
                                           description: Text("Les relevés enregistrés depuis l’étape 3 apparaissent ici."))
                } else if filtres.isEmpty {
                    ContentUnavailableView.search(text: recherche)
                } else {
                    List {
                        ForEach(parJour, id: \.jour) { groupe in
                            Section(groupe.jour.formatted(.dateTime.weekday(.wide).day().month(.wide))) {
                                ForEach(groupe.releves) { LigneReleve(releve: $0) }
                                    .onDelete { indices in
                                        for i in indices { contexte.delete(groupe.releves[i]) }
                                        try? contexte.save()
                                    }
                            }
                        }
                    }
                    .searchable(text: $recherche, prompt: "Repère ou voltmètre")
                }
            }
            .navigationTitle("Historique")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Terminé") { dismiss() } }
                if !releves.isEmpty {
                    ToolbarItem(placement: .topBarLeading) { EditButton() }
                }
            }
        }
    }
}

private struct LigneReleve: View {
    let releve: Releve
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: releve.conforme ? "checkmark.seal.fill" : "xmark.octagon.fill")
                .font(.title2)
                .foregroundStyle(releve.conforme ? Color.okIso : Color.koIso)
            VStack(alignment: .leading, spacing: 2) {
                Text(releve.repere.isEmpty ? "Sans repère" : releve.repere)
                    .font(.headline)
                    .foregroundStyle(releve.repere.isEmpty ? .secondary : .primary)
                Text("\(releve.nomModele) · \(releve.source) V · \(releve.date.formatted(date: .omitted, time: .shortened))")
                    .font(.caption).foregroundStyle(.secondary)
                Text("ρ+ \(Fmt.mohm(releve.rhoPlus)) · ρ− \(Fmt.mohm(releve.rhoMoins)) MΩ")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 0) {
                Text(Fmt.mohm(releve.riso))
                    .font(.system(.title2, design: .rounded, weight: .semibold)).monospacedDigit()
                Text("MΩ").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
