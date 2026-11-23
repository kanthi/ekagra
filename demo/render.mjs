// Renders scene.html frame by frame with headless Chrome and encodes an MP4.
// Usage: node render.mjs [out.mp4] [fps] [--stills t1,t2,...]
import { spawn, execFileSync } from 'node:child_process';
import { fileURLToPath, pathToFileURL } from 'node:url';
import path from 'node:path';
import fs from 'node:fs';
import puppeteer from 'puppeteer-core';

const here = path.dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2);
const stillsArg = args.indexOf('--stills');
const stills = stillsArg >= 0 ? args[stillsArg + 1].split(',').map(Number) : null;
const out = (stillsArg === 0 ? null : args[0]) ?? path.join(here, 'ekagra-demo.mp4');
const fps = Number(stillsArg === 1 ? 30 : args[1] ?? 30);

const chrome = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const ffmpeg = execFileSync('python3', ['-c', 'import imageio_ffmpeg; print(imageio_ffmpeg.get_ffmpeg_exe())']).toString().trim();

const browser = await puppeteer.launch({
  executablePath: chrome,
  headless: true,
  args: ['--allow-file-access-from-files', '--hide-scrollbars', '--force-color-profile=srgb'],
});
const page = await browser.newPage();
await page.setViewport({ width: 1920, height: 1080, deviceScaleFactor: 1 });
await page.goto(pathToFileURL(path.join(here, 'scene.html')).href, { waitUntil: 'load' });
await page.evaluate(async () => { await document.fonts.ready; await Promise.all([...document.images].map(i => i.decode())); });

if (stills) {
  const dir = path.join(here, 'stills');
  fs.mkdirSync(dir, { recursive: true });
  for (const t of stills) {
    await page.evaluate(t => window.render(t), t);
    await page.screenshot({ path: path.join(dir, `t${String(t).replace('.', '_')}.jpg`), type: 'jpeg', quality: 85 });
  }
  await browser.close();
  console.log('stills in', dir);
  process.exit(0);
}

const duration = await page.evaluate(() => window.DURATION);
const frames = Math.round(duration * fps);
const enc = spawn(ffmpeg, [
  '-y', '-f', 'image2pipe', '-framerate', String(fps), '-c:v', 'mjpeg', '-i', '-',
  '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-preset', 'slow', '-crf', '18', '-movflags', '+faststart', out,
], { stdio: ['pipe', 'inherit', 'inherit'] });

for (let f = 0; f < frames; f++) {
  await page.evaluate(t => window.render(t), f / fps);
  const buf = await page.screenshot({ type: 'jpeg', quality: 92 });
  if (!enc.stdin.write(buf)) await new Promise(r => enc.stdin.once('drain', r));
  if (f % fps === 0) process.stdout.write(`\r${Math.round((f / frames) * 100)}%`);
}
enc.stdin.end();
await new Promise(r => enc.on('close', r));
await browser.close();
console.log(`\nwrote ${out} (${frames} frames at ${fps} fps)`);
