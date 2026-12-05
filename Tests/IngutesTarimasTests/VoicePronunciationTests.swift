import XCTest
@testable import IngutesTarimas

final class VoicePronunciationTests: XCTestCase {
    func testClockAndTens() throws {
        let p = try Shared.phonemizer.get()
        XCTAssertEqual(p.phonemize("19:42"), p.phonemize("19, 42"))
        XCTAssertEqual(p.phonemize("09 : 05"), p.phonemize("09, 05"))
        XCTAssertNotEqual(p.phonemize("19:42"), p.phonemize("1942"))
        XCTAssertEqual(p.phonemize("50"), p.phonemize("penkiasdešimt"))
        let fifty = p.phonemize("penkiasdešimt").flatMap { $0 }.joined()
        XCTAssertTrue(p.phonemize("51").flatMap { $0 }.joined().hasPrefix(fifty + " "))
        XCTAssertTrue(p.phonemize("1950").flatMap { $0 }.joined().contains("ˌpʲenʲkʲesdʲeɕimt"))
        for number in ["40", "42", "50", "60", "70", "80", "90", "1942"] {
            XCTAssertTrue(p.phonemize(number).flatMap { $0 }.joined().contains("sdʲeɕimt"), number)
        }
    }

    func testSkaiciaiZodziais() {
        XCTAssertEqual(Skaiciai.zodziais(0), "nulis")
        XCTAssertEqual(Skaiciai.zodziais(5), "penki")
        XCTAssertEqual(Skaiciai.zodziais(15), "penkiolika")
        XCTAssertEqual(Skaiciai.zodziais(42), "keturiasdešimt du")
        XCTAssertEqual(Skaiciai.zodziais(100), "šimtas")
        XCTAssertEqual(Skaiciai.zodziais(305), "trys šimtai penki")
        XCTAssertEqual(Skaiciai.zodziais(1000), "tūkstantis")
        XCTAssertEqual(Skaiciai.zodziais(1950), "tūkstantis devyni šimtai penkiasdešimt")
        XCTAssertEqual(Skaiciai.zodziais(2026), "du tūkstančiai dvidešimt šeši")
        XCTAssertEqual(Skaiciai.zodziais(11_000), "vienuolika tūkstančių")
        XCTAssertEqual(Skaiciai.zodziais(21_000), "dvidešimt vienas tūkstantis")
        XCTAssertEqual(Skaiciai.zodziais(1_000_000), "milijonas")
        XCTAssertEqual(Skaiciai.zodziais(3_000_005), "trys milijonai penki")
        XCTAssertEqual(Skaiciai.tekstu("05"), "nulis penki")
        XCTAssertEqual(Skaiciai.tekstu("37060012345"), "trys septyni nulis šeši nulis nulis vienas du trys keturi penki")
        XCTAssertEqual(Skaiciai.isplesk("Turiu 5 obuolius."), "Turiu penki obuolius.")
        XCTAssertEqual(Skaiciai.isplesk("3,5 kg"), "trys kablelis penki kg")
        XCTAssertEqual(Skaiciai.isplesk("5-as"), "penktas")
        XCTAssertEqual(Skaiciai.isplesk("A4"), "A keturi")
        XCTAssertEqual(Skaiciai.isplesk("12345"), "vienas du trys keturi penki")
        XCTAssertEqual(Skaiciai.isplesk("2026"), "du tūkstančiai dvidešimt šeši")
        XCTAssertEqual(Skaiciai.isplesk("LT123456"), "LT vienas du trys keturi penki šeši")
        XCTAssertEqual(Skaiciai.isplesk("LT12 3456"), "LT dvylika trys tūkstančiai keturi šimtai penkiasdešimt šeši")
        XCTAssertEqual(Skaiciai.isplesk("LT12 3456 7890 1234 5678"),
                       "LT vienas du trys keturi penki šeši septyni aštuoni devyni nulis vienas du trys keturi penki šeši septyni aštuoni")
        XCTAssertEqual(Skaiciai.isplesk("Kortelė 1234 5678 9012 3456."),
                       "Kortelė vienas du trys keturi penki šeši septyni aštuoni devyni nulis vienas du trys keturi penki šeši.")
        XCTAssertEqual(Skaiciai.isplesk("1990 ir 2000"), "tūkstantis devyni šimtai devyniasdešimt ir du tūkstančiai")
        XCTAssertEqual(Skaiciai.isplesk("iPhone15"), "iPhone penkiolika")   // anksčiau paliekama eSpeak
    }

