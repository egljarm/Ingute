// Ingutė iOS — įkvėpimų šalinimas iš sugeneruoto garso.
//
// Modelis išmoko iš LIEPA įrašų kvėpuoti: gabalo pradžioje ar po kablelio kartais
// sugeneruoja trumpą (40–80 ms) įkvėpimą. Gabalų kraštų apkarpymas (tolygesnisSkaitymas)
// nukirsdavo tylią įkvėpimo pradžią, ir likdavo „per pusę nukąstas“ kvėptelėjimas.
// Čia tokias vietas randame ir užtildome.
//
// Įkvėpimas — nebalsingas, ne šnypščiantis (ne s, š) triukšmas. Toks pat gali būti ir
// sprogstamojo priebalsio (p, t, k) pliūpsnis ar h, ch, f, todėl šaliname tik ten,
// kur pagal fonemas turi būti tyla:
//  * gabalo pradžioje — prieš pirmą balsingą garsą, jei gabalas juo ir prasideda;
//  * gabalo gale — po paskutinio balsingo garso, jei gabalas juo ir baigiasi;
//  * gabalo viduje — tik tylų (≤ −38 dB) triukšmą po tylos, tiesiai prieš kitą žodį, kai
//    gabale yra kablelis ar kitas pauzės ženklas ir visi žodžiai po tokių ženklų prasideda
//    balsingu garsu. Pamatuota: įkvėpimai būna −38…−43 dB, k, t, p pliūpsniai — −24…−37 dB.
// Gabalų su žodžiais, prasidedančiais h, ch, f, viduje neliečiame.
//
// Robertas & Claude, 2026. GPL-3.0.

import Foundation

public enum Kvepavimas {
    static let zingsnis = 220      // 10 ms, kai 22 050 Hz
    static let langas = 440        // 20 ms
    static let tylosRiba: Float = -55          // dB
    static let tyliTriuksmoRiba: Float = -38   // dB: tylesnis triukšmas — įkvėpimas
    static let balsingumoRiba: Float = 0.6     // normuota autokoreliacija
    static let snypstimoRiba: Float = 1.0      // aukštų dažnių santykis
    static let minKadru = 4                    // ≥ 40 ms
    static let maksKadru = 20                  // ≤ 200 ms vienai vietai viduje
    static let palikti = 3                     // 30 ms prieš b, d, g

    public enum Rusis { case tyla, balsingas, snypscia, triuksmas, tylusTriuksmas }

    static let balses: Set<String> = ["a", "e", "i", "o", "u", "ɑ", "ɐ", "ɔ", "ɛ", "ɪ", "ʊ", "æ", "ø", "ɘ", "ə", "ɜ"]
    static let skardieji: Set<String> = ["m", "n", "ŋ", "l", "ɭ", "r", "j", "v", "w", "z", "ʒ", "ʑ", "ɣ"]
    static let skardusSprogstamieji: Set<String> = ["b", "d", "ɡ", "g"]
    static let pauzesZenklai: Set<String> = [",", ";", ":", "—", "–", "…"]
    static let nelieciamiPradzioje: Set<String> = ["h", "x", "f", "ɦ"]
    static let zenklai: Set<String> = ["ˈ", "ˌ", "ˋ", "ː", "ʲ", "\u{0329}", "\u{0306}"]

    /// Pirmas ar paskutinis tikras garsas (be kirčio ženklų, ilgumo, skyrybos).
    static func krastinisGarsas(_ fonemos: ArraySlice<String>, galas: Bool) -> String? {
        let tinka: (String) -> Bool = {
            !zenklai.contains($0) && !pauzesZenklai.contains($0) && $0 != " " && $0 != "." && $0 != "!" && $0 != "?"
        }
        return galas ? fonemos.last(where: tinka) : fonemos.first(where: tinka)
    }

    static func balsingas(_ g: String?) -> Bool {
        guard let g else { return false }
        return balses.contains(g) || skardieji.contains(g) || skardusSprogstamieji.contains(g)
    }

    static func triuksmingas(_ r: Rusis) -> Bool { r == .triuksmas || r == .tylusTriuksmas }

