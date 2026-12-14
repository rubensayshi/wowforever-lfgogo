// Companion for the LfgBuddy log export: follows the game's Logs\General.log.
// When you click "Armory" on a player in game it opens their armory profile in
// your default browser, and reads the profile's data so the page here can show
// everyone you looked up as cards, side by side.
//
//   node server.js [--log <path to General.log>] [--port 7071] [--no-open]
//
// No dependencies. Needs Node 18 or newer.
const fs = require("fs");
const http = require("http");
const path = require("path");
const { execFile } = require("child_process");

function arg(name, fallback) {
	const i = process.argv.indexOf("--" + name);
	return i > 0 && process.argv[i + 1] ? process.argv[i + 1] : fallback;
}

const LOG_PATH = arg("log", process.env.LFGB_LOG || "E:\\World of Warcraft\\_forever_\\Logs\\General.log");
const PORT = Number(arg("port", process.env.LFGB_PORT || 7071));
const AUTO_OPEN = !process.argv.includes("--no-open");
const POLL_MS = 200;
const HISTORY = 40;
const FRESH_MS = 5 * 60 * 1000; // a profile is read again after this long
const PREFIX = "~LFGB1 ";

// ---------------------------------------------------------------------------
// Armory links
// ---------------------------------------------------------------------------
// "Nitekitty Ontheprowl" -> "nitekitty-ontheprowl"
function slug(name) {
	return encodeURIComponent(name.trim().toLowerCase().replace(/\s+/g, "-"));
}

function cleanRegion(region) {
	return /^[a-z]{2}$/i.test(region || "") ? region.toLowerCase() : "us";
}

function links(name, region) {
	const s = slug(name);
	return [
		{ site: "wowf.io", url: `https://wowf.io/en/players/${region}/${s}` },
		{ site: "Blizzard", url: `https://worldofwarcraft.blizzard.com/en-us/forever/${region}/armory/character/${s}` },
	];
}

function openInBrowser(url) {
	const [cmd, args] = process.platform === "win32" ? ["rundll32", ["url.dll,FileProtocolHandler", url]]
		: process.platform === "darwin" ? ["open", [url]] : ["xdg-open", [url]];
	execFile(cmd, args, err => { if (err) console.error("could not open the browser:", err.message); });
}

// ---------------------------------------------------------------------------
// Reading a profile off the armory page
// ---------------------------------------------------------------------------
// The page carries its data as JSON inside its scripts (Next.js "flight"
// chunks); the character sits under a "profile" key.
function flightText(html) {
	let out = "";
	for (const m of html.matchAll(/self\.__next_f\.push\(\[1,"((?:[^"\\]|\\.)*)"\]\)/g)) {
		try { out += JSON.parse('"' + m[1] + '"'); } catch { /* not a text chunk */ }
	}
	return out;
}

// the JSON object that follows "key": in text
function objectAt(text, key) {
	const start = text.indexOf(`"${key}":{`);
	if (start < 0) return null;
	const from = start + key.length + 3;
	let depth = 0, inString = false;
	for (let i = from; i < text.length; i++) {
		const c = text[i];
		if (inString) {
			if (c === "\\") i++;
			else if (c === '"') inString = false;
		} else if (c === '"') inString = true;
		else if (c === "{") depth++;
		else if (c === "}" && --depth === 0) {
			try { return JSON.parse(text.slice(from, i + 1)); } catch { return null; }
		}
	}
	return null;
}

const COSMETIC = new Set(["SHIRT", "TABARD"]);
// slots that can carry an enchant in this version of the game
const ENCHANTABLE = /^(HEAD|SHOULDER|BACK|CHEST|WRIST|HANDS|LEGS|FEET|MAIN_HAND|TWO_HAND|OFF_HAND)$/;

