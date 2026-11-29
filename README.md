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
