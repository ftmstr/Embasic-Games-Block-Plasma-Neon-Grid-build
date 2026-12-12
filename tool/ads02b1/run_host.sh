#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
P=android/app/src/main/kotlin/com/embasicgames/block_plasma_neon_grid/ads
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
kotlinc "$P/LedgerEnvelope.kt" "$P/ClockSegment.kt" tool/ads02b1/HostChecks.kt -include-runtime -d "$TMP/qa.jar"
java -cp "$TMP/qa.jar" com.embasicgames.block_plasma_neon_grid.ads.HostChecks
python3 tool/ads02b1/sqlite_model_test.py
