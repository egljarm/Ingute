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

                Programa: GPL-3.0. Tarimas — eSpeak NG (GPL-3.0) ir Ingutės kirčių žodynas. ONNX Runtime — MIT.
                """)
            }
            Section {
                NavigationLink("Visa balso licencija") { LicencijosLangas() }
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
        // Be dialogo: su juo Komandos rodo langą su mygtuku „Atlikta“, kurį VoiceOver perskaito. Patvirtinimą
        // ištariame patys, Ingutės balsu (Eglė, 2026-11-29).
        let sakytojas = AVSpeechSynthesizer()
        let frazė = AVSpeechUtterance(string: "Pažymėta")
        frazė.voice = AVSpeechSynthesisVoice(identifier: IngutesBalsas.sistemosBalsoID) ?? AVSpeechSynthesisVoice(language: "lt-LT")
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        sakytojas.speak(frazė)
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        _ = sakytojas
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