    func testSkaitmenysTariamiKaipZodziai() throws {
        let p = try Shared.phonemizer.get()
        // „5“ turi skambėti kaip žodis „penki“ (žodynas: penkì), ne eSpeak'o „pʲenkˈɪ“.
        XCTAssertEqual(p.phonemize("5"), p.phonemize("penki"))
        XCTAssertEqual(p.phonemize("Turiu 5 obuolius."), p.phonemize("Turiu penki obuolius."))
        XCTAssertFalse(p.phonemize("5").flatMap { $0 }.contains("ɪ"))
    }

    func testAngliskiZodziai() throws {
        let p = try LithuanianPhonemizer()
        XCTAssertGreaterThan(p.english.count, 200)
        XCTAssertEqual(p.phonemize("Messenger"), p.phonemize("mesindžer"))
        XCTAssertEqual(p.phonemize("Wi-Fi"), p.phonemize("vaifai"))
        XCTAssertTrue(p.phonemize("Finder").flatMap { $0 }.joined().contains("ˈfainʲdʲer"))
        XCTAssertTrue(p.phonemize("Kada praeis?").flatMap { $0 }.joined().contains("praeˋis"))   // Eglė: praeis_C
        // pra/nu/į + ei, ė: kirtis nebeslysta į pradžią (ei_B, e_B)
        func ipa(_ x: String) -> String { p.phonemize(x).flatMap { $0 }.joined() }
        XCTAssertTrue(ipa("Kada praeina?").contains("praeˋɪna"))
        XCTAssertTrue(ipa("Jis nueis.").contains("nueˋis"))
        XCTAssertTrue(ipa("Gali įeiti.").contains("iːeˋɪtʲi"))
        XCTAssertTrue(ipa("Laikas praėjo.").contains("praˌeejoː"))
        XCTAssertTrue(ipa("Jis nuėjo.").contains("nuˌeejoː"))
        XCTAssertTrue(ipa("Ji įėjo.").contains("iːˌeejoː"))
        XCTAssertTrue(ipa("Ji greitai ateis.").contains("ɡə¹rˌeɪtai"))   // Eglė: greitai_D
        XCTAssertTrue(ipa("Atsikuria nepaprastai lengvai.").contains("nʲepaprasˌtai"))   // Eglė: nepaprastai_B
        XCTAssertTrue(ipa("Aš tikrai ateisiu.").contains("tʲɪˌkrai"))   // Eglė: tikrai_K (kaip vaikai)
        XCTAssertTrue(ipa("Jobanos tos r.").contains("ˋjoːbanoːs"))   // Eglė: jobanos_B
        XCTAssertTrue(ipa("Daug jobanų klaidų.").contains("ˋjoːbanuː"))   // Eglė: jobanas_visos_formos
        XCTAssertTrue(ipa("Šito varianto nereikia.").contains("varʲijˈantoː"))   // Eglė: varianto_B
        XCTAssertTrue(ipa("Tas maniakas.").contains("manʲijˌakas"))
        XCTAssertTrue(ipa("Gavau auksinę taurę.").contains("aukˋsɪnʲeɑ"))   // Eglė: auksine_visos_formos
        XCTAssertTrue(ipa("Vaizdas išsikraipė.").contains("iɕsikraˈiːpʲee"))   // Eglė: issikraipo_B, kraipo_visos_formos
        XCTAssertTrue(ipa("Visi iškraipymai.").contains("iʃkraˈiːːpʲiːmai"))   // Eglė: iskraipymai_K
        XCTAssertTrue(ipa("Visi naujienlaiškiai.").contains("nauˈjɪenl̩aiɕkʲei"))   // Eglė: naujienlaiskis_C
        XCTAssertTrue(ipa("Mokytoja Rita Šidlauskaitė.").contains("rʲɪˋta"))   // Eglė: rita_D
        XCTAssertTrue(ipa("Gerai, darysim.").contains("ɡeraˋi"))   // Eglė: gerai_D
        XCTAssertTrue(ipa("Guoda neduoda.").contains("ʔˈɡuoda"))   // Eglė: guoda_H
        XCTAssertTrue(ipa("Padėk atskirai.").contains("atskʲɪraˋi"))   // Eglė: atskirai_B
        XCTAssertTrue(ipa("Naujas serialas, geri serialai.").contains("serʲijˈaːl̩as"))   // Eglė: serialas_C
        XCTAssertTrue(ipa("Civilinė aviacija svarbi.").contains("avʲijˈaːtsʲɪja"))   // Eglė: aviacija_B
        XCTAssertTrue(ipa("Radiacija pavojinga.").contains("radʲijˈaːtsʲɪja"))   // Eglė: radiacija_B
        XCTAssertTrue(ipa("Vyko geras dialogas.").contains("dʲijal̩ˋoɡas"))   // Eglė: dialogas_B
        XCTAssertTrue(ipa("Mano dieta griežta.").contains("dʲijeˋta"))   // Eglė: dieta_B
        XCTAssertTrue(ipa("Burnos higiena svarbi.").contains("ʔhiɡʲijeˋna"))   // Eglė: higiena_C
        XCTAssertTrue(ipa("Diana atėjo.").contains("dʲijˋana"))   // Eglė: diana_C
        XCTAssertTrue(ipa("Pasirūpinsiu grąžinimu.").contains("ɡə¹raːˋʒinʲɪmu"))   // Eglė: grazinimu_D
        XCTAssertTrue(ipa("11:13").contains("tə¹rˈiːɭɪka"))   // Eglė: laikas_11_13_E
        XCTAssertTrue(ipa("Kolege iš bibliotekos, Ramune.").contains("bʲibɭʲoːˋtʲe¹koːs"))   // Eglė: bibliotekos_F
        XCTAssertTrue(ipa("Gavau daug dovanų.").contains("doːva¹nˈuː"))   // Eglė: dovanu_D
        XCTAssertTrue(ipa("Tai dovana visam pasauliui.").contains("paˈsauɭʲui"))   // Eglė: pasauliui_B
        XCTAssertTrue(ipa("Gera mintis.").contains("mʲɪnʲˋtʲis"))   // Eglė: mintis_B
        XCTAssertTrue(ipa("Matau didelę pažangą.").contains("ˈpaʒanɡaː"))   // Eglė: pazanga_B
        XCTAssertTrue(ipa("Pažanga akivaizdi.").contains("paʒanˋɡa"))   // Eglė: pazanga_galune_B
        XCTAssertTrue(ipa("Aš tau pavydžiu.").contains("paˈvʲiːdʑʲu"))   // Eglė: pavydziu_B
        XCTAssertTrue(ipa("kad aš tikrai nesu dėl to kalta.").contains("kal̩ˋta"))   // Eglė: kalta_B
        XCTAssertTrue(ipa("Visi juos vadino maniakais.").contains("manʲijˌakais"))   // Eglė: maniakais_B
        XCTAssertTrue(ipa("Tai akivaizdu, kad taip.").contains("akʲiva¹izdˈu"))   // Eglė: akivaizdu_D
        XCTAssertTrue(ipa("Su senais draugais.").contains("senaˋɪs"))   // Eglė: senais_D
        for (z, f) in [("pamoką", "ˈpamoːkaː"), ("keiktis", "ˈkʲe³ɑɪktʲis"), ("kalė", "kaˈɭee"), ("teliko", "ˋtʲeɭɪkoː"),
                       ("jobtvaimat", "joːptˋvaimaːaːt"), ("pydarai", "ˈppʲiːdarai"), ("pyderastas", "pʲiːdʲeˈraːstas")] {
            XCTAssertTrue(ipa("Tu \(z) ten.").contains(f), z)   // Eglės užrašai, 2026-12-05
        }
        XCTAssertTrue(ipa("Tai geriausias draugas.").contains("ɡeˈrʲeu¹ses"))   // Eglė: geriausias_F
        XCTAssertTrue(ipa("Turiu trylika.").contains("tə¹rˈiːɭɪka"))
        XCTAssertEqual(p.phonemize("iPhone'ui"), p.phonemize("aifonui"))
        XCTAssertEqual(p.phonemize("Atsidaryk YouTube."), p.phonemize("Atsidaryk jutub."))
        XCTAssertEqual(p.phonemize("labas"), try LithuanianPhonemizer(useOverrides: false).phonemize("labas"))
        // Kiekvieno lietuviško užrašo balsių grupės sutampa su eSpeak IPA grupėmis — kirtis atsiduria ten, kur pažymėta.
        var blogi: [String] = []
        for spelling in Set(p.english.values) {
            for word in spelling.split(separator: " ") where p.letters[String(word)] == nil {   // raidžių vardai — iš lentelės
                let ipa = p.espeakWord(Array(String(word).unicodeScalars)).filter { !LithuanianPhonemizer.stressMarks.contains($0) }
                if LithuanianPhonemizer.ipaVowelGroups(ipa).count != LithuanianPhonemizer.letterVowelGroups(String(word)).count {
                    blogi.append("\(word) → \(String(String.UnicodeScalarView(ipa)))")
                }
            }
        }
        XCTAssertEqual(blogi, [], "balsių grupės nesutampa")
    }

