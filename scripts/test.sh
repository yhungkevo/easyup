#!/bin/bash
# Builds and runs the standalone logic checks in Tests/EasyUpChecks.
# Works with Command Line Tools only (no Xcode, no XCTest).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

SDK_FLAGS=()
SDK_ROOT="/Library/Developer/CommandLineTools/SDKs"
if [ ! -d /Applications/Xcode.app ]; then
  SDK26="$(ls -d "$SDK_ROOT"/MacOSX26*.sdk 2>/dev/null | sort -V | tail -1 || true)"
  if [ -n "$SDK26" ]; then
    echo "Using SDK: $SDK26"
    SDK_FLAGS+=(-sdk "$SDK26")
  fi
fi

BIN="$ROOT/.build/easyup-checks"
mkdir -p "$ROOT/.build"

echo "==> Building checks"
swiftc -parse-as-library ${SDK_FLAGS[@]+"${SDK_FLAGS[@]}"} -o "$BIN" \
  Sources/EasyUp/Models/DownloadItem.swift \
  Sources/EasyUp/Services/AppSettings.swift \
  Sources/EasyUp/Services/ClipboardWatcher.swift \
  Sources/EasyUp/Services/DownloadManager.swift \
  Sources/EasyUp/Services/FFmpegRunner.swift \
  Sources/EasyUp/Services/LocalImporter.swift \
  Sources/EasyUp/Services/MediaInfo.swift \
  Sources/EasyUp/Services/ToolLocator.swift \
  Sources/EasyUp/Services/URLParser.swift \
  Sources/EasyUp/Services/UpdateService.swift \
  Sources/EasyUp/Services/VideoEdits.swift \
  Sources/EasyUp/Support/Formatting.swift \
  Tests/EasyUpChecks/CheckRunner.swift

echo "==> Running checks"
"$BIN"
