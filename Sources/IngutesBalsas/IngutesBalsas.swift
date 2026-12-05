// Ingutė iOS — visas balsas: tekstas → tarimas → trumpi gabalai → garsas.
// Naudojamas ir garso plėtinyje (VoiceOver), ir programoje.
//
// Robertas & Claude, 2026. GPL-3.0.

import Foundation
import IngutesSinteze
import IngutesTarimas
import IngutesTekstas

public final class IngutesBalsas {
    /// Balso ID, kurį plėtinys perduoda „iOS“.
    public static let teikejoBalsoID = "lt.eglej.ingute"
    /// „iOS“ programoms grąžina plėtinio Bundle ID ir balso ID junginį.
    public static let sistemosBalsoID = "lt.eglej.ingute20261122.balsas." + teikejoBalsoID
    public static let modelioFailas = "lt_LT-ingute-medium.onnx"
    public static let konfigoFailas = "lt_LT-ingute-medium.onnx.json"
    public static let planoFailas = "lt_LT-ingute-medium.planas.onnx"
    public static let bangosFailas = "lt_LT-ingute-medium.banga.onnx"

    public let sinteze: IngutesSinteze
    public let tarimas: LithuanianPhonemizer
    public var sampleRate: Int { sinteze.konfigas.sampleRate }

    /// Tylos tarp gabalų (sekundėmis): po sakinio galo ir tarp to paties sakinio gabalų.
    public var pauzePoSakinio: Double = 0.35
    public var pauzeTarpGabalu: Double = 0.12
    public var tolygesnisSkaitymas = false
    /// Modelio atsitiktinumas (noise_scale, noise_w); nil — kaip modelio konfige (0,667 ir 0,8).
    /// Su konfigo reikšmėmis tas pats žodis kas kartą skambėjo kitaip: vienas „r“ geras, kitas
    /// švepluotas, „trys“ su suvalgyta r. Eglė klausė Bandymai/atsitiktinumas_A/B/C (2026-11-25)
    /// ir išsirinko C — 0,2 ir 0,3: visi penki kartai vienodai geri.
    public var triuksmas: Float? = 0.2
    /// Iki kokio greičio greitina pats modelis; greičiau — sugeneruotas garsas suspaudžiamas (WSOLA).
    public var maksModelioGreitis: Float = 2.0   // Eglė: Bandymai/75proc_C (ties 2,5 suspaudimas 1,79× kapojo žodžius)
    /// Trukmių atsitiktinumas 0,3 (atsitiktinumas_C). Bandyta 0 (build 61–63) — s nebetirpo, bet
    /// r po priebalsio ir viena r tapo per trumpos („antaštės“, „pocentai“); Eglė grąžino C (2026-11-25).
    public var trukmiuTriuksmas: Float? = 0.3
    /// Mažiausia garso trukmė kadrais (1 kadras = 256 pavyzdžiai ≈ 11,6 ms), visais greičiais.
    /// Pamatuota (2026-11-26): ties modelio greičiu 2 r beveik visada gaudavo 1 kadrą, normaliai
    /// „trys“ — irgi dažnai 1, todėl r švepluodavo ar dingdavo. Reikia modelio su trukmiu_min.
    public var minTrukmes: [String: Float] = ["r": 2, "s": 2, "ʃ": 2, "ɕ": 2, "ɭ": 3, "l": 2, "ʑ": 3, "ʒ": 3,
                                             "v": 2, "m": 2, "n": 2, "j": 2]
    // Eglė: etalonas_B (r), s_C (s, š), tl_D (l: minkšta ɭ 3, kieta l 2), z_C (ž 3: „skleidžia“ gaudavo 1), 2026-11-26;
    // v_D (v, m, n, j 2), 2026-11-28 — žurnalas: v trumpiausia (modelis nori ~0,39 kadro, 88 % gauna 1), n, m, j — po jos.
    /// r žodžio pradžioje ten, kur modelis neužkerta liežuvio ir r virsta balsiu (pamatuota 2026-11-26:
    /// „mano raktu“ r lieka −20 dB be duobės, „šis raktu“ ir „karas“ — duobė iki −45…−50 dB):
    ///  * kai ankstesnis žodis baigiasi balsiu — dviguba „rr“ (Eglė: raketa2_B sakinyje);
    ///  * gabalo pradžioje — prieš ją tarpas (Eglė: raketa3_D).
    /// Kitur r neliečiama: build 74 dvigubino visur ir išėjo „rrrragana“.
    /// Build 83: išjungta — „ši raidė“ dviguba r skambėjo švepliau nei viena (pamatuota: dūžis 20 → 12 dB);
    /// pradžią dabar sprendžia `rPradziosPriesdelis`. Eglė: Bandymai/r7_C, 2026-11-26.
    public var rZodzioPradzioje = false
    /// Dvigubos r pirmoji — tik trumpas liežuvio dūžis: jos ir tarpo po jos didžiausia trukmė kadrais
    /// (be to dviguba r lėtai skaitant trukdavo iki 160 ms, Eglė girdėjo „rr“). `nil` — be ribos.
    public var dvigubosRPirmoji: Float? = 1   // Eglė: Bandymai/r5_D (1 kadras, be tarpo), 2026-11-26
    public var dvigubosRTarpas: Float? = 0
    public var dvigubosRAntroji: Float? = nil
    /// Kirčiuota trumpa balsė (be ilgumo, ne dvibalsis): mažiausia trukmė kadrais. Žurnalas (2026-11-28):
    /// „keturì, penkì, dvìdešimt“, „į, po, nuo“ — modelis jai skiria ~0,45 kadro. `nil` — be ribos.
    public var kirciuotaTrumpaMin: Float? = nil
    /// Tik žodžio gale (kitaip — visoms kirčiuotoms trumpoms balsėms).
    public var kirciuotaTrumpaTikGale = true
    /// Kirčiuota ę („eɑ“): mažiausia kiekvieno jos ženklo trukmė kadrais. Mokymosi duomenyse ę būna tik
    /// nekirčiuotose galūnėse, tad kirčiuotą („sprę́sti“) modelis ištardavo trumpai. Eglė: spresti_B, 2026-11-28.
    public var kirciuotaEMin: Float? = 5
    /// Minkšta r („rʲ“): mažiausia trukmė kadrais. „Keturiasdešimt trys“ modelis abiem r nori vos 0,26–0,29
    /// kadro (žurnalas 2026-11-29 11:43), su 2 kadrų minimumu jos skamba per trumpai ir šveplai. Eglė: 43_B.
    public var minkstosRMin: Float? = 3
    /// Visos r kietos: minkštumo ženklas po r išmetamas („rʲ“ → „r“, „rˈʲ“ → „rˈ“). Minkšta r šiame modelyje
    /// dažnai išeina švepla, be liežuvio virptelėjimo („norėjau“, „trys“, „keturiasdešimt“), kieta — su juo.
    /// Eglė: r_visur_B, 2026-12-01.
    /// Išimtis — „riu“, „rio“, „ria“ (po rʲ eina u, ʊ, o, a ar „eu“ iš „iau“): ten i yra tik minkštumas, tad
    /// be jo dingdavo ir i („neturu“, „karuomenė“). Po balsio — kieta r ir trumpa i („tuˋrʲu“ → „turɪ¹ˋu“),
    /// po priebalsio — minkšta r („ˋɡrʲuvoː“, „ˌkrʲeuɕee“). Eglė: Bandymai/riu_E_geriausia_minksta, 2026-12-01.
    /// „iau“ po balsio — kieta r ir „eu“ be i („ɡeˈrʲeuse“ → „ɡerˈeuse“): su minkšta r skambėjo „gejausias“,
    /// su i — „gerijausias“. Eglė: Bandymai/riau_A_kieta_r_eu, 2026-12-01.
    public var visosRKietos = true
    /// Tvirtapradis „áu“ („bendráuti“, „jáunas“): sakinio viduryje modelis tonu kelia u ir išeina „aũ“. Užrašas
    /// „aːʊ“ (ilga a, silpna u) — „áu“ ir u nedingsta (su „aːw“ prieš t u dingdavo: „bendrati“). Eglė: au_E, 2026-12-01.
    public var tvirtapradisAU = true
    /// „trisdešimt…“: kirčio ženklas perkeliamas už r („ˋtrisdʲeɕimt“ → „trˋisdʲeɕimt“), r ne trumpesnė nei
    /// 3 kadrai, i po jos — nei 2. Kai visos r kietos, r gaudavo 2 kadrus ir nesigirdėjo („231“).
    /// Eglė: Bandymai/trisdesimt_D_r3_i2, 2026-12-01.
    public var trisdesimtKietaR = true
    /// Atskirų žodžių (fonemomis po visų pakeitimų, be kirčio ženklų) visos r ne trumpesnės nei 3 kadrai —
    /// kitaip jos gauna 2 kadrus ir beveik nesigirdi.
    /// „Finder“ → „fainʲdʲer“ (galinė r). Eglė: Bandymai/finder_B_r3, 2026-12-01.
    /// „tikrina“ → „tʲikərɪna“ (sakinio viduryje r dingdavo). Eglė: Bandymai/tikrina_B_r3, 2026-12-02.
    public var rMinZodziuose: [[String]] = [["f", "a", "i", "n", "ʲ", "d", "ʲ", "e", "r"],
                                            ["t", "ʲ", "i", "k", "ə", "r", "ɪ", "n", "a"],
                                            // „trylika“ → „tə¹rˈiːɭɪka“ (vienas „11:13“ skambėjo „tylika“). Eglė: laikas_11_13_E, 2026-12-03.
                                            ["t", "ə", "r", "i", "ː", "ɭ", "ɪ", "k", "a"]]
    /// Kaip rMinZodziuose, bet tik žodžio pradžia: tinka visoms formoms.
    /// „grąžin-“ → „ɡə¹raːʒ…“, r ≥ 3 (r po g dingdavo). Eglė: Bandymai/grazinimu_D_kaip_greitai_r3, 2026-12-03.
    public var rMinPradziose: [[String]] = [["ɡ", "ə", "r", "a", "ː", "ʒ"]]
    /// Nekirčiuota ė žodžio gale prieš kitą žodį: modelis (ne mūsų kodas — pamatuota su įvairiu triukšmu,
    /// greičiu, be minimumų) išmoko ją trumpinti ir atverti beveik iki e, ypač po ai („Eglinskaite
    /// Prušinskienė“, „mergaite labai“). Užrašius „eeeː“ vietoj „ee“ ji uždaresnė ir pilnesnė, be kirčio.
    /// Eglė: Bandymai/vardai2_E, 2026-11-26.
    public var galineEUzdaresne = true
    /// Kirčio ženklas prieš žodžio pradžios r ir r po balsio perkeliamas už jos („ˌruːbas“ → „rˌuːbas“,
    /// „ɡeˌrai“ → „ɡerˌai“). Kai ženklas stovi
    /// prieš r, tylus uždarymas atitenka ženklui, o r iškart tampa balsiška — be liežuvio dūžio („šis ūbas“).
    /// Pamatuota 2026-11-28 (rūbas, ratas, rankos vs. raktu). Eglė: Bandymai/rk_B.
    public var kirtisPoPradziosR = true
    /// Žodžio galas „-rai“/„-rais“ po balsio su kirčiu gale: ženklas dedamas ant trumpos i, a redukuojama
    /// („vakaˌrais“ → „vakarɐˋɪs“), kitaip po `kirtisPoPradziosR` a prieš r ištįsta („vakÁrais“).
    /// Eglė: rais_D, vakarais_D_trumpa_i_a_redukuota, 2026-12-05.
    public var galineRaiKirtisAntI = true
    /// Pavienė raidė „ė“ (rašant, po raidę): „ˈeeeː“ ir 60 ms garso įėjimas bei užgesimas — kitaip ji
    /// trumpa ir staigi („kaip šikti norėdama“). Eglė: e_raide_D_pilnesne + e_raide_D_fade_60_ms, 2026-12-05.
    public var pavieneE = true
    static let pavienesEFonemos = ["ˈ", "e", "e", "e", "ː", "."]
    /// r po sprogstamojo priebalsio žodžio viduryje („inʲtʲeɡˈruotas“, „pabˈrʲeeʒee“, „aɡˌrastas“): kirčio ženklas
    /// perkeliamas už r, o tarp priebalsio ir r įterpiamas ne ilgesnis už kadrą „ə“. Tarp balsių modelis r
    /// taria su aiškiu liežuvio dūžiu (garso įdubimas 0,05 „karas“), po priebalsio beveik be jo (0,16–0,35);
    /// su „ə¹“ 0,07–0,19. Pamatuota 2026-11-29. Žodžio pradžios „gr“, „tr“ neliečiamos. Eglė: Bandymai/integruotas_F.
    public var rPoPriebalsio = true
    /// Gabalui, prasidedančiam r: modeliui prieš jį duodamas šis paslėptas žodis, o jo garsas iki r
    /// nukerpamas — r ištariama lyg sakinio viduryje. `nil` — išjungta. Po tylos modelis r taria be
    /// liežuvio dūžio („raidė“, „raktu“ → „aidė“, „aktu“), po „ši“ — stipriausiai. Eglė: Bandymai/r7_C, 2026-11-26.
    public var rPradziosPriesdelis: [String]? = ["ˋ", "ɕ", "ɪ", " "]
    /// t ir d prieš minkštą l (ɭ) netariamos minkštai: modelis tarp jų įterpdavo tylų „ʲ“ ir l
    /// išgaruodavo („atliktas“ → „atiktas“). Eglė: Bandymai/tl_D, 2026-11-26.
    public var kietaTDPriesL = true
    /// Užtildyti modelio įkvėpimus pauzėse ir gabalų kraštuose (žr. Kvepavimas.swift).
    public var salintiKvepavimus = true
    /// Tyla po gabalo, kuris baigiasi kableliu (apkarpius kraštus, modelio pauzė dingsta).
    public var pauzePoKablelio: Double = 0.12
    /// Užrašus be taško gale skaidyti ties kableliais (žr. uzrasoDalys).
    public var skaidytiUzrasusTiesKableliais = false
    /// Sustiprinti tylų galinį k, t, p (žr. Kvepavimas.sustiprinkGalinįPriebalsį).
    public var aiskusGalinisPriebalsis = true
    /// Vieno žodžio frazėje kirčiuotą a, e atvirame skiemenyje pažymėti ilgu (žr. ilgasKirciuotasBalsis).
    public var ilgintiVienoZodzioBalsi = true
    /// Per aukštai pasakytus gabalus nuleisti iki įprasto aukščio (žr. Aukstis.swift).
    public var lygintiAuksti = false
    /// Ingutės įprastas balso aukštis (Hz), pagal kurį lyginama.
    public var iprastasAukstis: Double = 180
    /// Garso stiprinimas (kartais). Modelis kalba ~6 dB tyliau nei Ona (vidutiniškai −23 dB prieš −17 dB),
    /// todėl stipriname iki Onos lygio (+6,8 dB), o viršūnes švelniai apribojame (`stiprink`).
    /// Eglė: Bandymai/garsumas_O_Ona_palyginimui, 2026-12-02.
    public var stiprinimas: Float = 2.2

