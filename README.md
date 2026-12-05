<p align="center">
  <img src="Resources/icon.png" width="128" height="128" alt="Omni Converter Icon" />
</p>

<h1 align="center">Omni Converter for Alfred 5 &amp; 6</h1>

<p align="center">
  <strong>A fast, zero-dependency, zero-shell Swift drop-in replacement for Calculate Anything, Unit Converter, and Currency Converter — unified into one Alfred workflow.</strong>
</p>

---

## Highlights

- **Zero runtime dependencies & zero shell overhead** — pure compiled Swift binary invoked directly via Alfred's External Script (`type: 8`) triggers (no `zsh` spawn, no Homebrew PHP, Python, or Node required).
- **Keywordless natural language** — just open Alfred and type `100 usd to eur`, `$100 to btc`, `50km to mi`, `120 + 30%`, `100 + tax`, or `12px to em`. Quiet on plain math (`2 + 2`, `-5`) so Alfred's built-in calculator stays unobstructed.
- **Live keyless fiat + crypto** — 166+ fiat currencies (with flag icons) and hundreds of live cryptocurrencies out of the box with no API keys, plus optional CoinMarketCap support for 5,000+ long-tail coins.
- **Full scientific & everyday units** — every Apple `Foundation.Dimension` unit (length, mass, area, volume/cooking, temperature, speed, pressure, energy, power, frequency, angle, electrical, data storage) plus extended durations (`day`, `week`, `month`, `year`), `fps`, `Nm`, `ftlb`, `MJ`, `Wh`, `MWh`, `MeV`, `ukt`, `hL`, and `h`.
- **Interactive discovery** — `conv` and `cur` browsing with popular-first ordering, implicit `1` (`conv km to mi`, `cur btc usd`), Universal Actions, and Hotkey support.
- **Fast & non-blocking** — ~15 ms median latency per keystroke (~9 ms on pure math early-out); stale exchange rates refresh in a detached background session (`POSIX_SPAWN_SETSID` + kernel `flock`) so Alfred never stalls.
- **Alfred 5 & 6 ready** — full support for Alfred 5 & 6 Workflow Configuration, Light/Dark mode canvas & icons, Universal Actions, Hotkeys, and `⌘L` Large Type.

---

## Installation

