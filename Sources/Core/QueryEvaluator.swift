import Foundation

public struct ParsedConversion: Equatable {
    public var amount: Decimal
    public var doubleValue: Double
    public var origin: String
    public var target: String?
    public var inlineBasePx: Double?
}

public enum QueryEvaluator {
    private static let unitsIcon = AlfredIcon(path: "images/domains/units.png")

    /// Fast pre-check so the CLI avoids loading or fetching exchange rates for non-currency queries.
    public static func detectRateNeeds(
        query: String,
        mode: QueryMode,
        lexicon: Lexicon,
        settings: Settings,
        locale: Locale
    ) -> (needsFiat: Bool, needsCrypto: Bool) {
        switch mode {
        case .units, .time, .vat, .status:
            return (false, false)
        case .currency:
            return (true, true)
        case .auto:
            let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if q.count < 2 || NumberLexer.isPureArithmetic(q) || q.contains("%") {
                return (false, false)
            }
            // Early-out for inline `100 + tax`, `$100 + tax`, `100 - vat` so `$100 + tax` never touches network
            let dummyCtx = EvaluationContext(locale: locale, settings: settings, lexicon: lexicon)
            if VATEngine.inlineOp(q, context: dummyCtx) != nil {
                return (false, false)
            }

            guard let parsed = parseConversion(q, lexicon: lexicon, settings: settings, locale: locale) else {
                return (false, false)
            }

            // If a valid physical unit pair matches and origin is a known collision ticker (e.g. `10 ton to kg`, `10 bar to psi`),
            // never touch the network or currency cache.
            if let target = parsed.target, !target.isEmpty {
                let unitPair = UnitRegistry.shared.resolvePair(parsed.origin, target, lexicon: lexicon)
                let originCollides = CurrencyData.collisionAllowList.contains(parsed.origin.uppercased())
                if unitPair != nil && (originCollides || CurrencyEngine.resolve(target, lexicon: lexicon, rates: RateSnapshot(), allowAllCrypto: false) == nil) {
                    return (false, false)
                }
            } else if CurrencyData.collisionAllowList.contains(parsed.origin.uppercased()) {
                return (false, false)
            }

            let emptyRates = RateSnapshot()
            let origCur = CurrencyEngine.resolve(parsed.origin, lexicon: lexicon, rates: emptyRates, allowAllCrypto: false)
            let targCur = parsed.target.flatMap { CurrencyEngine.resolve($0, lexicon: lexicon, rates: emptyRates, allowAllCrypto: false) }

            let targetLooksCryptoTicker = parsed.target.map { t in
                t.count >= 2 && t.count <= 6 && t.allSatisfy({ $0.isLetter }) && UnitRegistry.shared.resolve(t, lexicon: lexicon) == nil
            } ?? false

            let needsFiat = (origCur != nil && !origCur!.isCrypto)
                || (targCur != nil && !targCur!.isCrypto)
                || (origCur != nil && parsed.target == nil)
            let needsCrypto = (origCur?.isCrypto == true)
                || (targCur?.isCrypto == true)
                || (origCur != nil && targetLooksCryptoTicker)
            return (needsFiat, needsCrypto)
        }
    }

    public static func evaluate(
        query rawQuery: String,
        mode: QueryMode,
        context: EvaluationContext
    ) -> AlfredResponse {
        let q = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        switch mode {
        case .vat:
            return AlfredResponse(items: VATEngine.evaluate(q, context: context))

        case .time:
            return AlfredResponse(items: TimeEngine.evaluate(q, context: context))

        case .units:
            return AlfredResponse(items: evaluateUnitsInteractive(q, context: context))

        case .currency:
            return AlfredResponse(items: evaluateCurrencyInteractive(q, context: context))

        case .status:
            return AlfredResponse(items: evaluateStatusMenu(q, context: context))

        case .auto:
            // Strip `autocomplete` in keywordless mode so pressing Tab never prepends a duplicate prefix digit.
            let items = evaluateAuto(q, context: context).map { item -> AlfredItem in
                var copy = item
                copy.autocomplete = nil
                return copy
            }
            return AlfredResponse(items: items)
        }
    }

    // MARK: - `omni` Utility Menu