    /// - Parameter modeliuKatalogas: katalogas su `lt_LT-ingute-medium.onnx`, `.onnx.data` ir `.onnx.json`.
    /// - Parameter srautu: jei kataloge yra perkirptas modelis — naudoti jį (garsas dalimis, ta pati atmintis).
    public init(modeliuKatalogas: URL, gijos: Int = 1, tarimoPataisos: Bool = true, srautu: Bool = true) throws {
        // Modelis (ONNX sesija) ir tarimas (eSpeak + kirčių žodynas) nepriklauso vienas nuo kito,
        // todėl kraunami kartu: pabudęs balsas prakalba greičiau.
        // Jei yra perkirptas modelis (planas + banga), garsą gamina tik jis — pilnos sesijos nekrauname.
        let planas = modeliuKatalogas.appendingPathComponent(Self.planoFailas)
        let banga = modeliuKatalogas.appendingPathComponent(Self.bangosFailas)
        let konfigas = modeliuKatalogas.appendingPathComponent(Self.konfigoFailas)
        let suSrautu = srautu && FileManager.default.fileExists(atPath: planas.path)
            && FileManager.default.fileExists(atPath: banga.path)
        var sintezesRez: Result<IngutesSinteze, Error>?
        var srautoRez: Result<IngutesSrautas, Error>?
        var tarimoRez: Result<LithuanianPhonemizer, Error>?
        DispatchQueue.concurrentPerform(iterations: 2) { i in
            if i == 0 {
                if suSrautu {
                    srautoRez = Result { try IngutesSrautas(planasURL: planas, bangaURL: banga, configURL: konfigas, gijos: gijos) }
                    sintezesRez = Result { try IngutesSinteze(tikKonfigas: konfigas) }
                } else {
                    sintezesRez = Result {
                        try IngutesSinteze(modelURL: modeliuKatalogas.appendingPathComponent(Self.modelioFailas),
                                           configURL: konfigas, gijos: gijos)
                    }
                }
            } else {
                tarimoRez = Result { try LithuanianPhonemizer(useOverrides: tarimoPataisos) }
            }
        }
        sinteze = try sintezesRez!.get()
        srautas = try srautoRez?.get()
        tarimas = try tarimoRez!.get()
    }

    public typealias Atsaukimas = IngutesAtsaukimas

    public struct Gabalas {
        public let fonemos: [String]
        public let sakinioGalas: Bool
        /// Garso įėjimas ir užgesimas sekundėmis (0 — be jo). Žr. `pavieneE`.
        public let svelninimas: Float

