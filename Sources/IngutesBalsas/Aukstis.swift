// Ingutė iOS — balso aukštis: VoiceOver'io aukščio slankiklis ir per aukštų gabalų nuleidimas.
//
// Modelis aukščio valdymo neturi, todėl aukštį keičiame jau sugeneruotame garse metodu
// TD-PSOLA: balsingas garsas suskaidomas į atskirus balso stygų virpesius (po du periodus su
// Hann langu, centruotus ties virpesio smaile), ir tie patys virpesiai sudedami tankiau ar
// rečiau. Keičiasi tik virpėjimo dažnis — kiekvieno virpesio forma, taigi ir formantės (tembras),
// lieka ta pati, kaip žmogui pakeliant balsą. Trukmė nesikeičia. Nebalsingi garsai (s, š, t...)
// paliekami kaip buvo.
//
// (Ankstesnė versija garsą perskaičiuodavo kaip greičiau pasuktą juostą — kartu slinko ir
// formantės, balsas skambėjo kaip pagreitinta kasetė.)
//
// Lyginimas: kartais modelis visą gabalą sako aukščiau nei įprastai. Išmatuojame gabalo aukščio
// medianą ir, jei ji pastebimai virš Ingutės įprasto (~180 Hz), nuleidžiame iki jo (ne daugiau
// kaip 3 pustoniais). Intonacija gabalo viduje lieka.
//
// Robertas & Claude, 2026. GPL-3.0.

import Foundation

enum Aukstis {
    /// Aukščio takelis: kas `zingsnis` pavyzdžių — periodas pavyzdžiais (0 — nebalsinga).
    struct Takelis {
        let zingsnis: Int
        let periodai: [Int]

        func periodas(ties i: Int) -> Int {
            guard !periodai.isEmpty else { return 0 }
            return periodai[min(max(0, i / zingsnis), periodai.count - 1)]
        }

        /// Mediana Hz balsingose vietose; nil, jei balsingų per mažai.
        func mediana(sampleRate: Int) -> Double? {
            let b = periodai.filter { $0 > 0 }.sorted()
            guard b.count >= 8 else { return nil }
            return Double(sampleRate) / Double(b[b.count / 2])
        }
    }

    /// Normuota autokoreliacija 30 ms lange kas 10 ms; balsinga, jei > 0,75. 80–400 Hz.
    static func takelis(_ y: [Float], sampleRate: Int) -> Takelis {
        let zingsnis = sampleRate / 100
        let langas = sampleRate * 30 / 1_000
        let minLag = sampleRate / 400, maxLag = sampleRate / 80
        var periodai: [Int] = []
        y.withUnsafeBufferPointer { p in
            var centras = 0
            while centras < y.count {
                defer { centras += zingsnis }
                let pradzia = centras - langas / 2
                guard pradzia >= 0, pradzia + langas + maxLag <= y.count else { periodai.append(0); continue }
                var e: Float = 0
                for i in 0..<langas { e += p[pradzia + i] * p[pradzia + i] }
                guard e / Float(langas) > 1e-4 else { periodai.append(0); continue }
                var v = [Float](repeating: 0, count: maxLag + 2)
                var geriausias: Float = 0
                for lag in minLag...maxLag {
                    var c: Float = 0, e2: Float = 0
                    for i in 0..<langas {
                        let a = p[pradzia + i], b = p[pradzia + i + lag]
                        c += a * b; e2 += b * b
                    }
                    v[lag] = c / max((e * e2).squareRoot(), 1e-9)
                    geriausias = max(geriausias, v[lag])
                }
                guard geriausias > 0.75 else { periodai.append(0); continue }
                // Dvigubas periodas koreliuoja beveik taip pat gerai — imame trumpiausią
                // smailę, kuri ne prastesnė nei 90 % geriausios (kitaip aukštis „nukrenta oktava“).
                var pasirinktas = 0
                for lag in (minLag + 1)..<maxLag where v[lag] >= 0.9 * geriausias && v[lag] >= v[lag - 1] && v[lag] >= v[lag + 1] {
                    pasirinktas = lag
                    break
                }
                periodai.append(pasirinktas)
            }
        }
        // Pavienius balsingus ar nebalsingus kadrus išlyginame (3 kadrų mediana balsingoms vietoms).
        var lygus = periodai
        for i in 1..<max(1, periodai.count - 1) {
            let trys = [periodai[i - 1], periodai[i], periodai[i + 1]]
            let balsingi = trys.filter { $0 > 0 }
            lygus[i] = balsingi.count >= 2 ? balsingi.sorted()[balsingi.count / 2] : 0
        }
        return Takelis(zingsnis: zingsnis, periodai: lygus)
    }

