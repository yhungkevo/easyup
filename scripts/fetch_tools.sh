#!/bin/bash
# Downloads the pinned yt-dlp, ffmpeg and ffprobe binaries into vendor/.
# Run this before scripts/build_app.sh (local builds and GitHub Actions do).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
mkdir -p vendor/media

YTDLP_VERSION="${YTDLP_VERSION:-2026.12.12}"
YTDLP_URL="${YTDLP_URL:-https://github.com/yt-dlp/yt-dlp/releases/download/$YTDLP_VERSION/yt-dlp_macos}"
FFMPEG_URL="${FFMPEG_URL:-https://ffmpeg.martin-riedl.de/download/macos/arm64/1795207104_9.1/ffmpeg.zip}"
FFPROBE_URL="${FFPROBE_URL:-https://ffmpeg.martin-riedl.de/download/macos/arm64/1795207104_9.1/ffprobe.zip}"
FORCE="${FORCE:-0}"

fetch_file() {
  local url="$1" dest="$2"
  if [ -s "$dest" ] && [ "$FORCE" != "1" ]; then
    echo "have $dest"
    return
  fi
  echo "fetch $url"
  curl -fL --retry 3 --retry-delay 2 -o "$dest.part" "$url"
  mv "$dest.part" "$dest"
}

fetch_file "$YTDLP_URL" vendor/yt-dlp_macos
chmod +x vendor/yt-dlp_macos

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

for tool in ffmpeg ffprobe; do
  if [ -x "vendor/media/$tool" ] && [ "$FORCE" != "1" ]; then
    echo "have vendor/media/$tool"
    continue
  fi
  if [ "$tool" = "ffmpeg" ]; then URL="$FFMPEG_URL"; else URL="$FFPROBE_URL"; fi
  echo "fetch $URL"
  curl -fL --retry 3 --retry-delay 2 -o "$TMP/$tool.zip" "$URL"
  mkdir -p "$TMP/$tool"
  unzip -o -q "$TMP/$tool.zip" -d "$TMP/$tool"
  BIN="$(find "$TMP/$tool" -type f -name "$tool" | head -1)"
  if [ -z "$BIN" ]; then
    echo "error: $tool was not found in the downloaded archive" >&2
    exit 1
  fi
  cp "$BIN" "vendor/media/$tool"
  chmod +x "vendor/media/$tool"
done

echo "Tools are ready in vendor/."
