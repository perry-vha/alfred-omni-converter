#!/usr/bin/env python3
"""Generates Alfred 5 & 6 info.plist for Omni Converter using zero-shell External Scripts (type 8)."""

import plistlib
import sys
import uuid
from pathlib import Path

NS = uuid.UUID("a4b8d19e-7c30-4f82-9a1e-112233445566")


def uid(name: str) -> str:
    return str(uuid.uuid5(NS, name)).upper()


def make_script_filter(
    obj_uid: str,
    keyword: str,
    scriptfile: str,
    title: str = "",
    subtext: str = "",
    withspace: bool = False,
    argumenttype: int = 1,
    queuemode: int = 2,
    runningsubtext: str = "",
) -> dict:
    return {
        "config": {
            "alfredfiltersresults": False,
            "alfredfiltersresultsmatchmode": 0,
            "argumenttreatemptyqueryasnil": False,
            "argumenttrimmode": 0,
            "argumenttype": argumenttype,
            "escaping": 0,
            "keyword": keyword,
            "queuedelaycustom": 3,
            "queuedelayimmediatelyinitially": True,
            "queuedelaymode": 0,
            "queuemode": queuemode,
            "runningsubtext": runningsubtext,
            "script": "",
            "scriptargtype": 1,
            "scriptfile": scriptfile,
            "skipuniversalaction": True,
            "subtext": subtext,
            "title": title,
            "type": 8,  # External Script (zero shell spawn)
            "withspace": withspace,
        },
        "type": "alfred.workflow.input.scriptfilter",
        "uid": obj_uid,
        "version": 3,
    }


