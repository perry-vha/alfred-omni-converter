#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

let rootDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let resourcesDir = rootDir.appendingPathComponent("Resources", isDirectory: true)
let flagsDir = resourcesDir.appendingPathComponent("flags", isDirectory: true)
let cryptoDir = resourcesDir.appendingPathComponent("crypto", isDirectory: true)
let domainsDir = resourcesDir.appendingPathComponent("domains", isDirectory: true)

try FileManager.default.createDirectory(at: flagsDir, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: cryptoDir, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: domainsDir, withIntermediateDirectories: true)

func makeBitmap(size: Int) -> (NSBitmapImageRep, CGContext) {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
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
    return (rep, ctx)
}

func saveBitmap(_ rep: NSBitmapImageRep, to url: URL) {
    NSGraphicsContext.restoreGraphicsState()
    let pngData = rep.representation(using: .png, properties: [:])!
    try! pngData.write(to: url)
}

// MARK: - 1. Workflow Icon (512x512 Alfred Gallery template style)

func generateWorkflowIcon(to url: URL) {
    let size: CGFloat = 512
    let (rep, ctx) = makeBitmap(size: Int(size))

    let inset: CGFloat = 24
    let rect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let cornerRadius: CGFloat = 104
    let squircle = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: NSColor(white: 0, alpha: 0.28).cgColor)
    ctx.addPath(squircle)
    ctx.setFillColor(NSColor(calibratedRed: 0.08, green: 0.44, blue: 0.56, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let colors = [
        NSColor(calibratedRed: 0.14, green: 0.62, blue: 0.72, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.09, green: 0.36, blue: 0.54, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.12, green: 0.20, blue: 0.38, alpha: 1.0).cgColor,
    ] as CFArray
    let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.55, 1.0])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: size / 2, y: size - inset), end: CGPoint(x: size / 2, y: inset), options: [])

    let rimPath = CGPath(roundedRect: rect.insetBy(dx: 3, dy: 3), cornerWidth: cornerRadius - 3, cornerHeight: cornerRadius - 3, transform: nil)
    ctx.addPath(rimPath)
    ctx.setStrokeColor(NSColor(white: 1.0, alpha: 0.22).cgColor)
    ctx.setLineWidth(4)
    ctx.strokePath()

    let tileGap: CGFloat = 24
    let pad: CGFloat = 86
    let gridW = size - pad * 2
    let tileSize = (gridW - tileGap) / 2

    struct Tile { let col: Int; let row: Int; let symbol: String; let fill: NSColor; let fg: NSColor }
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
        let str = NSAttributedString(string: t.symbol, attributes: [.font: NSFont.systemFont(ofSize: fontSize, weight: .bold), .foregroundColor: t.fg])
        let textSize = str.size()
        str.draw(at: CGPoint(x: tRect.midX - textSize.width / 2, y: tRect.midY - textSize.height / 2 - 2))
    }

    ctx.restoreGState()
    saveBitmap(rep, to: url)
}

// MARK: - 2. Five Domain Icons (128x128 teal-to-indigo squircle + crisp white glyph, no SF Symbols)

func generateDomainIcon(glyph: String, fontSize: CGFloat, to url: URL) {
    let size: CGFloat = 128
    let (rep, ctx) = makeBitmap(size: Int(size))

    let rect = CGRect(x: 8, y: 8, width: size - 16, height: size - 16)
    let squircle = CGPath(roundedRect: rect, cornerWidth: 26, cornerHeight: 26, transform: nil)

    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let colors = [
        NSColor(calibratedRed: 0.14, green: 0.62, blue: 0.72, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.11, green: 0.24, blue: 0.42, alpha: 1.0).cgColor,
    ] as CFArray
    let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: size / 2, y: size - 8), end: CGPoint(x: size / 2, y: 8), options: [])

    let rim = CGPath(roundedRect: rect.insetBy(dx: 1.5, dy: 1.5), cornerWidth: 24.5, cornerHeight: 24.5, transform: nil)
    ctx.addPath(rim)
    ctx.setStrokeColor(NSColor(white: 1.0, alpha: 0.22).cgColor)
    ctx.setLineWidth(2)
    ctx.strokePath()

    let str = NSAttributedString(string: glyph, attributes: [
        .font: NSFont.systemFont(ofSize: fontSize, weight: .bold),
        .foregroundColor: NSColor.white,
    ])
    let sz = str.size()
    str.draw(at: CGPoint(x: rect.midX - sz.width / 2, y: rect.midY - sz.height / 2 - 1))
    ctx.restoreGState()
    saveBitmap(rep, to: url)
}

