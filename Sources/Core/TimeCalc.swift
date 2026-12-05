import Foundation

public enum TimeEngine {
    private static let timeIcon = AlfredIcon(path: "images/domains/time.png")
    private static let shortWeekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    public static func evaluate(_ rawQuery: String, context: EvaluationContext) -> [AlfredItem] {
        let q = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = context.timeZone

        if q.isEmpty {
            return formatDateItems(context.now, label: "Current Time", context: context)
        }

        let lower = q.lowercased()

        // 1. Unix timestamp (require |ts| >= 100_000 so `time 2026` or `time 5` doesn't parse as 1970)
        if q.allSatisfy({ ($0.isASCII && $0.isNumber) || $0 == "-" }), let ts = Double(q), abs(ts) >= 100_000 {
            let isMillis = abs(ts) >= 1_000_000_000_000
            let date = Date(timeIntervalSince1970: isMillis ? ts / 1000.0 : ts)
            let kind = isMillis ? "Unix timestamp (ms)" : "Unix timestamp (s)"
            return formatDateItems(date, label: kind, context: context)
        }

        // 2. Start / End of year (`start of year`, `start of 2026`, `inicio de 2026`, `end of 2026`, `fin de 2026`)
        for (phrase, canonical) in context.lexicon.timeWords where canonical == "start_of" || canonical == "end_of" {
            if lower.hasPrefix(phrase) {
                let rest = String(q.dropFirst(phrase.count)).trimmingCharacters(in: .whitespaces).lowercased()
                let year: Int
                if let explicit = Int(rest), explicit >= 1 && explicit <= 9999 {
                    year = explicit
                } else {
                    year = cal.component(.year, from: context.now)
                }
                var comps = DateComponents()
                comps.year = year
                if canonical == "start_of" {
                    comps.month = 1; comps.day = 1; comps.hour = 0; comps.minute = 0; comps.second = 0
                } else {
                    comps.month = 12; comps.day = 31; comps.hour = 23; comps.minute = 59; comps.second = 59
                }
                if let d = cal.date(from: comps) {
                    let lbl = canonical == "start_of" ? "Start of \(year)" : "End of \(year)"
                    return formatDateItems(d, label: lbl, context: context)
                }
            }
        }

        // 3. Days until date (`days until 31 december`, `días hasta 31 diciembre`, `dagar till 31 december`)
        for (phrase, canonical) in context.lexicon.timeWords where canonical == "days_until" {
            if lower.hasPrefix(phrase) {
                let datePart = String(q.dropFirst(phrase.count)).trimmingCharacters(in: .whitespaces)
                if let targetDate = parseAbsoluteDate(datePart, calendar: cal, now: context.now, lexicon: context.lexicon, locale: context.locale, preferFuture: true) {
                    return diffItems(from: startOfDay(context.now, cal: cal), to: startOfDay(targetDate, cal: cal), cal: cal, context: context)
                }
            }
        }

        // 4. Relative math (`+15 days`, `now plus 6 hours`, `today + 3 workdays`, `-2 weeks`, `ahora más 3 horas`)
        if let relItems = tryRelativeOffset(q, cal: cal, context: context) {
            return relItems
        }

        // 5. Date difference (`25 December, 2026 - 31 December, 2026` or `2026-12-25 - 2026-12-31`)
        if let dashRange = q.range(of: " - ") {
            let lhs = String(q[..<dashRange.lowerBound]).trimmingCharacters(in: .whitespaces)
            let rhs = String(q[dashRange.upperBound...]).trimmingCharacters(in: .whitespaces)
            if let d1 = parseAbsoluteDate(lhs, calendar: cal, now: context.now, lexicon: context.lexicon, locale: context.locale, preferFuture: false),
               let d2 = parseAbsoluteDate(rhs, calendar: cal, now: context.now, lexicon: context.lexicon, locale: context.locale, preferFuture: false) {
                return diffItems(from: d1, to: d2, cal: cal, context: context)
            }
        }

        // 6. Single absolute date info (`31 December, 2026 18:00:00`, `2026-12-31`)
        if let parsed = parseAbsoluteDate(q, calendar: cal, now: context.now, lexicon: context.lexicon, locale: context.locale, preferFuture: false) {
            return formatDateItems(parsed, label: "Parsed Date", context: context)
        }

        return [AlfredItem(
            title: "Calculate Time",
            subtitle: "Try: time +15 days, time +3 workdays, time days until 31 december, time 1577836800",
            valid: false,
            icon: timeIcon
        )]
    }

    // MARK: - Relative Offsets

