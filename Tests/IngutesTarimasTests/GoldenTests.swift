// Golden test: auksinis_fonemu_testas.jsonl, written by the reference
// phonemize_lithuanian.py + piper-tts 1.8.0 (Python). Every stage of every
// word and sentence must match code point for code point.
//
// A mismatch in espeak_zalias means the espeak-ng build or data differ from
// piper's; a mismatch in a later stage means the port's logic differs.

import Foundation
import XCTest
@testable import IngutesTarimas

// MARK: - Golden file

struct GoldenRecord: Decodable {
    let nr: String
    let rusis: String
    let tekstas: String
    let sakiniai: [GoldenSentence]
}

struct GoldenSentence: Decodable {
    let sakinys: String
    let zodziai: [GoldenWord]
    let ipa: String
    let fonemos_nfd: [String]
    let ids: [Int64]
}

struct GoldenWord: Decodable {
    let zetonas: String
    let zodis: String
    let skyryba: String
    let espeak_zalias: String?
    let po_s_pataisos: String?
    let zodyne: GoldenDictionaryEntry?
    let raides_taisykle: String?
    let kreipinys: Bool?
    let galutinis: String?
}

struct GoldenDictionaryEntry: Decodable {
    let grupe: Int
    let zenklas: String
}

enum Shared {
    static let golden: Result<[GoldenRecord], Error> = Result {
        // Read next to this file: with `@testable import`, the library's
        // internal Bundle.module would be ambiguous with this target's own.
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Resources/auksinis_fonemu_testas.jsonl")
        let data = try Data(contentsOf: url)
        let bytes = [UInt8](data)
        let decoder = JSONDecoder()
        return try bytes.split(separator: 0x0A).map { line in
            try decoder.decode(GoldenRecord.self, from: Data(line))
        }
    }

    static let phonemizer: Result<LithuanianPhonemizer, Error> = Result {
        try LithuanianPhonemizer(useOverrides: false)
    }
}

// MARK: - Helpers

/// Printable ASCII as is, everything else as \u{XXXX}.
func esc(_ s: String) -> String {
    var out = "\""
    for u in s.unicodeScalars {
        if u.value >= 0x20 && u.value < 0x7F && u != "\\" && u != "\"" {
            out.unicodeScalars.append(u)
        } else {
            let hex = String(u.value, radix: 16, uppercase: true)
            out += "\\u{" + String(repeating: "0", count: max(0, 4 - hex.count)) + hex + "}"
        }
    }
    return out + "\""
}

func esc(_ list: [String]) -> String { "[" + list.map { esc($0) }.joined(separator: ", ") + "]" }

func esc(_ s: Scalars) -> String { esc(String(scalars: s)) }

/// Code point equality (Swift's == on String is canonical equivalence).
func same(_ a: String, _ b: String) -> Bool { a.unicodeScalars.elementsEqual(b.unicodeScalars) }

func same(_ a: Scalars, _ b: String) -> Bool { a.elementsEqual(b.unicodeScalars) }

func same(_ a: [String], _ b: [String]) -> Bool {
    a.count == b.count && zip(a, b).allSatisfy { same($0, $1) }
}

func same(_ a: [[String]], _ b: [[String]]) -> Bool {
    a.count == b.count && zip(a, b).allSatisfy { same($0, $1) }
}

/// Pass/total per stage, and the first failures printed in full.
final class Tally {
    static let order = [
        "sakiniai", "zetonai", "zodis", "skyryba", "espeak_zalias", "po_s_pataisos", "zodyne",
        "raides_taisykle", "kreipinys", "galutinis", "ipa", "fonemos_nfd", "ids", "phonemize",
    ]
    private(set) var passed: [String: Int] = [:]
    private(set) var total: [String: Int] = [:]
    private(set) var failures = 0
    private var printed = 0

    func check(_ stage: String, _ ok: Bool, _ detail: @autoclosure () -> String) {
        total[stage, default: 0] += 1
        if ok {
            passed[stage, default: 0] += 1
        } else {
            failures += 1
            if printed < 400 {
                print("FAIL stage=\(stage) " + detail())
                printed += 1
            }
        }
    }