        public init(fonemos: [String], sakinioGalas: Bool, svelninimas: Float = 0) {
            self.fonemos = fonemos
            self.sakinioGalas = sakinioGalas
            self.svelninimas = svelninimas
        }
    }

    /// Tekstas (ar SSML) → gabalai, kiekvienas ne daugiau `maksID` modelio id.
    /// `maksPirmoID` riboja tik pirmą viso teksto gabalą, kad garsas prasidėtų greičiau.
    public func gabalai(_ tekstas: String, maksID: Int = 100, maksPirmoID: Int? = nil) -> [Gabalas] {
        var rez: [Gabalas] = []
        let paprastas = SSML.paprastasTekstas(tekstas, islaikytiPastraipas: tolygesnisSkaitymas)
        if pavieneE, paprastas.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "ė" {
            return [Gabalas(fonemos: Self.pavienesEFonemos, sakinioGalas: true, svelninimas: 0.06)]
        }
        for var sakinys in tarimas.phonemize(SSML.lietuviskasZenkloVardas(paprastas) ?? paprastas) {
            if ilgintiVienoZodzioBalsi { sakinys = Self.ilginkPavieniusZodzius(sakinys) }
            let dalys = skaidytiUzrasusTiesKableliais ? Self.uzrasoDalys(sakinys) : [sakinys]
            for (d, dalis) in dalys.enumerated() {
                let g = Skaidymas.gabalai(dalis, maksID: maksID, maksPirmoID: rez.isEmpty ? maksPirmoID : nil,
                                          vengtiTrumpuGabalu: tolygesnisSkaitymas)
                for (i, f) in g.enumerated() {
                    let galas = d == dalys.count - 1 && i == g.count - 1
                    rez.append(Gabalas(fonemos: galas ? Self.suTaskuGale(f) : f, sakinioGalas: galas))
                }
            }
        }
        return rez
    }

    /// Žodis, kuris skamba kaip atskira frazė: vienintelis sakinyje („Nustatymai“) arba prieš kablelį
    /// („Nustatymai, 1 pranešimas“ — taip VoiceOver skaito piktogramas). Jam ilginamas kirčiuotas a, e.
    static func ilginkPavieniusZodzius(_ fonemos: [String]) -> [String] {
        var zodziai: [[String]] = [[]]
        for f in fonemos { if f == " " { zodziai.append([]) } else { zodziai[zodziai.count - 1].append(f) } }
        let vienas = zodziai.count == 1
        let rez = zodziai.map { z in vienas || z.last == "," ? ilgasKirciuotasBalsis(z) : z }
        return Array(rez.joined(separator: [" "]))
    }

    /// Vienas žodis (VoiceOver'io užrašas „Nustatymai“): modelis jį ištaria suspaustai, ir kirčiuotas
    /// „a“ ar „e“ atvirame skiemenyje sutrumpėja, nors sakinyje skamba ilgai. Pažymime jį ilgu (aː).
    /// Eglė pasirinko ausimi (Bandymai/nustatymai_B).
    static func ilgasKirciuotasBalsis(_ fonemos: [String]) -> [String] {
        let kirciai: Set<String> = ["ˈ", "ˌ"]
        let balses: Set<String> = ["a", "e", "i", "o", "u", "ɑ", "ɐ", "ɔ", "ɛ", "ɪ", "ʊ", "æ", "ə"]
        let modifikatoriai: Set<String> = ["ʲ", "\u{0329}"]
        guard let k = fonemos.firstIndex(where: { kirciai.contains($0) }) else { return fonemos }
        var i = k + 1
        while i < fonemos.count, !balses.contains(fonemos[i]) {   // skiemens pradžios priebalsiai
            if fonemos[i] == " " { return fonemos }
            i += 1
        }
        // Tik „a“: ilgą „e“ modelis taria kaip „ė“ („dėšimt“, „kirčėvimas“, „gėras“). Eglė: vienas_zodis_B, 2026-11-30.
        guard i < fonemos.count, fonemos[i] == "a" else { return fonemos }
        let po = i + 1
        // Ne dvibalsis ir ne jau ilgas.
        guard po < fonemos.count, !balses.contains(fonemos[po]), fonemos[po] != "ː" else { return fonemos }
        // Atviras skiemuo: vienas priebalsis (su minkštumo ženklu), po jo — balsis.
        var j = po + 1
        while j < fonemos.count, modifikatoriai.contains(fonemos[j]) { j += 1 }
        guard j < fonemos.count, balses.contains(fonemos[j]) else { return fonemos }
        var rez = fonemos
        rez.insert("ː", at: po)
        return rez
    }

    /// Frazė be skyrybos ženklo gale (VoiceOver'io užrašai: „Negrybauk“) gauna tašką. Be jo modelis
    /// žodį baigia neatleidęs galinio priebalsio — „negrybauk“ skambėdavo „negrybau“. Taškas
    /// intonacijos nepakeičia (pamatuota: „Veiksmai“ ir „Veiksmai.“ krenta vienodai).
    static func suTaskuGale(_ fonemos: [String]) -> [String] {
        guard let paskutinis = fonemos.last(where: { $0 != " " }),
              ![".", "!", "?", "…", ",", ":", ";"].contains(paskutinis) else { return fonemos }
        return fonemos + ["."]
    }

    /// VoiceOver'io užrašai („Aplankas, Social Networking, 3 programos, 2 nauji elementai“)
    /// baigiasi be taško. Ilgą tokį užrašą modelis skaito vienu kvėpu ir vis aukštesniu balsu
    /// (pamatuota: mediana ~190 Hz vietoj ~177 Hz), todėl jį skaidome ties kableliais.
    /// Labai trumpos dalys („Egle,“) prijungiamos prie kitos: vienas žodis kaip atskira frazė
    /// prasideda per aukštai. Sakiniai su tašku, šauktuku ar klaustuku gale lieka sveiki.
    static func uzrasoDalys(_ fonemos: [String]) -> [[String]] {
        guard let galas = fonemos.last(where: { $0 != " " }), ![".", "!", "?", "…"].contains(galas),
              fonemos.contains(",") else { return [fonemos] }
        let minFonemu = 12
        var dalys: [[String]] = []
        var dabar: [String] = []
        for (i, f) in fonemos.enumerated() {
            if dabar.isEmpty && f == " " { continue }
            dabar.append(f)
            let kablelis = f == "," && i + 1 < fonemos.count && fonemos[i + 1] == " "
            if kablelis && dabar.filter({ $0 != " " }).count >= minFonemu {
                dalys.append(dabar)
                dabar = []
            }
        }
        if !dabar.isEmpty {
            // Per trumpą pabaigą prijungiame prie ankstesnės dalies.
            if dabar.filter({ $0 != " " }).count < minFonemu, !dalys.isEmpty {
                dalys[dalys.count - 1] += [" "] + dabar
            } else {
                dalys.append(dabar)
            }
        }
        return dalys
    }

    /// `minTrukmes` pagal modelio id.
    var minTrukmiuID: [Int64: Float] {
        var r: [Int64: Float] = [:]
        for (f, k) in minTrukmes { for id in sinteze.konfigas.phonemeIDMap[f] ?? [] { r[id] = k } }
        return r
    }

    /// Bandymams: papildomai pakeisti ribas.
    var ribuPriedas: ((_ ids: [Int64], _ ribos: inout [Float]) -> Void)?
    /// Bandymams: papildomi maksimumai (1e9 — be ribos).
    var maksPriedas: ((_ ids: [Int64], _ maks: inout [Float]) -> Void)?

    /// Žodyno (lt_ipa_pataisos) trukmių žymės: viršutinis skaitmuo po garso („e¹“) — didžiausia jo trukmė
    /// kadrais, tarpas po jo ≤ 1. Grąžina fonemas be žymių ir ribas pagal jų indeksą (2026-11-28).
    static let trukmiuZymiuSkaitmenys: [String: Float] = ["¹": 1, "²": 2, "³": 3, "⁴": 4]
    static func trukmiuZymes(_ f: [String]) -> (fonemos: [String], ribos: [Int: Float]) {
        var r: [String] = [], ribos: [Int: Float] = [:]
        r.reserveCapacity(f.count)
        for x in f {
            if let v = trukmiuZymiuSkaitmenys[x] { if !r.isEmpty { ribos[r.count - 1] = v }; continue }
            r.append(x)
        }
        return (r, ribos)
    }

    /// `trukmiuZymes` ribos → pagal modelio id indeksą (ids: ^ _ (garsas _)…, nežinomi garsai praleidžiami).
    func zymiuRibosPagalID(_ fonemos: [String], _ ribos: [Int: Float], poslinkis: Int) -> [Int: Float] {
        guard !ribos.isEmpty else { return [:] }
        var rez: [Int: Float] = [:]
        var k = poslinkis
        for (i, f) in fonemos.enumerated() {
            guard sinteze.konfigas.phonemeIDMap[f] != nil else { continue }
            if let v = ribos[i] { rez[2 + 2 * k] = v; rez[3 + 2 * k] = 1 }
            k += 1
        }
        return rez
    }

