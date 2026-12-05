import Foundation

public enum VATEngine {
    private static let taxIcon = AlfredIcon(path: "images/domains/tax.png")

    /// Detects keywordless inline tax expressions: `100 + tax`, `100+vat`, `$100 + tax`, `100 - tax`, `100 + iva`.
    public static func inlineOp(_ q: String, context: EvaluationContext) -> (amount: Decimal, add: Bool)? {
        guard let num = NumberLexer.lexLeadingNumber(
            q,
            lexicon: context.lexicon,
            decimalMode: context.settings.decimalSeparator,
            locale: context.locale
        ),
        let op = num.remainder.first,
        "+-−".contains(op) else {
            return nil
        }
        let word = num.remainder.dropFirst().trimmingCharacters(in: .whitespaces).lowercased()
        guard context.lexicon.taxWords.contains(word) else { return nil }
        return (num.decimal, op == "+")
    }

    /// Evaluates keywordless `100 + tax` or `100 - tax`.
    /// Omits `uid` so Alfred's learning never reorders [Total, Tax] or [Pre-tax, Included tax].
    public static func evaluateInline(amount: Decimal, add: Bool, context: EvaluationContext) -> [AlfredItem] {
        guard let ratePct = context.settings.vatPercentage else {
            return [unsetHintItem()]
        }
        let rateFrac = ratePct / Decimal(100)
        let amtStr = fmt(amount, context)
        let rateStr = Formatting.formatRawDecimal(ratePct)

        if add {
            let taxAmt = amount * rateFrac
            let total = amount + taxAmt
            return [
                makeItem(
                    uid: nil,
                    value: total,
                    subtitle: "\(amtStr) + \(rateStr)% tax (+\(fmt(taxAmt, context)))",
                    largeType: "\(amtStr) + \(rateStr)% tax = \(fmt(total, context))\nTax amount: \(fmt(taxAmt, context))",
                    context: context
                ),
                makeItem(
                    uid: nil,
                    value: taxAmt,
                    subtitle: "Tax (\(rateStr)%) of \(amtStr)",
                    largeType: "\(rateStr)% tax of \(amtStr) = \(fmt(taxAmt, context))\nTotal with tax: \(fmt(total, context))",
                    context: context
                ),
            ]
        } else {
            let preTax = amount / (Decimal(1) + rateFrac)
            let includedTax = amount - preTax
            return [
                makeItem(
                    uid: nil,
                    value: preTax,
                    subtitle: "\(amtStr) − \(rateStr)% tax (pre-tax; included tax: \(fmt(includedTax, context)))",
                    largeType: "\(amtStr) excluding \(rateStr)% tax = \(fmt(preTax, context))\nIncluded tax: \(fmt(includedTax, context))",
                    context: context
                ),
                makeItem(
                    uid: nil,
                    value: includedTax,
                    subtitle: "Included tax (\(rateStr)%) in \(amtStr)",
                    largeType: "Included \(rateStr)% tax in \(amtStr) = \(fmt(includedTax, context))\nPre-tax amount: \(fmt(preTax, context))",
                    context: context
                ),
            ]
        }
    }

    /// Evaluates keyword `vat` / `tax` queries: `400`, `of 400`, `on 400`, `400 8.875%`, `de 400`
    public static func evaluate(_ rawQuery: String, context: EvaluationContext) -> [AlfredItem] {
        var q = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else {
            if let rate = context.settings.vatPercentage {
                return [AlfredItem(
                    title: "Calculate Tax / VAT (\(Formatting.formatRawDecimal(rate))%)",
                    subtitle: "Example: tax 400, vat 400, or tax 100 8.875%",
                    valid: false,
                    icon: taxIcon
                )]
            }
            return [unsetHintItem()]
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
                valid: false,
                icon: taxIcon
            )]
        }

        var ratePctOpt: Decimal? = context.settings.vatPercentage
        if !num.remainder.isEmpty {
            let remClean = num.remainder.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)
            if let norm = NumberLexer.normalizeNumberString(remClean, mode: context.settings.decimalSeparator, locale: context.locale),
               Double(norm) != nil,
               let overrideRate = Decimal(string: norm, locale: Locale(identifier: "en_US_POSIX")),
               overrideRate >= 0 {
                ratePctOpt = overrideRate
            } else {
                return [AlfredItem(
                    title: "Invalid Tax / VAT Rate: \(num.remainder)",
                    subtitle: "Example: tax 400 8.875%  or  vat 400 20%",
                    valid: false,
                    icon: taxIcon
                )]
            }
        }

        guard let ratePct = ratePctOpt else {
            return [unsetHintItem()]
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
                uid: nil,
                value: vatAmount,
                subtitle: "Tax / VAT (\(rateStr)%) of \(amtStr)",
                largeType: "Tax / VAT (\(rateStr)%) of \(amtStr) = \(fmt(vatAmount, context))\nTotal with tax: \(fmt(plusVat, context))",
                context: context
            ),
            makeItem(
                uid: nil,
                value: plusVat,
                subtitle: "\(amtStr) + \(rateStr)% Tax / VAT (+\(fmt(vatAmount, context)))",
                largeType: "\(amtStr) + \(rateStr)% tax = \(fmt(plusVat, context))\nTax amount: \(fmt(vatAmount, context))",
                context: context
            ),
            makeItem(
                uid: nil,
                value: minusVat,
                subtitle: "\(amtStr) − \(rateStr)% Tax / VAT (pre-tax; included tax: \(fmt(includedVat, context)))",
                largeType: "\(amtStr) pre-tax (\(rateStr)%) = \(fmt(minusVat, context))\nIncluded tax: \(fmt(includedVat, context))",
                context: context
            ),
        ]
    }

    private static func unsetHintItem() -> AlfredItem {
        AlfredItem(
            title: "Set a default Tax / VAT rate",
            subtitle: "Configure Workflow → Tax / VAT Rate, or type it inline: tax 400 8.875%",
            valid: false,
            icon: taxIcon
        )
    }

    private static func fmt(_ d: Decimal, _ context: EvaluationContext) -> String {
        Formatting.formatDecimal(d, decimals: 2, isCrypto: false, settings: context.settings, locale: context.locale)
    }

    private static func makeItem(uid: String?, value: Decimal, subtitle: String, largeType: String, context: EvaluationContext) -> AlfredItem {
        let formatted = fmt(value, context)
        let raw = Formatting.formatRawDecimal(value, maxFractionDigits: 4)
        return AlfredItem(
            uid: uid,
            title: formatted,
            subtitle: subtitle,
            arg: formatted,
            valid: true,
            icon: taxIcon,
            text: AlfredText(copy: nil, largetype: largeType),
            mods: Formatting.buildMods(formattedArg: formatted, rawArg: raw)
        )
    }
}
