import Foundation

/// Logique de calcul d'IsoVolt, reprise telle quelle de maquette-v4/v5/v6 (MT00494 v05, annexe 1).
enum Voltmetre: String, CaseIterable, Identifiable {
    case pekly, ca5003, ca6536
    var id: String { rawValue }
    var nom: String {
        switch self { case .pekly: "Pekly 891"; case .ca5003: "CA 5003S"; case .ca6536: "CA 6536R" }
    }
}

enum Source: Int, CaseIterable, Identifiable {
    case huit = 8, vingtQuatre = 24
    var id: Int { rawValue }
}

/// Résistance RV (en ohms) et calibre à régler pour un voltmètre et une source donnés.
struct Reglage: Equatable {
    let rv: Double
    let calibre: String

    static func pour(_ m: Voltmetre, _ s: Source) -> Reglage {
        switch (m, s) {
        case (.pekly, .huit): Reglage(rv: 150e3, calibre: "15 V")
        case (.pekly, .vingtQuatre): Reglage(rv: 500e3, calibre: "50 V")
        case (.ca5003, .huit): Reglage(rv: 200e3, calibre: "10 V")
        case (.ca5003, .vingtQuatre): Reglage(rv: 632e3, calibre: "30 V")
        case (.ca6536, _): Reglage(rv: 800e3, calibre: "Auto")
        }
    }
    var rvTexte: String { Fmt.nombre(rv / 1000) + " kΩ" }
    var calibreTexte: String { calibre == "Auto" ? "Auto-calibrage" : calibre }
}

struct Mesure: Equatable {
    static let seuil = 0.1          // MΩ
    static let plafond = 1e8        // Ω

    let rv: Double
    let u: Double, ut: Double, un: Double
    let a: Double       // |U−T|
    let s: Double       // U+T + |U−T|
    let k: Double       // U − s
    let riso: Double    // MΩ
    let rhoPlus: Double // MΩ
    let rhoMoins: Double // MΩ
    var conforme: Bool { riso >= Self.seuil }
    var polePlusEnDefaut: Bool { rhoPlus <= rhoMoins }
    var avertissement: String? {
        ut < 0 ? "U+T est négatif : une autre source est peut-être mélangée." : nil
    }
}

enum Verdict: Equatable {
    case aConfigurer, enAttente, incoherent
    case resultat(Mesure)
}

enum Calcul {
    static func evaluer(reglage: Reglage?, u: Double?, ut: Double?, un: Double?) -> Verdict {
        guard let reglage else { return .aConfigurer }
        guard let u, let ut, let un else { return .enAttente }
        let a = abs(un), s = ut + a, k = u - s
        if u <= 0 || k <= 0 { return .incoherent }
        let f: (Double) -> Double = { d in d <= 0 ? Mesure.plafond : min(Mesure.plafond, reglage.rv * k / d) }
        return .resultat(Mesure(rv: reglage.rv, u: u, ut: ut, un: un, a: a, s: s, k: k,
                                riso: f(s) / 1e6, rhoPlus: f(a) / 1e6, rhoMoins: f(ut) / 1e6))
    }

    static func lire(_ texte: String) -> Double? {
        Double(texte.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
    }

    /// Position 0…1 sur l'échelle logarithmique 0,01 → 100 MΩ.
    static func position(_ mohm: Double) -> Double {
        max(0, min(1, (log10(max(mohm, 1e-9)) + 2) / 4))
    }
}

enum Fmt {
    static func decimal(_ x: Double, _ d: Int) -> String {
        String(format: "%.\(d)f", x).replacingOccurrences(of: ".", with: ",")
    }
    static func nombre(_ x: Double) -> String {
        x == x.rounded() ? String(Int(x)) : decimal(x, 1)
    }
    static func mohm(_ m: Double) -> String {
        m >= 100 ? "100" : m >= 10 ? decimal(m, 1) : m >= 1 ? decimal(m, 2) : decimal(m, 3)
    }
}
