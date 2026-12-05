import Foundation

public struct CurrencyMeta {
    public let code: String
    public let name: String
    public let isCrypto: Bool
}

public enum CurrencyData {
    /// Popular fiat currencies bubbled to the top in interactive `cur` browsing
    public static let popularFiat: [String] = [
        "USD", "EUR", "GBP", "JPY", "CAD", "AUD", "CHF", "NZD", "HKD", "MXN", "CNY", "INR"
    ]

    /// Popular crypto currencies bubbled to the top in interactive `cur` browsing
    public static let popularCrypto: [String] = [
        "BTC", "ETH", "SOL", "USDT", "USDC", "XRP", "BNB", "ADA", "DOGE", "LTC", "LINK", "AVAX"
    ]

    /// Complete fiat currency table matching open.er-api.com/v6/latest/USD
    public static let fiatNames: [String: String] = [
        "AED": "United Arab Emirates Dirham",
        "AFN": "Afghan Afghani",
        "ALL": "Albanian Lek",
        "AMD": "Armenian Dram",
        "ANG": "Netherlands Antillian Guilder",
        "AOA": "Angolan Kwanza",
        "ARS": "Argentine Peso",
        "AUD": "Australian Dollar",
        "AWG": "Aruban Florin",
        "AZN": "Azerbaijani Manat",
        "BAM": "Bosnia and Herzegovina Mark",
        "BBD": "Barbados Dollar",
        "BDT": "Bangladeshi Taka",
        "BGN": "Bulgarian Lev",
        "BHD": "Bahraini Dinar",
        "BIF": "Burundian Franc",
        "BMD": "Bermudian Dollar",
        "BND": "Brunei Dollar",
        "BOB": "Bolivian Boliviano",
        "BRL": "Brazilian Real",
        "BSD": "Bahamian Dollar",
        "BTN": "Bhutanese Ngultrum",
        "BWP": "Botswana Pula",
        "BYN": "Belarusian Rouble",
        "BZD": "Belize Dollar",
        "CAD": "Canadian Dollar",
        "CDF": "Congolese Franc",
        "CHF": "Swiss Franc",
        "CLF": "Chilean Unidad de Fomento",
        "CLP": "Chilean Peso",
        "CNH": "Chinese Renminbi",
        "CNY": "Chinese Renminbi",
        "COP": "Colombian Peso",
        "CRC": "Costa Rican Colon",
        "CUP": "Cuban Peso",
        "CVE": "Cape Verdean Escudo",
        "CZK": "Czech Koruna",
        "DJF": "Djiboutian Franc",
        "DKK": "Danish Krone",
        "DOP": "Dominican Peso",
        "DZD": "Algerian Dinar",
        "EGP": "Egyptian Pound",
        "ERN": "Eritrean Nakfa",
        "ETB": "Ethiopian Birr",
        "EUR": "Euro",
        "FJD": "Fiji Dollar",
        "FKP": "Falkland Islands Pound",
        "FOK": "Faroese Króna",
        "GBP": "United Kingdom Pound",
        "GEL": "Georgian Lari",
        "GGP": "Guernsey Pound",
        "GHS": "Ghanaian Cedi",
        "GIP": "Gibraltar Pound",
        "GMD": "Gambian Dalasi",
        "GNF": "Guinean Franc",
        "GTQ": "Guatemalan Quetzal",
        "GYD": "Guyanese Dollar",
        "HKD": "Hong Kong Dollar",
        "HNL": "Honduran Lempira",
        "HRK": "Croatian Kuna",
        "HTG": "Haitian Gourde",
        "HUF": "Hungarian Forint",
        "IDR": "Indonesian Rupiah",
        "ILS": "Israeli New Shekel",
        "IMP": "Manx Pound",
        "INR": "Indian Rupee",
        "IQD": "Iraqi Dinar",
        "IRR": "Iranian Rial",
        "ISK": "Icelandic Króna",
        "JEP": "Jersey Pound",
        "JMD": "Jamaican Dollar",
        "JOD": "Jordanian Dinar",
        "JPY": "Japanese Yen",
        "KES": "Kenyan Shilling",
        "KGS": "Kyrgyzstani Som",
        "KHR": "Cambodian Riel",
        "KID": "Kiribati Dollar",
        "KMF": "Comorian Franc",
        "KRW": "South Korean Won",
        "KWD": "Kuwaiti Dinar",
        "KYD": "Cayman Islands Dollar",
        "KZT": "Kazakhstani Tenge",
        "LAK": "Lao Kip",
        "LBP": "Lebanese Pound",
        "LKR": "Sri Lanka Rupee",
        "LRD": "Liberian Dollar",
        "LSL": "Lesotho Loti",
        "LYD": "Libyan Dinar",
        "MAD": "Moroccan Dirham",
        "MDL": "Moldovan Leu",
        "MGA": "Malagasy Ariary",
        "MKD": "Macedonian Denar",
        "MMK": "Burmese Kyat",
        "MNT": "Mongolian Tögrög",
        "MOP": "Macanese Pataca",
        "MRU": "Mauritanian Ouguiya",
        "MUR": "Mauritian Rupee",
        "MVR": "Maldivian Rufiyaa",
        "MWK": "Malawian Kwacha",
        "MXN": "Mexican Peso",
        "MYR": "Malaysian Ringgit",
        "MZN": "Mozambican Metical",
        "NAD": "Namibian Dollar",
        "NGN": "Nigerian Naira",
        "NIO": "Nicaraguan Córdoba",
        "NOK": "Norwegian Krone",
        "NPR": "Nepalese Rupee",
        "NZD": "New Zealand Dollar",
        "OMR": "Omani Rial",
        "PAB": "Panamanian Balboa",
        "PEN": "Peruvian Sol",
        "PGK": "Papua New Guinean Kina",
        "PHP": "Philippine Peso",
        "PKR": "Pakistani Rupee",
        "PLN": "Polish Złoty",
        "PYG": "Paraguayan Guaraní",
        "QAR": "Qatari Riyal",
        "RON": "Romanian Leu",
        "RSD": "Serbian Dinar",
        "RUB": "Russian Rouble",
        "RWF": "Rwandan Franc",
        "SAR": "Saudi Riyal",
        "SBD": "Solomon Islands Dollar",
        "SCR": "Seychellois Rupee",
        "SDG": "Sudanese Pound",
        "SEK": "Swedish Krona",
        "SGD": "Singapore Dollar",
        "SHP": "Saint Helena Pound",
        "SLE": "Sierra Leonean Leone",
        "SLL": "Sierra Leonean Leone",
        "SOS": "Somali Shilling",
        "SRD": "Surinamese Dollar",
        "SSP": "South Sudanese Pound",
        "STN": "São Tomé and Príncipe Dobra",
        "SYP": "Syrian Pound",
        "SZL": "Eswatini Lilangeni",
        "THB": "Thai Baht",
        "TJS": "Tajikistani Somoni",
        "TMT": "Turkmenistan Manat",
        "TND": "Tunisian Dinar",
        "TOP": "Tongan Paʻanga",
        "TRY": "Turkish Lira",
        "TTD": "Trinidad and Tobago Dollar",
        "TVD": "Tuvaluan Dollar",
        "TWD": "New Taiwan Dollar",
        "TZS": "Tanzanian Shilling",
        "UAH": "Ukrainian Hryvnia",
        "UGX": "Ugandan Shilling",
        "USD": "United States Dollar",
        "UYU": "Uruguayan Peso",
        "UZS": "Uzbekistani So'm",
        "VES": "Venezuelan Bolívar Soberano",
        "VND": "Vietnamese Đồng",
        "VUV": "Vanuatu Vatu",
        "WST": "Samoan Tālā",
        "XAF": "Central African Franc",
        "XCD": "East Caribbean Dollar",
        "XCG": "Caribbean Guilder",
        "XDR": "Special Drawing Rights",
        "XOF": "West African Franc",
        "XPF": "CFP Franc",
        "YER": "Yemeni Rial",
        "ZAR": "South African Rand",
        "ZMW": "Zambian Kwacha",
        "ZWG": "Zimbabwean ZiG",
        "ZWL": "Zimbabwean Dollar"
    ]

