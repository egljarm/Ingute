// Kirčių tikrinimas su Pijaus Kasparaičio (LIEPA) kirčiuotoju — tik kūrimo įrankis, į programą nekeliauja.
// Paleidžiama tik nurodžius sukompiliuotą stress_text: PIJUS=/kelias/stress_text swift test --filter PijausTikrinimas
// Žodžiai — iš KIRCIU_TEKSTAI (failai per „|“) ir lt_kirciai_pataisos.tsv. Ataskaita — KIRCIU_ATASKAITA.
import Foundation
import XCTest
@testable import IngutesTarimas

final class PijausTikrinimas: XCTestCase {
    static let cp1257 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
        CFStringEncoding(CFStringEncodings.windowsBalticRim.rawValue)))
    static let zenklai: [Character: Unicode.Scalar] = ["^": LithuanianPhonemizer.acute, "~": LithuanianPhonemizer.circumflex, "`": LithuanianPhonemizer.grave]

    /// Žodis su lietuviškais kirčio ženklais: grupė `g`, ženklas ˈ ˌ ˋ.
    static func pazymetas(_ zodis: String, _ g: Int, _ m: Unicode.Scalar) -> String {
        var raides = Array(zodis)
        let grupes = LithuanianPhonemizer.letterVowelGroups(zodis)
        guard g < grupes.count else { return zodis }
        var r = grupes[g]
        if r.count > 1, String(raides[r.lowerBound]).lowercased() == "i", "aąoouųū".contains(raides[r.upperBound - 1]) { r = (r.upperBound - 1)..<r.upperBound }
        var vieta = r.lowerBound
        var zenklas = "\u{0301}"
        if m == LithuanianPhonemizer.grave { zenklas = "\u{0300}" }
        if m == LithuanianPhonemizer.circumflex {
            zenklas = "\u{0303}"
            vieta = r.upperBound - 1
            // Mišrusis dvigarsis: balsis + l, m, n, r prieš priebalsį ar žodžio galą.
            if r.count == 1, r.upperBound < raides.count, "lmnr".contains(raides[r.upperBound]),
               r.upperBound + 1 == raides.count || !"aąeęėiįyouųū".contains(raides[r.upperBound + 1]) { vieta = r.upperBound }
        }
        raides.insert(contentsOf: zenklas, at: vieta + 1)
        return String(raides)
    }

    func testPalygink() throws {
        guard let pijus = ProcessInfo.processInfo.environment["PIJUS"] else { throw XCTSkip("PIJUS nenurodytas") }
        let env = ProcessInfo.processInfo.environment
        let p = try LithuanianPhonemizer()
        var tekstai = (env["KIRCIU_TEKSTAI"] ?? "").split(separator: "|").compactMap { try? String(contentsOfFile: String($0), encoding: .utf8) }
        let duom = try LithuanianPhonemizer.bundledResourcesURL()
        var musu = Set<String>()   // žodžiai iš pataisų failų — kirčiuoti pagal Eglę
        for f in ["lt_kirciai_pataisos.tsv", "lt_ipa_pataisos.tsv"] {
            if let pat = try? String(contentsOf: duom.appendingPathComponent(f), encoding: .utf8) {
                let z = pat.split(separator: "\n").filter { !$0.hasPrefix("#") }.compactMap { $0.split(separator: "\t").first.map { String($0).lowercased() } }
                musu.formUnion(z)
                tekstai.append(z.joined(separator: " "))
            }
        }
        var zodziai: [String] = []
        var jau = Set<String>()
        for t in tekstai {
            for z in t.lowercased().components(separatedBy: CharacterSet.letters.inverted) where z.count >= 2 {
                guard z.allSatisfy({ "aąbcčdeęėfghiįyjklmnoprsštuųūvzž".contains($0) }), !jau.contains(z) else { continue }
                jau.insert(z); zodziai.append(z)
            }
        }
        // Pijus: viena eilutė — vienas žodis, didžiosiomis, Windows-1257.
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pijus-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // Pijaus programa vienu kartu skaito iki 1 MB — siunčiam dalimis.
        var eilutes: [String] = []
        for nuo in stride(from: 0, to: zodziai.count, by: 40_000) {
            let dalis = zodziai[nuo..<min(nuo + 40_000, zodziai.count)]
            try (dalis.map { $0.uppercased() }.joined(separator: "\n") + "\n").data(using: Self.cp1257)!.write(to: dir.appendingPathComponent("in.txt"))
            let pr = Process()
            pr.executableURL = URL(fileURLWithPath: pijus)
            pr.arguments = [dir.appendingPathComponent("in.txt").path, dir.appendingPathComponent("out.txt").path, "100"]
            try pr.run(); pr.waitUntilExit()
            let isvestis = String(data: try Data(contentsOf: dir.appendingPathComponent("out.txt")), encoding: Self.cp1257) ?? ""
            var e = isvestis.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            if e.last == "" { e.removeLast() }
            XCTAssertEqual(e.count, dalis.count)
            eilutes += e
        }
        XCTAssertGreaterThanOrEqual(eilutes.count, zodziai.count)

        var ataskaita: [String] = []
        var sutampa = 0, pijusNezino = 0
        var musuSkiriasi: [String] = []
        for (i, z) in zodziai.enumerated() where i < eilutes.count {
            // Pijaus kirtis
            var raides: [Character] = [], kirtis: (Int, Character)?
            for c in eilutes[i] {
                if let _ = Self.zenklai[c] { if !raides.isEmpty, kirtis == nil { kirtis = (raides.count - 1, c) } } else { raides.append(c) }
            }
            guard let (ri, zc) = kirtis else { pijusNezino += 1; continue }
            let grupes = LithuanianPhonemizer.letterVowelGroups(z)
            var pg = grupes.firstIndex { $0.contains(ri) }
            if pg == nil { pg = grupes.firstIndex { $0.upperBound == ri } }
            guard let pGrupe = pg, grupes.count >= 1 else { continue }
            let pZenklas = Self.zenklai[zc]!
            guard grupes.count >= 2 else { continue }   // vienskiemeniai — tik rūšis, praleidžiam
            // Ingutės kirtis
            let ipa = p.phonemizeWord(z.scalars)
            guard let mi = ipa.firstIndex(where: { LithuanianPhonemizer.stressMarks.contains($0) }) else { continue }
            let svari = ipa.filter { !LithuanianPhonemizer.stressMarks.contains($0) }
            let ig = LithuanianPhonemizer.ipaVowelGroups(svari)
            guard ig.count == grupes.count, let iGrupe = ig.firstIndex(where: { $0 >= mi }) else { continue }
            let iZenklas = ipa[mi]
            if iGrupe == pGrupe && (iZenklas == pZenklas || grupes.count == 1 && iZenklas != LithuanianPhonemizer.grave && pZenklas != LithuanianPhonemizer.grave) {
                sutampa += 1; continue
            }
            let eilute = "\(z): Ingutė \(Self.pazymetas(z, iGrupe, iZenklas)), Pijus \(Self.pazymetas(z, pGrupe, pZenklas))"
            if musu.contains(z) { musuSkiriasi.append(eilute) } else { ataskaita.append(eilute) }
        }
        let santrauka = "Žodžių \(zodziai.count), sutampa \(sutampa), skiriasi \(ataskaita.count + musuSkiriasi.count) (iš jų tavo pataisytų \(musuSkiriasi.count)), Pijus nežino \(pijusNezino)."
        print("PIJUS " + santrauka)
        let kelias = env["KIRCIU_ATASKAITA"] ?? dir.appendingPathComponent("ataskaita.txt").path
        try ([santrauka, "", "Skiriasi:"] + ataskaita + ["", "Tavo pataisyti žodžiai, kur Pijus kirčiuoja kitaip:"] + musuSkiriasi).joined(separator: "\n").write(toFile: kelias, atomically: true, encoding: .utf8)
        print("PIJUS ataskaita: \(kelias)")
    }
}
