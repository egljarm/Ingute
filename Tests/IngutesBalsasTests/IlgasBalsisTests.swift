import XCTest
@testable import IngutesBalsas

final class IlgasBalsisTests: XCTestCase {
    func f(_ s: String) -> [String] { s.unicodeScalars.map { String($0) } }
    func s(_ f: [String]) -> String { f.joined() }

    func testVienasZodis() {
        XCTAssertEqual(s(IngutesBalsas.ilgasKirciuotasBalsis(f("nusˌtatʲiːmai."))), "nusˌtaːtʲiːmai.")
        XCTAssertEqual(s(IngutesBalsas.ilgasKirciuotasBalsis(f("ˌɡeras"))), "ˌɡeras")   // e neilginama (dėšimt)
        XCTAssertEqual(s(IngutesBalsas.ilgasKirciuotasBalsis(f("nusˌtatʲiːmai"))), "nusˌtaːtʲiːmai")
        // Uždaras skiemuo, dvibalsis, jau ilgas, trumpinė — neliečiama.
        XCTAssertEqual(s(IngutesBalsas.ilgasKirciuotasBalsis(f("ˌtarpas"))), "ˌtarpas")
        XCTAssertEqual(s(IngutesBalsas.ilgasKirciuotasBalsis(f("ˌkartais"))), "ˌkartais")
        XCTAssertEqual(s(IngutesBalsas.ilgasKirciuotasBalsis(f("ˈl̩aiptai"))), "ˈl̩aiptai")
        XCTAssertEqual(s(IngutesBalsas.ilgasKirciuotasBalsis(f("ˋmʲetruː"))), "ˋmʲetruː")
        XCTAssertEqual(s(IngutesBalsas.ilgasKirciuotasBalsis(f("ˈoːkʲei"))), "ˈoːkʲei")
    }
}

final class PavieniaiZodziaiTests: XCTestCase {
    func f(_ s: String) -> [String] { s.unicodeScalars.map { String($0) } }
    func testPriesKableliIrVienas() {
        XCTAssertEqual(IngutesBalsas.ilginkPavieniusZodzius(f("nusˌtatʲiːmai, ˈvʲienas pranʲeˋɕɪmas")).joined(),
                       "nusˌtaːtʲiːmai, ˈvʲienas pranʲeˋɕɪmas")
        XCTAssertEqual(IngutesBalsas.ilginkPavieniusZodzius(f("nusˌtatʲiːmai.")).joined(), "nusˌtaːtʲiːmai.")
        // Sakinio viduryje, ne prieš kablelį — neliečiama.
        XCTAssertEqual(IngutesBalsas.ilginkPavieniusZodzius(f("nusˌtatʲiːmai mʲiːkˋtukas")).joined(), "nusˌtatʲiːmai mʲiːkˋtukas")
    }

    func testRPoPriebalsio() {
        func r(_ x: String) -> String { IngutesBalsas.rPoPriebalsio(x.unicodeScalars.map { String($0) }).joined() }
        XCTAssertEqual(r("inʲtʲeɡˈruotas"), "inʲtʲeɡə¹rˈuotas")
        XCTAssertEqual(r("pabˈrʲeeʒee"), "pabə¹rʲˈeeʒee")
        XCTAssertEqual(r("ˈtrʲiːs ˌɡraʒʲi"), "ˈtrʲiːs ˌɡraʒʲi")   // žodžio pradžia neliečiama
    }

    func testTvirtapradisAU() {
        func k(_ x: String) -> String { IngutesBalsas.tvirtapradisAU(x.unicodeScalars.map { String($0) }).joined() }
        XCTAssertEqual(k("bʲendˈrautʲi"), "bʲendˈraːʊtʲi")
        XCTAssertEqual(k("ˈjaunas ˈl̩aukʲe ˌdrauɡoː"), "ˈjaːʊnas ˈl̩aːʊkʲe ˌdrauɡoː")   // tvirtagalis ˌ — neliečiamas
        XCTAssertEqual(k("uˈʒaːwɡoː"), "uˈʒaːwɡoː")
    }

    func testVisosRKietos() {
        func k(_ x: String) -> String { IngutesBalsas.visosRKietos(x.unicodeScalars.map { String($0) }).joined() }
        XCTAssertEqual(k("ˈtrʲiːs"), "ˈtriːs")
        XCTAssertEqual(k("noːrˈʲeejau"), "noːrˈeejau")
        XCTAssertEqual(k("ˌmʲedʲis"), "ˌmʲedʲis")    // kiti minkšti priebalsiai lieka
        // „riu“, „rio“, „ria“: po balsio trumpa i, po priebalsio ir prieš „eu“ minkšta r (riu_E)
        XCTAssertEqual(k("nʲetuˋrʲu"), "nʲeturɪ¹ˋu")
        XCTAssertEqual(k("kuˌrʲuo"), "kurɪ¹ˌuo")
        XCTAssertEqual(k("kaˈrʲʊomʲenʲee"), "karɪ¹ˈʊomʲenʲee")
        XCTAssertEqual(k("ɡeˈrʲeuse"), "ɡerˈeuse")             // riau_A
        XCTAssertEqual(k("ˌkrʲeuɕee ˋɡrʲuvoː ˋtrʲuɕʲoː"), "ˌkrʲeuɕee ˋɡrʲuvoː ˋtrʲuɕʲoː")
    }

