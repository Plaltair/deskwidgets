#!/usr/bin/env python3
"""Rebuilds the Localizable.xcstrings catalogs from the L("…") calls in the sources.

    python3 Tools/update-strings.py          # rewrite the catalogs
    python3 Tools/update-strings.py --check  # only report; exit 1 when a catalog is out of date

Every module that shows text to the user has one catalog next to its code:
WidgetCore and WidgetUI (Swift package resources) and the app in deskwidgets/.
The key is the English text. Translations already in a catalog (other languages) are kept.
"""
import glob, json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODULES = {
    "Sources/WidgetCore": "Sources/WidgetCore/Resources/Localizable.xcstrings",
    "Sources/WidgetUI": "Sources/WidgetUI/Resources/Localizable.xcstrings",
    "deskwidgets": "deskwidgets/Localizable.xcstrings",
}
CALL = re.compile(r'(?<![A-Za-z0-9_.])L\("((?:[^"\\]|\\.)*)"')
ESCAPES = {"n": "\n", "t": "\t", "r": "\r", '"': '"', "\\": "\\", "0": "\0", "'": "'"}


def unescape(text):
    out, i = [], 0
    while i < len(text):
        c = text[i]
        if c == "\\" and i + 1 < len(text):
            n = text[i + 1]
            if n == "u" and text[i + 2:i + 3] == "{":
                end = text.index("}", i)
                out.append(chr(int(text[i + 3:end], 16))); i = end + 1; continue
            out.append(ESCAPES.get(n, n)); i += 2; continue
        out.append(c); i += 1
    return "".join(out)


def keys_in(folder):
    found = set()
    for path in glob.glob(os.path.join(ROOT, folder, "**/*.swift"), recursive=True):
        with open(path, encoding="utf-8") as f:
            for match in CALL.finditer(f.read()):
                found.add(unescape(match.group(1)))
    return found


def symbol(key):
    """What Xcode names the generated symbol of a key: letters and digits only, case ignored here."""
    return re.sub(r"[^A-Za-z0-9]", "", key).lower()


def collisions(keys):
    seen, clashes = {}, []
    for key in sorted(keys):
        # A key with a placeholder becomes a function that takes it, so it only clashes with its own kind.
        other = seen.setdefault(("%" in key, symbol(key)), key)
        if other != key:
            clashes.append((other, key))
    return clashes


def build(catalog_path, keys):
    full = os.path.join(ROOT, catalog_path)
    old = {}
    if os.path.exists(full):
        with open(full, encoding="utf-8") as f:
            old = json.load(f).get("strings", {})
    strings = {}
    for key in sorted(keys):
        entry = old.get(key, {})
        entry.setdefault("extractionState", "manual")
        entry.setdefault("localizations", {}).setdefault(
            "en", {"stringUnit": {"state": "translated", "value": key}})
        strings[key] = entry
    return old, {"sourceLanguage": "en", "strings": strings, "version": "1.0"}


def main():
    check = "--check" in sys.argv
    stale = False
    for folder, catalog in MODULES.items():
        keys = keys_in(folder)
        for a, b in collisions(keys):
            stale = True
            print(f"{catalog}: '{a}' and '{b}' would make the same symbol in Xcode: reword one of them")
        old, new = build(catalog, keys)
        missing, unused = sorted(keys - set(old)), sorted(set(old) - keys)
        if missing or unused:
            stale = True
            print(f"{catalog}: {len(missing)} new, {len(unused)} no longer used")
            for key in missing: print(f"   + {key}")
            for key in unused: print(f"   - {key}")
        if not check:
            with open(os.path.join(ROOT, catalog), "w", encoding="utf-8") as f:
                json.dump(new, f, indent=2, ensure_ascii=False, sort_keys=True)
                f.write("\n")
    if check and stale:
        print("Run: python3 Tools/update-strings.py")
        sys.exit(1)


main()
