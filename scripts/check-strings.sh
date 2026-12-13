#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# check-strings.sh — every Localizable.strings must define the same keys as the
# English file, and each translation must keep the format specifiers (%@, %d,
# %.0f) of its key. A key missing from a language silently falls back to
# English; a changed specifier can crash String(format:).
#
# Run by CI, and worth running after adding any String(localized:).

python3 - <<'PY'
import re, pathlib, sys
root = pathlib.Path("Sources/PerformanceApp/Resources")
pair = re.compile(r'^"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)";', re.M)
# Argument specifiers only: a literal %% may legitimately appear or not (e.g. "%ld percent" -> "%ld%%").
spec = lambda s: sorted(re.findall(r'%(?:\d\$)?[-.\d]*(?:l|ll)?[@dfs]', s.replace('%%', '')))
def load(lang):
    return dict(pair.findall((root / f"{lang}.lproj" / "Localizable.strings").read_text(encoding="utf-8")))
english = load("en")
problems = []
for lang in ["de", "es", "fr", "ja", "nl", "zh-Hans"]:
    table = load(lang)
    for key in english.keys() - table.keys():
        problems.append(f"{lang}: missing key {key!r}")
    for key in table.keys() - english.keys():
        problems.append(f"{lang}: key not in English {key!r}")
    for key, value in table.items():
        if key in english and spec(key) != spec(value):
            problems.append(f"{lang}: format specifiers differ for {key!r}")
if problems:
    print("\n".join(problems)); sys.exit(1)
print(f"OK: {len(english)} keys in all 7 languages")
PY
