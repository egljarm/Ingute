// Ingutė — programa, kuri į iPhone įdiegia lietuvišką sistemos balsą (VoiceOver, „Skaitomas turinys“)
// ir leidžia jį išbandyti. Pats balsas gyvena garso plėtinyje IngutesBalsasExt.
//
// Robertas & Claude, 2026. GPL-3.0.

import AVFoundation
import IngutesBalsas
import SwiftUI

@main
struct IngutesApp: App {
    var body: some Scene {
        WindowGroup { PagrindinisLangas() }
    }
}

final class Grotuvas: ObservableObject {
    @Published var busena = ""
    private let variklis = AVAudioEngine()
    private let mazgas = AVAudioPlayerNode()
    private let formatas = AVAudioFormat(standardFormatWithSampleRate: 22050, channels: 1)!
    private let eile = DispatchQueue(label: "ingute.programa", qos: .userInitiated)
    private var balsas: IngutesBalsas?
    private let sistema = AVSpeechSynthesizer()

    init() {
        variklis.attach(mazgas)
        variklis.connect(mazgas, to: variklis.mainMixerNode, format: formatas)
    }

    /// Modelis guli garso plėtinyje — programa jį skaito iš ten, kad nereikėtų dviejų kopijų.
    static func modeliuKatalogas() -> URL? {
        Bundle.main.builtInPlugInsURL?.appendingPathComponent("IngutesBalsasExt.appex/Modeliai")
    }

    func skaityk(_ tekstas: String) {
        busena = "Ruošiu…"
        eile.async {
            do {
                if self.balsas == nil {
                    guard let k = Self.modeliuKatalogas() else { throw CocoaError(.fileNoSuchFile) }
                    self.balsas = try IngutesBalsas(modeliuKatalogas: k, gijos: 2)
                }
                let y = try self.balsas!.garsasVisam(tekstas)
                guard !y.isEmpty,
                      let buf = AVAudioPCMBuffer(pcmFormat: self.formatas, frameCapacity: AVAudioFrameCount(y.count))
                else { throw CocoaError(.featureUnsupported) }
                buf.frameLength = buf.frameCapacity
                y.withUnsafeBufferPointer { buf.floatChannelData![0].update(from: $0.baseAddress!, count: y.count) }
                DispatchQueue.main.async {
                    do {
                        try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
                        try AVAudioSession.sharedInstance().setActive(true)
                        if !self.variklis.isRunning { try self.variklis.start() }
                        self.mazgas.scheduleBuffer(buf, completionHandler: nil)
                        self.mazgas.play()
                        self.busena = ""
                    } catch {
                        self.busena = "Nepavyko groti: \(error.localizedDescription)"
                    }
                }
            } catch {
                DispatchQueue.main.async { self.busena = "Klaida: \(error)" }
            }
        }
    }

    func skaitykSistemosBalsu(_ tekstas: String) {
        guard let v = AVSpeechSynthesisVoice(identifier: IngutesBalsas.sistemosBalsoID)
                ?? AVSpeechSynthesisVoice(identifier: IngutesBalsas.teikejoBalsoID) else {
            busena = "Sistemos balso „Ingutė“ dar nėra — žr. žemiau."
            return
        }
        let u = AVSpeechUtterance(string: tekstas)
        u.voice = v
        sistema.speak(u)
    }
}

