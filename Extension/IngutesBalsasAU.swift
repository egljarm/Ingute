// Ingutė — iPhone sistemos balsas (AVSpeechSynthesisProviderAudioUnit, iOS 17+).
// Sistema (VoiceOver, „Skaitomas turinys“) paduoda tekstą SSML pavidalu; garsą gaminame
// gabalais fone ir atiduodame sistemai, kai tik jis paruoštas.
//
// Robertas & Claude, 2026. GPL-3.0.

import AVFoundation
import IngutesBalsas

public final class AudioUnitFactory: NSObject, AUAudioUnitFactory {
    public func beginRequest(with context: NSExtensionContext) {}

    public func createAudioUnit(with componentDescription: AudioComponentDescription) throws -> AUAudioUnit {
        try IngutesBalsasAU(componentDescription: componentDescription, options: [])
    }
}

public final class IngutesBalsasAU: AVSpeechSynthesisProviderAudioUnit {
    /// Balso identifikatorius sistemoje. Prieš leidžiant — pakeisti į savo (pvz. pagal Bundle ID).
    public static let balsoID = IngutesBalsas.teikejoBalsoID

    private let formatas: AVAudioFormat
    private let isvestis: AUAudioUnitBus
    private var busai: AUAudioUnitBusArray!

    private let lock = NSLock()
    private var pavyzdziai: [Float] = []
    private var pozicija = 0
    private var baigta = true
    private var uzklausosNr = 0
    private var vykdomaSinteze: IngutesBalsas.Atsaukimas?
    private let eile = DispatchQueue(label: "ingute.sinteze", qos: .userInitiated)
    // Kešas naudojamas tik sintezės eilėje: VoiceOver nuolat kartoja tas pačias trumpas frazes
    // (mygtukų, programų pavadinimus). Daugiausia 32 frazės po ≤ 30 000 pavyzdžių — apie 3,8 MB.
    private var trumpuFraziuGarsas: [String: [Float]] = [:]
    private var kesoTvarka: [String] = []
    private static let kesoDydis = 32
    /// Pirmas gabalas trumpesnis (≈ 1 s kalbos), kad balsas prakalbėtų greičiau; kiti — ilgi.
    private static let maksPirmoID = 70
    private static let maksID = 220

    private func isimink(_ ssml: String, _ garsas: [Float]) {
        if trumpuFraziuGarsas[ssml] == nil { kesoTvarka.append(ssml) }
        trumpuFraziuGarsas[ssml] = garsas
        while kesoTvarka.count > Self.kesoDydis {
            trumpuFraziuGarsas[kesoTvarka.removeFirst()] = nil
        }
    }

    private func pazymekPanaudota(_ ssml: String) {
        guard let i = kesoTvarka.firstIndex(of: ssml) else { return }
        kesoTvarka.append(kesoTvarka.remove(at: i))
    }

    #if INGUTE_TIMING
    private static let matavimuEile = DispatchQueue(label: "ingute.matavimai", qos: .utility)

