#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

let rootDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let resourcesDir = rootDir.appendingPathComponent("Resources", isDirectory: true)
let flagsDir = resourcesDir.appendingPathComponent("flags", isDirectory: true)
try FileManager.default.createDirectory(at: flagsDir, withIntermediateDirectories: true)

// MARK: - 1. Generate Workflow Icon (512x512 Alfred Gallery template style)

func generateWorkflowIcon(to url: URL) {
    let size: CGFloat = 512
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(size),
        pixelsHigh: Int(size),
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS / Alfred rounded-square squircle inset slightly for drop shadow breathing room
    let inset: CGFloat = 24
    let rect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let cornerRadius: CGFloat = 104
    let squircle = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Subtle outer shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: NSColor(white: 0, alpha: 0.28).cgColor)
    ctx.addPath(squircle)
    ctx.setFillColor(NSColor(calibratedRed: 0.08, green: 0.44, blue: 0.56, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Rich Alfred-style vertical gradient background (deep teal -> slate indigo)
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let colors = [
        NSColor(calibratedRed: 0.14, green: 0.62, blue: 0.72, alpha: 1.0).cgColor, // top highlight teal
        NSColor(calibratedRed: 0.09, green: 0.36, blue: 0.54, alpha: 1.0).cgColor, // mid ocean
        NSColor(calibratedRed: 0.12, green: 0.20, blue: 0.38, alpha: 1.0).cgColor, // bottom deep indigo
    ] as CFArray
    let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.55, 1.0])!
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: size / 2, y: size - inset),
        end: CGPoint(x: size / 2, y: inset),
        options: []
    )

    // Subtle inner top specular rim
    let rimPath = CGPath(roundedRect: rect.insetBy(dx: 3, dy: 3), cornerWidth: cornerRadius - 3, cornerHeight: cornerRadius - 3, transform: nil)
    ctx.addPath(rimPath)
    ctx.setStrokeColor(NSColor(white: 1.0, alpha: 0.22).cgColor)
    ctx.setLineWidth(4)
    ctx.strokePath()

    // Clean 2x2 rounded tiles inside (nod to the Alfred Gallery clean geometric aesthetic)
    let tileGap: CGFloat = 24
    let pad: CGFloat = 86
    let gridW = size - pad * 2
    let tileSize = (gridW - tileGap) / 2

    struct Tile {
        let col: Int
        let row: Int // 1 = top, 0 = bottom in CG coords
        let symbol: String
        let fill: NSColor
        let fg: NSColor
    }

    let tiles: [Tile] = [
        Tile(col: 0, row: 1, symbol: "⇄", fill: NSColor(white: 1.0, alpha: 0.16), fg: .white),
        Tile(col: 1, row: 1, symbol: "$", fill: NSColor(white: 1.0, alpha: 0.16), fg: .white),
        Tile(col: 0, row: 0, symbol: "%", fill: NSColor(white: 1.0, alpha: 0.16), fg: .white),
        Tile(col: 1, row: 0, symbol: "₿", fill: NSColor(calibratedRed: 0.98, green: 0.72, blue: 0.22, alpha: 0.95), fg: NSColor(calibratedRed: 0.10, green: 0.16, blue: 0.28, alpha: 1.0)),
    ]

    for t in tiles {
        let x = pad + CGFloat(t.col) * (tileSize + tileGap)
        let y = pad + CGFloat(t.row) * (tileSize + tileGap)
        let tRect = CGRect(x: x, y: y, width: tileSize, height: tileSize)
        let tPath = CGPath(roundedRect: tRect, cornerWidth: 34, cornerHeight: 34, transform: nil)

        ctx.saveGState()
        ctx.addPath(tPath)
        ctx.setFillColor(t.fill.cgColor)
        ctx.fillPath()
        ctx.addPath(tPath)
        ctx.setStrokeColor(NSColor(white: 1.0, alpha: 0.20).cgColor)
        ctx.setLineWidth(2.5)
        ctx.strokePath()
        ctx.restoreGState()

        let fontSize: CGFloat = (t.symbol == "⇄") ? 88 : 92
        let font = NSFont.systemFont(ofSize: fontSize, weight: .bold)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: t.fg,
        ]
        let str = NSAttributedString(string: t.symbol, attributes: attrs)
        let textSize = str.size()
        let drawPt = CGPoint(
            x: tRect.midX - textSize.width / 2,
            y: tRect.midY - textSize.height / 2 - 2
        )
        str.draw(at: drawPt)
    }

    ctx.restoreGState()
    NSGraphicsContext.restoreGraphicsState()

    let pngData = rep.representation(using: .png, properties: [:])!
    try! pngData.write(to: url)
}

// MARK: - 2. Generate Flag PNGs for all 166 Fiat Currencies

func emojiFlag(forCountryCode cc: String) -> String {
    let base: UInt32 = 127397
    var scalars = String.UnicodeScalarView()
    for u in cc.uppercased().unicodeScalars {
        if let s = UnicodeScalar(base + u.value) {
            scalars.append(s)
        }
    }
    return String(scalars)
}