func generateClockDomainIcon(to url: URL) {
    let size: CGFloat = 128
    let (rep, ctx) = makeBitmap(size: Int(size))

    let rect = CGRect(x: 8, y: 8, width: size - 16, height: size - 16)
    let squircle = CGPath(roundedRect: rect, cornerWidth: 26, cornerHeight: 26, transform: nil)

    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let colors = [
        NSColor(calibratedRed: 0.14, green: 0.62, blue: 0.72, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.11, green: 0.24, blue: 0.42, alpha: 1.0).cgColor,
    ] as CFArray
    let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: size / 2, y: size - 8), end: CGPoint(x: size / 2, y: 8), options: [])

    // Clean drawn clock face & hands
    let center = CGPoint(x: size / 2, y: size / 2)
    let radius: CGFloat = 34
    ctx.setStrokeColor(NSColor.white.cgColor)
    ctx.setLineWidth(6)
    ctx.setLineCap(.round)
    ctx.strokeEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    ctx.move(to: center)
    ctx.addLine(to: CGPoint(x: center.x, y: center.y + 20))
    ctx.move(to: center)
    ctx.addLine(to: CGPoint(x: center.x + 15, y: center.y - 6))
    ctx.strokePath()

    ctx.restoreGState()
    saveBitmap(rep, to: url)
}

// MARK: - 3. Flag PNGs (166 fiat currencies)

func emojiFlag(forCountryCode cc: String) -> String {
    let base: UInt32 = 127397
    var scalars = String.UnicodeScalarView()
    for u in cc.uppercased().unicodeScalars {
        if let s = UnicodeScalar(base + u.value) { scalars.append(s) }
    }
    return String(scalars)
}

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
    "LKR": "LKR" == "LKR" ? "LK" : "LK", "LRD": "LR", "LSL": "LS", "LYD": "LY", "MAD": "MA", "MDL": "MD",
    "MGA": "MG", "MKD": "MK", "MMK": "MM", "MNT": "MN", "MOP": "MO", "MRU": "MR",
    "MUR": "MU", "MVR": "MV", "MWK": "MW", "MXN": "MX", "MYR": "MY", "MZN": "MZ",
    "NAD": "NA", "NGN": "NG", "NIO": "NI", "NOK": "NO", "NPR": "NP", "NZD": "NZ",
    "OMR": "OM", "PAB": "PA", "PEN": "PE", "PGK": "PG", "PHP": "PH", "PKR": "PK",
    "PLN": "PL", "PYG": "PY", "QAR": "QAR" == "QAR" ? "QA" : "QA", "RON": "RO", "RSD": "RS", "RUB": "RU",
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
    let (rep, ctx) = makeBitmap(size: Int(size))

    if let cc = countryCode {
        let emoji = emojiFlag(forCountryCode: cc)
        let str = NSAttributedString(string: emoji, attributes: [.font: NSFont.systemFont(ofSize: 102)])
        let sz = str.size()
        str.draw(at: CGPoint(x: (size - sz.width) / 2, y: (size - sz.height) / 2 - 4))
    } else {
        let circle = CGPath(ellipseIn: CGRect(x: 12, y: 12, width: size - 24, height: size - 24), transform: nil)
        ctx.addPath(circle)
        ctx.setFillColor(NSColor(calibratedRed: 0.16, green: 0.42, blue: 0.58, alpha: 1.0).cgColor)
        ctx.fillPath()
        let str = NSAttributedString(string: code, attributes: [.font: NSFont.systemFont(ofSize: 34, weight: .bold), .foregroundColor: NSColor.white])
        let sz = str.size()
        str.draw(at: CGPoint(x: (size - sz.width) / 2, y: (size - sz.height) / 2))
    }
    saveBitmap(rep, to: url)
}

