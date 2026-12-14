#!/usr/bin/env bash
# Check Specs/EqualityGate.tla with TLC.
# The model is the update gate: a body runs again only when the compared
# projection changes. See docs/specs-ja.md.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
URL="https://github.com/tlaplus/tlaplus/releases/download/v1.7.4/tla2tools.jar"
EXPECTED="936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88"

if [[ -n "${TLA2TOOLS_JAR:-}" ]]; then
  JAR="$TLA2TOOLS_JAR"
else
  JAR="$(mktemp)"
  rm -f "$JAR"
fi
if [[ ! -s "$JAR" ]]; then
  mkdir -p "$(dirname "$JAR")"
  curl -fsSL -o "$JAR" -L "$URL"
fi

echo "$EXPECTED  $JAR" | sha256sum -c

META="$(mktemp -d)"
java -XX:+UseParallelGC -cp "$JAR" tlc2.TLC \
  -workers 1 \
  -nowarning \
  -metadir "$META" \
  -config "$ROOT/Specs/EqualityGate.cfg" \
  "$ROOT/Specs/EqualityGate.tla"
