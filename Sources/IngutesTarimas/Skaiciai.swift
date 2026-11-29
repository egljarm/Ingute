// Skaičiai žodžiais prieš tarimą.
//
// Jei skaitmenis paduodame eSpeak NG, jis pats juos išplečia ir apeina Ingutės kirčių
// žodyną: „5“ virsta „pʲenkˈɪ“ (neįtemptas ɪ — tarp i ir e, girdisi „penke“), o žodis
// „penki“ per žodyną gauna teisingą „pʲenʲˋkʲi“. Todėl skaičius pirmiausia paverčiame
// žodžiais (vardininku), o žodžiai eina per žodyną kaip visi kiti.
//
// Robertas & Claude, 2026. GPL-3.0.

import Foundation

enum Skaiciai {
    static let vienetai = ["nulis", "vienas", "du", "trys", "keturi", "penki", "šeši", "septyni", "aštuoni", "devyni"]
    static let niolikos = ["dešimt", "vienuolika", "dvylika", "trylika", "keturiolika", "penkiolika",
                           "šešiolika", "septyniolika", "aštuoniolika", "devyniolika"]
    static let desimtys = ["", "", "dvidešimt", "trisdešimt", "keturiasdešimt", "penkiasdešimt",
                           "šešiasdešimt", "septyniasdešimt", "aštuoniasdešimt", "devyniasdešimt"]

    /// Nuo 5 skaitmenų (sąskaitų, telefonų numeriai, kodai) skaitoma po vieną skaitmenį:
    /// „12345“ → „vienas du trys keturi penki“. Iki 4 — skaičius žodžiais („2026“).
    static let maksSkaitmenu = 4

    /// 1…999 žodžiais.
    static func iki999(_ n: Int) -> [String] {
        var z: [String] = []
        let simtai = n / 100, liekana = n % 100
        if simtai == 1 { z.append("šimtas") } else if simtai > 1 { z += [vienetai[simtai], "šimtai"] }
        if liekana >= 20 {
            z.append(desimtys[liekana / 10])
            if liekana % 10 > 0 { z.append(vienetai[liekana % 10]) }
        } else if liekana >= 10 {
            z.append(niolikos[liekana - 10])
        } else if liekana > 0 {
            z.append(vienetai[liekana])
        }
        return z
    }

    /// tūkstantis / tūkstančiai / tūkstančių pagal skaičių prieš jį.
    static func forma(_ n: Int, _ vienaskaita: String, _ daugiskaita: String, _ kilmininkas: String) -> String {
        let paskutiniai = n % 100, paskutinis = n % 10
        if paskutinis == 0 || (10...19).contains(paskutiniai) { return kilmininkas }
        return paskutinis == 1 ? vienaskaita : daugiskaita
    }

    /// 0…999 999 999 žodžiais (vardininku).
    static func zodziais(_ n: Int) -> String {
        if n == 0 { return vienetai[0] }
        var z: [String] = []
        let milijonai = n / 1_000_000, tukstanciai = (n / 1_000) % 1_000, likutis = n % 1_000
        if milijonai > 0 {
            if milijonai > 1 { z += iki999(milijonai) }
            z.append(forma(milijonai, "milijonas", "milijonai", "milijonų"))
        }
        if tukstanciai > 0 {
            if tukstanciai > 1 { z += iki999(tukstanciai) }
            z.append(forma(tukstanciai, "tūkstantis", "tūkstančiai", "tūkstančių"))
        }
        z += iki999(likutis)
        return z.joined(separator: " ")
    }

    /// Skaitmenų seka žodžiais: „05“ → „nulis penki“, „1950“ → „tūkstantis devyni šimtai penkiasdešimt“.
    static func tekstu(_ skaitmenys: Substring) -> String {
        // „00“, „000“ — tiek nulių, kiek parašyta (testuotojai, 2026-11-25; anksčiau buvo vienas).
        let poVienaSkaitmeni = skaitmenys.count > maksSkaitmenu || (skaitmenys.count > 1 && skaitmenys.hasPrefix("0"))
        if poVienaSkaitmeni || Int(skaitmenys) == nil {
            return skaitmenys.compactMap { $0.wholeNumberValue.map { vienetai[$0] } }.joined(separator: " ")
        }
        return zodziais(Int(skaitmenys)!)
    }