    /// Curated crypto list permitted in keywordless mode (prevents obscure tickers from hijacking physical units).
    /// Explicit `cur` mode allows any ticker present in the live crypto rate snapshot (including CMC 5,000+ coins).
    public static let curatedCryptoNames: [String: String] = [
        "BTC": "Bitcoin",
        "ETH": "Ethereum",
        "USDT": "Tether",
        "USDC": "USD Coin",
        "BNB": "BNB",
        "SOL": "Solana",
        "XRP": "XRP",
        "ADA": "Cardano",
        "DOGE": "Dogecoin",
        "TRX": "TRON",
        "TON": "Toncoin",
        "AVAX": "Avalanche",
        "SHIB": "Shiba Inu",
        "DOT": "Polkadot",
        "LINK": "Chainlink",
        "BCH": "Bitcoin Cash",
        "LTC": "Litecoin",
        "NEAR": "NEAR Protocol",
        "MATIC": "Polygon",
        "POL": "Polygon",
        "UNI": "Uniswap",
        "ICP": "Internet Computer",
        "APT": "Aptos",
        "DAI": "Dai",
        "ETC": "Ethereum Classic",
        "XLM": "Stellar",
        "HBAR": "Hedera",
        "ATOM": "Cosmos",
        "XMR": "Monero",
        "FIL": "Filecoin",
        "ARB": "Arbitrum",
        "OP": "Optimism",
        "SUI": "Sui",
        "VET": "VeChain",
        "MKR": "Maker",
        "AAVE": "Aave",
        "ALGO": "Algorand",
        "GRT": "The Graph",
        "INJ": "Injective",
        "RENDER": "Render",
        "RNDR": "Render",
        "STX": "Stacks",
        "IMX": "Immutable",
        "FTM": "Fantom",
        "RUNE": "THORChain",
        "PEPE": "Pepe",
        "WIF": "dogwifhat",
        "BONK": "Bonk",
        "FLOKI": "FLOKI",
        "SEI": "Sei",
        "TIA": "Celestia",
        "JUP": "Jupiter",
        "PYTH": "Pyth Network",
        "LDO": "Lido DAO",
        "CRV": "Curve DAO",
        "SNX": "Synthetix",
        "COMP": "Compound",
        "SUSHI": "SushiSwap",
        "YFI": "yearn.finance",
        "BAT": "Basic Attention Token",
        "ZRX": "0x Protocol",
        "ENJ": "Enjin Coin",
        "MANA": "Decentraland",
        "SAND": "The Sandbox",
        "AXS": "Axie Infinity",
        "CHZ": "Chiliz",
        "FLOW": "Flow",
        "EGLD": "MultiversX",
        "XTZ": "Tezos",
        "EOS": "EOS",
        "NEO": "Neo",
        "KAVA": "Kava",
        "ZIL": "Zilliqa",
        "IOTA": "IOTA",
        "ZEC": "Zcash",
        "DASH": "Dash",
        "BTT": "BitTorrent",
        "CAKE": "PancakeSwap",
        "QNT": "Quant",
        "FET": "Fetch.ai",
        "AGIX": "SingularityNET",
        "OCEAN": "Ocean Protocol",
        "AR": "Arweave",
        "AKT": "Akash Network",
        "HNT": "Helium",
        "KAS": "Kaspa",
        "CRO": "Cronos",
        "OKB": "OKB",
        "KCS": "KuCoin Token",
        "BGB": "Bitget Token",
        "WBTC": "Wrapped Bitcoin",
        "WETH": "Wrapped Ether",
        "STETH": "Lido Staked Ether",
        "CBETH": "Coinbase Wrapped Staked ETH",
        "ENS": "Ethereum Name Service",
        "BLUR": "Blur",
        "APE": "ApeCoin",
        "GMT": "STEPN",
        "DYDX": "dYdX",
        "GMX": "GMX",
        "PENDLE": "Pendle",
        "ENA": "Ethena",
        "ONDO": "Ondo",
        "WLD": "Worldcoin",
        "STRK": "Starknet",
        "ZK": "ZKsync",
        "EIGEN": "EigenLayer",
        "TAO": "Bittensor",
        "NOT": "Notcoin",
        "BOME": "BOOK OF MEME",
        "PENGU": "Pudgy Penguins",
        "TRUMP": "Official Trump",
        "HYPE": "Hyperliquid"
    ]

