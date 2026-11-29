# SignalSE pour iPhone

Animation de lancement de 3,3 secondes, à 60 images par seconde. Le package embarque les films avec la plaque F centrée et les six voies. Il cible iOS 15 et les versions ultérieures.

## Ajouter le package dans Xcode

1. Décompresser l’archive et conserver le dossier SignalSE avec le projet, par exemple dans un dossier Packages.
2. Dans Xcode, choisir **File → Add Package Dependencies… → Add Local…**.
3. Sélectionner le dossier SignalSE qui contient Package.swift, puis associer le produit **SignalSE** à la cible de l’app.

Si la première version de LancementSE.swift avait été ajoutée manuellement à la cible, décocher son **Target Membership** pour utiliser le lecteur du package. Les vidéos du package sont incluses automatiquement.

## SwiftUI

Dans le fichier App existant, importer SignalSE et envelopper la vue d’accueil dans le WindowGroup.

```swift
import SwiftUI
import SignalSE

@main
struct HubSEApp: App {
    var body: some Scene {
        WindowGroup {
            SignalSE.LancementSE(.voieLibre) {
                ContentView()
            }
        }
    }
}
```

Les trois variantes sont `.voieLibre`, `.semaphore` et `.avertissement`. Remplacer ContentView par l’accueil de l’app. Conserver un seul point d’entrée @main.

## UIKit

Depuis le contrôleur d’accueil, appeler cette méthode une fois, au premier viewDidAppear. Ce drapeau évite une seconde présentation lorsque l’accueil redevient visible.

```swift
import UIKit
import SignalSE

// Dans le contrôleur d’accueil
private var introPresentee = false

override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    guard !introPresentee else { return }
    introPresentee = true
    guard !UIAccessibility.isReduceMotionEnabled else { return }
    let intro = SignalIntroController(.voieLibre) { [weak self] in
        self?.dismiss(animated: false)
    }
    present(intro, animated: false)
}
```

## Affichage

Conserver l’écran de lancement statique d’iOS. La vidéo commence lorsque l’app prend la main. Un fond bleu nuit RVB 13, 23, 35 raccorde les deux écrans. Le lecteur respecte le réglage Réduire les animations.

Le lecteur remplit la fenêtre bord à bord, respecte les proportions du dessin et centre le recadrage. Il choisit un film portrait compact ou haute définition selon la largeur physique disponible. Une composition dédiée au paysage présente le même instant de l’animation si l’iPhone pivote. Les orientations autorisées restent celles de la cible Xcode.

