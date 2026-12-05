import Foundation

public enum CSSUnit: String, CaseIterable {
    case px
    case em
    case rem
    case pt

    public var displayName: String {
        switch self {
        case .px: return "Pixels"
        case .em: return "EM"
        case .rem: return "REM"
        case .pt: return "Points"
        }
    }
}

public enum TypographyEngine {
    /// Evaluates CSS/typography queries: `12px`, `12px to em`, `2rem to pt`, `12px in em base 17px`.
    public static func evaluate(
        value: Double,
        originToken: String,
        targetToken: String?,
        inlineBasePx: Double?,
        context: EvaluationContext
    ) -> [AlfredItem] {
        guard let from = CSSUnit(rawValue: originToken.lowercased()) else { return [] }
        let basePx = inlineBasePx ?? context.settings.pixelsBase

        let targets: [CSSUnit]
        if let t = targetToken, !t.isEmpty {
            guard let targetUnit = CSSUnit(rawValue: t.lowercased()), targetUnit != from else { return [] }
            targets = [targetUnit]
        } else {
            targets = CSSUnit.allCases.filter { $0 != from }
        }

        let pxVal = toPixels(value, unit: from, basePx: basePx)
        let baseStr = Formatting.formatRawDouble(basePx, maxFractionDigits: 2)
        let cssIcon = AlfredIcon(path: "images/domains/css.png")

        return targets.map { target in
            let converted = fromPixels(pxVal, unit: target, basePx: basePx)
            let formattedNum = Formatting.formatDouble(
                converted,
                maxFractionDigits: max(context.settings.unitDecimalPlaces, 3),
                settings: context.settings,
                locale: context.locale,
                allowScientific: false
            )
            let title = "\(formattedNum)\(target.rawValue)"
            let copyArg = context.settings.copyIncludeUnit ? title : formattedNum
            let rawArg = Formatting.formatRawDouble(converted, maxFractionDigits: 6)
            let inputStr = Formatting.formatRawDouble(value, maxFractionDigits: 4)
            let subtitle = "\(inputStr)\(from.rawValue) → \(target.displayName) (base \(baseStr)px)"
            return AlfredItem(
                uid: "css-\(from.rawValue)-\(target.rawValue)",
                title: title,
                subtitle: subtitle,
                arg: copyArg,
                valid: true,
                icon: cssIcon,
                text: AlfredText(copy: nil, largetype: "\(inputStr)\(from.rawValue) = \(title)\nBase \(baseStr)px"),
                mods: Formatting.buildMods(formattedArg: copyArg, rawArg: rawArg)
            )
        }
    }

    private static func toPixels(_ v: Double, unit: CSSUnit, basePx: Double) -> Double {
        switch unit {
        case .px: return v
        case .em, .rem: return v * basePx
        case .pt: return v * (96.0 / 72.0) // 1pt = 1.3333px
        }
    }

    private static func fromPixels(_ px: Double, unit: CSSUnit, basePx: Double) -> Double {
        switch unit {
        case .px: return px
        case .em, .rem: return px / basePx
        case .pt: return px * (72.0 / 96.0)
        }
    }
}