    public static func kadrai(_ y: [Float]) -> [Rusis] {
        guard y.count >= langas else { return [] }
        var r: [Rusis] = []
        r.reserveCapacity(y.count / zingsnis)
        y.withUnsafeBufferPointer { p in
            var f = 0
            while f * zingsnis + langas <= y.count {
                let s = UnsafeBufferPointer(rebasing: p[(f * zingsnis)..<(f * zingsnis + langas)])
                f += 1
                var e: Float = 0, d: Float = 0
                for i in 0..<s.count {
                    e += s[i] * s[i]
                    if i > 0 { let x = s[i] - s[i - 1]; d += x * x }
                }
                let db = 10 * log10(max(e / Float(s.count), 1e-10))
                if db < tylosRiba { r.append(.tyla); continue }
                if d / max(e, 1e-9) > snypstimoRiba { r.append(.snypscia); continue }
                var geriausias: Float = 0
                var lag = 50
                while lag <= 300 && geriausias <= balsingumoRiba {
                    var c: Float = 0, e1: Float = 0, e2: Float = 0
                    for i in 0..<(s.count - lag) {
                        c += s[i] * s[i + lag]; e1 += s[i] * s[i]; e2 += s[i + lag] * s[i + lag]
                    }
                    geriausias = max(geriausias, c / max((e1 * e2).squareRoot(), 1e-9))
                    lag += 2
                }
                if geriausias > balsingumoRiba { r.append(.balsingas) }
                else { r.append(db <= tyliTriuksmoRiba ? .tylusTriuksmas : .triuksmas) }
            }
        }
        return r
    }

    /// Kiekvieno kadro garsumas, dB (tie patys langai kaip `kadrai`).
    public static func garsumas(_ y: [Float]) -> [Float] {
        guard y.count >= langas else { return [] }
        var r: [Float] = []
        var f = 0
        while f * zingsnis + langas <= y.count {
            var e: Float = 0
            for i in (f * zingsnis)..<(f * zingsnis + langas) { e += y[i] * y[i] }
            r.append(10 * log10(max(e / Float(langas), 1e-10)))
            f += 1
        }
        return r
    }

    /// Tikrai įkvėpimo garsumo triukšmas: k, t, p pliūpsniai garsesni (−24…−37 dB).
    static let tikraiKvepavimoRiba: Float = -40

