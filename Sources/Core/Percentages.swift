import Foundation

public enum PercentageEngine {
    /// Evaluates natural-language percentage queries using `Decimal`.
    public static func evaluate(_ rawQuery: String, context: EvaluationContext) -> [AlfredItem] {
        let q = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.contains("%") else { return [] }

        let lex = context.lexicon
        let settings = context.settings
        let locale = context.locale

        guard let first = NumberLexer.lexLeadingNumber(q, lexicon: lex, decimalMode: settings.decimalSeparator, locale: locale),
              first.prefixSymbol == nil else {
            return []
        }

        let rem = first.remainder
        let remLower = rem.lowercased()

        // Case 1: `15% of 50` / `15% de 50` / `15% av 50`
        if remLower.hasPrefix("%") {
            let afterPct = String(rem.dropFirst()).trimmingCharacters(in: .whitespaces)
            let afterLower = afterPct.lowercased()

            // `15% of 50`
            for ofWord in lex.pctOf {
                if afterLower.hasPrefix(ofWord + " ") {
                    let rhs = String(afterPct.dropFirst(ofWord.count)).trimmingCharacters(in: .whitespaces)
                    if let second = NumberLexer.lexLeadingNumber(rhs, lexicon: lex, decimalMode: settings.decimalSeparator, locale: locale),
                       second.remainder.isEmpty {
                        let result = (first.decimal / Decimal(100)) * second.decimal
                        return [makeItem(
                            value: result,
                            suffix: "",
                            subtitle: "\(fmt(first.decimal, context))% of \(fmt(second.decimal, context))",
                            context: context
                        )]
                    }
                }
            }

            // `30 % 40` -> 30 is 75% of 40
            if let second = NumberLexer.lexLeadingNumber(afterPct, lexicon: lex, decimalMode: settings.decimalSeparator, locale: locale),
               second.remainder.isEmpty, second.decimal != 0 {
                let pct = (first.decimal / second.decimal) * Decimal(100)
                return [makeItem(
                    value: pct,
                    suffix: "%",
                    subtitle: "\(fmt(first.decimal, context)) is \(fmt(pct, context))% of \(fmt(second.decimal, context))",
                    context: context
                )]
            }
        }

        // Case 2: `40 as a % of 50`, `20 is what % of 50`, `40 como % de 50`, `40 som % av 50`
        let sortedAsOf = lex.pctAsOf.sorted { $0.count > $1.count }
        for phrase in sortedAsOf {
            if remLower.hasPrefix(phrase) {
                let rhs = String(rem.dropFirst(phrase.count)).trimmingCharacters(in: .whitespaces)
                if let second = NumberLexer.lexLeadingNumber(rhs, lexicon: lex, decimalMode: settings.decimalSeparator, locale: locale),
                   second.remainder.isEmpty, second.decimal != 0 {
                    let pct = (first.decimal / second.decimal) * Decimal(100)
                    return [makeItem(
                        value: pct,
                        suffix: "%",
                        subtitle: "\(fmt(first.decimal, context)) is \(fmt(pct, context))% of \(fmt(second.decimal, context))",
                        context: context
                    )]
                }
            }
        }

        // Case 3: `120 + 30%`, `120 plus 30%`, `120 más 30%`
        for plusWord in lex.pctPlus.sorted(by: { $0.count > $1.count }) {
            let matchesPrefix = (plusWord == "+") ? remLower.hasPrefix("+") : (remLower == plusWord || remLower.hasPrefix(plusWord + " "))
            if matchesPrefix {
                let rhs = String(rem.dropFirst(plusWord.count)).trimmingCharacters(in: .whitespaces)
                if let second = NumberLexer.lexLeadingNumber(rhs, lexicon: lex, decimalMode: settings.decimalSeparator, locale: locale),
                   second.remainder == "%" {
                    let delta = first.decimal * (second.decimal / Decimal(100))
                    let total = first.decimal + delta
                    return [makeItem(
                        value: total,
                        suffix: "",
                        subtitle: "\(fmt(first.decimal, context)) + \(fmt(second.decimal, context))% (+\(fmt(delta, context)))",
                        context: context
                    )]
                }
            }
        }

        // Case 4: `120 - 30%`, `120 minus 30%`, `120 menos 30%`
        for minusWord in lex.pctMinus.sorted(by: { $0.count > $1.count }) {
            let matchesPrefix = (minusWord == "-") ? remLower.hasPrefix("-") : (remLower == minusWord || remLower.hasPrefix(minusWord + " "))
            if matchesPrefix {
                let rhs = String(rem.dropFirst(minusWord.count)).trimmingCharacters(in: .whitespaces)
                if let second = NumberLexer.lexLeadingNumber(rhs, lexicon: lex, decimalMode: settings.decimalSeparator, locale: locale),
                   second.remainder == "%" {
                    let delta = first.decimal * (second.decimal / Decimal(100))
                    let total = first.decimal - delta
                    return [makeItem(
                        value: total,
                        suffix: "",
                        subtitle: "\(fmt(first.decimal, context)) - \(fmt(second.decimal, context))% (-\(fmt(delta, context)))",
                        context: context
                    )]
                }
            }
        }

        return []
    }

    private static func fmt(_ d: Decimal, _ context: EvaluationContext) -> String {
        Formatting.formatDecimal(d, decimals: 2, isCrypto: false, settings: context.settings, locale: context.locale)
    }

    private static let percentIcon = AlfredIcon(path: "images/domains/percent.png")

    private static func makeItem(value: Decimal, suffix: String, subtitle: String, context: EvaluationContext) -> AlfredItem {
        let formatted = fmt(value, context) + suffix
        let raw = Formatting.formatRawDecimal(value, maxFractionDigits: 6)
        return AlfredItem(
            uid: "pct-\(subtitle)",
            title: formatted,
            subtitle: subtitle,
            arg: formatted,
            valid: true,
            icon: percentIcon,
            text: AlfredText(copy: nil, largetype: "\(formatted)\n\(subtitle)"),
            mods: Formatting.buildMods(formattedArg: formatted, rawArg: raw)
        )
    }
}