    private static func tryRelativeOffset(_ raw: String, cal: Calendar, context: EvaluationContext) -> [AlfredItem]? {
        var s = raw.trimmingCharacters(in: .whitespaces)
        var baseDate = context.now

        let lower = s.lowercased()
        // Optional leading anchor: now / today / tomorrow / yesterday (localized via lexicon)
        for (word, canonical) in context.lexicon.timeWords where ["now", "today", "tomorrow", "yesterday"].contains(canonical) {
            if lower == word {
                if canonical == "tomorrow", let d = cal.date(byAdding: .day, value: 1, to: baseDate) {
                    return formatDateItems(d, label: "Tomorrow", context: context)
                }
                if canonical == "yesterday", let d = cal.date(byAdding: .day, value: -1, to: baseDate) {
                    return formatDateItems(d, label: "Yesterday", context: context)
                }
                return formatDateItems(baseDate, label: canonical.capitalized, context: context)
            }
            if lower.hasPrefix(word + " ") {
                if canonical == "tomorrow", let d = cal.date(byAdding: .day, value: 1, to: baseDate) { baseDate = d }
                if canonical == "yesterday", let d = cal.date(byAdding: .day, value: -1, to: baseDate) { baseDate = d }
                s = String(s.dropFirst(word.count)).trimmingCharacters(in: .whitespaces)
                break
            }
        }

        // Parse sign (`+`, `-`, `plus`, `minus`, `más`, `menos`)
        var sign = 1
        let sLower = s.lowercased()
        var matchedSign = false
        for (word, canonical) in context.lexicon.timeWords where canonical == "+" || canonical == "-" {
            if sLower.hasPrefix(word + " ") || (word.count == 1 && sLower.hasPrefix(word)) {
                sign = (canonical == "-") ? -1 : 1
                s = String(s.dropFirst(word.count)).trimmingCharacters(in: .whitespaces)
                matchedSign = true
                break
            }
        }
        if !matchedSign {
            if s.hasPrefix("+") {
                sign = 1
                s = String(s.dropFirst()).trimmingCharacters(in: .whitespaces)
                matchedSign = true
            } else if s.hasPrefix("-") {
                sign = -1
                s = String(s.dropFirst()).trimmingCharacters(in: .whitespaces)
                matchedSign = true
            }
        }
        guard matchedSign else { return nil }

        // Parse integer amount
        let digits = s.prefix(while: { $0.isNumber })
        guard let amount = Int(digits), !digits.isEmpty else { return nil }
        let unitPart = String(s.dropFirst(digits.count)).trimmingCharacters(in: .whitespaces).lowercased()
        guard let canonicalUnit = context.lexicon.timeWords[unitPart] else { return nil }

        let delta = sign * amount
        let target: Date?
        switch canonicalUnit {
        case "year": target = cal.date(byAdding: .year, value: delta, to: baseDate)
        case "month": target = cal.date(byAdding: .month, value: delta, to: baseDate)
        case "week": target = cal.date(byAdding: .weekOfYear, value: delta, to: baseDate)
        case "day": target = cal.date(byAdding: .day, value: delta, to: baseDate)
        case "hour": target = cal.date(byAdding: .hour, value: delta, to: baseDate)
        case "minute": target = cal.date(byAdding: .minute, value: delta, to: baseDate)
        case "second": target = cal.date(byAdding: .second, value: delta, to: baseDate)
        case "workday": target = addWorkdays(delta, to: baseDate, cal: cal)
        default: target = nil
        }

        guard let resultDate = target else { return nil }
        let op = sign > 0 ? "+" : "-"
        return formatDateItems(resultDate, label: "\(op)\(amount) \(canonicalUnit)\(amount == 1 ? "" : "s")", context: context)
    }

    private static func addWorkdays(_ count: Int, to start: Date, cal: Calendar) -> Date {
        var current = start
        var remaining = abs(count)
        let step = count >= 0 ? 1 : -1
        while remaining > 0 {
            guard let next = cal.date(byAdding: .day, value: step, to: current) else { break }
            current = next
            let wd = cal.component(.weekday, from: current)
            // 1 = Sunday, 7 = Saturday in Gregorian calendar
            if wd != 1 && wd != 7 {
                remaining -= 1
            }
        }
        return current
    }

    // MARK: - Absolute Date Parsing (Localized Lexicon + NSDataDetector)

