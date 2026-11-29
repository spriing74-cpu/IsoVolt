import SwiftUI
import SwiftData
import TipKit

// MARK: - Couleurs (clair / sombre)

extension Color {
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
    static let accentIso = dyn(0x1769AA, 0x8CC6F5)
    static let onAccentIso = dyn(0xFFFFFF, 0x06121D)
    static let okIso = dyn(0x0E6B42, 0x74E3AB)
    static let koIso = dyn(0xA4261D, 0xFF9D92)
}
private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// Hauteur disponible réduite (iPhone SE, écran extérieur de l'iPhone Duo, paysage) :
/// les cartes se resserrent pour que tout tienne sans défiler.
extension EnvironmentValues {
    @Entry var serre: Bool = false
}

// MARK: - Écran principal
//
// Écran compact (tient sans défiler quand le clavier est fermé) : réglage, mesures, résultat.
// Les mesures se saisissent au clavier iOS. Aucun geste n'est posé sur les champs ni sur
// leurs conteneurs : le toucher va directement au champ, d'une case à l'autre.

struct ContentView: View {
    @Environment(\.modelContext) private var contexte
    @AppStorage("isovolt.modele") private var modeleBrut = ""
    @AppStorage("isovolt.source") private var sourceBrute = 0
    @State private var u = ""
    @State private var ut = ""
    @State private var un = ""
    @State private var repere = ""
    @State private var enregistre = false
    @State private var demandeEnregistrement = false
    @State private var methode = false
    @State private var historique = false
    @State private var detail = false
    @FocusState private var focus: Champ?
    /// Mise en page décidée sur la taille de l'écran *sans* clavier : l'ouverture du clavier
    /// ne doit ni basculer en mode compact ni passer en deux colonnes (les chiffres sauteraient).
    @State private var compact = false
    @State private var deuxColonnes = false
    @Environment(\.horizontalSizeClass) private var classeLargeur

    enum Champ: CaseIterable { case u, ut, un }

    private let astuceMethode = AstuceMethode()

    private var modele: Voltmetre? { Voltmetre(rawValue: modeleBrut) }
    private var source: Source? { Source(rawValue: sourceBrute) }
    private var reglage: Reglage? { modele.flatMap { m in source.map { Reglage.pour(m, $0) } } }
    private var verdict: Verdict {
        Calcul.evaluer(reglage: reglage, u: Calcul.lire(u), ut: Calcul.lire(ut), un: Calcul.lire(un))
    }
    private var mesure: Mesure? { if case .resultat(let m) = verdict { m } else { nil } }
    private var incoherent: Bool { verdict == .incoherent }

