#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

SKIP_GOLDENS=0
CLEAN_GOLDENS=0
for arg in "$@"; do
  case "$arg" in
    --skip-goldens)
      SKIP_GOLDENS=1
      ;;
    --clean-goldens)
      CLEAN_GOLDENS=1
      ;;
    -h|--help)
      cat <<'USAGE'
Usage: bash scripts/verify_local_ci.sh [--skip-goldens] [--clean-goldens]

Runs the local offline verification gates matching .github/workflows/android-debug.yml:
  1. Verifies Flutter/Dart toolchain, gradlew +x bit, and required project files
  2. Runs flutter pub get and asserts pubspec.lock + android/ are not mutated by pub get
  3. Runs flutter analyze
  4. Runs flutter test --reporter expanded
  5. Runs flutter test --update-goldens --reporter expanded tool/capture_gameplay_test.dart
     and verifies 4 PNG frames (unless --skip-goldens)
  6. Builds build/app/outputs/flutter-apk/app-debug.apk and prints its SHA-256 checksum

Options:
  --skip-goldens   Skip tool/capture_gameplay_test.dart golden rendering
  --clean-goldens  Remove generated untracked tool/goldens/*.png after 4-PNG verification
USAGE
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

for tool in flutter dart; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "ERROR: Required command '$tool' not found in PATH." >&2
    exit 1
  fi
done

for required_file in   android/gradlew   android/gradle/wrapper/gradle-wrapper.jar   android/app/src/main/AndroidManifest.xml   android/app/build.gradle.kts   pubspec.yaml   pubspec.lock; do
  if [[ ! -f "$required_file" ]]; then
    echo "ERROR: Missing required file: $required_file" >&2
    exit 1
  fi
done

if [[ ! -x android/gradlew ]]; then
  echo "ERROR: android/gradlew is not executable (run: chmod +x android/gradlew)." >&2
  exit 1
fi

IS_GIT_WORKTREE=0
if command -v git >/dev/null 2>&1 && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  IS_GIT_WORKTREE=1
fi

echo "==> Capturing SDK versions"
flutter --version
dart --version

BEFORE_ANDROID_STATUS=""
if [[ "$IS_GIT_WORKTREE" -eq 1 ]]; then
  BEFORE_ANDROID_STATUS="$(git status --porcelain -- android 2>/dev/null || true)"
fi

echo "==> Resolving locked dependencies (never modifies pubspec.lock or android/)"
flutter pub get

if [[ "$IS_GIT_WORKTREE" -eq 1 ]]; then
  git diff --exit-code -- pubspec.lock
  AFTER_ANDROID_STATUS="$(git status --porcelain -- android 2>/dev/null || true)"
  if [[ "$BEFORE_ANDROID_STATUS" != "$AFTER_ANDROID_STATUS" ]]; then
    echo "ERROR: flutter pub get unexpectedly altered android/ files." >&2
    git diff -- android || true
    exit 1
  fi
  if [[ -z "$BEFORE_ANDROID_STATUS" ]]; then
    git diff --exit-code -- android
  else
    echo "NOTE: Uncommitted android/ edits detected prior to run; skipping clean-tree android diff check until committed."
  fi
else
  echo "NOTE: Not inside a Git repository; skipping git diff pubspec.lock/android checks."
fi

echo "==> Running static analyzer"
flutter analyze

echo "==> Running full automated unit & widget test suite"
flutter test --reporter expanded

if [[ "$SKIP_GOLDENS" -eq 0 ]]; then
  echo "==> Capturing Flutter renderer golden frames (4 PNGs)"
  flutter test --update-goldens --reporter expanded tool/capture_gameplay_test.dart
  GOLDEN_COUNT="$(find tool/goldens -maxdepth 1 -name '*.png' -type f | wc -l | tr -d ' ')"
  if [[ "$GOLDEN_COUNT" -ne 4 ]]; then
    echo "ERROR: Expected 4 PNG golden frames in tool/goldens, found $GOLDEN_COUNT." >&2
    exit 1
  fi
  echo "PASS: Verified $GOLDEN_COUNT golden PNG frames in tool/goldens/."
  if [[ "$CLEAN_GOLDENS" -eq 1 ]]; then
    rm -f tool/goldens/*.png
    rmdir tool/goldens 2>/dev/null || true
    echo "NOTE: Cleaned generated tool/goldens/*.png (--clean-goldens)."
  else
    echo "NOTE: Generated untracked tool/goldens/*.png frames remain on disk (pass --clean-goldens to remove)."
  fi
fi

echo "==> Building Android debug APK"
flutter build apk --debug

APK_PATH="build/app/outputs/flutter-apk/app-debug.apk"
if [[ ! -f "$APK_PATH" ]]; then
  echo "ERROR: Expected APK not found at $APK_PATH" >&2
  exit 1
fi

echo "==> Debug APK SHA-256"
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum "$APK_PATH"
elif command -v shasum >/dev/null 2>&1; then
  shasum -a 256 "$APK_PATH"
else
  echo "WARNING: Neither sha256sum nor shasum is installed; skipping checksum print." >&2
fi

echo "PASS: Local offline CI verification complete."