    func testTrisdesimtKietaR() {
        func k(_ x: String) -> String { IngutesBalsas.trisdesimtKietaR(x.unicodeScalars.map { String($0) }).joined() }
        XCTAssertEqual(k("ˋdu ɕɪmˌtai ˋtrisdʲeɕimt ˈvʲienas"), "ˋdu ɕɪmˌtai trˋisdʲeɕimt ˈvʲienas")
        XCTAssertEqual(k("trisdʲeɕimt"), "trisdʲeɕimt")
        XCTAssertEqual(k("ˈtriːs"), "ˈtriːs")          // „trys“ neliečiama
        XCTAssertEqual(k("ˈtrɪs"), "ˈtrɪs")
    }

    func testKirtisPoR() {
        func k(_ x: String) -> String { IngutesBalsas.kirtisPoPradziosR(x.unicodeScalars.map { String($0) }).joined() }
        XCTAssertEqual(k("noːˈrʲeejau"), "noːrˈʲeejau")       // vidurys, minkšta r po balsio
        XCTAssertEqual(k("ˌrʲeekʲe"), "rˌʲeekʲe")             // žodžio pradžia
        XCTAssertEqual(k("ˌruːbas"), "rˌuːbas")
        XCTAssertEqual(k("baˈras"), "barˈas")                 // kieta r po balsio — irgi (kirtis_r_B, 2026-12-02)
        XCTAssertEqual(k("pabˈrʲeeʒee"), "pabˈrʲeeʒee")       // po priebalsio — tvarko rPoPriebalsio
    }

    func testMinkstaRMinimumas() throws {
        let katalogas = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Modeliai")
        guard let b = try? IngutesBalsas(modeliuKatalogas: katalogas, gijos: 1) else { throw XCTSkip("nėra modelio") }
        let ids = b.sinteze.konfigas.ids(f("^ˈtrʲiːs ˈraːtas$"))
        let ribos = try XCTUnwrap(b.trukmiuRibos(ids))
        let r = ids.indices.filter { b.sinteze.konfigas.phonemeIDMap["r"]?.contains(ids[$0]) == true }
        XCTAssertEqual(ribos[r[0]], 3)   // minkšta
        XCTAssertEqual(ribos[r[1]], 2)   // kieta
    }

    func testFinderGalineR() throws {
        let katalogas = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Modeliai")
        guard let b = try? IngutesBalsas(modeliuKatalogas: katalogas, gijos: 1) else { throw XCTSkip("nėra modelio") }
        let ids = b.sinteze.konfigas.ids(f("^ˈfainʲdʲer, ˈfainʲdʲeras ˈbaːr$"))
        let ribos = try XCTUnwrap(b.trukmiuRibos(ids))
        let r = ids.indices.filter { b.sinteze.konfigas.phonemeIDMap["r"]?.contains(ids[$0]) == true }
        XCTAssertEqual(ribos[r[0]], 3)   // „Finder“
        XCTAssertEqual(ribos[r[1]], 2)   // kitas žodis — neliečiama
        XCTAssertEqual(ribos[r[2]], 2)
    }

    func testKirtisNiekadaPriesRPoBalsio() {
        func f(_ x: String) -> [String] { x.unicodeScalars.map { String($0) } }
        XCTAssertEqual(IngutesBalsas.kirtisPoPradziosR(f("ˌkur iːˋra ˌbaras")).joined(), "ˌkur iːrˋa ˌbaras")
        XCTAssertEqual(IngutesBalsas.kirtisPoPradziosR(f("ˋjɪs paˌraɕee")).joined(), "ˋjɪs parˌaɕee")
        XCTAssertEqual(IngutesBalsas.kirtisPoPradziosR(f("ˈstraipsnʲiː")).joined(), "ˈstraipsnʲiː")   // po priebalsio nekeičiam
    }

    func testSaulePaprastasAU() {
        func f(_ x: String) -> [String] { x.unicodeScalars.map { String($0) } }
        XCTAssertEqual(IngutesBalsas.tvirtapradisAU(f("ˈsauɭee ˌɕvʲietɕe")).joined(), "ˈsauɭee ˌɕvʲietɕe")
        XCTAssertEqual(IngutesBalsas.tvirtapradisAU(f("ˈjaunas")).joined(), "ˈjaːʊnas")
    }

    func testSvelninimas() {   // Eglė: e_raide_D_fade_60_ms
        let y = IngutesBalsas.svelnink(Array(repeating: 1, count: 100), sekundes: 0.1, sampleRate: 100)
        XCTAssertEqual(y.count, 100)
        XCTAssertEqual(y[0], 0)
        XCTAssertEqual(y[99], 0)
        XCTAssertEqual(y[5], 0.5, accuracy: 0.001)   // 10 ėminių įėjimas
        XCTAssertEqual(IngutesBalsas.svelnink([1, 1], sekundes: 0, sampleRate: 100), [1, 1])
    }