    func testDidziosiosRaidesIrRaidziuAprasai() throws {
        let p = try LithuanianPhonemizer()
        XCTAssertEqual(p.phonemize("EGLĖ"), p.phonemize("eglė"))
        XCTAssertEqual(p.phonemize("ŠIAIP aš"), p.phonemize("šiaip aš"))
        XCTAssertEqual(p.phonemize("GPT"), p.phonemize("gė pė tė"))
        XCTAssertEqual(p.phonemize("s su paukščiuku"), p.phonemize("š"))
        XCTAssertEqual(p.phonemize("Z su paukščiuku"), p.phonemize("Ž"))
        XCTAssertEqual(p.phonemize("e su tašku"), p.phonemize("ė"))
        // Dekomponuota „š“ (s + ˇ) — kaip įprasta.
        XCTAssertEqual(p.phonemize("s\u{030C}"), p.phonemize("š"))
    }

    func testSantrumposSuTasku() throws {
        XCTAssertEqual(LithuanianPhonemizer.dottedAbbreviations("3 neperskaityti el. laiškai"), "3 neperskaityti laiškai")
        XCTAssertEqual(LithuanianPhonemizer.dottedAbbreviations("naujas e. laiškas"), "naujas laiškas")
        XCTAssertEqual(LithuanianPhonemizer.dottedAbbreviations("Rašykite el. paštu."), "Rašykite elektroniniu paštu.")
        XCTAssertEqual(LithuanianPhonemizer.dottedAbbreviations("el. pašto adresas"), "elektroninio pašto adresas")
        XCTAssertEqual(LithuanianPhonemizer.dottedAbbreviations("pvz. taip"), "pavyzdžiui taip")
        XCTAssertEqual(LithuanianPhonemizer.dottedAbbreviations("obuoliai ir kt. Kitas"), "obuoliai ir kiti. Kitas")
        let p = try LithuanianPhonemizer()
        XCTAssertEqual(p.phonemize("Mail 3 neperskaityti el. laiškai").count, 1, "„el.“ neturi skaidyti sakinio")
        XCTAssertEqual(p.phonemize("Aplankas „Social Networking“"), p.phonemize("Aplankas „soušial netvorking“"))
    }