    private static let cachedDataDetector: NSDataDetector? = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.date.rawValue
    )

    private static var dateFormatterCache: [String: DateFormatter] = [:]

    private static func cachedDateFormatter(format: String, timeZone: TimeZone, locale: Locale) -> DateFormatter {
        let key = "\(format)|\(timeZone.identifier)|\(locale.identifier)"
        if let existing = dateFormatterCache[key] { return existing }
        let df = DateFormatter()
        df.timeZone = timeZone
        df.locale = locale
        df.dateFormat = format
        dateFormatterCache[key] = df
        return df
    }

    private static func prefersMonthFirst(locale: Locale) -> Bool {
        guard let template = DateFormatter.dateFormat(fromTemplate: "yMd", options: 0, locale: locale) else {
            return true
        }
        let mIdx = template.firstIndex(of: "M")
        let dIdx = template.firstIndex(of: "d")
        if let m = mIdx, let d = dIdx { return m < d }
        return true
    }

    private static func parseAbsoluteDate(
        _ raw: String,
        calendar: Calendar,
        now: Date,
        lexicon: Lexicon,
        locale: Locale,
        preferFuture: Bool
    ) -> Date? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }

        // 1. Try explicit `DD Month [YYYY]` or `Month DD [YYYY]` using localized lexicon months (supports en/es/sv!)
        let cleaned = s.replacingOccurrences(of: ",", with: " ")
        let tokens = cleaned.split(separator: " ").map { String($0) }
        if tokens.count >= 2 && tokens.count <= 3 {
            let t0Low = tokens[0].lowercased()
            let t1Low = tokens[1].lowercased()
            var day: Int? = nil
            var month: Int? = nil
            var year: Int? = nil

            if let d = Int(tokens[0]), let m = lexicon.months[t1Low] {
                day = d; month = m
                if tokens.count == 3, let y = Int(tokens[2]) { year = y }
            } else if let m = lexicon.months[t0Low], let d = Int(tokens[1]) {
                month = m; day = d
                if tokens.count == 3, let y = Int(tokens[2]) { year = y }
            }

            if let d = day, let m = month {
                let currentYear = calendar.component(.year, from: now)
                let chosenYear = year ?? currentYear
                var comps = DateComponents(year: chosenYear, month: m, day: d)
                if let candidate = calendar.date(from: comps) {
                    if year == nil && preferFuture && startOfDay(candidate, cal: calendar) < startOfDay(now, cal: calendar) {
                        comps.year = chosenYear + 1
                        return calendar.date(from: comps) ?? candidate
                    }
                    return candidate
                }
            }
        }

        // 2. Try explicit numeric formats (ISO first, then MDY/DMY ordered by user's locale)
        let mdyFormats = ["MM/dd/yyyy HH:mm:ss", "MM/dd/yyyy", "MM-dd-yyyy"]
        let dmyFormats = ["dd/MM/yyyy HH:mm:ss", "dd/MM/yyyy", "dd-MM-yyyy"]
        let orderedRegional = prefersMonthFirst(locale: locale) ? (mdyFormats + dmyFormats) : (dmyFormats + mdyFormats)
        let explicitFormats = [
            "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd"
        ] + orderedRegional + [
            "d MMMM yyyy HH:mm:ss", "d MMMM yyyy"
        ]
        let posix = Locale(identifier: "en_US_POSIX")
        for f in explicitFormats {
            let df = cachedDateFormatter(format: f, timeZone: calendar.timeZone, locale: posix)
            if let d = df.date(from: s) {
                return d
            }
        }

        // 3. Fallback to cached NSDataDetector(.date) for natural English dates
        if let detector = cachedDataDetector {
            let range = NSRange(s.startIndex..<s.endIndex, in: s)
            if let match = detector.firstMatch(in: s, options: [], range: range), let d = match.date {
                return d
            }
        }

        return nil
    }

    // MARK: - Formatting & Diffs

    private static func startOfDay(_ date: Date, cal: Calendar) -> Date {
        cal.startOfDay(for: date)
    }

    private static func diffItems(from d1: Date, to d2: Date, cal: Calendar, context: EvaluationContext) -> [AlfredItem] {
        let earlier = min(d1, d2)
        let later = max(d1, d2)
        let comps = cal.dateComponents([.day, .hour], from: earlier, to: later)
        let totalDays = comps.day ?? 0
        let totalHours = Int(round(later.timeIntervalSince(earlier) / 3600.0))

        // O(1) arithmetic workday count: full weeks * 5 + at most 6 leftover days
        let fullWeeks = totalDays / 7
        var workdays = fullWeeks * 5
        var cur = cal.date(byAdding: .day, value: fullWeeks * 7, to: earlier) ?? earlier
        for _ in 0..<(totalDays % 7) {
            if let next = cal.date(byAdding: .day, value: 1, to: cur) {
                cur = next
                let wd = cal.component(.weekday, from: cur)
                if wd != 1 && wd != 7 { workdays += 1 }
            }
        }

        let weeks = Double(totalDays) / 7.0
        let weeksStr = Formatting.formatDouble(weeks, maxFractionDigits: 2, settings: context.settings, locale: context.locale, allowScientific: false)

        return [
            AlfredItem(
                uid: "time-diff-days",
                title: "\(totalDays) days",
                subtitle: "Calendar days (\(workdays) workdays · \(weeksStr) weeks)",
                arg: "\(totalDays)",
                valid: true,
                icon: timeIcon,
                text: AlfredText(copy: nil, largetype: "\(totalDays) days\n\(workdays) workdays · \(weeksStr) weeks · \(totalHours) hours"),
                mods: Formatting.buildMods(formattedArg: "\(totalDays) days", rawArg: "\(totalDays)")
            ),
            AlfredItem(
                uid: "time-diff-workdays",
                title: "\(workdays) workdays",
                subtitle: "Business days (Mon–Fri)",
                arg: "\(workdays)",
                valid: true,
                icon: timeIcon,
                text: AlfredText(copy: nil, largetype: "\(workdays) workdays (Mon–Fri)\n\(totalDays) calendar days"),
                mods: Formatting.buildMods(formattedArg: "\(workdays) workdays", rawArg: "\(workdays)")
            ),
            AlfredItem(
                uid: "time-diff-hours",
                title: "\(totalHours) hours",
                subtitle: "Total hours",
                arg: "\(totalHours)",
                valid: true,
                icon: timeIcon,
                text: AlfredText(copy: nil, largetype: "\(totalHours) hours\n\(totalDays) days"),
                mods: Formatting.buildMods(formattedArg: "\(totalHours) hours", rawArg: "\(totalHours)")
            ),
        ]
    }

    private static func relativeDistance(_ target: Date, from now: Date, cal: Calendar) -> String {
        let secs = target.timeIntervalSince(now)
        if abs(secs) < 60 { return "now" }
        let d1 = cal.startOfDay(for: now)
        let d2 = cal.startOfDay(for: target)
        let dayDiff = cal.dateComponents([.day], from: d1, to: d2).day ?? 0
        if dayDiff == 0 {
            let hrs = Int((abs(secs) / 3600).rounded())
            if hrs >= 1 {
                return secs > 0 ? "in \(hrs)h" : "\(hrs)h ago"
            }
            let mins = Int((abs(secs) / 60).rounded())
            return secs > 0 ? "in \(mins)m" : "\(mins)m ago"
        }
        if dayDiff == 1 { return "tomorrow" }
        if dayDiff == -1 { return "yesterday" }
        return dayDiff > 0 ? "in \(dayDiff) days" : "\(-dayDiff) days ago"
    }

    private static func formatDateItems(_ date: Date, label: String, context: EvaluationContext) -> [AlfredItem] {
        var items: [AlfredItem] = []
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = context.timeZone

        let wdIdx = max(0, min(6, cal.component(.weekday, from: date) - 1))
        let wd = shortWeekdays[wdIdx]
        let rel = relativeDistance(date, from: context.now, cal: cal)
        let tzAbbr = context.timeZone.abbreviation(for: date) ?? context.timeZone.identifier
        let meta = "\(wd) · \(rel) · \(tzAbbr)"

        for (idx, pattern) in context.settings.dateFormats.enumerated() {
            let df = cachedDateFormatter(format: pattern, timeZone: context.timeZone, locale: context.locale)
            let formatted = df.string(from: date)
            items.append(AlfredItem(
                uid: "time-fmt-\(idx)",
                title: formatted,
                subtitle: "\(label) · \(meta)",
                arg: formatted,
                valid: true,
                icon: timeIcon,
                text: AlfredText(copy: nil, largetype: "\(formatted)\n\(label) · \(meta)"),
                mods: Formatting.buildMods(formattedArg: formatted, rawArg: formatted)
            ))
        }

        // ISO 8601 row with numeric timezone offset
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.timeZone = context.timeZone
        isoFormatter.formatOptions = [.withInternetDateTime]
        let isoStr = isoFormatter.string(from: date)
        items.append(AlfredItem(
            uid: "time-iso8601",
            title: isoStr,
            subtitle: "ISO 8601 · \(meta)",
            arg: isoStr,
            valid: true,
            icon: timeIcon,
            text: AlfredText(copy: nil, largetype: "\(isoStr)\n\(label) · \(meta)"),
            mods: Formatting.buildMods(formattedArg: isoStr, rawArg: isoStr)
        ))

        let unixSec = String(Int64(date.timeIntervalSince1970))
        items.append(AlfredItem(
            uid: "time-unix",
            title: unixSec,
            subtitle: "Unix timestamp (seconds) · \(label)",
            arg: unixSec,
            valid: true,
            icon: timeIcon,
            text: AlfredText(copy: nil, largetype: "\(unixSec)\nUnix timestamp (s) · \(isoStr)"),
            mods: Formatting.buildMods(formattedArg: unixSec, rawArg: unixSec)
        ))

        return items
    }
}