    func maksimumai(_ ids: [Int64], zymes: [Int: Float] = [:]) -> [Float]? {
        var m = dvigubosRMaksimumai(ids) ?? [Float](repeating: 1e9, count: ids.count)
        for (j, v) in zymes where j < m.count { m[j] = min(m[j], v) }
        maksPriedas?(ids, &m)
        return m.contains(where: { $0 < 1e9 }) ? m : nil
    }

    /// Kiekvieno id mažiausia trukmė kadrais (0 — be ribos).
    func trukmiuRibos(_ ids: [Int64]) -> [Float]? {
        let pagalID = minTrukmiuID
        var ribos = ids.map { pagalID[$0] ?? 0 }
        if let v = minkstosRMin {
            for j in ids.indices where j + 2 < ids.count && idSimboliai[ids[j]] == "r" && idSimboliai[ids[j + 2]] == "ʲ" {
                ribos[j] = max(ribos[j], v)
            }
        }
        if let v = kirciuotaEMin {
            var kirtis = false
            for j in ids.indices {
                let x = idSimboliai[ids[j]] ?? "?"
                if x == "ˈ" || x == "ˌ" || x == "ˋ" { kirtis = true; continue }
                if x == " " { kirtis = false; continue }
                guard Kvepavimas.balses.contains(x) else { continue }
                if kirtis, x == "e", j + 2 < ids.count, idSimboliai[ids[j + 2]] == "ɑ" {
                    ribos[j] = max(ribos[j], v); ribos[j + 2] = max(ribos[j + 2], v)
                }
                kirtis = false
            }
        }
        if let v = kirciuotaTrumpaMin {
            let k = sinteze.konfigas
            var simb: [String] = []
            simb.reserveCapacity(ids.count)
            for id in ids { simb.append(idSimboliai[id] ?? "?") }
            let balses = Kvepavimas.balses, kirciai: Set<String> = ["ˈ", "ˌ", "ˋ"]
            func kitas(_ j: Int) -> Int? { var m = j + 1; while m < simb.count && simb[m] == "_" { m += 1 }; return m < simb.count ? m : nil }
            var kirtis = false
            for j in simb.indices {
                let x = simb[j]
                if kirciai.contains(x) { kirtis = true; continue }
                if x == " " { kirtis = false; continue }
                guard balses.contains(x) else { continue }
                defer { kirtis = false }
                guard kirtis, let n = kitas(j) else { continue }
                if simb[n] == "ː" || balses.contains(simb[n]) { continue }   // ilga ar dvibalsis
                if kirciuotaTrumpaTikGale {
                    guard [" ", "$", ".", ",", "?", "!", ":", ";"].contains(simb[n]) else { continue }
                }
                ribos[j] = max(ribos[j], v)
                _ = k
            }
        }
        if trisdesimtKietaR {
            // „ t _ r _ ˋ _ i _ s _ d“: r ≥ 3, i ≥ 2
            let kirciai: Set<String> = ["ˈ", "ˌ", "ˋ"]
            for j in ids.indices where j >= 2 && idSimboliai[ids[j]] == "r" && idSimboliai[ids[j - 2]] == "t" {
                let pries = j >= 4 ? idSimboliai[ids[j - 4]] ?? "?" : " "
                guard pries == " " || pries == "^" else { continue }
                var k = j + 2
                if k < ids.count, kirciai.contains(idSimboliai[ids[k]] ?? "") { k += 2 }
                guard k + 4 < ids.count, idSimboliai[ids[k]] == "i", idSimboliai[ids[k + 2]] == "s",
                      idSimboliai[ids[k + 4]] == "d" else { continue }
                ribos[j] = max(ribos[j], 3)
                ribos[k] = max(ribos[k], 2)
            }
        }
        if !rMinZodziuose.isEmpty || !rMinPradziose.isEmpty {
            // Garsai be „_“ ir kirčio ženklų, su jų indeksais ids sąraše.
            let praleisti: Set<String> = ["_", "ˈ", "ˌ", "ˋ"]
            var g: [(j: Int, x: String)] = []
            for j in ids.indices { let x = idSimboliai[ids[j]] ?? "?"; if !praleisti.contains(x) { g.append((j, x)) } }
            let ribosZenklai: Set<String> = ["^", "$", " ", ".", ",", "!", "?", ":", ";"]
            for zodis in rMinZodziuose where !zodis.isEmpty && zodis.count <= g.count {
                for p in 0...(g.count - zodis.count) {
                    guard p == 0 || ribosZenklai.contains(g[p - 1].x) else { continue }
                    let galas = p + zodis.count
                    guard galas == g.count || ribosZenklai.contains(g[galas].x) else { continue }
                    guard zip(zodis, g[p..<galas]).allSatisfy({ $0 == $1.x }) else { continue }
                    for q in p..<galas where g[q].x == "r" { ribos[g[q].j] = max(ribos[g[q].j], 3) }
                }
            }
            for pradzia in rMinPradziose where !pradzia.isEmpty && pradzia.count <= g.count {
                for p in 0...(g.count - pradzia.count) {
                    guard p == 0 || ribosZenklai.contains(g[p - 1].x) else { continue }
                    let galas = p + pradzia.count
                    guard zip(pradzia, g[p..<galas]).allSatisfy({ $0 == $1.x }) else { continue }
                    for q in p..<galas where g[q].x == "r" { ribos[g[q].j] = max(ribos[g[q].j], 3) }
                }
            }
        }
        ribuPriedas?(ids, &ribos)
        return ribos.contains(where: { $0 > 0 }) ? ribos : nil
    }

    /// Didžiausios trukmės dvigubai r („r _ r“): pirmajai ir tarpui po jos.
    func dvigubosRMaksimumai(_ ids: [Int64]) -> [Float]? {
        guard dvigubosRPirmoji != nil || dvigubosRTarpas != nil || dvigubosRAntroji != nil else { return nil }
        let k = sinteze.konfigas
        let rID = Set(k.phonemeIDMap["r"] ?? [])
        let tarpas = Set(k.phonemeIDMap["_"] ?? [])
        var m = [Float](repeating: 1e9, count: ids.count)
        var yra = false
        for j in 0..<max(0, ids.count - 2) where rID.contains(ids[j]) && tarpas.contains(ids[j + 1]) && rID.contains(ids[j + 2]) {
            if let v = dvigubosRPirmoji { m[j] = v }
            if let v = dvigubosRTarpas { m[j + 1] = v }
            if let v = dvigubosRAntroji { m[j + 2] = v }
            yra = true
        }
        return yra ? m : nil
    }

    /// Žr. `kirtisPoPradziosR`.
    /// Žr. `galineRaiKirtisAntI`.
    static func galineRaiKirtisAntI(_ f: [String]) -> [String] {
        let balsiai: Set<String> = ["a", "e", "i", "o", "u", "ɪ", "ʊ", "ɑ", "æ", "ː"]
        let ribos: Set<String> = [" ", "^", "$", ".", ",", "!", "?", ":", ";", "-"]
        var r = f
        var i = 1
        while i + 3 < r.count {
            if r[i] == "ˌ", balsiai.contains(r[i - 1]), r[i + 1] == "r", r[i + 2] == "a", r[i + 3] == "i" {
                var j = i + 4
                if j < r.count, r[j] == "s" { j += 1 }
                if j == r.count || ribos.contains(r[j]) {
                    r.replaceSubrange(i...(i + 3), with: ["r", "ɐ", "ˋ", "ɪ"])
                }
            }
            i += 1
        }
        return r
    }

    static func kirtisPoPradziosR(_ f: [String]) -> [String] {
        let kirciai: Set<String> = ["ˈ", "ˌ", "ˋ"]
        var r = f
        var i = 0
        while i + 1 < r.count {
            if let j = nekeistinoZodzioGalas(r, i) ?? nekeistinoZodzioGalas(r, i, kirtisPriesRPradziose) { i = j; continue }
            // Žodžio pradžioje ir po balsio — bet kuri r. Minkšta r po balsio („noːˈrʲeejau“ → „noːrˈʲeejau“):
            // kitaip r šveplė (Eglė: re_F, 2026-12-01); kieta r po balsio („ɡeˌrai“, „iːˋra“, „paˌraɕee“):
            // kitaip r dingsta (Eglė: kirtis_r_B_niekada_pries_r, 2026-12-02).
            let pries = i > 0 ? r[i - 1] : " "
            let pradzia = i == 0 || pries == " "
            let poBalsio = Kvepavimas.balses.contains(pries) || pries == "ː"
            if kirciai.contains(r[i]), r[i + 1] == "r", pradzia || poBalsio {
                r.swapAt(i, i + 1)
                i += 2
                continue
            }
            i += 1
        }
        return r
    }

