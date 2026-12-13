/**
 * Render assets/app-icon.svg to the PNGs the PWA manifest, Safari and the
 * iOS app use. Needs Playwright's Chromium (no other image tooling).
 *
 *   node scripts/render-app-icons.mjs
 *   (or NODE_PATH="$(npm root -g)" node scripts/render-app-icons.mjs
 *    when Playwright is installed globally)
 */
import { mkdir, readFile } from "node:fs/promises";
import { existsSync } from "node:fs";
import path from "node:path";
import { createRequire } from "node:module";

// CommonJS require honors NODE_PATH, so a global Playwright works too.
const { chromium } = createRequire(import.meta.url)("playwright");

const root = path.resolve(import.meta.dirname, "..");
const svg = await readFile(path.join(root, "assets/app-icon.svg"), "utf8");

const targets = [
  ["public/icons/icon-192.png", 192],
  ["public/icons/icon-512.png", 512],
  ["public/icons/maskable-512.png", 512],
  ["src/app/apple-icon.png", 180],
];
const iosIcon = "ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png";
if (existsSync(path.join(root, path.dirname(iosIcon)))) targets.push([iosIcon, 1024]);

// Launch screen: the mark, small and centered on the backdrop (scaleAspectFill).
const splashDir = "ios/App/App/Assets.xcassets/Splash.imageset";
const splashes = existsSync(path.join(root, splashDir))
  ? ["splash-2732x2732.png", "splash-2732x2732-1.png", "splash-2732x2732-2.png"].map(
      (name) => [`${splashDir}/${name}`, 2732, 420],
    )
  : [];

const browser = await chromium.launch();
const page = await browser.newPage({ deviceScaleFactor: 1 });
for (const [out, size, markSize = size] of [...targets, ...splashes]) {
  await page.setViewportSize({ width: size, height: size });
  await page.setContent(
    `<html><body style="margin:0;height:100vh;display:grid;place-items:center;background:#1d1b34">${svg.replace(
      "<svg ",
      `<svg width="${markSize}" height="${markSize}" style="display:block" `,
    )}</body></html>`,
  );
  await mkdir(path.join(root, path.dirname(out)), { recursive: true });
  await page.screenshot({ path: path.join(root, out), omitBackground: false });
  console.log(`${out} (${size}px)`);
}
await browser.close();
