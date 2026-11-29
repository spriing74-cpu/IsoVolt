import SwiftUI
import SwiftData
import TipKit
import SignalSE

@main
struct IsoVoltApp: App {
    init() {
        try? Tips.configure([.displayFrequency(.immediate)])
    }

    var body: some Scene {
        WindowGroup {
            // Intro : film du signal SE (voie libre), puis l'écran principal.
            SignalSE.LancementSE(.voieLibre) { ContentView() }
        }
            .modelContainer(for: Releve.self)
    }
}