    /// Žr. `tvirtapradisAU`: „ˈ“ + skiemens pradžios priebalsiai + „au“ → „aːʊ“.
    /// Žodžių pradžios, kur „áu“ paliekamas paprastas: „sáulė“ su „aːʊ“ vienas žodis skambėjo „salė“.
    /// Eglė: Bandymai/saule_B_paprastas_au, 2026-12-02.
    static let paprastasAUZodziai: [[String]] = [["ˈ", "s", "a", "u", "ɭ", "e", "e"]]

    static func tvirtapradisAU(_ f: [String]) -> [String] {
        let kirciai: Set<String> = ["ˈ", "ˌ", "ˋ"]
        var r = f
        var i = 0
        while i < r.count {
            guard r[i] == "ˈ" else { i += 1; continue }
            let pradzia = i == 0 || [" ", "^"].contains(r[i - 1])
            if pradzia, let z = paprastasAUZodziai.first(where: { z in
                i + z.count <= r.count && Array(r[i..<(i + z.count)]) == z }) {
                i += z.count; continue
            }
            var j = i + 1
            while j < r.count, !Kvepavimas.balses.contains(r[j]), r[j] != " ", !kirciai.contains(r[j]) { j += 1 }
            if j + 1 < r.count, r[j] == "a", r[j + 1] == "u" {
                r.replaceSubrange(j...(j + 1), with: ["a", "ː", "ʊ"])
            }
            i = j + 1
        }
        return r
    }

    /// Žr. `trisdesimtKietaR`.
    static func trisdesimtKietaR(_ f: [String]) -> [String] {
        let kirciai: Set<String> = ["ˈ", "ˌ", "ˋ"]
        var r: [String] = []
        r.reserveCapacity(f.count)
        var i = 0
        while i < f.count {
            let pradzia = i == 0 || f[i - 1] == " "
            let k = kirciai.contains(f[i]) ? i + 1 : i
            if pradzia, k + 4 < f.count, f[k] == "t", f[k + 1] == "r", f[k + 2] == "i", f[k + 3] == "s", f[k + 4] == "d" {
                r += ["t", "r"]
                if k > i { r.append(f[i]) }
                i = k + 2
                continue
            }
            r.append(f[i])
            i += 1
        }
        return r
    }

    /// Žodžiai, kuriuose r lieka minkšta, nors `visosRKietos` (garsai kaip po tarimo, su kirčiais).
    /// Rità: su kieta r modelis jos beveik netardavo. Eglė: Bandymai/rita_D_kaip_parasius_minksta_r, 2026-12-02.
    static let minkstaRZodziai: [[String]] = [["r", "ʲ", "ɪ", "ˋ", "t", "a"]]

    /// Žodžių pradžios, kurių r nei kietinama, nei kirtis nuo jos nekeliamas (visas žodis paliekamas kaip po tarimo).
    /// Orestas: su kieta r ir kirčiu už r e skambėjo „pusiau ė“. Eglė: Bandymai/orestai_C_minksta_r, 2026-12-03.
    static let nekeistiRPradziose: [[String]] = [["o", "ː", "ˋ", "r", "ʲ", "e", "s", "t"], ["o", "ː", "r", "ʲ", "e", "s", "ˋ", "t"]]

    /// Žodžių pradžios (jau po `visosRKietos`), kur kirtis lieka prieš kietą r — `kirtisPoPradziosR` jų neliečia.
    /// nereĩkia: su kirčiu už r r skambėjo kaip v. Eglė: Bandymai/nereikia_B_kaip_anksciau, 2026-12-03.
    static let kirtisPriesRPradziose: [[String]] = [["n", "ʲ", "e", "ˌ", "r", "e", "ɪ", "k"], ["ˌ", "r", "a", "ɡ", "a", "n", "o", "ː", "m"]]

    /// Jei nuo `i` (žodžio pradžios) prasideda žodis iš `sarasas` — to žodžio pabaigos indeksas.
    static func nekeistinoZodzioGalas(_ f: [String], _ i: Int, _ sarasas: [[String]] = nekeistiRPradziose) -> Int? {
        let ribos: Set<String> = [" ", "^", "$", ".", ",", "!", "?", ":", ";", "-"]
        guard i == 0 || ribos.contains(f[i - 1]),
              sarasas.contains(where: { z in i + z.count <= f.count && Array(f[i..<(i + z.count)]) == z })
        else { return nil }
        var j = i
        while j < f.count, !ribos.contains(f[j]) { j += 1 }
        return j
    }

    /// Žr. `visosRKietos`.
    static func visosRKietos(_ f: [String]) -> [String] {
        let kirciai: Set<String> = ["ˈ", "ˌ", "ˋ"], galiniai: Set<String> = ["u", "ʊ", "o", "a"]
        let ribos: Set<String> = [" ", "^", "$", ".", ",", "!", "?", ":", ";", "-"]
        var r: [String] = []
        r.reserveCapacity(f.count + 4)
        var i = 0
        while i < f.count {
            if let j = nekeistinoZodzioGalas(f, i) { r += f[i..<j]; i = j; continue }
            if f[i] == "r", ribos.contains(r.last ?? " "),
               let z = minkstaRZodziai.first(where: { z in
                   i + z.count <= f.count && Array(f[i..<(i + z.count)]) == z
                       && (i + z.count == f.count || ribos.contains(f[i + z.count])) }) {
                r += z; i += z.count; continue
            }
            guard f[i] == "r" else { r.append(f[i]); i += 1; continue }
            var k = i + 1
            var zenklas: String? = nil
            if k < f.count, kirciai.contains(f[k]) { zenklas = f[k]; k += 1 }
            guard k < f.count, f[k] == "ʲ" else { r.append(f[i]); i += 1; continue }
            let n = k + 1 < f.count ? f[k + 1] : ""
            let eu = n == "e" && k + 2 < f.count && f[k + 2] == "u"
            if galiniai.contains(n) || eu {
                // kirčio ženklas prieš r → už r
                if zenklas == nil, let l = r.last, kirciai.contains(l) { zenklas = r.removeLast() }
                let pries = r.last(where: { !kirciai.contains($0) }) ?? " "
                let poBalsio = Kvepavimas.balses.contains(pries) || pries == "ː"
                let z = zenklas.map { [$0] } ?? []
                if poBalsio { r += eu ? ["r"] + z : ["r", "ɪ", "¹"] + z } else { r += ["r"] + z + ["ʲ"] }
            } else {
                r.append("r")
                if let zenklas { r.append(zenklas) }
            }
            i = k + 1
        }
        return r
    }

    /// Žr. `rPoPriebalsio`: „eɡˈruo“ → „eɡə¹rˈuo“, „abˈrʲee“ → „abə¹rʲˈee“.
    static func rPoPriebalsio(_ f: [String]) -> [String] {
        let kirciai: Set<String> = ["ˈ", "ˌ", "ˋ"], sprogstamieji: Set<String> = ["ɡ", "k", "p", "t", "b", "d", "f"]
        var r: [String] = []
        r.reserveCapacity(f.count + 8)
        var i = 0
        while i < f.count {
            // r[c] — priebalsis, po jo gal ʲ, gal kirčio ženklas, tada r
            if sprogstamieji.contains(f[i]) {
                var j = i + 1
                if j < f.count, f[j] == "ʲ" { j += 1 }
                let zenklas = j < f.count && kirciai.contains(f[j]) ? f[j] : nil
                let rv = zenklas == nil ? j : j + 1
                let pries = i > 0 ? f[i - 1] : " "
                if rv < f.count, f[rv] == "r", pries != " ", pries != "^", !kirciai.contains(pries) {
                    r += f[i..<j]
                    r += ["ə", "¹", "r"]
                    var k = rv + 1
                    if k < f.count, f[k] == "ʲ" { r.append("ʲ"); k += 1 }
                    if let zenklas { r.append(zenklas) }
                    i = k
                    continue
                }
            }
            r.append(f[i])
            i += 1
        }
        return r
    }

    /// Žr. `galineEUzdaresne`: „…tʲee “ → „…tʲeeeː “, jei paskutinis skiemuo be kirčio.
    static func galineEUzdaresne(_ f: [String]) -> [String] {
        let kirciai: Set<String> = ["ˈ", "ˌ", "ˋ"]
        var r = f
        var i = r.count - 3
        while i >= 1 {
            if r[i] == "e", r[i + 1] == "e", r[i + 2] == " ", r[i - 1] != "e" {
                var j = i - 1
                var kirciuotas = false
                while j >= 0, r[j] != " ", !Kvepavimas.balses.contains(r[j]) {
                    if kirciai.contains(r[j]) { kirciuotas = true; break }
                    j -= 1
                }
                if !kirciuotas { r.insert(contentsOf: ["e", "ː"], at: i + 2) }
            }
            i -= 1
        }
        return r
    }

