import Foundation
import Core

struct GoldenCase {
    let name: String
    let mode: QueryMode
    let query: String
    let expectedTitlePrefix: String
    let settingsOverride: ((inout Settings) -> Void)?
    let locale: Locale?

    init(
        name: String,
        mode: QueryMode,
        query: String,
        expectedTitlePrefix: String,
        settingsOverride: ((inout Settings) -> Void)? = nil,
        locale: Locale? = nil
    ) {
        self.name = name
        self.mode = mode
        self.query = query
        self.expectedTitlePrefix = expectedTitlePrefix
        self.settingsOverride = settingsOverride
        self.locale = locale
    }
}

func verifyIcons(imagesDir: URL) -> Int32 {
    var missing: [String] = []
    let fm = FileManager.default
    for code in CurrencyData.fiatNames.keys.sorted() {
        let p = imagesDir.appendingPathComponent("flags/\(code).png").path
        if !fm.fileExists(atPath: p) { missing.append("flags/\(code).png") }
    }
    for code in CurrencyData.curatedCryptoNames.keys.sorted() {
        let p = imagesDir.appendingPathComponent("crypto/\(code).png").path
        if !fm.fileExists(atPath: p) { missing.append("crypto/\(code).png") }
    }
    if !fm.fileExists(atPath: imagesDir.appendingPathComponent("crypto/_GENERIC.png").path) {
        missing.append("crypto/_GENERIC.png")
    }
    for d in ["units", "percent", "tax", "css", "time"] {
        let p = imagesDir.appendingPathComponent("domains/\(d).png").path
        if !fm.fileExists(atPath: p) { missing.append("domains/\(d).png") }
    }
    if missing.isEmpty {
        print("ICON PARITY OK (\(CurrencyData.fiatNames.count) flags, \(CurrencyData.curatedCryptoNames.count + 1) crypto, 5 domains)")
        return 0
    } else {
        print("MISSING ICONS (\(missing.count)): \(missing.prefix(10).joined(separator: ", "))")
        return 1
    }
}

