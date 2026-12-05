import Foundation

public struct ParsedConversion: Equatable {
    public var amount: Decimal
    public var doubleValue: Double
    public var origin: String
    public var target: String?
    public var inlineBasePx: Double?
}

public enum QueryEvaluator {
    /// Fast pre-check so the CLI avoids loading or fetching exchange rates for non-currency queries.
    public static func detectRateNeeds(
        query: String,
        mode: QueryMode,
        lexicon: Lexicon,
        settings: Settings,
        locale: Locale
    ) -> (needsFiat: Bool, needsCrypto: Bool) {
        switch mode {
        case .units, .time, .vat:
            return (false, false)
        case .currency:
            return (true, true)
        case .auto:
            let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if q.count < 2 || NumberLexer.isPureArithmetic(q) || q.contains("%") {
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

            // Check if target looks like an uppercase 2-6 char crypto ticker (e.g. `100 btc BTT`)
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

        case .auto:
            return AlfredResponse(items: evaluateAuto(q, context: context))
        }
    }

    // MARK: - Auto (Keywordless) Mode

    private static func evaluateAuto(_ q: String, context: EvaluationContext) -> [AlfredItem] {
        guard q.count >= 2 else { return [] }
        if NumberLexer.isPureArithmetic(q) { return [] }

        // 1. Percentages
        if q.contains("%") {
            let pctItems = PercentageEngine.evaluate(q, context: context)
            if !pctItems.isEmpty { return pctItems }
        }

        // 2. Parse `number origin [connector] [target]`
        guard let parsed = parseConversion(q, lexicon: context.lexicon, settings: context.settings, locale: context.locale) else {
            return []
        }

        // 3. Explicit target present -> disambiguate cleanly by target-domain compatibility!
        if let target = parsed.target, !target.isEmpty {
            // 3a. CSS / Typography (`12px to em`, `12pt to px`, `12px in em base 17px`)
            let cssItems = TypographyEngine.evaluate(
                value: parsed.doubleValue,
                originToken: parsed.origin,
                targetToken: target,
                inlineBasePx: parsed.inlineBasePx,
                context: context
            )
            if !cssItems.isEmpty { return cssItems }

            // 3b. Currency / Crypto (`100 usd to mxn`, `10 ton to usd`, `100 btc BTT`, `$100 to eur`)
            // Guard: if origin is in collisionAllowList (e.g. `ton`, `bar`, `ftm`) AND both tokens form a valid
            // physical unit pair (`10 ton to kg`, `10 bar to psi`), let physical units win!
            let unitPair = UnitRegistry.shared.resolvePair(parsed.origin, target, lexicon: context.lexicon)
            let originCollides = CurrencyData.collisionAllowList.contains(parsed.origin.uppercased())
            if !(originCollides && unitPair != nil),
               let origCur = CurrencyEngine.resolve(parsed.origin, lexicon: context.lexicon, rates: context.rates, allowAllCrypto: false),
               let targCur = CurrencyEngine.resolve(target, lexicon: context.lexicon, rates: context.rates, allowAllCrypto: true) {
                if origCur.code != targCur.code,
                   let item = CurrencyEngine.makeResultItem(amount: parsed.amount, from: origCur, to: targCur, context: context) {
                    return [item]
                }
            }

            // 3c. Physical & Data Storage Units (`100 Nm to ftlb`, `100 nm to pm`, `-25F to C`, `200 metros a km`, `10 ton to kg`)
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

        // 4. No target unit specified (`12px`, `12pt`, `100 eur`, `1 btc`, `$50`)
        // 4a. CSS bare unit (`12px`, `2rem`, `12pt` — CSS points first per converged plan)
        let cssBare = TypographyEngine.evaluate(
            value: parsed.doubleValue,
            originToken: parsed.origin,
            targetToken: nil,
            inlineBasePx: parsed.inlineBasePx,
            context: context
        )
        if !cssBare.isEmpty { return cssBare }

        // 4b. Currency / Crypto bare unit -> convert to configured base currencies (`100eur`, `1btc`, `$50`)
        // Avoid hijacking physical units in collision allow-list when bare (e.g., `10 ton`, `10 bar`, `10 min`)
        let isCollisionAllowed = CurrencyData.collisionAllowList.contains(parsed.origin.uppercased())
        if !isCollisionAllowed,
           let origCur = CurrencyEngine.resolve(parsed.origin, lexicon: context.lexicon, rates: context.rates, allowAllCrypto: false) {
            let items = CurrencyEngine.convertToBaseCurrencies(amount: parsed.amount, from: origCur, context: context)
            if !items.isEmpty { return items }
        }

        return []
    }

    // MARK: - Interactive `conv` Mode

    private static func evaluateUnitsInteractive(_ q: String, context: EvaluationContext) -> [AlfredItem] {
        guard let lexed = NumberLexer.lexLeadingNumber(
            q,
            lexicon: context.lexicon,
            decimalMode: context.settings.decimalSeparator,
            locale: context.locale
        ) else {
            return [AlfredItem(title: "Input a Value and Unit", subtitle: "Example: conv 42 km to mi", valid: false)]
        }

        let valStr = Formatting.formatRawDouble(lexed.doubleValue, maxFractionDigits: 4)
        let rem = lexed.remainder

        // Just a number -> show all units
        if rem.isEmpty {
            return UnitRegistry.shared.allUnits.map { u in
                AlfredItem(
                    uid: u.symbol,
                    title: "\(valStr) \(u.symbol)",
                    subtitle: "\(u.name) (\(u.category.rawValue))",
                    autocomplete: "\(valStr) \(u.symbol) to ",
                    valid: false
                )
            }
        }

        let (originPart, targetPart) = splitInteractiveParts(rem, lexicon: context.lexicon)

        // Exact origin match?
        if let originUnit = UnitRegistry.shared.resolve(originPart, lexicon: context.lexicon, allowTempShorthand: true) {
            let candidates = UnitRegistry.shared.search(targetPart ?? "", inCategory: originUnit.category)
                .filter { $0.symbol != originUnit.symbol }

            if let t = targetPart, !t.isEmpty,
               let exactTarget = UnitRegistry.shared.resolve(t, lexicon: context.lexicon, allowTempShorthand: originUnit.category == .temperature),
               exactTarget.category == originUnit.category,
               exactTarget.symbol != originUnit.symbol,
               let item = UnitRegistry.shared.makeResultItem(value: lexed.doubleValue, from: originUnit, to: exactTarget, settings: context.settings, locale: context.locale) {
                return [item]
            }

            return candidates.compactMap { targetUnit in
                UnitRegistry.shared.makeResultItem(
                    value: lexed.doubleValue,
                    from: originUnit,
                    to: targetUnit,
                    settings: context.settings,
                    locale: context.locale
                )
            }
        }

        // Partial origin filter
        let matches = UnitRegistry.shared.search(originPart)
        if matches.isEmpty {
            return [AlfredItem(title: "No Matching Unit", subtitle: "Examples: km, lb, °C, GB, hr", valid: false)]
        }
        return matches.map { u in
            AlfredItem(
                uid: u.symbol,
                title: "\(valStr) \(u.symbol)",
                subtitle: "\(u.name) (\(u.category.rawValue))",
                autocomplete: "\(valStr) \(u.symbol) to ",
                valid: false
            )
        }
    }

    // MARK: - Interactive `cur` Mode

    private static func evaluateCurrencyInteractive(_ q: String, context: EvaluationContext) -> [AlfredItem] {
        guard let lexed = NumberLexer.lexLeadingNumber(
            q,
            lexicon: context.lexicon,
            decimalMode: context.settings.decimalSeparator,
            locale: context.locale
        ) else {
            return [AlfredItem(title: "Input a Value and Currency or Crypto", subtitle: "Example: cur 42 EUR to USD  or  cur 1 BTC to USD", valid: false)]
        }

        if let prefixSym = lexed.prefixSymbol {
            let (_, targetPart) = splitInteractiveParts(lexed.remainder, lexicon: context.lexicon)
            let tf = targetPart ?? (lexed.remainder.isEmpty ? nil : stripLeadingStopWord(lexed.remainder, lexicon: context.lexicon))
            return CurrencyEngine.interactiveBrowse(amount: lexed.decimal, originFilter: prefixSym, targetFilter: tf, context: context)
        }

        let (originPart, targetPart) = splitInteractiveParts(lexed.remainder, lexicon: context.lexicon)
        return CurrencyEngine.interactiveBrowse(amount: lexed.decimal, originFilter: originPart, targetFilter: targetPart, context: context)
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

        // Normalize `=` connector when attached without spaces (`100oz=kg` -> `100oz = kg`)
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

        // Case C: Explicit connector/stop word present (`100 us dollars in mexican pesos`, `200 metros a km`, `100oz = kg`)
        // Careful: `in` can be either the stop word `in` OR the unit `in` (inch)!
        // If `in` is at index 0 (`10 in to cm`), index 0 is NOT a connector.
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
        // Try splitting at every word boundary `k` and pick the first valid split; default to (first, rest).
        if words.count == 2 {
            return ParsedConversion(
                amount: lexed.decimal,
                doubleValue: lexed.doubleValue,
                origin: words[0],
                target: words[1],
                inlineBasePx: inlineBasePx
            )
        }

        // Multi-word without connector: check longest valid origin phrase first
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

        // Maybe the entire phrase is a single multi-word currency/unit with no target (`100 canadian dollars`)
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