// MARK: - 4. Crypto Ticker Badges (brand-like hues for top 15 + deterministic hashed hues for curated list)

let topCryptoColors: [String: (NSColor, String)] = [
    "BTC":  (NSColor(calibratedRed: 0.95, green: 0.58, blue: 0.10, alpha: 1.0), "₿"),
    "ETH":  (NSColor(calibratedRed: 0.38, green: 0.47, blue: 0.88, alpha: 1.0), "Ξ"),
    "USDT": (NSColor(calibratedRed: 0.15, green: 0.63, blue: 0.49, alpha: 1.0), "USDT"),
    "USDC": (NSColor(calibratedRed: 0.15, green: 0.46, blue: 0.79, alpha: 1.0), "USDC"),
    "SOL":  (NSColor(calibratedRed: 0.55, green: 0.32, blue: 0.85, alpha: 1.0), "SOL"),
    "BNB":  (NSColor(calibratedRed: 0.90, green: 0.70, blue: 0.12, alpha: 1.0), "BNB"),
    "XRP":  (NSColor(calibratedRed: 0.18, green: 0.25, blue: 0.34, alpha: 1.0), "XRP"),
    "ADA":  (NSColor(calibratedRed: 0.08, green: 0.24, blue: 0.62, alpha: 1.0), "ADA"),
    "DOGE": (NSColor(calibratedRed: 0.76, green: 0.62, blue: 0.22, alpha: 1.0), "DOGE"),
    "TRX":  (NSColor(calibratedRed: 0.82, green: 0.14, blue: 0.18, alpha: 1.0), "TRX"),
    "TON":  (NSColor(calibratedRed: 0.04, green: 0.58, blue: 0.86, alpha: 1.0), "TON"),
    "AVAX": (NSColor(calibratedRed: 0.85, green: 0.22, blue: 0.24, alpha: 1.0), "AVAX"),
    "DOT":  (NSColor(calibratedRed: 0.84, green: 0.08, blue: 0.46, alpha: 1.0), "DOT"),
    "LINK": (NSColor(calibratedRed: 0.19, green: 0.36, blue: 0.84, alpha: 1.0), "LINK"),
    "LTC":  (NSColor(calibratedRed: 0.24, green: 0.37, blue: 0.60, alpha: 1.0), "LTC"),
]

let curatedCryptoTickers: [String] = [
    "BTC", "ETH", "USDT", "USDC", "BNB", "SOL", "XRP", "ADA", "DOGE", "TRX",
    "TON", "AVAX", "SHIB", "DOT", "LINK", "BCH", "LTC", "NEAR", "MATIC", "POL",
    "UNI", "ICP", "APT", "DAI", "ETC", "XLM", "HBAR", "ATOM", "XMR", "FIL",
    "ARB", "OP", "SUI", "VET", "MKR", "AAVE", "ALGO", "GRT", "INJ", "RENDER",
    "RNDR", "STX", "IMX", "FTM", "RUNE", "PEPE", "WIF", "BONK", "FLOKI", "SEI",
    "TIA", "JUP", "PYTH", "LDO", "CRV", "SNX", "COMP", "SUSHI", "YFI", "BAT",
    "ZRX", "ENJ", "MANA", "SAND", "AXS", "CHZ", "FLOW", "EGLD", "XTZ", "EOS",
    "NEO", "KAVA", "ZIL", "IOTA", "ZEC", "DASH", "BTT", "CAKE", "QNT", "FET",
    "AGIX", "OCEAN", "AR", "AKT", "HNT", "KAS", "CRO", "OKB", "KCS", "BGB",
    "WBTC", "WETH", "STETH", "CBETH", "ENS", "BLUR", "APE", "GMT", "DYDX", "GMX",
    "PENDLE", "ENA", "ONDO", "WLD", "STRK", "ZK", "EIGEN", "TAO", "NOT", "BOME",
    "PENGU", "TRUMP", "HYPE",
]