    func testKeiksmazodziaiIrUzrasai() throws {
        let p = try LithuanianPhonemizer()
        func ipa(_ t: String) -> String { p.phonemize(t).flatMap { $0 }.joined() }
        XCTAssertEqual(p.phonemize("zjbs"), p.phonemize("zajabys"))
        XCTAssertEqual(p.phonemize("nx"), p.phonemize("nachui"))
        XCTAssertTrue(ipa("blet").contains("eɑ"), ipa("blet"))      // ilgas e kaip „ę“ (eSpeak: tęsti → tʲeɑstʲi)
        XCTAssertTrue(ipa("nachui").contains("aː"), ipa("nachui"))   // ilgas a
        XCTAssertTrue(ipa("kurva").contains("uː"), ipa("kurva"))     // ilgas u
        XCTAssertTrue(ipa("užrašai").hasSuffix("ˌʃai"), ipa("užrašai"))  // užrašaĩ
        XCTAssertEqual(p.phonemize("px"), p.phonemize("pochui"))
        XCTAssertEqual(p.phonemize("bbd"), p.phonemize("bybį dėjau"))
        XCTAssertEqual(p.phonemize("čbb"), p.phonemize("čiulpk bybį"))
        XCTAssertTrue(ipa("čiulpk").contains("ˋ"), ipa("čiulpk"))        // čiùlpk — trumpas u
        XCTAssertTrue(ipa("dalbajobas").contains("ˈjoː") || ipa("dalbajobas").contains("ˈboː") || ipa("dalbajobas").contains("jˈo"), ipa("dalbajobas"))
    }