    /// Kur garse yra įkvėpimai: kadrų intervalai [pradžia, pabaiga).
    /// - Parameter db: kadrų garsumas (`garsumas`); be jo — tik senosios taisyklės.
    public static func vietos(_ k: [Rusis], fonemos: [String], db: [Float] = []) -> [Range<Int>] {
        var rez: [Range<Int>] = []
        guard !k.isEmpty else { return rez }
        let tylus: (Range<Int>) -> Bool = { r in
            db.count >= r.upperBound && r.allSatisfy { db[$0] <= tikraiKvepavimoRiba }
        }

        // Pradžia: viskas iki pirmo balsingo kadro, jei pirmas garsas balsingas. Labai tylūs
        // (≤ −40 dB) „balsingi“ kadrai — įkvėpimo murmėjimas, ne garsas.
        let garsus: (Int) -> Bool = { db.count > $0 ? db[$0] > tikraiKvepavimoRiba : true }
        var pradziosGalas = 0
        let pirmasGarsas = krastinisGarsas(fonemos[...], galas: false)
        if balsingas(pirmasGarsas), let pirmas = k.indices.first(where: { k[$0] == .balsingas && garsus($0) }), pirmas <= 30 {
            // Viskas prieš pirmą tikrą balsingą kadrą (be 30 ms atsargos tyliai pradžiai: m, l, b).
            let pries = k[..<pirmas]
            let triuksmo = pries.indices.filter { triuksmingas(k[$0]) || (k[$0] == .balsingas && !garsus($0)) }.count
            let iki = !db.isEmpty || skardusSprogstamieji.contains(pirmasGarsas!) ? pirmas - palikti : pirmas
            if (triuksmo >= 3 || !db.isEmpty) && !pries.contains(.snypscia) {
                if iki >= 2 { rez.append(0..<iki) }
                pradziosGalas = pirmas
            }
        } else if !db.isEmpty, let pirmasGarsas, !nelieciamiPradzioje.contains(pirmasGarsas),
                  let l = (0..<min(k.count, 60)).first(where: { k[$0] == .snypscia || db[$0] > tikraiKvepavimoRiba }) {
            // Gabalas prasideda bebalsiu (kad, tokie, su, pradeda): viskas prieš pirmą girdimą
            // garsą (pliūpsnį ar šnypštimą) — įkvėpimas ar tyla; 20 ms atsargos priebalsiui.
            let iki = l - 2
            if iki >= 2 {
                rez.append(0..<iki)
                pradziosGalas = l
            }
        }

        // Galas: po paskutinio balsingo kadro, jei paskutinis garsas balsingas.
        var galoPradzia = k.count
        if balsingas(krastinisGarsas(fonemos[...], galas: true)),
           let paskutinis = k.lastIndex(of: .balsingas), paskutinis >= pradziosGalas {
            let uodega = k[(paskutinis + 1)...]
            if uodega.filter(triuksmingas).count >= 3 && !uodega.contains(.snypscia) {
                rez.append((paskutinis + 1)..<k.count)
                galoPradzia = paskutinis + 1
            }
        } else if !balsingas(krastinisGarsas(fonemos[...], galas: true)) {
            // Baigiasi bebalsiu: įkvėpimas — tylus triukšmas pačiame gale po tylos.
            var j = k.count
            while j > 0 && k[j - 1] == .tyla { j -= 1 }
            let iki = j
            while j > 0 && triuksmingas(k[j - 1]) { j -= 1 }
            var tylos = 0
            while j - tylos > 0 && k[j - tylos - 1] == .tyla { tylos += 1 }
            if iki - j >= 3, tylos >= 3, j > pradziosGalas, tylus(j..<iki) {
                rez.append(j..<k.count)
                galoPradzia = j
            }
        }

        // Vidus. Jei po kokio nors pauzės ženklo žodis prasideda bebalsiu ar b, d, g, arba gabale
        // yra žodžių iš h, ch, f, tylų triukšmą tarp −38 ir −40 dB paliekame (gali būti priebalsis);
        // dar tylesnis (≤ −40 dB) — vis tiek įkvėpimas.
        var pauziu = 0
        var visiBalsingi = true
        for (p, f) in fonemos.enumerated() where pauzesZenklai.contains(f) {
            pauziu += 1
            let kitas = krastinisGarsas(fonemos[(p + 1)...], galas: false)
            if !balsingas(kitas) || skardusSprogstamieji.contains(kitas!) { visiBalsingi = false }
        }
        guard pauziu > 0 else { return rez }
        var zodzioPradzia = true
        for f in fonemos {
            if f == " " { zodzioPradzia = true; continue }
            if zenklai.contains(f) { continue }
            if zodzioPradzia && nelieciamiPradzioje.contains(f) { visiBalsingi = false }
            zodzioPradzia = false
        }
        guard visiBalsingi || !db.isEmpty else { return rez }
        var kandidatai: [Range<Int>] = []
        var i = max(pradziosGalas, 1)
        while i < galoPradzia {
            guard k[i] == .tylusTriuksmas, k[(max(0, i - 3))..<i].contains(.tyla) else { i += 1; continue }
            var j = i
            while j < galoPradzia && (k[j] == .tylusTriuksmas
                                      || (k[j] == .tyla && j + 1 < galoPradzia && k[j + 1] == .tylusTriuksmas)) {
                j += 1
            }
            // Įkvėpimas baigiasi tiesiai kito žodžio pradžia; jei po triukšmo vėl tyla,
            // tai greičiau žodžio galo priebalsio atpalaidavimas — neliečiame.
            let poJo = j < k.count ? k[j] : .tyla
            if j - i >= minKadru && j - i <= maksKadru && poJo == .balsingas && (visiBalsingi || tylus(i..<j)) {
                kandidatai.append(i..<j)
            }
            i = j + 1
        }
        rez += kandidatai.sorted { $0.count > $1.count }.prefix(pauziu)
        return rez
    }

