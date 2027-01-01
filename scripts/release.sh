#!/bin/bash
# Starts a release: sets VERSION, commits the working tree, creates tag v<version>
# and pushes both to origin. GitHub Actions then builds and publishes the release
# that the in-app updater sees, using RELEASE_NOTES.md as the release notes.
#
# Usage: scripts/release.sh <major.minor.patch> ["commit message"]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

VERSION="${1:-}"
MESSAGE="${2:-easyup! $VERSION}"
if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "usage: scripts/release.sh <major.minor.patch> [\"commit message\"]" >&2
  exit 1
fi
if ! git remote get-url origin >/dev/null 2>&1; then
  echo "error: no 'origin' remote. Add it first, for example:" >&2
  echo "  git remote add origin git@github.com:<your-name>/easyup.git" >&2
  exit 1
fi
if ! git config user.name >/dev/null 2>&1 || ! git config user.email >/dev/null 2>&1; then
  echo "error: git user.name or user.email is not set." >&2
  exit 1
fi
if [ ! -s RELEASE_NOTES.md ]; then
  echo "error: RELEASE_NOTES.md is missing or empty. Write the update notes first." >&2
  exit 1
fi

echo "$VERSION" > VERSION
if [ -n "$(git status --porcelain)" ]; then
  git add -A
  git commit -m "$MESSAGE"
fi
git tag -a "v$VERSION" -m "easyup! $VERSION"
git push origin HEAD
git push origin "v$VERSION"
echo "Tag v$VERSION pushed. GitHub Actions is building the release now."