1. Download **`OmniConverter.alfredworkflow`** from the [latest GitHub Release](https://github.com/perry-vha/alfred-omni-converter/releases/latest) (or build from source below).
2. Double-click `OmniConverter.alfredworkflow` to import it into **Alfred 5 or Alfred 6** (requires macOS 12+).
3. **Gatekeeper note (for ad-hoc signed GitHub builds):** If macOS blocks the `alfred-omni` binary on first run after downloading through a browser, clear the quarantine attribute on your installed workflow folder (open it via right-click → *Open in Finder* in Alfred Preferences) and run:
   ```zsh
   xattr -dr com.apple.quarantine "/path/to/OmniConverter.workflow"
   ```
   *(Or build locally from source with `./build.sh` — locally compiled binaries are never quarantined.)*

### Migrating from Calculate Anything / Unit Converter / Currency Converter
- **Disable the old workflows** in Alfred Preferences to avoid duplicate results on digit triggers and `conv`/`cur` keywords.
- Omni Converter preserves Calculate Anything's core workflow variable names (`base_currencies`, `vat_value`, `pixels_base`, `date_format`, `datastorage_force_binary`, `apikey_coinmarket`, `language`, `decimal_separator`, `number_output_format`) and adds a native **Custom Aliases** textarea.

---

## Quick Examples

| Domain | Examples |
| :--- | :--- |
| **Fiat Currency** | `100 usd to eur`, `$100 to mxn`, `100€ $`, `100 us dollars in mexican pesos`, `100 euros a dolares`, `100 eur` *(converts to Default Currencies)* |
| **Cryptocurrency** | `1 btc to usd`, `$100 to btc`, `5 btc in eth`, `2500 usd eth`, `1 sol` *(to Default Currencies)* |
| **Units & Storage** | `100km to mi`, `200 metros a km`, `-25F to C`, `10 days hr`, `10 días a horas`, `100 Nm to ftlb`, `100 nm to pm`, `400MiB to kib`, `1,350.50 km m` |
| **Percentages** | `120 + 30%`, `120 - 30%`, `15% of 50`, `40 as a % of 50`, `20 is what % of 50`, `120 más 30%` |
| **Tax / VAT** | `tax 400`, `vat 400`, `tax on 100 8.875%`, `vat 400 20%`, inline `100 + tax`, `100 - vat`, `$100 + tax` |
| **CSS Typography** | `12px`, `12px to em`, `2rem to pt`, `12px in em base 17px`, `12pt` |
| **Time & Dates** | `time 1577836800`, `time +15 days`, `time +3 workdays`, `time days until 31 december`, `time start of year`, `time 2026-12-25 - 2026-12-31` |
| **Interactive Mode** | `conv 1`, `conv km to mi`, `cur 1`, `cur usd eur`, `cur btc usd` |
| **Utility Menu** | `omni` — inspect fiat/crypto cache status & custom alias count, force refresh rates, or clear cache |

---

## Action Modifiers & Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `↩` | Copy formatted result to clipboard |
| `⌘↩` | Paste formatted result directly into the frontmost app |
| `⌥↩` | Copy raw unformatted number (no commas, symbols, or units) |
| `⌃↩` | Copy single-unit conversion rate (e.g. `1 USD = 0.92 EUR`) |
| `⌘L` | Show full conversion breakdown & rate source attribution in Alfred Large Type |

Universal Action (**Convert / Calculate (Omni)**) and a configurable Hotkey let you convert selected text, Clipboard History entries, or Alfred Calculator output.

---

## Workflow Configuration

Open **Alfred Preferences → Workflows → Omni Converter → Configure Workflow…** to customize all 22 settings, organized into three groups:

### Everyday
- **Default Currencies** (`base_currencies`) — Comma-separated favorites for single-currency queries (default: `USD, EUR`).
- **Tax / VAT Rate** (`vat_value`) — Default percentage for `tax`/`vat` and inline `100 + tax` (e.g. `8.875%` for NYC, `20%` for UK; blank by default so you are never given the wrong rate silently).
- **Number Format** (`number_output_format`) — `macOS System Locale` (default), `1,234.56`, `1.234,56`, or `1 234,56`.
- **Unit Decimals** (`decimal_places`) — Slider `0`–`9` (default: `3`).
- **Currency Decimals** (`currency_decimals`) — `Auto`, `0`, `2` (default), `3`, or `4`.
- **Crypto Decimals** (`crypto_decimals`) — `Auto (up to 8)` (default), `2`, `4`, `6`, or `8`.
- **Results** — Checkboxes for *Include unit when copying*, *Include thousands separator*, *Use scientific notation*, and *Decompose fractional feet into ′ and ″*.
- **Data Sizes** (`datastorage_force_binary`) — Optional binary sizing (`1 MB = 1024 KB`) vs IEC decimal standard (`1 MB = 1000 KB`, `1 MiB = 1024 KiB`).

### Keywords
- **Units Keyword** (`conv`), **Currency Keyword** (`cur`), **Time Keyword** (`time`), **VAT Keyword** (`vat`), **Tax Keyword** (`tax`).

### Advanced
- **Language** (`language`) — English (`en`), Español (`es`), or Svenska (`sv`).
- **Input Decimal** (`decimal_separator`) — `Auto-detect`, `Dot (23.51)`, or `Comma (23,51)`.
- **Date Formats** (`date_format`) — Pipe-separated Unicode date patterns (ISO 8601 and Unix timestamp are always included).
- **CSS Base Size** (`pixels_base`) — Root pixel size for `px`/`em`/`rem`/`pt` (default: `16px`).
- **Custom Aliases** (`custom_aliases`) — One `alias = target` per line (`#` comments ignored), e.g.:
  ```text
  # Personal shortcuts
  bucks = USD
  klick = km
  ```
  Run `omni` in Alfred to verify how many custom aliases loaded (aliases shadowing stop words, tax words, or numbers are safely ignored). Legacy `aliases.json` in `alfred_workflow_data` is also supported as a fallback.
- **CoinMarketCap Key** (`apikey_coinmarket`) — Optional free API key from [CoinMarketCap](https://coinmarketcap.com/api/pricing/) if you need 5,000+ long-tail tokens beyond Coinbase's keyless live list.

*(Advanced power-user env vars `currency_cache_hours`, `cryptocurrency_cache_hours`, and `timezone` are also respected if manually set in Alfred's workflow environment variables.)*

---

## Data Sources, Attribution & Privacy

- **Fiat exchange rates:** [ExchangeRate-API](https://www.exchangerate-api.com) (`https://open.er-api.com/v6/latest/USD`) — keyless, cached for 12 hours.
- **Cryptocurrency rates:** [Coinbase](https://api.coinbase.com/v2/exchange-rates?currency=USD) — keyless live rates, cached for 1 hour.
- **Keyless fallback:** [@fawazahmed0/currency-api](https://github.com/fawazahmed0/currency-api) (`cdn.jsdelivr.net` / `latest.currency-api.pages.dev`).
- **Optional long-tail crypto:** `pro-api.coinmarketcap.com` (only contacted if you enter a CoinMarketCap API key).
- **Zero telemetry:** No analytics, no tracking, and **non-currency queries (units, percentages, tax/VAT, CSS, time, and non-matching text like `1password`) never touch the network**.

---

## Performance

Measured on Apple Silicon (macOS, Swift release build, 30 consecutive invocations from an unzipped `.alfredworkflow` bundle) comparing direct zero-shell External Script triggers (`type: 8`) vs `/bin/zsh` wrappers (`type: 11`):

| Query | With `zsh` (med / p95) | Zero-shell `type: 8` (med / p95) |
| :--- | ---: | ---: |
| `100 Nm to ftlb` (keywordless unit) | 22.3 ms / 23.5 ms | **15.4 ms / 16.5 ms** |
| `conv 5` (all 180+ units formatted) | 22.7 ms / 23.9 ms | **15.8 ms / 17.1 ms** |
| `1password` (keywordless non-match) | 21.5 ms / 22.2 ms | **14.8 ms / 15.4 ms** |
| `1+1` (pure arithmetic early-out) | 15.7 ms / 16.1 ms | **9.4 ms / 10.5 ms** |

---

## Troubleshooting

- **Duplicate results in Alfred:** Disable *Calculate Anything*, *Unit Converter*, and *Currency Converter* in Alfred Preferences.
- **Rates look stale or offline:** Open Alfred and type `omni` → select **Refresh Exchange Rates Now** (or **Clear Rate Cache**).
- **Gatekeeper warning after downloading from GitHub:** Run `xattr -dr com.apple.quarantine` on the imported workflow folder, or build locally with `./build.sh`.

---

## Building from Source

Requires macOS 12+ and Xcode Command Line Tools (`swift`).

```zsh
# Run all 93 golden checks (no Xcode / XCTest required)
swift run --disable-sandbox goldens

# Regenerate icon.png, 166 flag PNGs, 114 crypto badges, and 5 domain icons
swift scripts/generate_assets.swift

# Build & package dist/OmniConverter.alfredworkflow (ad-hoc signed)
./build.sh --webaddress https://github.com/perry-vha/alfred-omni-converter

# Build universal binary (arm64 + x86_64) signed with a Developer ID
./build.sh --universal --sign-id "Developer ID Application: Your Name (TEAMID)"
```

---

## License & Credits

Released under the [MIT License](LICENSE).

Inspired by [Calculate Anything](https://github.com/biati-digital/alfred-calculate-anything) by Biati Digital, and Alfred's official [Unit Converter](https://github.com/alfredapp/unit-converter-workflow) and [Currency Converter](https://github.com/alfredapp/currency-converter-workflow) workflows by Vítor Galvão.
