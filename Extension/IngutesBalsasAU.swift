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
    // Paruoštų frazių garsas: atmintyje ir diske (žr. GarsoKesas.swift).
    private static let kesas = GarsoKesas.bendras
    /// Pirmas gabalas trumpesnis (≈ 1 s kalbos), kad balsas prakalbėtų greičiau; kiti — ilgi.
    private static let maksPirmoID = 70
    private static let maksID = 220

    // MARK: - Privatus trukmių žurnalas (tik su INGUTE_ZURNALAS, niekada ne TestFlight)
    //
    // Kiekviena užklausa ir kiekvienas sugeneruotas gabalas įrašomi į Library/Application Support/
    // Ingute-zurnalas.jsonl: garsai, kiek kadrų modelis norėjo pats, mūsų minimumai ir galutinės trukmės.
    #if INGUTE_ZURNALAS
    static let naudotiKesa = true
    private static let zurnaloEile = DispatchQueue(label: "ingute.zurnalas", qos: .utility)
    private static let laikoFormatas: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "lt_LT"); f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"; return f
    }()

    static func zurnale(_ irasas: [String: Any]) {
        var i = irasas
        let laikas = laikoFormatas.string(from: Date())
        zurnaloEile.async {
            i["laikas"] = laikas
            guard let katalogas = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                                 appropriateFor: nil, create: true),
                  var duomenys = try? JSONSerialization.data(withJSONObject: i) else { return }
            duomenys.append(0x0A)
            let failas = katalogas.appendingPathComponent("Ingute-zurnalas.jsonl")
            if let rasiklis = try? FileHandle(forWritingTo: failas) {
                defer { try? rasiklis.close() }
                guard let dydis = try? rasiklis.seekToEnd(), dydis < 50_000_000 else { return }
                try? rasiklis.write(contentsOf: duomenys)
            } else {
                try? duomenys.write(to: failas, options: .atomic)
            }
        }
    }
    #else
    /// Kešas buvo išjungtas (build 87, 2026-11-28): nukąstą variantą įsimindavo visam laikui.
    /// Po r pataisų grąžintas (Eglė, 2026-12-02): gabalais, iki 500 MB diske.
    static let naudotiKesa = true
    #endif
    /// Dažnų frazių ruošimas iš anksto lieka išjungtas: girdi tik tai, kas jau buvo pasakyta.
    static let ruostiIsAnksto = false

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
    private static var balsoModelis: Modelis?
    private static var mankstaAtlikta = false
    /// Paskutinis naudotas variantas — kad pabudusi Ingutė pramankštintų būtent jį.
    private static let paskutinisKey = "IngutePaskutinisModelis"
    private static var paskutinisModelis: Modelis {
        get { Modelis(rawValue: UserDefaults.standard.string(forKey: paskutinisKey) ?? "") ?? .originalas }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: paskutinisKey) }
    }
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
                let b = try Self.gaukBalsa(Self.paskutinisModelis)
                Self.balsoLock.lock()
                let reikia = !Self.mankstaAtlikta
                Self.mankstaAtlikta = true
                Self.balsoLock.unlock()
                if reikia, !self.atsaukta(0), let g = b.gabalai("Labas.").first {
                    _ = try b.garsas(g, atsaukimas: atsaukimas)
                }
                Self.pradekRuosima()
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
            // Kiekvienas variantas — atskiras balsas iOS sąraše (žr. Modelis.swift). Kai kurios programos
            // (pvz. Voice Dream Reader) balsų be lyties nerodo, todėl visi — moteriški.
            // „Ingutė grupėmis“ — tik privačioje Eglės versijoje (TestFlight jos nerodo, 2026-12-04).
            #if INGUTE_ZURNALAS
            let modeliai = Modelis.allCases
            #else
            let modeliai: [Modelis] = [.originalas]
            #endif
            return modeliai.map { m in
                let balsas = AVSpeechSynthesisProviderVoice(name: m.vardas, identifier: m.teikejoID,
                                                            primaryLanguages: ["lt-LT"], supportedLanguages: ["lt-LT"])
                balsas.gender = .female
                return balsas
            }
        }
        set {}
    }

    /// Modelis kraunamas vieną kartą ir laikomas (svoriai atvaizduojami iš disko — žr. IngutesSinteze).
    static func gaukBalsa(_ modelis: Modelis) throws -> IngutesBalsas {
        balsoLock.lock()
        defer { balsoLock.unlock() }
        if let b = balsas, balsoModelis == modelis { return b }
        // Tie patys modelio failai (skiriasi tik grupavimas) — modelio iš naujo nekrauname.
        if let b = balsas, let buvo = balsoModelis, buvo.katalogas == modelis.katalogas {
            b.grupemisPoZodzius = modelis.grupemisPoZodzius
            balsoModelis = modelis
            paskutinisModelis = modelis
            return b
        }
        // Atmintyje laikomas tik vienas modelis: perjungus balsą, senasis paleidžiamas.
        balsas = nil
        balsoModelis = nil
        mankstaAtlikta = false
        guard let modeliai = Bundle(for: IngutesBalsasAU.self).url(forResource: "Modeliai", withExtension: nil) else {
            throw NSError(domain: "Ingute", code: 1, userInfo: [NSLocalizedDescriptionKey: "Nerastas katalogas Modeliai"])
        }
        let katalogas = modelis.katalogasIn(modeliai)
        // 2 gijos. Eglės iPhone 17 Pro Max („Matuoti greitį“, 2026-11-24): 2 gijos 58 ms, 3 — 69 ms,
        // 4 — 56 ms iki pirmo garso. Telefone tik 2 greiti branduoliai; daugiau gijų beveik
        // nepadeda, o bateriją naudoja labiau.
        let b = try IngutesBalsas(modeliuKatalogas: katalogas, gijos: 2)
        b.grupemisPoZodzius = modelis.grupemisPoZodzius
        b.pauzePoSakinio = 0.07
        b.pauzeTarpGabalu = 0
        b.pauzePoKablelio = 0.1
        b.skaidytiUzrasusTiesKableliais = true
        // Automatinis aukščio lyginimas išjungtas: Eglė išgirdo, kad apdorotas garsas dreba,
        // o neapdorotas skamba geriausiai (2026-11-24). Aukštis keičiamas tik slankikliu.
        b.lygintiAuksti = false
        b.tolygesnisSkaitymas = true
        #if INGUTE_ZURNALAS
        b.trukmiuStebetojas = { i in
            Self.zurnale(["tipas": "gabalas", "simboliai": i.simboliai,
                          "zalios": i.zalios.map { ($0 * 100).rounded() / 100 }, "min": i.minimumai, "galutines": i.galutines,
                          "greitis": i.greitis, "modelioGreitis": i.modelioGreitis,
                          "priesdelis": i.priesdelioGarsu, "sakinioGalas": i.sakinioGalas])
        }
        #endif
        balsas = b
        balsoModelis = modelis
        paskutinisModelis = modelis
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

        Self.uzklausaPrasidejo()
        let ssml = speechRequest.ssmlRepresentation
        let modelis = Modelis.pagalID(speechRequest.voice.identifier)
        // Kešo raktas su modeliu: ta pati frazė skirtingais variantais skamba skirtingai.
        let raktas = modelis.rawValue + "|" + ssml
        #if INGUTE_ZURNALAS
        Self.zurnale(["tipas": "uzklausa", "tekstas": ssml])
        #endif
        // Jau girdėta frazė — iš karto, dar prieš sintezės eilę: joje ką tik pabudusi Ingutė
        // gali dar krautis modelį (~0,5 s), o kešui modelio nereikia.
        if Self.naudotiKesa, let garsas = Self.kesas.gaukFraze(raktas) {
            lock.lock()
            if uzklausosNr == nr {
                pavyzdziai = garsas
                baigta = true
            }
            lock.unlock()
            #if INGUTE_TIMING
            Self.irasykMatavima("req=\(pradzia) cache=1 ready_ms=\(Self.ms(nuo: pradzia, iki: DispatchTime.now().uptimeNanoseconds))")
            #endif
            return
        }
        eile.async { [weak self] in
            guard let self, !self.atsaukta(nr) else { return }
            #if INGUTE_TIMING
            let eilePrasidejo = DispatchTime.now().uptimeNanoseconds
            #endif
            let greitis = Self.greitis(ssml)
            // Aukščio (slankiklio) Ingutė nekeičia: bet koks garso aukščio keitimas Eglei girdisi
            // kaip drebėjimas ir iškraipymas (2026-11-24). Garsas — toks pat kaip build 26.
            // Self.tonas(ssml) ir IngutesBalsas.garsas(tonas:) palikti, jei kada rasim geresnį būdą.
            let garsumas = Self.garsumas(ssml)
            Self.isimkNuostatas(greitis: greitis, garsumas: garsumas, modelis: modelis)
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
                let b = try Self.gaukBalsa(modelis)
                #if INGUTE_TIMING
                let modelisParuostas = DispatchTime.now().uptimeNanoseconds
                #endif
                let gabalai = b.gabalai(ssml, maksID: Self.maksID, maksPirmoID: Self.maksPirmoID)
                #if INGUTE_TIMING
                let tarimasParuostas = DispatchTime.now().uptimeNanoseconds
                var sintezesLaikas: UInt64 = 0
                #endif
                // Frazė įsimenama kaip jos gabalų sąrašas (pats garsas — gabalų keše).
                var gabaluRaktai: [String] = []
                for (i, g) in gabalai.enumerated() {
                    if self.atsaukta(nr) { return }
                    #if INGUTE_TIMING
                    let sintezesPradzia = DispatchTime.now().uptimeNanoseconds
                    #endif
                    // Gabalų kešas: tas pats gabalas (tie patys garsai, greitis, garsumas) — be modelio,
                    // net jei ankstesnė frazė buvo nutraukta ar šis gabalas buvo kitoje frazėje.
                    let gRaktas = Self.gabaloRaktas(modelis, greitis, garsumas, g)
                    gabaluRaktai.append(gRaktas)
                    var y: [Float]
                    var jauGroja = false
                    if Self.naudotiKesa, let paruostas = Self.kesas.gauk(gRaktas) {
                        y = paruostas
                    } else {
                        // Srautu: ilgesnio gabalo pirma dalis groja, kol gaminama kita (build 84).
                        y = []
                        try b.garsasSrautu(g, greitis: greitis, atsaukimas: atsaukimas) { dalis in
                            var d = dalis
                            if garsumas != 1 {
                                for i in d.indices { d[i] = min(max(d[i] * garsumas, -1), 1) }
                            }
                            y += d
                            self.lock.lock()
                            if self.uzklausosNr == nr { self.pavyzdziai.append(contentsOf: d) }
                            self.lock.unlock()
                            #if INGUTE_TIMING
                            if i == 0 && !jauGroja {
                                Self.irasykMatavima("req=\(pradzia) first_piece_ms=\(Self.ms(nuo: pradzia, iki: DispatchTime.now().uptimeNanoseconds))")
                            }
                            #endif
                            jauGroja = true
                        }
                        if Self.naudotiKesa && !self.atsaukta(nr) { Self.kesas.isimink(gRaktas, y) }
                    }
                    #if INGUTE_TIMING
                    let sintezesPabaiga = DispatchTime.now().uptimeNanoseconds
                    sintezesLaikas += sintezesPabaiga - sintezesPradzia
                    #endif
                    self.lock.lock()
                    if !jauGroja && self.uzklausosNr == nr { self.pavyzdziai.append(contentsOf: y) }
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
                if Self.naudotiKesa, !self.atsaukta(nr) { Self.kesas.isiminkFraze(raktas, gabalai: gabaluRaktai) }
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
            Self.pradekRuosima()
        }
    }

    // MARK: - Dažnų frazių ruošimas iš anksto
    //
    // Kai Ingutė pabudusi neturi darbo, ji fone pasigamina dažniausių dalykų garsą — raidžių ir
    // skaitmenų (rašant), klaviatūros klavišų, mygtukų ir VoiceOver žodžių — tuo greičiu ir garsumu,
    // kurį Eglė naudoja paskutinį kartą. Jie dedami į gabalų kešą, todėl skamba iš karto net pirmą
    // kartą. Vos ateina tikra užklausa, ruošimas nutraukiamas ir laukia, kol vėl bus ramu (1,5 s).

    static let dazniausios: [String] = {
        let raides = ["a", "ą", "b", "c", "č", "d", "e", "ę", "ė", "f", "g", "h", "i", "į", "y", "j", "k", "l", "m", "n",
                      "o", "p", "q", "r", "s", "š", "t", "u", "ų", "ū", "v", "w", "x", "z", "ž"]
        let skaitmenys = (0...9).map(String.init)
        let zodziai = ["mygtukas", "Grįžti", "Atgal", "Uždaryti", "Atšaukti", "Gerai", "Atlikta", "Ieškoti", "Paieška",
                       "Redaguoti", "Bendrinti", "Daugiau", "Ištrinti", "Išsaugoti", "Siųsti", "Kitas", "Ankstesnis",
                       "Nustatymai", "Pranešimai", "Valdymo centras", "Pradžios ekranas", "Ekrano užraktas",
                       "antraštė", "nuoroda", "pasirinkta", "įjungta", "išjungta", "jungiklis", "skirtukas", "paveikslėlis",
                       "sąrašas", "teksto laukas", "redaguojama", "slankiklis", "koreguojama", "pažymėta", "nepažymėta",
                       "tarpas", "taškas", "kablelis", "brūkšnys", "klaustukas", "šauktukas", "dvitaškis", "kabutės",
                       "Antraštės", "Nuorodos", "Simboliai", "Žodžiai", "Eilutės", "Veiksmai", "Kalbėjimo greitis",
                       "Garsumas", "Baterija", "Wi-Fi", "Bluetooth", "Messenger", "Žinutės", "Telefonas", "Paštas",
                       "Dukart bakstelėkite, kad atidarytumėte.", "Dukart bakstelėkite, kad suaktyvintumėte."]
        return raides + skaitmenys + zodziai
    }()

    private static let ruosimoEile = DispatchQueue(label: "ingute.ruosimas", qos: .utility)
    private static let ruosimoLock = NSLock()
    private static var paskutineUzklausa: UInt64 = 0
    private static var ruosimoAtsaukimas: IngutesBalsas.Atsaukimas?
    private static var ruosiama = false
    /// Kuriam deriniui (modelis, greitis, garsumas) sąrašas jau paruoštas — kad nekartotume.
    private static var paruostaDeriniui: String?

    /// Jau įkeltas modelis (ruošimas niekada nekrauna modelio pats — kad neperjungtų balso).
    static func jauIkeltas(_ m: Modelis) -> IngutesBalsas? {
        balsoLock.lock()
        defer { balsoLock.unlock() }
        return balsoModelis == m ? balsas : nil
    }

    private static let greicioKey = "InguteGreitis", garsumoKey = "InguteGarsumas"

    static func uzklausaPrasidejo() {
        ruosimoLock.lock()
        paskutineUzklausa = DispatchTime.now().uptimeNanoseconds
        let a = ruosimoAtsaukimas
        ruosimoLock.unlock()
        a?.atsauk()   // tikra užklausa pirmesnė už ruošimą
    }

    /// Paskutinis Eglės VoiceOver greitis ir garsumas. Pasikeitus — ruošiama iš naujo.
    static func isimkNuostatas(greitis: Float, garsumas: Float, modelis: Modelis) {
        let d = UserDefaults.standard
        let buvo = (d.object(forKey: greicioKey) as? Float, d.object(forKey: garsumoKey) as? Float)
        guard buvo.0 != greitis || buvo.1 != garsumas else { return }
        d.set(greitis, forKey: greicioKey)
        d.set(garsumas, forKey: garsumoKey)
        pradekRuosima()
    }

    private static func ramu() -> Bool {
        ruosimoLock.lock()
        defer { ruosimoLock.unlock() }
        return DispatchTime.now().uptimeNanoseconds - paskutineUzklausa > 1_500_000_000
    }

    static func pradekRuosima() {
        guard naudotiKesa, ruostiIsAnksto else { return }
        ruosimoLock.lock()
        if ruosiama { ruosimoLock.unlock(); return }
        ruosiama = true
        ruosimoLock.unlock()
        ruosimoEile.async {
            defer { ruosimoLock.lock(); ruosiama = false; ruosimoLock.unlock() }
            let d = UserDefaults.standard
            let greitis = d.object(forKey: greicioKey) as? Float ?? 1
            let garsumas = d.object(forKey: garsumoKey) as? Float ?? 1
            let modelis = paskutinisModelis
            let derinys = "\(modelis.rawValue)|\(greitis)|\(garsumas)"
            ruosimoLock.lock()
            let jau = paruostaDeriniui == derinys
            ruosimoLock.unlock()
            if jau { return }
            for fraze in dazniausios {
                guard paskutinisModelis == modelis, let b = jauIkeltas(modelis) else { return }
                for g in b.gabalai(fraze, maksID: maksID, maksPirmoID: maksPirmoID) {
                    let raktas = gabaloRaktas(modelis, greitis, garsumas, g)
                    if kesas.yra(raktas) { continue }
                    var bandymai = 0
                    while bandymai < 5 {
                        bandymai += 1
                        while !ramu() { Thread.sleep(forTimeInterval: 0.5) }
                        guard let a = try? IngutesBalsas.Atsaukimas() else { return }
                        ruosimoLock.lock(); ruosimoAtsaukimas = a; ruosimoLock.unlock()
                        defer { ruosimoLock.lock(); ruosimoAtsaukimas = nil; ruosimoLock.unlock() }
                        guard var y = try? b.garsas(g, greitis: greitis, atsaukimas: a) else { continue }
                        if garsumas != 1 { for i in y.indices { y[i] = min(max(y[i] * garsumas, -1), 1) } }
                        kesas.isimink(raktas, y, atmintyje: false)
                        break
                    }
                }
            }
            ruosimoLock.lock(); paruostaDeriniui = derinys; ruosimoLock.unlock()
        }
    }

    /// Gabalo kešo raktas: modelis, greitis, garsumas, ar sakinio galas (nuo to priklauso pauzė ir
    /// galinio priebalsio sustiprinimas) ir patys garsai.
    static func gabaloRaktas(_ m: Modelis, _ greitis: Float, _ garsumas: Float, _ g: IngutesBalsas.Gabalas) -> String {
        "g|\(m.rawValue)|\(String(format: "%.3f", greitis))|\(String(format: "%.3f", garsumas))|\(g.sakinioGalas ? 1 : 0)|"
            + g.fonemos.joined()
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