    func testLapkricio24Pataisos() throws {
        let p = try LithuanianPhonemizer()
        func ipa(_ t: String) -> String { p.phonemize(t).flatMap { $0 }.joined() }
        // laikas ir nuliai
        // Tiek nulių, kiek parašyta (2026-11-25).
        XCTAssertEqual(p.phonemize("00:00:000"), p.phonemize("nulis nulis, nulis nulis, nulis nulis nulis"))
        XCTAssertEqual(p.phonemize("00:00::000"), p.phonemize("nulis nulis, nulis nulis, nulis nulis nulis"))
        XCTAssertEqual(p.phonemize("12:30:15"), p.phonemize("dvylika, trisdešimt, penkiolika"))
        XCTAssertEqual(p.phonemize("00:00"), p.phonemize("nulis nulis, nulis nulis"))
        XCTAssertEqual(Skaiciai.isplesk("3-4"), "trys - keturi")
        // valiutos ir ženklai
        XCTAssertEqual(Skaiciai.isplesk("Kaina 5 €"), "Kaina penki eurai")
        XCTAssertEqual(Skaiciai.isplesk("1€"), "vienas euras")
        XCTAssertEqual(Skaiciai.isplesk("10 €"), "dešimt eurų")
        XCTAssertEqual(Skaiciai.isplesk("12,50 €"), "dvylika eurų penkiasdešimt centų")
        XCTAssertEqual(Skaiciai.isplesk("€ 3,00"), "trys eurai")
        XCTAssertEqual(Skaiciai.isplesk("1 200 €"), "tūkstantis du šimtai eurų")
        XCTAssertEqual(Skaiciai.isplesk("21 €"), "dvidešimt vienas euras")
        XCTAssertEqual(Skaiciai.isplesk("Baterija 80 %"), "Baterija aštuoniasdešimt procentų")
        XCTAssertEqual(Skaiciai.isplesk("3,5 %"), "trys kablelis penki procento")
        XCTAssertEqual(Skaiciai.isplesk("20 °C"), "dvidešimt laipsnių")
        XCTAssertEqual(Skaiciai.isplesk("2 $"), "du doleriai")
        XCTAssertEqual(Skaiciai.isplesk("3,27 eur"), "trys eurai dvidešimt septyni centai")
        XCTAssertEqual(Skaiciai.isplesk("Suma 15 EUR."), "Suma penkiolika eurų.")
        XCTAssertEqual(Skaiciai.isplesk("EUR 1,01"), "vienas euras vienas centas")
        XCTAssertEqual(Skaiciai.isplesk("5 Eur"), "penki eurai")
        XCTAssertEqual(Skaiciai.isplesk("5 Eur. kainuoja"), "penki eurai kainuoja")
        XCTAssertEqual(Skaiciai.isplesk("Europa"), "Europa")
        XCTAssertEqual(Skaiciai.isplesk("3 eurai"), "trys eurai")
        XCTAssertTrue(Skaiciai.isplesk("€").contains("euras"))
        let pv = try LithuanianPhonemizer()
        XCTAssertEqual(pv.phonemize("Kaina 5 €."), pv.phonemize("Kaina penki eurai."))
        // telefono numeriai ir sumos
        XCTAssertEqual(Skaiciai.isplesk("mobilusis, (0 604) 47 467"),
                       "mobilusis, nulis, šeši nulis keturi, keturi septyni, keturi šeši septyni")
        XCTAssertEqual(Skaiciai.isplesk("+370 (623) 45 435"),
                       "plius trys septyni nulis, šeši du trys, keturi penki, keturi trys penki")
        XCTAssertEqual(Skaiciai.isplesk("Skambink 8 600 12345."), "Skambink aštuoni, šeši nulis nulis, vienas du trys keturi penki.")
        XCTAssertEqual(Skaiciai.isplesk("1 000 000 eurų"), "milijonas eurų")
        XCTAssertEqual(Skaiciai.isplesk("12 500"), "dvylika tūkstančių penki šimtai")
        XCTAssertEqual(Skaiciai.isplesk("Turiu 2 3 obuolius"), "Turiu du trys obuolius")
        // santrumpos ir raidės
        XCTAssertEqual(p.phonemize("VšĮ"), p.phonemize("vė eš į"))
        XCTAssertEqual(p.phonemize("VŠĮ"), p.phonemize("vė eš į"))
        XCTAssertEqual(p.phonemize("š"), p.phonemize("eš"))
        XCTAssertEqual(p.phonemize("ŠMM"), p.phonemize("eš em em"))
        XCTAssertEqual(p.phonemize("e su tašku viršuje"), p.phonemize("ė"))
        XCTAssertEqual(p.phonemize("u su brūkšneliu viršuje"), p.phonemize("ū"))
        // kirčiai
        XCTAssertTrue(ipa("negrybauk").contains("ˈbau"), ipa("negrybauk"))
        XCTAssertTrue(ipa("grybauja").contains("ˈbau"), ipa("grybauja"))
        XCTAssertTrue(ipa("grybavimas").contains("ˌba"), ipa("grybavimas"))
        XCTAssertTrue(ipa("perdarymas").hasPrefix("ˈpʲer"), ipa("perdarymas"))
        XCTAssertTrue(ipa("kalvelis").contains("ˌvʲe"), ipa("kalvelis"))
        XCTAssertEqual(p.phonemize("social"), p.phonemize("soušial"))
        // Facebook: kirtis ant i (tvirtagalė), ir su galūne
        XCTAssertTrue(ipa("Facebook").hasPrefix("ˌf"), ipa("Facebook"))
        XCTAssertTrue(ipa("Facebook'e").hasPrefix("ˌf"), ipa("Facebook'e"))
        XCTAssertTrue(ipa("facebooke").hasPrefix("ˌf"), ipa("facebooke"))
        XCTAssertEqual(p.phonemize("modelis"), try LithuanianPhonemizer(useOverrides: false).phonemize("modelis"))
    }