    func report() {
        for stage in Self.order + total.keys.filter({ !Self.order.contains($0) }).sorted() {
            guard let t = total[stage] else { continue }
            let p = passed[stage] ?? 0
            print("STAGE \(stage.padding(toLength: 16, withPad: " ", startingAt: 0)) \(p)/\(t)\(p == t ? "" : "  <-- MISMATCH")")
        }
        print("TOTAL failures: \(failures)")
    }
}

// MARK: - Tests

final class GoldenTests: XCTestCase {
    private func load() throws -> ([GoldenRecord], LithuanianPhonemizer) {
        let records = try Shared.golden.get()
        let phonemizer = try Shared.phonemizer.get()
        XCTAssertEqual(records.count, 110, "golden records")
        return (records, phonemizer)
    }

    /// Every stage of auksinis.py, word by word.
    func testGoldenEveryStage() throws {
        let (records, ph) = try load()
        print("espeak-ng \(LithuanianPhonemizer.espeakVersion)")
        let tally = Tally()

        for rec in records {
            let sentences = LithuanianPhonemizer.splitSentences(Py.strip(rec.tekstas.scalars))
                .filter { !$0.isEmpty }.map { String(scalars: $0) }
            let expectedSentences = rec.sakiniai.map(\.sakinys)
            tally.check("sakiniai", same(sentences, expectedSentences),
                        "nr=\(rec.nr) expected=\(esc(expectedSentences)) got=\(esc(sentences))")

            for (si, gs) in rec.sakiniai.enumerated() {
                let sentence = gs.sakinys.scalars
                let tokens = Py.split(sentence)
                let tokenStrings = tokens.map { String(scalars: $0) }
                let expectedTokens = gs.zodziai.map(\.zetonas)
                let tokensOK = same(tokenStrings, expectedTokens)
                tally.check("zetonai", tokensOK,
                            "nr=\(rec.nr) s=\(si) expected=\(esc(expectedTokens)) got=\(esc(tokenStrings))")

                if tokensOK {
                    let words = tokens.map(LithuanianPhonemizer.cleanWord)
                    for (i, gw) in gs.zodziai.enumerated() {
                        let w = words[i]
                        let at = "nr=\(rec.nr) s=\(si) w=\(i) word=\(esc(gw.zetonas))"
                        tally.check("zodis", same(w, gw.zodis), "\(at) expected=\(esc(gw.zodis)) got=\(esc(w))")
                        let punct = LithuanianPhonemizer.keptPunctuation(tokens[i])
                        tally.check("skyryba", same(punct, gw.skyryba),
                                    "\(at) expected=\(esc(gw.skyryba)) got=\(esc(punct))")
                        if gw.zodis.isEmpty { continue }

                        let raw = ph.espeakRaw(w)
                        tally.check("espeak_zalias", same(raw, gw.espeak_zalias ?? "\u{0}"),
                                    "\(at) expected=\(esc(gw.espeak_zalias ?? "nil")) got=\(esc(raw))")

                        let poS = ph.espeakWord(w)
                        tally.check("po_s_pataisos", same(poS, gw.po_s_pataisos ?? "\u{0}"),
                                    "\(at) expected=\(esc(gw.po_s_pataisos ?? "nil")) got=\(esc(poS))")

                        let entry = ph.dictionaryEntry(w)
                        let entryOK: Bool
                        switch (entry, gw.zodyne) {
                        case (nil, nil): entryOK = true
                        case let (e?, g?): entryOK = e.group == g.grupe && same(e.mark, g.zenklas)
                        default: entryOK = false
                        }
                        let entryGot = entry.map { "(\($0.group), \(esc($0.mark)))" } ?? "nil"
                        let entryExpected = gw.zodyne.map { "(\($0.grupe), \(esc($0.zenklas)))" } ?? "nil"
                        tally.check("zodyne", entryOK, "\(at) expected=\(entryExpected) got=\(entryGot)")

                        let next = i + 1 < words.count ? words[i + 1] : []
                        let raide = ph.letterIPA(w, next: next)
                        let raideOK: Bool
                        switch (raide, gw.raides_taisykle) {
                        case (nil, nil): raideOK = true
                        case let (r?, g?): raideOK = same(r, g)
                        default: raideOK = false
                        }
                        tally.check("raides_taisykle", raideOK,
                                    "\(at) expected=\(gw.raides_taisykle.map { esc($0) } ?? "nil") got=\(raide.map { esc($0) } ?? "nil")")

                        let krp = raide == nil && ph.isVocative(words: words, tokens: tokens, i)
                        tally.check("kreipinys", krp == (gw.kreipinys ?? !krp),
                                    "\(at) expected=\(String(describing: gw.kreipinys)) got=\(krp)")

                        var gal: Scalars
                        if let r = raide, !r.isEmpty { gal = r } else { gal = ph.phonemizeWord(w) }
                        if krp { gal = LithuanianPhonemizer.vocativeAccent(gal) }
                        gal += punct
                        tally.check("galutinis", same(gal, gw.galutinis ?? "\u{0}"),
                                    "\(at) expected=\(esc(gw.galutinis ?? "nil")) got=\(esc(gal))")
                    }
                }

                let ipa = ph.phonemizeSentence(sentence)
                tally.check("ipa", same(ipa, gs.ipa), "nr=\(rec.nr) s=\(si) expected=\(esc(gs.ipa)) got=\(esc(ipa))")

                let fonemos = Py.nfd(ipa).map { String(scalars: [$0]) }
                tally.check("fonemos_nfd", same(fonemos, gs.fonemos_nfd),
                            "nr=\(rec.nr) s=\(si) expected=\(esc(gs.fonemos_nfd)) got=\(esc(fonemos))")

                let ids = ph.phonemeIDs(gs.fonemos_nfd)
                tally.check("ids", ids == gs.ids, "nr=\(rec.nr) s=\(si) expected=\(gs.ids) got=\(ids)")
            }

            let whole = ph.phonemize(rec.tekstas)
            let expectedWhole = rec.sakiniai.map(\.fonemos_nfd)
            tally.check("phonemize", same(whole, expectedWhole),
                        "nr=\(rec.nr) expected=\(expectedWhole.map { esc($0) }) got=\(whole.map { esc($0) })")
        }

        tally.report()
        XCTAssertEqual(tally.failures, 0, "golden stages that differ from Python")
    }