struct PagrindinisLangas: View {
    @StateObject private var grotuvas = Grotuvas()
    @State private var tekstas = "Labas! Aš esu Ingutė — lietuviškas balsas jūsų iPhone'ui. Po dviejų šimtų metrų sukite kairėn."
    @State private var sistemojeYra = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Pabandykite") {
                    TextEditor(text: $tekstas)
                        .frame(minHeight: 120)
                        .accessibilityLabel("Tekstas, kurį perskaitys Ingutė")
                    Button("Klausyti") { grotuvas.skaityk(tekstas) }
                        .accessibilityHint("Ingutė perskaitys šį tekstą")
                    Button("Klausyti sistemos balsu") { grotuvas.skaitykSistemosBalsu(tekstas) }
                        .accessibilityHint("Tekstą perskaitys sistema, pasirinkusi Ingutės balsą")
                    if !grotuvas.busena.isEmpty {
                        Text(grotuvas.busena)
                    }
                }
                Section("Sistemos balsas") {
                    Text(sistemojeYra
                         ? "Ingutė įdiegta kaip iPhone sistemos balsas."
                         : "Ingutės dar nėra sistemos balsų sąraše. Palaukite kelias sekundes arba atidarykite programą dar kartą.")
                    Button("Tikrinti dar kartą") { tikrink() }
                }
                Section("Kaip įjungti Ingutę VoiceOver'iui") {
                    Text("1. Atidarykite Nustatymai, tada Prieinamumas, tada VoiceOver.")
                    Text("2. Pasirinkite Kalbėjimas, tada Balsas.")
                    Text("3. Kalbų sąraše pasirinkite Lietuvių, tada Ingutė.")
                    Text("4. Jei iPhone kalba anglų ir norite, kad VoiceOver skaitytų Ingute, skiltyje Kalbėjimas pagrindine kalba pasirinkite Lietuvių. Ingutė moka ir apie tūkstantį angliškų sąsajos žodžių.")
                    Text("5. Patogu Ingutę įdėti į rotorių: Kalbėjimas, tada Rotoriaus kalbos, pridėkite Lietuvių.")
                }
                Section("Kaip įjungti Ingutę Skaitomam turiniui") {
                    Text("Nustatymai, tada Prieinamumas, tada Skaitomas turinys, tada Balsai, tada Lietuvių, tada Ingutė.")
                    Text("Ingutę taip pat mato kitos skaitymo programos, pavyzdžiui Voice Dream Reader ir BookFusion.")
                }
                Section {
                    NavigationLink("Greičio patikra") { GreicioPatikraLangas() }
                    NavigationLink("Apie ir licencijos") { ApieLangas() }
                }
            }
            .navigationTitle("Ingutė")
            .onAppear {
                AVSpeechSynthesisProviderVoice.updateSpeechVoices()
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { tikrink() }
            }
        }
    }

    private func tikrink() {
        sistemojeYra = AVSpeechSynthesisVoice.speechVoices().contains {
            $0.identifier == IngutesBalsas.sistemosBalsoID || $0.identifier == IngutesBalsas.teikejoBalsoID
        }
    }
}

struct ApieLangas: View {
    var body: some View {
        List {
            Section {
                Text("""
                Ingutė — lietuviškas sintetinis balsas. Visa kalba gimsta jūsų telefone: tekstas ir garsas niekur nesiunčiami, programa jokių duomenų nerenka.

                Balsas: Ingutė (lt_LT-ingute-medium), Robertas & Claude, išaugusi iš Reginutės. Licencija — NewGenLTU Open RAIL-D 1.0; naudojimo apribojimai — jos A priede. Balsas sintetinis: viskas, ką jis sako, sukurta dirbtinio intelekto, tai ne žmogaus įrašas.

                Atribucijos: Reginutė (lt_LT-reginute1-medium, CC BY 4.0); LIEPA garsynas (Vilniaus universitetas su partneriais, CC BY 4.0); kirčių žodynas iš Arūno Smaliuko g2p-lt-lexicon (CC BY 4.0) ir LIEPA anotacijų.

                Programa: GPL-3.0, visas jos kodas viešas GitHub'e. Tarimas — eSpeak NG (GPL-3.0) ir Ingutės kirčių žodynas. ONNX Runtime — MIT.
                """)
            }
            Section {
                NavigationLink("Visa balso licencija") { LicencijosLangas() }
                Link("Programos kodas GitHub'e", destination: URL(string: "https://github.com/egljarm/Ingute")!)
            }
        }
        .navigationTitle("Apie")
    }
}

/// Visas NewGenLTU Open RAIL-D 1.0 tekstas — balso licencija reikalauja jį pateikti programoje.
struct LicencijosLangas: View {
    private let tekstas: String = {
        guard let u = Bundle.main.url(forResource: "LICENSE-VOICE", withExtension: "txt"),
              let t = try? String(contentsOf: u, encoding: .utf8) else { return "Licencijos tekstas nerastas." }
        return t
    }()