    /// Žr. `rZodzioPradzioje`.
    static func rZodzioPradzioje(_ f: [String]) -> [String] {
        let kirciai: Set<String> = ["ˈ", "ˌ", "ˋ"]
        let zenklai: Set<String> = ["ˈ", "ˌ", "ˋ", "ː", "\u{0329}"]
        var r: [String] = []
        r.reserveCapacity(f.count + 4)
        for (i, x) in f.enumerated() {
            if x == "r" {
                var p = i - 1
                if p >= 0, kirciai.contains(f[p]) { p -= 1 }
                if p < 0 {
                    r.insert(" ", at: 0)
                } else if f[p] == " " {
                    var q = p - 1
                    while q >= 0, zenklai.contains(f[q]) { q -= 1 }
                    if q >= 0, Kvepavimas.balses.contains(f[q]) { r.append("r") }
                }
            }
            r.append(x)
        }
        return r
    }

    /// „tʲɭ“, „dʲɭ“ (ir su kirčio ženklu prieš ɭ) → „tɭ“, „dɭ“.
    static func kietaTDPriesL(_ f: [String]) -> [String] {
        var r: [String] = []
        r.reserveCapacity(f.count)
        for (i, x) in f.enumerated() {
            if x == "ʲ", let p = r.last, p == "t" || p == "d" {
                var j = i + 1
                while j < f.count, ["ˈ", "ˌ", "ˋ"].contains(f[j]) { j += 1 }
                if j < f.count, f[j] == "ɭ" { continue }
            }
            r.append(x)
        }
        return r
    }

    /// Srautinis modelis (planas + banga), jei kataloge yra jo failai (Scripts/skaidyk_modeli.py).
    public private(set) var srautas: IngutesSrautas?
    /// Pirmo gabalėlio ilgis z kadrais (1 kadras ≈ 11,6 ms garso modelio greičiu).
    public var srautoPirmas = 40
    /// Atsarga z kadrais iš abiejų gabalėlio pusių: su 16 garsas tapatus visam (pamatuota SNR > 120 dB).
    public var srautoAtsarga = 16

    /// Vieno gabalo trukmių įrašas privačiam žurnalui (2026-11-27): kiekvienam modelio id —
    /// simbolis, „žalia“ modelio trukmė (kadrais, prieš ribas), mūsų minimumas ir galutinė trukmė.
    public struct TrukmiuIrasas {
        public let simboliai: [String]
        public let zalios: [Float]
        public let minimumai: [Float]
        public let galutines: [Float]
        public let greitis: Float
        public let modelioGreitis: Float
        public let priesdelioGarsu: Int
        public let sakinioGalas: Bool
    }
    /// Jei nustatytas — kviečiamas kiekvienam srautu sugeneruotam gabalui (tik privačiai versijai).
    public var trukmiuStebetojas: ((TrukmiuIrasas) -> Void)?
    private lazy var idSimboliai: [Int64: String] = {
        var r: [Int64: String] = [:]
        for (f, ids) in sinteze.konfigas.phonemeIDMap { for i in ids where r[i] == nil || f.count < r[i]!.count { r[i] = f } }
        return r
    }()

    /// Jei > 0 — gabalas kuriamas grupėmis po tiek žodžių (Eglė, 2026-12-04, „grupes_F“):
    /// kiekviena grupė modeliui duodama su vienu sekančiu žodžiu (kad intonacija nenusileistų
    /// kaip sakinio gale), o to žodžio garsas nukerpamas — jis ištariamas kitoje grupėje.
    /// Taip vieno žodžio pataisa mažiau keičia tolimesnių žodžių tarimą.
    public var grupemisPoZodzius = 3
    /// Tyla sekundėmis po nukirptos grupės, kad kita grupė neužliptų ant jos.
    public var tarpasTarpGrupiu = 0.0
    /// Tas pats, kai grupės paskutinis žodis baigiasi „s“ (Eglė, 2026-12-04: 35 ms).
    public var tarpasPoS = 0.035
    /// Tas pats, kai grupės paskutinis žodis baigiasi trumpa „u“ (ne „uː“).
    public var tarpasPoTrumposU = 0.035
    /// Grupės garso galo nuolydis sekundėmis ties kirpimu (kad nebūtų „trakšt“), ir pradžios nuolydis kitai grupei.
    public var kirpimoNuolydis = 0.01
    public var grupesPradziosNuolydis = 0.003
    /// Kiek tarpo tarp žodžių (0…1) palikti grupei prieš kirpimą; 1 — visą tarpą ir po jo einantį „_“.
    public var kirptiTarpoDalis: Float = 0.5
    /// Kiek sekančių žodžių duoti modeliui kaip kontekstą (jie nukerpami).
    public var zvilgsnioZodziai = 1
    /// Jei po grupės liktų tiek ar mažiau žodžių — jie prijungiami prie šios grupės (0 — niekada).
    public var prijungtiLikuti = 2
    /// Ar nukirpti tylią kitos grupės pradžią (atsargiai: gali nukąsti minkštą pradžią, pvz. „j“).
    public var apkirptiGrupesPradzia = false
    /// Jei > 0 — du greta esantys žodžiai, kurių kiekvienas turi ne daugiau tiek garsų,
    /// niekada neatskiriami į skirtingas grupes (Eglė, 2026-12-04: „su ja“).
    public var trumpuZodziuIlgis = 3

    /// Kaip `garsas`, bet ilgesnį gabalą atiduoda dalimis: pirmą — vos pagaminus jo bangą.
    public func garsasSrautu(_ g: Gabalas, greitis: Float = 1, tonas: Float = 1, atsaukimas: Atsaukimas? = nil,
                             dalis: ([Float]) -> Void) throws {
        if g.svelninimas > 0 {
            let be = Gabalas(fonemos: g.fonemos, sakinioGalas: g.sakinioGalas)
            var y: [Float] = []
            try garsasSrautu(be, greitis: greitis, tonas: tonas, atsaukimas: atsaukimas) { y += $0 }
            dalis(Self.svelnink(y, sekundes: g.svelninimas, sampleRate: sampleRate))
            return
        }
        guard srautas != nil else { dalis(try garsasVisas(g, greitis: greitis, tonas: tonas, atsaukimas: atsaukimas)); return }
        let n = grupemisPoZodzius
        var zodziai: [[String]] = [[]]
        for x in g.fonemos { if x == " " { zodziai.append([]) } else { zodziai[zodziai.count - 1].append(x) } }
        zodziai.removeAll { $0.isEmpty }
        guard n > 0, zodziai.count > n + 1 else {
            try srautuVienas(g, greitis: greitis, tonas: tonas, atsaukimas: atsaukimas, konteksto: 0, dalis: dalis)
            return
        }
        let skyrybos: Set<String> = [".", ",", "!", "?", ":", ";"]
        let slenkstis: Float = 0.02, atsarga = sampleRate / 200
        var i = 0
        while i < zodziai.count {
            var ilgis = n
            if trumpuZodziuIlgis > 0 {
                let zymes: Set<String> = ["ˈ", "ˌ", "ˋ", "ː", "ʲ", "¹", ".", ",", "!", "?", ":", ";"]
                func trumpas(_ z: [String]) -> Bool { z.filter { !zymes.contains($0) }.count <= trumpuZodziuIlgis }
                while i + ilgis < zodziai.count, trumpas(zodziai[i + ilgis - 1]), trumpas(zodziai[i + ilgis]),
                      !skyrybos.contains(zodziai[i + ilgis - 1].last ?? "") { ilgis += 1 }
            }
            if zodziai.count - (i + ilgis) <= prijungtiLikuti { ilgis = zodziai.count - i }
            let grupe = Array(zodziai[i..<min(i + ilgis, zodziai.count)]); i += ilgis
            let paskutine = i >= zodziai.count
            var x = Array(grupe.joined(separator: [" "]))
            var konteksto = 0
            if !paskutine && !skyrybos.contains(x.last ?? "") {
                for z in zodziai[i..<min(i + max(1, zvilgsnioZodziai), zodziai.count)] {
                    x += [" "] + z; konteksto += 1
                    if skyrybos.contains(z.last ?? "") { break }
                }
            }
            let zvilgsnis = konteksto > 0
            let gg = Gabalas(fonemos: x, sakinioGalas: paskutine && g.sakinioGalas)
            var y: [Float] = []
            try srautuVienas(gg, greitis: greitis, tonas: tonas, atsaukimas: atsaukimas,
                             konteksto: konteksto) { y += $0 }
            if zvilgsnis {
                let k = min(y.count, Int(Double(sampleRate) * kirpimoNuolydis))
                for j in 0..<k { y[y.count - k + j] *= Float(k - j) / Float(k) }
            }
            if apkirptiGrupesPradzia, let a = y.firstIndex(where: { abs($0) > slenkstis }) { y.removeFirst(max(0, a - atsarga)) }
            if i > grupe.count {
                let k = min(y.count, Int(Double(sampleRate) * grupesPradziosNuolydis))
                for j in 0..<k { y[j] *= Float(j) / Float(k) }
            }
            if zvilgsnis {
                let galas = grupe.last?.last(where: { !["ˈ", "ˌ", "ˋ", "¹", ".", ",", "!", "?", ":", ";"].contains($0) })
                let tarpas = galas == "s" ? tarpasPoS : (galas == "u" || galas == "ʊ") ? tarpasPoTrumposU : tarpasTarpGrupiu
                y += repeatElement(0, count: Int(Double(sampleRate) * tarpas))
            }
            if !y.isEmpty { dalis(y) }
        }
    }

