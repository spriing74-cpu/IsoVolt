# IsoVolt

Calcul d'isolement par méthode voltmétrique (MT00494 v05, annexe 1) : choix du voltmètre et de la source, saisie de
U, U+T et U−T, résultat R_ISO, ρ+ et ρ− avec verdict au seuil de 0,1 MΩ, historique des relevés.

## Contenu

| Dossier | Rôle |
|---|---|
| `App/` | App iPhone SwiftUI (iOS 26+), projet généré par XcodeGen |
| `App/Sources/Calcul.swift` | Logique de calcul (reprise de `maquettes/maquette-v4.html`) |
| `App/Tests/` | Tests du calcul (cas de référence CA 5003S / 24 V / 27-4-5 → 1,26 / 2,28 / 2,84 MΩ) |
| `App/Packages/SignalSE/` | Animation de lancement (signal SE) |
| `maquettes/` | Maquettes HTML successives |
| `docs/` | Plan du backend par chantier (à réviser pour le Hub SE) |

## Compiler

```bash
brew install xcodegen          # une fois
cd App && xcodegen generate    # crée IsoVolt.xcodeproj (non versionné)
open IsoVolt.xcodeproj
```

Tests en ligne de commande :

```bash
cd App && xcodebuild -project IsoVolt.xcodeproj -scheme IsoVolt \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test
```

## Fonctionnement des versions

- **`main` = la version validée**, celle installée sur le terrain. On n'y travaille jamais directement.
- **Une branche par changement**, partant de `main` : `amelioration/<sujet>` ou `correction/<sujet>`.
  On y compile, on lance les tests et on installe sur iPhone pour essayer.
- **Validation → pull request vers `main`** sur GitHub, puis fusion. Une branche non validée est corrigée ou abandonnée,
  `main` ne bouge pas.
- **À chaque fusion validée** : on augmente `MARKETING_VERSION` (et `CURRENT_PROJECT_VERSION`) dans `App/project.yml`
  et on pose une étiquette sur `main` (`v0.2.0`, `v0.3.0`…).
- **Revenir à une version précédente** : `git switch --detach v0.1.0`, puis `cd App && xcodegen generate`, compiler et
  installer.

| Version | Contenu |
|---|---|
| v0.1.0 | Première version validée : calcul MT00494, grandes cartes de mesure, historique, intro SignalSE, identifiant `fr.hubse.isovolt` |
