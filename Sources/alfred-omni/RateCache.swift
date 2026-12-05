import Foundation
import Core
import Darwin

/// Manages on-disk atomic rate caches and detached non-blocking background refresh.
final class RateCache {
    let cacheDir: URL
    let settings: Settings
    let executablePath: String

    private var fiatFile: URL { cacheDir.appendingPathComponent("rates-fiat.json") }
    private var cryptoFile: URL { cacheDir.appendingPathComponent("rates-crypto.json") }
    private var lockFile: URL { cacheDir.appendingPathComponent("refresh.lock") }

    init(cacheDir: URL, settings: Settings, executablePath: String) {
        self.cacheDir = cacheDir
        self.settings = settings
        self.executablePath = executablePath
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    /// Loads cached snapshots immediately. If stale, spawns a detached background refresh.
    /// If cold (no cache at all) and `allowSyncOnCold` is true, attempts a short 1.5s sync fetch.
    func loadSnapshot(needsFiat: Bool, needsCrypto: Bool, allowSyncOnCold: Bool) -> (snapshot: RateSnapshot, pendingFetch: Bool) {
        var fiatSnap = readSnapshot(from: fiatFile)
        var cryptoSnap = readSnapshot(from: cryptoFile)

        let now = Date()
        let fiatStale = fiatSnap == nil || now.timeIntervalSince(fiatSnap!.updatedAt) > settings.currencyCacheHours * 3600
        let cryptoStale = cryptoSnap == nil || now.timeIntervalSince(cryptoSnap!.updatedAt) > settings.cryptoCacheHours * 3600

        let coldFiat = needsFiat && fiatSnap == nil
        let coldCrypto = needsCrypto && cryptoSnap == nil

        if (coldFiat || coldCrypto) && allowSyncOnCold {
            // Short 1.5s synchronous fetch on cold start so first use works immediately
            if coldFiat, let fetched = fetchFiatSync(timeout: 1.5) {
                writeSnapshotAtomically(fetched, to: fiatFile)
                fiatSnap = fetched
            }
            if coldCrypto, let fetched = fetchCryptoSync(timeout: 1.5) {
                writeSnapshotAtomically(fetched, to: cryptoFile)
                cryptoSnap = fetched
            }
        }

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
            if let fetched = fetchFiatSync(timeout: 8.0) {
                writeSnapshotAtomically(fetched, to: fiatFile)
            }
        }

        if existingCrypto == nil || now.timeIntervalSince(existingCrypto!.updatedAt) > settings.cryptoCacheHours * 3600 {
            if let fetched = fetchCryptoSync(timeout: 8.0) {
                writeSnapshotAtomically(fetched, to: cryptoFile)
            }
        }
    }

    func clearAll() {
        try? FileManager.default.removeItem(at: fiatFile)
        try? FileManager.default.removeItem(at: cryptoFile)
        try? FileManager.default.removeItem(at: lockFile)
    }

    // MARK: - Network Fetchers

    private func fetchFiatSync(timeout: TimeInterval) -> RateSourceSnapshot? {
        // Primary: open.er-api.com (166+ fiat currencies, keyless)
        if let data = httpGet(urlString: "https://open.er-api.com/v6/latest/USD", timeout: timeout),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let rawRates = json["rates"] as? [String: Any] {
            var rates: [String: Decimal] = [:]
            for (k, v) in rawRates {
                if let n = v as? NSNumber {
                    rates[k.uppercased()] = n.decimalValue
                } else if let s = v as? String, let d = Decimal(string: s, locale: Locale(identifier: "en_US_POSIX")) {
                    rates[k.uppercased()] = d
                }
            }
            if !rates.isEmpty {
                return RateSourceSnapshot(rates: rates, source: "ExchangeRate-API", updatedAt: Date())
            }
        }

        // Fallback: fawazahmed0 currency-api
        return fetchFawazahmed0(timeout: timeout, fiatOnly: true)
    }

    private func fetchCryptoSync(timeout: TimeInterval) -> RateSourceSnapshot? {
        var mergedRates: [String: Decimal] = [:]
        var sourceLabel = "Coinbase"

        // Primary keyless live source: Coinbase v2 exchange-rates (returns 1 USD = X COIN as JSON strings!)
        if let data = httpGet(urlString: "https://api.coinbase.com/v2/exchange-rates?currency=USD", timeout: timeout),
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

        // Optional CoinMarketCap API key for 5,000+ long-tail coins (e.g. BTT)
        if let cmcKey = settings.coinMarketCapAPIKey, !cmcKey.isEmpty {
            if let cmcRates = fetchCoinMarketCapSync(apiKey: cmcKey, timeout: timeout) {
                for (code, rate) in cmcRates {
                    if CurrencyData.fiatNames[code] != nil { continue }
                    if mergedRates[code] == nil {
                        mergedRates[code] = rate
                    }
                }
                sourceLabel = mergedRates.isEmpty ? "CoinMarketCap" : "Coinbase+CMC"
            }
        }

        if !mergedRates.isEmpty {
            return RateSourceSnapshot(rates: mergedRates, source: sourceLabel, updatedAt: Date())
        }

        // Fallback: fawazahmed0 currency-api (jsDelivr CDN + pages.dev mirror)
        return fetchFawazahmed0(timeout: timeout, fiatOnly: false)
    }

