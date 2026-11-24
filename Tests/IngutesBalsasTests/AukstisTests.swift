import XCTest
@testable import IngutesBalsas

final class AukstisTests: XCTestCase {
    let sr = 22050

    /// Dirbtinis balsis: impulsai kas 1/`hz` s, kiekvienas sužadina rezonansą ties `formante` Hz
    /// (kaip balso stygos ir burnos ertmė).
    func balsis(_ hz: Double, formante: Double = 1000, sekundes: Double = 1) -> [Float] {
        let n = Int(Double(sr) * sekundes)
        var y = [Float](repeating: 0, count: n)
        let periodas = Double(sr) / hz
        var t = 0.0
        while Int(t) < n {
            let p = Int(t)
            for k in 0..<min(400, n - p) {
                let s = Double(k) / Double(sr)
                y[p + k] += Float(0.3 * exp(-s * 300) * sin(2 * .pi * formante * s))
            }
            t += periodas
        }
        return y
    }

    /// Smailiausias spektro dažnis 400–2500 Hz (glotnintas ±150 Hz) — formantė.
    func formante(_ y: [Float]) -> Double {
        let x = Array(y[2000..<(2000 + 8192)])
        var galia: [(Double, Double)] = []
        for f in stride(from: 400.0, through: 2500, by: 10) {
            var re = 0.0, im = 0.0
            for (n, v) in x.enumerated() {
                let w = 0.5 - 0.5 * cos(2 * .pi * Double(n) / Double(x.count))
                re += Double(v) * w * cos(2 * .pi * f * Double(n) / Double(sr))
                im -= Double(v) * w * sin(2 * .pi * f * Double(n) / Double(sr))
            }
            galia.append((f, re * re + im * im))
        }
        let glotni = galia.map { f in (f.0, galia.filter { abs($0.0 - f.0) <= 150 }.map(\.1).reduce(0, +)) }
        return glotni.max { $0.1 < $1.1 }!.0
    }

    func testTakelisIrMediana() throws {
        let m = try XCTUnwrap(Aukstis.mediana(balsis(180), sampleRate: sr))
        XCTAssertEqual(m, 180, accuracy: 5)
        XCTAssertNil(Aukstis.mediana([Float](repeating: 0, count: sr), sampleRate: sr))
    }

    func testPsolaKeiciaAuktiBetNeFormantesIrTrukmes() throws {
        let y = balsis(160)
        for kartai in [1.25, 0.84] {
            let z = Aukstis.psola(y, kartai: kartai, takelis: Aukstis.takelis(y, sampleRate: sr))
            XCTAssertEqual(z.count, y.count, "trukmė nekinta")
            let m = try XCTUnwrap(Aukstis.mediana(z, sampleRate: sr))
            XCTAssertEqual(m, 160 * kartai, accuracy: 160 * kartai * 0.05, "aukštis × \(kartai)")
            XCTAssertEqual(formante(z), 1000, accuracy: 120, "formantė lieka vietoje (\(kartai))")
        }
    }

    func testNebalsingasGarsasNepakinta() {
        var g = SystemRandomNumberGenerator()
        let triuksmas = (0..<sr).map { _ in Float.random(in: -0.1...0.1, using: &g) }
        let t = Aukstis.takelis(triuksmas, sampleRate: sr)
        XCTAssertTrue(t.periodai.allSatisfy { $0 == 0 })
        let z = Aukstis.psola(triuksmas, kartai: 1.2, takelis: t)
        let skirtumas = zip(triuksmas[500..<21000], z[500..<21000]).map { abs($0 - $1) }.max()!
        XCTAssertLessThan(skirtumas, 1e-4)
    }
}
