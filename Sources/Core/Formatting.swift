import Foundation

public enum Formatting {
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
        let formatter = NumberFormatter()
        let seps = separators(for: settings, locale: locale)
        formatter.groupingSeparator = seps.grouping
        formatter.decimalSeparator = seps.decimal
        formatter.usesGroupingSeparator = settings.thousandsGroup

        if allowScientific && settings.scientificNotation {
            formatter.numberStyle = .scientific
            formatter.maximumFractionDigits = maxFractionDigits
            return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
        }

        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = maxFractionDigits

        // Avoid displaying "-0"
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
        let formatter = NumberFormatter()
        let seps = separators(for: settings, locale: locale)
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = seps.grouping
        formatter.decimalSeparator = seps.decimal
        formatter.usesGroupingSeparator = settings.thousandsGroup
        formatter.minimumFractionDigits = 0

        if decimals >= 0 {
            formatter.maximumFractionDigits = decimals
            if !isCrypto && decimals > 0 {
                // For fiat with fixed decimals (e.g. 2), show trailing zeros only if fractional or always?
                // Calculate Anything & Currency Converter: Currency Converter uses min=0, max=2.
                formatter.minimumFractionDigits = 0
            }
        } else {
            // Dynamic precision (-1): preserve significant digits for tiny values (e.g. 100 USD -> BTC)
            let absVal = abs((value as NSDecimalNumber).doubleValue)
            if absVal == 0 {
                formatter.maximumFractionDigits = 2
            } else if absVal >= 100 {
                formatter.maximumFractionDigits = isCrypto ? 4 : 2
            } else if absVal >= 1 {
                formatter.maximumFractionDigits = isCrypto ? 6 : 2
            } else if absVal >= 0.01 {
                formatter.maximumFractionDigits = isCrypto ? 6 : 4
            } else {
                formatter.maximumFractionDigits = 8
            }
        }

        return formatter.string(from: NSDecimalNumber(decimal: value)) ?? "\(value)"
    }

    public static func formatRawDouble(_ value: Double, maxFractionDigits: Int = 8) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = maxFractionDigits
        let cleaned = (abs(value) < 1e-12) ? 0.0 : value
        return formatter.string(from: NSNumber(value: cleaned)) ?? "\(cleaned)"
    }

    public static func formatRawDecimal(_ value: Decimal, maxFractionDigits: Int = 8) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = maxFractionDigits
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