    private static func irasykMatavima(_ eilute: String) {
        matavimuEile.async {
            do {
                let katalogas = try FileManager.default.url(
                    for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                let failas = katalogas.appendingPathComponent("InguteTiming.tsv")
                let duomenys = Data((eilute + "\n").utf8)
                if let rasiklis = try? FileHandle(forWritingTo: failas) {
                    defer { try? rasiklis.close() }
                    if try rasiklis.seekToEnd() > 65_536 {
                        try rasiklis.truncate(atOffset: 0)
                    }
                    try rasiklis.write(contentsOf: duomenys)
                } else {
                    try duomenys.write(to: failas, options: .atomic)
                }
            } catch {
                NSLog("Ingutė: nepavyko įrašyti matavimo")
            }
        }
    }
    private var matavimoPradzia: UInt64 = 0
    private var pirmasGarsasAtiduotas = false

    private static func ms(nuo: UInt64, iki: UInt64) -> Double {
        Double(iki - nuo) / 1_000_000
    }
    #endif

    private static let greicioZyme = prosodijosZyme("rate")
    private static let garsumoZyme = prosodijosZyme("volume")
    private static let aukscioZyme = prosodijosZyme("pitch")

    /// Balso aukštis iš `<prosody pitch="…">` (VoiceOver'io ir „Skaitomo turinio“ aukščio slankiklis):
    /// „110%“, „+10%“, „1.1“, „+2st“, „x-high“… → daugiklis, 1 — įprastas.
    static func tonas(_ ssml: String) -> Float {
        guard let verte = prosodijosVerte(ssml, zyme: aukscioZyme) else { return 1 }
        let santykinis = verte.hasPrefix("+") || verte.hasPrefix("-")
        var k: Float
        switch verte {
        case "x-low": k = 0.8
        case "low": k = 0.9
        case "medium", "default": k = 1
        case "high": k = 1.12
        case "x-high": k = 1.25
        default:
            if verte.hasSuffix("st"), let pustoniai = Float(verte.dropLast(2)) {
                k = pow(2, pustoniai / 12)
            } else if verte.hasSuffix("hz"), let hz = Float(verte.dropLast(2)) {
                k = santykinis ? (180 + hz) / 180 : hz / 180
            } else if verte.hasSuffix("%"), let procentai = Float(verte.dropLast()) {
                k = (santykinis ? 1 : 0) + procentai / 100
            } else if let x = Float(verte) {
                k = x < 10 ? x : x / 100
            } else {
                k = 1
            }
        }
        return k.isFinite ? min(max(k, 0.7), 1.4) : 1
    }

    private static func prosodijosZyme(_ atributas: String) -> NSRegularExpression {
        try! NSRegularExpression(
            pattern: #"<(?:[\w.-]+:)?prosody\b[^>]*?\s\#(atributas)\s*=\s*(["'])([^"']+)\1"#,
            options: .caseInsensitive)
    }

    private static func prosodijosVerte(_ ssml: String, zyme: NSRegularExpression) -> String? {
        guard let atitikmuo = zyme.firstMatch(in: ssml, range: NSRange(ssml.startIndex..., in: ssml)),
              let ribos = Range(atitikmuo.range(at: 2), in: ssml) else { return nil }
        return ssml[ribos].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func greitis(_ ssml: String) -> Float {
        guard let verte = prosodijosVerte(ssml, zyme: greicioZyme) else { return 1 }
        switch verte {
        case "x-slow": return 0.5
        case "slow": return 0.75
        case "fast": return 1.5
        case "x-fast": return 2
        default:
            guard verte.hasSuffix("%") else { return Float(verte) ?? 1 }
            guard let procentai = Float(verte.dropLast()) else { return 1 }
            return (verte.hasPrefix("+") || verte.hasPrefix("-") ? 1 : 0) + procentai / 100
        }
    }

    private static func garsumas(_ ssml: String) -> Float {
        guard let verte = prosodijosVerte(ssml, zyme: garsumoZyme) else { return 1 }
        switch verte {
        case "silent": return 0
        case "x-soft": return 0.25
        case "soft": return 0.5
        case "loud": return 1.4
        case "x-loud": return 2
        default:
            let stiprinimas: Float
            if verte.hasSuffix("db"), let decibelai = Float(verte.dropLast(2)) {
                stiprinimas = pow(10, min(decibelai, 12) / 20)
            } else if verte.hasSuffix("%"), let procentai = Float(verte.dropLast()) {
                stiprinimas = (verte.hasPrefix("+") || verte.hasPrefix("-") ? 1 : 0) + procentai / 100
            } else {
                stiprinimas = Float(verte) ?? 1
            }
            return stiprinimas.isFinite ? min(max(stiprinimas, 0), 4) : 1
        }
    }

    private static var balsas: IngutesBalsas?
    private static var mankstaAtlikta = false
    private static let balsoLock = NSLock()

    public override init(componentDescription: AudioComponentDescription,
                         options: AudioComponentInstantiationOptions = []) throws {
        formatas = AVAudioFormat(standardFormatWithSampleRate: 22050, channels: 1)!
        isvestis = try AUAudioUnitBus(format: formatas)
        try super.init(componentDescription: componentDescription, options: options)
        busai = AUAudioUnitBusArray(audioUnit: self, busType: .output, busses: [isvestis])
        pramankstink()
    }

    /// Vos sistema pažadina plėtinį, įkeliame modelį ir tyliai sugeneruojame vieną žodį:
    /// pirmas ONNX paleidimas kelis kartus lėtesnis už kitus. Jei tuo metu ateina tikra
    /// užklausa, mankšta atšaukiama (žr. synthesizeSpeechRequest), o modelis lieka įkeltas.
    private func pramankstink() {
        eile.async { [weak self] in
            guard let self, let atsaukimas = try? IngutesBalsas.Atsaukimas() else { return }
            self.lock.lock()
            let laisva = self.uzklausosNr == 0
            if laisva { self.vykdomaSinteze = atsaukimas }
            self.lock.unlock()
            guard laisva else { return }
            do {
                let b = try Self.gaukBalsa()
                Self.balsoLock.lock()
                let reikia = !Self.mankstaAtlikta
                Self.mankstaAtlikta = true
                Self.balsoLock.unlock()
                if reikia, !self.atsaukta(0), let g = b.gabalai("Labas.").first {
                    _ = try b.garsas(g, atsaukimas: atsaukimas)
                }
            } catch {
                // Atšaukta arba nepavyko — tikra užklausa pabandys dar kartą.
            }
            self.lock.lock()
            if self.uzklausosNr == 0 { self.vykdomaSinteze = nil }
            self.lock.unlock()
        }
    }

    public override var outputBusses: AUAudioUnitBusArray { busai }

    public override var speechVoices: [AVSpeechSynthesisProviderVoice] {
        get {
            let balsas = AVSpeechSynthesisProviderVoice(name: "Ingutė", identifier: Self.balsoID,
                                                        primaryLanguages: ["lt-LT"], supportedLanguages: ["lt-LT"])
            // Kai kurios programos (pvz. Voice Dream Reader) balsų be lyties nerodo —
            // taip slepiami žaismingi sistemos balsai. Ingutė — moteriškas balsas.
            balsas.gender = .female
            return [balsas]
        }
        set {}
    }

    /// Modelis kraunamas vieną kartą ir laikomas (svoriai atvaizduojami iš disko — žr. IngutesSinteze).
    static func gaukBalsa() throws -> IngutesBalsas {
        balsoLock.lock()
        defer { balsoLock.unlock() }
        if let b = balsas { return b }
        guard let katalogas = Bundle(for: IngutesBalsasAU.self).url(forResource: "Modeliai", withExtension: nil) else {
            throw NSError(domain: "Ingute", code: 1, userInfo: [NSLocalizedDescriptionKey: "Nerastas katalogas Modeliai"])
        }
        let b = try IngutesBalsas(modeliuKatalogas: katalogas, gijos: 2)
        b.pauzePoSakinio = 0.07
        b.pauzeTarpGabalu = 0
        b.pauzePoKablelio = 0.1
        b.skaidytiUzrasusTiesKableliais = true
        // Automatinis aukščio lyginimas išjungtas: Eglė išgirdo, kad apdorotas garsas dreba,
        // o neapdorotas skamba geriausiai (2026-11-24). Aukštis keičiamas tik slankikliu.
        b.lygintiAuksti = false
        b.tolygesnisSkaitymas = true
        balsas = b
        return b
    }

    public override func synthesizeSpeechRequest(_ speechRequest: AVSpeechSynthesisProviderRequest) {
        #if INGUTE_TIMING
        let pradzia = DispatchTime.now().uptimeNanoseconds
        #endif
        lock.lock()
        vykdomaSinteze?.atsauk()
        vykdomaSinteze = nil
        uzklausosNr += 1
        let nr = uzklausosNr
        pavyzdziai = []
        pozicija = 0
        baigta = false
        #if INGUTE_TIMING
        matavimoPradzia = pradzia
        pirmasGarsasAtiduotas = false
        #endif
        lock.unlock()

        let ssml = speechRequest.ssmlRepresentation
        eile.async { [weak self] in
            guard let self, !self.atsaukta(nr) else { return }
            #if INGUTE_TIMING
            let eilePrasidejo = DispatchTime.now().uptimeNanoseconds
            #endif
            if let garsas = self.trumpuFraziuGarsas[ssml] {
                self.pazymekPanaudota(ssml)
                #if INGUTE_TIMING
                let paruosta = DispatchTime.now().uptimeNanoseconds
                #endif
                self.lock.lock()
                if self.uzklausosNr == nr {
                    self.pavyzdziai = garsas
                    self.baigta = true
                }
                self.lock.unlock()
                #if INGUTE_TIMING
                Self.irasykMatavima("req=\(pradzia) cache=1 ready_ms=\(Self.ms(nuo: pradzia, iki: paruosta))")
                #endif
                return
            }
            let greitis = Self.greitis(ssml)
            // Aukščio (slankiklio) Ingutė nekeičia: bet koks garso aukščio keitimas Eglei girdisi
            // kaip drebėjimas ir iškraipymas (2026-11-24). Garsas — toks pat kaip build 26.
            // Self.tonas(ssml) ir IngutesBalsas.garsas(tonas:) palikti, jei kada rasim geresnį būdą.
            let garsumas = Self.garsumas(ssml)
            do {
                let atsaukimas = try IngutesBalsas.Atsaukimas()
                self.lock.lock()
                let aktuali = self.uzklausosNr == nr
                if aktuali { self.vykdomaSinteze = atsaukimas }
                self.lock.unlock()
                guard aktuali else { return }
                #if INGUTE_TIMING
                let modelioPradzia = DispatchTime.now().uptimeNanoseconds
                #endif
                let b = try Self.gaukBalsa()
                #if INGUTE_TIMING
                let modelisParuostas = DispatchTime.now().uptimeNanoseconds
                #endif
                let gabalai = b.gabalai(ssml, maksID: Self.maksID, maksPirmoID: Self.maksPirmoID)
                #if INGUTE_TIMING
                let tarimasParuostas = DispatchTime.now().uptimeNanoseconds
                var sintezesLaikas: UInt64 = 0
                #endif
                // Trumpą frazę įsimename visą (ji gali būti ir iš kelių gabalų).
                var visasGarsas: [Float]? = ssml.utf8.count <= 1_024 ? [] : nil
                for (i, g) in gabalai.enumerated() {
                    if self.atsaukta(nr) { return }
                    #if INGUTE_TIMING
                    let sintezesPradzia = DispatchTime.now().uptimeNanoseconds
                    #endif
                    var y = try b.garsas(g, greitis: greitis, atsaukimas: atsaukimas)
                    #if INGUTE_TIMING
                    let sintezesPabaiga = DispatchTime.now().uptimeNanoseconds
                    sintezesLaikas += sintezesPabaiga - sintezesPradzia
                    #endif
                    if garsumas != 1 {
                        for i in y.indices { y[i] = min(max(y[i] * garsumas, -1), 1) }
                    }
                    if visasGarsas != nil {
                        visasGarsas!.append(contentsOf: y)
                        if visasGarsas!.count > 30_000 { visasGarsas = nil }
                    }
                    self.lock.lock()
                    if self.uzklausosNr == nr { self.pavyzdziai.append(contentsOf: y) }
                    #if INGUTE_TIMING
                    let paruosta = DispatchTime.now().uptimeNanoseconds
                    #endif
                    self.lock.unlock()
                    #if INGUTE_TIMING
                    if i == 0 && !y.isEmpty {
                        Self.irasykMatavima("req=\(pradzia) cache=0 queue_ms=\(Self.ms(nuo: pradzia, iki: eilePrasidejo)) model_ms=\(Self.ms(nuo: modelioPradzia, iki: modelisParuostas)) text_ms=\(Self.ms(nuo: modelisParuostas, iki: tarimasParuostas)) generate_ms=\(Self.ms(nuo: sintezesPradzia, iki: sintezesPabaiga)) ready_ms=\(Self.ms(nuo: pradzia, iki: paruosta))")
                    }
                    #endif
                }
                if let v = visasGarsas, !v.isEmpty, !self.atsaukta(nr) { self.isimink(ssml, v) }
                #if INGUTE_TIMING
                Self.irasykMatavima("req=\(pradzia) total_generate_ms=\(Double(sintezesLaikas) / 1_000_000) chunks=\(gabalai.count)")
                #endif
            } catch {
                if !self.atsaukta(nr) { NSLog("Ingutė: sintezės klaida: \(error)") }
            }
            self.lock.lock()
            if self.uzklausosNr == nr {
                self.vykdomaSinteze = nil
                self.baigta = true
            }
            self.lock.unlock()
        }
    }

    private func atsaukta(_ nr: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return uzklausosNr != nr
    }

    public override func cancelSpeechRequest() {
        lock.lock()
        vykdomaSinteze?.atsauk()
        vykdomaSinteze = nil
        uzklausosNr += 1
        pavyzdziai = []
        pozicija = 0
        baigta = true
        lock.unlock()
    }

    public override var internalRenderBlock: AUInternalRenderBlock {
        return { [weak self] actionFlags, _, frameCount, _, outputAudioBufferList, _, _ in
            let abl = UnsafeMutableAudioBufferListPointer(outputAudioBufferList)
            let kadrai = Int(frameCount)
            let baitai = kadrai * MemoryLayout<Float>.stride
            guard let self, let buferis = abl.first, let data = buferis.mData,
                  Int(buferis.mDataByteSize) >= baitai else { return kAudio_ParamError }
            let out = data.assumingMemoryBound(to: Float.self)
            self.lock.lock()
            let turima = self.pavyzdziai.count - self.pozicija
            let n = min(kadrai, max(0, turima))
            if n > 0 {
                self.pavyzdziai.withUnsafeBufferPointer { src in
                    out.update(from: src.baseAddress! + self.pozicija, count: n)
                }
                self.pozicija += n
                // atlaisvinam jau atiduotą garsą, kad ilgas tekstas neaugintų atminties
                if self.pozicija > 22050 * 10 {
                    self.pavyzdziai.removeFirst(self.pozicija)
                    self.pozicija = 0
                }
            }
            let viskas = self.baigta && self.pozicija >= self.pavyzdziai.count
            #if INGUTE_TIMING
            let fiksuoti = n > 0 && !self.pirmasGarsasAtiduotas
            let pradzia = self.matavimoPradzia
            if fiksuoti { self.pirmasGarsasAtiduotas = true }
            #endif
            self.lock.unlock()
            #if INGUTE_TIMING
            if fiksuoti {
                let atiduota = DispatchTime.now().uptimeNanoseconds
                Self.irasykMatavima("req=\(pradzia) first_render_ms=\(Self.ms(nuo: pradzia, iki: atiduota))")
            }
            #endif
            // Core Audio gali pakartotinai naudoti tą patį buferį, taip pat atšaukus frazę.
            out.advanced(by: n).update(repeating: 0, count: kadrai - n)
            abl[0].mDataByteSize = UInt32(viskas ? n * MemoryLayout<Float>.stride : baitai)
            if n == 0 { actionFlags.pointee.insert(.unitRenderAction_OutputIsSilence) }
            if viskas { actionFlags.pointee.insert(.offlineUnitRenderAction_Complete) }
            return noErr
        }
    }
}
