import Foundation

public struct ResolvedCurrency: Equatable {
    public let code: String
    public let name: String
    public let isCrypto: Bool
}

public enum CurrencyEngine {
    /// Resolves a currency or crypto token (symbol, ISO code, curated/live crypto ticker, or alias).
    /// When `allowAllCrypto` is false (keywordless mode), only curated crypto + lexicon aliases match.
    /// When `allowAllCrypto` is true (`cur` mode), any ticker present in `rates.crypto` also matches.
    public static func resolve(
        _ rawToken: String,
        lexicon: Lexicon,
        rates: RateSnapshot,
        allowAllCrypto: Bool
    ) -> ResolvedCurrency? {
        let token = rawToken.trimmingCharacters(in: .whitespaces)
        guard !token.isEmpty else { return nil }

        // 1. Exact currency symbol (`$`, `€`, `£`, `¥`, `C$`, `R$`, `₿`, etc.)
        if let code = lexicon.currencySymbols[token] {
            if let name = CurrencyData.fiatNames[code] {
                return ResolvedCurrency(code: code, name: name, isCrypto: false)
            }
            if let name = CurrencyData.curatedCryptoNames[code] {
                return ResolvedCurrency(code: code, name: name, isCrypto: true)
            }
        }

        let upper = token.uppercased()
        let lower = token.lowercased()

        // 2. Fiat ISO code (fiat always wins over crypto on code overlap)
        if let fiatName = CurrencyData.fiatNames[upper] {
            return ResolvedCurrency(code: upper, name: fiatName, isCrypto: false)
        }

        // 3. Lexicon currency alias (handles `dollars`, `us dollars`, `mexican pesos`, `dolares`, etc.)
        if let code = lexicon.currencyAliases[lower], let fiatName = CurrencyData.fiatNames[code] {
            return ResolvedCurrency(code: code, name: fiatName, isCrypto: false)
        }

        // 4. Lexicon crypto alias (handles `bitcoin`, `bitcoins`, `ethereum`, `solana`, etc.)
        if let code = lexicon.cryptoAliases[lower] {
            let name = CurrencyData.curatedCryptoNames[code] ?? code
            return ResolvedCurrency(code: code, name: name, isCrypto: true)
        }

        // 5. Curated crypto ticker (exact or case-insensitive)
        if let cryptoName = CurrencyData.curatedCryptoNames[upper] {
            return ResolvedCurrency(code: upper, name: cryptoName, isCrypto: true)
        }

        // 6. Curated crypto full name (O(1) precomputed map)
        if let code = CurrencyData.curatedCryptoByLowerName[lower],
           let name = CurrencyData.curatedCryptoNames[code] {
            return ResolvedCurrency(code: code, name: name, isCrypto: true)
        }

        // 7. Long-tail crypto ticker in live snapshot (when allowed, or when exact uppercase ticker in rates.crypto)
        if let cryptoRates = rates.crypto?.rates, cryptoRates[upper] != nil {
            if allowAllCrypto || (token.count >= 3 && token == upper && !CurrencyData.collisionAllowList.contains(upper)) {
                return ResolvedCurrency(code: upper, name: CurrencyData.curatedCryptoNames[upper] ?? upper, isCrypto: true)
            }
        }

        return nil
    }

    /// Looks up rate (1 USD = X currency) with fiat winning for fiat codes.
    public static func ratePerUSD(for currency: ResolvedCurrency, rates: RateSnapshot) -> (rate: Decimal, snapshot: RateSourceSnapshot)? {
        if !currency.isCrypto {
            if currency.code == "USD", let snap = rates.fiat {
                return (1, snap)
            }
            if let snap = rates.fiat, let r = snap.rates[currency.code], r > 0 {
                return (r, snap)
            }
            return nil
        } else {
            if let snap = rates.crypto, let r = snap.rates[currency.code], r > 0 {
                return (r, snap)
            }
            return nil
        }
    }