    func testGalineRaiKirtisAntI() {
        func f(_ x: String) -> [String] { x.unicodeScalars.map { String($0) } }
        func k(_ x: String) -> String { IngutesBalsas.galineRaiKirtisAntI(f(x)).joined() }
        XCTAssertEqual(k("vakaˌrais ˌmʲes"), "vakarɐˋɪs ˌmʲes")   // vakarais_D
        XCTAssertEqual(k("ɡeˌrais."), "ɡerɐˋɪs.")
        XCTAssertEqual(k("vakaˌrai"), "vakarɐˋɪ")
        XCTAssertEqual(k("tʲɪˌkrai"), "tʲɪˌkrai")        // po priebalsio — neliečiama
        XCTAssertEqual(k("ˌraitas"), "ˌraitas")           // ne žodžio galas
    }

    func testOrestasMinkstaR() {
        func f(_ x: String) -> [String] { x.unicodeScalars.map { String($0) } }
        func k(_ x: String) -> String { IngutesBalsas.kirtisPoPradziosR(IngutesBalsas.visosRKietos(f(x))).joined() }
        XCTAssertEqual(k("ˌtaː oːˋrʲestai, ˈl̩aiʃkoː"), "ˌtaː oːˋrʲestai, ˈl̩aiʃkoː")
        XCTAssertEqual(k("oːrʲesˋtu"), "oːrʲesˋtu")
        XCTAssertEqual(k("noːˋrʲestai"), "noːrˋestai")   // kitas žodis — kaip visada
        XCTAssertEqual(k("doːva¹nˈuː nʲeˌrʲeɪkʲe."), "doːva¹nˈuː nʲeˌreɪkʲe.")   // nereikia_B: kirtis prieš kietą r
        XCTAssertEqual(k("ˈtoːm ˌraɡanoːm ˈir"), "ˈtoːm ˌraɡanoːm ˈir")   // raganom_B: kirtis prieš r
        XCTAssertEqual(k("ˌraɡanoːs"), "rˌaɡanoːs")   // kitos formos — kaip visada
    }

    func testRitaMinkstaR() {
        func f(_ x: String) -> [String] { x.unicodeScalars.map { String($0) } }
        XCTAssertEqual(IngutesBalsas.visosRKietos(f("mokytoja rʲɪˋta.")).joined(), "mokytoja rʲɪˋta.")
        XCTAssertEqual(IngutesBalsas.visosRKietos(f("rʲɪˋtas")).joined(), "rɪˋtas")   // kitas žodis — kieta
    }

    func testTikrinaR() throws {
        let katalogas = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Modeliai")
        guard let b = try? IngutesBalsas(modeliuKatalogas: katalogas, gijos: 1) else { throw XCTSkip("nėra modelio") }
        let fon = IngutesBalsas.rPoPriebalsio(IngutesBalsas.visosRKietos(f("ˋjɪ ˋtʲikrʲɪna maˋnʲɛ")))
        let ids = b.sinteze.konfigas.ids(f("^") + IngutesBalsas.trukmiuZymes(fon).fonemos + f("$"))
        let ribos = try XCTUnwrap(b.trukmiuRibos(ids))
        let r = ids.indices.filter { b.sinteze.konfigas.phonemeIDMap["r"]?.contains(ids[$0]) == true }
        XCTAssertEqual(r.count, 1)
        XCTAssertEqual(ribos[r[0]], 3)
    }

    func testGrazinimuR3() throws {
        let katalogas = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Modeliai")
        guard let b = try? IngutesBalsas(modeliuKatalogas: katalogas, gijos: 1) else { throw XCTSkip("nėra modelio") }
        for x in ["pasiˈruːpʲɪnʲsʲu ɡə¹raːˋʒinʲɪmu.", "ɡə¹raːˈʒɪnʲtʲi", "vʲieˈnuoɭɪka, tə¹rˈiːɭɪka.", "tə¹rˈiːɭɪka"] {
            let fon = IngutesBalsas.rPoPriebalsio(IngutesBalsas.visosRKietos(f(x)))
            let ids = b.sinteze.konfigas.ids(f("^") + IngutesBalsas.trukmiuZymes(fon).fonemos + f("$"))
            let ribos = try XCTUnwrap(b.trukmiuRibos(ids))
            let r = ids.indices.filter { b.sinteze.konfigas.phonemeIDMap["r"]?.contains(ids[$0]) == true }
            XCTAssertGreaterThanOrEqual(ribos[r.last!], 3)
        }
    }
}

final class StiprinimoTests: XCTestCase {
    func testStiprinkNevirsijaVieneto() {
        var y: [Float] = [0.1, -0.3, 0.5, -0.9, 1.0]
        IngutesBalsas.stiprink(&y, 2.2)
        XCTAssertEqual(y[0], 0.22, accuracy: 1e-5)
        XCTAssertTrue(y.allSatisfy { abs($0) < 1 })
        XCTAssertLessThan(y[3], -0.8)
    }
}
