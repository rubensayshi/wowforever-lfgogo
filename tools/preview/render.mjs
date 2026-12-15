// Paints a frame dump (stub.lua's S.dump) as one self-contained HTML page:
// absolutely positioned divs at 1:1, WoW textures drawn as CSS look-alikes.
// A mock, not the game's art: it shows layout and content, not exact pixels.

const CLASS = {
	WARRIOR: ['#c79c6e', 'Wa'], PALADIN: ['#f58cba', 'Pa'], HUNTER: ['#abd473', 'Hu'], ROGUE: ['#fff569', 'Ro'],
	PRIEST: ['#ffffff', 'Pr'], SHAMAN: ['#0070de', 'Sh'], MAGE: ['#40c7eb', 'Ma'], WARLOCK: ['#8787ed', 'Wl'],
	DRUID: ['#ff7d0a', 'Dr'], DEATHKNIGHT: ['#c41f3b', 'DK'],
};
const CLASS_TCOORDS = {
	WARRIOR: [0, 0.25, 0, 0.25], MAGE: [0.25, 0.49609375, 0, 0.25], ROGUE: [0.49609375, 0.7421875, 0, 0.25],
	DRUID: [0.7421875, 0.98828125, 0, 0.25], HUNTER: [0, 0.25, 0.25, 0.5], SHAMAN: [0.25, 0.49609375, 0.25, 0.5],
	PRIEST: [0.49609375, 0.7421875, 0.25, 0.5], WARLOCK: [0.7421875, 0.98828125, 0.25, 0.5], PALADIN: [0, 0.25, 0.5, 0.75],
};
const ROLE = { TANK: ['#2f6fd6', 'T'], HEALER: ['#2fae4a', 'H'], DAMAGER: ['#c8312c', 'D'] };

const esc = (s) => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const px = (n) => `${Math.round(n * 100) / 100}px`;
const c255 = (v) => Math.max(0, Math.min(255, Math.round(v * 255)));
function rgba(c, mul = [1, 1, 1, 1], extraA = 1) {
	if (!c) return 'transparent';
	const a = (c[3] ?? 1) * (mul[3] ?? 1) * extraA;
	return `rgba(${c255(c[0] * mul[0])},${c255(c[1] * mul[1])},${c255(c[2] * mul[2])},${Math.round(a * 1000) / 1000})`;
}
function mixHex(hex, mul) {
	const n = parseInt(hex.slice(1), 16);
	return rgba([((n >> 16) & 255) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255, 1], mul);
}
const baseName = (p) => (p == null ? '' : String(p).replace(/\\/g, '/').split('/').pop().toLowerCase().replace(/\.(blp|tga|png)$/, ''));

// ---------------------------------------------------------------------------
// Textures: name -> inner HTML for a box of w x h
// ---------------------------------------------------------------------------
const glyph = (ch, w, h, color, scale = 0.85, extra = '') =>
	`<div style="position:absolute;inset:0;display:flex;align-items:center;justify-content:center;color:${color};font-size:${px(Math.min(w, h) * scale)};line-height:1;font-family:'Apple Symbols','Segoe UI Symbol',sans-serif;${extra}">${ch}</div>`;
const fill = (css) => `<div style="position:absolute;${css}"></div>`;

function roleBadge(role, w, h) {
	const [bg, letter] = ROLE[role] || ['#666', '?'];
	return fill(`inset:6%;border-radius:50%;background:radial-gradient(circle at 35% 30%,${bg},#111 120%);border:1px solid #d9b45a;box-shadow:0 0 0 1px #000`) +
		glyph(letter, w, h, '#fff', 0.55, 'font-weight:bold;font-family:Verdana,sans-serif;text-shadow:0 1px 1px #000');
}
function classSquare(cls, w, h) {
	const [bg, abbr] = CLASS[cls] || ['#777', '?'];
	return fill(`inset:4%;border-radius:3px;background:linear-gradient(${bg},${bg} 55%,#333 160%);border:1px solid #000`) +
		glyph(abbr, w, h, '#111', 0.5, 'font-weight:bold;font-family:Verdana,sans-serif');
}
function nearCoords(c, ref) { return c && ref.every((v, i) => Math.abs(v - c[i]) < 0.03); }

