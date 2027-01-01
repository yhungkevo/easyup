# easyup!

A native macOS video downloader and quick editor for links from YouTube, Instagram, TikTok, X and any other site that yt-dlp supports. It saves compatible MP4 files, fixes videos that would not play well automatically, and lets you trim, crop, change the aspect ratio and more after the download.

Built with Swift and SwiftUI (no Electron, no web view). Downloads run through a bundled copy of yt-dlp, with bundled static ffmpeg and ffprobe.

## Features

- **Copy & Download switch** — when on, copying a video link starts the download right away. Turning the switch on never downloads whatever is already on the clipboard, and only new copies trigger a download.
- **Auto-fix (auto remux)** — after each download, ffprobe checks the file. If the MP4 already plays everywhere, nothing happens. If only the container is wrong, the file is remuxed to MP4 without quality loss. If the codecs are not widely supported (for example VP9/Opus, or 10-bit HDR), it is converted to H.264/AAC 8-bit MP4. HDR is tone mapped to SDR when needed. The original is moved to the Trash after a successful fix; when the fix fails, the original file is kept and the row says so. Turn this off in Settings → Video.
- **Edit button on finished downloads** — opens a video editor sheet with a preview player and:
  - **Trim** — drag the handles on the timeline; preview plays only the trimmed part.
  - **Crop** — left, right, top and bottom crop sliders with a live shade in the preview.
  - **Aspect ratio** — Original, 9:16, 1:1, 4:5, 16:9 with Crop, Blur pad or Black pad.
  - **Watermark removal** — removes a fixed logo or text box in a chosen corner (width, height, margin). The preview shows the box. Best for static logos; moving watermarks cannot be removed cleanly.
  - **Audio** — volume from -20 to +20 dB, or Normalize loudness (-14 LUFS) for speech and vlogs.
  - **HDR** — convert HDR10/HLG to SDR BT.709 with tone mapping (shown when the source is HDR).
  - **Export** — writes `<name> (edited).mp4` next to the source. The original is not changed. Export uses H.264/AAC with `faststart` and processes in the background with a progress bar and Cancel.
- **Auto updater** — checks GitHub Releases for a newer version at launch and every day at 12:00 AM and 12:00 PM local time. When an update is ready, a banner appears under the top bar with Install / Later buttons. Settings → Updates has a Check for updates button, an automatic check switch, an automatic install switch (off by default), the repository field and the last check time. An update downloads the release `.zip`, checks the bundle id and version, replaces the app bundle through a detached helper, and reopens easyup!.
- **Queue** — up to 4 downloads at once, with progress, speed, time left, cancel, retry and reveal in Finder.
- **Settings page** — quality cap (Best / 1080p / 720p), auto-fix videos, embed thumbnail, embed metadata, save `.info.json`, playlists, concurrency, file name template, tool paths, cookies (Safari, Chrome, Firefox, Brave, Edge or `cookies.txt`), tool check, and Updates.
- **Clean tool discovery** — bundled yt-dlp, ffmpeg and ffprobe are used first, then Homebrew and standard paths. Custom paths can be set for yt-dlp and ffmpeg; ffprobe is found next to ffmpeg.

## Requirements

- macOS 14 or newer (Apple Silicon build).
- No separate ffmpeg install is needed: static ffmpeg and ffprobe are inside the app bundle.
- For YouTube, yt-dlp uses a JavaScript runtime if one is installed. Node at `/usr/local/bin/node` or `/opt/homebrew/bin/node` is enough.

## Build

```bash
bash scripts/fetch_tools.sh        # downloads yt-dlp, ffmpeg and ffprobe into vendor/
python3 scripts/make_icon.py       # only needed if assets/AppIcon.icns is missing
bash scripts/build_app.sh
```

Outputs (the version comes from the `VERSION` file):

- `dist/easyup!.app`
- `dist/easyup-<version>.zip` — used by the in-app updater
- `dist/easyup-<version>.dmg` — drag to Applications

The app is **ad-hoc signed**, not notarized. macOS may warn on first open on another Mac: right-click the app and choose Open. Local builds run normally.

Build note: when only Command Line Tools are installed (no Xcode), the default SDK has no SwiftUI macro plugin. The build script uses the bundled `MacOSX 26.x` SDK in that case.

## Tests

```bash
bash scripts/test.sh
```

