#!/usr/bin/env bash
# Compile one script test against a Debug macOS build of the app and run it.
# usage: [DERIVED_DATA=path] scripts/run_integration_test.sh <TestName> [test arguments]
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST="$1"
shift
DERIVED="${DERIVED_DATA:-$ROOT/build/LocalPackages}"
PRODUCTS="$DERIVED/Build/Products/Debug"
APP="$PRODUCTS/MorphoVuLab.app/Contents"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

MAPS=()
for map in "$DERIVED"/Build/Intermediates.noindex/GeneratedModuleMaps/*.modulemap; do
  MAPS+=(-Xcc "-fmodule-map-file=$map")
done
# C targets that ship their own module map instead of a generated one.
while IFS= read -r map; do
  MAPS+=(-Xcc "-fmodule-map-file=$map")
done < <(find "$DERIVED/SourcePackages/checkouts" -path '*/Sources/*/module.modulemap' -not -path '*/CBORCoding/*')

swiftc -parse-as-library -swift-version 5 -cxx-interoperability-mode=default \
  -module-cache-path "$OUT/cache" -target "$(uname -m)-apple-macos26.4" \
  -I "$PRODUCTS" -F "$PRODUCTS" -F "$PRODUCTS/PackageFrameworks" "${MAPS[@]}" \
  "$ROOT/scripts/$TEST.swift" "$APP/MacOS/MorphoVuLab.debug.dylib" \
  -Xlinker -rpath -Xlinker "$APP/MacOS" -Xlinker -rpath -Xlinker "$APP/Frameworks" \
  -Xlinker -rpath -Xlinker "$PRODUCTS/PackageFrameworks" \
  -o "$OUT/$TEST"
"$OUT/$TEST" "$@"