const PAINT = [
	[/^groupfinder-icon-role-large-(tank|heal|dps)$|^roleicon-(tank|healer|dps)$/, (m, w, h) =>
		roleBadge({ tank: 'TANK', heal: 'HEALER', healer: 'HEALER', dps: 'DAMAGER' }[m[1] || m[2]], w, h)],
	[/^groupfinder-icon-class-(\w+)$/, (m, w, h) => classSquare(m[1].toUpperCase(), w, h)],
	[/^groupfinder-icon-emptyslot$/, (m, w, h) => fill('inset:12%;border-radius:50%;border:1px dashed #777;background:rgba(0,0,0,.35)')],
	[/^ui-lfg-icon-portraitroles$/, (m, w, h, t) => {
		const c = t.coords;
		const role = c && c[2] < 0.2 ? 'HEALER' : c && c[0] < 0.1 ? 'TANK' : 'DAMAGER';
		return roleBadge(role, w, h);
	}],
	[/^ui-charactercreate-classes$/, (m, w, h, t) => {
		const cls = Object.keys(CLASS_TCOORDS).find((k) => nearCoords(t.coords, CLASS_TCOORDS[k]));
		return classSquare(cls, w, h);
	}],
	[/^ui-dialogbox-header$/, () => fill('left:23%;width:54%;top:2%;height:58%;background:linear-gradient(#6b5226,#2c1f0c);border:2px solid #c9a24a;border-radius:5px 5px 14px 14px;box-shadow:0 2px 4px #000,inset 0 1px 0 #e8c97a')],
	[/^lfg-eye$/, (m, w, h) => fill('inset:8%;border-radius:50%;background:radial-gradient(circle at 50% 50%,#ffd24a 0 14%,#7a3b00 15% 26%,#1e1206 27% 60%,#5c4a2a 61% 70%,#2a1d0b 71%);border:2px solid #b8913c')],
	[/^ui-optionsbutton$/, (m, w, h) => glyph('⚙', w, h, '#e0c27a', 1.0)],
	[/^ui-plusbutton-(up|down)$/, (m, w, h) => fill('inset:10%;border:1px solid #c9a24a;border-radius:2px;background:#2a1d0b') + glyph('+', w, h, '#ffd100', 0.9, 'font-family:Verdana;font-weight:bold')],
	[/^ui-minusbutton-(up|down)$/, (m, w, h) => fill('inset:10%;border:1px solid #c9a24a;border-radius:2px;background:#2a1d0b') + glyph('−', w, h, '#ffd100', 0.9, 'font-family:Verdana;font-weight:bold')],
	[/^ui-group-leadericon$/, (m, w, h) => glyph('♛', w, h, '#ffd100', 1.05, 'text-shadow:0 1px 1px #000')],
	[/^ui-sortarrow$/, (m, w, h, t) => glyph(t.coords && t.coords[2] > t.coords[3] ? '▲' : '▼', w, h, '#ffd100', 1.0)],
	[/^ui-character-(in)?activetab$/, (m, w, h, t) => {
		const c = t.coords || [0, 1, 0, 1];
		const left = c[0] < 0.05, right = c[1] > 0.95;
		const r = left ? '0 0 0 8px' : right ? '0 0 8px 0' : '0';
		return fill(`left:0;right:0;top:0;height:78%;background:linear-gradient(#4a3618,#1c1307);border-bottom:2px solid #a8864a;${left ? 'border-left:2px solid #a8864a;' : ''}${right ? 'border-right:2px solid #a8864a;' : ''}border-radius:${r}`);
	}],
	[/^whoframe-columntabs$/, (m, w, h, t) => {
		const c = t.coords || [0.08, 0.9, 0, 1];
		const left = c[1] < 0.1, right = c[0] > 0.9;
		return fill(`left:0;right:0;top:0;bottom:0;background:linear-gradient(#5a4628,#2b200f);border-top:1px solid #9c8150;border-bottom:1px solid #120c04;${left ? 'border-left:1px solid #9c8150;border-radius:3px 0 0 0;' : ''}${right ? 'border-right:1px solid #120c04;border-radius:0 3px 0 0;' : ''}`);
	}],
	[/^charactercreate-labelframe$/, (m, w, h, t) => {
		const c = t.coords || [0.2, 0.8, 0, 1];
		const left = c[1] < 0.3, right = c[0] > 0.7;
		const band = 'top:31%;height:38%;background:linear-gradient(#1b160f,#0a0805);border-top:1px solid #8a7550;border-bottom:1px solid #8a7550;';
		if (left) return fill(`${band}left:62%;right:0;border-left:1px solid #8a7550;border-radius:4px 0 0 4px`);
		if (right) return fill(`${band}left:0;right:38%;border-right:1px solid #8a7550;border-radius:0 4px 4px 0`);
		return fill(`${band}left:0;right:0`);
	}],
	[/^ui-chaticon-scroll(down|up)-(up|down|disabled)$/, (m, w, h) =>
		fill('inset:14%;border-radius:50%;background:radial-gradient(circle at 40% 35%,#8c2a1c,#3a0d07);border:1px solid #c9a24a') +
		glyph(m[1] === 'down' ? '▼' : '▲', w, h, '#ffd100', 0.42)],
	[/^ui-questlogtitlehighlight$/, (m, w, h, t) => {
		const v = t.vertex || [1, 0.82, 0, 0.45];
		return fill(`inset:0;background:linear-gradient(90deg,${rgba(v, [1, 1, 1, 0.9])},${rgba(v, [1, 1, 1, 0.35])})`);
	}],
	[/^ui-questtitlehighlight$/, () => fill('inset:0;background:linear-gradient(90deg,rgba(255,220,120,.22),rgba(255,220,120,.06))')],
	[/^checkbuttonhilight$/, () => fill('inset:6%;border:2px solid #ffd100;border-radius:4px;box-shadow:0 0 6px #ffd100,inset 0 0 4px #ffd100')],
	[/^buttonhilight-square$|^ui-common-mousehilight$|^ui-character-tab-highlight$|^ui-panel-button-highlight$/, () =>
		fill('inset:0;background:rgba(255,230,150,.16);box-shadow:0 0 8px rgba(255,209,0,.6);border-radius:3px')],
	[/^ui-chatim-sizegrabber-(up|down|highlight)$/, () =>
		fill('inset:0;background:repeating-linear-gradient(135deg,transparent 0 3px,#c8c8c8 3px 4px);clip-path:polygon(100% 0,100% 100%,0 100%)')],
	[/^(horde|alliance)-logo$/, (m, w, h) => fill(`inset:0;border-radius:50%;border:4px solid ${m[1] === 'horde' ? '#b3261e' : '#2f5fb3'}`) +
		glyph(m[1] === 'horde' ? 'H' : 'A', w, h, m[1] === 'horde' ? '#d23a2a' : '#4c7fe0', 0.7, 'font-family:Georgia,serif;font-weight:bold')],
	[/^ui-checkbox-check$/, (m, w, h) => fill('inset:14%;border:1px solid #888;background:rgba(0,0,0,.6);border-radius:2px') + glyph('✓', w, h, '#ffd100', 1.0, 'font-weight:bold')],
	[/^ui-checkbox-up$/, () => fill('inset:14%;border:1px solid #888;background:rgba(0,0,0,.6);border-radius:2px')],
	[/^ui-radiobutton$/, (m, w, h, t) => {
		const on = t.coords && t.coords[0] >= 0.24 && t.coords[0] < 0.49;
		return fill('inset:14%;border:1px solid #999;background:rgba(0,0,0,.6);border-radius:50%') + (on ? fill('inset:34%;border-radius:50%;background:#ffd100') : '');
	}],
	[/^gossipgossipicon$/, (m, w, h) => glyph('💬', w, h, '#f9f', 0.85)],
	[/^ui-toast-friendonlineicon$/, (m, w, h) => glyph('☺', w, h, '#82c5ff', 1.0)],
	[/^tabardgossipicon$/, (m, w, h) => glyph('⛨', w, h, '#40ff40', 0.95)],
	[/^ui-scrollbar-knob$/, () => fill('left:18%;right:18%;top:10%;bottom:10%;border-radius:3px;background:linear-gradient(90deg,#8a6a2c,#d9b45a,#8a6a2c);border:1px solid #2a1d0b')],
	[/^ui-tooltip-background$|^ui-dialogbox-background(-dark)?$/, (m, w, h, t) => fill(`inset:0;background:${rgba([0.06, 0.06, 0.07, 0.9], t.vertex)}`)],
	[/^ui-background-rock$/, () => fill('inset:0;background:repeating-radial-gradient(circle at 30% 40%,#6e6a66 0 3px,#5d5955 3px 7px)')],
	[/^white8x8$|^white$/, (m, w, h, t) => fill(`inset:0;background:${rgba([1, 1, 1, 1], t.vertex)}`)],
	[/^ui-panel-minimizebutton|^ui-panel-closebutton|^ui-panel-hidebutton/, (m, w, h) => closeBox(w, h)],
];
function closeBox(w, h) {
	return fill('inset:18%;border-radius:4px;background:radial-gradient(circle at 40% 35%,#c9402c,#5a0f07);border:1px solid #d9b45a;box-shadow:0 1px 2px #000') +
		glyph('✕', w, h, '#ffe9c0', 0.42, 'font-family:Verdana;font-weight:bold');
}

