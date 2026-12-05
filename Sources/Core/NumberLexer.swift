import Foundation

private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}

public struct LexedNumber: Equatable {
    public var decimal: Decimal
    public var doubleValue: Double
    public var prefixSymbol: String?
    public var remainder: String
}

public enum NumberLexer {
    private static let spaceSeparators: Set<Character> = [" ", "\u{00A0}", "\u{2009}"]

    /// Returns true if the query is plain arithmetic (e.g. `2 + 2`, `-5`, `100 * 4.5`)
    /// that should be left to Alfred's built-in calculator.
    public static func isPureArithmetic(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        // If it contains %, let our percentage module handle it.
        if trimmed.contains("%") { return false }
        let allowed = CharacterSet(charactersIn: "0123456789.,+-*/^() \u{00A0}\u{2009}")
        return trimmed.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    /// Parses a leading number (with optional leading currency symbol like `$100`, `€50`, `C$25`).
    public static func lexLeadingNumber(
        _ input: String,
        lexicon: Lexicon,
        decimalMode: DecimalSeparatorMode,
        locale: Locale
    ) -> LexedNumber? {
        var s = input.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return nil }

        // Check optional leading currency symbol (longest match first, pre-sorted in Lexicon)
        var prefixSymbol: String? = nil
        for sym in lexicon.sortedCurrencySymbols {
            if s.hasPrefix(sym) {
                let after = s.dropFirst(sym.count).trimmingCharacters(in: .whitespaces)
                if let first = after.first, first.isASCIIDigit || first == "." || first == "-" || first == "+" {
                    prefixSymbol = sym
                    s = after
                    break
                }
            }
        }

        // Optional leading sign
        var sign = ""
        if let first = s.first, first == "-" || first == "+" {
            sign = String(first)
            s = String(s.dropFirst())
        }

        guard let first = s.first, first.isASCIIDigit || first == "." || first == "," else {
            return nil
        }

        // Scan ASCII digits + valid thousands/decimal separators
        let chars = Array(s)
        var i = 0
        var rawNumChars: [Character] = []

        while i < chars.count {
            let c = chars[i]
            if c.isASCIIDigit {
                rawNumChars.append(c)
                i += 1
            } else if c == "." || c == "," {
                // Only consume if followed by an ASCII digit
                if i + 1 < chars.count && chars[i + 1].isASCIIDigit {
                    rawNumChars.append(c)
                    i += 1
                } else {
                    break
                }
            } else if spaceSeparators.contains(c) {
                // Space is a thousands separator ONLY if followed by exactly 3 ASCII digits
                // (not followed by a 4th digit) and preceded by 1..3 digits.
                if i + 3 < chars.count
                    && chars[i + 1].isASCIIDigit && chars[i + 2].isASCIIDigit && chars[i + 3].isASCIIDigit
                    && (i + 4 >= chars.count || !chars[i + 4].isASCIIDigit)
                    && !rawNumChars.isEmpty
                    && !rawNumChars.contains(".")
                {
                    rawNumChars.append(c)
                    i += 1
                } else {
                    break
                }
            } else {
                break
            }
        }

        guard !rawNumChars.isEmpty else { return nil }
        let rawNum = String(rawNumChars)
        guard let normalized = normalizeNumberString(rawNum, mode: decimalMode, locale: locale) else {
            return nil
        }

        let fullString = sign + normalized
        guard let dec = Decimal(string: fullString, locale: Locale(identifier: "en_US_POSIX")),
              let dbl = Double(fullString) else {
            return nil
        }

        let remainder = String(chars[i...]).trimmingCharacters(in: .whitespaces)
        return LexedNumber(decimal: dec, doubleValue: dbl, prefixSymbol: prefixSymbol, remainder: remainder)
    }

    /// Normalizes a locale-formatted number string (without sign) into POSIX decimal format (`1350.50`).
    public static func normalizeNumberString(_ raw: String, mode: DecimalSeparatorMode, locale: Locale) -> String? {
        // Strip space thousands separators first
        var s = raw
        for sp in spaceSeparators {
            s = s.replacingOccurrences(of: String(sp), with: "")
        }

        let hasDot = s.contains(".")
        let hasComma = s.contains(",")

        switch mode {
        case .dot:
            // Comma is always thousands separator, dot is decimal
            s = s.replacingOccurrences(of: ",", with: "")
        case .comma:
            // Dot is always thousands separator, comma is decimal
            s = s.replacingOccurrences(of: ".", with: "")
            s = s.replacingOccurrences(of: ",", with: ".")
        case .auto:
            if hasDot && hasComma {
                // Whichever appears last is the decimal separator
                if let lastDot = s.lastIndex(of: "."), let lastComma = s.lastIndex(of: ",") {
                    if lastComma > lastDot {
                        s = s.replacingOccurrences(of: ".", with: "")
                        s = s.replacingOccurrences(of: ",", with: ".")
                    } else {
                        s = s.replacingOccurrences(of: ",", with: "")
                    }
                }
            } else if hasComma {
                let parts = s.split(separator: ",", omittingEmptySubsequences: false)
                if parts.count > 2 {
                    // Multiple commas -> thousands separators (e.g. 1,350,200)
                    s = s.replacingOccurrences(of: ",", with: "")
                } else if parts.count == 2 {
                    let fracLen = parts[1].count
                    if fracLen == 3 && parts[0].count <= 3 && parts[0] != "0" && (locale.decimalSeparator ?? ".") == "." {
                        // e.g. 1,350 -> 1350
                        s = s.replacingOccurrences(of: ",", with: "")
                    } else {
                        // e.g. 23,51 -> 23.51
                        s = s.replacingOccurrences(of: ",", with: ".")
                    }
                }
            } else if hasDot {
                let parts = s.split(separator: ".", omittingEmptySubsequences: false)
                if parts.count > 2 {
                    // Multiple dots -> thousands separators (e.g. 1.350.200)
                    s = s.replacingOccurrences(of: ".", with: "")
                }
            }
        }

        if s.hasPrefix(".") {
            s = "0" + s
        }
        return s.isEmpty ? nil : s
    }
}
