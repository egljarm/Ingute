// Ingutė — paruoštų frazių garso kešas: atmintyje ir telefono diske.
//
// VoiceOver nuolat kartoja tas pačias frazes (mygtukus, programų pavadinimus, meniu). Pakartota
// frazė paleidžiama iš karto, be modelio. Diske kešas išlieka ir tada, kai iOS išjungia balso
// plėtinį, todėl ir ką tik pabudusi Ingutė seniai girdėtas frazes sako akimirksniu — dar
// neįkėlusi modelio.
//
//  * garsas saugomas gabalais (gabalo garsai + greitis + garsumas), failo vardas — rakto SHA-256.
//    Tas pats gabalas („mygtukas“, „pasirinkta“) skirtingose frazėse saugomas vieną kartą;
//  * visa VoiceOver'io frazė (SSML) saugoma tik kaip mažas sąrašas, iš kokių gabalų ji sudaryta
//    (.idx) — ją galima paleisti dar neįkėlus modelio ir nesuskaičiavus tarimo;
//  * garsas saugomas 16 bitų (girdimai nesiskiria nuo originalo), iki 5 s gabalui;
//  * diske iki 500 MB (Eglė, 2026-12-02); viršijus, seniausiai naudoti failai trinami iki 450 MB;
//  * kiekviena programos versija turi savo katalogą — po atnaujinimo seni (gal su sena tarimo
//    klaida) garsai išmetami.
//
// Robertas & Claude, 2026. GPL-3.0.

import CryptoKit
import Foundation

final class GarsoKesas {
    static let bendras = GarsoKesas()

    static let maksDiske = 500 * 1024 * 1024
    static let valytiIki = 450 * 1024 * 1024
    static let maksPavyzdziuDiske = 22050 * 5
    static let maksPavyzdziuAtmintyje = 30_000
    static let atmintiesDydis = 32

    private let lock = NSLock()
    private var atmintis: [String: [Float]] = [:]
    private var tvarka: [String] = []
    private let katalogas: URL?
    private let rasymoEile = DispatchQueue(label: "ingute.kesas", qos: .utility)
    private var uzimta: Int?        // baitai diske; skaičiuojama tingiai rašymo eilėje

    init() {
        let fm = FileManager.default
        let versija = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        let saknis = try? fm.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        katalogas = saknis?.appendingPathComponent("Ingute-garsas-\(versija)", isDirectory: true)
        if let k = katalogas { try? fm.createDirectory(at: k, withIntermediateDirectories: true) }
        rasymoEile.async { [katalogas] in
            guard let saknis, let dabartinis = katalogas?.lastPathComponent,
                  let visi = try? fm.contentsOfDirectory(atPath: saknis.path) else { return }
            for vardas in visi where vardas.hasPrefix("Ingute-garsas-") && vardas != dabartinis {
                try? fm.removeItem(at: saknis.appendingPathComponent(vardas))
            }
        }
    }