function textureInner(t, w, h) {
	if (t.gradient) {
		const g = t.gradient;
		const dir = g.orient === 'HORIZONTAL' ? 'to right' : 'to top';
		return { inner: fill(`inset:0;background:linear-gradient(${dir},${rgba(g.from, t.vertex)},${rgba(g.to, t.vertex)})`), known: true };
	}
	if (t.color && !t.texture && !t.atlas) {
		return { inner: fill(`inset:0;background:${rgba(t.color, t.vertex)}`), known: true };
	}
	const name = t.atlas ? String(t.atlas).toLowerCase() : baseName(t.texture);
	for (const [re, fn] of PAINT) {
		const m = name.match(re);
		if (m) return { inner: fn(m, w, h, t), known: true, name };
	}
	if (!name) return { inner: '', known: true };
	return {
		inner: fill('inset:0;border:1px dashed rgba(255,0,255,.6);background:rgba(255,0,255,.08)') +
			`<div style="position:absolute;left:1px;top:0;font:8px monospace;color:#f8f;white-space:nowrap;overflow:hidden;max-width:100%">${esc(name)}</div>`,
		known: false, name,
	};
}

// ---------------------------------------------------------------------------
// Text with |c colour, |r, |T icon|t codes
// ---------------------------------------------------------------------------
function inlineIcon(body, size) {
	const parts = body.split(':');
	const h = Number(parts[1]) || size;
	const w = Number(parts[2]) || h;
	const tex = { texture: parts[0] };
	if (parts.length >= 12) tex.vertex = [Number(parts[9]) / 255, Number(parts[10]) / 255, Number(parts[11]) / 255, 1];
	const { inner } = textureInner(tex, w, h);
	return `<span style="display:inline-block;position:relative;width:${w}px;height:${h}px;vertical-align:middle;margin:0 1px">${inner}</span>`;
}
function textHTML(line, state, size) {
	let out = '';
	let i = 0;
	let open = false;
	const openSpan = () => { out += `<span style="color:${state.color}">`; open = true; };
	const closeSpan = () => { if (open) { out += '</span>'; open = false; } };
	openSpan();
	while (i < line.length) {
		const ch = line[i];
		if (ch === '|' && i + 1 < line.length) {
			const nx = line[i + 1];
			if (nx === 'c' && /^[0-9a-fA-F]{8}$/.test(line.slice(i + 2, i + 10))) {
				closeSpan();
				state.color = '#' + line.slice(i + 4, i + 10);
				openSpan();
				i += 10; continue;
			}
			if (nx === 'r') { closeSpan(); state.color = state.base; openSpan(); i += 2; continue; }
			if (nx === '|') { out += '|'; i += 2; continue; }
			if (nx === 'T' || nx === 'A') {
				const end = line.indexOf(nx === 'T' ? '|t' : '|a', i + 2);
				const body = line.slice(i + 2, end < 0 ? line.length : end);
				out += inlineIcon(body, size);
				i = end < 0 ? line.length : end + 2; continue;
			}
		}
		out += esc(ch);
		i++;
	}
	closeSpan();
	return out;
}

