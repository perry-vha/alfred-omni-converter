import Foundation
import Core

struct GoldenCase {
    let name: String
    let mode: QueryMode
    let query: String
    let expectedTitlePrefix: String
    let settingsOverride: ((inout Settings) -> Void)?
}

func runGoldens() -> Int32 {
    let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let lexiconDir = cwd.appendingPathComponent("Resources/lexicon", isDirectory: true)
    let lexicon = Lexicon.load(bundledDir: lexiconDir, language: "en")

    var failures = 0
    func assertEq(_ label: String, _ actual: String, _ expected: String) {
        if actual != expected {
            print("FAIL [\(label)]: expected '\(expected)', got '\(actual)'")
            failures += 1
        }
    }
    func assertTrue(_ label: String, _ cond: Bool, _ msg: String) {
        if !cond {
            print("FAIL [\(label)]: \(msg)")
            failures += 1
        }
    }

    // 1. Build-time curated crypto collision check
    let collisions = CurrencyData.validateCuratedCryptoCollisions(lexicon: lexicon)
    assertTrue("curated-crypto-collisions", collisions.isEmpty, "Unexpected collisions: \(collisions.joined(separator: "; "))")

    // 2. Deterministic fixture rates (1 USD = X)
    let fixedDate = Date(timeIntervalSince1970: 1_764_900_000) // 2025-12-05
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
        updatedAt: fixedDate
    )
    let cryptoSnap = RateSourceSnapshot(
        rates: [
            "BTC": Decimal(string: "0.00001")!,     // 1 BTC = $100,000
            "ETH": Decimal(string: "0.00025")!,     // 1 ETH = $4,000
            "SOL": Decimal(string: "0.005")!,       // 1 SOL = $200
            "TON": Decimal(string: "0.2")!,         // 1 TON = $5
            "BTT": Decimal(string: "1000000")!,     // 1 USD = 1,000,000 BTT
        ],
        source: "FixtureCrypto",
        updatedAt: fixedDate
    )
    let rates = RateSnapshot(fiat: fiatSnap, crypto: cryptoSnap)

    // Fixed clock: 2026-12-05 12:00:00 UTC (Saturday)
    let utc = TimeZone(identifier: "UTC")!
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = utc
    let fixedNow = cal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12, minute: 0, second: 0))!

    let cases: [GoldenCase] = [
        // --- Calculate Anything tests.txt & units ---
        GoldenCase(name: "spanish-units", mode: .auto, query: "200 metros a km", expectedTitlePrefix: "0.2 km", settingsOverride: nil),
        GoldenCase(name: "energy-ftlb-to-Nm", mode: .auto, query: "100 ftlb to Nm", expectedTitlePrefix: "135.582 Nm", settingsOverride: nil),
        GoldenCase(name: "energy-Nm-to-ftlb", mode: .auto, query: "100 Nm to ftlb", expectedTitlePrefix: "73.756 ftlb", settingsOverride: nil),
        GoldenCase(name: "length-nm-to-pm", mode: .auto, query: "100 nm to pm", expectedTitlePrefix: "100,000 pm", settingsOverride: nil),
        GoldenCase(name: "temp-neg-F-to-C", mode: .auto, query: "-25F to C", expectedTitlePrefix: "-31.667 °C", settingsOverride: nil),
        GoldenCase(name: "temp-lower-f-c", mode: .auto, query: "1120f c", expectedTitlePrefix: "604.444 °C", settingsOverride: nil),
        GoldenCase(name: "thousands-comma", mode: .auto, query: "1,350km m", expectedTitlePrefix: "1,350,000 m", settingsOverride: nil),
        GoldenCase(name: "thousands-comma-dec", mode: .auto, query: "1,350.50 km m", expectedTitlePrefix: "1,350,500 m", settingsOverride: nil),
        GoldenCase(name: "thousands-space", mode: .auto, query: "1 350.50km m", expectedTitlePrefix: "1,350,500 m", settingsOverride: nil),
        GoldenCase(name: "comma-decimal-input", mode: .auto, query: "1.234,5 km to m", expectedTitlePrefix: "1,234,500 m", settingsOverride: nil),
        GoldenCase(name: "duration-days-to-hr", mode: .auto, query: "10 days hr", expectedTitlePrefix: "240 hr", settingsOverride: nil),
        GoldenCase(name: "duration-spanish", mode: .auto, query: "10 días a horas", expectedTitlePrefix: "240 hr", settingsOverride: nil),
        GoldenCase(name: "storage-iec", mode: .auto, query: "1 MB to kB", expectedTitlePrefix: "1,000 kB", settingsOverride: nil),
        GoldenCase(name: "storage-binary-mode", mode: .auto, query: "1 MB to kB", expectedTitlePrefix: "1,024 kB", settingsOverride: { $0.dataStorageBinaryMode = true }),
        GoldenCase(name: "storage-mib-kib", mode: .auto, query: "400MiB to kib", expectedTitlePrefix: "409,600 KiB", settingsOverride: nil),
        GoldenCase(name: "split-feet", mode: .auto, query: "1.75 m to ft", expectedTitlePrefix: "5′ 8.9″", settingsOverride: { $0.splitFeet = true }),

        // --- Fiat & Crypto ---
        GoldenCase(name: "fiat-usd-eur", mode: .auto, query: "100 usd eur", expectedTitlePrefix: "92 EUR", settingsOverride: nil),
        GoldenCase(name: "fiat-prefix-symbol", mode: .auto, query: "$100 to eur", expectedTitlePrefix: "92 EUR", settingsOverride: nil),
        GoldenCase(name: "fiat-multiword", mode: .auto, query: "100 us dollars in mexican pesos", expectedTitlePrefix: "2,000 MXN", settingsOverride: nil),
        GoldenCase(name: "fiat-spanish", mode: .auto, query: "100 euros a dolares", expectedTitlePrefix: "108.7 USD", settingsOverride: nil),
        GoldenCase(name: "fiat-to-base", mode: .auto, query: "100 eur", expectedTitlePrefix: "108.7 USD", settingsOverride: nil),
        GoldenCase(name: "crypto-btc-usd", mode: .auto, query: "2 btc to usd", expectedTitlePrefix: "200,000 USD", settingsOverride: nil),
        GoldenCase(name: "crypto-usd-btc", mode: .auto, query: "100 usd btc", expectedTitlePrefix: "0.001 BTC", settingsOverride: nil),
        GoldenCase(name: "crypto-btc-eth", mode: .auto, query: "50 btc eth", expectedTitlePrefix: "1,250 ETH", settingsOverride: nil),
        GoldenCase(name: "crypto-usd-eth", mode: .auto, query: "2500 usd eth", expectedTitlePrefix: "0.625 ETH", settingsOverride: nil),
        GoldenCase(name: "crypto-longtail-BTT", mode: .auto, query: "1 btc BTT", expectedTitlePrefix: "100,000,000,000 BTT", settingsOverride: nil),
        GoldenCase(name: "collision-ton-usd", mode: .auto, query: "10 ton to usd", expectedTitlePrefix: "50 USD", settingsOverride: nil),
        GoldenCase(name: "collision-ton-kg", mode: .auto, query: "10 ton to kg", expectedTitlePrefix: "9,071.85 kg", settingsOverride: nil),

        // --- Percentages ---
        GoldenCase(name: "pct-plus", mode: .auto, query: "120 + 30%", expectedTitlePrefix: "156", settingsOverride: nil),
        GoldenCase(name: "pct-minus", mode: .auto, query: "120 - 30%", expectedTitlePrefix: "84", settingsOverride: nil),
        GoldenCase(name: "pct-of", mode: .auto, query: "15% of 50", expectedTitlePrefix: "7.5", settingsOverride: nil),
        GoldenCase(name: "pct-as-of", mode: .auto, query: "40 as a % of 50", expectedTitlePrefix: "80%", settingsOverride: nil),
        GoldenCase(name: "pct-spanish", mode: .auto, query: "120 más 30%", expectedTitlePrefix: "156", settingsOverride: nil),

        // --- VAT / Tax ---
        GoldenCase(name: "vat-default", mode: .vat, query: "of 400", expectedTitlePrefix: "64", settingsOverride: nil),
        GoldenCase(name: "tax-on", mode: .vat, query: "on 100 8.875%", expectedTitlePrefix: "8.88", settingsOverride: nil),
        GoldenCase(name: "vat-override", mode: .vat, query: "400 20%", expectedTitlePrefix: "80", settingsOverride: nil),
        GoldenCase(name: "vat-override-comma", mode: .vat, query: "400 8,5%", expectedTitlePrefix: "34", settingsOverride: nil),
        GoldenCase(name: "vat-override-nyc", mode: .vat, query: "400 8.875%", expectedTitlePrefix: "35.5", settingsOverride: nil),
        GoldenCase(name: "collision-bar-psi", mode: .auto, query: "10 bar to psi", expectedTitlePrefix: "145.038 psi", settingsOverride: nil),

        // --- CSS Typography ---
        GoldenCase(name: "css-px-em", mode: .auto, query: "12px to em", expectedTitlePrefix: "0.75em", settingsOverride: nil),
        GoldenCase(name: "css-px-base", mode: .auto, query: "12px in em base 16px", expectedTitlePrefix: "0.75em", settingsOverride: nil),
        GoldenCase(name: "css-bare-pt", mode: .auto, query: "12pt", expectedTitlePrefix: "16px", settingsOverride: nil),
        GoldenCase(name: "volume-pt-to-L", mode: .auto, query: "12pt to L", expectedTitlePrefix: "5.678 L", settingsOverride: nil),

        // --- Time ---
        GoldenCase(name: "time-unix", mode: .time, query: "1577836800", expectedTitlePrefix: "1 January, 2020", settingsOverride: nil),
        GoldenCase(name: "time-plus-days", mode: .time, query: "+15 days", expectedTitlePrefix: "20 December, 2026", settingsOverride: nil),
        GoldenCase(name: "time-workdays", mode: .time, query: "+3 workdays", expectedTitlePrefix: "9 December, 2026", settingsOverride: nil),
        GoldenCase(name: "time-days-until", mode: .time, query: "days until 31 december", expectedTitlePrefix: "26 days", settingsOverride: nil),
        GoldenCase(name: "time-days-until-es", mode: .time, query: "días hasta 31 diciembre", expectedTitlePrefix: "26 days", settingsOverride: nil),
        GoldenCase(name: "time-far-future-fast", mode: .time, query: "days until 9999-01-01", expectedTitlePrefix: "2911740 days", settingsOverride: nil),
    ]

    for tc in cases {
        var s = Settings()
        tc.settingsOverride?(&s)
        let ctx = EvaluationContext(
            now: fixedNow,
            timeZone: utc,
            locale: Locale(identifier: "en_US"),
            settings: s,
            rates: rates,
            lexicon: lexicon
        )
        let resp = QueryEvaluator.evaluate(query: tc.query, mode: tc.mode, context: ctx)
        guard let first = resp.items.first else {
            print("FAIL [\(tc.name)]: query '\(tc.query)' returned 0 items")
            failures += 1
            continue
        }
        assertTrue(tc.name, first.title.hasPrefix(tc.expectedTitlePrefix), "query '\(tc.query)' got title '\(first.title)', expected prefix '\(tc.expectedTitlePrefix)'")
    }

    // 3. Quiet on pure arithmetic & non-ASCII digit edge cases
    let pureMathCtx = EvaluationContext(now: fixedNow, timeZone: utc, locale: Locale(identifier: "en_US"), settings: Settings(), rates: rates, lexicon: lexicon)
    for expr in ["1+1", "2 + 2", "-5", "100 * 4.5", "10½ km", "5² m"] {
        let resp = QueryEvaluator.evaluate(query: expr, mode: .auto, context: pureMathCtx)
        assertTrue("quiet-\(expr)", resp.items.isEmpty, "Expected empty items for '\(expr)', got \(resp.items.count)")
    }

    // 4. Verify colliding unit queries never trigger network rate fetches
    for unitQuery in ["10 ton to kg", "10 bar to psi"] {
        let needs = QueryEvaluator.detectRateNeeds(
            query: unitQuery,
            mode: .auto,
            lexicon: lexicon,
            settings: Settings(),
            locale: Locale(identifier: "en_US")
        )
        assertTrue("no-net-\(unitQuery)", !needs.needsFiat && !needs.needsCrypto, "Expected no network needs for '\(unitQuery)', got \(needs)")
    }

    if failures == 0 {
        print("ALL \(cases.count + 9) GOLDEN CHECKS PASSED!")
        return 0
    } else {
        print("\(failures) GOLDEN CHECK(S) FAILED.")
        return 1
    }
}

exit(runGoldens())