    private static let desimtaine = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\d])(\d+),(\d+)(?![\p{L}\d])"#)
    private static let taskasTarpSkaitmenu = try! NSRegularExpression(pattern: #"(?<=\d)\.(?=\d)"#)
    // Skaičius, prilipęs prie raidės („5as“, „A4“) ar su galūne per brūkšnelį („5-as“),
    // paliekamas eSpeak NG — ten reikia kelintinių skaitvardžių.
    private static let skaicius = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\d])\d+(?![\p{L}\d]|-\p{L})"#)

    // Didžiosios raidės, prilipusios prie skaičiaus („LT123456…“, „LT12“, „A4“), atskiriamos:
    // raidės tariamos kaip santrumpa, skaičius — kaip skaičius.
    private static let raidesPrieSkaiciaus = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\d])(\p{Lu}{1,3})(\d+)(?![\p{L}\d])"#)

    // Sąskaitos numeris („LT12 3456 7890 1234 5678“, ir be tarpų) ar kortelės numeris (3+ grupės
    // po 4 skaitmenis) — visi skaitmenys po vieną.
    private static let saskaita = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\d])(?:(\p{Lu}{2})(\d{2})((?:\s?\d{4}){2,}(?:\s?\d{1,3})?)|(\d{4}(?:\s\d{4}){2,}))(?![\p{L}\d])"#)

    static func poViena(_ s: Substring) -> String {
        s.compactMap { $0.wholeNumberValue.map { vienetai[$0] } }.joined(separator: " ")
    }

    // Laikas su sekundėmis ar dalimis („12:30:15“, „00:00:000“, „00:00::000“): dalys per kablelį,
    // kitaip skaičiai sulipdavo į vieną žodį („dvylikatrisdešimt…“).
    private static let laikas = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\d:])\d{1,2}(?::+\d{1,3}){2,3}(?![\p{L}\d:])"#)
    // Skaičius tarp brūkšnelio, pasvirojo brūkšnio ir pan. („3-4“, „1/2“) — atskiriame tarpais.
    private static let skaiciusPrieZenklo = try! NSRegularExpression(pattern: #"(?<=\d)([\-–/+×=])(?=\d)"#)

    // Telefono numeris: „+370 (623) 45 435“, „(0 604) 47 467“, „8 600 12345“ — skaitmenų grupės per
    // tarpą, brūkšnelį, skliaustus, gal su „+“ priekyje.
    private static let numerisKandidatas = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\d+])\+?\s*\(?\s*\d[\d\s\-()]*\d\)?(?![\p{L}\d])"#)
    // Tūkstančių skyrikliai („1 000 000“, „12 500“) — tai suma, ne numeris.
    private static let tukstanciai = try! NSRegularExpression(pattern: #"^\d{1,3}(?: \d{3})+$"#)
    private static let suma = try! NSRegularExpression(pattern: #"(?<![\p{L}\d])\d{1,3}(?: \d{3}){1,2}(?![\p{L}\d])"#)

    /// Telefono numeris skaitmenimis, grupės per kablelį (trumpa pauzė), „+“ — „plius“.
    /// Nil, jei tai ne numeris.
    static func telefonoNumeris(_ s: Substring) -> String? {
        let tekstas = s.trimmingCharacters(in: .whitespaces)
        let skaitmenu = tekstas.filter(\.isNumber).count
        let suPliusu = tekstas.hasPrefix("+"), suSkliaustais = tekstas.contains("(")
        let grupes = tekstas.split(whereSeparator: { !$0.isNumber })
        guard grupes.count >= 2, skaitmenu >= 7 || ((suPliusu || suSkliaustais) && skaitmenu >= 5) else { return nil }
        if !suPliusu && !suSkliaustais && tukstanciai.firstMatch(in: tekstas, range: NSRange(tekstas.startIndex..., in: tekstas)) != nil {
            return nil
        }
        return (suPliusu ? "plius " : "") + grupes.map { poViena($0) }.joined(separator: ", ")
    }

    // MARK: Valiutos ir kiti ženklai (€, $, £, %, °)
    //
    // Kitus ženklus tarimas išmeta, todėl „5 €“ skambėdavo tik „penki“. Ženklą visada perskaitome
    // žodžiu, nepriklausomai nuo VoiceOver'io skyrybos nustatymo, ir derinam su skaičiumi:
    // „1 €“ — euras, „5 €“ — eurai, „10 €“ — eurų, „12,50 €“ — dvylika eurų penkiasdešimt centų.

    struct Zenklas {
        let simbolis: String
        let formos: (String, String, String)          // vienas, keli, daug (dgs. kilmininkas)
        let trupmenai: String                         // po dešimtainės trupmenos: vns. kilmininkas
        let smulkus: (String, String, String)?        // centai, kai po kablelio du skaitmenys
        let vienas: String                            // ženklas be skaičiaus
    }

    static let zenklai: [Zenklas] = [
        Zenklas(simbolis: "€", formos: ("euras", "eurai", "eurų"), trupmenai: "euro",
                smulkus: ("centas", "centai", "centų"), vienas: "euras"),
        Zenklas(simbolis: "$", formos: ("doleris", "doleriai", "dolerių"), trupmenai: "dolerio",
                smulkus: ("centas", "centai", "centų"), vienas: "doleris"),
        Zenklas(simbolis: "£", formos: ("svaras", "svarai", "svarų"), trupmenai: "svaro",
                smulkus: ("pensas", "pensai", "pensų"), vienas: "svaras"),
        Zenklas(simbolis: "%", formos: ("procentas", "procentai", "procentų"), trupmenai: "procento",
                smulkus: nil, vienas: "procentai"),
        Zenklas(simbolis: "°", formos: ("laipsnis", "laipsniai", "laipsnių"), trupmenai: "laipsnio",
                smulkus: nil, vienas: "laipsniai"),
    ]

    /// Skaičius su ženklu: „5“ + € → „penki eurai“, „12,50“ → „dvylika eurų penkiasdešimt centų“,
    /// „3,5“ + % → „trys kablelis penki procento“. Suma visada žodžiais, ne po skaitmenį.
    static func suZenklu(sveikoji: String, trupmena: String?, _ z: Zenklas) -> String {
        let skaitmenys = sveikoji.filter(\.isNumber)
        let n = Int(skaitmenys) ?? 0
        let zodziu = skaitmenys.count <= 9 ? zodziais(n) : poViena(Substring(skaitmenys))
        guard let tr = trupmena, !tr.isEmpty, Int(tr) != 0 else {
            return zodziu + " " + forma(n, z.formos.0, z.formos.1, z.formos.2)
        }
        if let smulkus = z.smulkus, tr.count == 2, let c = Int(tr) {
            return zodziu + " " + forma(n, z.formos.0, z.formos.1, z.formos.2) + " "
                + zodziais(c) + " " + forma(c, smulkus.0, smulkus.1, smulkus.2)
        }
        return zodziu + " kablelis " + tekstu(Substring(tr)) + " " + z.trupmenai
    }

    // „3,27 eur“, „3,27 EUR“, „EUR 3,27“, „5 Eur.“ — tas pats kaip „€“.
    // Taškas po „Eur.“ nuimamas tik sakinio viduryje (toliau eina mažoji raidė), kitaip jis — sakinio galas.
    private static let eurPo = try! NSRegularExpression(pattern: #"(\d)(\s?)(?:EUR|Eur|eur)(?:\.(?=\s+\p{Ll}))?(?!\p{L})"#)
    private static let eurPries = try! NSRegularExpression(pattern: #"(?<![\p{L}\d])(?:EUR|Eur|eur)\.?\s?(?=\d)"#)

    static func valiutos(_ tekstas: String) -> String {
        var tekstas = tekstas
        if tekstas.range(of: "eur", options: .caseInsensitive) != nil {
            tekstas = eurPo.stringByReplacingMatches(in: tekstas, range: NSRange(tekstas.startIndex..., in: tekstas), withTemplate: "$1$2€")
            tekstas = eurPries.stringByReplacingMatches(in: tekstas, range: NSRange(tekstas.startIndex..., in: tekstas), withTemplate: "€ ")
        }
        guard zenklai.contains(where: { tekstas.contains($0.simbolis) }) else { return tekstas }
        var t = tekstas
        for z in zenklai where t.contains(z.simbolis) {
            let s = NSRegularExpression.escapedPattern(for: z.simbolis)
            let skaicius = #"(\d{1,3}(?: \d{3})+|\d+)(?:[,.](\d{1,2}))?"#
            // „°C“, „°F“ — raidę po laipsnio ženklo praleidžiame.
            let poZenklo = z.simbolis == "°" ? #"\s?[CF]?(?!\p{L})"# : ""
            // „5 €“, „5€“ ir „€5“, „€ 12,50“.
            for sablonas in [#"(?<![\p{L}\d])"# + skaicius + #"\s?"# + s + poZenklo,
                             s + #"\s?"# + skaicius + #"(?![\d])"#] {
                let re = try! NSRegularExpression(pattern: sablonas)
                for m in re.matches(in: t, range: NSRange(t.startIndex..., in: t)).reversed() {
                    guard let visa = Range(m.range, in: t), let sv = Range(m.range(at: 1), in: t) else { continue }
                    let tr = Range(m.range(at: 2), in: t).map { String(t[$0]) }
                    t.replaceSubrange(visa, with: suZenklu(sveikoji: String(t[sv]), trupmena: tr, z))
                }
            }
            // Ženklas be skaičiaus.
            t = t.replacingOccurrences(of: z.simbolis, with: " " + z.vienas + " ")
        }
        return t
    }

    // MARK: Minusas ir kelintiniai

    // „-5“, „−12 °C“, „–3“ — minusas prieš skaičių (orai). Ne tarp skaičių („3-4“, datos) ir ne po raidės.
    private static let minusas = try! NSRegularExpression(pattern: #"(?<![\p{L}\d\-−–])[\-−–](?=\d)"#)

    // „60-ojo“, „5-asis“, „1990-ųjų“, „3-iosios“ — kelintinis: paskutinis žodis virsta kelintinio kamienu,
    // galūnė prilipdoma. Tik žinomos galūnės: „5-ių“, „3-jų“ — kiekiniai (penkių, trijų), jų neliečiam.
    private static let kelintinesGalunes = [
        "asis", "oji", "ojo", "osios", "ajam", "ajai", "ąjį", "ąją", "uoju", "ąja", "ajame", "ojoje",
        "ieji", "ųjų", "iesiems", "osioms", "uosius", "ąsias", "aisiais", "osiomis", "uosiuose", "osiose",
        "as", "a", "o", "os", "ą", "ame", "oje", "am",
        "iasis", "ioji", "iojo", "iosios", "iajam", "iajai", "iąjį", "iąją", "iuoju", "iąja", "iajame", "iojoje",
        "ias", "ia", "io", "ios", "ią", "iame", "ioje",
    ]
    private static let kelintinis = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\d])(\d{1,4})\s?[\-–]\s?("# + kelintinesGalunes.sorted { $0.count > $1.count }.joined(separator: "|") + #")(?![\p{L}\d])"#)

    private static let skaiciusPriesRaides = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\d])(\d+)(\p{L}{1,4})(?![\p{L}\d])"#)

    static let kelintiniuKamienai: [String: String] = [
        "vienas": "pirm", "du": "antr", "trys": "treči", "keturi": "ketvirt", "penki": "penkt", "šeši": "šešt",
        "septyni": "septint", "aštuoni": "aštunt", "devyni": "devint", "dešimt": "dešimt",
        "šimtas": "šimt", "šimtai": "šimt", "tūkstantis": "tūkstant", "tūkstančiai": "tūkstant",
    ]

    /// „60“ + „ojo“ → „šešiasdešimtojo“, „3“ + „iasis“ → „trečiasis“, „21“ + „ojo“ → „dvidešimt pirmojo“.
    static func kelintinis(_ n: Int, _ galune: String) -> String? {
        var zodziai = zodziais(n).components(separatedBy: " ")
        guard let paskutinis = zodziai.last else { return nil }
        var kamienas: String
        if let k = kelintiniuKamienai[paskutinis] {
            kamienas = k
        } else if paskutinis.hasSuffix("lika") || paskutinis.hasSuffix("dešimt") {
            kamienas = paskutinis.hasSuffix("lika") ? String(paskutinis.dropLast()) + "t" : paskutinis
        } else {
            return nil
        }
        var g = galune
        if kamienas == "treči" && g.hasPrefix("ie") {
            kamienas = "tret"                              // tretieji, tretiesiems
        } else if kamienas.hasSuffix("i") {
            if g.hasPrefix("i") { g.removeFirst() }       // treči + iasis → trečiasis
        } else if g.hasPrefix("i") && !g.hasPrefix("ie") {
            g.removeFirst()                                // penkt + iasis → penktasis
        }
        zodziai[zodziai.count - 1] = kamienas + g
        return zodziai.joined(separator: " ")
    }

    // Data „2026-11-25“, „2026.11.25“, „2026/11/25“: tik metai 1900–2099, mėnuo 01–12, diena 01–31,
    // kad telefono numeris niekada nebūtų palaikytas data. Anksčiau ją skaitė kaip telefoną po skaitmenį.
    private static let data = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\d\-./+])((?:19|20)\d{2})([\-./])(0[1-9]|1[0-2])\2(0[1-9]|[12]\d|3[01])(?![\p{L}\d]|[\-/]\d|\.\d)"#)
    static let menesiai = ["sausio", "vasario", "kovo", "balandžio", "gegužės", "birželio", "liepos",
                           "rugpjūčio", "rugsėjo", "spalio", "lapkričio", "gruodžio"]

    /// „2026-11-25“ → „du tūkstančiai dvidešimt šeši, vienuolika, dvidešimt penki“: tik tai, kas
    /// parašyta, be „metų“ ir mėnesio pavadinimo (Eglė, 2026-11-25). „03“ → „nulis trys“.
    static func datosTekstas(_ metai: Substring, _ menuo: Substring, _ diena: Substring) -> String {
        [tekstu(metai), tekstu(menuo), tekstu(diena)].joined(separator: ", ")
    }

    // VoiceOver pats pakeičia „-“ prieš skaičių žodžiu „minusas“ — sakome „minus“.
    private static let minusasZodis = try! NSRegularExpression(pattern: #"(?<!\p{L})([Mm])inusas(?=\s*\d)"#)

    /// Tekste visus atskirus skaičius pakeičia žodžiais.
    // Skaičius, prilipęs prie raidžių iš abiejų pusių ar viduryje kodo („TWK8613P“, „float64“, „436E20“,
    // „f30b0a9560523b“), ar per brūkšnelį po raidžių („KN-23“). Tokių nepagaudavo nė viena taisyklė, juos
    // skaitė eSpeak: skaičius sulipdytas į vieną žodį, kirtis savas, šešiasdešimt kaip „šę́šiaždešimt“
    // (žurnalas 2026-11-27…28). Dabar skaičius atskiriamas tarpu ir eina per žodyną kaip visi.
    private static let raideSkaicius = try! NSRegularExpression(pattern: #"(?<=\p{L})(?:[\-–])?(?=\d)"#)
    private static let skaiciusRaides = try! NSRegularExpression(pattern: #"(?<=\d)(\p{L}+)"#)

    static func atskirkPrilipusius(_ tekstas: String) -> String {
        var t = tekstas
        for m in skaiciusRaides.matches(in: t, range: NSRange(t.startIndex..., in: t)).reversed() {
            guard let r = Range(m.range(at: 1), in: t) else { continue }
            // „5as“, „3iosios“ — kelintinis be brūkšnelio lieka eSpeak (jei po jo ne skaitmuo).
            if kelintinesGalunes.contains(String(t[r])), r.upperBound == t.endIndex || !t[r.upperBound].isNumber { continue }
            t.insert(" ", at: r.lowerBound)
        }
        return raideSkaicius.stringByReplacingMatches(in: t, range: NSRange(t.startIndex..., in: t), withTemplate: " ")
    }

    static func isplesk(_ tekstas: String) -> String {
        var tekstas = tekstas
        if tekstas.contains(where: \.isNumber) {
            for m in data.matches(in: tekstas, range: NSRange(tekstas.startIndex..., in: tekstas)).reversed() {
                guard let visa = Range(m.range, in: tekstas), let me = Range(m.range(at: 1), in: tekstas),
                      let mn = Range(m.range(at: 3), in: tekstas), let dn = Range(m.range(at: 4), in: tekstas) else { continue }
                tekstas.replaceSubrange(visa, with: datosTekstas(tekstas[me], tekstas[mn], tekstas[dn]))
            }
            tekstas = minusasZodis.stringByReplacingMatches(
                in: tekstas, range: NSRange(tekstas.startIndex..., in: tekstas), withTemplate: "$1inus")
            tekstas = minusas.stringByReplacingMatches(
                in: tekstas, range: NSRange(tekstas.startIndex..., in: tekstas), withTemplate: "minus ")
            for m in kelintinis.matches(in: tekstas, range: NSRange(tekstas.startIndex..., in: tekstas)).reversed() {
                guard let visa = Range(m.range, in: tekstas), let sk = Range(m.range(at: 1), in: tekstas),
                      let gal = Range(m.range(at: 2), in: tekstas), let n = Int(tekstas[sk]), n > 0,
                      let zodis = kelintinis(n, String(tekstas[gal])) else { continue }
                tekstas.replaceSubrange(visa, with: zodis)
            }
        }
        if tekstas.contains(where: \.isNumber) {
            // „60g“, „5G“ — skaičius ir raidės atskirai (raidės lieka kaip parašyta, vienetų neverčiam).
            // Anksčiau tokį skaičių skaitė eSpeak ir sulipdydavo („šešiasdešimtg“).
            for m in skaiciusPriesRaides.matches(in: tekstas, range: NSRange(tekstas.startIndex..., in: tekstas)).reversed() {
                // Galūnė tik mažosiomis: „31A“, „5AS“ — kodas, ne kelintinis (anksčiau „31A“ skaitė eSpeak).
                guard let r = Range(m.range(at: 2), in: tekstas),
                      !kelintinesGalunes.contains(String(tekstas[r])) else { continue }
                tekstas.insert(" ", at: r.lowerBound)
            }
        }
        tekstas = valiutos(tekstas)
        guard tekstas.contains(where: \.isNumber) else { return tekstas }
        var t = tekstas
        // 1. Sąskaitų ir kortelių numeriai.
        for m in saskaita.matches(in: t, range: NSRange(t.startIndex..., in: t)).reversed() {
            guard let visa = Range(m.range, in: t) else { continue }
            if let raides = Range(m.range(at: 1), in: t), let kontrolinis = Range(m.range(at: 2), in: t),
               let likusi = Range(m.range(at: 3), in: t) {
                t.replaceSubrange(visa, with: t[raides] + " " + poViena(t[kontrolinis]) + " " + poViena(t[likusi]))
            } else if let grupes = Range(m.range(at: 4), in: t) {
                t.replaceSubrange(visa, with: poViena(t[grupes]))
            }
        }
        // 2. Telefono numeriai.
        for m in numerisKandidatas.matches(in: t, range: NSRange(t.startIndex..., in: t)).reversed() {
            guard let r = Range(m.range, in: t), let numeris = telefonoNumeris(t[r]) else { continue }
            let tarpasPries = t[r].first?.isWhitespace == true ? " " : ""
            t.replaceSubrange(r, with: tarpasPries + numeris)
        }
        // 3. „1 000 000“, „12 500“ — viena suma žodžiais.
        for m in suma.matches(in: t, range: NSRange(t.startIndex..., in: t)).reversed() {
            guard let r = Range(m.range, in: t), let n = Int(t[r].filter(\.isNumber)) else { continue }
            t.replaceSubrange(r, with: zodziais(n))
        }
        // 4. Laikas su sekundėmis, skaičiai per brūkšnelį.
        for m in laikas.matches(in: t, range: NSRange(t.startIndex..., in: t)).reversed() {
            guard let r = Range(m.range, in: t) else { continue }
            let dalys = t[r].split(separator: ":", omittingEmptySubsequences: true)
            t.replaceSubrange(r, with: dalys.map { tekstu($0) }.joined(separator: ", "))
        }
        t = skaiciusPrieZenklo.stringByReplacingMatches(in: t, range: NSRange(t.startIndex..., in: t), withTemplate: " $1 ")
        t = raidesPrieSkaiciaus.stringByReplacingMatches(
            in: t, range: NSRange(t.startIndex..., in: t), withTemplate: "$1 $2")
        t = atskirkPrilipusius(t)
        t = desimtaine.stringByReplacingMatches(
            in: t, range: NSRange(t.startIndex..., in: t), withTemplate: "$1 kablelis $2")
        t = taskasTarpSkaitmenu.stringByReplacingMatches(
            in: t, range: NSRange(t.startIndex..., in: t), withTemplate: " ")
        for atitikmuo in skaicius.matches(in: t, range: NSRange(t.startIndex..., in: t)).reversed() {
            guard let ribos = Range(atitikmuo.range, in: t) else { continue }
            t.replaceSubrange(ribos, with: tekstu(t[ribos]))
        }
        return t
    }
}