    func testThIrPasivaiksciot() throws {
        let p = try LithuanianPhonemizer()
        XCTAssertEqual(p.englishWords("the duration with this Bluetooth"), "ve dureišin vif vis blutuf")
        XCTAssertEqual(p.englishWords("Thanks, think three things"), "fenks, fink fry fings")
        XCTAssertEqual(p.phonemize("pasivaikščioti").flatMap { $0 }.joined(), "pasiˈvaːikɕtɕʲoːtʲi")
        XCTAssertTrue(p.phonemize("pasivaikščiojau").flatMap { $0 }.joined().contains("ˈvaː"))
    }

    func testTarpas() throws {
        let p = try LithuanianPhonemizer()
        func ipa(_ t: String) -> String { p.phonemize(t).flatMap { $0 }.joined() }
        XCTAssertEqual(ipa("Tarpas"), "ˌtaːrpas")
        XCTAssertEqual(ipa("tarpą"), "ˌtaːrpaː")
        XCTAssertTrue(ipa("tarp žodžių").hasPrefix("ˌtarp "), ipa("tarp žodžių"))   // prielinksnis — be ilgo a
    }

    func testIlgasNZodyjeAntrastes() throws {
        let p = try LithuanianPhonemizer()
        func ipa(_ t: String) -> String { p.phonemize(t).flatMap { $0 }.joined() }
        XCTAssertTrue(ipa("Antraštės").hasPrefix("ˌanntr"), ipa("Antraštės"))
        XCTAssertTrue(ipa("antras").hasPrefix("ˌanntr"), ipa("antras"))
        XCTAssertFalse(ipa("antrasis").contains("nn"), ipa("antrasis"))   // kirtis kitur — neliečiama
    }

    func testPrilipeSkaiciaiIrZodziai() throws {
        let p = try LithuanianPhonemizer()
        func ipa(_ t: String) -> String { p.phonemize(t).map { $0.joined() }.joined(separator: " ") }
        // Žurnalas 2026-11-27…28: skaičius tarp raidžių skaitė eSpeak („šę́šiaždešimtketuri“).
        XCTAssertEqual(ipa("float64"), ipa("float 64"))
        XCTAssertEqual(ipa("TWK8613P"), ipa("TWK 8613 P"))
        XCTAssertEqual(ipa("Gateway 436E20"), ipa("Gateway 436 E 20"))
        XCTAssertEqual(ipa("31A"), ipa("31 A"))
        XCTAssertEqual(ipa("KN-23"), ipa("KN 23"))
        XCTAssertFalse(ipa("f30b0a9560523b").contains("mʲiɭijˈoːnai"), ipa("f30b0a9560523b"))
        XCTAssertEqual(Skaiciai.atskirkPrilipusius("5as"), "5as")
        XCTAssertEqual(ipa("iPhone15"), ipa("iPhone 15"))
        XCTAssertEqual(ipa("01:07AM"), ipa("01:07 AM"))
        // Skyrybos ženklas be tarpo: „laikais.Kitas“ buvo „laĩkais“.
        XCTAssertEqual(ipa("laikais.Kitas"), ipa("laikais. Kitas"))
        XCTAssertEqual(ipa("Rugsėjo 10,Pirmadienis"), ipa("Rugsėjo 10, Pirmadienis"))
        XCTAssertEqual(ipa("gausiu.30 iš"), ipa("gausiu. 30 iš"))
        XCTAssertEqual(ipa("1,5 l"), ipa("vienas kablelis penki l"))
    }

