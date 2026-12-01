// Lithuanian phonemization: espeak-ng IPA + dictionary-based pitch accent.
//
// A faithful Swift port of phonemize_lithuanian.py (the reference phonemizer
// of the Ingute voice; see its module docstring for the reasoning behind each
// rule). Every function below mirrors the Python function of the same name;
// comments marked "Python:" note the few places where Python would raise an
// exception that the shipped data can never trigger.
//
// The pipeline, per sentence and per word:
//   espeak-ng IPA (one word at a time) -> s for the retroflex s -> stress
//   dictionary (vowel group + pitch accent mark) -> letter names ->
//   vocatives -> sentence IPA -> NFD code points -> Piper phoneme ids.
// The bundled voice also normalizes clock times and selected abbreviations.
//
// Port of piper's Lithuanian phonemizer; GPL-3.0, like piper1-gpl.

import CPijus
import Foundation

public enum LithuanianPhonemizerError: Error, CustomStringConvertible {
    case resourcesNotFound(String)
    case invalidUTF8(String)
    case invalidInteger(file: String, line: Int, text: String)
    case invalidConfig(String)
    case espeakInitializeFailed(String)
    case espeakVoiceNotFound(String)

    public var description: String {
        switch self {
        case .resourcesNotFound(let path): return "resources not found: \(path)"
        case .invalidUTF8(let path): return "not valid UTF-8: \(path)"
        case .invalidInteger(let file, let line, let text):
            return "\(file):\(line): invalid literal for int(): '\(text)'"
        case .invalidConfig(let why): return "voice config: \(why)"
        case .espeakInitializeFailed(let path): return "Failed to initialize espeak-ng (data: \(path))"
        case .espeakVoiceNotFound(let voice): return "Failed to set voice: \(voice)"
        }
    }
}

public final class LithuanianPhonemizer {
    public static let espeakVoice = "lt"

    // Pitch accent marks.
    static let acute: Unicode.Scalar = "\u{02C8}"       // tvirtapradė, espeak primary stress
    static let circumflex: Unicode.Scalar = "\u{02CC}"  // tvirtagalė, espeak secondary stress
    static let grave: Unicode.Scalar = "\u{02CB}"       // trumpinė, phoneme id 166
    static let stressMarks: Set<Unicode.Scalar> = [acute, circumflex, grave]

    /// IPA_VOWELS = "aeiouɑɐɔɛɪʊæøɘəɜ"
    static let ipaVowels: Set<Unicode.Scalar> = [
        "a", "e", "i", "o", "u", "\u{0251}", "\u{0250}", "\u{0254}", "\u{025B}",
        "\u{026A}", "\u{028A}", "\u{00E6}", "\u{00F8}", "\u{0258}", "\u{0259}", "\u{025C}",
    ]
    static let length: Unicode.Scalar = "\u{02D0}"
    /// Symbols that attach to the preceding consonant (palatalization, syllabic l̩).
    static let consonantModifiers: Set<Unicode.Scalar> = ["\u{02B2}", "\u{02B7}", "\u{02B0}", "\u{0329}"]
    static let retroflexS: Unicode.Scalar = "\u{0282}"

    /// _LT_LETTERS without a-z, A-Z (and 0-9, which _WORD_CLEAN adds).
    static let lithuanianLetters: Set<Unicode.Scalar> = [
        "\u{0105}", "\u{010D}", "\u{0119}", "\u{0117}", "\u{012F}", "\u{0161}", "\u{0173}", "\u{016B}", "\u{017E}",
        "\u{0104}", "\u{010C}", "\u{0118}", "\u{0116}", "\u{012E}", "\u{0160}", "\u{0172}", "\u{016A}", "\u{017D}",
    ]
    /// _KEEP_PUNCT = ".,!?:;"
    static let keepPunct: Set<Unicode.Scalar> = [".", ",", "!", "?", ":", ";"]
    /// The lookbehind of _SENTENCE_SPLIT = r"(?<=[.!?…])\s+"
    static let sentenceEnds: Set<Unicode.Scalar> = [".", "!", "?", "\u{2026}"]
    /// _STRIP_DIACRITICS
    static let stripDiacritics: [Unicode.Scalar: Unicode.Scalar] = [
        "\u{0105}": "a", "\u{010D}": "c", "\u{0119}": "e", "\u{0117}": "e", "\u{012F}": "i",
        "\u{0161}": "s", "\u{0173}": "u", "\u{016B}": "u", "\u{017E}": "z",
        "\u{0104}": "A", "\u{010C}": "C", "\u{0118}": "E", "\u{0116}": "E", "\u{012E}": "I",
        "\u{0160}": "S", "\u{0172}": "U", "\u{016A}": "U", "\u{017D}": "Z",
    ]
    static let vocativeOpeners: Set<Unicode.Scalar> = [",", ":", "-", "\u{2013}", "\u{2014}"]
    static let vocativeClosers: Set<Unicode.Scalar> = [",", ".", "!", "?", "\u{2026}"]

    /// espeak-ng is called once per distinct word, and the result is cached
    /// for the life of the phonemizer; once the bound is reached the cache is
    /// simply dropped.
    static let cacheLimit = 250_000

    /// load_dictionary() accepts any third column that is a substring of
    /// STRESS_MARKS (Python `in` on strings); in practice it is one mark.
    static let markTable: [Scalars] = [
        [], [acute], [circumflex], [grave], [acute, circumflex], [circumflex, grave], [acute, circumflex, grave],
    ]

    struct DictionaryEntry: Equatable {
        let group: Int
        let markIndex: UInt8
        var mark: Scalars { LithuanianPhonemizer.markTable[Int(markIndex)] }
    }

    struct LetterEntry {
        let ipa: Scalars
        let prefixes: [Scalars]
    }

    private static let emphasizedWords: Set<String> = ["AR", "AŠ", "BET", "IR", "JIS", "JOS", "MES", "NE", "NU", "TAI", "TU"]

    // Y and Ū are just "y", "ū": lt_ipa_pataisos adds "ilgoji" to the lone letter.
    private static let letterNames: [Character: String] = [
        "A": "a", "Ą": "a nosinė", "B": "bė", "C": "cė", "Č": "čė", "D": "dė",
        "E": "e", "Ę": "e nosinė", "Ė": "ė", "F": "ef", "G": "gė", "H": "ha",
        "I": "i", "Į": "i nosinė", "Y": "y", "J": "jot", "K": "ka",
        "L": "el", "M": "em", "N": "en", "O": "o", "P": "pė", "Q": "ku",
        "R": "er", "S": "es", "Š": "eš", "T": "tė", "U": "u", "Ų": "u nosinė",
        "Ū": "ū", "V": "vė", "W": "dviguba vė", "X": "iks", "Z": "z", "Ž": "ž",
    ]

    // Lookups use NFC keys only (see loadDictionary), so Swift's canonical
    // String equality is the same as Python's code point equality here.
    let dictionary: [String: DictionaryEntry]
    let letters: [String: LetterEntry]
    let vocatives: Set<String>
    private let abbreviations: [String: String]
    /// English words → Lithuanian spelling (lt_angliski.tsv); empty without overrides.
    let english: [String: String]
    /// Stress of those spellings, also used for them with a Lithuanian ending.
    let englishStress: [String: DictionaryEntry]
    /// Out-of-dictionary words: a stressed short u/ɪ gets the short accent (see phonemizeWord).
    let shortAccentForUnknownWords: Bool
    /// Exact pronunciation of a word (lt_ipa_pataisos.tsv), checked before everything else.
    let ipaOverrides: [String: Scalars]

