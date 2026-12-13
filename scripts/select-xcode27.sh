#!/usr/bin/env bash
# GitHub macOS runner. Keine Beta für TestFlight auswählen.
set -euo pipefail
developer=$(python3 - <<'PY'
from pathlib import Path
import re
versions = {}
for path in Path('/Applications').glob('Xcode_27*.app'):
    match = re.fullmatch(r'Xcode_(27(?:\.\d+)*)\.app', path.name)
    if match:
        versions[tuple(map(int, match[1].split('.')))] = path
if not versions:
    raise SystemExit('Auf diesem Runner fehlt eine stabile Xcode-27-Installation.')
print(versions[max(versions)] / 'Contents/Developer')
PY
)
export DEVELOPER_DIR="$developer"
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version | grep -E '^27[.]'
echo "DEVELOPER_DIR=$developer" >> "$GITHUB_ENV"
