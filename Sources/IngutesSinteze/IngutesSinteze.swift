// Ingutė iOS — sintezė: fonemų id → garsas (float32, mono) per ONNX Runtime C API.
//
// Svarbu iPhone garso plėtiniui (pamatuota Apple Silicon, phys_footprint):
//  * modelis kraunamas iš FAILO KELIO, svoriai — atskirame faile `.onnx.data` šalia;
//    ONNX Runtime juos atvaizduoja (mmap) tiesiai iš disko, ir į plėtinio atminties
//    ribą jie neįskaitomi (sesija ~17 MB vietoj ~80 MB);
//  * `session.disable_prepacking = 1` ir išjungta CPU atminties arena;
//  * viena gija, gabalai ≤ ~100 id (žr. IngutesTekstas.Skaidymas).
//
// ONNX Runtime — tas pats iOS/macOS paketas, kurį naudoja sherpa-onnx (Scripts/paruosk_onnxruntime.sh).
//
// Robertas & Claude, 2026. GPL-3.0.

import COnnxRuntime
import Foundation

public enum IngutesKlaida: Error, CustomStringConvertible {
    case blogasKonfigas
    case ort(String)

    public var description: String {
        switch self {
        case .blogasKonfigas: return "Blogas .onnx.json"
        case .ort(let s): return "ONNX Runtime: \(s)"
        }
    }
}

public struct IngutesKonfigas {
    public let sampleRate: Int
    public let noiseScale: Float
    public let lengthScale: Float
    public let noiseW: Float
    public let phonemeIDMap: [String: [Int64]]

    /// Skaito Piper `.onnx.json`.
    public init(jsonURL: URL) throws {
        let d = try Data(contentsOf: jsonURL)
        guard let j = try JSONSerialization.jsonObject(with: d) as? [String: Any],
              let audio = j["audio"] as? [String: Any],
              let inf = j["inference"] as? [String: Any],
              let map = j["phoneme_id_map"] as? [String: [Any]] else {
            throw IngutesKlaida.blogasKonfigas
        }
        sampleRate = (audio["sample_rate"] as? NSNumber)?.intValue ?? 22050
        noiseScale = (inf["noise_scale"] as? NSNumber)?.floatValue ?? 0.667
        lengthScale = (inf["length_scale"] as? NSNumber)?.floatValue ?? 1.0
        noiseW = (inf["noise_w"] as? NSNumber)?.floatValue ?? 0.8
        var m: [String: [Int64]] = [:]
        for (k, v) in map {
            m[k] = v.compactMap { ($0 as? NSNumber)?.int64Value }
        }
        phonemeIDMap = m
    }

    /// Piper: ^ _ (fonema _)* $
    public func ids(_ fonemos: [String]) -> [Int64] {
        let pad = phonemeIDMap["_"] ?? [0]
        var r: [Int64] = []
        r.reserveCapacity(fonemos.count * 2 + 3)
        r += phonemeIDMap["^"] ?? [1]
        r += pad
        for f in fonemos {
            guard let v = phonemeIDMap[f] else { continue }
            r += v
            r += pad
        }
        r += phonemeIDMap["$"] ?? [2]
        return r
    }
}

enum ORT {
    static let api: OrtApi = OrtGetApiBase().pointee.GetApi(UInt32(ORT_API_VERSION))!.pointee

    static func tikrink(_ status: OpaquePointer?) throws {
        guard let s = status else { return }
        let zinute = api.GetErrorMessage(s).map { String(cString: $0) } ?? "nezinoma klaida"
        api.ReleaseStatus(s)
        throw IngutesKlaida.ort(zinute)
    }

    static func cEilutes<R>(_ eilutes: [String], _ body: (UnsafePointer<UnsafePointer<CChar>?>) throws -> R) rethrows -> R {
        let rodykles: [UnsafePointer<CChar>?] = eilutes.map { UnsafePointer(strdup($0)) }
        defer { rodykles.forEach { free(UnsafeMutablePointer(mutating: $0)) } }
        return try rodykles.withUnsafeBufferPointer { try body($0.baseAddress!) }
    }
}