    private static let clockPattern = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\d:])([01]?[0-9]|2[0-3])\s*:\s*([0-5][0-9])(?![\p{L}\d:]|\s*:)"#)
    private static let abbreviationPattern = try! NSRegularExpression(pattern: #"\b\p{L}{2,}\b"#)

    private let phonemeIDMap: [[UInt32]: [Int64]]
    private let padIDs: [Int64]
    private let bosIDs: [Int64]
    private let eosIDs: [Int64]

    private var cache: [String: Scalars] = [:]

    /// Loads the bundled data: the stress dictionary, letter names,
    /// vocatives, the voice config (phoneme_id_map) and the espeak-ng data.
    /// - Parameter resourcesURL: a directory laid out like the bundled
    ///   `Data` (lt_kirciai.tsv, lt_raides.tsv, lt_kreipiniai.tsv,
    ///   lt_LT-ingute-medium.onnx.json, espeak-ng-data/); nil = bundled one.
    public convenience init(resourcesURL: URL? = nil, useOverrides: Bool = true) throws {
        let dir = try resourcesURL ?? LithuanianPhonemizer.bundledResourcesURL()
        try self.init(
            dictionaryURL: dir.appendingPathComponent("lt_kirciai.tsv"),
            lettersURL: dir.appendingPathComponent("lt_raides.tsv"),
            vocativesURL: dir.appendingPathComponent("lt_kreipiniai.tsv"),
            voiceConfigURL: dir.appendingPathComponent("lt_LT-ingute-medium.onnx.json"),
            espeakDataURL: dir.appendingPathComponent("espeak-ng-data", isDirectory: true),
            overridesURL: useOverrides ? dir.appendingPathComponent("lt_kirciai_pataisos.tsv") : nil,
            abbreviationsURL: useOverrides ? dir.appendingPathComponent("lt_santrumpos.tsv") : nil,
            englishURL: useOverrides ? dir.appendingPathComponent("lt_angliski.tsv") : nil,
            ipaOverridesURL: useOverrides ? dir.appendingPathComponent("lt_ipa_pataisos.tsv") : nil)
    }

    /// The Python constructor's parameters, each file passed explicitly.
    public init(
        dictionaryURL: URL,
        lettersURL: URL,
        vocativesURL: URL,
        voiceConfigURL: URL,
        espeakDataURL: URL,
        overridesURL: URL? = nil,
        abbreviationsURL: URL? = nil,
        englishURL: URL? = nil,
        ipaOverridesURL: URL? = nil
    ) throws {
        var exact: [String: Scalars] = [:]
        if let ipaOverridesURL, FileManager.default.fileExists(atPath: ipaOverridesURL.path) {
            for line in try Self.readLines(ipaOverridesURL) where line.first != 0x23 {
                let parts = Self.fields(line)
                if parts.count == 2, !parts[0].isEmpty { exact[parts[0].lowercased()] = parts[1].scalars }
            }
        }
        ipaOverrides = exact
        var entries = try Self.loadDictionary(dictionaryURL)
        if let overridesURL, FileManager.default.fileExists(atPath: overridesURL.path) {
            entries.merge(try Self.loadDictionary(overridesURL)) { _, override in override }
        }
        shortAccentForUnknownWords = overridesURL != nil
        if let englishURL, FileManager.default.fileExists(atPath: englishURL.path) {
            let loaded = try Self.loadEnglish(englishURL)
            english = loaded.words
            englishStress = loaded.stress
            // Stress of the Lithuanian spellings; a real Lithuanian word keeps its own entry.
            entries.merge(loaded.stress) { lithuanian, _ in lithuanian }
        } else {
            english = [:]
            englishStress = [:]
        }
        dictionary = entries
        var expansions: [String: String] = [:]
        if let abbreviationsURL, FileManager.default.fileExists(atPath: abbreviationsURL.path) {
            for line in try Self.readLines(abbreviationsURL) {
                let parts = Self.fields(line)
                if parts.count == 2, !parts[0].hasPrefix("#") {
                    expansions[parts[0]] = parts[1]
                }
            }
        }
        abbreviations = expansions
        letters = try LithuanianPhonemizer.loadLetters(lettersURL)
        vocatives = try LithuanianPhonemizer.loadVocatives(vocativesURL)

        let map = try LithuanianPhonemizer.loadPhonemeIDMap(voiceConfigURL)
        guard let pad = map[LithuanianPhonemizer.key("_")], let bos = map[LithuanianPhonemizer.key("^")], let eos = map[LithuanianPhonemizer.key("$")] else {
            throw LithuanianPhonemizerError.invalidConfig("phoneme_id_map lacks _ ^ $")
        }
        phonemeIDMap = map
        padIDs = pad
        bosIDs = bos
        eosIDs = eos

        let dataDir = espeakDataURL.path
        // Called with options 0 (as piper does), espeak_Initialize() ends the
        // process with exit(1) when it cannot load its phoneme data, so check
        // those files first and throw instead.
        for name in ["phontab", "phonindex", "phondata", "intonations"] {
            let file = espeakDataURL.appendingPathComponent(name).path
            guard FileManager.default.fileExists(atPath: file) else {
                throw LithuanianPhonemizerError.resourcesNotFound(file)
            }
        }
        espeakLock.lock()
        defer { espeakLock.unlock() }
        guard EspeakBridge.initialize(dataDir: dataDir) else {
            throw LithuanianPhonemizerError.espeakInitializeFailed(dataDir)
        }
        guard EspeakBridge.setVoice(LithuanianPhonemizer.espeakVoice) else {
            throw LithuanianPhonemizerError.espeakVoiceNotFound(LithuanianPhonemizer.espeakVoice)
        }
    }

    /// The `Data` folder copied into this module's resource bundle. It sits
    /// in the bundle's resource directory (Contents/Resources on macOS, the
    /// bundle itself on iOS and Linux).
    static func bundledResourcesURL() throws -> URL {
        let bases = [Bundle.module.resourceURL, Bundle.module.bundleURL].compactMap { $0 }
        for base in bases {
            let url = base.appendingPathComponent("Data", isDirectory: true)
            if FileManager.default.fileExists(atPath: url.appendingPathComponent("lt_kirciai.tsv").path) {
                return url
            }
        }
        throw LithuanianPhonemizerError.resourcesNotFound(
            bases.map { $0.appendingPathComponent("Data").path }.joined(separator: ", "))
    }

    // MARK: - Public API

    /// Text -> phonemes (single code points, NFD) grouped by sentence.
    /// Clock times and configured abbreviations are expanded before pronunciation.
    public func phonemize(_ text: String) -> [[String]] {
        var result: [[String]] = []
        // VoiceOver may send decomposed letters (s + combining caron); the dictionary keys are NFC.
        var text = Self.letterDescriptions(text.precomposedStringWithCanonicalMapping)
        // A lone letter with a stress mark (ù, á, ã, ą̃, r̃ — typing echo, reading by character):
        // the letter name and the accent's name, "u su kairiniu kirčiu" (Eglė, 2026-11-26).
        if shortAccentForUnknownWords, let pavadinimas = Self.kirciuotosRaidesVardas(text) {
            text = pavadinimas
        }
        // A lone "į" (typing echo, spelling) is the letter, not the preposition.
        if shortAccentForUnknownWords,
           text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)).lowercased() == "į" {
            text = "i nosinė"
        }
        if shortAccentForUnknownWords { text = Self.dottedAbbreviations(Self.gluedWords(text)) }
        if shortAccentForUnknownWords { text = Self.letterSh(text) }
        if !english.isEmpty { text = englishWords(text) }
        let clock = Self.clockPattern.stringByReplacingMatches(
            in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "$1, $2")
        // Numbers become words so they go through the stress dictionary (see Skaiciai.swift).
        let times = Skaiciai.isplesk(clock)
        var expanded = times
        if !abbreviations.isEmpty {
            for match in Self.abbreviationPattern.matches(in: times, range: NSRange(times.startIndex..., in: times)).reversed() {
                guard let range = Range(match.range, in: expanded) else { continue }
                let word = String(expanded[range])
                if let pronunciation = abbreviationPronunciation(word) {
                    expanded.replaceSubrange(range, with: pronunciation)
                }
            }
        }
        for sentence in Self.splitSentences(Py.strip(expanded.scalars)) {
            if sentence.isEmpty { continue }
            var ipa = phonemizeSentence(sentence)
            if shortAccentForUnknownWords { ipa = Self.doubleSInTekst(Self.longNInAntr(Self.hardTBeforeR(ipa))) }
            if !ipa.isEmpty {
                result.append(Py.nfd(ipa).map { String(scalars: [$0]) })
            }
        }
        return result
    }

    private func abbreviationPronunciation(_ word: String) -> String? {
        if let pronunciation = abbreviations[word] { return pronunciation }
        if Self.emphasizedWords.contains(word) { return word.lowercased() }
        // A word without vowels is spelled out with our letter names in any case: LRT, GPT,
        // and also lowercase "pvz", "žr" — espeak spelled those itself with a soft ʑ for ž/z,
        // heard as "pvje", "jęr" (2026-11-26). Abbreviations with vowels (VMI, ES) are listed in
        // lt_santrumpos.tsv; anything else in capitals (EGLĖ, ŠIAIP, a heading) is an ordinary word.
        if !word.lowercased().contains(where: { Self.lithuanianVowelLetters.contains($0) }) {
            let names = word.uppercased().compactMap { Self.letterNames[$0] }
            return names.count == word.count ? names.joined(separator: " ") : nil
        }
        guard word == word.uppercased(), word != word.lowercased() else { return nil }
        return word.lowercased()
    }


    private static let kircioVardai: [UInt32: String] = [0x300: "su kairiniu kirčiu", 0x301: "su dešininiu kirčiu", 0x303: "su riestiniu kirčiu"]

    /// "ù" → "u su kairiniu kirčiu", "Ą̃" → "a nosinė su riestiniu kirčiu"; nil, jei tai ne viena kirčiuota raidė.
    static func kirciuotosRaidesVardas(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard t.count == 1, let c = t.first else { return nil }
        var pagrindas = ""
        var kirtis: String?
        for s in String(c).decomposedStringWithCanonicalMapping.unicodeScalars {
            if let v = kircioVardai[s.value] { kirtis = kirtis ?? v } else { pagrindas.unicodeScalars.append(s) }
        }
        guard let kirtis else { return nil }
        let raide = pagrindas.precomposedStringWithCanonicalMapping.lowercased()
        guard raide.count == 1, let r = raide.uppercased().first, let vardas = letterNames[r] else { return nil }
        // Raidės, kurių vardą Eglė išsirinko per lt_ipa_pataisos (ą ę ų y ū r g), paliekam pačias.
        let pilnas = ["ą", "ę", "ų", "y", "ū", "r", "g"].contains(raide) ? raide : (raide == "į" ? "i nosinė" : vardas)
        return pilnas + " " + kirtis
    }

    static let lithuanianVowelLetters: Set<Character> = ["a", "ą", "e", "ę", "ė", "i", "į", "y", "o", "u", "ų", "ū"]

    // MARK: - VoiceOver letter descriptions

    /// VoiceOver describes some letters in words ("s su paukščiuku" for š). Say the letter itself.
    private static let letterDescriptionPatterns: [(NSRegularExpression, [Character: String])] = [
        (try! NSRegularExpression(pattern: #"(?<!\p{L})([szcSZC])\s+su\s+paukš(?:č|c)iuku(?:\s+viršuje)?(?!\p{L})"#, options: .caseInsensitive),
         ["s": "š", "z": "ž", "c": "č", "S": "Š", "Z": "Ž", "C": "Č"]),
        (try! NSRegularExpression(pattern: #"(?<!\p{L})([aeiuAEIU])\s+su\s+nosine(?:\s+viršuje)?(?!\p{L})"#, options: .caseInsensitive),
         ["a": "ą", "e": "ę", "i": "į", "u": "ų", "A": "Ą", "E": "Ę", "I": "Į", "U": "Ų"]),
        (try! NSRegularExpression(pattern: #"(?<!\p{L})([eE])\s+su\s+tašku(?:\s+viršuje)?(?!\p{L})"#, options: .caseInsensitive),
         ["e": "ė", "E": "Ė"]),
        (try! NSRegularExpression(pattern: #"(?<!\p{L})([uU])\s+su\s+brūkšn(?:iu|eliu)(?:\s+viršuje)?(?!\p{L})"#, options: .caseInsensitive),
         ["u": "ū", "U": "Ū"]),
    ]

    /// A lone "š" (typing, spelling) is called "eš", not "šė".
    private static let loneSh = try! NSRegularExpression(pattern: #"(?<!\p{L})[šŠ](?!\p{L})"#)
    static func letterSh(_ text: String) -> String {
        guard text.contains("š") || text.contains("Š") else { return text }
        return loneSh.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "eš")
    }

    static func letterDescriptions(_ text: String) -> String {
        guard text.contains(" su ") else { return text }
        var out = text
        for (pattern, map) in letterDescriptionPatterns {
            for m in pattern.matches(in: out, range: NSRange(out.startIndex..., in: out)).reversed() {
                guard let whole = Range(m.range, in: out), let letter = Range(m.range(at: 1), in: out),
                      let c = out[letter].first, let replacement = map[c] else { continue }
                out.replaceSubrange(whole, with: replacement)
            }
        }
        return out
    }

    // MARK: - Hard t before soft r

    /// "tʲrʲ" → "trʲ" (trys, tris, trečias): with the soft t the voice swallowed half of the r,
    /// as if lisping; Eglė picked the hard t by ear (Bandymai/trys_B). A stress mark may sit
    /// between the two ("mʲeɪstʲˋrʲe").
    static func hardTBeforeR(_ ipa: Scalars) -> Scalars {
        let palatal: Unicode.Scalar = "\u{02B2}"
        guard ipa.count >= 4 else { return ipa }
        var out: Scalars = []
        out.reserveCapacity(ipa.count)
        var i = 0
        while i < ipa.count {
            if ipa[i] == "t", i + 1 < ipa.count, ipa[i + 1] == palatal {
                var j = i + 2
                if j < ipa.count, stressMarks.contains(ipa[j]) { j += 1 }
                if j + 1 < ipa.count, ipa[j] == "r", ipa[j + 1] == palatal {
                    out.append("t")
                    i += 2
                    continue
                }
            }
            out.append(ipa[i])
            i += 1
        }
        return out
    }

    /// "ˌantr" → "ˌanntr" (añtras, añtraštė): the circumflex on the mixed diphthong "an" must
    /// lengthen the n; the voice stressed the a instead ("ántraštės", like a Russian accent).
    /// Eglė chose the doubled n by ear (Bandymai/antrastes_E).
    /// "tʲekst" → "tʲeksst" (tekstas, tekstinė, kontekstas): the voice made the s of "kst" so short
    /// it was gone at fast rates; Eglė picked the double s by ear (Bandymai/trukmes_E, 2026-11-25).
    private static let tekstPattern = try! NSRegularExpression(pattern: "tʲeks([ˈˌˋ]?)t")
    static func doubleSInTekst(_ ipa: Scalars) -> Scalars {
        let s = String(scalars: ipa)
        guard s.contains("tʲeks") else { return ipa }
        return tekstPattern.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "tʲekss$1t").scalars
    }

    static func longNInAntr(_ ipa: Scalars) -> Scalars {
        let from: Scalars = [circumflex, "a", "n", "t", "r"], to: Scalars = [circumflex, "a", "n", "n", "t", "r"]
        guard ipa.count >= from.count else { return ipa }
        var out: Scalars = []
        out.reserveCapacity(ipa.count + 2)
        var i = 0
        while i < ipa.count {
            if i + from.count <= ipa.count, Array(ipa[i..<(i + from.count)]) == from {
                out += to
                i += from.count
            } else {
                out.append(ipa[i])
                i += 1
            }
        }
        return out
    }

    // MARK: - Abbreviations with a period

    /// "el. laiškai" → "elektroniniai laiškai": the adjective agrees with the noun.
    private static let electronicEndings: [(String, String)] = [
        ("uose", "iuose"), ("ams", "iams"), ("ais", "iais"), ("as", "is"), ("ui", "iam"),
        ("ai", "iai"), ("us", "ius"), ("o", "io"), ("ą", "į"), ("u", "iu"), ("e", "iame"), ("ų", "ių"),
    ]
    private static let electronicPattern = try! NSRegularExpression(
        pattern: #"(?<!\p{L})[eE]l?\.\s*((?:laišk|pašt)(\p{L}*))"#)
    /// Abbreviations whose period would otherwise end the sentence ("el. laiškai" was read
    /// as two sentences, each with a final fall). A period is kept before a capital letter.
    private static let periodAbbreviations: [(NSRegularExpression, String)] = [
        ("el", "el"), ("pvz", "pavyzdžiui"), ("t\\.\\s*y", "tai yra"), ("kt", "kiti"),
        ("pan", "panašiai"), ("nr", "en er"), ("tel", "telefonas"),
    ].map { (try! NSRegularExpression(pattern: "(?<!\\p{L})\($0.0)\\.(?=\\s)", options: .caseInsensitive), $0.1) }
    private static let periodBeforeCapital = try! NSRegularExpression(pattern: #"^\s+\p{Lu}"#)

    // Skyrybos ženklas be tarpo po jo („laikais.Kitas“, „10,Pirmadienis“, „gausiu.30“, „laikais—tada“)
    // sulipdo du žodžius į vieną, kurio nėra žodyne, todėl kirtį ir skaičius tada spręsdavo eSpeak
    // („laĩkais“, „dʲˈeɕimt“; žurnalas 2026-11-28). Tarpas įterpiamas; adresai ir el. paštas neliečiami.
    private static let gluedPunctuation: [(NSRegularExpression, String)] = [
        (#"(?<=[\p{L}\d])([,;])(?=\p{L})"#, "$1 "),
        (#"(?<=\p{L})([,;])(?=\d)"#, "$1 "),
        (#"(?<=[\p{L}\d])([.!?…:])(?=\p{Lu})"#, "$1 "),
        (#"(?<=\p{L})\.(?=\d)|(?<=\d)\.(?=\p{L})"#, ". "),
        (#"(?<=\p{L})([—–])(?=\p{L})"#, " $1 "),
        (#"(?<=\d)(?=(?:AM|PM|am|pm)(?!\p{L}))"#, " "),   // „01:07AM“ — kitaip laikas neatpažįstamas
    ].map { (try! NSRegularExpression(pattern: $0.0), $0.1) }

    static func gluedWords(_ text: String) -> String {
        guard text.contains(where: { ",;.!?…:—–".contains($0) || $0.isNumber }) else { return text }
        return text.split(separator: " ", omittingEmptySubsequences: false).map { zodis -> String in
            var z = String(zodis)
            if z.contains("@") || z.contains("/") || z.lowercased().contains("www.") { return z }
            for (re, sablonas) in gluedPunctuation {
                z = re.stringByReplacingMatches(in: z, range: NSRange(z.startIndex..., in: z), withTemplate: sablonas)
            }
            return z
        }.joined(separator: " ")
    }

    static func dottedAbbreviations(_ text: String) -> String {
        guard text.contains(".") else { return text }
        var out = text
        for m in electronicPattern.matches(in: out, range: NSRange(out.startIndex..., in: out)).reversed() {
            guard let whole = Range(m.range, in: out), let noun = Range(m.range(at: 1), in: out),
                  let ending = Range(m.range(at: 2), in: out) else { continue }
            // "el. laiškai" → just "laiškai": the long "elektroniniai" lifts the whole phrase
            // (measured: median 200 Hz vs 178 Hz), and a letter is clear without it.
            if out[noun].hasPrefix("laišk") {
                out.replaceSubrange(whole, with: out[noun])
                continue
            }
            guard let adjective = electronicEndings.first(where: { $0.0 == String(out[ending]) })?.1 else { continue }
            out.replaceSubrange(whole, with: "elektronin" + adjective + " " + out[noun])
        }
        for (pattern, expansion) in periodAbbreviations {
            for m in pattern.matches(in: out, range: NSRange(out.startIndex..., in: out)).reversed() {
                guard let range = Range(m.range, in: out) else { continue }
                let after = String(out[range.upperBound...].prefix(3))
                let keepPeriod = periodBeforeCapital.firstMatch(in: after, range: NSRange(after.startIndex..., in: after)) != nil
                out.replaceSubrange(range, with: expansion + (keepPeriod ? "." : ""))
            }
        }
        return out
    }

    // MARK: - English words

    /// A word (brand, app word or slang such as "čbb"), optionally with a Lithuanian ending after an apostrophe.
    private static let englishPattern = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\d])\p{L}[\p{L}0-9\-]*(?:['’][\p{L}]+)?(?![\p{L}\d])"#)

    /// English words from lt_angliski.tsv replaced by their Lithuanian spelling
    /// ("Messenger" → "mesindžer", "iPhone'ui" → "aifonui").
    public func englishWords(_ text: String) -> String {
        var out = text
        for m in Self.englishPattern.matches(in: out, range: NSRange(out.startIndex..., in: out)).reversed() {
            guard let range = Range(m.range, in: out) else { continue }
            let token = out[range]
            var base = Substring(token), ending = ""
            if let apostrophe = token.firstIndex(where: { $0 == "'" || $0 == "’" }) {
                base = token[..<apostrophe]
                ending = String(token[token.index(after: apostrophe)...])
            }
            var key = base.lowercased().replacingOccurrences(of: "-", with: "")
            // „iPhone15“, „Galaxy24“ — angliškas žodis su prilipusiu skaičiumi (skaičių atskiria Skaiciai).
            if english[key] == nil, ending.isEmpty, let d = key.firstIndex(where: \.isNumber),
               key[d...].allSatisfy(\.isNumber), let s = english[String(key[..<d])] {
                out.replaceSubrange(range, with: s + " " + key[d...])
                continue
            }
            if english[key] == nil, ending.isEmpty, dictionary[key] == nil {
                // A Lithuanian ending without an apostrophe ("facebooke", "messengeryje"); never
                // for a word the Lithuanian dictionary knows ("modelis" is not "mode" + "lis").
                for cut in 1...4 where key.count - cut >= 5 {
                    let stem = String(key.dropLast(cut))
                    if let s = english[stem], !s.contains(" ") {
                        ending = String(key.suffix(cut))
                        key = stem
                        break
                    }
                }
            }
            guard let spelling = english[key] else { continue }
            if !ending.isEmpty && spelling.contains(" ") { continue }
            out.replaceSubrange(range, with: spelling + ending)
        }
        return out
    }

    /// Vowel-letter groups of a Lithuanian spelling (adjacent vowel letters form one group).
    static func letterVowelGroups(_ word: String) -> [Range<Int>] {
        let letters = Array(word.lowercased())
        var groups: [Range<Int>] = []
        var i = 0
        while i < letters.count {
            if lithuanianVowelLetters.contains(letters[i]) {
                let start = i
                while i + 1 < letters.count && lithuanianVowelLetters.contains(letters[i + 1]) { i += 1 }
                groups.append(start..<(i + 1))
            }
            i += 1
        }
        return groups
    }

    /// lt_angliski.tsv: `english<TAB>spelling`, the stressed vowel in capitals ("mEsindžer").
    /// Returns the lookup table and the stress entries for the spelled words.
    static func loadEnglish(_ url: URL) throws -> (words: [String: String], stress: [String: DictionaryEntry]) {
        var words: [String: String] = [:]
        var stress: [String: DictionaryEntry] = [:]
        for line in try readLines(url) {
            let parts = fields(line)
            guard parts.count >= 2, !parts[0].hasPrefix("#"), !parts[0].isEmpty else { continue }
            let key = parts[0].lowercased().replacingOccurrences(of: "-", with: "")
            words[key] = parts[1].lowercased()
            for word in parts[1].split(separator: " ") {
                let groups = letterVowelGroups(String(word))
                let letters = Array(word)
                guard let stressed = groups.firstIndex(where: { g in g.contains { letters[$0].isUppercase } }) else { continue }
                var group = String(letters[groups[stressed]]).lowercased()
                let upperAt = groups[stressed].first { letters[$0].isUppercase }! - groups[stressed].lowerBound
                var softened = false
                // "i" before a, o, u only softens the consonant ("čiulpk"): the vowel is what follows.
                if group.count == 2, group.hasPrefix("i"), let v = group.last, "aąoouųū".contains(v) {
                    group = String(v)
                    softened = true
                }
                // A short vowel takes the short accent (trumpinė). In a diphthong a capital on its
                // second letter ("feIsbuk", as in meĩstras) means the circumflex (tvirtagalė), on the
                // first one the acute; long vowels take the acute.
                let markIndex: UInt8 = ["a", "e", "i", "u"].contains(group) ? 3
                    : (!softened && upperAt > 0 ? 2 : 1)
                stress[word.lowercased()] = DictionaryEntry(group: stressed, markIndex: markIndex)
            }
        }
        return (words, stress)
    }

    /// Piper's phonemes_to_ids(): ^ _ (p _)* $ with the voice's phoneme_id_map.
    /// Phonemes missing from the map are skipped, as Piper does (it logs them).
    public func phonemeIDs(_ phonemes: [String]) -> [Int64] {
        var ids = bosIDs + padIDs
        for phoneme in phonemes {
            guard let phonemeIDs = phonemeIDMap[phoneme.unicodeScalars.map(\.value)] else { continue }
            ids += phonemeIDs
            ids += padIDs
        }
        ids += eosIDs
        return ids
    }

    /// Version string of the bundled espeak-ng library.
    public static var espeakVersion: String {
        espeakLock.lock()
        defer { espeakLock.unlock() }
        return EspeakBridge.version()
    }

    // MARK: - Sentences and words

    /// `_SENTENCE_SPLIT.split(text)`: split at every whitespace run that
    /// directly follows . ! ? or …; the run itself is dropped.
    static func splitSentences(_ text: Scalars) -> [Scalars] {
        var sentences: [Scalars] = []
        var current: Scalars = []
        var i = 0
        while i < text.count {
            if Py.isSpace(text[i]) && i > 0 && sentenceEnds.contains(text[i - 1]) {
                while i < text.count && Py.isSpace(text[i]) { i += 1 }
                sentences.append(current)
                current = []
                continue
            }
            current.append(text[i])
            i += 1
        }
        sentences.append(current)
        return sentences
    }

    /// `_WORD_CLEAN.sub("", token)`: keep a-z A-Z Lithuanian letters 0-9.
    static func cleanWord(_ token: Scalars) -> Scalars {
        token.filter { c in
            switch c.value {
            case 0x61...0x7A, 0x41...0x5A, 0x30...0x39: return true
            default: return lithuanianLetters.contains(c)
            }
        }
    }

    /// `"".join(c for c in token if c in _KEEP_PUNCT)`
    static func keptPunctuation(_ token: Scalars) -> Scalars {
        token.filter { keepPunct.contains($0) }
    }

    // MARK: - Stress marks typed in the text

    /// Combining grave, acute and tilde → the accent they stand for.
    private static let typedMarks: [UInt32: Unicode.Scalar] = [0x300: grave, 0x301: acute, 0x303: circumflex]

    /// A word with a typed stress mark (dovìlė, déšinę, gir̃tas, ą̃): the token without the mark,
    /// and the vowel group the accent goes on. A tilde on l, m, n, r (mixed diphthong) goes on
    /// the vowel group right before it. Without a mark nothing changes (cleanWord used to drop
    /// the marked letter, "kirčiuotà" was read "kirčiuot").
    static func typedAccent(_ token: Scalars) -> (token: Scalars, group: Int, mark: Unicode.Scalar)? {
        let text = String(scalars: token)
        guard text.decomposedStringWithCanonicalMapping.unicodeScalars.contains(where: { typedMarks[$0.value] != nil }) else {
            return nil
        }
        var plain = ""
        var letters: [Character] = []
        var marked: (index: Int, mark: Unicode.Scalar)?
        for c in text {
            var base = ""
            var mark: Unicode.Scalar?
            for s in String(c).decomposedStringWithCanonicalMapping.unicodeScalars {
                if let m = typedMarks[s.value] { mark = mark ?? m } else { base.unicodeScalars.append(s) }
            }
            base = base.precomposedStringWithCanonicalMapping
            plain += base
            guard !cleanWord(base.scalars).isEmpty else { continue }
            if let mark, marked == nil { marked = (letters.count, mark) }
            letters.append(contentsOf: base)
        }
        guard let marked else { return nil }
        let groups = letterVowelGroups(String(letters))
        var group = groups.firstIndex(where: { $0.contains(marked.index) })
        if group == nil, marked.mark == circumflex, "lmnrLMNR".contains(letters[marked.index]) {
            group = groups.firstIndex(where: { $0.upperBound == marked.index })
        }
        guard let group else { return nil }
        return (plain.scalars, group, marked.mark)
    }

    func phonemizeSentence(_ sentence: Scalars) -> Scalars {
        var pieces: [Scalars] = []
        var tokens = Py.split(sentence)
        var typed: [(group: Int, mark: Unicode.Scalar)?] = Array(repeating: nil, count: tokens.count)
        for i in tokens.indices {
            if let t = Self.typedAccent(tokens[i]) {
                tokens[i] = t.token
                typed[i] = (t.group, t.mark)
            }
        }
        let words = tokens.map(Self.cleanWord)
        for (i, token) in tokens.enumerated() {
            let word = words[i]
            let punct = Self.keptPunctuation(token)
            if word.isEmpty {
                if !punct.isEmpty && !pieces.isEmpty {
                    pieces[pieces.count - 1] += punct
                }
                continue
            }
            let letterOverride = letterIPA(word, next: i + 1 < words.count ? words[i + 1] : [])
            var ipa: Scalars
            if let letterOverride = letterOverride, !letterOverride.isEmpty {  // `override or ...`
                ipa = letterOverride
            } else if let accent = typed[i] {
                // The writer's own stress mark wins over the dictionary; an exact IPA override
                // still wins over it (ìšvaizda only sounds right as the override).
                ipa = ipaOverrides[String(scalars: Py.lower(word))]
                    ?? Self.placeAccent(espeakWord(word), accent.group, [accent.mark])
            } else {
                ipa = phonemizeWord(word)
            }
            if letterOverride == nil && isVocative(words: words, tokens: tokens, i) {
                ipa = Self.vocativeAccent(ipa)
            }
            pieces.append(ipa + punct)
        }
        return Array(pieces.joined(separator: [" "]))
    }

    /// One word (letters only) -> IPA with the correct pitch accent.
    func phonemizeWord(_ word: Scalars) -> Scalars {
        if !ipaOverrides.isEmpty, let exact = ipaOverrides[String(scalars: Py.lower(word))] { return exact }
        let ipa = phonemizeWordEspeak(word)
        return shortAccentForUnknownWords ? Self.softDz(word, ipa) : ipa
    }

    /// Minkštos „dz“ ir „dž“. Minkšta „dz“ (Kavtaradzė, dzinguliai, Dzidas): eSpeak ją užrašo „dʑ“ — kaip minkštą „dž“ (medžiaga),
    /// todėl girdėjosi „Kavtaradžė“ (Eglė, 2026-11-29). Kur parašyta „dz“, „dʑ“ keičiamas į „dz“ (minkšta z
    /// čia užrašoma „z“, kaip „zebras“, „Zita“). Raidžių ir IPA „dʑ“ eilė turi sutapti, kitaip neliečiama.
    static func softDz(_ word: Scalars, _ ipa: Scalars) -> Scalars {
        let w = Py.lower(word)
        guard w.count >= 3 else { return ipa }
        let minkstos: Set<Unicode.Scalar> = ["i", "į", "y", "e", "ė", "ę"]
        var irDz: [Bool] = []
        for i in 0..<(w.count - 2) where w[i] == "d" && (w[i + 1] == "z" || w[i + 1] == "ž") && minkstos.contains(w[i + 2]) {
            irDz.append(w[i + 1] == "z")
        }
        guard !irDz.isEmpty else { return ipa }
        // „ʑ“ vietos po „d“ (tarp jų gali būti kirčio ženklas: „pradˋʑe“).
        var vietos: [Int] = []
        for j in 1..<max(1, ipa.count) where ipa[j] == "ʑ" &&
            (ipa[j - 1] == "d" || (j >= 2 && stressMarks.contains(ipa[j - 1]) && ipa[j - 2] == "d")) { vietos.append(j) }
        guard vietos.count == irDz.count else { return ipa }
        var r = ipa
        // Nuo galo, nes „ʒʲ“ ilgesnis. Minkšta „dž“ — „dʒʲ“: su „dʑ“ modelis prieš i kartais tardavo „dz“
        // („dzinsinis“), nes mokymosi duomenyse „dʑ“ reiškė ir dž, ir dz. Eglė: dz_dzinsai_C, 2026-11-29.
        for (k, j) in vietos.enumerated().reversed() {
            if irDz[k] { r[j] = "z" }
            else if j + 1 < r.count, r[j + 1] == "ʲ" { r[j] = "ʒ" }
            else { r.replaceSubrange(j...j, with: ["ʒ", "ʲ"]) }
        }
        return r
    }

    private func phonemizeWordEspeak(_ word: Scalars) -> Scalars {
        var ipa = espeakWord(word)
        guard let entry = dictionaryEntry(word) else {
            // Not in the dictionary: Pijus Kasparaitis's stress engine knows the word forms
            // (tikrà, mẽtus, sumaniaũ…), where espeak only guesses (2026-11-26, with his permission).
            if shortAccentForUnknownWords, let kirtis = Self.pijausKirtis(word) {
                let clean = ipa.filter { !Self.stressMarks.contains($0) }
                if Self.ipaVowelGroups(clean).count == Self.letterVowelGroups(String(scalars: word)).count {
                    return Self.placeAccent(clean, kirtis.group, [kirtis.mark])
                }
            }
            // Keep espeak's own stress. The in-process espeak leaves
            // monosyllables unstressed; the espeak-ng CLI (used to build the
            // training data) marks them before the vowel - do the same.
            if !ipa.contains(where: { Self.stressMarks.contains($0) }) {
                if let p = Self.ipaVowelGroups(ipa).first {
                    ipa.insert(Self.acute, at: p)
                }
            }
            if shortAccentForUnknownWords, let fixed = Self.shortAccent(ipa) { return fixed }
            return ipa
        }
        let placed = Self.placeAccent(ipa, entry.group, entry.mark)
        return shortAccentForUnknownWords ? Self.priesdelioHiatas(word, placed) : placed
    }

    /// „pra“, „nu“, „į“ + „ei“ / „ė“ (praeina, nueis, įeiti, praėjo, nuėjo): žodynas balses „aei“, „uė“
    /// laiko viena grupe, tad riestinis kirtis nuslysdavo į žodžio pradžią („ˌpraeɪna“, „ˌnueejoː“).
    /// „ei“ — trumpas kirtis ant i („praeˋɪna“), „ė“ — riestinis ant ė („nuˌeejoː“).
    /// Eglė: Bandymai/ei_B_trumpas_i, e_B_riestinis, 2026-12-01 (praeis — praeis_C).
    private static let hiatasEi = try! NSRegularExpression(pattern: "^ˌ(pra|nu|iː)e([iɪ])")
    private static let hiatasE = try! NSRegularExpression(pattern: "^ˌ(pra|nu|iː)ee")
    static func priesdelioHiatas(_ word: Scalars, _ ipa: Scalars) -> Scalars {
        let w = String(scalars: Py.lower(word))
        guard ["pra", "nu", "į"].contains(where: { p in w.hasPrefix(p + "ei") || w.hasPrefix(p + "ė") }) else { return ipa }
        let s = String(scalars: ipa)
        let r = NSRange(s.startIndex..., in: s)
        if w.contains("ei") {
            let x = hiatasEi.stringByReplacingMatches(in: s, range: r, withTemplate: "$1eˋ$2")
            if x != s { return x.scalars }
        }
        return hiatasE.stringByReplacingMatches(in: s, range: r, withTemplate: "$1ˌee").scalars
    }


    // MARK: - Pijaus kirčiuotojas

    private static let pijausLock = NSLock()
    private static let cp1257 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
        CFStringEncoding(CFStringEncodings.windowsBalticRim.rawValue)))
    private static let pijausZenklai: [UInt8: Unicode.Scalar] = [0x5E: acute, 0x7E: circumflex, 0x60: grave]  // ^ ~ `

    /// Pijaus kirtis: balsių grupė (kaip letterVowelGroups) ir ženklas, arba nil, jei nerado.
    static func pijausKirtis(_ word: Scalars) -> (group: Int, mark: Unicode.Scalar)? {
        let zodis = String(scalars: word)
        guard zodis.count >= 1, zodis.count < 60, var baitai = zodis.uppercased().data(using: cp1257) else { return nil }
        guard !baitai.contains(where: { pijausZenklai[$0] != nil || $0 == 0x20 }) else { return nil }
        baitai.append(0)
        var isvestis = [CChar](repeating: 0, count: 1024)
        pijausLock.lock()
        let n = baitai.withUnsafeBytes { p in
            pijus_kirciuok(p.bindMemory(to: CChar.self).baseAddress!, &isvestis, Int32(isvestis.count))
        }
        pijausLock.unlock()
        guard n > 0 else { return nil }
        var raidziu = 0
        var kirtis: (Int, Unicode.Scalar)?
        for c in isvestis.prefix(Int(n)) {
            let b = UInt8(bitPattern: c)
            if b == 0x0A || b == 0 { break }
            if let m = pijausZenklai[b] {
                if kirtis == nil, raidziu > 0 { kirtis = (raidziu - 1, m) }
            } else {
                raidziu += 1
            }
        }
        guard let (i, m) = kirtis, raidziu == zodis.count else { return nil }
        let grupes = letterVowelGroups(zodis)
        if let g = grupes.firstIndex(where: { $0.contains(i) }) { return (g, m) }
        // Tvirtagalė ant l, m, n, r (mišrusis dvigarsis) — grupė prieš ją.
        if m == circumflex, let g = grupes.firstIndex(where: { $0.upperBound == i }) { return (g, m) }
        return nil
    }

    // MARK: - espeak-ng, one word at a time

    /// The word as espeak-ng phonemizes it, before any correction:
    /// `"".join("".join(s) for s in espeak.phonemize("lt", word)).strip()`.
    func espeakRaw(_ word: Scalars) -> Scalars {
        espeakLock.lock()
        defer { espeakLock.unlock() }
        return espeakRawLocked(word)
    }

    private func espeakRawLocked(_ word: Scalars) -> Scalars {
        let sentences = EspeakBridge.phonemize(voice: Self.espeakVoice, text: String(scalars: word))
        return Py.strip(Array(sentences.joined()))
    }

    /// `_espeak_word()`: espeakRaw with ʂ replaced by s, cached. ʂ never occurs
    /// in the training data; ɭ (espeak's soft l) is kept on purpose.
    func espeakWord(_ word: Scalars) -> Scalars {
        let key = String(scalars: word)
        espeakLock.lock()
        defer { espeakLock.unlock() }
        if let ipa = cache[key] { return ipa }
        if cache.count >= Self.cacheLimit { cache.removeAll() }
        var ipa: Scalars = espeakRawLocked(word).map { (c: Unicode.Scalar) -> Unicode.Scalar in
            c == Self.retroflexS ? "s" : c
        }
        if !word.isEmpty, word.allSatisfy({ (0x30...0x39).contains($0.value) }) {
            // eSpeak's numeric expansion uses ʑ before dešimt, unlike the written words.
            let corrected = String(scalars: ipa)
                .replacingOccurrences(of: "pʲˈɛŋkʲeʑdʲeɕimt", with: "ˌpʲenʲkʲesdʲeɕimt ")
                .replacingOccurrences(of: "ʑdʲeɕimt", with: "sdʲeɕimt")
            ipa = Py.strip(corrected.scalars)
        }
        cache[key] = ipa
        return ipa
    }

    // MARK: - Dictionary, letters, vocatives

    /// `self.dictionary.get(word.lower())`
    func dictionaryEntry(_ word: Scalars) -> DictionaryEntry? {
        let key = String(scalars: Py.lower(word))
        if let entry = dictionary[key] { return entry }
        // An English word's Lithuanian spelling with a Lithuanian ending ("feisbuke",
        // "aifonui") keeps the stress of the spelling itself.
        guard !englishStress.isEmpty else { return nil }
        for cut in 1...4 where key.count - cut >= 5 {
            if let entry = englishStress[String(key.dropLast(cut))] { return entry }
        }
        return nil
    }

    /// letter_ipa(): IPA for a letter name, or nil when it is a genuine
    /// abbreviation (the next word starts with one of the entry's prefixes).
    func letterIPA(_ word: Scalars, next nextWord: Scalars) -> Scalars? {
        guard let entry = letters[String(scalars: Py.lower(word))] else { return nil }
        let next = Py.lower(nextWord)
        for prefix in entry.prefixes where next.starts(with: prefix) {
            return nil
        }
        return entry.ipa
    }

    /// is_vocative(): word `i` is a listed noun fenced off by commas or the
    /// sentence edge on both sides.
    func isVocative(words: [Scalars], tokens: [Scalars], _ i: Int) -> Bool {
        if vocatives.isEmpty { return false }
        let key = String(scalars: Self.translateDiacritics(Py.lower(words[i])))
        if !vocatives.contains(key) { return false }
        let opened = i == 0 || Py.rstrip(tokens[i - 1]).last.map { Self.vocativeOpeners.contains($0) } ?? false
        let closed = i == tokens.count - 1 || Py.rstrip(tokens[i]).last.map { Self.vocativeClosers.contains($0) } ?? false
        return opened && closed
    }

    /// `s.translate(_STRIP_DIACRITICS)`
    static func translateDiacritics(_ s: Scalars) -> Scalars {
        s.map { stripDiacritics[$0] ?? $0 }
    }

    // MARK: - Accent placement

    /// vocative_accent(): accent the first syllable and lengthen its vowel
    /// (mama -> ˈmaːːma) when the first vowel group is a single short vowel.
    static func vocativeAccent(_ ipa: Scalars) -> Scalars {
        let accented = placeAccent(ipa, 0, [acute])
        let groups = ipaVowelGroups(accented)
        guard let start = groups.first else { return accented }
        var end = start
        while end + 1 < accented.count
            && (ipaVowels.contains(accented[end + 1]) || accented[end + 1] == length) {
            end += 1
        }
        if end != start {  // diphthong or already long
            return accented
        }
        return Array(accented[...end]) + [length, length] + Array(accented[(end + 1)...])
    }

    /// Start index of every vowel group (adjacent vowels + ː form one group).
    static func ipaVowelGroups(_ ipa: Scalars) -> [Int] {
        var groups: [Int] = []
        var i = 0
        while i < ipa.count {
            if ipaVowels.contains(ipa[i]) {
                let start = i
                while i + 1 < ipa.count && (ipaVowels.contains(ipa[i + 1]) || ipa[i + 1] == length) {
                    i += 1
                }
                groups.append(start)
            }
            i += 1
        }
        return groups
    }

    /// espeak marks a stressed short u or ɪ with the primary stress ˈ, the same mark the
    /// dictionary uses for the long acute, and the voice then stretches the vowel
    /// ("meistriūkas"). Lithuanian short u, i only take the short accent, so for a word of
    /// three or more syllables stressed on such a vowel (not the last) put the dictionary's
    /// short accent ˋ there instead. Returns nil when the rule does not apply.
    static func shortAccent(_ ipa: Scalars) -> Scalars? {
        let marks = ipa.indices.filter { stressMarks.contains(ipa[$0]) }
        guard marks.count == 1, ipa[marks[0]] == acute else { return nil }
        let clean = ipa.filter { !stressMarks.contains($0) }
        let groups = ipaVowelGroups(clean)
        guard groups.count >= 3, let index = groups.firstIndex(where: { $0 >= marks[0] }),
              index < groups.count - 1 else { return nil }
        let p = groups[index]
        guard ["u", "\u{028A}", "\u{026A}"].contains(clean[p]) else { return nil }  // u ʊ ɪ
        if p + 1 < clean.count && (ipaVowels.contains(clean[p + 1]) || clean[p + 1] == length) { return nil }
        return placeAccent(clean, index, [grave])
    }

    /// place_accent(): remove espeak stress and put `mark` before the syllable
    /// of vowel group `groupIndex`. Syllable boundary follows Lithuanian
    /// phonotactics: V-CV, VC-CV; a word-initial cluster belongs to the first
    /// syllable.
    static func placeAccent(_ ipa: Scalars, _ groupIndex: Int?, _ mark: Scalars) -> Scalars {
        let clean = ipa.filter { !stressMarks.contains($0) }
        let groups = ipaVowelGroups(clean)
        guard let groupIndex = groupIndex, groupIndex < groups.count else { return ipa }
        // Python indexing: a negative index counts from the end.
        let index = groupIndex >= 0 ? groupIndex : groups.count + groupIndex
        guard index >= 0 else { return ipa }  // Python: IndexError
        let p = groups[index]
        var i = p - 1
        while i >= 0 && consonantModifiers.contains(clean[i]) { i -= 1 }
        if i >= 0 && !ipaVowels.contains(clean[i]) && clean[i] != " " && clean[i] != length {
            i -= 1  // one consonant
        }
        var boundary = i + 1
        var j = i
        while j >= 0 && !ipaVowels.contains(clean[j]) && clean[j] != " " { j -= 1 }
        if j < 0 || clean[j] == " " {  // word start
            boundary = j + 1
        }
        return Array(clean[..<boundary]) + mark + Array(clean[boundary...])
    }

    // MARK: - Data files

    /// Python `open(path, encoding="utf-8")` iterated by line, each line
    /// `.rstrip("\n")`: strict UTF-8, universal newlines (\r\n and a lone \r
    /// read as \n), no empty line after a final newline. The lines are kept
    /// as UTF-8 bytes; tab, comma and # are ASCII, so splitting the bytes
    /// splits the code points.
    static func readLines(_ url: URL) throws -> [ArraySlice<UInt8>] {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw LithuanianPhonemizerError.resourcesNotFound(url.path)
        }
        var bytes = [UInt8](data)
        guard String(decoding: bytes, as: UTF8.self).utf8.elementsEqual(bytes) else {
            throw LithuanianPhonemizerError.invalidUTF8(url.path)
        }
        if bytes.contains(0x0D) {
            var translated: [UInt8] = []
            translated.reserveCapacity(bytes.count)
            var k = 0
            while k < bytes.count {
                if bytes[k] == 0x0D {
                    translated.append(0x0A)
                    if k + 1 < bytes.count && bytes[k + 1] == 0x0A { k += 1 }
                } else {
                    translated.append(bytes[k])
                }
                k += 1
            }
            bytes = translated
        }
        var lines = bytes.split(separator: 0x0A, maxSplits: Int.max, omittingEmptySubsequences: false)
        if let last = lines.last, last.isEmpty { lines.removeLast() }
        return lines
    }

    /// `line.split("\t")`
    static func fields(_ line: ArraySlice<UInt8>) -> [String] {
        line.split(separator: 0x09, maxSplits: Int.max, omittingEmptySubsequences: false)
            .map { String(decoding: $0, as: UTF8.self) }
    }

    /// load_dictionary(): word<TAB>vowel group index<TAB>mark[<TAB>IPA group index]
    /// -> word: (group index to accent, mark). The optional fourth column, when
    /// present, is the index returned. Lines starting with # and lines that do
    /// not fit are skipped.
    static func loadDictionary(_ url: URL) throws -> [String: DictionaryEntry] {
        var entries: [String: DictionaryEntry] = [:]
        for (n, line) in try readLines(url).enumerated() {
            if line.first == 0x23 { continue }  // "#"
            let parts = fields(line)
            guard parts.count == 3 || parts.count == 4 else { continue }
            guard let markIndex = markTable.firstIndex(of: parts[2].scalars) else { continue }
            let group = parts.count == 4 ? parts[3] : parts[1]
            guard let index = Py.parseInt(group.scalars) else {
                throw LithuanianPhonemizerError.invalidInteger(file: url.lastPathComponent, line: n + 1, text: group)
            }
            // Python looks words up by code points, and the looked-up words
            // are always NFC (letters a-z and precomposed ą č ę ė į š ų ū ž),
            // so a key that is not NFC can never be found there. Leaving it
            // out keeps Swift's canonical String equality exact.
            if !Py.isNFC(parts[0]) { continue }
            entries[parts[0]] = DictionaryEntry(group: index, markIndex: UInt8(markIndex))
        }
        return entries
    }

    /// load_letters(): letter<TAB>IPA[<TAB>prefix,prefix] -> letter: (IPA, prefixes)
    static func loadLetters(_ url: URL) throws -> [String: LetterEntry] {
        var letters: [String: LetterEntry] = [:]
        for line in try readLines(url) {
            if line.first == 0x23 { continue }
            let parts = fields(line)
            if parts.count < 2 || parts[1].isEmpty { continue }
            let prefixes: [Scalars] = parts.count > 2
                ? parts[2].unicodeScalars.split(separator: ",").map { Array($0) }
                : []
            let key = String(scalars: Py.lower(parts[0].scalars))
            if !Py.isNFC(key) { continue }  // never looked up, see loadDictionary
            letters[key] = LetterEntry(ipa: parts[1].scalars, prefixes: prefixes)
        }
        return letters
    }

    /// load_vocatives(): word[<TAB>note] -> {word}, lowercased, diacritics stripped.
    static func loadVocatives(_ url: URL) throws -> Set<String> {
        var words = Set<String>()
        for line in try readLines(url) {
            if line.first == 0x23 { continue }
            let word = Py.lower(Py.strip(fields(line)[0].scalars))
            if !word.isEmpty {
                let key = String(scalars: translateDiacritics(word))
                if Py.isNFC(key) { words.insert(key) }  // never looked up otherwise
            }
        }
        return words
    }

    private struct VoiceConfig: Decodable {
        let phonemeIDMap: [String: [Int64]]
        enum CodingKeys: String, CodingKey { case phonemeIDMap = "phoneme_id_map" }
    }

    /// phoneme_id_map of the voice config, keyed by exact code points.
    static func loadPhonemeIDMap(_ url: URL) throws -> [[UInt32]: [Int64]] {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw LithuanianPhonemizerError.resourcesNotFound(url.path)
        }
        let config: VoiceConfig
        do {
            config = try JSONDecoder().decode(VoiceConfig.self, from: data)
        } catch {
            throw LithuanianPhonemizerError.invalidConfig("\(url.lastPathComponent): \(error)")
        }
        var map: [[UInt32]: [Int64]] = [:]
        for (phoneme, ids) in config.phonemeIDMap {
            map[phoneme.unicodeScalars.map(\.value)] = ids
        }
        return map
    }

    static func key(_ s: String) -> [UInt32] { s.unicodeScalars.map(\.value) }
}