// Currency code -> ISO 3166-1 alpha-2 country code (nil -> stylized badge)
let currencyToCountry: [String: String?] = [
    "AED": "AE", "AFN": "AF", "ALL": "AL", "AMD": "AM", "ANG": "CW", "AOA": "AO",
    "ARS": "AR", "AUD": "AU", "AWG": "AW", "AZN": "AZ", "BAM": "BA", "BBD": "BB",
    "BDT": "BD", "BGN": "BG", "BHD": "BH", "BIF": "BI", "BMD": "BM", "BND": "BN",
    "BOB": "BO", "BRL": "BR", "BSD": "BS", "BTN": "BT", "BWP": "BW", "BYN": "BY",
    "BZD": "BZ", "CAD": "CA", "CDF": "CD", "CHF": "CH", "CLF": "CL", "CLP": "CL",
    "CNH": "CN", "CNY": "CN", "COP": "CO", "CRC": "CR", "CUP": "CU", "CVE": "CV",
    "CZK": "CZ", "DJF": "DJ", "DKK": "DK", "DOP": "DO", "DZD": "DZ", "EGP": "EG",
    "ERN": "ER", "ETB": "ET", "EUR": "EU", "FJD": "FJ", "FKP": "FK", "FOK": "FO",
    "GBP": "GB", "GEL": "GE", "GGP": "GG", "GHS": "GH", "GIP": "GI", "GMD": "GM",
    "GNF": "GN", "GTQ": "GT", "GYD": "GY", "HKD": "HK", "HNL": "HN", "HRK": "HR",
    "HTG": "HT", "HUF": "HU", "IDR": "ID", "ILS": "IL", "IMP": "IM", "INR": "IN",
    "IQD": "IQ", "IRR": "IR", "ISK": "IS", "JEP": "JE", "JMD": "JM", "JOD": "JO",
    "JPY": "JP", "KES": "KE", "KGS": "KG", "KHR": "KH", "KID": "KI", "KMF": "KM",
    "KRW": "KR", "KWD": "KW", "KYD": "KY", "KZT": "KZ", "LAK": "LA", "LBP": "LB",
    "LKR": "LK", "LRD": "LR", "LSL": "LS", "LYD": "LY", "MAD": "MA", "MDL": "MD",
    "MGA": "MG", "MKD": "MK", "MMK": "MM", "MNT": "MN", "MOP": "MO", "MRU": "MR",
    "MUR": "MU", "MVR": "MV", "MWK": "MW", "MXN": "MX", "MYR": "MY", "MZN": "MZ",
    "NAD": "NA", "NGN": "NG", "NIO": "NI", "NOK": "NO", "NPR": "NP", "NZD": "NZ",
    "OMR": "OM", "PAB": "PA", "PEN": "PE", "PGK": "PG", "PHP": "PH", "PKR": "PK",
    "PLN": "PL", "PYG": "PY", "QAR": "QA", "RON": "RO", "RSD": "RS", "RUB": "RU",
    "RWF": "RW", "SAR": "SA", "SBD": "SB", "SCR": "SC", "SDG": "SD", "SEK": "SE",
    "SGD": "SG", "SHP": "SH", "SLE": "SL", "SLL": "SL", "SOS": "SO", "SRD": "SR",
    "SSP": "SS", "STN": "ST", "SYP": "SY", "SZL": "SZ", "THB": "TH", "TJS": "TJ",
    "TMT": "TM", "TND": "TN", "TOP": "TO", "TRY": "TR", "TTD": "TT", "TVD": "TV",
    "TWD": "TW", "TZS": "TZ", "UAH": "UA", "UGX": "UG", "USD": "US", "UYU": "UY",
    "UZS": "UZ", "VES": "VE", "VND": "VN", "VUV": "VU", "WST": "WS", "XAF": nil,
    "XCD": nil, "XCG": "CW", "XDR": nil, "XOF": nil, "XPF": "PF", "YER": "YE",
    "ZAR": "ZA", "ZMW": "ZM", "ZWG": "ZW", "ZWL": "ZW",
]

func renderFlagIcon(code: String, countryCode: String?, to url: URL) {
    let size: CGFloat = 128
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(size),
        pixelsHigh: Int(size),
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    if let cc = countryCode {
        let emoji = emojiFlag(forCountryCode: cc)
        let font = NSFont.systemFont(ofSize: 102)
        let str = NSAttributedString(string: emoji, attributes: [.font: font])
        let sz = str.size()
        str.draw(at: CGPoint(x: (size - sz.width) / 2, y: (size - sz.height) / 2 - 4))
    } else {
        // Clean circular badge for supranational currencies (XAF, XOF, XCD, XDR)
        let circle = CGPath(ellipseIn: CGRect(x: 12, y: 12, width: size - 24, height: size - 24), transform: nil)
        ctx.addPath(circle)
        ctx.setFillColor(NSColor(calibratedRed: 0.16, green: 0.42, blue: 0.58, alpha: 1.0).cgColor)
        ctx.fillPath()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 34, weight: .bold),
            .foregroundColor: NSColor.white,
        ]
        let str = NSAttributedString(string: code, attributes: attrs)
        let sz = str.size()
        str.draw(at: CGPoint(x: (size - sz.width) / 2, y: (size - sz.height) / 2))
    }

    NSGraphicsContext.restoreGraphicsState()
    let pngData = rep.representation(using: .png, properties: [:])!
    try! pngData.write(to: url)
}

generateWorkflowIcon(to: resourcesDir.appendingPathComponent("icon.png"))
for (code, cc) in currencyToCountry {
    renderFlagIcon(code: code, countryCode: cc, to: flagsDir.appendingPathComponent("\(code).png"))
}
print("Generated icon.png and \(currencyToCountry.count) flag icons in Resources/flags/")
