import XCTest
@testable import IngutesTekstas

final class IngutesTekstasTests: XCTestCase {
    func testSSML() {
        XCTAssertEqual(SSML.paprastasTekstas("<speak>Labas, <emphasis>pasauli</emphasis> &amp; draugai</speak>"),
                       "Labas, pasauli & draugai")
        XCTAssertEqual(SSML.paprastasTekstas("Kairėn."), "Kairėn.")
        XCTAssertEqual(SSML.paprastasTekstas("  a\n\tb  "), "a b")
        XCTAssertEqual(SSML.paprastasTekstas("&lt;x&gt; &#261; &#x105;"), "<x> ą ą")
        XCTAssertEqual(SSML.paprastasTekstas("Tom &amp Jerry"), "Tom &amp Jerry")
    }

    func fonemos(_ s: String) -> [String] { s.map { String($0) } }

    func testRiba() {
        XCTAssertEqual(Skaidymas.fonemuRiba(maksID: 100), 48)
        XCTAssertEqual(Skaidymas.fonemuRiba(maksID: 13), 5)
        XCTAssertEqual(Skaidymas.fonemuRiba(maksID: 1), 1)
    }

    func testTrumpasNekarpomas() {
        let f = fonemos("labas rytas.")
        XCTAssertEqual(Skaidymas.gabalai(f, maksID: 100), [f])
    }

    func testPirmiausiaPoSkyrybos() {
        // riba 7: langas "aa, bbb " — kerpama po kablelio, ne ties paskutiniu tarpu
        let g = Skaidymas.gabalai(fonemos("aa, bbb ccc"), maksID: 17)
        XCTAssertEqual(g.first, fonemos("aa,"))
    }

    func testTolygusSkaidymasVengiaAnkstyvoKablelio() {
        let f = fonemos("aa, bbb ccc")
        let g = Skaidymas.gabalai(f, maksID: 17, vengtiTrumpuGabalu: true)
        XCTAssertEqual(g, [fonemos("aa, bbb"), fonemos("ccc")])
    }

    func testPastraipos() {
        XCTAssertEqual(SSML.paprastasTekstas("į Marsą\n\nBūtent taip", islaikytiPastraipas: true),
                       "į Marsą. Būtent taip")
        XCTAssertEqual(SSML.paprastasTekstas("<p>Labas!</p><p>Rytas</p>", islaikytiPastraipas: true),
                       "Labas! Rytas.")
    }

    func testTolygusSkaidymasTrumpaZodiPaliekaKitaiFraziai() {
        let f = fonemos("paprastos spynos ir palietus")
        let g = Skaidymas.gabalai(f, maksID: 41, vengtiTrumpuGabalu: true)
        XCTAssertEqual(g, [fonemos("paprastos spynos"), fonemos("ir palietus")])
    }

    func testSavybes() {
        let tekstas = "po dviejų šimtų metrų sukite kairėn, į gedimino prospektą; paskui tiesiai: šimtą metrų iki stotelės"
        let f = fonemos(tekstas)
        for maksID in [9, 13, 21, 41, 61, 101, 201] {
            let riba = Skaidymas.fonemuRiba(maksID: maksID)
            let g = Skaidymas.gabalai(f, maksID: maksID)
            XCTAssertFalse(g.isEmpty)
            for x in g {
                XCTAssertLessThanOrEqual(x.count, riba, "maksID \(maksID)")
                XCTAssertNotEqual(x.first, " ")
                XCTAssertNotEqual(x.last, " ")
            }
            // nieko neprarandama, išskyrus kirpimo vietų tarpus
            XCTAssertEqual(g.flatMap { $0 }.filter { $0 != " " }, f.filter { $0 != " " }, "maksID \(maksID)")
        }
    }

    func testTrumpasPirmasGabalas() {
        let tekstas = "na gerai, sukite kairėn, į gedimino prospektą; paskui tiesiai: šimtą metrų iki stotelės"
        let f = fonemos(tekstas)
        for vengti in [false, true] {
            let g = Skaidymas.gabalai(f, maksID: 201, maksPirmoID: 41, vengtiTrumpuGabalu: vengti)
            XCTAssertGreaterThan(g.count, 1)
            XCTAssertLessThanOrEqual(g[0].count, Skaidymas.fonemuRiba(maksID: 41))
            XCTAssertEqual(g[0].last, ",", "trumpas pirmas gabalas kerpamas tik po skyrybos")
            for x in g.dropFirst() {
                XCTAssertLessThanOrEqual(x.count, Skaidymas.fonemuRiba(maksID: 201))
            }
            XCTAssertEqual(g.flatMap { $0 }.filter { $0 != " " }, f.filter { $0 != " " })
        }
        // Be skyrybos ženklo pirmas gabalas lieka įprasto ilgio (sakinys neperkertamas be pauzės).
        let beKablelio = fonemos("po dviejų šimtų metrų sukite kairėn ir eikite tiesiai iki pat stotelės")
        XCTAssertEqual(Skaidymas.gabalai(beKablelio, maksID: 201, maksPirmoID: 41), Skaidymas.gabalai(beKablelio, maksID: 201))
        // Trumpas tekstas — vienas gabalas, kaip ir anksčiau.
        let trumpas = fonemos("labas rytas.")
        XCTAssertEqual(Skaidymas.gabalai(trumpas, maksID: 220, maksPirmoID: 70), [trumpas])
        // Be maksPirmoID — lygiai taip pat kaip anksčiau.
        XCTAssertEqual(Skaidymas.gabalai(f, maksID: 61), Skaidymas.gabalai(f, maksID: 61, maksPirmoID: nil))
    }

    func testAngliskiZenkluVardai() {   // Mac VoiceOver angliškas — Eglė, 2026-12-05
        XCTAssertEqual(SSML.lietuviskasZenkloVardas("comma"), "kablelis")
        XCTAssertEqual(SSML.lietuviskasZenkloVardas(" Question mark "), "klaustukas")
        XCTAssertEqual(SSML.lietuviskasZenkloVardas("Period"), "taškas")
        XCTAssertNil(SSML.lietuviskasZenkloVardas("The period ended."))
        XCTAssertNil(SSML.lietuviskasZenkloVardas("and"))
        XCTAssertEqual(SSML.lietuviskasZenkloVardas("at"), "eta")
        XCTAssertEqual(SSML.lietuviskasZenkloVardas("#"), "grotelės")
        XCTAssertEqual(SSML.lietuviskasZenkloVardas("*"), "žvaigždutė")
        XCTAssertEqual(SSML.lietuviskasZenkloVardas("@"), "eta")
        XCTAssertEqual(SSML.lietuviskasZenkloVardas("\\"), "atvirkštinis pasvirasis brūkšnys")
        XCTAssertNil(SSML.lietuviskasZenkloVardas("kablelis"))
    }
}