    /// Converts `amount` from `origin` to `target` using `Decimal` and USD as the single pivot.
    public static func convert(
        amount: Decimal,
        from origin: ResolvedCurrency,
        to target: ResolvedCurrency,
        rates: RateSnapshot
    ) -> (converted: Decimal, singleUnitRate: Decimal, subtitleNote: String)? {
        guard let (originRate, originSnap) = ratePerUSD(for: origin, rates: rates),
              let (targetRate, targetSnap) = ratePerUSD(for: target, rates: rates),
              originRate > 0 else {
            return nil
        }

        let singleUnitRate = targetRate / originRate
        let converted = amount * singleUnitRate

        let note = timestampNote(originSnap: originSnap, targetSnap: targetSnap)
        return (converted, singleUnitRate, note)
    }

    private static let shortDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateStyle = .short
        df.timeStyle = .short
        return df
    }()

    private static func timestampNote(originSnap: RateSourceSnapshot, targetSnap: RateSourceSnapshot) -> String {
        func label(_ snap: RateSourceSnapshot) -> String {
            let d = shortDateFormatter.string(from: snap.updatedAt)
            return snap.isBundledSeed ? "bundled rates from \(d)" : "\(snap.source) \(d)"
        }

        if originSnap.source == targetSnap.source && originSnap.updatedAt == targetSnap.updatedAt {
            return label(originSnap)
        }
        return "\(label(originSnap)) · \(label(targetSnap))"
    }

    public static func makeResultItem(
        amount: Decimal,
        from origin: ResolvedCurrency,
        to target: ResolvedCurrency,
        context: EvaluationContext
    ) -> AlfredItem? {
        guard let res = convert(amount: amount, from: origin, to: target, rates: context.rates) else {
            return nil
        }

        let decimals = target.isCrypto ? context.settings.cryptoDecimals : context.settings.currencyDecimals
        let formatted = Formatting.formatDecimal(
            res.converted,
            decimals: decimals,
            isCrypto: target.isCrypto,
            settings: context.settings,
            locale: context.locale
        )
        let raw = Formatting.formatRawDecimal(res.converted, maxFractionDigits: target.isCrypto ? 8 : 4)
        let rateFormatted = Formatting.formatDecimal(
            res.singleUnitRate,
            decimals: target.isCrypto ? -1 : max(2, decimals),
            isCrypto: target.isCrypto,
            settings: context.settings,
            locale: context.locale
        )

        let title = "\(formatted) \(target.code)"
        let subtitle = "\(origin.name) → \(target.name)  (\(res.subtitleNote))"
        let copyArg = formatted

        let icon: AlfredIcon? = !target.isCrypto ? AlfredIcon(path: "images/flags/\(target.code).png") : nil

        return AlfredItem(
            uid: "\(origin.code)->\(target.code)",
            title: title,
            subtitle: subtitle,
            arg: copyArg,
            autocomplete: "\(Formatting.formatRawDecimal(amount)) \(origin.code) to \(target.code)",
            valid: true,
            icon: icon,
            mods: Formatting.buildMods(
                formattedArg: copyArg,
                rawArg: raw,
                unitRateArg: rateFormatted,
                unitRateSubtitle: "Copy single-unit rate (1 \(origin.code) = \(rateFormatted) \(target.code))"
            )
        )
    }

    /// Converts a single currency/crypto (`100 eur`, `1 btc`) to configured `baseCurrencies`.
    public static func convertToBaseCurrencies(
        amount: Decimal,
        from origin: ResolvedCurrency,
        context: EvaluationContext
    ) -> [AlfredItem] {
        var targets: [ResolvedCurrency] = []
        for code in context.settings.baseCurrencies {
            if code == origin.code { continue }
            if let name = CurrencyData.fiatNames[code] {
                targets.append(ResolvedCurrency(code: code, name: name, isCrypto: false))
            } else if let name = CurrencyData.curatedCryptoNames[code] {
                targets.append(ResolvedCurrency(code: code, name: name, isCrypto: true))
            }
        }
        if targets.isEmpty {
            let fallback = origin.code == "USD" ? "EUR" : "USD"
            if let name = CurrencyData.fiatNames[fallback] {
                targets.append(ResolvedCurrency(code: fallback, name: name, isCrypto: false))
            }
        }
        return targets.compactMap { makeResultItem(amount: amount, from: origin, to: $0, context: context) }
    }

    /// Interactive browsing for `cur` keyword (preserves Currency Converter's discoverability + adds crypto!).
    public static func interactiveBrowse(
        amount: Decimal,
        originFilter: String,
        targetFilter: String?,
        context: EvaluationContext
    ) -> [AlfredItem] {
        let allEntries = buildBrowseCatalog(rates: context.rates)
        let amountStr = Formatting.formatRawDecimal(amount)

        if originFilter.isEmpty {
            return allEntries.prefix(60).map { entry in
                AlfredItem(
                    uid: entry.code,
                    title: "\(amountStr) \(entry.code)",
                    subtitle: entry.name + (entry.isCrypto ? " (Crypto)" : ""),
                    autocomplete: "\(amountStr) \(entry.code) to ",
                    valid: false,
                    icon: entry.isCrypto ? nil : AlfredIcon(path: "images/flags/\(entry.code).png")
                )
            }
        }

        // Exact origin match?
        if let exactOrigin = resolve(originFilter, lexicon: context.lexicon, rates: context.rates, allowAllCrypto: true) {
            let tf = (targetFilter ?? "").trimmingCharacters(in: .whitespaces).lowercased()
            let targets: [ResolvedCurrency]
            if tf.isEmpty {
                // Bubble base currencies + popular fiat + popular crypto first
                targets = allEntries.filter { $0.code != exactOrigin.code }
            } else if let exactTarget = resolve(tf, lexicon: context.lexicon, rates: context.rates, allowAllCrypto: true),
                      exactTarget.code != exactOrigin.code {
                targets = [exactTarget]
            } else {
                targets = allEntries.filter { e in
                    e.code != exactOrigin.code &&
                    (e.code.lowercased().hasPrefix(tf) || e.name.lowercased().contains(tf))
                }
            }
            return targets.prefix(40).compactMap { makeResultItem(amount: amount, from: exactOrigin, to: $0, context: context) }
        }

        // Partial origin filter
        let q = originFilter.lowercased()
        let matches = allEntries.filter { e in
            e.code.lowercased().hasPrefix(q) || e.name.lowercased().contains(q)
        }
        if matches.isEmpty {
            return [AlfredItem(title: "Input a Valid Currency or Crypto", subtitle: "Examples: USD, EUR, BTC, ETH, SOL", valid: false)]
        }
        return matches.prefix(40).map { entry in
            AlfredItem(
                uid: entry.code,
                title: "\(amountStr) \(entry.code)",
                subtitle: entry.name + (entry.isCrypto ? " (Crypto)" : ""),
                autocomplete: "\(amountStr) \(entry.code) to ",
                valid: false,
                icon: entry.isCrypto ? nil : AlfredIcon(path: "images/flags/\(entry.code).png")
            )
        }
    }

    private static func buildBrowseCatalog(rates: RateSnapshot) -> [ResolvedCurrency] {
        var seen = Set<String>()
        var result: [ResolvedCurrency] = []

        func addFiat(_ code: String) {
            guard !seen.contains(code), let name = CurrencyData.fiatNames[code] else { return }
            seen.insert(code)
            result.append(ResolvedCurrency(code: code, name: name, isCrypto: false))
        }
        func addCrypto(_ code: String) {
            guard !seen.contains(code) else { return }
            seen.insert(code)
            let name = CurrencyData.curatedCryptoNames[code] ?? code
            result.append(ResolvedCurrency(code: code, name: name, isCrypto: true))
        }

        for c in CurrencyData.popularFiat { addFiat(c) }
        for c in CurrencyData.popularCrypto { addCrypto(c) }
        for c in CurrencyData.fiatNames.keys.sorted() { addFiat(c) }
        for c in CurrencyData.curatedCryptoNames.keys.sorted() { addCrypto(c) }
        if let liveCrypto = rates.crypto?.rates {
            for c in liveCrypto.keys.sorted() { addCrypto(c) }
        }
        return result
    }
}