    func testMinkstosDzIrDz() throws {
        let p = try LithuanianPhonemizer()
        func ipa(_ t: String) -> String { p.phonemize(t).map { $0.joined() }.joined(separator: " ") }
        XCTAssertTrue(ipa("Kavtaradzė").contains("dzee"), ipa("Kavtaradzė"))
        XCTAssertTrue(ipa("dzinguliai").hasPrefix("dzi"), ipa("dzinguliai"))
        XCTAssertTrue(ipa("džinsai").contains("dʒʲɪ"), ipa("džinsai"))
        XCTAssertTrue(ipa("pradžia").contains("dˋʒʲe"), ipa("pradžia"))
        XCTAssertFalse(ipa("džiunglės").contains("ʲʲ"), ipa("džiunglės"))
        XCTAssertTrue(ipa("Ordžonikidzė").contains("dʒoː") && ipa("Ordžonikidzė").contains("dzee"))
        XCTAssertFalse(ipa("medžiaga Kavtaradzė džinsai").contains("ʑ"))
    }

    func testKietasTPriesR() throws {
        let p = try LithuanianPhonemizer()
        func ipa(_ t: String) -> String { p.phonemize(t).flatMap { $0 }.joined() }
        XCTAssertEqual(ipa("trys"), "ˈtrʲiːs")   // Eglės pasirinkimas ausimi (Bandymai/numeris_C)
        XCTAssertFalse(ipa("trečias").contains("tʲr"), ipa("trečias"))
        XCTAssertFalse(ipa("meistre").contains("tʲ"), ipa("meistre"))
        XCTAssertTrue(ipa("traukinys").hasPrefix("tr"))
    }

    func testTiksliTarimoPataisa() throws {
        let p = try LithuanianPhonemizer()
        XCTAssertEqual(p.phonemize("Meistras").flatMap { $0 }.joined(), "ˈmʲeistras")
        XCTAssertEqual(p.phonemize("Atvyksta meistras.").flatMap { $0 }.joined().contains("ˈmʲeistras."), true)
        XCTAssertEqual(try LithuanianPhonemizer(useOverrides: false).phonemize("meistras").flatMap { $0 }.joined(), "ˈmʲeɪstras")
    }

    func testTrumpasKirtisNezinomiemsZodziams() throws {
        let p = try LithuanianPhonemizer()
        let meistriukas = p.phonemize("meistriukas").flatMap { $0 }.joined()
        XCTAssertTrue(meistriukas.contains("ˋ"), meistriukas)
        let pasuktukai = p.phonemize("pasuktukai").flatMap { $0 }.joined()
        XCTAssertTrue(pasuktukai.contains("ˋtu"), pasuktukai)
        XCTAssertTrue(p.phonemize("aplankas").flatMap { $0 }.joined().hasPrefix("ˌa"))
    }

    func testBundledAccentAndAbbreviationOverrides() throws {
        let p = try LithuanianPhonemizer()
        XCTAssertEqual(p.dictionary["vaikai"]?.group, 2)
        XCTAssertEqual(p.dictionary["taika"]?.group, 2)
        XCTAssertFalse(p.letters.isEmpty)
        XCTAssertFalse(p.vocatives.isEmpty)
        XCTAssertEqual(p.dictionary["kairėn"]?.group, 1)
        XCTAssertEqual(p.dictionary["dešinėn"]?.group, 2)
        XCTAssertEqual(p.dictionary["ukmergės"]?.group, 0)
        XCTAssertEqual(p.phonemize("LRT"), p.phonemize("el er tė"))
        XCTAssertEqual(p.phonemize("ES"), p.phonemize("e es"))
        XCTAssertEqual(p.phonemize("VMI"), p.phonemize("vė em i"))
        XCTAssertEqual(p.phonemize("lrt"), p.phonemize("el er tė"))
        XCTAssertEqual(p.phonemize("lt"), p.phonemize("el tė"))
        XCTAssertEqual(p.phonemize("LT"), p.phonemize("el tė"))
        XCTAssertEqual(p.phonemize("BBC"), p.phonemize("bė bė cė"))
        XCTAssertEqual(p.phonemize("ŽŪM"), p.phonemize("ž ū em"))
        XCTAssertEqual(p.phonemize("LABAS"), p.phonemize("labas"))
        XCTAssertEqual(p.phonemize("BET kadangi"), p.phonemize("bet kadangi"))
    }