function summarize(p) {
	const items = (p.items || []).filter(it => !COSMETIC.has(it.slot)).map(it => ({
		slot: it.slotName || it.slot, name: it.name, quality: it.quality, itemLevel: it.itemLevel,
		enchant: (it.enchants || []).map(e => String(e).replace(/^Enchanted:\s*/, "")).join(", ") || null,
		enchantable: ENCHANTABLE.test(it.slot || "") && !/shield|held in off-hand/i.test(JSON.stringify(it.lines || "")),
	}));
	const count = q => items.filter(it => it.quality === q).length;
	const trees = (p.trees || []).map(t => ({ name: t.name, points: t.points || 0 }));
	const main = trees.reduce((a, b) => (b.points > (a ? a.points : 0) ? b : a), null);
	const v = (p.stats && p.stats.values) || {};
	const num = x => (typeof x === "number" ? x : x && typeof x.value === "number" ? x.value : null);
	return {
		name: [p.name, p.surname].filter(Boolean).join(" "),
		level: p.level, race: p.raceName, className: p.className, classId: (p.classId || "").toUpperCase(),
		faction: p.faction, guild: p.guild || null, ruleset: p.ruleset || null, avatar: p.avatar || null,
		itemLevel: typeof p.itemLevel === "number" ? p.itemLevel : null,
		quality: { legendary: count(5), epic: count(4), rare: count(3), uncommon: count(2), other: items.filter(it => !(it.quality >= 2)).length },
		enchants: { have: items.filter(it => it.enchant).length, of: items.filter(it => it.enchantable || it.enchant).length },
		items,
		talents: trees.length ? { split: trees.map(t => t.points).join("/"), main: main ? main.name : null } : null,
		professions: (p.professions || []).filter(x => !x.secondary).map(x => ({ name: x.name, skill: x.skill })),
		pvp: p.pvp ? { rank: p.pvp.rankName || null, kills: p.pvp.kills ?? (p.pvp.stats && p.pvp.stats.honorableKills) ?? null } : null,
		health: num(v.health), mana: num(v.mana) ?? num(v.power), armor: num(v.armor),
		achievements: p.achievements ? p.achievements.count : null,
		recent: ((p.achievements && p.achievements.recent) || []).slice(0, 4).map(a => a.name),
		// the armory has no raid progress per character; Warcraft Logs does
		logs: p.region && p.ruleset && p.name ? `https://forever.warcraftlogs.com/character/${p.region}/${encodeURIComponent(p.ruleset.toLowerCase())}/${encodeURIComponent([p.name, p.surname].filter(Boolean).join(" ").toLowerCase())}` : null,
		lastLogin: p.lastLogin || null,
	};
}

const cache = new Map(); // url -> { at, result }
async function readProfile(url) {
	const hit = cache.get(url);
	if (hit && Date.now() - hit.at < FRESH_MS) return hit.result;
	const result = { status: null, error: null, profile: null };
	try {
		const res = await fetch(url, {
			redirect: "follow",
			signal: AbortSignal.timeout(10000),
			headers: { "user-agent": "Mozilla/5.0 (lfgbuddy-companion)", accept: "text/html" },
		});
		result.status = res.status;
		if (res.ok) {
			const profile = objectAt(flightText(await res.text()), "profile");
			if (profile && profile.name) result.profile = summarize(profile);
			else result.missing = true; // an unknown name still answers 200, without a profile
		} else {
			res.body?.cancel().catch(() => {});
		}
	} catch (err) {
		result.error = err.name === "TimeoutError" ? "timed out" : String(err.cause?.code || err.message);
	}
	if (result.profile) cache.set(url, { at: Date.now(), result });
	return result;
}

// ---------------------------------------------------------------------------
// State and the browser side (server-sent events)
// ---------------------------------------------------------------------------
const state = { log: { path: LOG_PATH, found: false, lastData: null }, session: null, lookups: [] };
const clients = new Set();
let nextId = 1;

function broadcast(event, data) {
	const text = `event: ${event}\ndata: ${JSON.stringify(data)}\n\n`;
	for (const res of clients) res.write(text);
}

// open: also show the profile in the default browser
async function onLookup(msg, open) {
	if (typeof msg.name !== "string" || !msg.name.trim()) return;
	const region = cleanRegion(msg.region || state.session?.region);
	const key = region + "/" + slug(msg.name);
	// looked up before: the same card moves to the front
	const old = state.lookups.find(l => l.key === key);
	state.lookups = state.lookups.filter(l => l !== old);
	const lookup = {
		id: nextId++, key, name: msg.name, class: msg.class || old?.class || null, level: msg.level || old?.level || null,
		region, at: Date.now(), links: links(msg.name, region), result: null, opened: false,
	};
	state.lookups.unshift(lookup);
	state.lookups.length = Math.min(state.lookups.length, HISTORY);
	console.log(`lookup: ${lookup.name} (${region})`);
	broadcast("lookup", { lookup, replaces: old ? old.id : null });
	lookup.result = await readProfile(lookup.links[0].url);
	lookup.opened = Boolean(open && AUTO_OPEN && lookup.result.status === 200 && !lookup.result.missing);
	if (lookup.opened) openInBrowser(lookup.links[0].url);
	broadcast("profile", { id: lookup.id, result: lookup.result, opened: lookup.opened });
}