/// Vienos skaitymo užklausos ONNX vykdymo parinktys. Atšaukti galima iš kitos gijos.
public final class IngutesAtsaukimas {
    fileprivate let parinktys: OpaquePointer?

    public init() throws {
        var parinktys: OpaquePointer?
        try ORT.tikrink(ORT.api.CreateRunOptions(&parinktys))
        self.parinktys = parinktys
    }

    public func atsauk() {
        if let klaida = ORT.api.RunOptionsSetTerminate(parinktys) {
            ORT.api.ReleaseStatus(klaida)
        }
    }

    deinit {
        ORT.api.ReleaseRunOptions(parinktys)
    }
}

public final class IngutesSinteze {
    public let konfigas: IngutesKonfigas
    private var env: OpaquePointer?
    private var opts: OpaquePointer?
    private var session: OpaquePointer?
    private var memInfo: OpaquePointer?
    private let lock = NSLock()

    /// - Parameters:
    ///   - modelURL: `lt_LT-ingute-medium.onnx` (šalia turi gulėti `lt_LT-ingute-medium.onnx.data`)
    ///   - configURL: `lt_LT-ingute-medium.onnx.json`
    /// - Parameters:
    ///   - taupytiAtminti: be ORT atminties arenos ir be svorių perpakavimo (garso plėtinio atminties riba).
    ///   - profilis: jei nurodyta — ORT profiliavimo failo priešdėlis (matavimams).
    public init(modelURL: URL, configURL: URL, gijos: Int = 1, taupytiAtminti: Bool = true, profilis: String? = nil) throws {
        konfigas = try IngutesKonfigas(jsonURL: configURL)
        let api = ORT.api
        try ORT.tikrink(api.CreateEnv(ORT_LOGGING_LEVEL_WARNING, "ingute", &env))
        try ORT.tikrink(api.CreateSessionOptions(&opts))
        try ORT.tikrink(api.SetIntraOpNumThreads(opts, Int32(gijos)))
        if taupytiAtminti {
            try ORT.tikrink(api.DisableCpuMemArena(opts))
            try ORT.tikrink(api.AddSessionConfigEntry(opts, "session.disable_prepacking", "1"))
        }
        if let profilis { try ORT.tikrink(api.EnableProfiling(opts, profilis)) }
        try ORT.tikrink(api.CreateSession(env, modelURL.path, opts, &session))
        try ORT.tikrink(api.CreateCpuMemoryInfo(OrtDeviceAllocator, OrtMemTypeDefault, &memInfo))
    }

    /// Tik konfigas, be ONNX sesijos — kai garsą gamina `IngutesSrautas` (taupoma ~60 MB atminties).
    public init(tikKonfigas configURL: URL) throws {
        konfigas = try IngutesKonfigas(jsonURL: configURL)
    }

    deinit {
        let api = ORT.api
        if let s = session { api.ReleaseSession(s) }
        if let o = opts { api.ReleaseSessionOptions(o) }
        if let m = memInfo { api.ReleaseMemoryInfo(m) }
        if let e = env { api.ReleaseEnv(e) }
    }

    private func tensorius<T>(_ reiksmes: [T], _ forma: [Int64], _ tipas: ONNXTensorElementDataType,
                              _ buferis: UnsafeMutablePointer<T>) throws -> OpaquePointer? {
        buferis.initialize(from: reiksmes, count: reiksmes.count)
        var v: OpaquePointer?
        try forma.withUnsafeBufferPointer { f in
            try ORT.tikrink(ORT.api.CreateTensorWithDataAsOrtValue(
                memInfo, UnsafeMutableRawPointer(buferis), reiksmes.count * MemoryLayout<T>.stride,
                f.baseAddress, f.count, tipas, &v))
        }
        return v
    }

