import Foundation

public enum Formatting {
    // Process is short-lived & single-threaded; caching formatters avoids 100+ allocations in interactive browse.
    private static var formatterCache: [String: NumberFormatter] = [:]

    private static func cachedFormatter(_ key: String, build: () -> NumberFormatter) -> NumberFormatter {
        if let existing = formatterCache[key] { return existing }
        let created = build()
        formatterCache[key] = created
        return created
    }

    public static func separators(for settings: Settings, locale: Locale) -> (grouping: String, decimal: String) {
        switch settings.numberOutputFormat {
        case .commaDot:
            return (",", ".")
        case .dotComma:
            return (".", ",")
        case .spaceComma:
            return (" ", ",")
        case .locale:
            return (locale.groupingSeparator ?? ",", locale.decimalSeparator ?? ".")
        }
    }

    public static func formatDouble(
        _ value: Double,
        maxFractionDigits: Int,
        settings: Settings,
        locale: Locale,
        allowScientific: Bool = true
    ) -> String {
        let seps = separators(for: settings, locale: locale)
        let sci = allowScientific && settings.scientificNotation
        let key = "d|\(seps.grouping)|\(seps.decimal)|\(settings.thousandsGroup)|\(sci)|\(maxFractionDigits)"
        let formatter = cachedFormatter(key) {
            let f = NumberFormatter()
            f.groupingSeparator = seps.grouping
            f.decimalSeparator = seps.decimal
            f.usesGroupingSeparator = settings.thousandsGroup
            f.numberStyle = sci ? .scientific : .decimal
            f.minimumFractionDigits = 0
            f.maximumFractionDigits = maxFractionDigits
            return f
        }

        let cleaned = (abs(value) < 1e-12) ? 0.0 : value
        return formatter.string(from: NSNumber(value: cleaned)) ?? "\(cleaned)"
    }

    public static func formatDecimal(
        _ value: Decimal,
        decimals: Int,
        isCrypto: Bool,
        settings: Settings,
        locale: Locale
    ) -> String {
        let maxFrac: Int
        if decimals >= 0 {
            maxFrac = decimals
        } else {
            let absVal = abs((value as NSDecimalNumber).doubleValue)
            if absVal == 0 {
                maxFrac = 2
            } else if absVal >= 100 {
                maxFrac = isCrypto ? 4 : 2
            } else if absVal >= 1 {
                maxFrac = isCrypto ? 6 : 2
            } else if absVal >= 0.01 {
                maxFrac = isCrypto ? 6 : 4
            } else {
                maxFrac = 8
            }
        }

        let seps = separators(for: settings, locale: locale)
        let key = "m|\(seps.grouping)|\(seps.decimal)|\(settings.thousandsGroup)|\(maxFrac)"
        let formatter = cachedFormatter(key) {
            let f = NumberFormatter()
            f.numberStyle = .decimal
            f.groupingSeparator = seps.grouping
            f.decimalSeparator = seps.decimal
            f.usesGroupingSeparator = settings.thousandsGroup
            f.minimumFractionDigits = 0
            f.maximumFractionDigits = maxFrac
            return f
        }

        return formatter.string(from: NSDecimalNumber(decimal: value)) ?? "\(value)"
    }

    public static func formatRawDouble(_ value: Double, maxFractionDigits: Int = 8) -> String {
        let key = "raw|\(maxFractionDigits)"
        let formatter = cachedFormatter(key) {
            let f = NumberFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.numberStyle = .decimal
            f.usesGroupingSeparator = false
            f.minimumFractionDigits = 0
            f.maximumFractionDigits = maxFractionDigits
            return f
        }
        let cleaned = (abs(value) < 1e-12) ? 0.0 : value
        return formatter.string(from: NSNumber(value: cleaned)) ?? "\(cleaned)"
    }

    public static func formatRawDecimal(_ value: Decimal, maxFractionDigits: Int = 8) -> String {
        let key = "raw|\(maxFractionDigits)"
        let formatter = cachedFormatter(key) {
            let f = NumberFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.numberStyle = .decimal
            f.usesGroupingSeparator = false
            f.minimumFractionDigits = 0
            f.maximumFractionDigits = maxFractionDigits
            return f
        }
        return formatter.string(from: NSDecimalNumber(decimal: value)) ?? "\(value)"
    }

    /// Formats fractional feet into `X′ Y″` when `split_feet` is enabled.
    public static func formatSplitFeet(_ feetValue: Double, settings: Settings, locale: Locale) -> String {
        let sign = feetValue < 0 ? "-" : ""
        let absFeet = abs(feetValue)
        let wholeFeet = Int(floor(absFeet))
        let remainingInches = (absFeet - Double(wholeFeet)) * 12.0
        let inchStr = formatDouble(remainingInches, maxFractionDigits: min(2, settings.unitDecimalPlaces), settings: settings, locale: locale, allowScientific: false)
        return "\(sign)\(wholeFeet)′ \(inchStr)″"
    }

    /// Standard modifiers for result items:
    /// - Return: copy formatted result
    /// - Cmd+Return: paste formatted result to frontmost app
    /// - Alt+Return: copy raw unformatted number
    /// - Ctrl+Return: copy single-unit rate (when provided)
    public static func buildMods(
        formattedArg: String,
        rawArg: String,
        unitRateArg: String? = nil,
        unitRateSubtitle: String? = nil
    ) -> [String: AlfredMod] {
        var mods: [String: AlfredMod] = [
            "cmd": AlfredMod(
                valid: true,
                arg: formattedArg,
                subtitle: "Paste to frontmost app (\(formattedArg))",
                variables: ["paste": "true"]
            ),
            "alt": AlfredMod(
                valid: true,
                arg: rawArg,
                subtitle: "Copy unformatted (\(rawArg))",
                variables: ["paste": "false"]
            ),
        ]
        if let rateArg = unitRateArg {
            mods["ctrl"] = AlfredMod(
                valid: true,
                arg: rateArg,
                subtitle: unitRateSubtitle ?? "Copy single-unit rate (\(rateArg))",
                variables: ["paste": "false"]
            )
        }
        return mods
    }
}
