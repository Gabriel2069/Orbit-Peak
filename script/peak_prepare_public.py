"""Prepare the public, user-mode Peak build. No private settings or credentials."""
from pathlib import Path
import re
import plistlib

root = Path(__file__).resolve().parents[1]
app = root / "Sapphire"
# Isolate conventional app-owned directory names, identifiers and URL routing.
# Do not modify Apple identifiers or upstream binary filenames.
for p in app.rglob("*.swift"):
    text = p.read_text(encoding="utf-8")
    result = text.replace('appendingPathComponent("Sapphire",', 'appendingPathComponent("Orbit Peak",')
    result = result.replace('appendingPathComponent("Sapphire")', 'appendingPathComponent("Orbit Peak")')
    result = result.replace("Library/Application Support/Sapphire", "Library/Application Support/Orbit Peak")
    result = result.replace('"com.cshariq.sapphire"', '"io.github.gabriel2069.orbitpeak"')
    result = result.replace('"com.shariq.sapphire"', '"io.github.gabriel2069.orbitpeak"')
    result = result.replace('"group.com.cshariq.sapphire"', '"group.io.github.gabriel2069.orbitpeak"')
    result = result.replace('"com.cshariq.sapphire.settings-backup"', '"io.github.gabriel2069.orbitpeak.settings-backup"')
    if result != text:
        p.write_text(result, encoding="utf-8")
# Retain the file extension for manual settings import, but do not register
# Sapphire's URL scheme, global file handlers, or Continuity services.
info = app / "App" / "Info.plist"
with info.open("rb") as f:
    data = plistlib.load(f)
for key in ("CFBundleDocumentTypes", "CFBundleURLTypes", "NSServices", "NSBonjourServices", "NSSystemExtensionPointIdentifier"):
    data.pop(key, None)
for entry in data.get("UTExportedTypeDeclarations", []):
    entry["UTTypeIdentifier"] = entry["UTTypeIdentifier"].replace("com.cshariq.sapphire.", "io.github.gabriel2069.orbitpeak.")
data["CFBundleDisplayName"] = "Orbit Peak"
data["FIREBASE_ANALYTICS_COLLECTION_ENABLED"] = False
data["FirebaseCrashlyticsCollectionEnabled"] = False
data["firebase_performance_collection_enabled"] = False
with info.open("wb") as f:
    plistlib.dump(data, f, sort_keys=False)

# Keep localization keys stable for callers and old backups; replace display
# values only, including the source-language fallback. Never rename licenses.
import json
def brand(value):
    return re.sub(r"\bSapphire\b", "Orbit Peak", value)
def rename_units(node):
    if isinstance(node, dict):
        if isinstance(node.get("value"), str):
            node["value"] = brand(node["value"])
        for v in node.values():
            rename_units(v)
    elif isinstance(node, list):
        for v in node:
            rename_units(v)
for catalog in (app / "Localizable.xcstrings", app / "App" / "InfoPlist.xcstrings"):
    data = json.loads(catalog.read_text(encoding="utf-8"))
    for key, entry in data.get("strings", {}).items():
        if not isinstance(entry, dict):
            continue
        localizations = entry.setdefault("localizations", {})
        if "Sapphire" in key and not key.startswith(("com.", "http")):
            # Source-language key may otherwise be used verbatim.
            if "en" not in localizations:
                localizations["en"] = {"stringUnit": {"state": "translated", "value": brand(key)}}
        rename_units(localizations)
    catalog.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
# Non-localized menus and plain application-name strings require an explicit
# rename; preserve identifiers, source-credit notices and serialized backup keys.
for p in (app / "App").rglob("*.swift"):
    original = p.read_text(encoding="utf-8")
    changed = original.replace('String(localized: "Quit Sapphire")', 'String(localized: "Quit Orbit Peak")')
    changed = changed.replace('accessibilityDescription: "Sapphire Launchpad"', 'accessibilityDescription: "Orbit Peak Launchpad"')
    if changed != original:
        p.write_text(changed, encoding="utf-8")