    /// Fonemų id → garso pavyzdžiai (float32, `konfigas.sampleRate` Hz, mono). `nil` = iš konfigo.
    public func sintezuok(ids: [Int64], noiseScale: Float? = nil, lengthScale: Float? = nil,
                          noiseW: Float? = nil, atsaukimas: IngutesAtsaukimas? = nil,
                          minTrukmes: [Float]? = nil, maxTrukmes: [Float]? = nil) throws -> [Float] {
        try sintezuokSuTrukmemis(ids: ids, noiseScale: noiseScale, lengthScale: lengthScale, noiseW: noiseW,
                                 atsaukimas: atsaukimas, minTrukmes: minTrukmes, maxTrukmes: maxTrukmes,
                                 reikiaTrukmiu: false).garsas
    }

    /// Ar modelis turi „trukmiu_min“ įėjimą (Scripts/trukmiu_riba.py).
    public private(set) lazy var turiTrukmiuRiba: Bool = {
        // Įėjimas su numatytąja reikšme ORT laikomas „perrašomu inicializatoriumi“, ne įėjimu.
        var kiek = 0
        guard ORT.api.SessionGetOverridableInitializerCount(session, &kiek) == nil else { return false }
        return kiek >= 1
    }()

    /// Ar modelis turi ir „trukmiu_max“ įėjimą (antras perrašomas inicializatorius).
    public private(set) lazy var turiTrukmiuMaksimuma: Bool = {
        var kiek = 0
        guard ORT.api.SessionGetOverridableInitializerCount(session, &kiek) == nil else { return false }
        return kiek >= 2
    }()