    // Pastraipomis — kad VoiceOver'iu būtų galima eiti po vieną, o ne klausytis viso teksto vienu gabalu.
    private var pastraipos: [String] {
        tekstas.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    var body: some View {
        List(Array(pastraipos.enumerated()), id: \.offset) { _, p in
            Text(p).font(.footnote).textSelection(.enabled)
        }
        .navigationTitle("Balso licencija")
    }
}

/// Greičio patikra (testuotojams, ypač kai lagina): sistema sintezuoja Ingutės balsu tuo pačiu keliu kaip VoiceOver
/// (AVSpeechSynthesizer → Ingutės plėtinys), tik garsą atiduoda programai, o ne groja. Matuojama, po kiek ms
/// ateina pirmas garsas ir kiek trunka visa sintezė. Rezultatus galima nukopijuoti.
final class GreicioPatikra: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published var vyksta = false
    @Published var rezultatas = ""
    private let s = AVSpeechSynthesizer()
    private var eile: [(String, Float)] = []
    private var eilutes: [String] = []
    // Dabartinės frazės būsena (keičiama tik pagrindinėje gijoje).
    private var numeris = 0
    private var tekstas = "", greitis: Float = 0
    private var t0 = Date()
    private var pirmas: Int?
    private var baigta = true

    static let frazes = ["Nustatymai", "Mygtukas", "Pranešimų centras, 3 pranešimai.",
                         "Po dviejų šimtų metrų sukite kairėn, tada eikite tiesiai iki stotelės."]

    override init() {
        super.init()
        s.delegate = self
    }

    func pradek() {
        guard !vyksta else { return }
        guard AVSpeechSynthesisVoice(identifier: IngutesBalsas.sistemosBalsoID) != nil else {
            rezultatas = "Ingutės nėra sistemos balsų sąraše, patikros atlikti negaliu."
            return
        }
        vyksta = true
        rezultatas = ""
        var info = utsname(); uname(&info)
        let modelis = withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        eilutes = ["Ingutės greičio patikra", "Telefonas: \(modelis), iOS \(UIDevice.current.systemVersion), Ingutė build \(b)",
                   "Frazė | greitis | pirmas garsas ms | sintezė viso ms"]
        // Du ratai: pirmasis apima ir balso užkrovimą; greitis 0,5 — įprastas, 0,75 — greitas.
        eile = (0..<2).flatMap { _ in Self.frazes.flatMap { [($0, Float(0.5)), ($0, Float(0.75))] } }
        kitas()
    }

    private func kitas() {
        guard !eile.isEmpty else { baik(); return }
        (tekstas, greitis) = eile.removeFirst()
        numeris += 1
        let sis = numeris
        pirmas = nil; baigta = false
        let u = AVSpeechUtterance(string: tekstas)
        u.voice = AVSpeechSynthesisVoice(identifier: IngutesBalsas.sistemosBalsoID)
        u.rate = greitis
        t0 = Date()
        s.write(u) { [weak self] buf in
            guard let self else { return }
            let dabar = Date()
            let pcm = buf as? AVAudioPCMBuffer
            // Ar šiame gabale jau yra girdimas garsas. (Garso trukmės neskaičiuojame: kol balsas ruošia kitą
            // frazės dalį, sistema šiuo keliu gabalus užpildo tyla, todėl trukmė išeina klaidinga.)
            var girdimas = false
            if let pcm, pcm.frameLength > 0, let f = pcm.floatChannelData?[0] {
                for i in 0..<Int(pcm.frameLength) where abs(f[i]) > 0.01 { girdimas = true; break }
            } else if let pcm, pcm.frameLength > 0, let q = pcm.int16ChannelData?[0] {
                for i in 0..<Int(pcm.frameLength) where abs(Int(q[i])) > 300 { girdimas = true; break }
            }
            DispatchQueue.main.async {
                guard sis == self.numeris, !self.baigta else { return }
                guard let pcm, pcm.frameLength > 0 else { self.uzbaik(""); return }
                if self.pirmas == nil, girdimas { self.pirmas = Int(dabar.timeIntervalSince(self.t0) * 1000) }
            }
        }
        // Atsarga: jei pabaigos signalas neateina, po 12 s einame toliau.
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
            guard let self, sis == self.numeris, !self.baigta else { return }
            self.s.stopSpeaking(at: .immediate)
            self.uzbaik(" | UŽSTRIGO po 12 s")
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { if !self.baigta { self.uzbaik("") } }
    }

