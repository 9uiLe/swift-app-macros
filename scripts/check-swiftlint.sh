#!/usr/bin/env bash
# Fail if a Swift file declares a top-level free function.
# See .swiftlint.yml and AGENTS.md.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="0.65.1"
URL="https://github.com/realm/SwiftLint/releases/download/${VERSION}/swiftlint_linux_amd64.zip"
EXPECTED="caeed6f4a679c35539ffaf124f6c4ab4a8416917f7d8796279dc52b74026059d"

if [[ -n "${SWIFTLINT:-}" && -x "${SWIFTLINT}" ]]; then
  BIN="$SWIFTLINT"
elif [[ -n "${SWIFTLINT_DIR:-}" && -x "${SWIFTLINT_DIR}/swiftlint-static" ]]; then
  BIN="${SWIFTLINT_DIR}/swiftlint-static"
else
  DEST="${SWIFTLINT_DIR:-$(mktemp -d)}"
  mkdir -p "$DEST"
  ARCHIVE="$(mktemp)"
  curl -fsSL -o "$ARCHIVE" -L "$URL"
  echo "$EXPECTED  $ARCHIVE" | sha256sum -c
  python3 - "$ARCHIVE" "$DEST" << 'PY'
import sys
import zipfile
zipfile.ZipFile(sys.argv[1]).extract("swiftlint-static", sys.argv[2])
PY
  chmod +x "$DEST/swiftlint-static"
  BIN="$DEST/swiftlint-static"
fi

cd "$ROOT"
"$BIN" lint --strict
