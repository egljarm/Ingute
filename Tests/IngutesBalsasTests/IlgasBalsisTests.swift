import XCTest
@testable import IngutesBalsas

final class IlgasBalsisTests: XCTestCase {
    func f(_ s: String) -> [String] { s.unicodeScalars.map { String($0) } }
    func s(_ f: [String]) -> String { f.joined() }

    func testVienasZodis() {
        XCTAssertEqual(s(IngutesBalsas.ilgasKirciuotasBalsis(f("nusˌtatʲiːmai."))), "nusˌtaːtʲiːmai.")
        XCTAssertEqual(s(IngutesBalsas.ilgasKirciuotasBalsis(f("ˌɡeras"))), "ˌɡeːras")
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
}
