// Preview server: serves the page, the addon's Lua files and the textures,
// and tells the page to reload when a file changes. No dependencies beyond Node.
//   node server.js            then open http://localhost:8765
const http = require('http');
const fs = require('fs');
const path = require('path');
const { ROOT, loadConfig, bundle, watchDirs } = require('./lib');

const config = loadConfig();
const WEB = path.join(ROOT, 'web');
const CACHE = path.join(ROOT, '.cache');
const TEX_CACHE = path.join(CACHE, 'tex');
const TREE_CACHE = path.join(CACHE, 'trees');
const MIRROR = 'Gethe/wow-ui-textures';   // public mirror of the game's interface art, as PNG

const TYPES = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.ttf': 'font/ttf', '.otf': 'font/otf', '.json': 'application/json',
};

function send(res, status, body, type, headers) {
  res.writeHead(status, { 'Content-Type': type || 'text/plain; charset=utf-8', 'Cache-Control': 'no-store', ...headers });
  res.end(body);
}

function sendFile(res, file, headers) {
  fs.readFile(file, (err, buf) => {
    if (err) return send(res, 404, 'not found');
    send(res, 200, buf, TYPES[path.extname(file).toLowerCase()] || 'application/octet-stream', headers);
  });
}

function inside(dir, file) {
  const rel = path.relative(dir, file);
  return rel && !rel.startsWith('..') && !path.isAbsolute(rel);
}

// --- textures ---------------------------------------------------------------
// Order: preview/textures/ (your own PNGs), PNGs inside the addon folder, the
// local cache, then the public mirror (looked up case-insensitively, then cached).
const pending = new Map();
const trees = new Map();
let mirrorDown = 0;

async function getJson(url) {
  const r = await fetch(url, { headers: { 'User-Agent': 'wow-addon-preview', Accept: 'application/vnd.github+json' } });
  if (!r.ok) throw new Error('HTTP ' + r.status + ' for ' + url);
  return r.json();
}

function tree(sha) {
  if (!trees.has(sha)) {
    const file = path.join(TREE_CACHE, sha.replace(/[^\w.-]/g, '_') + '.json');
    const p = (async () => {
      if (fs.existsSync(file)) return JSON.parse(fs.readFileSync(file, 'utf8'));
      const json = await getJson(`https://api.github.com/repos/${MIRROR}/git/trees/${encodeURIComponent(sha)}`);
      const list = json.tree.map((e) => ({ path: e.path, type: e.type, sha: e.sha }));
      fs.mkdirSync(TREE_CACHE, { recursive: true });
      fs.writeFileSync(file, JSON.stringify(list));
      return list;
    })();
    p.catch(() => trees.delete(sha));
    trees.set(sha, p);
  }
  return trees.get(sha);
}

// finds the mirror's real (mixed case) path for a lower-case texture path
async function resolveRemote(parts, sha, prefix) {
  const list = await tree(sha);
  const [head, ...rest] = parts;
  if (rest.length === 0) {
    const hit = list.find((e) => e.type === 'blob' && e.path.toLowerCase() === head + '.png');
    return hit ? prefix + hit.path : null;
  }
  for (const dir of list.filter((e) => e.type === 'tree' && e.path.toLowerCase() === head)) {
    const found = await resolveRemote(rest, dir.sha, prefix + dir.path + '/');
    if (found) return found;
  }
  return null;
}

async function fetchTexture(key) {
  const cached = path.join(TEX_CACHE, key + '.png');
  const missing = path.join(TEX_CACHE, key + '.missing');
  if (fs.existsSync(cached)) return cached;
  if (fs.existsSync(missing) || !config.textures || !key.startsWith('interface/')) return null;
  if (Date.now() < mirrorDown) return null;
  try {
    const real = await resolveRemote(key.slice('interface/'.length).split('/'), config.textureBranch, '');
    fs.mkdirSync(path.dirname(cached), { recursive: true });
    if (!real) {
      fs.writeFileSync(missing, '');
      return null;
    }
    const url = `https://raw.githubusercontent.com/${MIRROR}/${config.textureBranch}/${real.split('/').map(encodeURIComponent).join('/')}`;
    const r = await fetch(url, { headers: { 'User-Agent': 'wow-addon-preview' } });
    if (!r.ok) throw new Error('HTTP ' + r.status + ' for ' + url);
    fs.writeFileSync(cached, Buffer.from(await r.arrayBuffer()));
    return cached;
  } catch (err) {
    // usually GitHub's rate limit (60 lookups an hour without a login): try again later
    mirrorDown = Date.now() + 60000;
    console.warn('texture lookup failed, retrying in a minute:', err.message);
    return null;
  }
}