    private func fetchCoinMarketCapSync(apiKey: String, timeout: TimeInterval) -> [String: Decimal]? {
        let urlStr = "https://pro-api.coinmarketcap.com/v1/cryptocurrency/listings/latest?limit=5000&convert=USD"
        guard let data = httpGet(urlString: urlStr, timeout: timeout, headers: ["X-CMC_PRO_API_KEY": apiKey]),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = json["data"] as? [[String: Any]] else {
            return nil
        }
        var rates: [String: Decimal] = [:]
        for entry in entries {
            guard let sym = entry["symbol"] as? String,
                  let quote = entry["quote"] as? [String: Any],
                  let usd = quote["USD"] as? [String: Any],
                  let priceNum = usd["price"] as? NSNumber else { continue }
            let price = priceNum.decimalValue
            if price > 0 {
                // Convert USD-per-coin to coin-per-USD (1 USD = 1/price COIN)
                let code = sym.uppercased()
                if rates[code] == nil {
                    rates[code] = Decimal(1) / price
                }
            }
        }
        return rates.isEmpty ? nil : rates
    }

    private func fetchFawazahmed0(timeout: TimeInterval, fiatOnly: Bool) -> RateSourceSnapshot? {
        let urls = [
            "https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.json",
            "https://latest.currency-api.pages.dev/v1/currencies/usd.json"
        ]
        for u in urls {
            guard let data = httpGet(urlString: u, timeout: timeout),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let usdMap = json["usd"] as? [String: Any] else { continue }
            var rates: [String: Decimal] = [:]
            for (k, v) in usdMap {
                let code = k.uppercased()
                let isFiat = CurrencyData.fiatNames[code] != nil
                if fiatOnly && !isFiat { continue }
                if !fiatOnly && isFiat { continue }
                if let n = v as? NSNumber, n.decimalValue > 0 {
                    rates[code] = n.decimalValue
                }
            }
            if !rates.isEmpty {
                return RateSourceSnapshot(rates: rates, source: "CurrencyAPI", updatedAt: Date())
            }
        }
        return nil
    }

    private func httpGet(urlString: String, timeout: TimeInterval, headers: [String: String] = [:]) -> Data? {
        guard let url = URL(string: urlString) else { return nil }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        req.setValue("alfred-omni-converter/1.0", forHTTPHeaderField: "User-Agent")
        for (k, v) in headers {
            req.setValue(v, forHTTPHeaderField: k)
        }

        let sem = DispatchSemaphore(value: 0)
        var resultData: Data? = nil
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        let session = URLSession(configuration: config)

        let task = session.dataTask(with: req) { data, response, _ in
            if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                resultData = data
            }
            sem.signal()
        }
        task.resume()
        _ = sem.wait(timeout: .now() + timeout + 0.2)
        session.invalidateAndCancel()
        return resultData
    }

    // MARK: - Atomic Disk I/O & Detached Spawn

    private func readSnapshot(from url: URL) -> RateSourceSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(RateSourceSnapshot.self, from: data)
    }

    private func writeSnapshotAtomically(_ snap: RateSourceSnapshot, to url: URL) {
        guard let data = try? JSONEncoder().encode(snap) else { return }
        let tmp = url.appendingPathExtension("tmp.\(ProcessInfo.processInfo.processIdentifier)")
        do {
            try data.write(to: tmp, options: [])
            _ = rename(tmp.path, url.path)
        } catch {
            try? FileManager.default.removeItem(at: tmp)
        }
    }

    private func acquireLock() -> Bool {
        // Expire stale lock older than 60s
        if let attrs = try? FileManager.default.attributesOfItem(atPath: lockFile.path),
           let modDate = attrs[.modificationDate] as? Date,
           Date().timeIntervalSince(modDate) > 60 {
            try? FileManager.default.removeItem(at: lockFile)
        }
        let fd = open(lockFile.path, O_CREAT | O_EXCL | O_WRONLY, 0o600)
        if fd < 0 { return false }
        close(fd)
        return true
    }

    private func releaseLock() {
        try? FileManager.default.removeItem(at: lockFile)
    }

    private func spawnDetachedRefresh() {
        // Skip spawning if a fresh lock is already held
        if let attrs = try? FileManager.default.attributesOfItem(atPath: lockFile.path),
           let modDate = attrs[.modificationDate] as? Date,
           Date().timeIntervalSince(modDate) <= 60 {
            return
        }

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
        _ = posix_spawn(&pid, executablePath, &fileActions, &attr, &cArgs, environ)
    }
}
