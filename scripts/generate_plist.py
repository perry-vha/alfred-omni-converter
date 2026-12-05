#!/usr/bin/env python3
"""Generates Alfred 5 info.plist for Omni Converter with zero drift across all 17 prefix triggers."""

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
    script: str,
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
            "escaping": 102,
            "keyword": keyword,
            "queuedelaycustom": 3,
            "queuedelayimmediatelyinitially": True,
            "queuedelaymode": 0,
            "queuemode": queuemode,
            "runningsubtext": runningsubtext,
            "script": script,
            "scriptargtype": 1,
            "scriptfile": "",
            "skipuniversalaction": True,
            "subtext": subtext,
            "title": title,
            "type": 11,  # /bin/zsh
            "withspace": withspace,
        },
        "type": "alfred.workflow.input.scriptfilter",
        "uid": obj_uid,
        "version": 3,
    }


def build_plist() -> dict:
    objects = []
    connections = {}
    uidata = {}

    json_cfg_uid = uid("json-autopaste")
    clipboard_uid = uid("output-clipboard")
    ua_uid = uid("universal-action")
    hotkey_uid = uid("hotkey")
    ua_sf_uid = uid("sf-universal")
    clear_kw_uid = uid("kw-clear")
    clear_script_uid = uid("script-clear")
    clear_notif_uid = uid("notif-clear")

    def connect_to_output(src_uid: str):
        connections[src_uid] = [
            {
                "destinationuid": json_cfg_uid,
                "modifiers": 0,
                "modifiersubtext": "",
                "vitoclose": False,
            }
        ]

    # 1. 17 keywordless prefix triggers (0-9, ., -, $, €, £, ¥)
    prefixes = [
        "0", "1", "2", "3", "4", "5", "6", "7", "8", "9",
        ".", "-", "$", "€", "£", "¥",
    ]
    for idx, ch in enumerate(prefixes):
        u = uid(f"prefix-{ch}")
        # Single-quote the prefix safely for zsh
        safe_prefix = ch.replace("'", "'\\''")
        script = f'./alfred-omni --mode auto --prefix \'{safe_prefix}\' "$1"'
        objects.append(make_script_filter(u, keyword=ch, script=script, withspace=False, argumenttype=1))
        connect_to_output(u)
        col = 0 if idx < 10 else 1
        row = idx if idx < 10 else idx - 10
        uidata[u] = {"xpos": float(60 + col * 180), "ypos": float(40 + row * 110)}

    # 2. Dedicated keyword triggers (conv, cur, time, vat, tax)
    keyword_modes = [
        ("conv", "{var:conv_keyword}", "units", "Unit Converter", "Convert units of measurement (e.g. conv 42 km to mi)", "Converting…"),
        ("cur", "{var:cur_keyword}", "currency", "Currency & Crypto Converter", "Convert fiat & crypto (e.g. cur 100 usd to btc)", "Getting exchange rates…"),
        ("time", "{var:time_keyword}", "time", "Calculate Time", "Timestamps, relative dates, workdays, countdowns", "Calculating time…"),
        ("vat", "{var:vat_keyword}", "vat", "Calculate VAT / Tax", "Enter amount (e.g. vat 400 or vat 100 8.875%)", "Calculating VAT / Tax…"),
        ("tax", "{var:tax_keyword}", "vat", "Calculate Tax / VAT", "Enter amount (e.g. tax 400 or tax 100 8.875%)", "Calculating Tax / VAT…"),
    ]
    for idx, (key_id, kw_var, mode, title, subtext, running) in enumerate(keyword_modes):
        u = uid(f"kw-{key_id}")
        script = f'./alfred-omni --mode {mode} "$1"'
        objects.append(
            make_script_filter(
                u,
                keyword=kw_var,
                script=script,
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
            script='./alfred-omni --mode auto "$1"',
            title="Omni Converter",
            subtext="Convert units, currency, crypto, %, VAT, CSS, time",
            withspace=True,
            argumenttype=0,
            queuemode=1,
        )
    )
    connections[ua_uid] = [{"destinationuid": ua_sf_uid, "modifiers": 0, "modifiersubtext": "", "vitoclose": True}]
    connections[hotkey_uid] = [{"destinationuid": ua_sf_uid, "modifiers": 0, "modifiersubtext": "", "vitoclose": False}]
    connect_to_output(ua_sf_uid)
    uidata[ua_uid] = {"xpos": 60.0, "ypos": 1200.0}
    uidata[hotkey_uid] = {"xpos": 60.0, "ypos": 1320.0}
    uidata[ua_sf_uid] = {"xpos": 240.0, "ypos": 1240.0}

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

    # 5. Clear Cache utility (`_calc_clear`)
    objects.append({
        "config": {
            "argumenttype": 2,
            "keyword": "_calc_clear",
            "subtext": "Clear cached fiat and cryptocurrency exchange rates",
            "text": "Omni Converter: Clear Rate Cache",
            "withspace": False,
        },
        "type": "alfred.workflow.input.keyword",
        "uid": clear_kw_uid,
        "version": 1,
    })
    objects.append({
        "config": {
            "concurrently": False,
            "escaping": 102,
            "script": "./alfred-omni --clear-cache",
            "scriptargtype": 1,
            "scriptfile": "",
            "type": 11,
        },
        "type": "alfred.workflow.action.script",
        "uid": clear_script_uid,
        "version": 2,
    })
    objects.append({
        "config": {
            "lastpathcomponent": False,
            "onlyshowifquerypopulated": False,
            "removeextension": False,
            "text": "{query}",
            "title": "Omni Converter",
        },
        "type": "alfred.workflow.output.notification",
        "uid": clear_notif_uid,
        "version": 1,
    })
    connections[clear_kw_uid] = [{"destinationuid": clear_script_uid, "modifiers": 0, "modifiersubtext": "", "vitoclose": False}]
    connections[clear_script_uid] = [{"destinationuid": clear_notif_uid, "modifiers": 0, "modifiersubtext": "", "vitoclose": False}]
    uidata[clear_kw_uid] = {"xpos": 60.0, "ypos": 1460.0}
    uidata[clear_script_uid] = {"xpos": 240.0, "ypos": 1460.0}
    uidata[clear_notif_uid] = {"xpos": 420.0, "ypos": 1460.0}

    # 6. Alfred 5 Workflow Configuration Panel
    userconfig = [
        {
            "config": {"default": "conv", "placeholder": "conv", "required": False, "trim": True},
            "description": "Keyword for interactive unit browsing (e.g. conv 42 km).",
            "label": "Units Keyword",
            "type": "textfield",
            "variable": "conv_keyword",
        },
        {
            "config": {"default": "cur", "placeholder": "cur", "required": False, "trim": True},
            "description": "Keyword for interactive fiat & crypto browsing (e.g. cur 100 usd).",
            "label": "Currency Keyword",
            "type": "textfield",
            "variable": "cur_keyword",
        },
        {
            "config": {"default": "time", "placeholder": "time", "required": False, "trim": True},
            "description": "Keyword for timestamps, relative dates, workdays, and countdowns.",
            "label": "Time Keyword",
            "type": "textfield",
            "variable": "time_keyword",
        },
        {
            "config": {"default": "vat", "placeholder": "vat", "required": False, "trim": True},
            "description": "Keyword for VAT / Sales Tax calculations (interchangeable with Tax Keyword).",
            "label": "VAT Keyword",
            "type": "textfield",
            "variable": "vat_keyword",
        },
        {
            "config": {"default": "tax", "placeholder": "tax", "required": False, "trim": True},
            "description": "Alternate keyword for Tax / VAT calculations (interchangeable with VAT Keyword).",
            "label": "Tax Keyword",
            "type": "textfield",
            "variable": "tax_keyword",
        },
        {
            "config": {
                "default": "en",
                "pairs": [["English", "en"], ["Español", "es"], ["Svenska", "sv"]],
            },
            "description": "Primary natural-language lexicon (English always remains active as fallback).",
            "label": "Language",
            "type": "popupbutton",
            "variable": "language",
        },
        {
            "config": {"default": "USD, EUR", "placeholder": "USD, EUR", "required": False, "trim": True},
            "description": "Comma-separated target currencies for single-currency queries (e.g. 100 gbp or 1 btc).",
            "label": "Base Currencies",
            "type": "textfield",
            "variable": "base_currencies",
        },
        {
            "config": {"default": True, "required": False, "text": "Include unit when copying"},
            "description": "",
            "label": "Unit Output",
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
            "config": {"default": False, "required": False, "text": "Data Storage Binary Mode (1 MB = 1024 KB)"},
            "description": "When unchecked, follows IEC standard (1 MB = 1000 KB, 1 MiB = 1024 KiB).",
            "label": "",
            "type": "checkbox",
            "variable": "datastorage_force_binary",
        },
        {
            "config": {"defaultvalue": 3, "markercount": 10, "maxvalue": 9, "minvalue": 0, "onlystoponmarkers": True, "showmarkers": True},
            "description": "Maximum fraction digits for physical unit conversions.",
            "label": "Unit Decimals",
            "type": "slider",
            "variable": "decimal_places",
        },
        {
            "config": {"default": "2", "placeholder": "2", "required": False, "trim": True},
            "description": "Decimal places for fiat conversions (-1 for dynamic precision).",
            "label": "Currency Decimals",
            "type": "textfield",
            "variable": "currency_decimals",
        },
        {
            "config": {"default": "-1", "placeholder": "-1", "required": False, "trim": True},
            "description": "Decimal places for crypto conversions (-1 for dynamic precision up to 8 digits).",
            "label": "Crypto Decimals",
            "type": "textfield",
            "variable": "crypto_decimals",
        },
        {
            "config": {
                "default": "auto",
                "pairs": [["Auto-detect", "auto"], ["Dot (23.51)", "dot"], ["Comma (23,51)", "comma"]],
            },
            "description": "Decimal separator used in your input queries.",
            "label": "Input Decimal",
            "type": "popupbutton",
            "variable": "decimal_separator",
        },
        {
            "config": {
                "default": "comma_dot",
                "pairs": [["1,234.56", "comma_dot"], ["1.234,56", "dot_comma"], ["1 234,56", "space_comma"], ["macOS System Locale", "locale"]],
            },
            "description": "Number formatting style for output results.",
            "label": "Output Format",
            "type": "popupbutton",
            "variable": "number_output_format",
        },
        {
            "config": {"default": "16%", "placeholder": "16%", "required": False, "trim": True},
            "description": "Default VAT percentage (override inline with e.g. vat 400 20%).",
            "label": "VAT Percentage",
            "type": "textfield",
            "variable": "vat_value",
        },
        {
            "config": {"default": "16px", "placeholder": "16px", "required": False, "trim": True},
            "description": "Root pixel size for CSS px/em/rem/pt conversions.",
            "label": "CSS Base Pixels",
            "type": "textfield",
            "variable": "pixels_base",
        },
        {
            "config": {"default": "", "placeholder": "System Local (e.g. America/New_York)", "required": False, "trim": True},
            "description": "Leave blank to use your Mac's current timezone automatically.",
            "label": "Timezone",
            "type": "textfield",
            "variable": "timezone",
        },
        {
            "config": {"default": "d MMMM, yyyy, h:mm:ss a", "placeholder": "d MMMM, yyyy, h:mm:ss a | yyyy-MM-dd HH:mm", "required": False, "trim": True},
            "description": "Unicode date format(s) separated by | (pipe).",
            "label": "Date Format(s)",
            "type": "textfield",
            "variable": "date_format",
        },
        {
            "config": {"default": "12", "placeholder": "12", "required": False, "trim": True},
            "description": "Hours to cache fiat exchange rates (open.er-api.com, no key needed).",
            "label": "Fiat Cache (Hours)",
            "type": "textfield",
            "variable": "currency_cache_hours",
        },
        {
            "config": {"default": "1", "placeholder": "1", "required": False, "trim": True},
            "description": "Hours to cache live crypto rates (Coinbase API, no key needed).",
            "label": "Crypto Cache (Hours)",
            "type": "textfield",
            "variable": "cryptocurrency_cache_hours",
        },
        {
            "config": {"default": "", "placeholder": "Optional (for 5,000+ long-tail coins)", "required": False, "trim": True},
            "description": "Optional free CoinMarketCap API key. Hundreds of major coins work out of the box without any key.",
            "label": "CoinMarketCap Key",
            "type": "textfield",
            "variable": "apikey_coinmarket",
        },
    ]

    readme = """## Omni Converter (Drop-in Replacement for Calculate Anything)

Zero-dependency Swift workflow combining **Calculate Anything**, **Unit Converter**, and **Currency Converter**.

### Keywordless Natural Language (just start typing!)
- **Fiat & Crypto:** `100 usd to eur`, `$100 to mxn`, `100 us dollars in mexican pesos`, `1 btc to usd`, `100 usd to btc`, `5 btc in eth`, `100 eur`
- **Units & Storage:** `100km to mi`, `200 metros a km`, `-25F to C`, `10 days hr`, `100 Nm to ftlb`, `400MiB to kib`
- **Percentages:** `120 + 30%`, `120 - 30%`, `15% of 50`, `40 as a % of 50`
- **CSS / Typography:** `12px`, `12px to em`, `12px in em base 17px`, `2rem to pt`

### Dedicated Keywords
- `conv <number>` — Interactive unit browser & autocomplete
- `cur <number>` — Interactive fiat + crypto browser & autocomplete
- `time <expr>` — Timestamps (`time 1577836800`), relative (`time +3 workdays`), countdowns (`time days until 31 december`)
- `vat <amount>` — VAT breakdown (+VAT, VAT amount, reverse VAT)
- `_calc_clear` — Clear cached exchange rates

### Action Modifiers
- `↩` Copy formatted result
- `⌘↩` Paste result to frontmost app
- `⌥↩` Copy raw unformatted number
- `⌃↩` Copy single-unit rate

### Migration Note
Disable **Calculate Anything**, **Unit Converter**, and **Currency Converter** in Alfred Preferences to avoid duplicate results.
"""

    return {
        "bundleid": "com.perry.alfred.omniconverter",
        "category": "Tools",
        "connections": connections,
        "createdby": "Perry",
        "description": "Convert units, fiat, crypto, percentages, VAT, CSS, and time — zero dependencies",
        "disabled": False,
        "name": "Omni Converter",
        "objects": objects,
        "readme": readme,
        "uidata": uidata,
        "userconfigurationconfig": userconfig,
        "version": "1.0.0",
        "webaddress": "",
    }


def main():
    out_path = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("dist/OmniConverter.workflow/info.plist")
    out_path.parent.mkdir(parents=True, exist_ok=True)
    plist = build_plist()
    with open(out_path, "wb") as f:
        plistlib.dump(plist, f, fmt=plistlib.FMT_XML)
    print(f"Generated {out_path}")


if __name__ == "__main__":
    main()