    /// Champs encore vides ou illisibles, dans l'ordre de mesure.
    private var manquants: [String] {
        [(u, "U"), (ut, "U+T"), (un, "U−T")].filter { Calcul.lire($0.0) == nil }.map(\.1)
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView {
                    // Le contenu occupe au moins toute la hauteur disponible : la carte résultat
                    // s'étire jusqu'en bas, quel que soit l'iPhone (et suit les changements de taille
                    // de la fenêtre, iPhone Duo plié ou déplié compris).
                    miseEnPage(geo.size)
                        .environment(\.serre, compact)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 4)
                        .frame(minHeight: geo.size.height, alignment: .top)
                }
                .scrollBounceBehavior(.basedOnSize)
                .onAppear { adapter(a: geo.size) }
                .onChange(of: geo.size) { _, taille in adapter(a: taille) }
                .onChange(of: focus) { ancien, nouveau in
                    // Clavier qui s'ouvre : la carte Mesures monte en haut, les trois cases restent visibles.
                    if nouveau != nil, ancien == nil {
                        withAnimation(.smooth) { proxy.scrollTo("mesures", anchor: .top) }
                    }
                    // Clavier refermé : retour en haut, tout l'écran (et le résultat) redevient visible.
                    if nouveau == nil, ancien != nil {
                        withAnimation(.smooth) { proxy.scrollTo("resultat", anchor: .bottom) }
                    }
                }
            }
            }
            .background { FondVerre() }
            .navigationTitle("IsoVolt")
            .navigationSubtitle("MT00494")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { barreOutils }
            .sheet(isPresented: $methode) { MethodeView() }
            .sheet(isPresented: $historique) { HistoriqueView() }
            .sheet(isPresented: $detail) {
                if let m = mesure, let r = reglage { DetailView(mesure: m, reglage: r) }
            }
            .alert("Enregistrer le relevé", isPresented: $demandeEnregistrement) {
                TextField("Repère (engin, circuit…)", text: $repere)
                Button("Annuler", role: .cancel) {}
                Button("Enregistrer", action: enregistrer)
            } message: {
                if let m = mesure {
                    Text("R_ISO \(Fmt.mohm(m.riso)) MΩ, \(m.conforme ? "conforme" : "sous le seuil"). Repère facultatif.")
                }
            }
        }
        .tint(.accentIso)
        .onChange(of: [u, ut, un, modeleBrut, String(sourceBrute)]) { enregistre = false }
    }

    // MARK: Mise en page adaptative

    /// Largeur compacte (iPhone, Duo plié) : cartes empilées, le résultat s'étire jusqu'en bas.
    /// Largeur régulière (Duo déplié, grand écran) : deux colonnes, le résultat sur toute la hauteur.
    @ViewBuilder private func miseEnPage(_ taille: CGSize) -> some View {
        let serre = compact
        if deuxColonnes {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 8) {
                    carteReglage(serre: serre)
                    carteMesures(etirer: true).id("mesures")
                        .frame(maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                carteResultat(serre: serre).id("resultat")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxHeight: .infinity, alignment: .top)
        } else {
            VStack(spacing: 8) {
                carteReglage(serre: serre)
                carteMesures().id("mesures")
                carteResultat(serre: serre).id("resultat")
                    .frame(maxHeight: .infinity)
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    /// Recalcule la mise en page seulement quand le clavier est fermé.
    private func adapter(a taille: CGSize) {
        guard focus == nil else { return }
        compact = taille.height < 700
        deuxColonnes = classeLargeur == .regular || taille.width > taille.height
    }

    // MARK: Barre d'outils

    @ToolbarContentBuilder
    private var barreOutils: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Historique", systemImage: "clock.arrow.circlepath") { historique = true }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button("Nouvelle mesure", systemImage: "arrow.counterclockwise", action: nouvelleMesure)
                .disabled([u, ut, un].allSatisfy(\.isEmpty))
            Button("Méthode", systemImage: "info.circle") {
                methode = true
                astuceMethode.invalidate(reason: .actionPerformed)
            }
            .popoverTip(astuceMethode, arrowEdge: .top)
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button(focus == .un ? "OK" : "Suivant", action: suivant).fontWeight(.semibold)
        }
    }

    // MARK: 1 — voltmètre et source

    private func carteReglage(serre: Bool) -> some View {
        Etape(numero: 1, titre: "Voltmètre et source", faite: reglage != nil) {
            VStack(spacing: 8) {
                Picker("Voltmètre", selection: Binding(get: { modele }, set: { modeleBrut = $0?.rawValue ?? "" })) {
                    ForEach(Voltmetre.allCases) { Text($0.nom).tag(Optional($0)) }
                }
                .pickerStyle(.segmented)
                .controlSize(serre ? .small : .regular)
                Picker("Source", selection: Binding(get: { source }, set: { sourceBrute = $0?.rawValue ?? 0 })) {
                    ForEach(Source.allCases) { Text("\($0.rawValue) V continu").tag(Optional($0)) }
                }
                .pickerStyle(.segmented)
                .controlSize(serre ? .small : .regular)
                HStack {
                    Reglee(titre: "Calibre à régler", valeur: reglage?.calibreTexte)
                    Spacer(minLength: 8)
                    Reglee(titre: "RV", valeur: reglage?.rvTexte)
                }
                .padding(.horizontal, 4)
            }
        }
        .sensoryFeedback(.selection, trigger: modeleBrut)
        .sensoryFeedback(.selection, trigger: sourceBrute)
    }

    // MARK: 2 — mesures

    private func carteMesures(etirer: Bool = false) -> some View {
        Etape(numero: 2, titre: "Mesures", faite: manquants.isEmpty && !incoherent, note: "même calibre, dans l’ordre",
              etirer: etirer) {
            VStack(spacing: 10) {
                CarteMesure(sigle: "U", titre: "Batterie",
                            texte: $u, champ: .u, focus: $focus, erreur: incoherent)
                CarteMesure(sigle: "U+T", titre: "Pôle + / terre",
                            texte: $ut, champ: .ut, focus: $focus, erreur: incoherent)
                CarteMesure(sigle: "U−T", titre: "Pôle − / terre",
                            texte: $un, champ: .un, focus: $focus, erreur: incoherent)
            }
        }
    }

    // MARK: 3 — isolement général

    private func carteResultat(serre: Bool) -> some View {
        Etape(numero: 3, titre: "Isolement général", faite: mesure != nil,
              teinte: mesure.map { $0.conforme ? Color.green.opacity(0.2) : Color.red.opacity(0.2) },
              etirer: true) {
            VStack(spacing: 10) {
                ResultatView(mesure: mesure, etat: etat, explication: explication)
                // L'espace libre va entre le résultat et les boutons : ceux-ci restent en bas de la carte.
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Button("Détail", systemImage: "function") { detail = true }
                        .buttonStyle(.glass)
                    // Le libellé s'étire : le bouton va jusqu'au bord droit, aligné sur les tuiles ρ+ / ρ−.
                    Button { demandeEnregistrement = true } label: {
                        Label(enregistre ? "Enregistré" : "Enregistrer",
                              systemImage: enregistre ? "checkmark" : "tray.and.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(enregistre)
                }
                .controlSize(serre ? .regular : .large)
                .disabled(mesure == nil)
                .sensoryFeedback(.success, trigger: enregistre) { _, n in n }
            }
        }
        .animation(.smooth, value: mesure)
        .sensoryFeedback(trigger: mesure?.conforme) { ancien, nouveau in
            guard let nouveau, ancien != nouveau else { return nil }
            return nouveau ? .success : .warning
        }
    }

    private var etat: EtatResultat {
        switch verdict {
        case .aConfigurer: .attente("Choisir le voltmètre")
        case .enAttente: .attente("Saisir " + manquants.joined(separator: ", "))
        case .incoherent: .incoherent
        case .resultat(let m): m.conforme ? .conforme : .sousSeuil
        }
    }

    /// Explication chiffrée quand le calcul est impossible.
    private var explication: String? {
        guard incoherent, let vu = Calcul.lire(u), let vt = Calcul.lire(ut), let vn = Calcul.lire(un) else { return nil }
        if vu <= 0 { return "U doit être positif." }
        let somme = vt + abs(vn)
        return "U+T + U−T = \(Fmt.decimal(somme, 1)) V : il faut moins que U = \(Fmt.decimal(vu, 1)) V. Vérifiez les mesures."
    }

    // MARK: Actions

    private func suivant() {
        switch focus {
        case .u: focus = .ut
        case .ut: focus = .un
        default: focus = nil
        }
    }

    private func nouvelleMesure() {
        withAnimation(.smooth) { u = ""; ut = ""; un = ""; repere = "" }
        enregistre = false
        focus = .u
    }

    private func enregistrer() {
        guard let modele, let source, let m = mesure else { return }
        contexte.insert(Releve(modele: modele, source: source, mesure: m, repere: repere))
        try? contexte.save()
        repere = ""
        withAnimation(.smooth) { enregistre = true }
    }
}

// MARK: - Astuce TipKit

struct AstuceMethode: Tip {
    var title: Text { Text("Première mesure ?") }
    var message: Text? { Text("Le rappel de la méthode et des formules est ici.") }
    var image: Image? { Image(systemName: "info.circle") }
}

// MARK: - Fond

private struct FondVerre: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let clair = scheme == .light
        ZStack {
            (clair ? Color(red: 0.875, green: 0.91, blue: 0.945) : Color(red: 0.024, green: 0.043, blue: 0.07))
            Circle().fill(clair ? Color(red: 0.435, green: 0.70, blue: 0.94) : Color(red: 0.11, green: 0.37, blue: 0.64))
                .frame(width: 360).blur(radius: 70).offset(x: -120, y: -300)
            Circle().fill(clair ? Color(red: 0.37, green: 0.82, blue: 0.75) : Color(red: 0.07, green: 0.5, blue: 0.44))
                .frame(width: 320).blur(radius: 70).offset(x: 150, y: 40)
            Circle().fill(clair ? Color(red: 0.95, green: 0.85, blue: 0.66) : Color(red: 0.42, green: 0.31, blue: 0.13))
                .frame(width: 300).blur(radius: 70).offset(x: -90, y: 360)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Composants

/// Carte de verre numérotée : le numéro devient une coche quand l'étape est remplie.
private struct Etape<Contenu: View>: View {
    let numero: Int
    let titre: String
    let faite: Bool
    var note: String? = nil
    var teinte: Color? = nil
    /// La carte s'étire pour occuper toute la hauteur que lui laisse son conteneur.
    var etirer = false
    @ViewBuilder let contenu: Contenu
    @Environment(\.serre) private var serre

    var body: some View {
        VStack(alignment: .leading, spacing: serre ? 6 : 8) {
            HStack(spacing: 8) {
                Image(systemName: faite ? "checkmark.circle.fill" : "\(numero).circle")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(faite ? Color.accentIso : .secondary)
                    .contentTransition(.symbolEffect(.replace))
                Text(titre).font(.subheadline.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                if let note { Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            .frame(minHeight: 24)
            contenu
        }
        .frame(maxHeight: etirer ? .infinity : nil, alignment: .top)
        .padding(serre ? 10 : 12)
        .glassEffect(teinte.map { .regular.tint($0) } ?? .regular, in: .rect(cornerRadius: 26))
    }
}

private struct Reglee: View {
    let titre: String
    let valeur: String?
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(titre).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(valeur ?? "—").font(.system(.headline, design: .rounded))
                .foregroundStyle(valeur == nil ? .tertiary : .primary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Grande carte de mesure : nom en petit en haut, valeur en très grand au centre.
/// Le champ texte occupe le centre de la carte ; tout le reste de la carte est un bouton placé
/// *derrière* le champ, qui lui donne le focus. Aucun geste n'est posé par-dessus le champ :
/// on passe d'une carte à l'autre d'un seul toucher, clavier ouvert.
private struct CarteMesure: View {
    let sigle: String
    let titre: String
    @Binding var texte: String
    let champ: ContentView.Champ
    var focus: FocusState<ContentView.Champ?>.Binding
    var erreur = false
    var aide: String? = nil

    @ScaledMetric(relativeTo: .largeTitle) private var taille: CGFloat = 40
    @Environment(\.serre) private var serre
    private var actif: Bool { focus.wrappedValue == champ }
    private var rempli: Bool { Calcul.lire(texte) != nil }
    private var contour: Color { erreur ? .koIso : .accentIso }

    var body: some View {
        TextField("0,0", text: $texte)
            .keyboardType(.decimalPad)
            .focused(focus, equals: champ)
            // Petite hauteur : nom à gauche, valeur à droite, sur une seule ligne.
            .multilineTextAlignment(serre ? .trailing : .center)
            .font(.system(size: serre ? taille * 0.7 : taille, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(erreur ? Color.koIso : .primary)
            .padding(.horizontal, 56)
            .padding(.top, serre ? 8 : 26).padding(.bottom, serre ? 8 : 2)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("\(sigle), \(titre), en volts")
            .accessibilityHint(aide ?? "")
            // En-tête : sigle + nom, et coche quand la carte est remplie.
            .overlay(alignment: serre ? .leading : .top) {
                HStack(spacing: 6) {
                    Text(sigle).font(.caption.weight(.bold)).foregroundStyle(Color.onAccentIso)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.accentIso, in: .capsule)
                    Text(titre).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    if let aide { Text("· \(aide)").font(.caption).foregroundStyle(.tertiary) }
                    Spacer(minLength: 4)
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3).foregroundStyle(Color.accentIso)
                        .opacity(rempli && !erreur && !serre ? 1 : 0)
                        .scaleEffect(rempli && !erreur ? 1 : 0.5)
                        .animation(.bouncy, value: rempli)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 14).padding(.top, serre ? 0 : 12)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .overlay(alignment: .trailing) {
                Text("V").font(.title2.weight(.semibold)).foregroundStyle(.secondary)
                    .padding(.trailing, 20).padding(.top, serre ? 0 : 20)
                    .allowsHitTesting(false)
            }
            // Le reste de la carte : un bouton derrière le champ, qui sélectionne la carte.
            .background {
                Button { focus.wrappedValue = champ } label: {
                    Rectangle().fill(.clear).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
            }
            .background(.background.opacity(actif ? 0.92 : 0.55), in: .rect(cornerRadius: 22))
            .overlay {
                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder(contour, lineWidth: actif || erreur ? 2.5 : 0)
                    .allowsHitTesting(false)
            }
            .shadow(color: actif ? Color.accentIso.opacity(0.25) : .clear, radius: 12, y: 4)
            .animation(.smooth(duration: 0.25), value: actif)
    }
}

enum EtatResultat: Equatable {
    case attente(String), incoherent, conforme, sousSeuil
    var texte: String {
        switch self {
        case .attente(let t): t
        case .incoherent: "Incohérent"
        case .conforme: "Conforme"
        case .sousSeuil: "Sous le seuil"
        }
    }
    var symbole: String {
        switch self {
        case .attente: "hourglass"
        case .incoherent: "exclamationmark.triangle.fill"
        case .conforme: "checkmark.seal.fill"
        case .sousSeuil: "xmark.octagon.fill"
        }
    }
    var couleur: Color {
        switch self {
        case .attente: .secondary
        case .conforme: .okIso
        case .incoherent, .sousSeuil: .koIso
        }
    }
}

/// Valeur principale, échelle et résistances par pôle. Hauteur stable, avec ou sans résultat.
private struct ResultatView: View {
    @Environment(\.serre) private var serre
    let mesure: Mesure?
    let etat: EtatResultat
    let explication: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(mesure.map { Fmt.mohm($0.riso) } ?? "—")
                        .font(.system(size: serre ? 34 : 44, weight: .semibold, design: .rounded))
                        .monospacedDigit().tracking(-1)
                        .foregroundStyle(mesure == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
                        .contentTransition(.numericText(value: mesure?.riso ?? 0))
                        .minimumScaleFactor(0.6).lineLimit(1)
                    Text("MΩ").font(.headline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Label(etat.texte, systemImage: etat.symbole)
                    .font(.footnote.weight(.bold)).foregroundStyle(etat.couleur)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(.background.opacity(0.7), in: .capsule)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(mesure.map { "R ISO \(Fmt.mohm($0.riso)) mégohms, \(etat.texte)" } ?? etat.texte)

            if let explication {
                Label(explication, systemImage: "exclamationmark.triangle")
                    .font(.footnote.weight(.medium)).foregroundStyle(Color.koIso)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Jauge(valeur: mesure?.riso, couleur: etat.couleur)
            }

            if let w = mesure?.avertissement {
                Label(w, systemImage: "exclamationmark.triangle").font(.caption.weight(.medium)).foregroundStyle(Color.koIso)
            }

            HStack(spacing: 8) {
                Pole(titre: "ρ+ · pôle +", valeur: mesure?.rhoPlus,
                     defaut: mesure.map { !$0.conforme && $0.polePlusEnDefaut } ?? false)
                Pole(titre: "ρ− · pôle −", valeur: mesure?.rhoMoins,
                     defaut: mesure.map { !$0.conforme && !$0.polePlusEnDefaut } ?? false)
            }
        }
    }
}

private struct Pole: View {
    @Environment(\.serre) private var serre
    let titre: String
    let valeur: Double?
    let defaut: Bool
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(defaut ? "\(titre) · défaut" : titre).font(.caption.weight(.semibold))
                .foregroundStyle(defaut ? Color.koIso : .secondary).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Text(valeur.map(Fmt.mohm) ?? "—").font(.system(.title3, design: .rounded, weight: .semibold))
                .monospacedDigit().foregroundStyle(valeur == nil ? .tertiary : .primary)
                .contentTransition(.numericText(value: valeur ?? 0))
        }
        .padding(.horizontal, 12).padding(.vertical, serre ? 5 : 8)
        .frame(maxWidth: .infinity)
        .background(.background.opacity(0.6), in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

/// Échelle logarithmique 0,01 → 100 MΩ, repère de seuil à 0,1.
private struct Jauge: View {
    @Environment(\.serre) private var serre
    let valeur: Double?
    let couleur: Color
    private var p: Double { valeur.map(Calcul.position) ?? 0 }

    var body: some View {
        VStack(spacing: 3) {
            GeometryReader { g in
                let w = g.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(0.12)).frame(height: 4)
                    Capsule().fill(couleur).frame(width: w * p, height: 4).opacity(valeur == nil ? 0 : 1)
                    Capsule().fill(.primary).frame(width: 2, height: 14).offset(x: w * 0.25 - 1)
                    Circle().fill(.background).overlay(Circle().strokeBorder(couleur, lineWidth: 2.5))
                        .frame(width: 14, height: 14).shadow(color: .black.opacity(0.2), radius: 3, y: 1)
                        .offset(x: w * p - 7).opacity(valeur == nil ? 0 : 1)
                }
                .frame(height: 14)
            }
            .frame(height: 14)
            .animation(.smooth(duration: 0.4), value: p)
            if !serre {
                HStack {
                    Text("0,01"); Spacer(); Text("seuil 0,1").offset(x: -14); Spacer(); Text("1"); Spacer(); Text("10"); Spacer(); Text("100")
                }
                .font(.caption2.weight(.semibold)).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Détail du calcul

private struct DetailView: View {
    @Environment(\.dismiss) private var dismiss
    let mesure: Mesure
    let reglage: Reglage
    var body: some View {
        let m = mesure, rv = Fmt.nombre(reglage.rv / 1000), k = Fmt.decimal(m.k, 2)
        NavigationStack {
            List {
                Section("Mesures") {
                    LabeledContent("RV", value: "\(rv) kΩ")
                    LabeledContent("U", value: "\(Fmt.decimal(m.u, 2)) V")
                    LabeledContent("U+T", value: "\(Fmt.decimal(m.ut, 2)) V")
                    LabeledContent("U−T", value: "\(Fmt.decimal(m.a, 2)) V")
                }
                Section("Calcul") {
                    Text("k = \(Fmt.decimal(m.u, 2)) − (\(Fmt.decimal(m.ut, 2)) + \(Fmt.decimal(m.a, 2))) = \(k) V")
                    Text("R_ISO = \(rv) × \(k) ÷ \(Fmt.decimal(m.s, 2)) = \(Fmt.mohm(m.riso)) MΩ")
                    Text("ρ+ = \(rv) × \(k) ÷ \(Fmt.decimal(m.a, 2)) = \(Fmt.mohm(m.rhoPlus)) MΩ")
                    Text("ρ− = \(rv) × \(k) ÷ \(Fmt.decimal(m.ut, 2)) = \(Fmt.mohm(m.rhoMoins)) MΩ")
                }
                .font(.subheadline).monospacedDigit()
                .textSelection(.enabled)
            }
            .navigationTitle("Détail du calcul")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Terminé") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Méthode

private struct EtapeMethode: View {
    let numero: Int
    let texte: String
    var body: some View {
        Label {
            Text(texte)
        } icon: {
            Image(systemName: "\(numero).circle.fill").foregroundStyle(Color.accentIso).font(.title3)
        }
    }
}

private struct MethodeView: View {
    @Environment(\.dismiss) private var dismiss
    static let etapes: [String] = [
        "Reliez le voltmètre à la terre par la résistance de sécurité de 5 kΩ.",
        "Gardez le même calibre pour les trois mesures.",
        "Mesurez U, puis U+T, puis U−T. Ne mesurez jamais les deux polarités en même temps.",
        "U+T doit être positif, U−T négatif (saisi en valeur absolue). Sinon, une autre source est peut-être mélangée.",
    ]
    var body: some View {
        NavigationStack {
            List {
                Section("Mode opératoire") {
                    ForEach(0..<Self.etapes.count, id: \.self) { i in
                        EtapeMethode(numero: i + 1, texte: Self.etapes[i])
                    }
                }
                Section("Formules") {
                    Text("k = U − (U+T + U−T)\nR_ISO = RV × k ÷ (U+T + U−T)\nρ+ = RV × k ÷ U−T\nρ− = RV × k ÷ U+T")
                        .font(.subheadline).monospacedDigit()
                }
                Section {
                    Label("Seuil de conformité : 0,1 MΩ. Valeurs plafonnées à 100 MΩ.", systemImage: "checkmark.seal")
                    Label("Voltmètres interdits : FLUKE 187, 189, 287 et tout appareil sous 10 kΩ/V.", systemImage: "nosign")
                } footer: {
                    Text("Référence : MT00494 v05, annexe 1.")
                }
            }
            .navigationTitle("Méthode voltmétrique")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Terminé") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview("Clair") {
    ContentView().modelContainer(for: Releve.self, inMemory: true)
}
#Preview("Sombre, texte large") {
    ContentView().modelContainer(for: Releve.self, inMemory: true)
        .preferredColorScheme(.dark).dynamicTypeSize(.accessibility2)
}
