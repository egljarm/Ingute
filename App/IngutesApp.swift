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
    #if INGUTE_COMPARE
    @Published private(set) var matuojama = false
    private let matuoklis = AVSpeechSynthesizer()
    private var matavimoNr = 0
    private var matavimai: [String] = []
    #endif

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

    #if INGUTE_COMPARE
    @MainActor
    func issaugokLietuviskusBalsus() {
        let balsai = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.lowercased().split(separator: "-").first == "lt"
                || $0.identifier == IngutesBalsas.sistemosBalsoID
        }
        let eilutes = balsai.map {
            "\($0.name)\t\($0.language)\t\($0.quality.rawValue)\t\($0.identifier)"
        }
        do {
            let katalogas = try FileManager.default.url(
                for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            let ataskaita = (["name\tlanguage\tquality\tidentifier"] + eilutes).joined(separator: "\n")
            try ataskaita.write(to: katalogas.appendingPathComponent("LithuanianVoices21.tsv"),
                                atomically: true, encoding: .utf8)
            busena = "Lietuviškų balsų sąrašas išsaugotas. Rasta: \(balsai.count)."
        } catch {
            busena = "Nepavyko išsaugoti balsų sąrašo."
        }
    }

    @MainActor
    func palyginkBalsus() {
        guard !matuojama else { return }
        let balsai = AVSpeechSynthesisVoice.speechVoices()
        let ingute = balsai.first { $0.identifier == IngutesBalsas.sistemosBalsoID }
            ?? AVSpeechSynthesisVoice(identifier: IngutesBalsas.teikejoBalsoID)
        let samanthos = balsai.filter {
            $0.language == "en-US" && ($0.name.localizedCaseInsensitiveContains("Samantha")
                || $0.identifier.localizedCaseInsensitiveContains("Samantha"))
        }
        guard let kitas = samanthos.first(where: { $0.quality == .default })
                ?? samanthos.first ?? AVSpeechSynthesisVoice(language: "en-US") else {
            busena = "Sistema neranda JAV anglų kalbos balso."
            return
        }
        let frazes = ["Menu", "Safari", "Messages"]
        let bandymas = frazes + Array(frazes.reversed())
        let pasirinktiBalsai = [ingute, kitas].compactMap { $0 }
        let uzklausos = bandymas.enumerated().flatMap { indeksas, tekstas in
            pasirinktiBalsai.map { ($0, tekstas, indeksas + 1) }
        }
        matavimai = ["voice\tname\ttrial\tfirst_buffer_ms"]
        matuojama = true
        busena = "Matuoju balsų delsą…"
        matuok(uzklausos, i: 0)
    }

    @MainActor
    private func matuok(_ uzklausos: [(AVSpeechSynthesisVoice, String, Int)], i: Int) {
        guard i < uzklausos.count else {
            matuojama = false
            let pavyko = matavimai.dropFirst().filter { !$0.hasSuffix("\ttimeout") }.count
            busena = "Matavimas baigtas. Gauta \(pavyko) iš \(uzklausos.count) laikų."
            return
        }

        let (balsas, fraze, eilNr) = uzklausos[i]
        let u = AVSpeechUtterance(string: fraze)
        u.voice = balsas
        u.rate = AVSpeechUtteranceDefaultSpeechRate
        matavimoNr += 1
        let nr = matavimoNr
        let pradzia = DispatchTime.now().uptimeNanoseconds
        matuoklis.write(u) { [weak self] buferis in
            let gauta = DispatchTime.now().uptimeNanoseconds
            guard let pcm = buferis as? AVAudioPCMBuffer, Self.turiGarsa(pcm) else { return }
            DispatchQueue.main.async {
                guard let self, self.matavimoNr == nr else { return }
                let ms = String(Double(gauta - pradzia) / 1_000_000)
                self.uzbaikBandima(uzklausos, i: i, eilute: "\(balsas.identifier)\t\(balsas.name)\t\(eilNr)\t\(ms)")
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, self.matavimoNr == nr else { return }
            self.uzbaikBandima(uzklausos, i: i, eilute: "\(balsas.identifier)\t\(balsas.name)\t\(eilNr)\ttimeout")
        }
    }

    private static func turiGarsa(_ buferis: AVAudioPCMBuffer) -> Bool {
        let kadrai = Int(buferis.frameLength)
        let zingsnis = buferis.stride
        guard kadrai > 0 else { return false }
        if let duomenys = buferis.floatChannelData?[0] {
            return (0..<kadrai).contains { abs(duomenys[$0 * zingsnis]) > 0.002 }
        }
        if let duomenys = buferis.int16ChannelData?[0] {
            return (0..<kadrai).contains { duomenys[$0 * zingsnis].magnitude > 65 }
        }
        if let duomenys = buferis.int32ChannelData?[0] {
            return (0..<kadrai).contains { duomenys[$0 * zingsnis].magnitude > 4_294_967 }
        }
        return false
    }

    @MainActor
    private func uzbaikBandima(_ uzklausos: [(AVSpeechSynthesisVoice, String, Int)], i: Int, eilute: String) {
        matavimoNr += 1
        matuoklis.stopSpeaking(at: .immediate)
        matavimai.append(eilute)
        do {
            let katalogas = try FileManager.default.url(
                for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            try matavimai.joined(separator: "\n").write(
                to: katalogas.appendingPathComponent("InguteComparison19.tsv"), atomically: true, encoding: .utf8)
        } catch {
            matuojama = false
            busena = "Nepavyko išsaugoti matavimų."
            return
        }
        busena = "Palyginta \(i + 1) iš \(uzklausos.count)."
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.matuok(uzklausos, i: i + 1)
        }
    }
    #endif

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
                    #if INGUTE_COMPARE
                    Button("Išsaugoti lietuviškų balsų sąrašą") { grotuvas.issaugokLietuviskusBalsus() }
                    Button("Palyginti balsų delsą") { grotuvas.palyginkBalsus() }
                        .disabled(grotuvas.matuojama)
                    #endif
                    if !grotuvas.busena.isEmpty {
                        Text(grotuvas.busena)
                    }
                }
                Section("Sistemos balsas") {
                    Text(sistemojeYra
                         ? "Ingutė įdiegta kaip iPhone sistemos balsas."
                         : "Ingutės dar nėra sistemos balsų sąraše. Kartais reikia kelių sekundžių arba programą atidaryti dar kartą.")
                    Text("Kaip įjungti: Nustatymai → Prieinamumas → Skaitomas turinys → Balsai → Lietuvių → Ingutė. VoiceOver'iui: Nustatymai → Prieinamumas → VoiceOver → Kalbėjimas → Balsas.")
                    Button("Tikrinti dar kartą") { tikrink() }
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
        ScrollView {
            Text("""
            Ingutė — lietuviškas sintetinis balsas. Visa kalba gimsta jūsų telefone: tekstas ir garsas niekur nesiunčiami.

            Balsas: Ingutė (lt_LT-ingute-medium), Robertas & Claude, išaugusi iš Reginutės. Licencija — NewGenLTU Open RAIL-D 1.0 (visas tekstas — LICENSE-VOICE); naudojimo apribojimai — jos A priede. Balsas sintetinis.

            Atribucijos: Reginutė (lt_LT-reginute1-medium, CC BY 4.0); LIEPA garsynas (Vilniaus universitetas su partneriais, CC BY 4.0); kirčių žodynas iš Arūno Smaliuko g2p-lt-lexicon (CC BY 4.0) ir LIEPA anotacijų.

            Programa: GPL-3.0. Tarimas — eSpeak NG (GPL-3.0) ir Ingutės kirčių žodynas. ONNX Runtime — MIT.
            """)
            .padding()
        }
        .navigationTitle("Apie")
    }
}