    /// The public API alone: phonemize() == fonemos_nfd for every record.
    func testPhonemizeMatchesGolden() throws {
        let (records, ph) = try load()
        var ok = 0
        for rec in records {
            let got = ph.phonemize(rec.tekstas)
            let expected = rec.sakiniai.map(\.fonemos_nfd)
            if same(got, expected) {
                ok += 1
            } else {
                print("FAIL phonemize nr=\(rec.nr) text=\(esc(rec.tekstas))\n  expected=\(expected.map { esc($0) })\n  got=     \(got.map { esc($0) })")
            }
        }
        print("phonemize(): \(ok)/\(records.count) records match fonemos_nfd")
        XCTAssertEqual(ok, records.count)
    }

    /// phonemeIDs(phonemize(text)) == ids for every sentence.
    func testPhonemeIDsMatchGolden() throws {
        let (records, ph) = try load()
        var ok = 0
        var total = 0
        for rec in records {
            let sentences = ph.phonemize(rec.tekstas)
            for (si, gs) in rec.sakiniai.enumerated() {
                total += 1
                let got = si < sentences.count ? ph.phonemeIDs(sentences[si]) : []
                if got == gs.ids {
                    ok += 1
                } else {
                    print("FAIL ids nr=\(rec.nr) s=\(si)\n  expected=\(gs.ids)\n  got=     \(got)")
                }
            }
        }
        print("phonemeIDs(): \(ok)/\(total) sentences match ids")
        XCTAssertEqual(ok, total)
        XCTAssertEqual(total, 115)
    }
}
