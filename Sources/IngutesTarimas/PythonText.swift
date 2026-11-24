// Python `str` semantics on Unicode scalars.
//
// phonemize_lithuanian.py indexes, slices, splits and compares Python code
// points. A Swift String works on grapheme clusters and treats canonically
// equivalent strings as equal ("a\u{0328}" == "\u{0105}"), so the port keeps
// every intermediate value as [Unicode.Scalar] and uses these helpers, which
// reproduce the Python built-ins it relies on.
//
// Port of piper's Lithuanian phonemizer; GPL-3.0, like piper1-gpl.

import Foundation

typealias Scalars = [Unicode.Scalar]

extension String {
    /// The Python code points of this string.
    var scalars: Scalars { Array(unicodeScalars) }

    /// The string made of exactly these code points.
    init(scalars: Scalars) {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars)
        self.init(view)
    }
}

enum Py {
    /// `str.isspace()`, which is also what `\s` matches in a `str` regex and
    /// what `str.split()` / `str.strip()` treat as whitespace (characters with
    /// bidirectional class WS, B or S, or category Zs).
    static func isSpace(_ c: Unicode.Scalar) -> Bool {
        switch c.value {
        case 0x09...0x0D, 0x1C...0x20, 0x85, 0xA0, 0x1680, 0x2000...0x200A,
             0x2028, 0x2029, 0x202F, 0x205F, 0x3000:
            return true
        default:
            return false
        }
    }

    /// `s.strip()`
    static func strip(_ s: Scalars) -> Scalars {
        guard let first = s.firstIndex(where: { !isSpace($0) }),
              let last = s.lastIndex(where: { !isSpace($0) }) else { return [] }
        return Array(s[first...last])
    }

    /// `s.rstrip()`
    static func rstrip(_ s: Scalars) -> Scalars {
        guard let last = s.lastIndex(where: { !isSpace($0) }) else { return [] }
        return Array(s[...last])
    }

    /// `s.split()` (no separator): runs of whitespace separate, no empty parts.
    static func split(_ s: Scalars) -> [Scalars] {
        s.split(whereSeparator: isSpace).map { Array($0) }
    }

    /// `s.lower()`: full lowercase mapping per code point, plus the
    /// Final_Sigma rule CPython applies to U+03A3.
    static func lower(_ s: Scalars) -> Scalars {
        var out = Scalars()
        out.reserveCapacity(s.count)
        for (i, c) in s.enumerated() {
            if c.value < 0x80 {
                out.append(c.value >= 0x41 && c.value <= 0x5A ? Unicode.Scalar(c.value + 0x20)! : c)
            } else if c.value == 0x03A3 {
                out.append(Unicode.Scalar(finalSigma(s, i) ? 0x03C2 as UInt32 : 0x03C3)!)
            } else {
                out.append(contentsOf: c.properties.lowercaseMapping.unicodeScalars)
            }
        }
        return out
    }

    /// CPython's handle_capital_sigma().
    private static func finalSigma(_ s: Scalars, _ i: Int) -> Bool {
        var j = i - 1
        while j >= 0 && s[j].properties.isCaseIgnorable { j -= 1 }
        guard j >= 0 && s[j].properties.isCased else { return false }
        j = i + 1
        while j < s.count && s[j].properties.isCaseIgnorable { j += 1 }
        return j == s.count || !s[j].properties.isCased
    }

    /// `unicodedata.normalize("NFD", s)`
    static func nfd(_ s: Scalars) -> Scalars {
        if s.allSatisfy({ $0.value < 0x80 }) { return s }
        return String(scalars: s).decomposedStringWithCanonicalMapping.scalars
    }

    /// `unicodedata.is_normalized("NFC", s)`
    static func isNFC(_ s: String) -> Bool {
        if s.utf8.allSatisfy({ $0 < 0x80 }) { return true }
        return s.precomposedStringWithCanonicalMapping.unicodeScalars.elementsEqual(s.unicodeScalars)
    }

    /// `int(s)` for base 10: surrounding whitespace, an optional sign, decimal
    /// digits of any script, single underscores between digits. nil where
    /// Python raises ValueError. Python integers are unbounded; values beyond
    /// Int saturate, which no group index can tell apart.
    static func parseInt(_ s: Scalars) -> Int? {
        let t = strip(s)
        var i = 0
        var negative = false
        if i < t.count && (t[i] == "+" || t[i] == "-") {
            negative = t[i] == "-"
            i += 1
        }
        var value = 0
        var digits = 0
        var lastWasUnderscore = false
        var saturated = false
        while i < t.count {
            let c = t[i]
            i += 1
            if c == "_" {
                if digits == 0 || lastWasUnderscore { return nil }
                lastWasUnderscore = true
                continue
            }
            guard c.properties.numericType == .decimal,
                  let v = c.properties.numericValue else { return nil }
            lastWasUnderscore = false
            digits += 1
            if saturated { continue }
            let (m, o1) = value.multipliedReportingOverflow(by: 10)
            let (a, o2) = m.addingReportingOverflow(Int(v))
            if o1 || o2 { saturated = true } else { value = a }
        }
        if digits == 0 || lastWasUnderscore { return nil }
        if saturated { return negative ? Int.min : Int.max }
        return negative ? -value : value
    }
}
