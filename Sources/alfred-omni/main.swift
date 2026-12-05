import Foundation
import Core

func main() {
    let args = Array(CommandLine.arguments.dropFirst())
    let env = ProcessInfo.processInfo.environment
    let settings = Settings.fromEnvironment(env)
    let executablePath = Bundle.main.executablePath
        ?? URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL.path

    // Resolve cache & data directories (creating them on demand if missing)
    let cacheDir: URL
    if let envCache = env["alfred_workflow_cache"], !envCache.isEmpty {
        cacheDir = URL(fileURLWithPath: envCache, isDirectory: true)
    } else {
        cacheDir = FileManager.default.temporaryDirectory.appendingPathComponent("alfred-omni-cache", isDirectory: true)
    }

    let dataDir: URL? = env["alfred_workflow_data"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }
    if let d = dataDir {
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
    }

    let rateCache = RateCache(cacheDir: cacheDir, settings: settings, executablePath: executablePath)

    // Special CLI subcommands
    if args.first == "--refresh" {
        rateCache.performBackgroundRefresh()
        return
    }
    if args.first == "--force-refresh" {
        print(rateCache.forceRefreshNow())
        return
    }
    if args.first == "--clear-cache" {
        rateCache.clearAll()
        print("Exchange rate cache cleared.")
        return
    }

    // Parse CLI flags: [--mode auto|units|currency|time|vat|status] [--prefix <str>] <query>
    var mode: QueryMode = .auto
    var prefix = ""
    var queryParts: [String] = []
    var i = 0
    while i < args.count {
        let a = args[i]
        if a == "--mode", i + 1 < args.count {
            mode = QueryMode(rawValue: args[i + 1].lowercased()) ?? .auto
            i += 2
        } else if a == "--prefix", i + 1 < args.count {
            prefix = args[i + 1]
            i += 2
        } else {
            queryParts.append(a)
            i += 1
        }
    }

    let rawQuery = prefix + queryParts.joined(separator: " ")

    // Fast path: in auto mode, reject pure arithmetic or single-char prefixes BEFORE touching lexicon or disk!
    if mode == .auto {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count < 2 || NumberLexer.isPureArithmetic(trimmed) {
            print("{\"items\":[]}")
            return
        }
    }

    // Locate bundled lexicon directory next to the executable (`./lexicon`)
    let execURL = URL(fileURLWithPath: executablePath).resolvingSymlinksInPath()
    let bundledLexiconDir = execURL.deletingLastPathComponent().appendingPathComponent("lexicon", isDirectory: true)
    let userAliasesURL = dataDir?.appendingPathComponent("aliases.json")
    let lexicon = Lexicon.load(
        bundledDir: FileManager.default.fileExists(atPath: bundledLexiconDir.path) ? bundledLexiconDir : nil,
        language: settings.language,
        userAliasesURL: userAliasesURL,
        textareaAliases: settings.customAliasesRaw
    )

    let locale = Locale.current
    let tz = settings.timezoneIdentifier.flatMap { TimeZone(identifier: $0) } ?? TimeZone.current

    var rateSnapshot = RateSnapshot()
    var pendingFetch = false

    if mode == .status {
        rateSnapshot = rateCache.peekCachedSnapshot()
    } else {
        let needs = QueryEvaluator.detectRateNeeds(
            query: rawQuery,
            mode: mode,
            lexicon: lexicon,
            settings: settings,
            locale: locale
        )
        if needs.needsFiat || needs.needsCrypto {
            let loaded = rateCache.loadSnapshot(
                needsFiat: needs.needsFiat,
                needsCrypto: needs.needsCrypto,
                allowSyncOnCold: true
            )
            rateSnapshot = loaded.snapshot
            pendingFetch = loaded.pendingFetch
        }
    }

    let ctx = EvaluationContext(
        now: Date(),
        timeZone: tz,
        locale: locale,
        settings: settings,
        rates: rateSnapshot,
        lexicon: lexicon
    )

    let response = QueryEvaluator.evaluate(query: rawQuery, mode: mode, context: ctx)

    if response.items.isEmpty && pendingFetch {
        let loading = AlfredResponse(
            items: [AlfredItem(title: "Fetching exchange rates…", subtitle: "Updating live rates in background", valid: false)],
            rerun: 0.5
        )
        print(loading.toJSON())
        return
    }

    print(response.toJSON())
}

main()