    func testLapkricio25Testuotojai() throws {
        let p = try LithuanianPhonemizer()
        func ipa(_ t: String) -> String { p.phonemize(t).flatMap { $0 }.joined() }
        // minusas, kelintiniai, nuliai, skaičius prie raidžių
        XCTAssertEqual(Skaiciai.isplesk("-5 °C"), "minus penki laipsniai")
        XCTAssertEqual(Skaiciai.isplesk("−12"), "minus dvylika")
        XCTAssertEqual(Skaiciai.isplesk("3-4"), "trys - keturi")
        XCTAssertEqual(Skaiciai.isplesk("60-ojo"), "šešiasdešimtojo")
        XCTAssertEqual(Skaiciai.isplesk("21-ojo"), "dvidešimt pirmojo")
        XCTAssertEqual(Skaiciai.isplesk("3-iasis"), "trečiasis")
        XCTAssertEqual(Skaiciai.isplesk("3-ieji"), "tretieji")
        XCTAssertEqual(Skaiciai.isplesk("5-iasis"), "penktasis")
        XCTAssertEqual(Skaiciai.isplesk("11-ąją"), "vienuoliktąją")
        XCTAssertEqual(Skaiciai.isplesk("1990-ųjų"), "tūkstantis devyni šimtai devyniasdešimtųjų")
        XCTAssertEqual(Skaiciai.isplesk("00"), "nulis nulis")
        XCTAssertEqual(Skaiciai.isplesk("60g"), "šešiasdešimt g")
        XCTAssertEqual(Skaiciai.isplesk("2025-11-25"), "du tūkstančiai dvidešimt penki, vienuolika, dvidešimt penki")
        XCTAssertEqual(Skaiciai.isplesk("2000.01.01."), "du tūkstančiai, nulis vienas, nulis vienas.")
        XCTAssertEqual(Skaiciai.isplesk("minusas 2 laipsniai"), "minus du laipsniai")
        XCTAssertEqual(Skaiciai.isplesk("Minusas 15"), "Minus penkiolika")
        // Telefonai ir neteisingos datos — ne datos.
        XCTAssertEqual(Skaiciai.isplesk("8-600-12345"), Skaiciai.isplesk("8 600 12345"))
        XCTAssertFalse(Skaiciai.isplesk("2026-13-25").contains("metų"))
        // raidės vienos
        XCTAssertEqual(ipa("ą"), "ˈaː ˈnoːsɪnʲee")
        XCTAssertEqual(ipa("į"), "ˈiː ˈnoːsɪnʲee")
        XCTAssertFalse(ipa("einu į namus").contains("noːs"))
        XCTAssertEqual(ipa("y"), "ˈiː ˋilɡoːji")
        XCTAssertEqual(ipa("g"), "ɡʲˈie")
        XCTAssertEqual(ipa("ę"), "ˈe ˈnoːsɪnʲee")
        XCTAssertEqual(ipa("gi"), "ɡʲˈi")
        XCTAssertEqual(LithuanianPhonemizer.kirciuotosRaidesVardas("ù"), "u su kairiniu kirčiu")
        XCTAssertEqual(LithuanianPhonemizer.kirciuotosRaidesVardas("Ą̃"), "ą su riestiniu kirčiu")
        XCTAssertEqual(LithuanianPhonemizer.kirciuotosRaidesVardas("ý"), "y su dešininiu kirčiu")
        XCTAssertNil(LithuanianPhonemizer.kirciuotosRaidesVardas("dùrims"))
        XCTAssertEqual(ipa("duration"), "duˌrʲeɪɕin")
        XCTAssertEqual(ipa("beta"), "ˋbʲeta")
        XCTAssertEqual(ipa("tekstinė"), "ˋtʲeksstʲɪnʲee")
        XCTAssertTrue(ipa("tekstas kontekste").components(separatedBy: "ss").count == 3)
        XCTAssertEqual(ipa("WhatsApp"), "votˈsaːp")
        XCTAssertEqual(p.phonemize("ŽŪM"), p.phonemize("ž ū em"))
        // kirčiai, parašyti tekste
        XCTAssertEqual(ipa("dovìlė"), ipa("Dovilė"))
        XCTAssertEqual(ipa("Dovilė"), "doːˋvʲɪɭee")
        XCTAssertEqual(ipa("kirčiuotà"), "kʲirtɕʲuoˋta")
        XCTAssertEqual(ipa("pasikeĩtė"), "pasiˌkʲeɪtʲee")
        XCTAssertEqual(ipa("gir̃tas"), "ˌɡɪrtas")
        XCTAssertEqual(ipa("ìšvaizda"), ipa("išvaizda"))
    }
}
