// Headless check: loads the addon against the shim in Node (no browser), runs
// a few frames and prints any Lua error. Exit code 1 when something broke.
//   node smoke.js            load, open the window, run a search
//   node smoke.js --dump     also print the draw list of the last frame
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require('fengari');
const interop = require('fengari-interop');
const { loadConfig, bundle } = require('./lib');

const config = loadConfig();
const data = bundle(config);
const errors = [];
const warnings = [];
const missing = [];
const chat = [];
let lastRender = '';
let callbacks = null;

global.__wowhost = {
  addonName: data.addonName,
  locale: data.locale,
  readFile: (p) => (p in data.files ? data.files[p] : null),
  tocFields: () => Object.entries(data.tocFields).map(([k, v]) => k + '=' + v).join('\n'),
  addonFiles: () => data.tocFiles.join('\n'),
  startup: () => (config.startup || []).join('\n'),
  loadSaved: () => '',
  // rough text metrics: good enough to exercise the layout code
  measureW: (text, font, size) => String(text).replace(/\|c[0-9a-fA-F]{8}|\|r|\|T[^|]*\|t/g, '').length * size * 0.5,
  measureH: (text, font, size, flags, width) => {
    const plain = String(text).replace(/\|c[0-9a-fA-F]{8}|\|r|\|T[^|]*\|t/g, '');
    const perLine = Math.max(1, Math.floor(width / (size * 0.5)));
    const lines = plain.split('\n').reduce((n, l) => n + Math.max(1, Math.ceil(l.length / perLine)), 0);
    return lines * size * 1.15;
  },
  render: (s) => { lastRender = s; },
  chat: (m) => chat.push(m),
  error: (m) => errors.push(m),
  warn: (m) => warnings.push(m),
  missing: (k) => missing.push(k),
  sound: () => {},
  reload: () => {},
  ready: (tick, dispatch, slash, setState, saved, fire) => { callbacks = { tick, dispatch, slash, setState, saved, fire }; },
};

const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
lauxlib.luaL_requiref(L, to_luastring('js'), interop.luaopen_js, 1);
lua.lua_pop(L, 1);

const status = lauxlib.luaL_loadbuffer(L, to_luastring(data.files['shim/boot.lua']), null, to_luastring('@shim/boot.lua'))
  || lua.lua_pcall(L, 0, 0, 0);
if (status !== lua.LUA_OK) {
  errors.push('boot: ' + to_jsstring(lua.lua_tostring(L, -1)));
}

let now = 0;
function frames(n, mx = 400, my = 300) {
  for (let i = 0; i < n && callbacks; i++) {
    now += 0.05;
    callbacks.tick(now, mx, my, 1280, 800);
  }
}

if (callbacks) {
  frames(30);
  for (const cmd of process.argv.slice(2).filter((a) => a.startsWith('/'))) callbacks.slash(cmd);
  frames(30);
}

const items = lastRender ? lastRender.split('\n') : [];
const count = (t) => items.filter((l) => l.startsWith(t)).length;
console.log(`addon: ${data.addonName} (${data.tocFiles.length} files)`);
console.log(`drawn: ${items.length} items (${count('x')} textures, ${count('s')} texts, ${count('b')} backdrops, ${count('m')} mouse areas, ${count('e')} edit boxes)`);
if (chat.length) console.log('chat:\n  ' + chat.join('\n  '));
if (warnings.length) console.log('warnings:\n  ' + [...new Set(warnings)].join('\n  '));
if (process.argv.includes('--missing')) console.log('globals asked for but not provided:\n  ' + missing.sort().join(', '));
if (process.argv.includes('--dump')) console.log(lastRender);
if (errors.length) {
  console.log(`\n${errors.length} Lua error(s):`);
  for (const e of [...new Set(errors)].slice(0, 20)) console.log('\n' + e);
  process.exit(1);
}
console.log('no Lua errors');
