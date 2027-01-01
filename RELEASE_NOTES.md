# easyup! 2.0.2

## What changed

- Download queue: raising the parallel download limit now starts the waiting downloads.
- Download queue: Cancel during auto-fix now stops the fix and starts the next item.
- Stability: checking tool versions no longer waits on a full pipe before the tool exits.
- Updates: download progress updates fewer times per second, temporary update files are removed after a failed install, and old leftover update files are cleaned on start.
- Battery: background work runs at lower priority, clipboard checks and editor preview refreshes run less often, and the editor preview pauses when easyup! is not the front app.
- Tests: added queue and logic checks. Run them with `bash scripts/test.sh`.

## Checks

- `bash scripts/test.sh` passes.
- `bash scripts/build_app.sh` builds the app, ZIP and DMG.
