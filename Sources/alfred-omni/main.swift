import Foundation
import Core

/// Maps zero-shell External Script symlink basenames (`triggers/<name>` -> `../alfred-omni`)
/// to their (mode, prefix) so Alfred executes the Swift binary directly without spawning zsh.
private func dispatchFromInvokedName(_ name: String) -> (mode: QueryMode, prefix: String)? {
    switch name {
    case "p_0": return (.auto, "0")
    case "p_1": return (.auto, "1")
    case "p_2": return (.auto, "2")
    case "p_3": return (.auto, "3")
    case "p_4": return (.auto, "4")
    case "p_5": return (.auto, "5")
    case "p_6": return (.auto, "6")
    case "p_7": return (.auto, "7")
    case "p_8": return (.auto, "8")
    case "p_9": return (.auto, "9")
    case "p_dot": return (.auto, ".")
    case "p_minus": return (.auto, "-")
    case "p_usd": return (.auto, "$")
    case "p_eur": return (.auto, "€")
    case "p_gbp": return (.auto, "£")
    case "p_jpy": return (.auto, "¥")
    case "mode_auto": return (.auto, "")
    case "mode_units": return (.units, "")
    case "mode_currency": return (.currency, "")
    case "mode_time": return (.time, "")
    case "mode_vat": return (.vat, "")
    case "mode_status": return (.status, "")
    default: return nil
    }
}

func main() {
    let args = Array(CommandLine.arguments.dropFirst())
    let env = ProcessInfo.processInfo.environment
    let settings = Settings.fromEnvironment(env)

    // Keep raw invoked basename (before resolving symlink) for zero-shell trigger dispatch,
    // and resolve symlinks to locate the real binary (for posix_spawn --refresh) and `./lexicon`.
    let rawArg0URL = URL(fileURLWithPath: CommandLine.arguments[0])
    let invokedName = rawArg0URL.lastPathComponent
    let realExecURL = rawArg0URL.resolvingSymlinksInPath()
    let executablePath = realExecURL.path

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

    // Zero-shell `omni` action trigger (`triggers/mode_omni_action`)
    if invokedName == "mode_omni_action" {
        switch args.first {
        case "refresh":
            print(rateCache.forceRefreshNow())
        case "clear":
            rateCache.clearAll()
            print("Exchange rate cache cleared.")
        default:
            break
        }
        return
    }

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

    // Default mode/prefix from symlink basename (zero-shell path), overridable by explicit CLI flags.
    var mode: QueryMode = .auto
    var prefix = ""
    if let dispatched = dispatchFromInvokedName(invokedName) {
        mode = dispatched.mode
        prefix = dispatched.prefix
    }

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

    // Locate bundled lexicon directory next to the real executable (`./lexicon`)
    let bundledLexiconDir = realExecURL.deletingLastPathComponent().appendingPathComponent("lexicon", isDirectory: true)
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
