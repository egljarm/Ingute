// Ingutė — testai iPhone simuliatoriuje: visas kelias (tarimas → gabalai → sintezė) ir sistemos balsas.
import AVFoundation
import IngutesBalsas
import XCTest
#if canImport(Darwin)
import Darwin
#endif

func footprintMB() -> Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    let kr = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
}

final class IngutesTests: XCTestCase {
    static var balsas: IngutesBalsas?

    /// ONNX Runtime objektus atlaisvinam dar prieš proceso pabaigą — kitaip ORT statiniai destruktoriai
    /// išeinant meta „mutex lock failed“.
    override class func tearDown() {
        balsas = nil
        super.tearDown()
    }

    func modeliai() throws -> URL {
        guard let u = Bundle.main.builtInPlugInsURL?.appendingPathComponent("IngutesBalsasExt.appex/Modeliai"),
              FileManager.default.fileExists(atPath: u.appendingPathComponent(IngutesBalsas.modelioFailas).path)
        else { throw XCTSkip("Plėtinyje nėra modelio (Modeliai/)") }
        return u
    }

    func balsas() throws -> IngutesBalsas {
        if let b = Self.balsas { return b }
        let f0 = footprintMB()
        let b = try IngutesBalsas(modeliuKatalogas: try modeliai(), tarimoPataisos: false)
        print("FOOTPRINT variklis (tarimas + sesija): +\(Int(footprintMB() - f0)) MB")
        Self.balsas = b
        return b
    }

    /// Tas pats sakinys kaip auksiniame teste nr. 000 — id turi sutapti, garsas — su etalonu.
    func testVisasKelias() throws {
        let b = try balsas()
        let g = b.gabalai("Po dviejų šimtų metrų sukite kairėn.", maksID: 400)
        XCTAssertEqual(g.count, 1)
        let ids = b.sinteze.konfigas.ids(g[0].fonemos)
        let laukta: [Int64] = Self.etalonoIDs
        XCTAssertEqual(ids, laukta, "id nesutampa su auksiniu testu (000)")
        let y = try b.sinteze.sintezuok(ids: ids, noiseScale: 0, lengthScale: 1.15, noiseW: 0)
        guard let u = Bundle(for: IngutesTests.self).url(forResource: "etalonas_000", withExtension: "f32"),
              let d = try? Data(contentsOf: u) else { return XCTFail("nėra etalonas_000.f32") }
        let ref: [Float] = d.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        var sig = 0.0, err = 0.0
        for i in 0..<min(y.count, ref.count) {
            let a = Double(ref[i]), e = a - Double(y[i])
            sig += a * a; err += e * e
        }
        let snr = 10 * log10(sig / max(err, 1e-20))
        print("SIMULIATORIUS etalonas 000: ilgis \(y.count)/\(ref.count), SNR \(String(format: "%.1f", snr)) dB, footprint \(Int(footprintMB())) MB")
        XCTAssertEqual(Double(y.count), Double(ref.count), accuracy: 1024)
        if y.count == ref.count { XCTAssertGreaterThan(snr, 50) }
    }

    func testGabalaiIrAtmintis() throws {
        let b = try balsas()
        let tekstas = "Po dviejų šimtų metrų sukite kairėn, į Gedimino prospektą. Paskui eikite tiesiai šimtą metrų iki stotelės „Žalgirio“, kur sustoja autobusai ir troleibusai."
        let f0 = footprintMB()
        var max0 = 0.0
        for g in b.gabalai(tekstas) {
            let ids = b.sinteze.konfigas.ids(g.fonemos)
            XCTAssertLessThanOrEqual(ids.count, 100)
            _ = try b.garsas(g)
            max0 = max(max0, footprintMB() - f0)
        }
        print("FOOTPRINT gabalų sintezė: iki +\(Int(max0)) MB virš variklio")
    }

    /// Ar simuliatoriuje sistema mato Ingutę kaip balsą ir ar per ją gaunamas garsas.
    func testSistemosBalsas() throws {
        AVSpeechSynthesisProviderVoice.updateSpeechVoices()
        var v: AVSpeechSynthesisVoice?
        for _ in 0..<20 {
            v = AVSpeechSynthesisVoice(identifier: IngutesBalsas.sistemosBalsoID)
            if v != nil { break }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        guard let balsas = v else {
            let lt = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("lt") }.map { $0.identifier }
            throw XCTSkip("Simuliatoriuje sistemos balsas neatsirado (lietuviški: \(lt))")
        }
        print("SISTEMOS BALSAS rastas: \(balsas.name) \(balsas.identifier)")
        let s = AVSpeechSynthesizer()
        let u = AVSpeechUtterance(string: "Labas, aš esu Ingutė.")
        u.voice = balsas
        let baigta = expectation(description: "garsas")
        var kadrai = 0
        s.write(u) { buferis in
            guard let b = buferis as? AVAudioPCMBuffer else { return }
            if b.frameLength == 0 { baigta.fulfill() } else { kadrai += Int(b.frameLength) }
        }
        wait(for: [baigta], timeout: 120)
        print("SISTEMOS BALSAS: \(kadrai) kadrų")
        XCTAssertGreaterThan(kadrai, 5000)
    }

    // auksinis_fonemu_testas.jsonl nr. 000: „Po dviejų šimtų metrų sukite kairėn.“
    static let etalonoIDs: [Int64] = [1, 0, 28, 0, 120, 0, 27, 0, 122, 0, 3, 0, 17, 0, 34, 0, 119, 0, 21, 0, 18, 0, 121, 0, 22, 0, 33, 0, 122, 0, 3, 0, 55, 0, 74, 0, 25, 0, 121, 0, 32, 0, 33, 0, 122, 0, 3, 0, 166, 0, 25, 0, 119, 0, 18, 0, 32, 0, 30, 0, 33, 0, 122, 0, 3, 0, 31, 0, 33, 0, 23, 0, 119, 0, 120, 0, 74, 0, 32, 0, 119, 0, 18, 0, 3, 0, 23, 0, 120, 0, 14, 0, 21, 0, 30, 0, 119, 0, 18, 0, 18, 0, 26, 0, 10, 0, 2]
}
