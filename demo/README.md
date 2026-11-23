# Ekagra demo video

`ekagra-demo.mp4` is a 24-second 1080p promo built from real screenshots of the app running in the tart VM. The sequence:

1. The logo.
2. The panel on a Mac display, then a zoom into it, with the right-click menu.
3. The 10-second heads-up, then the full-screen break.
4. A rail of all six themes.
5. Settings, Look and Shortcuts.
6. The logo again.

- `scene.html` is the whole timeline: `window.render(t)` draws the frame at time `t` (in seconds).
- `render.mjs` steps through it in headless Chrome and pipes the frames into ffmpeg (from the `imageio-ffmpeg` Python package).
- `prepare-assets.py` crops the VM screenshots into `assets/`.

```bash
npm install
python3 -m pip install --user imageio-ffmpeg pillow
node render.mjs ekagra-demo.mp4 30             # full video
node render.mjs --stills 1.6,6.5,11,15,19.5    # storyboard frames into stills/
```

**Fresh screenshots.** Take them in the VM (never on the host), then re-crop:

```bash
../apple/scripts/tart/themes.sh                     # every theme, light and dark
../apple/build/vm-tools/keys-test.sh                # Settings + Shortcuts tab (local script)
python3 prepare-assets.py ../apple/build/vm-tools/shots/themes-<time> ../apple/build/vm-tools/shots/keys-<time>
```

The Shortcuts tab crop (`apple-shortcuts.png`) is taken by clicking the Shortcuts tab in the Apple Glass Settings window after `keys-test.sh`.
