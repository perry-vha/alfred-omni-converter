import Foundation
import Core
import Darwin

/// Manages on-disk atomic rate caches, kernel-backed `flock` locking, shared cold-start deadline,
/// and detached non-blocking background refresh (`POSIX_SPAWN_SETSID`).
final class RateCache {
    let cacheDir: URL
    let settings: Settings
    let executablePath: String

    private var fiatFile: URL { cacheDir.appendingPathComponent("rates-fiat.json") }
    private var cryptoFile: URL { cacheDir.appendingPathComponent("rates-crypto.json") }
    private var lockFile: URL { cacheDir.appendingPathComponent("refresh.lock") }
    private var lockFD: Int32 = -1

    init(cacheDir: URL, settings: Settings, executablePath: String) {
        self.cacheDir = cacheDir
        self.settings = settings
        self.executablePath = executablePath
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    deinit {
        releaseLock()
    }

    /// Loads cached snapshots immediately. If stale, spawns a detached background refresh.
    /// On cold start (no cache), tries a bounded 1.5s shared-deadline sync fetch ONLY if no refresh holds the lock.
    func loadSnapshot(needsFiat: Bool, needsCrypto: Bool, allowSyncOnCold: Bool) -> (snapshot: RateSnapshot, pendingFetch: Bool) {
        var fiatSnap = readSnapshot(from: fiatFile)
        var cryptoSnap = readSnapshot(from: cryptoFile)

        let coldFiat = needsFiat && fiatSnap == nil
        let coldCrypto = needsCrypto && cryptoSnap == nil

        if (coldFiat || coldCrypto) && allowSyncOnCold && !isRefreshLocked() {
            let deadline = Date().addingTimeInterval(1.5)
            if coldFiat, let fetched = fetchFiatSync(deadline: deadline) {
                writeSnapshotAtomically(fetched, to: fiatFile)
                fiatSnap = fetched
            }
            if coldCrypto, let fetched = fetchCryptoSync(deadline: deadline) {
                writeSnapshotAtomically(fetched, to: cryptoFile)
                cryptoSnap = fetched
            }
        }

        // Recompute staleness AFTER the sync fetch so a successful sync doesn't trigger a redundant refresh
        let now = Date()
        let fiatStale = fiatSnap == nil || now.timeIntervalSince(fiatSnap!.updatedAt) > settings.currencyCacheHours * 3600
        let cryptoStale = cryptoSnap == nil || now.timeIntervalSince(cryptoSnap!.updatedAt) > settings.cryptoCacheHours * 3600

        let stillCold = (needsFiat && fiatSnap == nil) || (needsCrypto && cryptoSnap == nil)
        let shouldBackgroundRefresh = (needsFiat && fiatStale) || (needsCrypto && cryptoStale) || stillCold

        if shouldBackgroundRefresh {
            spawnDetachedRefresh()
        }

        return (RateSnapshot(fiat: fiatSnap, crypto: cryptoSnap), stillCold)
    }

    /// Called by `alfred-omni --refresh` in a detached session (`POSIX_SPAWN_SETSID`).
    func performBackgroundRefresh() {
        guard acquireLock() else { return }
        defer { releaseLock() }

        let now = Date()
        let existingFiat = readSnapshot(from: fiatFile)
        let existingCrypto = readSnapshot(from: cryptoFile)

        if existingFiat == nil || now.timeIntervalSince(existingFiat!.updatedAt) > settings.currencyCacheHours * 3600 {
            if let fetched = fetchFiatSync(deadline: Date().addingTimeInterval(10.0)) {
                writeSnapshotAtomically(fetched, to: fiatFile)
            }
        }

        if existingCrypto == nil || now.timeIntervalSince(existingCrypto!.updatedAt) > settings.cryptoCacheHours * 3600 {
            if let fetched = fetchCryptoSync(deadline: Date().addingTimeInterval(12.0)) {
                writeSnapshotAtomically(fetched, to: cryptoFile)
            }
        }
    }

    /// Reads whatever is currently on disk without spawning network fetches (used by `omni` status menu).
    func peekCachedSnapshot() -> RateSnapshot {
        RateSnapshot(fiat: readSnapshot(from: fiatFile), crypto: readSnapshot(from: cryptoFile))
    }

    /// Forces an immediate refresh of both fiat & crypto caches and returns a human summary.
    func forceRefreshNow() -> String {
        guard acquireLock() else { return "Rate refresh already in progress." }
        defer { releaseLock() }
        var parts: [String] = []
        if let f = fetchFiatSync(deadline: Date().addingTimeInterval(8.0)) {
            writeSnapshotAtomically(f, to: fiatFile)
            parts.append("Fiat (\(f.rates.count))")
        }
        if let c = fetchCryptoSync(deadline: Date().addingTimeInterval(10.0)) {
            writeSnapshotAtomically(c, to: cryptoFile)
            parts.append("Crypto (\(c.rates.count))")
        }
        return parts.isEmpty ? "Refresh failed — check your connection." : "Updated: \(parts.joined(separator: ", "))"
    }

    func clearAll() {
        try? FileManager.default.removeItem(at: fiatFile)
        try? FileManager.default.removeItem(at: cryptoFile)
    }

    // MARK: - Network Fetchers (shared deadline + clean Decimal conversion)

    private func cleanDecimal(from anyVal: Any) -> Decimal? {
        if let s = anyVal as? String {
            return Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))
        }
        if let n = anyVal as? NSNumber {
            // Shortest round-trip double string eliminates binary float noise like 0.92000000000000003
            return Decimal(string: "\(n.doubleValue)", locale: Locale(identifier: "en_US_POSIX"))
        }
        return nil
    }

    private func fetchFiatSync(deadline: Date) -> RateSourceSnapshot? {
        // Primary: open.er-api.com (166+ fiat currencies, keyless)
        if let data = httpGet(urlString: "https://open.er-api.com/v6/latest/USD", deadline: deadline),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let rawRates = json["rates"] as? [String: Any] {
            var rates: [String: Decimal] = [:]
            for (k, v) in rawRates {
                if let d = cleanDecimal(from: v), d > 0 {
                    rates[k.uppercased()] = d
                }
            }
            if !rates.isEmpty {
                return RateSourceSnapshot(rates: rates, source: "ExchangeRate-API", updatedAt: Date())
            }
        }

        // Fallback: fawazahmed0 currency-api
        return fetchFawazahmed0(deadline: deadline, fiatOnly: true)
    }

    private func fetchCryptoSync(deadline: Date) -> RateSourceSnapshot? {
        var mergedRates: [String: Decimal] = [:]
        var sourceLabel = "Coinbase"

        // Primary keyless live source: Coinbase v2 exchange-rates (returns 1 USD = X COIN as JSON strings)
        if let data = httpGet(urlString: "https://api.coinbase.com/v2/exchange-rates?currency=USD", deadline: deadline),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let dataObj = json["data"] as? [String: Any],
           let rawRates = dataObj["rates"] as? [String: String] {
            for (k, strVal) in rawRates {
                let code = k.uppercased()
                if CurrencyData.fiatNames[code] != nil { continue } // open.er-api owns fiat
                if let dec = Decimal(string: strVal, locale: Locale(identifier: "en_US_POSIX")), dec > 0 {
                    mergedRates[code] = dec
                }
            }
        }

        let hadCoinbase = !mergedRates.isEmpty

        // Optional CoinMarketCap API key for 5,000+ long-tail coins (e.g. BTT)
        if let cmcKey = settings.coinMarketCapAPIKey, !cmcKey.isEmpty {
            if let cmcRates = fetchCoinMarketCapSync(apiKey: cmcKey, deadline: deadline) {
                for (code, rate) in cmcRates {
                    if CurrencyData.fiatNames[code] != nil { continue }
                    if mergedRates[code] == nil {
                        mergedRates[code] = rate
                    }
                }
                sourceLabel = hadCoinbase ? "Coinbase+CMC" : "CoinMarketCap"
            }
        }

        if !mergedRates.isEmpty {
            return RateSourceSnapshot(rates: mergedRates, source: sourceLabel, updatedAt: Date())
        }

        // Fallback: fawazahmed0 currency-api (jsDelivr CDN + pages.dev mirror)
        return fetchFawazahmed0(deadline: deadline, fiatOnly: false)
    }

    private func fetchCoinMarketCapSync(apiKey: String, deadline: Date) -> [String: Decimal]? {
        let urlStr = "https://pro-api.coinmarketcap.com/v1/cryptocurrency/listings/latest?limit=5000&convert=USD"
        guard let data = httpGet(urlString: urlStr, deadline: deadline, headers: ["X-CMC_PRO_API_KEY": apiKey]),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = json["data"] as? [[String: Any]] else {
            return nil
        }
        var rates: [String: Decimal] = [:]
        for entry in entries {
            guard let sym = entry["symbol"] as? String,
                  let quote = entry["quote"] as? [String: Any],
                  let usd = quote["USD"] as? [String: Any],
                  let priceAny = usd["price"],
                  let price = cleanDecimal(from: priceAny),
                  price > 0 else { continue }
            let code = sym.uppercased()
            if rates[code] == nil {
                rates[code] = Decimal(1) / price
            }
        }
        return rates.isEmpty ? nil : rates
    }

    private func fetchFawazahmed0(deadline: Date, fiatOnly: Bool) -> RateSourceSnapshot? {
        let urls = [
            "https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.json",
            "https://latest.currency-api.pages.dev/v1/currencies/usd.json"
        ]
        for u in urls {
            guard let data = httpGet(urlString: u, deadline: deadline),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let usdMap = json["usd"] as? [String: Any] else { continue }
            var rates: [String: Decimal] = [:]
            for (k, v) in usdMap {
                let code = k.uppercased()
                let isFiat = CurrencyData.fiatNames[code] != nil
                if fiatOnly && !isFiat { continue }
                if !fiatOnly && isFiat { continue }
                if let d = cleanDecimal(from: v), d > 0 {
                    rates[code] = d
                }
            }
            if !rates.isEmpty {
                return RateSourceSnapshot(rates: rates, source: "CurrencyAPI", updatedAt: Date())
            }
        }
        return nil
    }

    private func httpGet(urlString: String, deadline: Date, headers: [String: String] = [:]) -> Data? {
        let remaining = deadline.timeIntervalSinceNow
        guard remaining >= 0.1, let url = URL(string: urlString) else { return nil }

        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: remaining)
        req.setValue("alfred-omni-converter/1.0", forHTTPHeaderField: "User-Agent")
        for (k, v) in headers {
            req.setValue(v, forHTTPHeaderField: k)
        }

        let sem = DispatchSemaphore(value: 0)
        var resultData: Data? = nil
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = remaining
        config.timeoutIntervalForResource = remaining
        let session = URLSession(configuration: config)

        let task = session.dataTask(with: req) { data, response, _ in
            if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                resultData = data
            }
            sem.signal()
        }
        task.resume()
        _ = sem.wait(timeout: .now() + remaining + 0.05)
        session.invalidateAndCancel()
        return resultData
    }

    // MARK: - Atomic Disk I/O, Kernel flock & Detached Spawn

    private func readSnapshot(from url: URL) -> RateSourceSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(RateSourceSnapshot.self, from: data)
    }

    private func writeSnapshotAtomically(_ snap: RateSourceSnapshot, to url: URL) {
        guard let data = try? JSONEncoder().encode(snap) else { return }
        let tmp = url.appendingPathExtension("tmp.\(ProcessInfo.processInfo.processIdentifier)")
        do {
            try data.write(to: tmp, options: [])
            if rename(tmp.path, url.path) != 0 {
                unlink(tmp.path)
            }
        } catch {
            unlink(tmp.path)
        }
    }

    private func acquireLock() -> Bool {
        let fd = open(lockFile.path, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { return false }
        if flock(fd, LOCK_EX | LOCK_NB) != 0 {
            close(fd)
            return false
        }
        lockFD = fd
        return true
    }

    private func releaseLock() {
        if lockFD >= 0 {
            flock(lockFD, LOCK_UN)
            close(lockFD)
            lockFD = -1
        }
    }

    /// Probes whether another process currently holds the kernel flock.
    private func isRefreshLocked() -> Bool {
        let fd = open(lockFile.path, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { return false }
        let locked = (flock(fd, LOCK_EX | LOCK_NB) != 0)
        if !locked {
            flock(fd, LOCK_UN)
        }
        close(fd)
        return locked
    }

    private func spawnDetachedRefresh() {
        if isRefreshLocked() { return }

        var attr: posix_spawnattr_t? = nil
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }
        // POSIX_SPAWN_SETSID ensures Alfred's "terminate previous" queue mode won't kill the refresh
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETSID))

        var fileActions: posix_spawn_file_actions_t? = nil
        posix_spawn_file_actions_init(&fileActions)
        defer { posix_spawn_file_actions_destroy(&fileActions) }
        posix_spawn_file_actions_addopen(&fileActions, STDIN_FILENO, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_addopen(&fileActions, STDOUT_FILENO, "/dev/null", O_WRONLY, 0)
        posix_spawn_file_actions_addopen(&fileActions, STDERR_FILENO, "/dev/null", O_WRONLY, 0)

        let args = [executablePath, "--refresh"]
        var cArgs: [UnsafeMutablePointer<CChar>?] = args.map { strdup($0) }
        cArgs.append(nil)
        defer {
            for ptr in cArgs { free(ptr) }
        }

        var pid: pid_t = 0
        let rc = posix_spawn(&pid, executablePath, &fileActions, &attr, &cArgs, environ)
        if rc != 0 {
            fputs("[alfred-omni] posix_spawn --refresh failed (errno \(rc)) for \(executablePath)\n", stderr)
        }
    }
}