    /// Garsas ir kiekvieno id trukmė kadrais (po apvalinimo; tik modeliui su „trukmes“ išėjimu).
    /// - Parameter minTrukmes: mažiausia kiekvieno id trukmė kadrais (`ids.count` reikšmių, 0 — be ribos).
    /// - Parameter maxTrukmes: didžiausia kiekvieno id trukmė kadrais (`ids.count` reikšmių; didelė — be ribos).
    public func sintezuokSuTrukmemis(ids: [Int64], noiseScale: Float? = nil, lengthScale: Float? = nil,
                                     noiseW: Float? = nil, atsaukimas: IngutesAtsaukimas? = nil,
                                     minTrukmes: [Float]? = nil, maxTrukmes: [Float]? = nil,
                                     reikiaTrukmiu: Bool = true) throws -> (garsas: [Float], trukmes: [Float]) {
        guard session != nil else {
            throw NSError(domain: "IngutesSinteze", code: 2, userInfo: [NSLocalizedDescriptionKey: "Modelis neįkeltas (tik konfigas)"])
        }
        lock.lock()
        defer { lock.unlock() }
        let api = ORT.api
        let sc: [Float] = [noiseScale ?? konfigas.noiseScale, lengthScale ?? konfigas.lengthScale,
                           noiseW ?? konfigas.noiseW]
        let idBuf = UnsafeMutablePointer<Int64>.allocate(capacity: ids.count)
        let ilgBuf = UnsafeMutablePointer<Int64>.allocate(capacity: 1)
        let scBuf = UnsafeMutablePointer<Float>.allocate(capacity: 3)
        defer { idBuf.deallocate(); ilgBuf.deallocate(); scBuf.deallocate() }

        let vIds = try tensorius(ids, [1, Int64(ids.count)], ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64, idBuf)
        defer { api.ReleaseValue(vIds) }
        let vIlg = try tensorius([Int64(ids.count)], [1], ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64, ilgBuf)
        defer { api.ReleaseValue(vIlg) }
        let vSc = try tensorius(sc, [3], ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, scBuf)
        defer { api.ReleaseValue(vSc) }

        let suRiba = minTrukmes != nil && minTrukmes!.count == ids.count && turiTrukmiuRiba
        let minBuf = UnsafeMutablePointer<Float>.allocate(capacity: max(ids.count, 1))
        defer { minBuf.deallocate() }
        let vMin = suRiba ? try tensorius(minTrukmes!, [1, 1, Int64(ids.count)], ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, minBuf) : nil
        defer { if let vMin { api.ReleaseValue(vMin) } }

        let suMaks = maxTrukmes != nil && maxTrukmes!.count == ids.count && turiTrukmiuMaksimuma
        let maxBuf = UnsafeMutablePointer<Float>.allocate(capacity: max(ids.count, 1))
        defer { maxBuf.deallocate() }
        let vMax = suMaks ? try tensorius(maxTrukmes!, [1, 1, Int64(ids.count)], ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, maxBuf) : nil
        defer { if let vMax { api.ReleaseValue(vMax) } }

        var iejimuVardai = ["input", "input_lengths", "scales"]
        var iejimai: [OpaquePointer?] = [vIds, vIlg, vSc]
        if suRiba { iejimuVardai.append("trukmiu_min"); iejimai.append(vMin) }
        if suMaks { iejimuVardai.append("trukmiu_max"); iejimai.append(vMax) }
        let isvesciuVardai = reikiaTrukmiu && turiTrukmiuRiba ? ["output", "/Ceil_output_0"] : ["output"]
        var isvestys: [OpaquePointer?] = Array(repeating: nil, count: isvesciuVardai.count)
        defer { for v in isvestys { if let v { api.ReleaseValue(v) } } }
        try ORT.cEilutes(iejimuVardai) { iv in
            try ORT.cEilutes(isvesciuVardai) { ov in
                try withExtendedLifetime(atsaukimas) {
                    try ORT.tikrink(api.Run(session, atsaukimas?.parinktys, iv, &iejimai, iejimai.count,
                                            ov, isvesciuVardai.count, &isvestys))
                }
            }
        }

        func floatai(_ v: OpaquePointer?) throws -> [Float] {
            var duomenys: UnsafeMutableRawPointer?
            try ORT.tikrink(api.GetTensorMutableData(v, &duomenys))
            var info: OpaquePointer?
            try ORT.tikrink(api.GetTensorTypeAndShape(v, &info))
            var kiekis = 0
            let st = api.GetTensorShapeElementCount(info, &kiekis)
            api.ReleaseTensorTypeAndShapeInfo(info)
            try ORT.tikrink(st)
            guard let d = duomenys, kiekis > 0 else { return [] }
            return Array(UnsafeBufferPointer(start: d.assumingMemoryBound(to: Float.self), count: kiekis))
        }
        let garsas = try floatai(isvestys[0])
        let trukmes = isvestys.count > 1 ? try floatai(isvestys[1]) : []
        return (garsas, trukmes)
    }
}

// MARK: - Srautas: garsų planas ir banga atskirai (Scripts/skaidyk_modeli.py)

/// Modelis, perkirptas į dvi dalis: `planas` (tekstas → z ir trukmės) ir `banga` (z → garsas).
/// Bangą galima gaminti dalimis: pirmą gabalėlį groti, kol gaminami kiti.
public final class IngutesSrautas {
    public let konfigas: IngutesKonfigas
    private var env: OpaquePointer?
    private var opts: OpaquePointer?
    private var planoSesija: OpaquePointer?
    private var bangosSesija: OpaquePointer?
    private var memInfo: OpaquePointer?
    private let lock = NSLock()
    /// Kiek garso pavyzdžių vienam z kadrui.
    public let pavyzdziuKadrui = 256