    private static func evaluateStatusMenu(_ filter: String, context: EvaluationContext) -> [AlfredItem] {
        let fiatText: String
        if let f = context.rates.fiat {
            fiatText = "\(f.source) · \(f.rates.count) currencies · \(CurrencyEngine.ageLabel(f.updatedAt, now: context.now))"
        } else {
            fiatText = "not cached yet"
        }

        let cryptoText: String
        if let c = context.rates.crypto {
            cryptoText = "\(c.source) · \(c.rates.count) coins · \(CurrencyEngine.ageLabel(c.updatedAt, now: context.now))"
        } else {
            cryptoText = "not cached yet"
        }

        let aliasStats = context.lexicon.customAliasStats
        let aliasSubtitle = "Custom aliases: \(aliasStats.loaded) loaded, \(aliasStats.ignored) ignored"

        let allItems: [AlfredItem] = [
            AlfredItem(
                title: "Refresh Exchange Rates Now",
                subtitle: "Fiat: \(fiatText)  |  Crypto: \(cryptoText)",
                arg: "refresh",
                valid: true
            ),
            AlfredItem(
                title: "Clear Rate Cache",
                subtitle: "Delete cached fiat & crypto rates so next query fetches fresh data",
                arg: "clear",
                valid: true
            ),
            AlfredItem(
                title: "Omni Converter Status",
                subtitle: aliasSubtitle,
                valid: false
            ),
        ]

        let q = filter.lowercased()
        guard !q.isEmpty else { return allItems }
        let matched = allItems.filter {
            $0.title.lowercased().contains(q) || $0.subtitle.lowercased().contains(q)
        }
        return matched.isEmpty ? allItems : matched
    }

    // MARK: - Auto (Keywordless) Mode

    private static func evaluateAuto(_ q: String, context: EvaluationContext) -> [AlfredItem] {
        guard q.count >= 2 else { return [] }
        if NumberLexer.isPureArithmetic(q) { return [] }

        // 1. Inline tax / VAT (`100 + tax`, `100 - tax`, `$100 + tax`, `100 + vat`)
        if let inlineTax = VATEngine.inlineOp(q, context: context) {
            return VATEngine.evaluateInline(amount: inlineTax.amount, add: inlineTax.add, context: context)
        }

        // 2. Percentages
        if q.contains("%") {
            let pctItems = PercentageEngine.evaluate(q, context: context)
            if !pctItems.isEmpty { return pctItems }
        }

        // 3. Parse `number origin [connector] [target]`
        guard let parsed = parseConversion(q, lexicon: context.lexicon, settings: context.settings, locale: context.locale) else {
            return []
        }

        // 4. Explicit target present -> disambiguate cleanly by target-domain compatibility!
        if let target = parsed.target, !target.isEmpty {
            // 4a. CSS / Typography (`12px to em`, `12pt to px`, `12px in em base 17px`)
            let cssItems = TypographyEngine.evaluate(
                value: parsed.doubleValue,
                originToken: parsed.origin,
                targetToken: target,
                inlineBasePx: parsed.inlineBasePx,
                context: context
            )
            if !cssItems.isEmpty { return cssItems }

            // 4b. Currency / Crypto (`100 usd to mxn`, `10 ton to usd`, `100 btc BTT`, `$100 to eur`)
            let unitPair = UnitRegistry.shared.resolvePair(parsed.origin, target, lexicon: context.lexicon)
            let originCollides = CurrencyData.collisionAllowList.contains(parsed.origin.uppercased())
            if !(originCollides && unitPair != nil),
               let origCur = CurrencyEngine.resolve(parsed.origin, lexicon: context.lexicon, rates: context.rates, allowAllCrypto: false),
               let targCur = CurrencyEngine.resolve(target, lexicon: context.lexicon, rates: context.rates, allowAllCrypto: true) {
                if origCur.code != targCur.code {
                    if let item = CurrencyEngine.makeResultItem(amount: parsed.amount, from: origCur, to: targCur, context: context) {
                        return [item]
                    }
                    // Strictly when both sides resolved as currencies/crypto but rate is unavailable:
                    return [AlfredItem(
                        title: "Rates unavailable for \(origCur.code) → \(targCur.code)",
                        subtitle: "Check your connection or run `omni` to refresh exchange rates",
                        valid: false,
                        icon: CurrencyEngine.icon(for: targCur)
                    )]
                }
            }

            // 4c. Physical & Data Storage Units (`100 Nm to ftlb`, `100 nm to pm`, `-25F to C`, `200 metros a km`, `10 ton to kg`)
            if let (fromUnit, toUnit) = unitPair {
                if let item = UnitRegistry.shared.makeResultItem(
                    value: parsed.doubleValue,
                    from: fromUnit,
                    to: toUnit,
                    settings: context.settings,
                    locale: context.locale
                ) {
                    return [item]
                }
            }

            return []
        }

        // 5. No target unit specified (`12px`, `12pt`, `100 eur`, `1 btc`, `$50`)
        let cssBare = TypographyEngine.evaluate(
            value: parsed.doubleValue,
            originToken: parsed.origin,
            targetToken: nil,
            inlineBasePx: parsed.inlineBasePx,
            context: context
        )
        if !cssBare.isEmpty { return cssBare }

        let isCollisionAllowed = CurrencyData.collisionAllowList.contains(parsed.origin.uppercased())
        if !isCollisionAllowed,
           let origCur = CurrencyEngine.resolve(parsed.origin, lexicon: context.lexicon, rates: context.rates, allowAllCrypto: false) {
            let items = CurrencyEngine.convertToBaseCurrencies(amount: parsed.amount, from: origCur, context: context)
            if !items.isEmpty { return items }
        }

        return []
    }