    /// Užtildo [nuo, iki) su 5 ms nuolydžiais kraštuose.
    static func uztildyk(_ y: inout [Float], _ nuo: Int, _ iki: Int) {
        let nuo = max(0, nuo), iki = min(y.count, iki)
        guard iki > nuo else { return }
        let nuolydis = min(110, (iki - nuo) / 2)
        for i in nuo..<iki {
            let iKrasto = min(i - nuo, iki - 1 - i)
            y[i] *= iKrasto < nuolydis ? 1 - Float(iKrasto) / Float(nuolydis) : 0
        }
    }

    /// Galinis sprogstamasis priebalsis (k, t, p — „negrybauk“, „atnešk“): modelis jį ištaria labai
    /// tyliai, ~10 kartų tyliau už balsį, ir jo beveik negirdėti. Randame pliūpsnį po užtvaros
    /// tylos ir sustipriname iki girdimo lygio (ne daugiau kaip 5 kartus), su 3 ms įėjimu.
    public static func sustiprinkGalinįPriebalsį(_ y: inout [Float], fonemos: [String]) {
        let tikri = fonemos.filter { !zenklai.contains($0) && !pauzesZenklai.contains($0) && ![" ", ".", "!", "?"].contains($0) }
        guard let paskutinis = tikri.last, ["k", "t", "p"].contains(paskutinis) else { return }
        guard let galas = y.lastIndex(where: { abs($0) > 0.003 }) else { return }
        // Užtvaros tyla: ≥ 10 ms žemiau 0,004, ne toliau kaip 150 ms nuo galo.
        let tylosIlgis = zingsnis, ieskotiNuo = max(0, galas - 150 * zingsnis / 10)
        var tyla = 0
        var pliupsnioPradzia: Int? = nil
        var i = galas
        while i > ieskotiNuo {
            if abs(y[i]) < 0.004 { tyla += 1 } else { tyla = 0 }
            if tyla >= tylosIlgis { pliupsnioPradzia = i + tylosIlgis; break }
            i -= 1
        }
        guard let pradzia = pliupsnioPradzia, pradzia < galas else { return }
        let virsune = y[pradzia...galas].map { abs($0) }.max() ?? 0
        guard virsune > 0 else { return }
        let stiprinimas = min(5, 0.09 / virsune)
        guard stiprinimas > 1.2 else { return }
        let iejimas = zingsnis * 3 / 10   // 3 ms
        let iki = min(y.count, galas + zingsnis)   // ir 10 ms uodegos
        for n in pradzia..<iki {
            let k = n - pradzia < iejimas ? 1 + (stiprinimas - 1) * Float(n - pradzia) / Float(iejimas) : stiprinimas
            y[n] = max(-1, min(1, y[n] * k))
        }
    }

    /// Pašalina įkvėpimus iš vieno gabalo garso.
    /// Srautu: `pradzia`/`galas` — ar šis gabalėlis yra gabalo pradžia/galas (kitaip tų kraštų taisyklės netaikomos).
    public static func pasalink(_ y: inout [Float], fonemos: [String], pradzia: Bool = true, galas: Bool = true) {
        let k = kadrai(y)
        for v in vietos(k, fonemos: fonemos, db: garsumas(y)) {
            if !pradzia && v.lowerBound == 0 { continue }
            if !galas && v.upperBound >= k.count { continue }
            // Kadras f apima [f·10 ms, f·10 ms + 20 ms). Gale paliekame visą paskutinio
            // balsingo kadro langą, kad nenukirstume žodžio uodegos.
            let galas = v.upperBound >= k.count
            let nuo = v.lowerBound == 0 ? 0 : (galas ? (v.lowerBound + 1) * zingsnis : v.lowerBound * zingsnis + zingsnis / 2)
            let iki = galas ? y.count : v.upperBound * zingsnis
            uztildyk(&y, nuo, iki)
        }
    }
}