function onMessage(msg) {
	if (msg.t === "hello") {
		state.session = { player: msg.player, realm: msg.realm, region: msg.region, addon: msg.addon, id: msg.session };
		parts.clear();
		broadcast("status", status());
	} else if (msg.t === "lookup") {
		onLookup(msg, msg.open !== false).catch(err => console.error("lookup failed:", err));
	}
}

function status() {
	return { log: state.log, session: state.session };
}

// ---------------------------------------------------------------------------
// Following the log
// ---------------------------------------------------------------------------
const parts = new Map(); // msgId -> pieces of a message that came in several lines

function onLine(line) {
	const at = line.indexOf(PREFIX);
	if (at < 0) return;
	const m = /^(\d+) (\d+)\/(\d+) (.*)$/s.exec(line.slice(at + PREFIX.length));
	if (!m) return;
	const [, id, part, total, data] = m;
	let json = data;
	if (total !== "1") {
		const got = part === "1" ? [] : parts.get(id);
		if (!got || got.length !== part - 1) { parts.delete(id); return; }
		got.push(data);
		if (got.length < Number(total)) { parts.set(id, got); return; }
		parts.delete(id);
		json = got.join("");
	}
	let msg;
	try { msg = JSON.parse(json); } catch { return; }
	state.log.lastData = Date.now();
	onMessage(msg);
}

let offset = null; // null: not opened yet, start at the end (old lines are not replayed)
let rest = Buffer.alloc(0);

function poll() {
	let size;
	try {
		size = fs.statSync(LOG_PATH).size;
	} catch {
		if (state.log.found) { state.log.found = false; broadcast("status", status()); }
		offset = 0; // when the file appears, read it from the start
		return;
	}
	if (!state.log.found) { state.log.found = true; broadcast("status", status()); }
	if (offset === null) offset = size;
	if (size < offset) { offset = 0; rest = Buffer.alloc(0); } // the game started a new log
	if (size === offset) return;
	const buf = Buffer.alloc(size - offset);
	const fd = fs.openSync(LOG_PATH, "r");
	let read;
	try { read = fs.readSync(fd, buf, 0, buf.length, offset); } finally { fs.closeSync(fd); }
	offset += read;
	rest = Buffer.concat([rest, buf.subarray(0, read)]);
	let nl;
	while ((nl = rest.indexOf(10)) >= 0) {
		onLine(rest.subarray(0, nl).toString("utf8").replace(/\r$/, ""));
		rest = rest.subarray(nl + 1);
	}
}

setInterval(() => {
	try { poll(); } catch (err) { console.error("reading the log failed:", err.message); }
}, POLL_MS);

// ---------------------------------------------------------------------------
// HTTP
// ---------------------------------------------------------------------------
const server = http.createServer((req, res) => {
	const url = new URL(req.url, "http://localhost");
	if (url.pathname === "/") {
		res.writeHead(200, { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" });
		res.end(fs.readFileSync(path.join(__dirname, "index.html")));
	} else if (url.pathname === "/events") {
		res.writeHead(200, { "content-type": "text/event-stream", "cache-control": "no-store", connection: "keep-alive" });
		res.write(`event: init\ndata: ${JSON.stringify({ ...status(), lookups: state.lookups })}\n\n`);
		clients.add(res);
		req.on("close", () => clients.delete(res));
	} else if (url.pathname === "/lookup" && req.method === "POST") {
		// the search box on the page: look someone up without the game
		const name = url.searchParams.get("name") || "";
		onLookup({ name, region: url.searchParams.get("region") || undefined }, false).catch(() => {});
		res.writeHead(204).end();
	} else if (url.pathname === "/remove" && req.method === "POST") {
		const id = url.searchParams.get("id");
		state.lookups = id === "all" ? [] : state.lookups.filter(l => String(l.id) !== id);
		broadcast("removed", { id });
		res.writeHead(204).end();
	} else {
		res.writeHead(404).end();
	}
});

setInterval(() => { for (const res of clients) res.write(": ping\n\n"); }, 20000);

if (require.main === module) server.listen(PORT, "127.0.0.1", () => {
	console.log(`LfgBuddy companion: http://localhost:${PORT}`);
	console.log(`following ${LOG_PATH}`);
});

module.exports = { flightText, objectAt, summarize };