def build_plist(webaddress: str = "") -> dict:
    objects = []
    connections = {}
    uidata = {}

    json_cfg_uid = uid("json-autopaste")
    clipboard_uid = uid("output-clipboard")
    ua_uid = uid("universal-action")
    hotkey_uid = uid("hotkey")
    ua_sf_uid = uid("sf-universal")
    omni_sf_uid = uid("sf-omni-status")
    omni_action_uid = uid("script-omni-action")
    omni_notif_uid = uid("notif-omni")

    def connect_to_output(src_uid: str):
        connections[src_uid] = [
            {
                "destinationuid": json_cfg_uid,
                "modifiers": 0,
                "modifiersubtext": "",
                "vitoclose": False,
            }
        ]

    # 1. 16 keywordless prefix triggers (0-9, ., -, $, €, £, ¥) -> zero-shell symlinks in triggers/
    prefixes = [
        ("0", "p_0"), ("1", "p_1"), ("2", "p_2"), ("3", "p_3"), ("4", "p_4"),
        ("5", "p_5"), ("6", "p_6"), ("7", "p_7"), ("8", "p_8"), ("9", "p_9"),
        (".", "p_dot"), ("-", "p_minus"),
        ("$", "p_usd"), ("€", "p_eur"), ("£", "p_gbp"), ("¥", "p_jpy"),
    ]
    for idx, (ch, link_name) in enumerate(prefixes):
        u = uid(f"prefix-{ch}")
        objects.append(
            make_script_filter(
                u,
                keyword=ch,
                scriptfile=f"triggers/{link_name}",
                withspace=False,
                argumenttype=1,
            )
        )
        connect_to_output(u)
        col = 0 if idx < 10 else 1
        row = idx if idx < 10 else idx - 10
        uidata[u] = {"xpos": float(60 + col * 180), "ypos": float(40 + row * 110)}

    # 2. Dedicated keyword triggers (conv, cur, time, vat, tax) -> zero-shell symlinks in triggers/
    keyword_modes = [
        ("conv", "{var:conv_keyword}", "triggers/mode_units", "Unit Converter", "Convert units of measurement (e.g. conv 42 km to mi)", "Converting…"),
        ("cur", "{var:cur_keyword}", "triggers/mode_currency", "Currency & Crypto Converter", "Convert fiat & crypto (e.g. cur 100 usd to btc)", "Getting exchange rates…"),
        ("time", "{var:time_keyword}", "triggers/mode_time", "Calculate Time", "Timestamps, relative dates, workdays, countdowns", "Calculating time…"),
        ("vat", "{var:vat_keyword}", "triggers/mode_vat", "Calculate VAT / Tax", "Enter amount (e.g. vat 400 or vat 100 8.875%)", "Calculating VAT / Tax…"),
        ("tax", "{var:tax_keyword}", "triggers/mode_vat", "Calculate Tax / VAT", "Enter amount (e.g. tax 400 or tax 100 8.875%)", "Calculating Tax / VAT…"),
    ]
    for idx, (key_id, kw_var, scriptfile, title, subtext, running) in enumerate(keyword_modes):
        u = uid(f"kw-{key_id}")
        objects.append(
            make_script_filter(
                u,
                keyword=kw_var,
                scriptfile=scriptfile,
                title=title,
                subtext=subtext,
                withspace=True,
                argumenttype=0,
                queuemode=1,
                runningsubtext=running,
            )
        )
        connect_to_output(u)
        uidata[u] = {"xpos": 240.0, "ypos": float(760 + idx * 110)}

    # 3. Universal Action & Hotkey -> Auto Script Filter -> Output
    objects.append({
        "config": {
            "acceptsfiles": False,
            "acceptsmulti": 0,
            "acceptstext": True,
            "acceptsurls": False,
            "name": "Convert / Calculate (Omni)",
        },
        "type": "alfred.workflow.trigger.universalaction",
        "uid": ua_uid,
        "version": 1,
    })
    objects.append({
        "config": {
            "action": 0,
            "argument": 1,
            "focusedappvariable": False,
            "focusedappvariablename": "",
            "leftcursor": False,
            "modsmode": 0,
            "relatedAppsMode": 0,
        },
        "type": "alfred.workflow.trigger.hotkey",
        "uid": hotkey_uid,
        "version": 2,
    })
    objects.append(
        make_script_filter(
            ua_sf_uid,
            keyword="",
            scriptfile="triggers/mode_auto",
            title="Omni Converter",
            subtext="Convert units, currency, crypto, %, tax/VAT, CSS, time",
            withspace=True,
            argumenttype=0,
            queuemode=1,
        )
    )
    connections[ua_uid] = [{"destinationuid": ua_sf_uid, "modifiers": 0, "modifiersubtext": "", "vitoclose": True}]
    connections[hotkey_uid] = [{"destinationuid": ua_sf_uid, "modifiers": 0, "modifiersubtext": "", "vitoclose": False}]
    connect_to_output(ua_sf_uid)
    uidata[ua_uid] = {"xpos": 60.0, "ypos": 1320.0}
    uidata[hotkey_uid] = {"xpos": 60.0, "ypos": 1440.0}
    uidata[ua_sf_uid] = {"xpos": 240.0, "ypos": 1360.0}

    # 4. Output pipeline (JSON utility sets autopaste from `{var:paste}` -> Copy to Clipboard)
    objects.append({
        "config": {
            "json": '{\n  "alfredworkflow": {\n    "arg": "{query}",\n    "config": {\n      "autopaste": "{var:paste}"\n    }\n  }\n}'
        },
        "type": "alfred.workflow.utility.json",
        "uid": json_cfg_uid,
        "version": 1,
    })
    objects.append({
        "config": {
            "autopaste": False,
            "clipboardtext": "{query}",
            "ignoredynamicplaceholders": False,
            "transient": False,
        },
        "type": "alfred.workflow.output.clipboard",
        "uid": clipboard_uid,
        "version": 3,
    })
    connections[json_cfg_uid] = [{"destinationuid": clipboard_uid, "modifiers": 0, "modifiersubtext": "", "vitoclose": False}]
    uidata[json_cfg_uid] = {"xpos": 520.0, "ypos": 500.0}
    uidata[clipboard_uid] = {"xpos": 680.0, "ypos": 485.0}

    # 5. Discoverable `omni` utility menu (zero-shell External Script + zero-shell action)
    objects.append(
        make_script_filter(
            omni_sf_uid,
            keyword="omni",
            scriptfile="triggers/mode_status",
            title="Omni Converter Utility",
            subtext="Rate status, refresh exchange rates, clear cache, alias summary",
            withspace=False,
            argumenttype=1,
            queuemode=1,
        )
    )
    objects.append({
        "config": {
            "concurrently": False,
            "escaping": 0,
            "script": "",
            "scriptargtype": 1,
            "scriptfile": "triggers/mode_omni_action",
            "type": 8,  # External Script (zero shell spawn)
        },
        "type": "alfred.workflow.action.script",
        "uid": omni_action_uid,
        "version": 2,
    })
    objects.append({
        "config": {
            "lastpathcomponent": False,
            "onlyshowifquerypopulated": True,
            "removeextension": False,
            "text": "{query}",
            "title": "Omni Converter",
        },
        "type": "alfred.workflow.output.notification",
        "uid": omni_notif_uid,
        "version": 1,
    })
    connections[omni_sf_uid] = [{"destinationuid": omni_action_uid, "modifiers": 0, "modifiersubtext": "", "vitoclose": False}]
    connections[omni_action_uid] = [{"destinationuid": omni_notif_uid, "modifiers": 0, "modifiersubtext": "", "vitoclose": False}]
    uidata[omni_sf_uid] = {"xpos": 60.0, "ypos": 1580.0}
    uidata[omni_action_uid] = {"xpos": 240.0, "ypos": 1580.0}
    uidata[omni_notif_uid] = {"xpos": 420.0, "ypos": 1580.0}

    # 6. Alfred 5 & 6 Workflow Configuration Panel (22 fields, 3 clean groups: Everyday -> Keywords -> Advanced)
    userconfig = [
        # --- Everyday (11 fields) ---
        {
            "config": {"default": "USD, EUR", "placeholder": "USD, EUR", "required": False, "trim": True},
            "description": "Default target currencies for single-currency queries (e.g. 100 gbp or 1 btc).",
            "label": "Default Currencies",
            "type": "textfield",
            "variable": "base_currencies",
        },
        {
            "config": {"default": "", "placeholder": "e.g. 8.875%", "required": False, "trim": True},
            "description": "Default rate for tax/vat queries and inline 100 + tax (override anytime with e.g. tax 400 20%).",
            "label": "Tax / VAT Rate",
            "type": "textfield",
            "variable": "vat_value",
        },
        {
            "config": {
                "default": "locale",
                "pairs": [
                    ["macOS System Locale", "locale"],
                    ["1,234.56", "comma_dot"],
                    ["1.234,56", "dot_comma"],
                    ["1 234,56", "space_comma"],
                ],
            },
            "description": "Grouping and decimal formatting for displayed results.",
            "label": "Number Format",
            "type": "popupbutton",
            "variable": "number_output_format",
        },
        {
            "config": {"defaultvalue": 3, "markercount": 10, "maxvalue": 9, "minvalue": 0, "onlystoponmarkers": True, "showmarkers": True},
            "description": "Maximum fraction digits for physical unit conversions.",
            "label": "Unit Decimals",
            "type": "slider",
            "variable": "decimal_places",
        },
        {
            "config": {
                "default": "2",
                "pairs": [["Auto", "-1"], ["0", "0"], ["2", "2"], ["3", "3"], ["4", "4"]],
            },
            "description": "",
            "label": "Currency Decimals",
            "type": "popupbutton",
            "variable": "currency_decimals",
        },
        {
            "config": {
                "default": "-1",
                "pairs": [["Auto (up to 8)", "-1"], ["2", "2"], ["4", "4"], ["6", "6"], ["8", "8"]],
            },
            "description": "",
            "label": "Crypto Decimals",
            "type": "popupbutton",
            "variable": "crypto_decimals",
        },
        {
            "config": {"default": True, "required": False, "text": "Include unit when copying"},
            "description": "",
            "label": "Results",
            "type": "checkbox",
            "variable": "copy_include_unit",
        },
        {
            "config": {"default": True, "required": False, "text": "Include thousands separator"},
            "description": "",
            "label": "",
            "type": "checkbox",
            "variable": "thousands_group",
        },
        {
            "config": {"default": False, "required": False, "text": "Use scientific notation"},
            "description": "",
            "label": "",
            "type": "checkbox",
            "variable": "scientific_notation",
        },
        {
            "config": {"default": False, "required": False, "text": "Decompose fractional feet into ′ and ″"},
            "description": "",
            "label": "",
            "type": "checkbox",
            "variable": "split_feet",
        },
        {
            "config": {"default": False, "required": False, "text": "Use binary sizing (1 MB = 1024 KB)"},
            "description": "Unchecked uses IEC decimal sizing (1 MB = 1000 KB, 1 MiB = 1024 KiB).",
            "label": "Data Sizes",
            "type": "checkbox",
            "variable": "datastorage_force_binary",
        },
        # --- Keywords (5 fields) ---
        {
            "config": {"default": "conv", "placeholder": "conv", "required": True, "trim": True},
            "description": "Interactive unit browser & autocomplete (e.g. conv 42 km or conv km to mi).",
            "label": "Units Keyword",
            "type": "textfield",
            "variable": "conv_keyword",
        },
        {
            "config": {"default": "cur", "placeholder": "cur", "required": True, "trim": True},
            "description": "Interactive fiat & crypto browser (e.g. cur 100 usd or cur btc usd).",
            "label": "Currency Keyword",
            "type": "textfield",
            "variable": "cur_keyword",
        },
        {
            "config": {"default": "time", "placeholder": "time", "required": True, "trim": True},
            "description": "Timestamps, relative dates, workdays, and countdowns.",
            "label": "Time Keyword",
            "type": "textfield",
            "variable": "time_keyword",
        },
        {
            "config": {"default": "vat", "placeholder": "vat", "required": True, "trim": True},
            "description": "Interchangeable with Tax Keyword.",
            "label": "VAT Keyword",
            "type": "textfield",
            "variable": "vat_keyword",
        },
        {
            "config": {"default": "tax", "placeholder": "tax", "required": True, "trim": True},
            "description": "Interchangeable with VAT Keyword.",
            "label": "Tax Keyword",
            "type": "textfield",
            "variable": "tax_keyword",
        },
        # --- Advanced (6 fields) ---
        {
            "config": {
                "default": "en",
                "pairs": [["English", "en"], ["Español", "es"], ["Svenska", "sv"]],
            },
            "description": "Primary natural-language lexicon (English always remains active).",
            "label": "Language",
            "type": "popupbutton",
            "variable": "language",
        },
        {
            "config": {
                "default": "auto",
                "pairs": [["Auto-detect", "auto"], ["Dot (23.51)", "dot"], ["Comma (23,51)", "comma"]],
            },
            "description": "Decimal separator expected in your typed queries.",
            "label": "Input Decimal",
            "type": "popupbutton",
            "variable": "decimal_separator",
        },
        {
            "config": {"default": "d MMMM, yyyy, h:mm:ss a", "placeholder": "d MMMM, yyyy, h:mm:ss a", "required": False, "trim": True},
            "description": "Unicode date format(s) separated by | (ISO 8601 and Unix timestamp are always included).",
            "label": "Date Formats",
            "type": "textfield",
            "variable": "date_format",
        },
        {
            "config": {"default": "16px", "placeholder": "16px", "required": False, "trim": True},
            "description": "Root pixel size for CSS px / em / rem / pt conversions.",
            "label": "CSS Base Size",
            "type": "textfield",
            "variable": "pixels_base",
        },
        {
            "config": {"default": "", "required": False, "trim": True, "verticalsize": 3},
            "description": "One per line (# comments ignored): bucks = USD, klick = km, quid = GBP. Check `omni` for load status.",
            "label": "Custom Aliases",
            "type": "textarea",
            "variable": "custom_aliases",
        },
        {
            "config": {"default": "", "placeholder": "Optional — for 5,000+ long-tail coins", "required": False, "trim": True},
            "description": "Optional free CoinMarketCap key. Hundreds of major coins work out of the box via Coinbase with no key.",
            "label": "CoinMarketCap Key",
            "type": "textfield",
            "variable": "apikey_coinmarket",
        },
    ]

    readme = """## Omni Converter (Alfred 5 & 6)

Zero-dependency, zero-shell Swift workflow unifying **Calculate Anything**, **Unit Converter**, and **Currency Converter**.

### Keywordless Natural Language (just start typing!)
- **Fiat & Crypto:** `100 usd to eur`, `$100 to mxn`, `100 us dollars in mexican pesos`, `1 btc to usd`, `100 usd to btc`, `5 btc in eth`, `100 eur`
- **Units & Storage:** `100km to mi`, `200 metros a km`, `-25F to C`, `10 days hr`, `100 Nm to ftlb`, `400MiB to kib`
- **Percentages & Tax:** `120 + 30%`, `15% of 50`, `40 as a % of 50`, `100 + tax`, `100 - vat`
- **CSS / Typography:** `12px`, `12px to em`, `12px in em base 17px`, `2rem to pt`

### Dedicated Keywords
- `conv <query>` — Interactive unit browser (e.g. `conv 1`, `conv km to mi`)
- `cur <query>` — Interactive fiat & crypto browser (e.g. `cur 1`, `cur btc usd`)
- `time <expr>` — Timestamps (`time 1577836800`), relative (`time +3 workdays`), countdowns (`time days until 31 december`)
- `tax` / `vat <amount>` — Tax / VAT breakdown (+tax, tax amount, pre-tax; inline override e.g. `tax 100 8.875%`)
- `omni` — Rate cache status, force refresh, clear cache, and custom alias summary

### Modifiers & Shortcuts
- `↩` Copy formatted result
- `⌘↩` Paste result to frontmost app
- `⌥↩` Copy raw unformatted number
- `⌃↩` Copy single-unit rate
- `⌘L` Large Type breakdown (with data source attribution)

### Data Sources & Privacy
- Fiat rates: [ExchangeRate-API](https://www.exchangerate-api.com) (`open.er-api.com`, keyless)
- Crypto rates: [Coinbase](https://api.coinbase.com) (keyless live) · fallback [fawazahmed0/currency-api](https://github.com/fawazahmed0/currency-api) · optional CoinMarketCap key
- Zero telemetry; non-currency queries never touch the network.

### Migration Note
Disable **Calculate Anything**, **Unit Converter**, and **Currency Converter** in Alfred Preferences to avoid duplicate results.
"""

    return {
        "bundleid": "com.perry.alfred.omniconverter",
        "category": "Tools",
        "connections": connections,
        "createdby": "Perry",
        "description": "Convert units, fiat, crypto, percentages, tax/VAT, CSS, and time — zero dependencies",
        "disabled": False,
        "name": "Omni Converter",
        "objects": objects,
        "readme": readme,
        "uidata": uidata,
        "userconfigurationconfig": userconfig,
        "version": "1.1.0",
        "webaddress": webaddress,
    }


def main():
    out_path = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("dist/OmniConverter.workflow/info.plist")
    webaddress = sys.argv[2] if len(sys.argv) > 2 else ""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    plist = build_plist(webaddress=webaddress)
    with open(out_path, "wb") as f:
        plistlib.dump(plist, f, fmt=plistlib.FMT_XML)
    print(f"Generated {out_path}")


if __name__ == "__main__":
    main()
