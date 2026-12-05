import Foundation

public struct AlfredMod: Codable, Equatable {
    public var valid: Bool?
    public var arg: String?
    public var subtitle: String?
    public var variables: [String: String]?

    public init(valid: Bool? = true, arg: String? = nil, subtitle: String? = nil, variables: [String: String]? = nil) {
        self.valid = valid
        self.arg = arg
        self.subtitle = subtitle
        self.variables = variables
    }
}

public struct AlfredIcon: Codable, Equatable {
    public var path: String

    public init(path: String) {
        self.path = path
    }
}

public struct AlfredText: Codable, Equatable {
    public var copy: String?
    public var largetype: String?

    public init(copy: String? = nil, largetype: String? = nil) {
        self.copy = copy
        self.largetype = largetype
    }
}

public struct AlfredItem: Codable, Equatable {
    public var uid: String?
    public var title: String
    public var subtitle: String
    public var arg: String?
    public var autocomplete: String?
    public var valid: Bool?
    public var icon: AlfredIcon?
    public var text: AlfredText?
    public var mods: [String: AlfredMod]?

    public init(
        uid: String? = nil,
        title: String,
        subtitle: String,
        arg: String? = nil,
        autocomplete: String? = nil,
        valid: Bool? = true,
        icon: AlfredIcon? = nil,
        text: AlfredText? = nil,
        mods: [String: AlfredMod]? = nil
    ) {
        self.uid = uid
        self.title = title
        self.subtitle = subtitle
        self.arg = arg
        self.autocomplete = autocomplete
        self.valid = valid
        self.icon = icon
        self.text = text
        self.mods = mods
    }
}

public struct AlfredResponse: Codable, Equatable {
    public var rerun: Double?
    public var items: [AlfredItem]

    public init(items: [AlfredItem], rerun: Double? = nil) {
        self.items = items
        self.rerun = rerun
    }

    public func toJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        guard let data = try? encoder.encode(self),
              let str = String(data: data, encoding: .utf8) else {
            return "{\"items\":[]}"
        }
        return str
    }
}

public enum DecimalSeparatorMode: String, Codable, Equatable {
    case auto
    case dot
    case comma
}

public enum NumberOutputFormat: String, Codable, Equatable {
    case locale
    case commaDot = "comma_dot"
    case dotComma = "dot_comma"
    case spaceComma = "space_comma"
}

public struct Settings: Equatable {
    public var language: String
    public var decimalSeparator: DecimalSeparatorMode
    public var numberOutputFormat: NumberOutputFormat
    public var thousandsGroup: Bool
    public var copyIncludeUnit: Bool
    public var scientificNotation: Bool
    public var splitFeet: Bool
    public var unitDecimalPlaces: Int
    public var currencyDecimals: Int
    public var cryptoDecimals: Int
    public var baseCurrencies: [String]
    public var dataStorageBinaryMode: Bool
    public var pixelsBase: Double
    public var vatPercentage: Decimal? // nil = not configured
    public var timezoneIdentifier: String?
    public var dateFormats: [String]
    public var currencyCacheHours: Double
    public var cryptoCacheHours: Double
    public var coinMarketCapAPIKey: String?
    public var customAliasesRaw: String

    public init(
        language: String = "en",
        decimalSeparator: DecimalSeparatorMode = .auto,
        numberOutputFormat: NumberOutputFormat = .commaDot,
        thousandsGroup: Bool = true,
        copyIncludeUnit: Bool = true,
        scientificNotation: Bool = false,
        splitFeet: Bool = false,
        unitDecimalPlaces: Int = 3,
        currencyDecimals: Int = 2,
        cryptoDecimals: Int = -1,
        baseCurrencies: [String] = ["USD", "EUR"],
        dataStorageBinaryMode: Bool = false,
        pixelsBase: Double = 16.0,
        vatPercentage: Decimal? = 16,
        timezoneIdentifier: String? = nil,
        dateFormats: [String] = ["d MMMM, yyyy, h:mm:ss a"],
        currencyCacheHours: Double = 12,
        cryptoCacheHours: Double = 1,
        coinMarketCapAPIKey: String? = nil,
        customAliasesRaw: String = ""
    ) {
        self.language = language
        self.decimalSeparator = decimalSeparator
        self.numberOutputFormat = numberOutputFormat
        self.thousandsGroup = thousandsGroup
        self.copyIncludeUnit = copyIncludeUnit
        self.scientificNotation = scientificNotation
        self.splitFeet = splitFeet
        self.unitDecimalPlaces = unitDecimalPlaces
        self.currencyDecimals = currencyDecimals
        self.cryptoDecimals = cryptoDecimals
        self.baseCurrencies = baseCurrencies
        self.dataStorageBinaryMode = dataStorageBinaryMode
        self.pixelsBase = pixelsBase
        self.vatPercentage = vatPercentage
        self.timezoneIdentifier = timezoneIdentifier
        self.dateFormats = dateFormats
        self.currencyCacheHours = currencyCacheHours
        self.cryptoCacheHours = cryptoCacheHours
        self.coinMarketCapAPIKey = coinMarketCapAPIKey
        self.customAliasesRaw = customAliasesRaw
    }

