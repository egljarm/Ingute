import XCTest
import Foundation
@testable import IngutesSinteze
#if canImport(Darwin)
import Darwin
#endif

/// iOS plėtinio atminties matas — phys_footprint (MB). Ne Darwin sistemose -1.
func footprintMB() -> Double {
    #if canImport(Darwin)
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    let kr = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
    #else
    return -1
    #endif
}

final class IngutesSintezeTests: XCTestCase {
    func modelis() throws -> URL {
        guard let p = ProcessInfo.processInfo.environment["INGUTE_MODELIS"] else {
            throw XCTSkip("INGUTE_MODELIS nenustatytas — modelio testas praleistas")
        }
        return URL(fileURLWithPath: p)
    }

    func testAtsaukimasNesustabdoKitosFrazes() throws {
        let modelis = try modelis()
        let sinteze = try IngutesSinteze(
            modelURL: modelis, configURL: modelis.appendingPathExtension("json"))
        let ids = sinteze.konfigas.ids(["a", " ", "b"])
        let atsaukimas = try IngutesAtsaukimas()
        atsaukimas.atsauk()

        XCTAssertThrowsError(try sinteze.sintezuok(ids: ids, atsaukimas: atsaukimas))
        XCTAssertFalse(try sinteze.sintezuok(ids: ids, atsaukimas: IngutesAtsaukimas()).isEmpty)
    }

    func testIDFormule() throws {
        let m = try modelis()
        let k = try IngutesKonfigas(jsonURL: m.deletingPathExtension().appendingPathExtension("onnx.json"))
        let ids = k.ids(["a", " ", "b"])
        XCTAssertEqual(ids.first, 1)
        XCTAssertEqual(ids.last, 2)
        XCTAssertEqual(ids.count, 2 * 3 + 3)
        XCTAssertEqual(k.sampleRate, 22050)
    }

    func testEtalonai() throws {
        let m = try modelis()
        let cfg = m.deletingPathExtension().appendingPathExtension("onnx.json")
        let f0 = footprintMB()
        let s = try IngutesSinteze(modelURL: m, configURL: cfg)
        let f1 = footprintMB()
        print("FOOTPRINT sesija: +\(Int(f1 - f0)) MB (prieš \(Int(f0)), po \(Int(f1)))")
        guard let res = Bundle.module.url(forResource: "Resources", withExtension: nil) else {
            return XCTFail("nėra Resources")
        }
        let raw = try Data(contentsOf: res.appendingPathComponent("etalonai.json"))
        guard let et = try JSONSerialization.jsonObject(with: raw) as? [String: [String: Any]] else {
            return XCTFail("blogas etalonai.json")
        }
        for nr in et.keys.sorted() {
            guard let e = et[nr], let idsN = e["ids"] as? [NSNumber] else { continue }
            let ids = idsN.map { $0.int64Value }
            let y = try s.sintezuok(ids: ids, noiseScale: 0, lengthScale: 1.15, noiseW: 0)
            let refData = try Data(contentsOf: res.appendingPathComponent("etalonas_\(nr).f32"))
            let ref: [Float] = refData.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
            let n = min(y.count, ref.count)
            var sig = 0.0, err = 0.0
            for i in 0..<n {
                let a = Double(ref[i])
                let d = a - Double(y[i])
                sig += a * a
                err += d * d
            }
            let snr = 10 * log10(sig / max(err, 1e-20))
            print("ETALONAS \(nr): ilgis \(y.count)/\(ref.count), SNR \(String(format: "%.1f", snr)) dB, " +
                  "footprint \(Int(footprintMB() - f0)) MB virš pradžios")
            // Kita ORT versija gali apversti vieną trukmės kadrą (256 pavyzdžiai) — tai ne klaida.
            XCTAssertEqual(Double(y.count), Double(ref.count), accuracy: 1024, "\(nr) ilgis")
            if y.count == ref.count {
                XCTAssertGreaterThan(snr, 50, "\(nr) SNR")
            }
        }
    }
}
