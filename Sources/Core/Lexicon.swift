import Foundation

public struct LexiconFile: Codable {
    public var language: String?
    public var stop_words: [String]?
    public var unit_aliases: [String: String]?
    public var currency_aliases: [String: String]?
    public var crypto_aliases: [String: String]?
    public var currency_symbols: [String: String]?
    public var time_words: [String: String]?
    public var months: [String: Int]?
    public var percentage_words: PercentageWords?
}

public struct PercentageWords: Codable, Equatable {
    public var plus: [String]?
    public var minus: [String]?
    public var of: [String]?
    public var as_pct_of: [String]?
}

public struct Lexicon {
    public var stopWords: Set<String>
    public var unitAliases: [String: String]        // lowercased alias -> canonical symbol
    public var currencyAliases: [String: String]    // lowercased alias -> ISO code
    public var cryptoAliases: [String: String]      // lowercased alias -> ticker
    public var currencySymbols: [String: String]    // exact symbol -> ISO/crypto code
    public private(set) var sortedCurrencySymbols: [String]
    public var timeWords: [String: String]          // lowercased phrase -> canonical key
    public var months: [String: Int]                // lowercased month name -> 1..12
    public var pctPlus: [String]
    public var pctMinus: [String]
    public var pctOf: [String]
    public var pctAsOf: [String]

    public init(
        stopWords: Set<String> = ["to", "in", "as", "into", "=", "a", "en", "como", "till", "i", "som"],
        unitAliases: [String: String] = [:],
        currencyAliases: [String: String] = [:],
        cryptoAliases: [String: String] = [:],
        currencySymbols: [String: String] = [:],
        timeWords: [String: String] = [:],
        months: [String: Int] = [:],
        pctPlus: [String] = ["plus", "más", "mas", "+"],
        pctMinus: [String] = ["minus", "menos", "-"],
        pctOf: [String] = ["of", "de", "av"],
        pctAsOf: [String] = ["as a % of", "as % of", "is what % of", "what % of", "como % de", "es qué % de", "som % av"]
    ) {
        self.stopWords = stopWords
        self.unitAliases = unitAliases
        self.currencyAliases = currencyAliases
        self.cryptoAliases = cryptoAliases
        self.currencySymbols = currencySymbols
        self.sortedCurrencySymbols = currencySymbols.keys.sorted { $0.count > $1.count }
        self.timeWords = timeWords
        self.months = months
        self.pctPlus = pctPlus
        self.pctMinus = pctMinus
        self.pctOf = pctOf
        self.pctAsOf = pctAsOf
    }

    public mutating func merge(_ file: LexiconFile) {
        if let sw = file.stop_words {
            for w in sw { stopWords.insert(w.lowercased()) }
        }
        if let ua = file.unit_aliases {
            for (k, v) in ua { unitAliases[k.lowercased()] = v }
        }
        if let ca = file.currency_aliases {
            for (k, v) in ca { currencyAliases[k.lowercased()] = v.uppercased() }
        }
        if let cra = file.crypto_aliases {
            for (k, v) in cra { cryptoAliases[k.lowercased()] = v.uppercased() }
        }
        if let cs = file.currency_symbols {
            for (k, v) in cs { currencySymbols[k] = v.uppercased() }
            sortedCurrencySymbols = currencySymbols.keys.sorted { $0.count > $1.count }
        }
        if let tw = file.time_words {
            for (k, v) in tw { timeWords[k.lowercased()] = v }
        }
        if let m = file.months {
            for (k, v) in m { months[k.lowercased()] = v }
        }
        if let pw = file.percentage_words {
            if let p = pw.plus { pctPlus = Array(Set(pctPlus + p.map { $0.lowercased() })) }
            if let m = pw.minus { pctMinus = Array(Set(pctMinus + m.map { $0.lowercased() })) }
            if let o = pw.of { pctOf = Array(Set(pctOf + o.map { $0.lowercased() })) }
            if let a = pw.as_pct_of { pctAsOf = Array(Set(pctAsOf + a.map { $0.lowercased() })) }
        }
    }

    public static func load(bundledDir: URL?, language: String, userAliasesURL: URL? = nil) -> Lexicon {
        var lex = Lexicon()
        let decoder = JSONDecoder()

        if let dir = bundledDir {
            // Always load English base first so English works regardless of chosen language,
            // then load other bundled languages, with the active language last (highest priority).
            let orderedLangs = ["en", "es", "sv"].filter { $0 != language } + [language]
            for lang in orderedLangs {
                let url = dir.appendingPathComponent("\(lang).json")
                if let data = try? Data(contentsOf: url),
                   let parsed = try? decoder.decode(LexiconFile.self, from: data) {
                    lex.merge(parsed)
                }
            }
        }

        if let userURL = userAliasesURL,
           let data = try? Data(contentsOf: userURL),
           let parsed = try? decoder.decode(LexiconFile.self, from: data) {
            lex.merge(parsed)
        }

        return lex
    }

    public static func defaultLexicon() -> Lexicon {
        // Fallback minimal lexicon when running without bundled JSON directory
        return Lexicon(
            currencySymbols: [
                "$": "USD", "€": "EUR", "£": "GBP", "¥": "JPY",
                "₹": "INR", "₩": "KRW", "₺": "TRY", "₿": "BTC", "Ξ": "ETH"
            ]
        )
    }
}
