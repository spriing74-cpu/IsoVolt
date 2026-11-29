import AppIntents

// Calcul accessible depuis Siri, Raccourcis et Spotlight, sans ouvrir l'app.

extension Voltmetre: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Voltmètre" }
    static var caseDisplayRepresentations: [Voltmetre: DisplayRepresentation] {
        [.pekly: "Pekly 891", .ca5003: "CA 5003S", .ca6536: "CA 6536R"]
    }
}

extension Source: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Source" }
    static var caseDisplayRepresentations: [Source: DisplayRepresentation] {
        [.huit: "8 V continu", .vingtQuatre: "24 V continu"]
    }
}

struct CalculerIsolementIntent: AppIntent {
    static var title: LocalizedStringResource { "Calculer l’isolement" }
    static var description: IntentDescription {
        IntentDescription("Calcule R_ISO, ρ+ et ρ− par la méthode voltmétrique (MT00494) et donne le verdict au seuil de 0,1 MΩ.")
    }

    @Parameter(title: "Voltmètre") var voltmetre: Voltmetre
    @Parameter(title: "Source") var source: Source
    @Parameter(title: "U (batterie)", description: "Tension batterie, en volts") var u: Double
    @Parameter(title: "U+T (pôle + / terre)", description: "En volts") var ut: Double
    @Parameter(title: "U−T (pôle − / terre)", description: "En volts, valeur absolue") var un: Double

    static var parameterSummary: some ParameterSummary {
        Summary("Calculer l’isolement avec \(\.$voltmetre) sur \(\.$source)") {
            \.$u
            \.$ut
            \.$un
        }
    }

    func perform() async throws -> some IntentResult & ReturnsValue<Double> & ProvidesDialog {
        let reglage = Reglage.pour(voltmetre, source)
        switch Calcul.evaluer(reglage: reglage, u: u, ut: ut, un: un) {
        case .resultat(let m):
            let verdict = m.conforme ? "conforme" : "sous le seuil de 0,1 mégohm"
            return .result(value: m.riso,
                           dialog: "R ISO \(Fmt.mohm(m.riso)) mégohms, \(verdict). ρ+ \(Fmt.mohm(m.rhoPlus)), ρ− \(Fmt.mohm(m.rhoMoins)) mégohms.")
        default:
            return .result(value: 0,
                           dialog: "Mesures incohérentes : U+T plus U−T doit rester inférieur à U.")
        }
    }
}

struct IsoVoltRaccourcis: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: CalculerIsolementIntent(),
                    phrases: ["Calculer l’isolement avec \(.applicationName)",
                              "Mesure d’isolement \(.applicationName)"],
                    shortTitle: "Calculer l’isolement",
                    systemImageName: "bolt.shield")
    }
}