// ---------------------------------------------------------------------------
// Frames: backdrops, templates, edit boxes, sliders
// ---------------------------------------------------------------------------
function backdropHTML(b, w, h) {
	const bgName = baseName(b.bgFile), edgeName = baseName(b.edgeFile);
	const ins = b.insets || {};
	const col = b.color || [1, 1, 1, 1];
	let bg = '';
	if (bgName) {
		let css;
		if (/^ui-dialogbox-background-dark$/.test(bgName)) css = rgba([0.17, 0.14, 0.12, 0.93], col);
		else if (/^ui-dialogbox-background$/.test(bgName)) css = rgba([0.13, 0.13, 0.16, 0.92], col);
		else if (/^ui-background-rock$/.test(bgName)) css = `repeating-radial-gradient(circle at 30% 40%,${rgba([0.43, 0.42, 0.4, 1], col)} 0 3px,${rgba([0.36, 0.35, 0.33, 1], col)} 3px 7px)`;
		else if (/^ui-sliderbar-background$/.test(bgName)) css = 'rgba(0,0,0,.55)';
		else css = rgba([1, 1, 1, 1], col);    // tooltip background and white8x8: a white texture, tinted
		bg = fill(`left:${px(ins.left || 0)};right:${px(ins.right || 0)};top:${px(ins.top || 0)};bottom:${px(ins.bottom || 0)};background:${css};border-radius:${/dialogbox/.test(bgName) ? 6 : /tooltip/.test(bgName) ? 4 : 0}px`);
	}
	let edge = '';
	if (edgeName) {
		const bc = b.border || [1, 1, 1, 1];
		if (/^ui-dialogbox-border$/.test(edgeName)) {
			const t = Math.max(3, Math.round((b.edgeSize || 32) / 5.5));
			edge = fill(`inset:0;border:${t}px ridge ${rgba([0.85, 0.73, 0.48, 1], bc)};border-radius:8px;box-shadow:0 0 0 1px #000,inset 0 0 0 1px #000,0 4px 12px rgba(0,0,0,.6)`);
		} else if (/^ui-tooltip-border$/.test(edgeName)) {
			const t = (b.edgeSize || 16) >= 14 ? 2 : 1;
			edge = fill(`inset:${t}px;border:${t}px solid ${rgba([1, 1, 1, 1], bc)};border-radius:4px;box-shadow:0 0 0 1px rgba(0,0,0,.7)`);
		} else if (/^ui-sliderbar-border$/.test(edgeName)) {
			edge = fill('left:3px;right:3px;top:0;bottom:0;border:1px solid #666;border-radius:4px');
		} else {
			edge = fill(`inset:0;border:${px(Math.max(1, b.edgeSize || 1))} solid ${rgba([1, 1, 1, 1], bc)}`);
		}
	}
	return bg + edge;
}

