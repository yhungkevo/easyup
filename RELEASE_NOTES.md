A new glass design, an adjustable see-through window, and an Editor that takes any video file.

# easyup! 2.1.0

## What changed

- New glass design: a floating glass side rail, a new header, layered glass cards, and springy, reactive buttons, toggles, tabs and cards.
- Translucent window: the window blurs your desktop behind the glass. In Settings → Appearance, set the window background from 30% to 100%, pick the Clear, Glass or Solid preset, and choose a color mood: Aurora, Ember or Graphite. A live preview shows the result.
- New Editor hub: click Editor in the side rail, drop in any video file, or choose one. easyup! reads it, auto-remuxes it to a compatible MP4 when Auto-fix videos is on, and opens the editor when it is ready. No download is needed first.
- Drop anywhere: drop video files anywhere in the window to open them in the Editor. Drop a link anywhere to send it to Downloads.
- Menu bar: easyup! now has a menu bar icon with quick actions. Open the app, download the link on the clipboard, edit a video, show the downloads folder, or check for updates.
- New Navigate menu and shortcuts: ⌘1 Downloads, ⌘2 Editor, ⌘3 Settings, and ⌘O Edit a Video.
- New buttons and controls react to hover and press with a soft glow and spring motion. Motion is reduced when macOS Reduce Motion is on.

## Checks

- `bash scripts/test.sh` passes, with new checks for the appearance settings and video file detection.
- `bash scripts/build_app.sh` builds the app, ZIP and DMG.
- Checked by hand: the new screens render, the see-through slider and color moods change the window live, and a dropped MKV was remuxed to MP4 and opened in the editor.
