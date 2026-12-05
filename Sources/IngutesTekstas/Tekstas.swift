// Ingutė iOS — tekstas prieš sintezę: SSML valymas ir skaidymas į trumpus gabalus.
// Gabalai reikalingi garso plėtiniui: atmintis auga su sintezuojamo garso trukme
// (pamatuota Apple Silicon: ~20 MB + ~7 MB už garso sekundę), todėl vienam modelio
// kvietimui duodama ne daugiau kaip ~100 fonemų id.
//
// Robertas & Claude, 2026. GPL-3.0.

import Foundation

public enum SSML {
    /// Iš SSML (ar paprasto teksto) padaro paprastą tekstą: išmeta žymes, iššifruoja
    /// XML simbolius, suvienodina tarpus.
    private static let pastraiposPabaiga = try! NSRegularExpression(
        pattern: #"</(?:[\w.-]+:)?p\s*>"#, options: .caseInsensitive)
    private static let tusciaEilute = try! NSRegularExpression(pattern: #"\n[ \t]*\n+"#)

    public static func paprastasTekstas(_ ssml: String, islaikytiPastraipas: Bool = false) -> String {
        let tekstas = islaikytiPastraipas
            ? pastraiposPabaiga.stringByReplacingMatches(
                in: ssml, range: NSRange(ssml.startIndex..., in: ssml), withTemplate: "\n\n")
            : ssml
        var out = ""
        out.reserveCapacity(ssml.count)
        var zymeje = false
        for ch in tekstas {
            if ch == "<" { zymeje = true; out.append(" "); continue }
            if ch == ">" { zymeje = false; continue }
            if !zymeje { out.append(ch) }
        }
        out = issifruok(out)
        if islaikytiPastraipas {
            out = out.replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
            for atitikmuo in tusciaEilute.matches(in: out, range: NSRange(out.startIndex..., in: out)).reversed() {
                guard let riba = Range(atitikmuo.range, in: out),
                      let paskutinis = out[..<riba.lowerBound].last(where: { !$0.isWhitespace }) else { continue }
                let galas = ".!?…".contains(paskutinis) ? " " : ". "
                out.replaceSubrange(riba, with: galas)
            }
        }
        let dalys = out.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" || $0 == "\r" })
        return dalys.joined(separator: " ")
    }

    /// Mac sistema angliška (lietuvių macOS neturi), tad VoiceOver rašant ženklą Ingutei atsiunčia jo
    /// anglišką pavadinimą („comma“, „question mark“). Kai visa užklausa — vien toks pavadinimas,
    /// grąžinamas lietuviškas. Įprastas tekstas su žodžiu „period“ neliečiamas. Eglė, 2026-12-05.
    static let zenkluVardai: [String: String] = [
        "comma": "kablelis", "period": "taškas", "full stop": "taškas", "dot": "taškas",
        "question mark": "klaustukas", "exclamation mark": "šauktukas", "exclamation point": "šauktukas",
        "exclam": "šauktukas", "colon": "dvitaškis", "semicolon": "kabliataškis",
        "hyphen": "brūkšnelis", "dash": "brūkšnys", "en dash": "brūkšnys", "em dash": "ilgas brūkšnys",
        "minus": "minusas", "apostrophe": "apostrofas", "single quote": "apostrofas",
        "right single quote": "apostrofas", "left single quote": "apostrofas",
        "quote": "kabutės", "double quote": "kabutės", "quotation mark": "kabutės",
        "left double quote": "kairiosios kabutės", "right double quote": "dešiniosios kabutės",
        "left quote": "kairiosios kabutės", "right quote": "dešiniosios kabutės",
        "left paren": "kairysis skliaustas", "right paren": "dešinysis skliaustas",
        "left parenthesis": "kairysis skliaustas", "right parenthesis": "dešinysis skliaustas",
        "open paren": "kairysis skliaustas", "close paren": "dešinysis skliaustas",
        "left bracket": "kairysis laužtinis skliaustas", "right bracket": "dešinysis laužtinis skliaustas",
        "left brace": "kairysis riestinis skliaustas", "right brace": "dešinysis riestinis skliaustas",
        "slash": "pasvirasis brūkšnys", "backslash": "atvirkštinis pasvirasis brūkšnys",
        "vertical bar": "vertikali linija", "pipe": "vertikali linija",
        "at": "eta", "at sign": "eta", "ampersand": "ir ženklas", "asterisk": "žvaigždutė",
        "underscore": "apatinis brūkšnys", "plus": "pliusas", "equals": "lygu", "equal sign": "lygu",
        "percent": "procentas", "dollar": "doleris", "dollar sign": "doleris", "euro": "euras", "euro sign": "euras",
        "number sign": "grotelės", "hash": "grotelės", "tilde": "tildė", "caret": "stogelis",
        "less than": "mažiau", "greater than": "daugiau", "ellipsis": "daugtaškis", "space": "tarpas",
        "new line": "nauja eilutė", "newline": "nauja eilutė", "tab": "tabuliacija",
        "bullet": "ženkliukas", "degree": "laipsnis", "degrees": "laipsnis",
        "grave accent": "kairinis kirtis", "acute accent": "dešininis kirtis",
        // VoiceOver kai kuriuos ženklus atsiunčia pačius, be pavadinimo, o tarimas juos išmeta (tyla).
        "#": "grotelės", "*": "žvaigždutė", "@": "eta", "&": "ir ženklas", "%": "procentas", "$": "doleris",
        "€": "euras", "+": "pliusas", "=": "lygu", "/": "pasvirasis brūkšnys", "\\": "atvirkštinis pasvirasis brūkšnys",
        "_": "apatinis brūkšnys", "~": "tildė", "^": "stogelis", "<": "mažiau", ">": "daugiau", "|": "vertikali linija",
        "(": "kairysis skliaustas", ")": "dešinysis skliaustas", "[": "kairysis laužtinis skliaustas",
        "]": "dešinysis laužtinis skliaustas", "{": "kairysis riestinis skliaustas", "}": "dešinysis riestinis skliaustas",
        ",": "kablelis", ".": "taškas", "?": "klaustukas", "!": "šauktukas", ":": "dvitaškis", ";": "kabliataškis",
        "-": "brūkšnelis", "–": "brūkšnys", "—": "ilgas brūkšnys", "'": "apostrofas", "’": "apostrofas",
        "\"": "kabutės", "„": "kabutės", "“": "kabutės", "”": "kabutės", "…": "daugtaškis", "°": "laipsnis",
        "§": "paragrafas", "•": "ženkliukas",
    ]

    public static func lietuviskasZenkloVardas(_ tekstas: String) -> String? {
        let raktas = tekstas.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return zenkluVardai[raktas]
    }

    static func issifruok(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = ""
        var i = s.startIndex
        while i < s.endIndex {
            if s[i] == "&", let kab = s[i...].firstIndex(of: ";"), s.distance(from: i, to: kab) <= 10 {
                let vardas = String(s[s.index(after: i)..<kab])
                var pakaitas: String?
                switch vardas {
                case "amp": pakaitas = "&"
                case "lt": pakaitas = "<"
                case "gt": pakaitas = ">"
                case "quot": pakaitas = "\""
                case "apos": pakaitas = "'"
                default:
                    if vardas.hasPrefix("#x"), let v = UInt32(vardas.dropFirst(2), radix: 16), let u = Unicode.Scalar(v) {
                        pakaitas = String(Character(u))
                    } else if vardas.hasPrefix("#"), let v = UInt32(vardas.dropFirst(1)), let u = Unicode.Scalar(v) {
                        pakaitas = String(Character(u))
                    }
                }
                if let p = pakaitas {
                    out += p
                    i = s.index(after: kab)
                    continue
                }
            }
            out.append(s[i])
            i = s.index(after: i)
        }
        return out
    }
}

public enum Skaidymas {
    /// Kiek fonemų telpa į `maksID` modelio id (Piper: ^ _ (f _)* $ ⇒ 2n + 3).
    public static func fonemuRiba(maksID: Int) -> Int {
        max(1, (maksID - 3) / 2)
    }

    /// Vieno sakinio fonemas (NFD, po vieną simbolį, su tarpais ir skyryba) suskaido į gabalus,
    /// kurių kiekvienam modelio id ne daugiau `maksID`. Kerpama pirmiausia po kablelio,
    /// dvitaškio ar kabliataškio, paskui ties tarpu (žodžio riba), tik kraštutiniu atveju — bet kur.
    /// `maksPirmoID` — atskira (paprastai mažesnė) riba pirmam gabalui: trumpą gabalą modelis
    /// sugeneruoja greičiau, todėl balsas prakalba anksčiau, o likę gabalai lieka ilgi ir tolygūs.
    /// Trumpas pirmas gabalas kerpamas tik po skyrybos ženklo: kiekvienas gabalas intonaciją
    /// pradeda iš naujo (aukščiau), o po kablelio pauzė vis tiek yra. Jei ženklo nėra, pirmas
    /// gabalas lieka įprasto ilgio.
    public static func gabalai(_ fonemos: [String], maksID: Int = 100, maksPirmoID: Int? = nil,
                               vengtiTrumpuGabalu: Bool = false) -> [[String]] {
        let bendraRiba = fonemuRiba(maksID: maksID)
        let pirmaRiba = maksPirmoID.map { min(fonemuRiba(maksID: $0), bendraRiba) } ?? bendraRiba
        var likutis = apkirpk(fonemos[...])
        var rez: [[String]] = []
        while !likutis.isEmpty {
            var riba = rez.isEmpty ? pirmaRiba : bendraRiba
            if rez.isEmpty && pirmaRiba < bendraRiba && likutis.count > pirmaRiba {
                let langas = likutis.prefix(pirmaRiba + 1)
                let yraSkyryba = langas.indices.dropFirst(min(8, langas.count)).contains { j in
                    let f = likutis[j - 1]
                    return (f == "," || f == ":" || f == ";") && likutis[j] == " "
                }
                if !yraSkyryba { riba = bendraRiba }
            }
            if likutis.count <= riba {
                rez.append(Array(likutis))
                break
            }
            let langas = likutis.prefix(riba + 1)
            var kirpti: Int? = nil
            // 1) po skyrybos ženklo, po kurio eina tarpas
            var j = langas.endIndex - 1
            let trumpasPirmas = rez.isEmpty && riba < bendraRiba
            let ankstyviausiaSkyryba = langas.startIndex + (trumpasPirmas ? min(8, riba) : (vengtiTrumpuGabalu ? riba / 2 : 0))
            while j > ankstyviausiaSkyryba {
                let f = likutis[j - 1]
                if (f == "," || f == ":" || f == ";") && likutis[j] == " " {
                    kirpti = j
                    break
                }
                j -= 1
            }
            // 2) ties tarpu
            if kirpti == nil {
                var k = langas.endIndex - 1
                while k > likutis.startIndex {
                    if kirpti != nil && k <= langas.startIndex + riba * 3 / 4 { break }
                    if likutis[k] == " " {
                        if kirpti == nil { kirpti = k }
                        let zodis = likutis[..<k].reversed().prefix { $0 != " " }
                        if !vengtiTrumpuGabalu || zodis.count > 3 || k == langas.startIndex + zodis.count {
                            kirpti = k
                            break
                        }
                    }
                    k -= 1
                }
            }
            let ties = kirpti ?? (likutis.startIndex + riba)
            let gabalas = apkirpk(likutis[likutis.startIndex..<ties])
            if !gabalas.isEmpty { rez.append(Array(gabalas)) }
            likutis = apkirpk(likutis[ties...])
        }
        return rez
    }

    static func apkirpk(_ s: ArraySlice<String>) -> ArraySlice<String> {
        var a = s.startIndex
        var b = s.endIndex
        while a < b && s[a] == " " { a += 1 }
        while b > a && s[b - 1] == " " { b -= 1 }
        return s[a..<b]
    }
}