function nineHTML() {
	return fill('inset:0;border:4px solid #8f8f95;border-radius:5px;box-shadow:0 0 0 1px #111,inset 0 0 0 2px #2b2b2e,0 4px 12px rgba(0,0,0,.6)') +
		fill('left:4px;right:4px;top:4px;height:20px;background:linear-gradient(#66666c,#2e2e33);border-bottom:1px solid #111');
}

function frameHTML(f) {
	const { w, h } = f.rect;
	let inner = '';
	if (f.backdrop) inner += backdropHTML(f.backdrop, w, h);
	if (f.nineSlice) inner += nineHTML();
	const tpl = f.template || '';
	if (/UIPanelButton/.test(tpl)) {
		const on = f.enabled !== false;
		const bg = on ? (f.hover ? 'linear-gradient(#c8301f,#701209)' : 'linear-gradient(#a8241a,#5a0d08)') : 'linear-gradient(#5a5a5a,#2c2c2c)';
		inner += fill(`inset:0;border-radius:4px;background:${bg};border:1px solid ${on ? '#d9a74a' : '#777'};box-shadow:inset 0 1px 0 rgba(255,255,255,.25),0 1px 2px #000`);
	} else if (/CheckButton|RadioButton/.test(tpl) || f.kind === 'CheckButton') {
		const on = f.enabled !== false;
		inner += fill(`inset:18%;border:1px solid ${on ? '#9a9a9a' : '#555'};background:rgba(0,0,0,.65);border-radius:${f.radio ? '50%' : '2px'};box-shadow:inset 0 1px 2px #000`);
		if (f.checked) inner += glyph('✓', w, h, on ? '#ffd100' : '#888', 0.9, 'font-weight:bold;text-shadow:0 1px 1px #000');
	} else if (/UIPanelCloseButton/.test(tpl)) {
		inner += closeBox(w, h);
	}
	if (f.kind === 'EditBox') {
		if (/InputBox|SearchBox/.test(tpl)) {
			inner += fill(`left:-5px;right:0;top:0;bottom:0;background:rgba(0,0,0,.55);border:1px solid ${f.focus ? '#c9a24a' : '#5d5d5d'};border-radius:3px;box-shadow:inset 0 1px 3px #000`);
		}
		const size = f.font.size;
		const align = { LEFT: 'left', CENTER: 'center', RIGHT: 'right' }[f.justifyH] || 'left';
		const state = { base: rgba(f.font.color), color: rgba(f.font.color) };
		const caret = f.focus ? '<span style="display:inline-block;width:1px;height:1em;background:#fff;vertical-align:middle;margin-left:1px"></span>' : '';
		const txt = textHTML(f.text || '', state, size) + caret;
		inner += f.multi
			? `<div style="position:absolute;inset:3px 4px;font-size:${size}px;line-height:1.25;white-space:pre-wrap;overflow:hidden;text-align:${align}">${txt}</div>`
			: `<div style="position:absolute;left:0;right:0;top:0;bottom:0;display:flex;align-items:center;font-size:${size}px;white-space:pre;overflow:hidden;text-align:${align}"><div style="width:100%">${txt}</div></div>`;
	}
	if (f.kind === 'Slider') {
		const tw = f.thumbW || 16, th = f.thumbH || 24;
		const range = (f.max || 0) - (f.min || 0);
		const t = range > 0 ? ((f.value - f.min) / range) * (h - th) : 0;
		if (!f.backdrop) inner += fill('left:25%;right:25%;top:0;bottom:0;background:rgba(0,0,0,.5);border:1px solid #555;border-radius:4px');
		inner += `<div style="position:absolute;left:${px((w - tw) / 2)};top:${px(t)};width:${tw}px;height:${th}px">${textureInner({ texture: f.thumb || 'UI-ScrollBar-Knob' }, tw, th).inner}</div>`;
	}
	return inner;
}