function texture(key) {
  const own = path.join(ROOT, 'textures', key + '.png');
  if (inside(path.join(ROOT, 'textures'), own) && fs.existsSync(own)) return Promise.resolve(own);
  const addonPrefix = 'interface/addons/' + path.basename(config.addonDir).toLowerCase() + '/';
  if (key.startsWith(addonPrefix)) {
    const rel = key.slice(addonPrefix.length);
    const dir = path.dirname(path.join(config.addonDir, rel));
    if (inside(config.addonDir, path.join(config.addonDir, rel)) && fs.existsSync(dir)) {
      const hit = fs.readdirSync(dir).find((f) => f.toLowerCase() === path.basename(rel) + '.png');
      if (hit) return Promise.resolve(path.join(dir, hit));
    }
    return Promise.resolve(null);
  }
  if (!pending.has(key)) {
    const p = fetchTexture(key).finally(() => pending.delete(key));
    pending.set(key, p);
  }
  return pending.get(key);
}

// --- live reload ------------------------------------------------------------
const clients = new Set();
let timer = null;
function changed(file) {
  if (file && /(^|[\\/])(\.cache|node_modules|\.git)([\\/]|$)/.test(file)) return;
  clearTimeout(timer);
  timer = setTimeout(() => {
    for (const res of clients) res.write('data: reload\n\n');
  }, 120);
}
for (const dir of watchDirs(config)) {
  try {
    fs.watch(dir, { recursive: dir === config.addonDir }, (_, file) => changed(file && String(file)));
  } catch (err) {
    console.warn('not watching', dir, err.message);
  }
}
fs.watch(WEB, (_, file) => changed(file && String(file)));

// --- http -------------------------------------------------------------------
const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://localhost');
  const p = decodeURIComponent(url.pathname);
  try {
    if (p === '/' || p === '/index.html') return sendFile(res, path.join(WEB, 'index.html'));
    if (p === '/api/bundle') return send(res, 200, JSON.stringify(bundle(config)), TYPES['.json']);
    if (p === '/api/events') {
      res.writeHead(200, { 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store', Connection: 'keep-alive' });
      res.write('retry: 1000\n\n');
      clients.add(res);
      req.on('close', () => clients.delete(res));
      return;
    }
    if (p === '/fengari-web.js') return sendFile(res, path.join(ROOT, 'node_modules', 'fengari-web', 'dist', 'fengari-web.js'));
    if (p.startsWith('/tex/')) {
      const key = p.slice(5).toLowerCase().replace(/\\/g, '/').replace(/\.(png|blp|tga)$/, '');
      if (!/^[\w .\-/()']+$/.test(key) || key.includes('..')) return send(res, 400, 'bad texture path');
      const file = await texture(key);
      if (!file) return send(res, 404, 'texture not found');
      return sendFile(res, file, { 'Cache-Control': 'max-age=3600' });
    }
    for (const [prefix, dir] of [['/fonts/', path.join(ROOT, 'fonts')], ['/', WEB]]) {
      if (!p.startsWith(prefix)) continue;
      const file = path.join(dir, p.slice(prefix.length));
      if (inside(dir, file) && fs.existsSync(file) && fs.statSync(file).isFile()) return sendFile(res, file);
    }
    send(res, 404, 'not found');
  } catch (err) {
    send(res, 500, String(err && err.stack || err));
  }
});

server.listen(config.port, '127.0.0.1', () => {
  console.log(`Previewing ${path.basename(config.addonDir)} at http://localhost:${config.port}`);
});