Builds and runs the logic checks in `Tests/EasyUpChecks` with `swiftc`. They need no Xcode and no XCTest. The checks cover the download queue (parallel limit, duplicate links, raising the limit, cancel, failure handling) and core logic (version comparison, link parsing, file name template checks, video geometry). The queue checks use a small fake yt-dlp script, so they need no network.

## Updates through GitHub

The app reads the latest release from `https://api.github.com/repos/<owner>/<repo>/releases/latest` and expects two assets on the release: `easyup-<version>.zip` and `easyup-<version>.dmg`.

The default repository is `yhungkevo/easyup`. To use a different one, set it in the build:
`EASYUP_GITHUB_OWNER=<your-name> EASYUP_GITHUB_REPO=<repo> bash scripts/build_app.sh`
You can also type `owner/repo` in Settings → Updates at any time.

The app checks releases without a sign-in, so the repository must stay public for the updater to work. A private repository gives "No releases were found" in the app.

To publish an update, write the change list in `RELEASE_NOTES.md`, then run `bash scripts/release.sh 2.0.2 "Short summary"`. This updates `VERSION`, commits, creates tag `v2.0.2` and pushes. The workflow in `.github/workflows/release.yml` downloads the tools, builds the app, ZIP and DMG, and creates the GitHub Release with those files. The release page uses `RELEASE_NOTES.md` as its notes, and the in-app update banner shows the first line of those notes. The installed app finds the new release at its next check (or with Check for updates) and installs it in place.

Publish every major change as a new version with `RELEASE_NOTES.md`, so the GitHub release page has a clear list of what changed.

In-app updates need the app to run from a writable folder (usually `/Applications`) and not from a translocated download. If the app cannot replace itself, it says why and offers the release page instead.

## Project layout

```
Sources/EasyUp/
  EasyUpApp.swift                App entry, AppModel, menus
  Models/DownloadItem.swift      Queue row model and site styles
  Services/
    AppSettings.swift            UserDefaults-backed preferences
    DownloadManager.swift        yt-dlp process runner, queue, auto-fix step
    FFmpegRunner.swift           ffmpeg/ffprobe process runner with progress
    MediaInfo.swift              ffprobe parsing, auto-fix planning and remux/transcode
    VideoEdits.swift             Editor model, crop/aspect geometry, ffmpeg export plan
    UpdateService.swift          GitHub release check, schedule, download and install
    ClipboardWatcher.swift       Pasteboard watcher for Copy & Download
    URLParser.swift              Link extraction and validation
    ToolLocator.swift            Tool discovery and version probe
  Support/Formatting.swift       Byte, speed and time formatting
  Views/                         SwiftUI glass UI (no business logic)
scripts/
  build_app.sh                   Build, bundle, sign, ZIP and DMG
  fetch_tools.sh                 Downloads pinned yt-dlp, ffmpeg and ffprobe
  release.sh                     Version bump, commit, tag and push
  make_icon.py                   Draws the app icon
.github/workflows/release.yml    Builds and publishes a GitHub Release on v* tags
```

## Security notes

- yt-dlp, ffmpeg and ffprobe run with an argument array through `Process`. No shell is used for media commands, no string interpolation into commands. The only shell script is the small update swap helper written to the temporary folder.
- Links must be `http` or `https` with a host. Other schemes are rejected.
- File name templates are validated (no `/`, no leading `-`, must contain `%(ext)s`) before use.
- The update installer accepts only a zip whose app has the same bundle id and the version of the release it came from.
- The app is not sandboxed, so the folder you pick is written directly. It does not request Accessibility, Automation or Screen Recording permissions.
- Cookies stay on your Mac. yt-dlp reads them only when you select a browser or a cookies file.

## License

The code is proprietary. Copyright (c) 2026 yhungkevo. All rights reserved. You may view it on GitHub. You may not copy, modify or redistribute it without written permission. See `LICENSE`.

## Limits and next steps

- Instagram often needs cookies (Settings → Cookies) for logged-in or private content.
- DRM-protected streaming services (Netflix, Disney+, Spotify and similar) are not supported. The app tells you when yt-dlp cannot open a link.
- Watermark removal works on fixed logos or text areas, not on moving watermarks.
- TikTok and YouTube Shorts uploading are not built yet. The planned path is a separate `UploadService` per platform, called from a new tab, with credentials stored in the macOS Keychain.