    public static func fromEnvironment(_ env: [String: String]) -> Settings {
        var s = Settings(numberOutputFormat: .locale, vatPercentage: nil)
        if let lang = env["language"], !lang.isEmpty {
            s.language = String(lang.prefix(2)).lowercased()
        }
        if let ds = env["decimal_separator"], let mode = DecimalSeparatorMode(rawValue: ds.lowercased()) {
            s.decimalSeparator = mode
        }
        if let fmt = env["number_output_format"], let f = NumberOutputFormat(rawValue: fmt) {
            s.numberOutputFormat = f
        }
        if let tg = env["thousands_group"] {
            s.thousandsGroup = (tg == "1" || tg.lowercased() == "true")
        }
        if let ciu = env["copy_include_unit"] {
            s.copyIncludeUnit = (ciu == "1" || ciu.lowercased() == "true")
        }
        if let sn = env["scientific_notation"] {
            s.scientificNotation = (sn == "1" || sn.lowercased() == "true")
        }
        if let sf = env["split_feet"] {
            s.splitFeet = (sf == "1" || sf.lowercased() == "true")
        }
        if let dp = env["decimal_places"], let n = Int(dp) {
            s.unitDecimalPlaces = max(0, min(9, n))
        }
        if let cd = env["currency_decimals"], let n = Int(cd) {
            s.currencyDecimals = n
        }
        if let crd = env["crypto_decimals"], let n = Int(crd) {
            s.cryptoDecimals = n
        }
        if let bc = env["base_currencies"], !bc.trimmingCharacters(in: .whitespaces).isEmpty {
            s.baseCurrencies = bc
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
                .filter { !$0.isEmpty }
        }
        if let bin = env["datastorage_force_binary"] {
            s.dataStorageBinaryMode = (bin == "1" || bin.lowercased() == "true")
        }
        if let px = env["pixels_base"] {
            let cleaned = px.lowercased().replacingOccurrences(of: "px", with: "").trimmingCharacters(in: .whitespaces)
            if let v = Double(cleaned), v > 0 {
                s.pixelsBase = v
            }
        }
        if let vat = env["vat_value"] {
            let cleaned = vat
                .replacingOccurrences(of: "%", with: "")
                .replacingOccurrences(of: ",", with: ".")
                .trimmingCharacters(in: .whitespaces)
            if cleaned.isEmpty {
                s.vatPercentage = nil
            } else if Double(cleaned) != nil,
                      let v = Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX")),
                      v >= 0 {
                s.vatPercentage = v
            } else {
                s.vatPercentage = nil
            }
        }
        if let tz = env["timezone"], !tz.isEmpty, tz.lowercased() != "none", tz.lowercased() != "system" {
            s.timezoneIdentifier = tz
        }
        if let df = env["date_format"], !df.trimmingCharacters(in: .whitespaces).isEmpty {
            s.dateFormats = df
                .split(separator: "|")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        }
        if let ch = env["currency_cache_hours"], let h = Double(ch), h > 0 {
            s.currencyCacheHours = h
        }
        if let crh = env["cryptocurrency_cache_hours"], let h = Double(crh), h > 0 {
            s.cryptoCacheHours = h
        }
        if let cmc = env["apikey_coinmarket"], !cmc.trimmingCharacters(in: .whitespaces).isEmpty {
            s.coinMarketCapAPIKey = cmc.trimmingCharacters(in: .whitespaces)
        }
        if let aliases = env["custom_aliases"] {
            s.customAliasesRaw = aliases
        }
        return s
    }
}

public enum QueryMode: String, Equatable {
    case auto       // keywordless natural language
    case units      // conv
    case currency   // cur (fiat + crypto)
    case time       // time
    case vat        // vat / tax
    case status     // omni utility menu
}

public struct RateSourceSnapshot: Codable, Equatable {
    public var rates: [String: Decimal] // 1 USD = X unit
    public var source: String
    public var updatedAt: Date
    public var isBundledSeed: Bool

    public init(rates: [String: Decimal], source: String, updatedAt: Date, isBundledSeed: Bool = false) {
        self.rates = rates
        self.source = source
        self.updatedAt = updatedAt
        self.isBundledSeed = isBundledSeed
    }
}

public struct RateSnapshot: Codable, Equatable {
    public var fiat: RateSourceSnapshot?
    public var crypto: RateSourceSnapshot?

    public init(fiat: RateSourceSnapshot? = nil, crypto: RateSourceSnapshot? = nil) {
        self.fiat = fiat
        self.crypto = crypto
    }
}

public struct EvaluationContext {
    public var now: Date
    public var timeZone: TimeZone
    public var locale: Locale
    public var settings: Settings
    public var rates: RateSnapshot
    public var lexicon: Lexicon

    public init(
        now: Date = Date(),
        timeZone: TimeZone = .current,
        locale: Locale = Locale(identifier: "en_US"),
        settings: Settings = Settings(),
        rates: RateSnapshot = RateSnapshot(),
        lexicon: Lexicon = Lexicon.defaultLexicon()
    ) {
        self.now = now
        self.timeZone = timeZone
        self.locale = locale
        self.settings = settings
        self.rates = rates
        self.lexicon = lexicon
    }
}
