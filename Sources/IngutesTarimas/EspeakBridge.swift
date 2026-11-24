// eSpeak NG calls made exactly the way piper-tts 1.8.0 makes them:
// src/piper/espeakbridge.c and EspeakPhonemizer.phonemize() in
// src/piper/phonemize_espeak.py (piper1-gpl v1.8.0).
//
// Port of piper's Lithuanian phonemizer; GPL-3.0, like piper1-gpl.

import CEspeakNG
import Foundation

/// espeak-ng keeps one voice and one translator for the whole process, so
/// every call into it goes through this lock (piper's ESPEAK_LOCK).
let espeakLock = NSLock()

/// Callers hold `espeakLock`.
enum EspeakBridge {
    // Clause terminators, as defined in espeakbridge.c.
    private static let CLAUSE_INTONATION_FULL_STOP: Int32 = 0x0000_0000
    private static let CLAUSE_INTONATION_COMMA: Int32 = 0x0000_1000
    private static let CLAUSE_INTONATION_QUESTION: Int32 = 0x0000_2000
    private static let CLAUSE_INTONATION_EXCLAMATION: Int32 = 0x0000_3000

    private static let CLAUSE_TYPE_CLAUSE: Int32 = 0x0004_0000
    private static let CLAUSE_TYPE_SENTENCE: Int32 = 0x0008_0000

    private static let CLAUSE_PERIOD: Int32 = 40 | CLAUSE_INTONATION_FULL_STOP | CLAUSE_TYPE_SENTENCE
    private static let CLAUSE_COMMA: Int32 = 20 | CLAUSE_INTONATION_COMMA | CLAUSE_TYPE_CLAUSE
    private static let CLAUSE_QUESTION: Int32 = 40 | CLAUSE_INTONATION_QUESTION | CLAUSE_TYPE_SENTENCE
    private static let CLAUSE_EXCLAMATION: Int32 = 45 | CLAUSE_INTONATION_EXCLAMATION | CLAUSE_TYPE_SENTENCE
    private static let CLAUSE_COLON: Int32 = 30 | CLAUSE_INTONATION_FULL_STOP | CLAUSE_TYPE_CLAUSE
    private static let CLAUSE_SEMICOLON: Int32 = 30 | CLAUSE_INTONATION_COMMA | CLAUSE_TYPE_CLAUSE

    /// espeakbridge.initialize(data_dir)
    /// espeak-ng is initialized once per process (per data directory): calling
    /// espeak_Initialize again for every new phonemizer occasionally crashed inside
    /// MakePhonemeList (seen in the tests, which create many phonemizers).
    private static var initializedDataDir: String?

    static func initialize(dataDir: String) -> Bool {
        if initializedDataDir == dataDir { return true }
        guard espeak_Initialize(AUDIO_OUTPUT_SYNCHRONOUS, 0, dataDir, 0) >= 0 else { return false }
        initializedDataDir = dataDir
        return true
    }

    /// espeakbridge.set_voice(voice)
    static func setVoice(_ voice: String) -> Bool {
        espeak_SetVoiceByName(voice) == EE_OK
    }

    struct Clause {
        let phonemes: String
        let terminator: String
        let endOfSentence: Bool
    }

    /// espeakbridge.get_phonemes(text): one entry per clause.
    static func getPhonemes(_ text: String) -> [Clause] {
        var clauses: [Clause] = []
        text.withCString { cText in
            var textPtr: UnsafeRawPointer? = UnsafeRawPointer(cText)
            while textPtr != nil {
                var terminator: Int32 = 0
                var terminatorStr = ""

                // espeak returns NULL only when it cannot decode the text, and
                // then it does not advance the pointer: stop instead of looping.
                guard let phonemes = espeak_TextToPhonemesWithTerminator(
                    &textPtr, espeakCHARS_AUTO, espeakPHONEMES_IPA, &terminator)
                else { break }

                // Categorize terminator
                terminator &= 0x000F_FFFF

                if terminator == CLAUSE_PERIOD {
                    terminatorStr = "."
                } else if terminator == CLAUSE_QUESTION {
                    terminatorStr = "?"
                } else if terminator == CLAUSE_EXCLAMATION {
                    terminatorStr = "!"
                } else if terminator == CLAUSE_COMMA {
                    terminatorStr = ","
                } else if terminator == CLAUSE_COLON {
                    terminatorStr = ":"
                } else if terminator == CLAUSE_SEMICOLON {
                    terminatorStr = ";"
                }

                clauses.append(Clause(
                    phonemes: String(cString: phonemes),
                    terminator: terminatorStr,
                    endOfSentence: (terminator & CLAUSE_TYPE_SENTENCE) == CLAUSE_TYPE_SENTENCE))
            }
        }
        return clauses
    }

    /// EspeakPhonemizer.phonemize(voice, text) without vowel clusters:
    /// text -> phonemes (single code points, NFD) grouped by sentence.
    static func phonemize(voice: String, text: String) -> [Scalars] {
        // Python raises when the voice cannot be set; the initializer has
        // already set this voice once, so it cannot fail here.
        _ = setVoice(voice)

        var allPhonemes: [Scalars] = []
        var sentencePhonemes: Scalars = []

        for clause in getPhonemes(text) {
            // Filter out (lang) switch (flags).
            var phonemes = removeLanguageFlags(clause.phonemes.scalars)

            // Keep punctuation even though it's not technically a phoneme
            phonemes.append(contentsOf: clause.terminator.unicodeScalars)
            if clause.terminator == "," || clause.terminator == ":" || clause.terminator == ";" {
                // Not a sentence boundary
                phonemes.append(" ")
            }

            // Decompose phonemes into UTF-8 codepoints.
            sentencePhonemes.append(contentsOf: Py.nfd(phonemes))

            if clause.endOfSentence {
                allPhonemes.append(sentencePhonemes)
                sentencePhonemes = []
            }
        }

        if !sentencePhonemes.isEmpty {
            // Text without a final sentence terminator
            allPhonemes.append(sentencePhonemes)
        }

        return allPhonemes
    }

    /// `re.sub(r"\([^)]+\)", "", s)`
    static func removeLanguageFlags(_ s: Scalars) -> Scalars {
        var out = Scalars()
        out.reserveCapacity(s.count)
        var i = 0
        while i < s.count {
            if s[i] == "(" {
                var j = i + 1
                while j < s.count && s[j] != ")" { j += 1 }
                if j < s.count && j > i + 1 {
                    i = j + 1
                    continue
                }
            }
            out.append(s[i])
            i += 1
        }
        return out
    }

    /// espeak_Info(): the library version string (for test logs).
    static func version() -> String {
        guard let info = espeak_Info(nil) else { return "?" }
        return String(cString: info)
    }
}
