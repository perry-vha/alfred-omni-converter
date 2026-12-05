import Foundation

public enum VATEngine {
    /// Evaluates VAT / Sales Tax queries: `400`, `of 400`, `on 400`, `400 8.875%`, `de 400`
    public static func evaluate(_ rawQuery: String, context: EvaluationContext) -> [AlfredItem] {
        var q = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else {
            return [AlfredItem(
                title: "Calculate Tax / VAT (\(Formatting.formatRawDecimal(context.settings.vatPercentage))%)",
                subtitle: "Example: tax 400, vat 400, or tax 100 8.875%",
                valid: false
            )]
        }

        // Strip leading "of " / "on " / "de " / "av "
        let lower = q.lowercased()
        for word in ["of ", "on ", "de ", "av "] {
            if lower.hasPrefix(word) {
                q = String(q.dropFirst(word.count)).trimmingCharacters(in: .whitespaces)
                break
            }
        }

        guard let num = NumberLexer.lexLeadingNumber(
            q,
            lexicon: context.lexicon,
            decimalMode: context.settings.decimalSeparator,
            locale: context.locale
        ) else {
            return [AlfredItem(
                title: "Enter a number to calculate Tax / VAT",
                subtitle: "Example: tax 400, vat 400, or tax 100 8.875%",
                valid: false
            )]
        }

        var ratePct = context.settings.vatPercentage
        if !num.remainder.isEmpty {
            let remClean = num.remainder.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)
            if let norm = NumberLexer.normalizeNumberString(remClean, mode: context.settings.decimalSeparator, locale: context.locale),
               Double(norm) != nil,
               let overrideRate = Decimal(string: norm, locale: Locale(identifier: "en_US_POSIX")),
               overrideRate >= 0 {
                ratePct = overrideRate
            } else {
                return [AlfredItem(
                    title: "Invalid Tax / VAT Rate: \(num.remainder)",
                    subtitle: "Example: tax 400 8.875%  or  vat 400 20%",
                    valid: false
                )]
            }
        }

        let amount = num.decimal
        let rateFrac = ratePct / Decimal(100)
        let vatAmount = amount * rateFrac
        let plusVat = amount + vatAmount
        let minusVat = amount / (Decimal(1) + rateFrac)
        let includedVat = amount - minusVat

        let amtStr = fmt(amount, context)
        let rateStr = Formatting.formatRawDecimal(ratePct)

        return [
            makeItem(
                uid: "vat-only",
                value: vatAmount,
                subtitle: "Tax / VAT (\(rateStr)%) of \(amtStr)",
                context: context
            ),
            makeItem(
                uid: "vat-plus",
                value: plusVat,
                subtitle: "\(amtStr) + \(rateStr)% Tax / VAT (+\(fmt(vatAmount, context)))",
                context: context
            ),
            makeItem(
                uid: "vat-minus",
                value: minusVat,
                subtitle: "\(amtStr) − \(rateStr)% Tax / VAT (pre-tax; included tax: \(fmt(includedVat, context)))",
                context: context
            ),
        ]
    }

    private static func fmt(_ d: Decimal, _ context: EvaluationContext) -> String {
        Formatting.formatDecimal(d, decimals: 2, isCrypto: false, settings: context.settings, locale: context.locale)
    }

    private static func makeItem(uid: String, value: Decimal, subtitle: String, context: EvaluationContext) -> AlfredItem {
        let formatted = fmt(value, context)
        let raw = Formatting.formatRawDecimal(value, maxFractionDigits: 4)
        return AlfredItem(
            uid: uid,
            title: formatted,
            subtitle: subtitle,
            arg: formatted,
            valid: true,
            mods: Formatting.buildMods(formattedArg: formatted, rawArg: raw)
        )
    }
}