    public init(planasURL: URL, bangaURL: URL, configURL: URL, gijos: Int = 1) throws {
        konfigas = try IngutesKonfigas(jsonURL: configURL)
        let api = ORT.api
        try ORT.tikrink(api.CreateEnv(ORT_LOGGING_LEVEL_WARNING, "ingute-srautas", &env))
        try ORT.tikrink(api.CreateSessionOptions(&opts))
        try ORT.tikrink(api.SetIntraOpNumThreads(opts, Int32(gijos)))
        try ORT.tikrink(api.DisableCpuMemArena(opts))
        try ORT.tikrink(api.AddSessionConfigEntry(opts, "session.disable_prepacking", "1"))
        try ORT.tikrink(api.CreateSession(env, planasURL.path, opts, &planoSesija))
        try ORT.tikrink(api.CreateSession(env, bangaURL.path, opts, &bangosSesija))
        try ORT.tikrink(api.CreateCpuMemoryInfo(OrtDeviceAllocator, OrtMemTypeDefault, &memInfo))
        var kiek = 0
        if ORT.api.SessionGetOverridableInitializerCount(planoSesija, &kiek) == nil { ribuKiekis = kiek }
        var isejimu = 0
        if ORT.api.SessionGetOutputCount(planoSesija, &isejimu) == nil { turiZaliasTrukmes = isejimu >= 3 }
    }

    /// Ar planas turi „žalių“ trukmių išėjimą (/Mul_1_output_0 — prieš ribas ir apvalinimą).
    public private(set) var turiZaliasTrukmes = false

    deinit {
        let api = ORT.api
        if let s = planoSesija { api.ReleaseSession(s) }
        if let s = bangosSesija { api.ReleaseSession(s) }
        if let o = opts { api.ReleaseSessionOptions(o) }
        if let m = memInfo { api.ReleaseMemoryInfo(m) }
        if let e = env { api.ReleaseEnv(e) }
    }

    private var ribuKiekis = 0

    private func tensorius(_ reiksmes: UnsafeMutableRawPointer, baitai: Int, _ forma: [Int64],
                           _ tipas: ONNXTensorElementDataType) throws -> OpaquePointer? {
        var v: OpaquePointer?
        try forma.withUnsafeBufferPointer { f in
            try ORT.tikrink(ORT.api.CreateTensorWithDataAsOrtValue(memInfo, reiksmes, baitai, f.baseAddress, f.count, tipas, &v))
        }
        return v
    }

    private func vykdyk(_ sesija: OpaquePointer?, _ iejimai: [(String, OpaquePointer?)], _ isvestys: [String],
                        atsaukimas: IngutesAtsaukimas?) throws -> [(duomenys: [Float], forma: [Int64])] {
        let api = ORT.api
        var iv: [OpaquePointer?] = iejimai.map { $0.1 }
        var ov: [OpaquePointer?] = Array(repeating: nil, count: isvestys.count)
        defer { for v in ov { if let v { api.ReleaseValue(v) } } }
        try ORT.cEilutes(iejimai.map { $0.0 }) { iVardai in
            try ORT.cEilutes(isvestys) { oVardai in
                try withExtendedLifetime(atsaukimas) {
                    try ORT.tikrink(api.Run(sesija, atsaukimas?.parinktys, iVardai, &iv, iv.count, oVardai, ov.count, &ov))
                }
            }
        }
        return try ov.map { v in
            var d: UnsafeMutableRawPointer?
            try ORT.tikrink(api.GetTensorMutableData(v, &d))
            var info: OpaquePointer?
            try ORT.tikrink(api.GetTensorTypeAndShape(v, &info))
            defer { api.ReleaseTensorTypeAndShapeInfo(info) }
            var n = 0
            try ORT.tikrink(api.GetDimensionsCount(info, &n))
            var forma = [Int64](repeating: 0, count: n)
            try ORT.tikrink(api.GetDimensions(info, &forma, n))
            let kiekis = forma.reduce(1, *)
            guard let d, kiekis > 0 else { return ([], forma) }
            return (Array(UnsafeBufferPointer(start: d.assumingMemoryBound(to: Float.self), count: Int(kiekis))), forma)
        }
    }

