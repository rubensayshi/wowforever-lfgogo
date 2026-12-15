// Shared by server.js and smoke.js: finds the addon, reads its .toc and
// collects every file the Lua side needs into one bundle.
const fs = require('fs');
const path = require('path');

const ROOT = __dirname;

// file text without a byte order mark and with plain line endings (so Lua line numbers match)
function readText(file) {
  let s = fs.readFileSync(file, 'utf8');
  if (s.charCodeAt(0) === 0xfeff) s = s.slice(1);
  return s.replace(/\r\n/g, '\n');
}

function findAddonDir() {
  const repo = path.dirname(ROOT);
  for (const entry of fs.readdirSync(repo, { withFileTypes: true })) {
    if (!entry.isDirectory() || entry.name === path.basename(ROOT) || entry.name.startsWith('.')) continue;
    const dir = path.join(repo, entry.name);
    if (fs.readdirSync(dir).some((f) => f.toLowerCase().endsWith('.toc'))) return dir;
  }
  return null;
}

function loadConfig() {
  let config = {};
  const file = path.join(ROOT, 'config.json');
  if (fs.existsSync(file)) config = JSON.parse(fs.readFileSync(file, 'utf8'));
  const addonDir = config.addon ? path.resolve(ROOT, config.addon) : findAddonDir();
  if (!addonDir || !fs.existsSync(addonDir)) {
    throw new Error('No addon folder found. Set "addon" in preview/config.json to the folder with the .toc file.');
  }
  return {
    addonDir,
    startup: config.startup || [],
    locale: config.locale || 'enUS',
    textures: config.textures !== false,
    textureBranch: config.textureBranch || 'live',
    port: config.port || 8765,
  };
}

function parseToc(addonDir) {
  const name = path.basename(addonDir);
  const all = fs.readdirSync(addonDir).filter((f) => f.toLowerCase().endsWith('.toc'));
  const tocFile = all.find((f) => f.toLowerCase() === name.toLowerCase() + '.toc') || all[0];
  if (!tocFile) throw new Error('No .toc file in ' + addonDir);
  const fields = {};
  const files = [];
  for (let line of readText(path.join(addonDir, tocFile)).split(/\r?\n/)) {
    line = line.trim();
    if (!line) continue;
    const meta = line.match(/^##\s*([^:]+?)\s*:\s*(.*)$/);
    if (meta) fields[meta[1]] = meta[2];
    else if (!line.startsWith('#')) files.push(line.replace(/\\/g, '/'));
  }
  return { name, tocFile, fields, files };
}

const SHIM_FILES = ['shim/compat.lua', 'shim/widgets.lua', 'shim/templates.lua', 'shim/api.lua', 'shim/boot.lua', 'fixtures.lua'];

function bundle(config) {
  const toc = parseToc(config.addonDir);
  const files = {};
  for (const f of SHIM_FILES) files[f] = readText(path.join(ROOT, f));
  for (const f of toc.files) {
    const full = path.join(config.addonDir, f);
    if (fs.existsSync(full)) files['addon/' + f] = readText(full);
  }
  return {
    addonName: toc.name,
    tocFields: toc.fields,
    tocFiles: toc.files,
    files,
    startup: config.startup,
    fonts: fs.existsSync(path.join(ROOT, 'fonts')) ? fs.readdirSync(path.join(ROOT, 'fonts')) : [],
    locale: config.locale,
  };
}

function watchDirs(config) {
  return [config.addonDir, path.join(ROOT, 'shim'), ROOT];
}

module.exports = { ROOT, loadConfig, parseToc, bundle, watchDirs };
