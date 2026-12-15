// node tools/preview/shoot.mjs <AddonFolder> <outDir> [scene ...]
// Runs every scene (or the ones named) against the addon with its adapter
// (tools/preview/adapters/<AddonFolder>.lua), writes <scene>.html and a
// <scene>.png screenshot per scene, plus index.html showing them all.
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { renderHTML, unknownTextures } from './render.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const [addonArg, outArg, ...only] = process.argv.slice(2);
if (!addonArg || !outArg) {
	console.error('usage: node tools/preview/shoot.mjs <AddonFolder> <outDir> [scene ...]');
	process.exit(2);
}
const addonDir = path.resolve(addonArg);
const addon = path.basename(addonDir);
const outDir = path.resolve(outArg);
const adapter = path.join(here, 'adapters', `${addon}.lua`);
if (!fs.existsSync(adapter)) { console.error(`no adapter: ${adapter}`); process.exit(2); }
fs.mkdirSync(outDir, { recursive: true });

function findChrome() {
	const cands = [process.env.CHROME];
	const pw = path.join(os.homedir(), 'Library/Caches/ms-playwright');
	if (fs.existsSync(pw)) {
		for (const d of fs.readdirSync(pw).filter((d) => d.startsWith('chromium_headless_shell')).sort().reverse()) {
			for (const sub of ['chrome-headless-shell-mac-arm64/chrome-headless-shell', 'chrome-headless-shell-mac-x64/chrome-headless-shell', 'chrome-linux/headless_shell']) {
				cands.push(path.join(pw, d, sub));
			}
		}
	}
	cands.push('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', '/usr/bin/chromium', '/usr/bin/google-chrome');
	return cands.find((c) => c && fs.existsSync(c));
}
const chrome = findChrome();
if (!chrome) console.error('no Chrome found: HTML only (set CHROME=/path/to/chrome)');

const scenes = fs.readdirSync(path.join(here, 'scenes')).filter((f) => f.endsWith('.lua')).map((f) => f.slice(0, -4)).sort()
	.filter((s) => only.length === 0 || only.includes(s));
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'preview-'));
const done = [];
for (const scene of scenes) {
	const json = path.join(tmp, `${scene}.json`);
	const r = spawnSync('luajit', [path.join(here, 'run.lua'), addonDir, adapter, path.join(here, 'scenes', `${scene}.lua`), json], { encoding: 'utf8' });
	const warn = (r.stderr || '').trim();
	if (r.status !== 0 || !fs.existsSync(json)) { console.error(`${scene}: failed\n${warn}`); continue; }
	const dump = JSON.parse(fs.readFileSync(json, 'utf8'));
	const html = renderHTML(dump, { title: `${addon} - ${scene}` });
	const htmlPath = path.join(outDir, `${scene}.html`);
	fs.writeFileSync(htmlPath, html);
	const unk = unknownTextures(html);
	const errors = warn.split('\n').filter((l) => l && !/^(undefined globals read|unknown methods)/.test(l));
	console.log(`${scene}: ${dump.items.length} items${unk.length ? `, unknown textures: ${unk.join(', ')}` : ''}`);
	for (const l of errors) console.log(`  ! ${l}`);
	if (process.env.VERBOSE) for (const l of warn.split('\n').filter((l) => /^(undefined|unknown)/.test(l))) console.log(`  ${l}`);
	if (chrome) {
		const png = path.join(outDir, `${scene}.png`);
		const c = spawnSync(chrome, ['--headless', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1',
			`--window-size=${dump.screen.w},${dump.screen.h}`, `--screenshot=${png}`, `file://${htmlPath}`], { encoding: 'utf8' });
		if (c.status !== 0) console.error(`${scene}: screenshot failed ${c.stderr}`);
	}
	done.push(scene);
}
fs.rmSync(tmp, { recursive: true, force: true });
const index = `<!doctype html><meta charset="utf-8">
<html><head><title>${addon} previews</title><style>
body{background:#111;color:#ddd;font:14px system-ui,sans-serif;margin:20px}
figure{margin:0 0 28px}figcaption{margin:4px 0;color:#ffd100}img{max-width:100%;border:1px solid #333}
</style></head><body><h1>${addon}</h1>
${done.map((s) => `<figure><figcaption><a style="color:inherit" href="${s}.html">${s}</a></figcaption><img src="${s}.png" alt="${s}"></figure>`).join('\n')}
</body></html>
`;
fs.writeFileSync(path.join(outDir, 'index.html'), index);
console.log(`wrote ${done.length} scenes to ${outDir}`);