    static func mediana(_ y: [Float], sampleRate: Int) -> Double? {
        takelis(y, sampleRate: sampleRate).mediana(sampleRate: sampleRate)
    }

    /// TD-PSOLA: aukštis × `kartai`, trukmė ir formantės nepakinta.
    static func psola(_ y: [Float], kartai: Double, takelis t: Takelis) -> [Float] {
        guard kartai > 0, abs(kartai - 1) > 0.001, y.count > 0 else { return y }
        let nebalsingasZingsnis = t.zingsnis   // 10 ms

        // 1. Analizės žymės: balsingose vietose — kas periodą. Pirmoji — ties smaile, kitos — ten,
        //    kur virpesys labiausiai panašus į ankstesnįjį (vienodas fazės taškas, kitaip grūdai
        //    nesutampa ir balsas tampa šiurkštus).
        var zymes: [Int] = []
        var zymiuPeriodai: [Int] = []
        var i = 0
        while i < y.count {
            let p = t.periodas(ties: i)
            if p > 0 {
                var zyme = i
                if let l = zymes.last, (zymiuPeriodai.last ?? 0) > 0, l - p / 2 >= 0, l + p + p / 4 + p / 2 < y.count {
                    var geriausia: Float = -.infinity
                    for j in (l + p - p / 4)...(l + p + p / 4) {
                        var c: Float = 0
                        for k in stride(from: -p / 2, to: p / 2, by: 2) { c += y[l + k] * y[j + k] }
                        if c > geriausia { geriausia = c; zyme = j }
                    }
                } else {
                    let nuo = max(0, i - p / 3), iki = min(y.count - 1, i + p / 3)
                    var didziausia: Float = -.infinity
                    for j in nuo...iki where y[j] > didziausia { didziausia = y[j]; zyme = j }
                }
                if let l = zymes.last, zyme <= l + p / 2 { zyme = l + p }
                guard zyme < y.count else { break }
                zymes.append(zyme); zymiuPeriodai.append(p)
                i = zyme + p
            } else {
                zymes.append(i); zymiuPeriodai.append(0)
                i += nebalsingasZingsnis
            }
        }
        guard zymes.count > 1 else { return y }

        // 2. Sintezė: ta pati laiko ašis, balsingose vietose grūdai kas periodas/kartai. Kiekvienas
        //    grūdas — dviejų gretimų analizės virpesių mišinys pagal tikslią vietą: virpesys niekada
        //    staiga nepakartojamas ir nepraleidžiamas (tai ir sukeldavo drebėjimą). Stiprinimas
        //    pastovus (S/P), be normavimo kiekvienam pavyzdžiui, kad neatsirastų amplitudės raibuliavimo.
        var rez = [Float](repeating: 0, count: y.count)
        var a = 0
        var ts = Double(zymes[0])
        while Int(ts) < y.count {
            while a + 1 < zymes.count && Double(zymes[a + 1]) <= ts { a += 1 }
            let b = min(a + 1, zymes.count - 1)
            let pa = zymiuPeriodai[a], pb = zymiuPeriodai[b]
            let balsinga = pa > 0
            let p = balsinga ? pa : nebalsingasZingsnis
            let maisyti = balsinga && pb > 0 && b != a
            let dalis = maisyti ? Float(min(1, max(0, (ts - Double(zymes[a])) / Double(max(1, zymes[b] - zymes[a]))))) : 0
            let zingsnisS = balsinga ? Double(p) / kartai : Double(nebalsingasZingsnis)
            let stiprinimas = balsinga ? Float(min(1, zingsnisS / Double(p))) : 1
            let s = Int(ts)
            for k in -p..<p {
                let dst = s + k
                guard dst >= 0, dst < y.count else { continue }
                let w = Float(0.5 + 0.5 * cos(Double.pi * Double(k) / Double(p)))
                let sa = zymes[a] + k, sb = zymes[b] + k
                var v: Float = sa >= 0 && sa < y.count ? y[sa] * (1 - dalis) : 0
                if maisyti && sb >= 0 && sb < y.count { v += y[sb] * dalis }
                rez[dst] += v * w * stiprinimas
            }
            ts += zingsnisS
        }
        return rez
    }
}