// ---------------------------------------------------------------------------
// Page
// ---------------------------------------------------------------------------
function clipCSS(it) {
	const c = it.clip;
	if (!c) return '';
	const { x, y, w, h } = it.rect;
	const t = Math.max(0, c.y - y), l = Math.max(0, c.x - x);
	const r = Math.max(0, x + w - (c.x + c.w)), b = Math.max(0, y + h - (c.y + c.h));
	if (t >= h || l >= w || r >= w || b >= h) return 'display:none;';
	if (!t && !l && !r && !b) return '';
	return `clip-path:inset(${px(t)} ${px(r)} ${px(b)} ${px(l)});`;
}

export function renderHTML(dump, { title = 'preview' } = {}) {
	const { w: W, h: H } = dump.screen;
	const unknown = new Set();
	const parts = [];
	for (const it of dump.items) {
		const { x, y, w, h } = it.rect;
		if (w <= 0 && h <= 0 && it.type !== 'text') continue;
		const box = `left:${px(x)};top:${px(y)};width:${px(w)};height:${px(h)};opacity:${Math.round(it.alpha * 1000) / 1000};${clipCSS(it)}`;
		if (it.type === 'frame') {
			const inner = frameHTML(it);
			if (inner) parts.push(`<div class="f" data-kind="${esc(it.kind)}"${it.name ? ` data-name="${esc(it.name)}"` : ''} style="${box}">${inner}</div>`);
		} else if (it.type === 'texture') {
			const { inner, known, name } = textureInner(it, w, h);
			if (!known) unknown.add(name);
			const filt = [];
			if (it.desaturated) filt.push('grayscale(1) brightness(.75)');
			const v = it.vertex;
			if (v && !it.color && !it.gradient && !/questlogtitlehighlight|white8x8/.test(name || '')) {
				const avg = (v[0] + v[1] + v[2]) / 3;
				if (avg < 0.98) filt.push(`brightness(${Math.round(avg * 100) / 100})`);
			}
			const op = v && !it.color && !it.gradient ? (v[3] ?? 1) : 1;
			parts.push(`<div class="t" style="${box}${filt.length ? `filter:${filt.join(' ')};` : ''}${op < 1 ? `opacity:${Math.round(it.alpha * op * 1000) / 1000};` : ''}">${inner}</div>`);
		} else if (it.type === 'text') {
			if (!it.lines.some((l) => l.length)) continue;
			const base = rgba(it.color);
			const state = { base, color: base };
			const align = { LEFT: 'left', CENTER: 'center', RIGHT: 'right' }[it.justifyH] || 'center';
			const valign = { TOP: 'flex-start', MIDDLE: 'center', BOTTOM: 'flex-end' }[it.justifyV] || 'center';
			const lineCSS = it.fixedWidth && !it.wrap ? 'white-space:pre;overflow:hidden;text-overflow:ellipsis;' : 'white-space:pre;';
			const lines = it.lines.map((l) => `<div style="${lineCSS}height:${it.lineHeight}px;line-height:${it.lineHeight}px">${textHTML(l, state, it.size) || '&#8203;'}</div>`).join('');
			const wcss = it.fixedWidth ? '' : 'overflow:visible;';
			parts.push(`<div class="s" style="${box}${wcss}display:flex;flex-direction:column;justify-content:${valign};text-align:${align};font-size:${it.size}px">${lines}</div>`);
		}
	}
	return `<!doctype html><meta charset="utf-8">
<html><head><title>${esc(title)}</title>
<style>
html,body{margin:0;padding:0;background:#0b0d10}
#screen{position:relative;width:${W}px;height:${H}px;overflow:hidden;
 background:radial-gradient(ellipse at 30% 20%,#2b3a2e 0,#14201a 45%,#0a0f0d 100%);
 font-family:"Friz Quadrata TT","Trebuchet MS","Gill Sans",Verdana,sans-serif}
#screen>div{position:absolute;box-sizing:border-box}
#screen div div{box-sizing:border-box}
.s{text-shadow:1px 1px 0 #000;letter-spacing:-0.1px}
</style></head><body><div id="screen">
${parts.join('\n')}
</div></body></html>
<!-- unknown textures: ${esc([...unknown].join(', '))} -->
`;
}

export function unknownTextures(html) {
	const m = html.match(/<!-- unknown textures: (.*) -->/);
	return m && m[1] ? m[1].split(', ') : [];
}