    /// Garsų planas: z [kanalai × kadrai] (eilutėmis pagal kanalą) ir kiekvieno id trukmė kadrais.
    public func planas(ids: [Int64], noiseScale: Float? = nil, lengthScale: Float? = nil, noiseW: Float? = nil,
                       minTrukmes: [Float]? = nil, maxTrukmes: [Float]? = nil,
                       atsaukimas: IngutesAtsaukimas? = nil, suZaliomis: Bool = false)
        throws -> (z: [Float], kanalai: Int, kadrai: Int, trukmes: [Float], zalios: [Float]) {
        lock.lock(); defer { lock.unlock() }
        let api = ORT.api
        var idsK = ids, ilg = [Int64(ids.count)]
        var sc: [Float] = [noiseScale ?? konfigas.noiseScale, lengthScale ?? konfigas.lengthScale, noiseW ?? konfigas.noiseW]
        var minK = minTrukmes ?? [], maxK = maxTrukmes ?? []
        let minN = minK.count, maxN = maxK.count
        var vertes: [OpaquePointer?] = []
        defer { for v in vertes { if let v { api.ReleaseValue(v) } } }
        return try idsK.withUnsafeMutableBytes { idB in
            try ilg.withUnsafeMutableBytes { ilB in
                try sc.withUnsafeMutableBytes { scB in
                    try minK.withUnsafeMutableBytes { minB in
                        try maxK.withUnsafeMutableBytes { maxB in
                            var iejimai: [(String, OpaquePointer?)] = [
                                ("input", try tensorius(idB.baseAddress!, baitai: idB.count, [1, Int64(ids.count)], ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64)),
                                ("input_lengths", try tensorius(ilB.baseAddress!, baitai: ilB.count, [1], ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64)),
                                ("scales", try tensorius(scB.baseAddress!, baitai: scB.count, [3], ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT)),
                            ]
                            if minN == ids.count, ribuKiekis >= 1 {
                                iejimai.append(("trukmiu_min", try tensorius(minB.baseAddress!, baitai: minB.count, [1, 1, Int64(ids.count)], ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT)))
                            }
                            if maxN == ids.count, ribuKiekis >= 2 {
                                iejimai.append(("trukmiu_max", try tensorius(maxB.baseAddress!, baitai: maxB.count, [1, 1, Int64(ids.count)], ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT)))
                            }
                            vertes = iejimai.map { $0.1 }
                            let zal = suZaliomis && turiZaliasTrukmes
                            let r = try vykdyk(planoSesija, iejimai,
                                               ["/Mul_7_output_0", "/Ceil_output_0"] + (zal ? ["/Mul_1_output_0"] : []),
                                               atsaukimas: atsaukimas)
                            let f = r[0].forma
                            return (r[0].duomenys, Int(f.count == 3 ? f[1] : 0), Int(f.count == 3 ? f[2] : 0), r[1].duomenys,
                                    zal ? r[2].duomenys : [])
                        }
                    }
                }
            }
        }
    }

    /// Banga z kadrams [nuo, iki) (z — `planas` rezultatas). Grąžina (iki − nuo) · 256 pavyzdžių.
    public func banga(z: [Float], kanalai: Int, kadrai: Int, nuo: Int, iki: Int,
                      atsaukimas: IngutesAtsaukimas? = nil) throws -> [Float] {
        lock.lock(); defer { lock.unlock() }
        let api = ORT.api
        let n = iki - nuo
        guard n > 0, kanalai > 0 else { return [] }
        var dalis = [Float](repeating: 0, count: kanalai * n)
        for c in 0..<kanalai {
            let s = c * kadrai + nuo
            dalis.withUnsafeMutableBufferPointer { d in
                z.withUnsafeBufferPointer { zz in
                    d.baseAddress!.advanced(by: c * n).update(from: zz.baseAddress!.advanced(by: s), count: n)
                }
            }
        }
        var vertes: [OpaquePointer?] = []
        defer { for v in vertes { if let v { api.ReleaseValue(v) } } }
        return try dalis.withUnsafeMutableBytes { b in
            let v = try tensorius(b.baseAddress!, baitai: b.count, [1, Int64(kanalai), Int64(n)], ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT)
            vertes = [v]
            return try vykdyk(bangosSesija, [("/Mul_7_output_0", v)], ["output"], atsaukimas: atsaukimas)[0].duomenys
        }
    }
}