    /// Explicit allow-list of curated crypto tickers that intentionally collide with a physical unit/word.
    /// These are disambiguated by target-domain compatibility (`10 ton to usd` vs `10 ton to kg`).
    public static let collisionAllowList: Set<String> = [
        "TON", "GAS", "BAR", "MIN", "ONE", "IN", "OP", "AR", "FTM"
    ]

    /// Precomputed O(1) lookup from lowercased curated crypto name -> ticker.
    public static let curatedCryptoByLowerName: [String: String] = {
        var map: [String: String] = [:]
        for (code, name) in curatedCryptoNames {
            map[name.lowercased()] = code
        }
        return map
    }()

    /// Build/test-time validation ensuring no un-allowlisted curated crypto ticker collides with
    /// a unit symbol, stop word, fiat code, or CSS unit.
    public static func validateCuratedCryptoCollisions(lexicon: Lexicon) -> [String] {
        var errors: [String] = []
        let unitSymbolsLower = Set(UnitRegistry.shared.allUnits.map { $0.symbol.lowercased() })
        let cssUnits: Set<String> = ["px", "em", "rem", "pt"]
        let fiatLower = Set(fiatNames.keys.map { $0.lowercased() })

        for ticker in curatedCryptoNames.keys {
            if collisionAllowList.contains(ticker) { continue }
            let low = ticker.lowercased()
            if fiatLower.contains(low) {
                errors.append("Curated crypto \(ticker) collides with fiat ISO code")
            }
            if unitSymbolsLower.contains(low) {
                errors.append("Curated crypto \(ticker) collides with unit symbol")
            }
            if lexicon.stopWords.contains(low) {
                errors.append("Curated crypto \(ticker) collides with stop word")
            }
            if cssUnits.contains(low) {
                errors.append("Curated crypto \(ticker) collides with CSS unit")
            }
        }
        return errors.sorted()
    }
}