    // MARK: - Interactive `conv` Mode (popular-first, implicit 1, never empty)

    private static func evaluateUnitsInteractive(_ q: String, context: EvaluationContext) -> [AlfredItem] {
        guard !q.isEmpty else {
            return [AlfredItem(
                title: "Input a Value and Unit",
                subtitle: "Examples: conv 42 km to mi  or  conv km to mi",
                valid: false,
                icon: unitsIcon
            )]
        }

        let numVal: Double
        let rem: String
        if let lexed = NumberLexer.lexLeadingNumber(
            q,
            lexicon: context.lexicon,
            decimalMode: context.settings.decimalSeparator,
            locale: context.locale
        ) {
            numVal = lexed.doubleValue
            rem = lexed.remainder
        } else {
            // Implicit 1 when query starts with a unit (`conv km to mi`, `conv mile`)
            numVal = 1.0
            rem = q
        }

        let valStr = Formatting.formatRawDouble(numVal, maxFractionDigits: 4)

        // Just a number -> show popular units first!
        if rem.isEmpty {
            return UnitRegistry.shared.popularOrderedUnits.map { u in
                AlfredItem(
                    uid: u.symbol,
                    title: "\(valStr) \(u.symbol)",
                    subtitle: "\(u.name) (\(u.category.rawValue))",
                    autocomplete: "\(valStr) \(u.symbol) to ",
                    valid: false,
                    icon: unitsIcon
                )
            }
        }

        let (originPart, targetPart) = splitInteractiveParts(rem, lexicon: context.lexicon)

        // Exact origin match?
        if let originUnit = UnitRegistry.shared.resolve(originPart, lexicon: context.lexicon, allowTempShorthand: true) {
            if let t = targetPart, !t.isEmpty {
                // Exact compatible target
                if let exactTarget = UnitRegistry.shared.resolve(t, lexicon: context.lexicon, allowTempShorthand: originUnit.category == .temperature) {
                    if exactTarget.category == originUnit.category {
                        if exactTarget.symbol != originUnit.symbol,
                           let item = UnitRegistry.shared.makeResultItem(value: numVal, from: originUnit, to: exactTarget, settings: context.settings, locale: context.locale) {
                            return [item]
                        }
                    } else {
                        return [AlfredItem(
                            title: "Can't convert \(originUnit.name) to \(exactTarget.name)",
                            subtitle: "\(originUnit.category.rawValue) and \(exactTarget.category.rawValue) are different kinds of unit",
                            valid: false,
                            icon: unitsIcon
                        )]
                    }
                }
            }

            let candidates = UnitRegistry.shared.search(targetPart ?? "", inCategory: originUnit.category)
                .filter { $0.symbol != originUnit.symbol }

            let rows = candidates.compactMap { targetUnit in
                UnitRegistry.shared.makeResultItem(
                    value: numVal,
                    from: originUnit,
                    to: targetUnit,
                    settings: context.settings,
                    locale: context.locale
                )
            }
            if rows.isEmpty {
                let tf = targetPart ?? ""
                return [AlfredItem(
                    title: "No \(originUnit.category.rawValue.lowercased()) unit matching “\(tf)”",
                    subtitle: "Delete “\(tf)” to see all compatible \(originUnit.category.rawValue.lowercased()) units",
                    valid: false,
                    icon: unitsIcon
                )]
            }
            return rows
        }

        // Partial origin filter
        let matches = UnitRegistry.shared.search(originPart)
        if matches.isEmpty {
            return [AlfredItem(
                title: "No unit matching “\(originPart)”",
                subtitle: "Examples: km, mi, lb, °C, GB, hr, day",
                valid: false,
                icon: unitsIcon
            )]
        }
        return matches.map { u in
            AlfredItem(
                uid: u.symbol,
                title: "\(valStr) \(u.symbol)",
                subtitle: "\(u.name) (\(u.category.rawValue))",
                autocomplete: "\(valStr) \(u.symbol) to ",
                valid: false,
                icon: unitsIcon
            )
        }
    }