func runGoldens() -> Int32 {
    let cliArgs = Array(CommandLine.arguments.dropFirst())
    if cliArgs.first == "--verify-icons", cliArgs.count >= 2 {
        return verifyIcons(imagesDir: URL(fileURLWithPath: cliArgs[1], isDirectory: true))
    }

    let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let lexiconDir = cwd.appendingPathComponent("Resources/lexicon", isDirectory: true)
    let lexicon = Lexicon.load(
        bundledDir: lexiconDir,
        language: "en",
        textareaAliases: "# comment\nbucks = USD\nklick = km\nto = EUR\n123 = kg\ntax = USD\n"
    )

    var failures = 0
    var checkCount = 0
    func assertTrue(_ label: String, _ cond: Bool, _ msg: String) {
        checkCount += 1
        if !cond {
            print("FAIL [\(label)]: \(msg)")
            failures += 1
        }
    }

    // 1. Build-time curated crypto collision check
    let collisions = CurrencyData.validateCuratedCryptoCollisions(lexicon: lexicon)
    assertTrue("curated-crypto-collisions", collisions.isEmpty, "Unexpected collisions: \(collisions.joined(separator: "; "))")

    // 2. Custom alias textarea stats & shadowing guard
    assertTrue("custom-alias-loaded", lexicon.customAliasStats.loaded == 2, "Expected 2 loaded aliases, got \(lexicon.customAliasStats.loaded)")
    assertTrue("custom-alias-ignored", lexicon.customAliasStats.ignored == 3, "Expected 3 ignored aliases (stopword, number, taxword), got \(lexicon.customAliasStats.ignored)")

    // 3. Deterministic fixture rates (1 USD = X) — updated 4 minutes before fixedNow
    let utc = TimeZone(identifier: "UTC")!
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = utc
    let fixedNow = cal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12, minute: 0, second: 0))!
    let fixedRatesDate = fixedNow.addingTimeInterval(-240) // 4m ago

    let fiatSnap = RateSourceSnapshot(
        rates: [
            "USD": 1,
            "EUR": Decimal(string: "0.92")!,
            "GBP": Decimal(string: "0.79")!,
            "MXN": Decimal(string: "20.0")!,
            "PLN": Decimal(string: "4.0")!,
            "JPY": Decimal(string: "150.0")!,
            "CAD": Decimal(string: "1.40")!,
        ],
        source: "FixtureFiat",
        updatedAt: fixedRatesDate
    )
    let cryptoSnap = RateSourceSnapshot(
        rates: [
            "BTC": Decimal(string: "0.00001")!,
            "ETH": Decimal(string: "0.00025")!,
            "SOL": Decimal(string: "0.005")!,
            "TON": Decimal(string: "0.2")!,
            "BTT": Decimal(string: "1000000")!,
        ],
        source: "FixtureCrypto",
        updatedAt: fixedRatesDate
    )
    let rates = RateSnapshot(fiat: fiatSnap, crypto: cryptoSnap)

    let cases: [GoldenCase] = [
        // --- Units & Calculate Anything tests.txt ---
        GoldenCase(name: "spanish-units", mode: .auto, query: "200 metros a km", expectedTitlePrefix: "0.2 km"),
        GoldenCase(name: "energy-ftlb-to-Nm", mode: .auto, query: "100 ftlb to Nm", expectedTitlePrefix: "135.582 Nm"),
        GoldenCase(name: "energy-Nm-to-ftlb", mode: .auto, query: "100 Nm to ftlb", expectedTitlePrefix: "73.756 ftlb"),
        GoldenCase(name: "length-nm-to-pm", mode: .auto, query: "100 nm to pm", expectedTitlePrefix: "100,000 pm"),
        GoldenCase(name: "temp-neg-F-to-C", mode: .auto, query: "-25F to C", expectedTitlePrefix: "-31.667 °C"),
        GoldenCase(name: "temp-lower-f-c", mode: .auto, query: "1120f c", expectedTitlePrefix: "604.444 °C"),
        GoldenCase(name: "thousands-comma", mode: .auto, query: "1,350km m", expectedTitlePrefix: "1,350,000 m"),
        GoldenCase(name: "thousands-comma-dec", mode: .auto, query: "1,350.50 km m", expectedTitlePrefix: "1,350,500 m"),
        GoldenCase(name: "thousands-space", mode: .auto, query: "1 350.50km m", expectedTitlePrefix: "1,350,500 m"),
        GoldenCase(name: "comma-decimal-input", mode: .auto, query: "1.234,5 km to m", expectedTitlePrefix: "1,234,500 m"),
        GoldenCase(name: "duration-days-to-hr", mode: .auto, query: "10 days hr", expectedTitlePrefix: "240 hr"),
        GoldenCase(name: "duration-spanish", mode: .auto, query: "10 días a horas", expectedTitlePrefix: "240 hr"),
        GoldenCase(name: "storage-iec", mode: .auto, query: "1 MB to kB", expectedTitlePrefix: "1,000 kB"),
        GoldenCase(name: "storage-binary-mode", mode: .auto, query: "1 MB to kB", expectedTitlePrefix: "1,024 kB", settingsOverride: { $0.dataStorageBinaryMode = true }),
        GoldenCase(name: "storage-mib-kib", mode: .auto, query: "400MiB to kib", expectedTitlePrefix: "409,600 KiB"),
        GoldenCase(name: "split-feet", mode: .auto, query: "1.75 m to ft", expectedTitlePrefix: "5′ 8.9″", settingsOverride: { $0.splitFeet = true }),
        GoldenCase(name: "custom-alias-unit", mode: .auto, query: "5 klick to m", expectedTitlePrefix: "5,000 m"),
        GoldenCase(name: "locale-fr-FR", mode: .auto, query: "1000 km to m", expectedTitlePrefix: "1\u{202F}000\u{202F}000 m", settingsOverride: { $0.numberOutputFormat = .locale }, locale: Locale(identifier: "fr_FR")),
        GoldenCase(name: "locale-de-CH", mode: .auto, query: "1000 km to m", expectedTitlePrefix: "1'000'000 m", settingsOverride: { $0.numberOutputFormat = .locale }, locale: Locale(identifier: "de_CH")),

        // --- Interactive conv & cur (popular-first, implicit 1, error states) ---
        GoldenCase(name: "conv-popular-first", mode: .units, query: "1", expectedTitlePrefix: "1 km"),
        GoldenCase(name: "conv-implicit-1", mode: .units, query: "km to mi", expectedTitlePrefix: "0.621 mi"),
        GoldenCase(name: "conv-incompatible-error", mode: .units, query: "10 km to kg", expectedTitlePrefix: "Can't convert Kilometers to Kilograms"),
        GoldenCase(name: "cur-implicit-1", mode: .currency, query: "usd eur", expectedTitlePrefix: "0.92 EUR"),
        GoldenCase(name: "cur-missing-target", mode: .currency, query: "100 usd to xyz", expectedTitlePrefix: "No currency matching “xyz”"),

        // --- Fiat & Crypto ---
        GoldenCase(name: "fiat-usd-eur", mode: .auto, query: "100 usd eur", expectedTitlePrefix: "92 EUR"),
        GoldenCase(name: "fiat-custom-alias", mode: .auto, query: "100 bucks to eur", expectedTitlePrefix: "92 EUR"),
        GoldenCase(name: "fiat-prefix-symbol", mode: .auto, query: "$100 to eur", expectedTitlePrefix: "92 EUR"),
        GoldenCase(name: "fiat-multiword", mode: .auto, query: "100 us dollars in mexican pesos", expectedTitlePrefix: "2,000 MXN"),
        GoldenCase(name: "fiat-spanish", mode: .auto, query: "100 euros a dolares", expectedTitlePrefix: "108.7 USD"),
        GoldenCase(name: "fiat-to-base", mode: .auto, query: "100 eur", expectedTitlePrefix: "108.7 USD"),
        GoldenCase(name: "crypto-btc-usd", mode: .auto, query: "2 btc to usd", expectedTitlePrefix: "200,000 USD"),
        GoldenCase(name: "crypto-usd-btc", mode: .auto, query: "100 usd btc", expectedTitlePrefix: "0.001 BTC"),
        GoldenCase(name: "crypto-btc-eth", mode: .auto, query: "50 btc eth", expectedTitlePrefix: "1,250 ETH"),
        GoldenCase(name: "crypto-usd-eth", mode: .auto, query: "2500 usd eth", expectedTitlePrefix: "0.625 ETH"),
        GoldenCase(name: "crypto-longtail-BTT", mode: .auto, query: "1 btc BTT", expectedTitlePrefix: "100,000,000,000 BTT"),
        GoldenCase(name: "collision-ton-usd", mode: .auto, query: "10 ton to usd", expectedTitlePrefix: "50 USD"),
        GoldenCase(name: "collision-ton-kg", mode: .auto, query: "10 ton to kg", expectedTitlePrefix: "9,071.85 kg"),
        GoldenCase(name: "collision-bar-psi", mode: .auto, query: "10 bar to psi", expectedTitlePrefix: "145.038 psi"),

        // --- Percentages ---
        GoldenCase(name: "pct-plus", mode: .auto, query: "120 + 30%", expectedTitlePrefix: "156"),
        GoldenCase(name: "pct-minus", mode: .auto, query: "120 - 30%", expectedTitlePrefix: "84"),
        GoldenCase(name: "pct-of", mode: .auto, query: "15% of 50", expectedTitlePrefix: "7.5"),
        GoldenCase(name: "pct-as-of", mode: .auto, query: "40 as a % of 50", expectedTitlePrefix: "80%"),
        GoldenCase(name: "pct-spanish", mode: .auto, query: "120 más 30%", expectedTitlePrefix: "156"),

        // --- VAT / Tax (keyword + inline + unset default) ---
        GoldenCase(name: "vat-default", mode: .vat, query: "of 400", expectedTitlePrefix: "64"),
        GoldenCase(name: "tax-on", mode: .vat, query: "on 100 8.875%", expectedTitlePrefix: "8.88"),
        GoldenCase(name: "vat-override", mode: .vat, query: "400 20%", expectedTitlePrefix: "80"),
        GoldenCase(name: "vat-override-comma", mode: .vat, query: "400 8,5%", expectedTitlePrefix: "34"),
        GoldenCase(name: "vat-override-nyc", mode: .vat, query: "400 8.875%", expectedTitlePrefix: "35.5"),
        GoldenCase(name: "vat-unset-hint", mode: .vat, query: "400", expectedTitlePrefix: "Set a default Tax / VAT rate", settingsOverride: { $0.vatPercentage = nil }),
        GoldenCase(name: "vat-unset-inline-override", mode: .vat, query: "400 20%", expectedTitlePrefix: "80", settingsOverride: { $0.vatPercentage = nil }),
        GoldenCase(name: "inline-plus-tax", mode: .auto, query: "100 + tax", expectedTitlePrefix: "108.88", settingsOverride: { $0.vatPercentage = Decimal(string: "8.875") }),
        GoldenCase(name: "inline-plus-vat-tight", mode: .auto, query: "100+vat", expectedTitlePrefix: "116"),
        GoldenCase(name: "inline-dollar-tax", mode: .auto, query: "$100 + tax", expectedTitlePrefix: "108.88", settingsOverride: { $0.vatPercentage = Decimal(string: "8.875") }),
        GoldenCase(name: "inline-minus-tax", mode: .auto, query: "116 - tax", expectedTitlePrefix: "100"),
        GoldenCase(name: "inline-unset-tax-hint", mode: .auto, query: "100 + tax", expectedTitlePrefix: "Set a default Tax / VAT rate", settingsOverride: { $0.vatPercentage = nil }),

        // --- CSS Typography ---
        GoldenCase(name: "css-px-em", mode: .auto, query: "12px to em", expectedTitlePrefix: "0.75em"),
        GoldenCase(name: "css-px-base", mode: .auto, query: "12px in em base 16px", expectedTitlePrefix: "0.75em"),
        GoldenCase(name: "css-bare-pt", mode: .auto, query: "12pt", expectedTitlePrefix: "16px"),
        GoldenCase(name: "volume-pt-to-L", mode: .auto, query: "12pt to L", expectedTitlePrefix: "5.678 L"),

        // --- Time ---
        GoldenCase(name: "time-unix", mode: .time, query: "1577836800", expectedTitlePrefix: "1 January, 2020"),
        GoldenCase(name: "time-2026-not-1970", mode: .time, query: "2026", expectedTitlePrefix: "Calculate Time"),
        GoldenCase(name: "time-plus-days", mode: .time, query: "+15 days", expectedTitlePrefix: "20 December, 2026"),
        GoldenCase(name: "time-workdays", mode: .time, query: "+3 workdays", expectedTitlePrefix: "9 December, 2026"),
        GoldenCase(name: "time-days-until", mode: .time, query: "days until 31 december", expectedTitlePrefix: "26 days"),
        GoldenCase(name: "time-days-until-es", mode: .time, query: "días hasta 31 diciembre", expectedTitlePrefix: "26 days"),
        GoldenCase(name: "time-far-future-fast", mode: .time, query: "days until 9999-01-01", expectedTitlePrefix: "2911740 days"),
    ]

    for tc in cases {
        var s = Settings()
        tc.settingsOverride?(&s)
        let ctx = EvaluationContext(
            now: fixedNow,
            timeZone: utc,
            locale: tc.locale ?? Locale(identifier: "en_US"),
            settings: s,
            rates: rates,
            lexicon: lexicon
        )
        let resp = QueryEvaluator.evaluate(query: tc.query, mode: tc.mode, context: ctx)
        guard let first = resp.items.first else {
            assertTrue(tc.name, false, "query '\(tc.query)' returned 0 items")
            continue
        }
        assertTrue(tc.name, first.title.hasPrefix(tc.expectedTitlePrefix), "query '\(tc.query)' got title '\(first.title)', expected prefix '\(tc.expectedTitlePrefix)'")
    }

    // 4. Relative age & Large Type & auto-mode autocomplete stripping
    let stdCtx = EvaluationContext(now: fixedNow, timeZone: utc, locale: Locale(identifier: "en_US"), settings: Settings(), rates: rates, lexicon: lexicon)
    let usdEur = QueryEvaluator.evaluate(query: "100 usd to eur", mode: .auto, context: stdCtx).items.first
    assertTrue("currency-subtitle-age", usdEur?.subtitle.contains("4m ago") == true, "Expected '4m ago' in subtitle, got '\(usdEur?.subtitle ?? "")'")
    assertTrue("currency-subtitle-rate", usdEur?.subtitle.contains("1 USD = 0.92 EUR") == true, "Expected unit rate in subtitle, got '\(usdEur?.subtitle ?? "")'")
    assertTrue("currency-largetype", usdEur?.text?.largetype?.contains("FixtureFiat") == true, "Expected attribution in largetype")
    assertTrue("auto-strips-autocomplete", usdEur?.autocomplete == nil, "Expected nil autocomplete in auto mode")

    // 5. Time ISO 8601 + weekday/relative subtitle
    let timeItems = QueryEvaluator.evaluate(query: "+15 days", mode: .time, context: stdCtx).items
    assertTrue("time-iso8601-row", timeItems.contains(where: { $0.title.hasPrefix("2026-12-20T12:00:00Z") }), "Missing ISO 8601 row")
    assertTrue("time-subtitle-meta", timeItems.first?.subtitle.contains("Sun · in 15 days") == true, "Expected weekday+relative in time subtitle, got '\(timeItems.first?.subtitle ?? "")'")

    // 6. Keywordless missing-rates notice (when both sides resolved as currencies)
    let emptyRateCtx = EvaluationContext(now: fixedNow, timeZone: utc, locale: Locale(identifier: "en_US"), settings: Settings(), rates: RateSnapshot(), lexicon: lexicon)
    let missingResp = QueryEvaluator.evaluate(query: "100 usd to btc", mode: .auto, context: emptyRateCtx)
    assertTrue("auto-missing-rates", missingResp.items.first?.title.hasPrefix("Rates unavailable") == true, "Expected Rates unavailable row")

    // 7. Quiet on pure arithmetic, non-ASCII digits, & non-matching words (`100 + taxi`, `1password`, `2fa`)
    for expr in ["1+1", "2 + 2", "-5", "100 * 4.5", "10½ km", "5² m", "100 + taxi", "1password", "2fa", "3d printer"] {
        let resp = QueryEvaluator.evaluate(query: expr, mode: .auto, context: stdCtx)
        assertTrue("quiet-\(expr)", resp.items.isEmpty, "Expected empty items for '\(expr)', got \(resp.items.count)")
    }

    // 8. Verify colliding unit queries & `$100 + tax` never trigger network fetches
    for noNetQuery in ["10 ton to kg", "10 bar to psi", "$100 + tax", "100 + vat"] {
        let needs = QueryEvaluator.detectRateNeeds(
            query: noNetQuery,
            mode: .auto,
            lexicon: lexicon,
            settings: Settings(),
            locale: Locale(identifier: "en_US")
        )
        assertTrue("no-net-\(noNetQuery)", !needs.needsFiat && !needs.needsCrypto, "Expected no network needs for '\(noNetQuery)', got \(needs)")
    }

    // 9. Settings.fromEnvironment parses empty vat_value as nil and comma vat_value as Decimal
    let envEmpty = Settings.fromEnvironment(["vat_value": ""])
    assertTrue("env-vat-empty", envEmpty.vatPercentage == nil, "Expected nil for empty vat_value")
    let envComma = Settings.fromEnvironment(["vat_value": "8,875%"])
    assertTrue("env-vat-comma", envComma.vatPercentage == Decimal(string: "8.875"), "Expected 8.875 for 8,875%, got \(String(describing: envComma.vatPercentage))")

    // 10. `omni` status menu
    let statusResp = QueryEvaluator.evaluate(query: "", mode: .status, context: stdCtx)
    assertTrue("omni-status-aliases", statusResp.items.contains(where: { $0.subtitle.contains("2 loaded, 3 ignored") }), "Expected alias count in omni status")

    if failures == 0 {
        print("ALL \(checkCount) GOLDEN CHECKS PASSED!")
        return 0
    } else {
        print("\(failures) / \(checkCount) GOLDEN CHECK(S) FAILED.")
        return 1
    }
}

exit(runGoldens())
