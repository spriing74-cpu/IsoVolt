import XCTest
@testable import IsoVolt

final class CalculTests: XCTestCase {
    func testCas375x812() {
        let r = Reglage.pour(.ca5003, .vingtQuatre)
        XCTAssertEqual(r.calibre, "30 V"); XCTAssertEqual(r.rv, 632e3)
        guard case .resultat(let m) = Calcul.evaluer(reglage: r, u: 27, ut: 4, un: 5) else { return XCTFail() }
        XCTAssertEqual(Fmt.mohm(m.riso), "1,26")
        XCTAssertEqual(Fmt.mohm(m.rhoPlus), "2,28")
        XCTAssertEqual(Fmt.mohm(m.rhoMoins), "2,84")
        XCTAssertTrue(m.conforme)
    }
    func testSousSeuil() {
        let r = Reglage.pour(.pekly, .huit)
        guard case .resultat(let m) = Calcul.evaluer(reglage: r, u: 8, ut: 3.9, un: 4) else { return XCTFail() }
        XCTAssertFalse(m.conforme)
    }
    func testIncoherent() {
        XCTAssertEqual(Calcul.evaluer(reglage: Reglage.pour(.pekly, .huit), u: 8, ut: 5, un: 4), .incoherent)
    }
    func testAttente() {
        XCTAssertEqual(Calcul.evaluer(reglage: Reglage.pour(.pekly, .huit), u: 8, ut: nil, un: 4), .enAttente)
        XCTAssertEqual(Calcul.evaluer(reglage: nil, u: 8, ut: 1, un: 1), .aConfigurer)
    }
    func testVirgule() { XCTAssertEqual(Calcul.lire("27,5"), 27.5) }

    /// Cas remonté du terrain : U = 24 V, U+T = 21 V, CA 5003S sur 24 V.
    func testBatterie24PolePlus21() {
        let r = Reglage.pour(.ca5003, .vingtQuatre)
        // U−T pas encore saisi : en attente.
        XCTAssertEqual(Calcul.evaluer(reglage: r, u: 24, ut: 21, un: nil), .enAttente)
        // U−T = 3 V : U+T + U−T = U, k = 0 → incohérent selon la règle de la maquette v4.
        XCTAssertEqual(Calcul.evaluer(reglage: r, u: 24, ut: 21, un: 3), .incoherent)
        // U−T = 2 V : k = 1 V → R_ISO = 632 × 1 ÷ 23 ≈ 0,027 MΩ, sous le seuil.
        guard case .resultat(let m) = Calcul.evaluer(reglage: r, u: 24, ut: 21, un: 2) else { return XCTFail() }
        XCTAssertEqual(Fmt.mohm(m.riso), "0,027")
        XCTAssertFalse(m.conforme)
        XCTAssertTrue(m.polePlusEnDefaut == false) // ρ+ = 0,316 > ρ− = 0,030 : c'est le pôle − qui est en défaut
    }
}