    // MARK: - Interactive `cur` Mode (implicit 1, never empty)

    private static func evaluateCurrencyInteractive(_ q: String, context: EvaluationContext) -> [AlfredItem] {
        guard !q.isEmpty else {
            return [AlfredItem(
                title: "Input a Value and Currency or Crypto",
                subtitle: "Examples: cur 42 EUR to USD, cur usd eur, or cur btc usd",
                valid: false
            )]
        }

        if let lexed = NumberLexer.lexLeadingNumber(
            q,
            lexicon: context.lexicon,
            decimalMode: context.settings.decimalSeparator,
            locale: context.locale
        ) {
            if let prefixSym = lexed.prefixSymbol {
                let (_, targetPart) = splitInteractiveParts(lexed.remainder, lexicon: context.lexicon)
                let tf = targetPart ?? (lexed.remainder.isEmpty ? nil : stripLeadingStopWord(lexed.remainder, lexicon: context.lexicon))
                return CurrencyEngine.interactiveBrowse(amount: lexed.decimal, originFilter: prefixSym, targetFilter: tf, context: context)
            }
            let (originPart, targetPart) = splitInteractiveParts(lexed.remainder, lexicon: context.lexicon)
            return CurrencyEngine.interactiveBrowse(amount: lexed.decimal, originFilter: originPart, targetFilter: targetPart, context: context)
        }

        // Implicit 1 when query starts with a currency or crypto (`cur usd eur`, `cur btc`)
        let (originPart, targetPart) = splitInteractiveParts(q, lexicon: context.lexicon)
        return CurrencyEngine.interactiveBrowse(amount: Decimal(1), originFilter: originPart, targetFilter: targetPart, context: context)
    }

    // MARK: - Grammar Parser

