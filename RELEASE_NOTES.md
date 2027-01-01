Snappier screens, a black and gold corporate look, and clean Apple-style spacing and controls everywhere.

# easyup! 2.2.0

## What changed

- Faster screens: tab changes are now instant. Removed the drifting background, moving lights, extra blur layers, tab crossfades and springy overshoot. Buttons, rows, toggles and sliders use short, native-feeling feedback under 0.2 seconds.
- New corporate theme: black, gold and warm white replace the rainbow backgrounds. Pick a mood in Settings → Appearance: Onyx (default), Champagne or Platinum. Gold primary buttons, fine hairline borders and a serif easyup! monogram.
- Clearer see-through window: the window now uses a lighter desktop blur so your desktop shows through the glass. The default is 78%. Move the slider from 35% to 100%, or use the Clear, Glass and Solid presets. Text stays readable on dark cards.
- Apple-style layout: a full-height left sidebar with compact navigation rows, one consistent spacing grid across all screens, 8 to 14 point corner radii, flat grouped cards and native system fonts. Removed the Android-style bubble cards, capsule tags, floating side rail and oversized corners.
- New icons: the app icon is now a black rounded square with a gold serif "e!". The menu bar shows a clean template "e!" glyph.
- Editor: the video editor uses the same black, gold and white design, with rounded segments and controls.

## Checks

- `bash scripts/test.sh` passes, including checks for the Onyx default, 78% window opacity, Champagne persistence and the 35% minimum.
- `bash scripts/build_app.sh` builds the app, ZIP and DMG.
- Checked by hand: Downloads, Editor hub, Settings and the editor sheet render with the new design; a 1280×720 sample video opened in the editor from the Editor hub.