    private static func maisas(_ raktas: String) -> String {
        SHA256.hash(data: Data(raktas.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func failas(_ ssml: String) -> URL? {
        katalogas?.appendingPathComponent(Self.maisas(ssml) + ".pcm")
    }

    private func sarasoFailas(_ raktas: String) -> URL? {
        katalogas?.appendingPathComponent(Self.maisas(raktas) + ".idx")
    }

    /// Visos frazės garsas, surinktas iš jos gabalų, arba nil (jei frazės nėra ar kurio gabalo trūksta).
    func gaukFraze(_ raktas: String) -> [Float]? {
        lock.lock()
        if let g = atmintis[raktas] {
            if let i = tvarka.firstIndex(of: raktas) { tvarka.append(tvarka.remove(at: i)) }
            lock.unlock()
            return g
        }
        lock.unlock()
        guard let f = sarasoFailas(raktas), let d = try? Data(contentsOf: f),
              let tekstas = String(data: d, encoding: .utf8) else { return nil }
        var garsas: [Float] = []
        for h in tekstas.split(separator: "\n") {
            guard let k = katalogas, let g = skaityk(k.appendingPathComponent(h + ".pcm")) else { return nil }
            garsas += g
        }
        guard !garsas.isEmpty else { return nil }
        idekIAtminti(raktas, garsas)
        rasymoEile.async { try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: f.path) }
        return garsas
    }

    /// Įsimena, iš kokių gabalų (jų raktų) sudaryta frazė. Patys gabalai įsimenami atskirai.
    func isiminkFraze(_ raktas: String, gabalai: [String]) {
        guard !gabalai.isEmpty, raktas.utf8.count <= 4_096, let f = sarasoFailas(raktas) else { return }
        let d = Data(gabalai.map(Self.maisas).joined(separator: "\n").utf8)
        rasymoEile.async { try? d.write(to: f, options: .atomic) }
    }

    private func skaityk(_ f: URL) -> [Float]? {
        guard let d = try? Data(contentsOf: f), d.count >= 2 else { return nil }
        rasymoEile.async { try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: f.path) }
        return d.withUnsafeBytes { p in p.bindMemory(to: Int16.self).map { Float(Int16(littleEndian: $0)) / 32767 } }
    }

    /// Paruoštas frazės garsas arba nil. Greita: atmintis, paskui vienas mažas failas.
    func gauk(_ ssml: String) -> [Float]? {
        lock.lock()
        if let g = atmintis[ssml] {
            if let i = tvarka.firstIndex(of: ssml) { tvarka.append(tvarka.remove(at: i)) }
            lock.unlock()
            return g
        }
        lock.unlock()
        // Skaitant pažymime naudotą (skaityk), kad valant seniausius jis liktų.
        guard let f = failas(ssml), let garsas = skaityk(f) else { return nil }
        idekIAtminti(ssml, garsas)
        return garsas
    }

    private func idekIAtminti(_ ssml: String, _ garsas: [Float]) {
        guard garsas.count <= Self.maksPavyzdziuAtmintyje else { return }
        lock.lock()
        if atmintis[ssml] == nil { tvarka.append(ssml) }
        atmintis[ssml] = garsas
        while tvarka.count > Self.atmintiesDydis { atmintis[tvarka.removeFirst()] = nil }
        lock.unlock()
    }

    /// Ar garsas jau yra (atmintyje ar diske) — neįkeliant jo.
    func yra(_ raktas: String) -> Bool {
        lock.lock()
        let atmintyje = atmintis[raktas] != nil
        lock.unlock()
        if atmintyje { return true }
        guard let f = failas(raktas) else { return false }
        return FileManager.default.fileExists(atPath: f.path)
    }

    /// Įsimena garsą (iki 5 s): atmintyje iš karto, diske — fone. Iš anksto ruošiamų frazių
    /// (`atmintyje: false`) į atmintį nededame, kad jos neišstumtų tikrai girdėtų.
    func isimink(_ ssml: String, _ garsas: [Float], atmintyje: Bool = true) {
        guard !garsas.isEmpty, garsas.count <= Self.maksPavyzdziuDiske, ssml.utf8.count <= 4_096 else { return }
        if atmintyje { idekIAtminti(ssml, garsas) }
        guard let f = failas(ssml) else { return }
        rasymoEile.async { [weak self] in
            guard let self else { return }
            var d = Data(count: garsas.count * 2)
            d.withUnsafeMutableBytes { p in
                let i16 = p.bindMemory(to: Int16.self)
                for (n, s) in garsas.enumerated() { i16[n] = Int16(max(-1, min(1, s)) * 32767).littleEndian }
            }
            guard (try? d.write(to: f, options: .atomic)) != nil else { return }
            if self.uzimta == nil { self.uzimta = self.skaiciuokUzimta() }
            self.uzimta! += d.count
            if self.uzimta! > Self.maksDiske { self.valyk() }
        }
    }

    private func skaiciuokUzimta() -> Int {
        guard let k = katalogas, let failai = try? FileManager.default.contentsOfDirectory(
            at: k, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        return failai.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    /// Seniausiai naudoti failai trinami, kol lieka ne daugiau `valytiIki`.
    private func valyk() {
        guard let k = katalogas, let failai = try? FileManager.default.contentsOfDirectory(
            at: k, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]) else { return }
        let suData = failai.map { u -> (URL, Date, Int) in
            let v = try? u.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return (u, v?.contentModificationDate ?? .distantPast, v?.fileSize ?? 0)
        }.sorted { $0.1 < $1.1 }
        var liko = suData.reduce(0) { $0 + $1.2 }
        for (u, _, dydis) in suData where liko > Self.valytiIki {
            try? FileManager.default.removeItem(at: u)
            liko -= dydis
        }
        uzimta = liko
    }
}