    public static func parseConversion(
        _ q: String,
        lexicon: Lexicon,
        settings: Settings,
        locale: Locale
    ) -> ParsedConversion? {
        guard let lexed = NumberLexer.lexLeadingNumber(
            q,
            lexicon: lexicon,
            decimalMode: settings.decimalSeparator,
            locale: locale
        ) else {
            return nil
        }

        var rem = lexed.remainder

        // Extract optional trailing `base <N>[px]` for CSS conversions (`12px in em base 17px`)
        var inlineBasePx: Double? = nil
        if let baseRange = rem.range(of: " base ", options: .caseInsensitive) {
            let baseValStr = String(rem[baseRange.upperBound...])
                .lowercased()
                .replacingOccurrences(of: "px", with: "")
                .trimmingCharacters(in: .whitespaces)
            if let b = Double(baseValStr), b > 0 {
                inlineBasePx = b
                rem = String(rem[..<baseRange.lowerBound]).trimmingCharacters(in: .whitespaces)
            }
        }

        // Case A: Leading currency symbol (`$100 to eur`, `€50`)
        if let sym = lexed.prefixSymbol {
            let target = stripLeadingStopWord(rem, lexicon: lexicon)
            return ParsedConversion(
                amount: lexed.decimal,
                doubleValue: lexed.doubleValue,
                origin: sym,
                target: target.isEmpty ? nil : target,
                inlineBasePx: inlineBasePx
            )
        }

        guard !rem.isEmpty else { return nil }

        let normalizedRem = rem.replacingOccurrences(of: "=", with: " = ")
        let words = normalizedRem.split(whereSeparator: { $0.isWhitespace }).map { String($0) }
        guard !words.isEmpty else { return nil }

        // Case B: Single token (`100eur`, `12px`, `1btc`, `100€`)
        if words.count == 1 {
            return ParsedConversion(
                amount: lexed.decimal,
                doubleValue: lexed.doubleValue,
                origin: words[0],
                target: nil,
                inlineBasePx: inlineBasePx
            )
        }

        // Case C: Explicit connector/stop word present
        for i in 1..<(words.count - 1) {
            let wLower = words[i].lowercased()
            if lexicon.stopWords.contains(wLower) {
                let lhs = words[0..<i].joined(separator: " ")
                let rhs = words[(i + 1)...].joined(separator: " ")
                return ParsedConversion(
                    amount: lexed.decimal,
                    doubleValue: lexed.doubleValue,
                    origin: lhs,
                    target: rhs,
                    inlineBasePx: inlineBasePx
                )
            }
        }

        // Case D: No stop word (`100km m`, `100 usd mxn`, `100¥ €`, `2500 usd eth`, `100 canadian dollars mxn`)
        if words.count == 2 {
            return ParsedConversion(
                amount: lexed.decimal,
                doubleValue: lexed.doubleValue,
                origin: words[0],
                target: words[1],
                inlineBasePx: inlineBasePx
            )
        }

        let emptyRates = RateSnapshot()
        for k in stride(from: words.count - 1, through: 1, by: -1) {
            let lhs = words[0..<k].joined(separator: " ")
            let rhs = words[k...].joined(separator: " ")
            let lhsIsUnit = UnitRegistry.shared.resolve(lhs, lexicon: lexicon) != nil
            let lhsIsCur = CurrencyEngine.resolve(lhs, lexicon: lexicon, rates: emptyRates, allowAllCrypto: false) != nil
            if lhsIsUnit || lhsIsCur {
                return ParsedConversion(
                    amount: lexed.decimal,
                    doubleValue: lexed.doubleValue,
                    origin: lhs,
                    target: rhs,
                    inlineBasePx: inlineBasePx
                )
            }
        }

        return ParsedConversion(
            amount: lexed.decimal,
            doubleValue: lexed.doubleValue,
            origin: words.joined(separator: " "),
            target: nil,
            inlineBasePx: inlineBasePx
        )
    }

    private static func stripLeadingStopWord(_ s: String, lexicon: Lexicon) -> String {
        let trimmed = s.trimmingCharacters(in: .whitespaces)
        let words = trimmed.split(whereSeparator: { $0.isWhitespace }).map { String($0) }
        guard let first = words.first else { return "" }
        if lexicon.stopWords.contains(first.lowercased()) {
            return words.dropFirst().joined(separator: " ")
        }
        return trimmed
    }

    private static func splitInteractiveParts(_ rem: String, lexicon: Lexicon) -> (String, String?) {
        let words = rem.replacingOccurrences(of: "=", with: " = ")
            .split(whereSeparator: { $0.isWhitespace })
            .map { String($0) }
        guard !words.isEmpty else { return ("", nil) }
        if words.count == 1 {
            return (words[0], nil)
        }
        for i in 1..<words.count {
            if lexicon.stopWords.contains(words[i].lowercased()) {
                let lhs = words[0..<i].joined(separator: " ")
                let rhs = (i + 1 < words.count) ? words[(i + 1)...].joined(separator: " ") : ""
                return (lhs, rhs)
            }
        }
        return (words[0], words.dropFirst().joined(separator: " "))
    }
}