    private func uzbaik(_ pastaba: String) {
        guard !baigta else { return }
        baigta = true
        let viso = Int(Date().timeIntervalSince(t0) * 1000)
        eilutes.append("\(tekstas) | \(greitis) | \(pirmas.map(String.init) ?? "-") | \(viso)\(pastaba)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.kitas() }
    }

    private func baik() {
        vyksta = false
        rezultatas = eilutes.joined(separator: "\n")
        UIAccessibility.post(notification: .announcement, argument: "Patikra baigta")
    }
}

struct GreicioPatikraLangas: View {
    @StateObject private var p = GreicioPatikra()

    var body: some View {
        Form {
            Section {
                Text("Ingutė per sistemą sugeneruos kelias frazes, tuo pačiu keliu kaip VoiceOver, ir pamatuos, kiek laiko tai užtrunka. Garso negirdėsite. Patikra trunka apie pusę minutės.")
                Button(p.vyksta ? "Tikrinama…" : "Pradėti patikrą") { p.pradek() }
                    .disabled(p.vyksta)
            }
            if !p.rezultatas.isEmpty {
                Section("Rezultatai") {
                    Text(p.rezultatas).textSelection(.enabled)
                    Button("Kopijuoti rezultatus") {
                        UIPasteboard.general.string = p.rezultatas
                        UIAccessibility.post(notification: .announcement, argument: "Nukopijuota")
                    }
                    Text("Nukopijuotus rezultatus atsiųskite Ingutės kūrėjams.")
                }
            }
        }
        .navigationTitle("Greičio patikra")
    }
}

#if INGUTE_ZURNALAS
import AppIntents

/// Privati versija: klaidos žymė. Eglė ją priskiria trigubam bakstelėjimui nugarėle (Nustatymai → Prieinamumas →
/// Lietimas → Bakstelėjimas nugarėle) — išgirdus kreivą žodį, nieko rašyti nereikia. Laikas su milisekundėmis
/// įrašomas į Library/Application Support/Ingute-zymes.txt (programos konteineryje); pagal jį žurnale
/// (plėtinio Ingute-zurnalas.jsonl) randama, ką balsas sakė prieš tai. Programa neatsidaro.
struct PazymetiKlaida: AppIntent {
    static var title: LocalizedStringResource = "Pažymėti klaidą"
    static var description = IntentDescription("Užrašo laiką, kad būtų galima rasti, ką Ingutė ką tik perskaitė blogai.")
    static var openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        let eilute = Data((f.string(from: Date()) + "\n").utf8)
        let katalogas = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                    appropriateFor: nil, create: true)
        let failas = katalogas.appendingPathComponent("Ingute-zymes.txt")
        if let h = try? FileHandle(forWritingTo: failas) {
            defer { try? h.close() }
            _ = try h.seekToEnd()
            try h.write(contentsOf: eilute)
        } else {
            try eilute.write(to: failas, options: .atomic)
        }
        // Be dialogo: su juo Komandos rodo langą su mygtuku „Atlikta“, kurį VoiceOver perskaito. Fone veikiantis
        // veiksmas pats kalbėti negali (AVSpeech tylėjo) — „Pažymėta“ ištaria komandos veiksmas „Ištarti tekstą“.
        return .result()
    }
}

struct IngutesSparcieji: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: PazymetiKlaida(), phrases: ["Pažymėk klaidą \(.applicationName)"],
                    shortTitle: "Pažymėti klaidą", systemImageName: "exclamationmark.bubble")
    }
}
#endif