    /// Vienas modelio iškvietimas. Paskutiniai `konteksto` žodžiai yra tik kontekstas: banga
    /// gaminama tik iki tarpo prieš jį (kadrų tikslumu), o pauzės gale nėra.
    private func srautuVienas(_ g: Gabalas, greitis: Float, tonas: Float, atsaukimas: Atsaukimas?,
                              konteksto: Int, dalis: ([Float]) -> Void) throws {
        let zvilgsnis = konteksto > 0
        guard let srautas else { return }
        let greitis = greitis.isFinite ? min(max(greitis, 0.4), 3) : 1
        let modelioGreitis = min(greitis, maksModelioGreitis)
        var fonemos = visosRKietos ? Self.visosRKietos(g.fonemos) : g.fonemos
        if tvirtapradisAU { fonemos = Self.tvirtapradisAU(fonemos) }
        if trisdesimtKietaR { fonemos = Self.trisdesimtKietaR(fonemos) }
        if kietaTDPriesL { fonemos = Self.kietaTDPriesL(fonemos) }
        if rZodzioPradzioje { fonemos = Self.rZodzioPradzioje(fonemos) }
        if galineEUzdaresne { fonemos = Self.galineEUzdaresne(fonemos) }
        if galineRaiKirtisAntI { fonemos = Self.galineRaiKirtisAntI(fonemos) }
        if kirtisPoPradziosR { fonemos = Self.kirtisPoPradziosR(fonemos) }
        if rPoPriebalsio { fonemos = Self.rPoPriebalsio(fonemos) }
        let zym = Self.trukmiuZymes(fonemos)
        fonemos = zym.fonemos
        let kirciai: Set<String> = ["ˈ", "ˌ", "ˋ"]
        let pirmasGarsas = fonemos.first(where: { !kirciai.contains($0) && $0 != " " })
        let priesdelis = pirmasGarsas == "r" ? (rPradziosPriesdelis ?? []) : []
        let ids = sinteze.konfigas.ids(priesdelis + fonemos)
        let zymes = zymiuRibosPagalID(fonemos, zym.ribos,
                                      poslinkis: priesdelis.filter { sinteze.konfigas.phonemeIDMap[$0] != nil }.count)
        let p = try srautas.planas(
            ids: ids, noiseScale: triuksmas, lengthScale: sinteze.konfigas.lengthScale / modelioGreitis,
            noiseW: trukmiuTriuksmas ?? (tolygesnisSkaitymas ? 0.45 : nil),
            minTrukmes: trukmiuRibos(ids), maxTrukmes: maksimumai(ids, zymes: zymes), atsaukimas: atsaukimas,
            suZaliomis: trukmiuStebetojas != nil)
        guard p.kadrai > 0 else { return }
        if let stebetojas = trukmiuStebetojas {
            stebetojas(TrukmiuIrasas(
                simboliai: ids.map { idSimboliai[$0] ?? "?" }, zalios: p.zalios,
                minimumai: trukmiuRibos(ids) ?? [], galutines: p.trukmes, greitis: greitis,
                modelioGreitis: modelioGreitis, priesdelioGarsu: priesdelis.count, sakinioGalas: g.sakinioGalas))
        }
        var nuo = 0
        if !priesdelis.isEmpty, p.trukmes.count == ids.count {
            nuo = min(p.kadrai, Int(p.trukmes[..<(2 + 2 * priesdelis.count)].reduce(0, +)))
        }
        var pab = p.kadrai
        let tarpai = ids.indices.filter { idSimboliai[ids[$0]] == " " }
        if zvilgsnis, p.trukmes.count == ids.count, tarpai.count >= konteksto {
            let tarpas = tarpai[tarpai.count - konteksto]
            var riba = p.trukmes[..<tarpas].reduce(0, +) + p.trukmes[tarpas] * min(kirptiTarpoDalis, 1)
            if kirptiTarpoDalis >= 1, tarpas + 1 < p.trukmes.count { riba += p.trukmes[tarpas + 1] }
            pab = min(p.kadrai, max(nuo + 1, Int(riba.rounded())))
            let ft = fonemos.indices.filter { fonemos[$0] == " " }
            if ft.count >= konteksto { fonemos = Array(fonemos[..<ft[ft.count - konteksto]]) }
        }
        let dalys: [Range<Int>] = pab - nuo > 2 * srautoPirmas
            ? [nuo..<(nuo + srautoPirmas), (nuo + srautoPirmas)..<pab] : [nuo..<pab]
        let greitinti = greitis > modelioGreitis
        var sukaupta: [Float] = []     // apdorotas garsas prieš greitį (WSOLA eina per visą ištisai)
        var atiduota = 0
        let palikti = sampleRate / 10  // paskutinių 100 ms WSOLA dar gali pakeisti — juos atiduodame su kita dalimi
        for (i, d) in dalys.enumerated() {
            let a0 = max(0, d.lowerBound - srautoAtsarga), a1 = min(p.kadrai, d.upperBound + srautoAtsarga)
            let w = try srautas.banga(z: p.z, kanalai: p.kanalai, kadrai: p.kadrai, nuo: a0, iki: a1, atsaukimas: atsaukimas)
            let k0 = (d.lowerBound - a0) * srautas.pavyzdziuKadrui
            var y = Array(w[min(k0, w.count)..<min(w.count, k0 + d.count * srautas.pavyzdziuKadrui)])
            if i == 0 && !priesdelis.isEmpty {
                let nuolydis = min(88, y.count)
                for j in 0..<nuolydis { y[j] *= Float(j) / Float(nuolydis) }
            }
            let galas = i == dalys.count - 1
            let apdorota = apdorok(y, g, fonemos: fonemos, modelioGreitis: modelioGreitis, tonas: tonas,
                                   pradzia: i == 0, galas: galas)
            var isvestis: [Float]
            if greitinti {
                sukaupta += apdorota
                let visa = sutrumpinkGarsa(sukaupta, greitis: Double(greitis / modelioGreitis))
                let iki = galas ? visa.count : max(atiduota, visa.count - palikti)
                isvestis = Array(visa[min(atiduota, iki)..<iki])
                atiduota = iki
            } else {
                isvestis = apdorota
            }
            Self.stiprink(&isvestis, stiprinimas)
            if galas && !zvilgsnis { isvestis.append(contentsOf: repeatElement(0, count: pauzesIlgis(g, greitis: greitis))) }
            dalis(isvestis)
        }
    }

    /// Tiesinis įėjimas ir kvadratinis užgesimas (Bandymai/e_raide_D_fade_60_ms).
    static func svelnink(_ y: [Float], sekundes: Float, sampleRate: Int) -> [Float] {
        var z = y
        let n = Int(Float(sampleRate) * sekundes)
        guard n > 0 else { return z }
        for i in 0..<min(n, z.count) { z[i] *= Float(i) / Float(n) }
        for i in 0..<min(n, z.count) { let w = Float(i) / Float(n); z[z.count - 1 - i] *= w * w }
        return z
    }

    /// Vieno gabalo garsas (float32, mono, `sampleRate`) su tyla gale.
    /// - Parameter tonas: balso aukštis (1 — įprastas; VoiceOver'io aukščio slankiklis), 0,7–1,4.
    public func garsas(_ g: Gabalas, greitis: Float = 1, tonas: Float = 1, atsaukimas: Atsaukimas? = nil) throws -> [Float] {
        guard srautas != nil || g.svelninimas > 0 else { return try garsasVisas(g, greitis: greitis, tonas: tonas, atsaukimas: atsaukimas) }
        var y: [Float] = []
        try garsasSrautu(g, greitis: greitis, tonas: tonas, atsaukimas: atsaukimas) { y += $0 }
        return y
    }