func deterministicColor(for ticker: String) -> NSColor {
    var hash: UInt32 = 2166136261
    for b in ticker.utf8 {
        hash = (hash ^ UInt32(b)) &* 16777619
    }
    let hue = CGFloat(hash % 360) / 360.0
    return NSColor(calibratedHue: hue, saturation: 0.62, brightness: 0.56, alpha: 1.0)
}

func renderCryptoBadge(ticker: String, color: NSColor, label: String, to url: URL) {
    let size: CGFloat = 128
    let (rep, ctx) = makeBitmap(size: Int(size))

    let circle = CGPath(ellipseIn: CGRect(x: 10, y: 10, width: size - 20, height: size - 20), transform: nil)
    ctx.addPath(circle)
    ctx.setFillColor(color.cgColor)
    ctx.fillPath()

    ctx.addPath(circle)
    ctx.setStrokeColor(NSColor(white: 1.0, alpha: 0.25).cgColor)
    ctx.setLineWidth(3)
    ctx.strokePath()

    let fontSize: CGFloat
    switch label.count {
    case 1: fontSize = 62
    case 2: fontSize = 44
    case 3: fontSize = 36
    case 4: fontSize = 29
    case 5: fontSize = 24
    default: fontSize = 20
    }

    let str = NSAttributedString(string: label, attributes: [
        .font: NSFont.systemFont(ofSize: fontSize, weight: .bold),
        .foregroundColor: NSColor.white,
    ])
    let sz = str.size()
    str.draw(at: CGPoint(x: (size - sz.width) / 2, y: (size - sz.height) / 2 - 1))
    saveBitmap(rep, to: url)
}

// Run all generators
generateWorkflowIcon(to: resourcesDir.appendingPathComponent("icon.png"))

generateDomainIcon(glyph: "⇄", fontSize: 60, to: domainsDir.appendingPathComponent("units.png"))
generateDomainIcon(glyph: "%", fontSize: 64, to: domainsDir.appendingPathComponent("percent.png"))
generateDomainIcon(glyph: "TAX", fontSize: 34, to: domainsDir.appendingPathComponent("tax.png"))
generateDomainIcon(glyph: "px", fontSize: 52, to: domainsDir.appendingPathComponent("css.png"))
generateClockDomainIcon(to: domainsDir.appendingPathComponent("time.png"))

for (code, cc) in currencyToCountry {
    renderFlagIcon(code: code, countryCode: cc, to: flagsDir.appendingPathComponent("\(code).png"))
}

for ticker in curatedCryptoTickers {
    let (col, lbl) = topCryptoColors[ticker] ?? (deterministicColor(for: ticker), ticker)
    renderCryptoBadge(ticker: ticker, color: col, label: lbl, to: cryptoDir.appendingPathComponent("\(ticker).png"))
}
renderCryptoBadge(
    ticker: "_GENERIC",
    color: NSColor(calibratedRed: 0.24, green: 0.30, blue: 0.42, alpha: 1.0),
    label: "◈",
    to: cryptoDir.appendingPathComponent("_GENERIC.png")
)

print("Generated icon.png, 5 domain icons, \(currencyToCountry.count) flags, and \(curatedCryptoTickers.count + 1) crypto badges.")
