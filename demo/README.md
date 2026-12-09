# Ekagra demo video (`0.2.0`)

`ekagra-demo.mp4` is a 16-second 1080p promo built directly from the latest screenshots in `../docs/screenshots/` and the Dark Obsidian Liquid Glass icon in `../apple/Resources/AppIcon-1024.png`. The animated GIF embedded in the root README (`../docs/screenshots/ekagra-demo.gif`) is generated from this render.

The sequence:
1. Dark Obsidian Liquid Glass icon & `Ekagra 0.2.0` title card.
2. Focus Panel (Light & Dark) with Aura Dot Matrix numerals, Halo Circle, and the M2 7-dot hexagonal menu-bar icon strip.
3. 10-second Heads-Up card and the Direction B1 Crystal Glass full-screen break.
4. 1A Precision OLED Dot-Matrix History (Week & Month dot constellation) and Settings.
5. Outro card (`On your Mac · Folder sync · No account`).

## Re-rendering

First regenerate the latest off-screen screenshots from the Swift package:

```bash
cd ../apple && EKAGRA_README_SHOTS_DIR=../docs/screenshots swift test --filter ReadmeScreenshotsTests
```

Then render the 1080p MP4 (and optional storyboard stills):

```bash
cd ../demo
npm install
python3 -m pip install --user imageio-ffmpeg pillow
node render.mjs ekagra-demo.mp4 30
node render.mjs --stills 1.2,4.4,8.0,11.8
```

To regenerate the README animated GIF from `ekagra-demo.mp4`:

```bash
FFMPEG="$(python3 -c 'import imageio_ffmpeg; print(imageio_ffmpeg.get_ffmpeg_exe())')"
"$FFMPEG" -y -i ekagra-demo.mp4 -vf "fps=10,scale=760:-1:flags=lanczos,split[s0][s1];[s0]palettegen=max_colors=96[p];[s1][p]paletteuse=dither=bayer:bayer_scale=3" ../docs/screenshots/ekagra-demo.gif
```