    /// Senasis kelias: visas modelis viena sesija (kai perkirpto modelio nėra).
    func garsasVisas(_ g: Gabalas, greitis: Float, tonas: Float, atsaukimas: Atsaukimas?) throws -> [Float] {
        let greitis = greitis.isFinite ? min(max(greitis, 0.4), 3) : 1
        // Ribojame modelio tempą, o likusį pagreitinimą pritaikome sugeneruotam garsui.
        let modelioGreitis = min(greitis, maksModelioGreitis)
        var fonemos = visosRKietos ? Self.visosRKietos(g.fonemos) : g.fonemos
        if tvirtapradisAU { fonemos = Self.tvirtapradisAU(fonemos) }
        if trisdesimtKietaR { fonemos = Self.trisdesimtKietaR(fonemos) }
        if kietaTDPriesL { fonemos = Self.kietaTDPriesL(fonemos) }
        if rZodzioPradzioje { fonemos = Self.rZodzioPradzioje(fonemos) }
        if galineEUzdaresne { fonemos = Self.galineEUzdaresne(fonemos) }
        if galineRaiKirtisAntI { fonemos = Self.galineRaiKirtisAntI(fonemos) }
        if kirtisPoPradziosR { fonemos = Self.kirtisPoPradziosR(fonemos) }
        if rPoPriebalsio { fonemos = Self.rPoPriebalsio(fonemos) }
        fonemos = Self.trukmiuZymes(fonemos).fonemos
        let kirciai: Set<String> = ["ˈ", "ˌ", "ˋ"]
        let pirmasGarsas = fonemos.first(where: { !kirciai.contains($0) && $0 != " " })
        let priesdelis = pirmasGarsas == "r" ? (rPradziosPriesdelis ?? []) : []
        let ids = sinteze.konfigas.ids(priesdelis + fonemos)
        let ribos = trukmiuRibos(ids)
        let maks = dvigubosRMaksimumai(ids)
        var (y, trukmes) = try sinteze.sintezuokSuTrukmemis(
            ids: ids,
            noiseScale: triuksmas,
            lengthScale: sinteze.konfigas.lengthScale / modelioGreitis,
            noiseW: trukmiuTriuksmas ?? (tolygesnisSkaitymas ? 0.45 : nil),
            atsaukimas: atsaukimas,
            minTrukmes: ribos,
            maxTrukmes: maks,
            reikiaTrukmiu: !priesdelis.isEmpty)
        if !priesdelis.isEmpty, trukmes.count == ids.count {
            // ids: ^ _ (garsas _)… — pirmas tikras gabalo garsas yra 2 + 2·priešdėlio ilgis.
            let iki = 2 + 2 * priesdelis.count
            let kirpti = min(y.count, Int(trukmes[..<iki].reduce(0, +)) * 256)
            y.removeFirst(kirpti)
            let nuolydis = min(88, y.count)
            for i in 0..<nuolydis { y[i] *= Float(i) / Float(nuolydis) }
        }
        return pabaik(apdorok(y, g, fonemos: fonemos, modelioGreitis: modelioGreitis, tonas: tonas,
                              pradzia: true, galas: true), g, greitis: greitis, modelioGreitis: modelioGreitis)
    }

    /// Greitis (WSOLA) ir pauzė gale.
    func pabaik(_ y0: [Float], _ g: Gabalas, greitis: Float, modelioGreitis: Float) -> [Float] {
        var y = greitis > modelioGreitis ? sutrumpinkGarsa(y0, greitis: Double(greitis / modelioGreitis)) : y0
        Self.stiprink(&y, stiprinimas)
        y.append(contentsOf: repeatElement(0, count: pauzesIlgis(g, greitis: greitis)))
        return y
    }

    /// Padaugina iš `kartai`; virš 0,8 viršūnės švelniai suspaudžiamos (tanh), kad neviršytų 1.
    /// Be būsenos — kiekvienas pavyzdys atskirai, tad tinka ir srautui.
    static func stiprink(_ y: inout [Float], _ kartai: Float) {
        guard kartai != 1 else { return }
        let k: Float = 0.8
        for i in y.indices {
            let x = y[i] * kartai, a = abs(x)
            y[i] = a <= k ? x : (x < 0 ? -1 : 1) * (k + (1 - k) * tanh((a - k) / (1 - k)))
        }
    }

    func pauzesIlgis(_ g: Gabalas, greitis: Float) -> Int {
        let pauze = g.sakinioGalas ? pauzePoSakinio
            : (g.fonemos.last == "," ? pauzePoKablelio : pauzeTarpGabalu)
        return Int(Double(sampleRate) * pauze / Double(greitis))
    }

    /// Sugeneruoto garso apdorojimas: įkvėpimai, galinis priebalsis, kraštai, aukštis, greitis, pauzė.
    /// Srautu `pradzia`/`galas` sako, ar tai pirmas/paskutinis gabalo gabalėlis.
    func apdorok(_ y0: [Float], _ g: Gabalas, fonemos: [String], modelioGreitis: Float, tonas: Float,
                 pradzia: Bool, galas: Bool) -> [Float] {
        var y = y0
        if salintiKvepavimus {
            Kvepavimas.pasalink(&y, fonemos: fonemos, pradzia: pradzia, galas: galas)
        }
        if galas && g.sakinioGalas && aiskusGalinisPriebalsis {
            Kvepavimas.sustiprinkGalinįPriebalsį(&y, fonemos: fonemos)
        }
        if tolygesnisSkaitymas {
            // Apkarpome tik tylius frazės kraštus, palikdami atsargą priebalsiams.
            let atsarga = sampleRate * 18 / 1_000
            let riba = sampleRate * 120 / 1_000
            if let pirma = y.firstIndex(where: { abs($0) > 0.004 }),
               let paskutine = y.lastIndex(where: { abs($0) > 0.004 }) {
                if galas { y.removeLast(min(riba, max(0, y.count - paskutine - 1 - atsarga))) }
                if pradzia { y.removeFirst(min(riba, max(0, pirma - atsarga))) }
            }
        }
        // Aukštis: slankiklio vertė ir, jei reikia, per aukšto gabalo nuleidimas iki įprasto.
        // PSOLA: keičiasi tik virpėjimo dažnis, formantės ir trukmė lieka (žr. Aukstis.swift).
        var kartai = Double(tonas.isFinite ? min(max(tonas, 0.7), 1.4) : 1)
        let takelis = lygintiAuksti || abs(kartai - 1) > 0.01 ? Aukstis.takelis(y, sampleRate: sampleRate) : nil
        if lygintiAuksti, let m = takelis?.mediana(sampleRate: sampleRate),
           m > iprastasAukstis * pow(2, 0.5 / 12) {
            kartai *= max(iprastasAukstis / m, pow(2, -3.0 / 12))
        }
        if abs(kartai - 1) > 0.01, let takelis {
            y = Aukstis.psola(y, kartai: kartai, takelis: takelis)
        }
        return y
    }

    /// WSOLA: sutrumpina trukmę perkeldama ir suliedama trumpas PCM atkarpas.
    /// Kiekviena atkarpa išlieka pradinio dažnio, o paieška sulygina bangas sandūroje.
    private func sutrumpinkGarsa(_ garsas: [Float], greitis: Double) -> [Float] {
        let persidengimas = sampleRate * 12 / 1_000
        let zingsnis = sampleRate * 20 / 1_000
        let paieska = sampleRate * 8 / 1_000
        // Veikia ir greičiui < 1 (ištempia) — to reikia, grąžinant trukmę po aukščio keitimo.
        guard greitis.isFinite, greitis > 0, abs(greitis - 1) > 0.005 else { return garsas }
        let ilgis = Int(Double(garsas.count) / greitis)
        guard ilgis > zingsnis + persidengimas else { return garsas }

        var rezultatas = Array(garsas.prefix(zingsnis + persidengimas))
        rezultatas.reserveCapacity(ilgis)
        var isvestis = zingsnis
        while rezultatas.count < ilgis {
            let pridedama = min(zingsnis + persidengimas, ilgis - isvestis)
            let numatoma = Int(Double(isvestis) * greitis)
            let paskutine = garsas.count - pridedama
            let centras = min(numatoma, paskutine)
            let pradzia = max(0, centras - paieska)
            let pabaiga = min(paskutine, centras + paieska)
            var parinkta = centras
            var geriausias: Float = 0

            // Normalizuota koreliacija sumažina sandūros spragtelėjimus.
            for kandidatas in stride(from: pradzia, through: pabaiga, by: 2) {
                var sandauga: Float = 0
                var energija: Float = 0
                for i in stride(from: 0, to: persidengimas, by: 4) {
                    let meginys = garsas[kandidatas + i]
                    sandauga += rezultatas[isvestis + i] * meginys
                    energija += meginys * meginys
                }
                let balas = sandauga / max(energija.squareRoot(), 0.00001)
                if balas > geriausias {
                    geriausias = balas
                    parinkta = kandidatas
                }
            }

            for i in 0..<persidengimas {
                let dalis = Float(i) / Float(persidengimas)
                rezultatas[isvestis + i] = rezultatas[isvestis + i] * (1 - dalis)
                    + garsas[parinkta + i] * dalis
            }
            rezultatas.append(contentsOf: garsas[(parinkta + persidengimas)..<(parinkta + pridedama)])
            isvestis += zingsnis
        }
        return rezultatas
    }

    /// Pakeičia jau paruošto garso aukštį `kartai` kartų (PSOLA: formantės ir trukmė lieka).
    public static func keiskAuksti(_ y: [Float], kartai: Double, sampleRate: Int) -> [Float] {
        Aukstis.psola(y, kartai: kartai, takelis: Aukstis.takelis(y, sampleRate: sampleRate))
    }

    /// Visas tekstas iš karto (programai; plėtinys garsą gamina gabalais).
    public func garsasVisam(_ tekstas: String) throws -> [Float] {
        var y: [Float] = []
        for g in gabalai(tekstas) {
            y += try garsas(g)
        }
        return y
    }
}
