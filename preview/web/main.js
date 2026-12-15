// The page side of the preview. The Lua shim (preview/shim) decides WHAT is on
// screen and sends a draw list once per changed frame; this file turns each
// entry into an absolutely positioned element and feeds mouse/keyboard back.
(() => {
  'use strict';
  const $ = (id) => document.getElementById(id);
  const stage = $('stage'), ui = $('ui'), measureBox = $('measure'), measureSpan = measureBox.firstElementChild;

  let zoom = parseFloat(localStorage.getItem('preview.zoom') || '1') || 1;
  let cb = null;            // functions exported by the Lua side
  let mouseX = 0, mouseY = 0, hoverId = 0;
  let data = null, savedKey = '', lastSaved = null, resetting = false;
  const errors = [], warnings = [], missingGlobals = [];

  // --- small helpers --------------------------------------------------------
  const rgba = (c, mul) => `rgba(${Math.round(c[0] * 255)},${Math.round(c[1] * 255)},${Math.round(c[2] * 255)},${(c[3] ?? 1) * (mul ?? 1)})`;
  const rgb = (c) => `rgb(${Math.round(c[0] * 255)},${Math.round(c[1] * 255)},${Math.round(c[2] * 255)})`;
  const isWhite = (c) => !c || (c[0] >= 0.999 && c[1] >= 0.999 && c[2] >= 0.999);
  const escapeHtml = (s) => s.replace(/[&<>"]/g, (ch) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[ch]));
  const WHITE = 'interface/buttons/white8x8';

  function fontFamily(file) {
    const base = String(file).replace(/\\/g, '/').split('/').pop().toLowerCase();
    if (base.startsWith('arial')) return 'var(--arialn)';
    return 'var(--friz)';
  }

  // --- textures -------------------------------------------------------------
  // state per file: undefined = not asked yet, 'loading', 'ok', 'missing'
  const tex = new Map();
  let redrawQueued = false;
  const texUrl = (file) => '/tex/' + file.split('/').map(encodeURIComponent).join('/');
  function texState(file) {
    let st = tex.get(file);
    if (st) return st;
    tex.set(file, 'loading');
    const img = new Image();
    const done = (state) => { tex.set(file, state); updateStatus(); queueRedraw(); };
    img.onload = () => done('ok');
    img.onerror = () => done('missing');
    img.src = texUrl(file);
    return 'loading';
  }
  function queueRedraw() {
    if (redrawQueued) return;
    redrawQueued = true;
    requestAnimationFrame(() => {
      redrawQueued = false;
      for (const rec of records.values()) rec.raw = null;
      if (lastDraw !== null) render(lastDraw);
    });
  }

  // Paints `file` into el. opts: size/pos/repeat (CSS background values), tint [r,g,b].
  // Returns false when there is no image (caller decides what to show instead).
  function paint(el, file, opts) {
    const s = el.style;
    s.backgroundImage = s.maskImage = s.webkitMaskImage = '';
    s.backgroundColor = s.backgroundBlendMode = '';
    if (file === WHITE) {
      s.backgroundColor = opts.tint ? rgb(opts.tint) : '#fff';
      return true;
    }
    if (texState(file) !== 'ok') return false;
    const url = `url("${texUrl(file)}")`;
    s.backgroundImage = url;
    s.backgroundSize = opts.size || '100% 100%';
    s.backgroundPosition = opts.pos || '0 0';
    s.backgroundRepeat = opts.repeat || 'no-repeat';
    if (opts.tint && !isWhite(opts.tint)) {
      // vertex colour: multiply the art by the colour, keep the art's own transparency
      s.backgroundColor = rgb(opts.tint);
      s.backgroundBlendMode = 'multiply';
      s.maskImage = s.webkitMaskImage = url;
      s.maskSize = s.webkitMaskSize = s.backgroundSize;
      s.maskPosition = s.webkitMaskPosition = s.backgroundPosition;
      s.maskRepeat = s.webkitMaskRepeat = s.backgroundRepeat;
    }
    return true;
  }

  // --- WoW text markup -> HTML ------------------------------------------------
  const MARKUP = /\|c([0-9a-fA-F]{8})|\|r|\|T([^|]*)\|t|\|A([^|]*)\|a|\|n|\|\||\|H[^|]*\|h|\|h|\|K[^|]*\|k/g;
  function inlineIcon(spec, size) {
    const p = spec.split(':');
    const file = p[0].replace(/\\/g, '/').toLowerCase().replace(/\.(blp|tga|png)$/, '');
    let h = parseFloat(p[1]) || 0, w = parseFloat(p[2]) || 0;
    if (!h) h = size;
    if (!w) w = h;
    let style = `width:${w}px;height:${h}px;`;
    if (texState(file) === 'ok') {
      const tw = parseFloat(p[5]), th = parseFloat(p[6]);
      let l = 0, r = 1, t = 0, b = 1;
      if (tw && th) { l = (parseFloat(p[7]) || 0) / tw; r = (parseFloat(p[8]) || tw) / tw; t = (parseFloat(p[9]) || 0) / th; b = (parseFloat(p[10]) || th) / th; }
      const sw = (r - l) || 1, sh = (b - t) || 1;
      const url = `url(&quot;${texUrl(file)}&quot;)`;
      style += `background-image:${url};background-size:${w / sw}px ${h / sh}px;background-position:${-l * w / sw}px ${-t * h / sh}px;`;
      if (p[11] !== undefined && p[11] !== '') {
        style += `background-color:rgb(${+p[11]},${+p[12]},${+p[13]});background-blend-mode:multiply;` +
          `-webkit-mask:${url} ${-l * w / sw}px ${-t * h / sh}px / ${w / sw}px ${h / sh}px no-repeat;mask:${url} ${-l * w / sw}px ${-t * h / sh}px / ${w / sw}px ${h / sh}px no-repeat;`;
      }
    }
    return `<span class="ic" style="${style}"></span>`;
  }
  const htmlCache = new Map();
  function toHtml(text, size) {
    const key = size + '\u0001' + text;
    let html = htmlCache.get(key);
    if (html !== undefined) return html;
    let out = '', last = 0, open = 0, m;
    MARKUP.lastIndex = 0;
    while ((m = MARKUP.exec(text))) {
      out += escapeHtml(text.slice(last, m.index));
      last = MARKUP.lastIndex;
      const tok = m[0];
      if (m[1]) { out += `<span style="color:#${m[1].slice(2)}">`; open++; }
      else if (tok === '|r') { if (open) { out += '</span>'; open--; } }
      else if (m[2] !== undefined) out += inlineIcon(m[2], size);
      else if (m[3] !== undefined) out += `<span class="ic" style="width:${size}px;height:${size}px"></span>`;
      else if (tok === '|n') out += '\n';
      else if (tok === '||') out += '|';
    }
    out += escapeHtml(text.slice(last));
    while (open--) out += '</span>';
    if (htmlCache.size > 5000) htmlCache.clear();
    htmlCache.set(key, out);
    return out;
  }

  function measure(text, file, size, flags, width, spacing) {
    const s = measureSpan.style;
    s.fontFamily = fontFamily(file);
    s.fontSize = size + 'px';
    if (width) {
      measureBox.style.width = width + 'px';
      s.whiteSpace = 'pre-wrap';
      s.display = 'block';
    } else {
      measureBox.style.width = 'max-content';
      s.whiteSpace = 'pre';
      s.display = 'inline-block';
    }
    s.lineHeight = spacing ? `calc(1.08em + ${spacing}px)` : '';
    measureSpan.innerHTML = toHtml(text, size);
    return measureSpan.getBoundingClientRect();
  }

  // --- drawing ----------------------------------------------------------------
  const records = new Map();   // key -> { el, raw, obj }
  let lastDraw = null, frameNo = 0;

  const BUILD = {
    x(o, el) {
      const s = el.style;
      let alpha = o.a;
      el.classList.remove('gap');
      s.filter = o.ds ? 'grayscale(1)' : '';
      s.mixBlendMode = o.bl === 'ADD' ? 'plus-lighter' : '';
      if (o.k === 'c') {
        s.backgroundImage = s.maskImage = s.webkitMaskImage = '';
        const c = o.vc ? [o.col[0] * o.vc[0], o.col[1] * o.vc[1], o.col[2] * o.vc[2], o.col[3] * o.vc[3]] : o.col;
        s.backgroundColor = rgba(c);
      } else if (o.k === 'g') {
        s.maskImage = s.webkitMaskImage = '';
        s.backgroundColor = '';
        s.backgroundSize = '100% 100%';
        s.backgroundPosition = '0 0';
        s.backgroundImage = `linear-gradient(${o.o === 'H' ? 'to right' : 'to top'}, ${rgba(o.c1)}, ${rgba(o.c2)})`;
      } else {
        const tc = o.tc || [0, 1, 0, 1];
        const sw = (tc[1] - tc[0]) || 1, sh = (tc[3] - tc[2]) || 1;
        const ok = o.k === 'f' && paint(el, o.f, {
          size: `${o.w / sw}px ${o.h / sh}px`, pos: `${-tc[0] * o.w / sw}px ${-tc[2] * o.h / sh}px`, tint: o.vc,
        });
        if (!ok) {
          el.style.backgroundImage = el.style.backgroundColor = '';
          if (o.k !== 'f' || tex.get(o.f) === 'missing') { el.classList.add('gap'); el.title = o.f; }
        }
        if (o.vc) alpha *= o.vc[3];
      }
      s.opacity = alpha;
    },

    s(o, el) {
      const s = el.style;
      el.classList.toggle('nowrap', !o.wr);
      s.justifyContent = o.jh === 'LEFT' ? 'flex-start' : o.jh === 'RIGHT' ? 'flex-end' : 'center';
      s.alignItems = o.jv === 'TOP' ? 'flex-start' : o.jv === 'BOTTOM' ? 'flex-end' : 'center';
      s.textAlign = o.jh === 'LEFT' ? 'left' : o.jh === 'RIGHT' ? 'right' : 'center';
      s.fontFamily = fontFamily(o.ff);
      s.fontSize = o.fs + 'px';
      s.color = rgb(o.col);
      s.opacity = o.a * o.col[3];
      const outline = /OUTLINE/i.test(o.fl);
      s.textShadow = outline ? '1px 0 0 #000,-1px 0 0 #000,0 1px 0 #000,0 -1px 0 #000' : o.sh ? '1px 1px 0 rgba(0,0,0,0.9)' : '';
      let span = el.firstElementChild;
      if (!span) { span = document.createElement('span'); el.appendChild(span); }
      span.style.lineHeight = o.sp ? `calc(1.08em + ${o.sp}px)` : '';
      span.style.width = o.wr ? '100%' : '';
      const html = toHtml(o.s, o.fs);
      if (el._html !== html) { span.innerHTML = html; el._html = html; }
    },

    b(o, el) {
      el.style.opacity = o.a;
      el.textContent = '';
      const add = () => { const d = document.createElement('div'); el.appendChild(d); return d; };
      if (o.bg) {
        const d = add();
        const [l, r, t, b] = o.ins;
        Object.assign(d.style, { left: l + 'px', top: t + 'px', width: Math.max(0, o.w - l - r) + 'px', height: Math.max(0, o.h - t - b) + 'px', opacity: o.bgc[3] });
        const size = o.tile && o.ts > 0 ? `${o.ts}px ${o.ts}px` : o.tile ? 'auto' : '100% 100%';
        paint(d, o.bg, { size, repeat: o.tile ? 'repeat' : 'no-repeat', tint: o.bgc });
      }
      if (o.ed) {
        const e = o.es;
        if (o.ed === WHITE) {
          const d = add();
          Object.assign(d.style, { left: 0, top: 0, width: o.w + 'px', height: o.h + 'px', border: `${e}px solid ${rgba(o.ec)}`, boxSizing: 'border-box' });
        } else if (texState(o.ed) === 'ok') {
          // Blizzard edge files hold 8 pieces side by side: left, right, top, bottom, then the 4 corners.
          const piece = (col, x, y, w, h, rotate) => {
            const d = add();
            Object.assign(d.style, { left: x + 'px', top: y + 'px', width: w + 'px', height: h + 'px', opacity: o.ec[3] });
            if (rotate) d.style.transform = 'rotate(90deg)';
            paint(d, o.ed, { size: `${8 * e}px ${e}px`, pos: `${-col * e}px 0`, repeat: 'repeat-y', tint: o.ec });
          };
          const iw = Math.max(0, o.w - 2 * e), ih = Math.max(0, o.h - 2 * e);
          piece(0, 0, e, e, ih);                                  // left
          piece(1, o.w - e, e, e, ih);                            // right
          piece(2, e + iw / 2 - e / 2, e / 2 - iw / 2, e, iw, true);            // top (stored sideways)
          piece(3, e + iw / 2 - e / 2, o.h - e / 2 - iw / 2, e, iw, true);      // bottom
          piece(4, 0, 0, e, e);
          piece(5, o.w - e, 0, e, e);
          piece(6, 0, o.h - e, e, e);
          piece(7, o.w - e, o.h - e, e, e);
        }
      }
    },

    m(o, el) {
      el.dataset.id = o.id;
    },

    e(o, el) {
      const s = el.style;
      el.dataset.id = o.id;
      s.fontFamily = fontFamily(o.ff);
      s.fontSize = o.fs + 'px';
      s.color = rgb(o.col);
      s.opacity = o.a;
      s.textAlign = o.jh === 'CENTER' ? 'center' : o.jh === 'RIGHT' ? 'right' : 'left';
      s.textShadow = '1px 1px 0 rgba(0,0,0,0.9)';
      el.maxLength = o.max > 0 ? o.max : 524288;
      el.inputMode = o.num ? 'numeric' : 'text';
      el.disabled = !o.en;
      if (el.value !== o.s) el.value = o.s;
      if (o.fo && document.activeElement !== el) el.focus({ preventScroll: true });
      else if (!o.fo && document.activeElement === el) el.blur();
    },
  };

  function render(str) {
    lastDraw = str;
    frameNo++;
    const order = [];
    if (str) {
      for (const line of str.split('\n')) {
        const bar = line.indexOf('|');
        const key = line.slice(0, bar);
        let rec = records.get(key);
        if (!rec) {
          const kind = key[0];
          const el = document.createElement(kind === 'e' ? 'input' : 'div');
          el.className = kind;
          if (kind === 'e') { el.type = 'text'; el.spellcheck = false; el.autocomplete = 'off'; }
          ui.appendChild(el);
          rec = { el, raw: null, obj: null, shown: true };
          records.set(key, rec);
        }
        if (rec.raw !== line) {
          const o = JSON.parse(line.slice(bar + 1));
          const s = rec.el.style;
          s.left = o.x + 'px'; s.top = o.y + 'px'; s.width = o.w + 'px'; s.height = o.h + 'px';
          let visible = true;
          if (o.c) {
            const t = Math.max(0, o.c[1] - o.y), l = Math.max(0, o.c[0] - o.x);
            const b = Math.max(0, o.y + o.h - (o.c[1] + o.c[3])), r = Math.max(0, o.x + o.w - (o.c[0] + o.c[2]));
            visible = t + b < o.h && l + r < o.w;
            s.clipPath = t || l || b || r ? `inset(${t}px ${r}px ${b}px ${l}px)` : '';
          } else if (s.clipPath) s.clipPath = '';
          rec.clipped = !visible;
          BUILD[o.t](o, rec.el);
          rec.raw = line;
          rec.obj = o;
        }
        rec.seen = frameNo;
        order.push(rec);
      }
    }
    for (const rec of records.values()) {
      const show = rec.seen === frameNo && !rec.clipped;
      if (show !== rec.shown) { rec.el.style.display = show ? '' : 'none'; rec.shown = show; }
      if (rec.seen !== frameNo) rec.raw = null;
    }
    order.sort((a, b) => a.obj.z - b.obj.z);
    for (let i = 0; i < order.length; i++) {
      if (order[i].zi !== i) { order[i].el.style.zIndex = i; order[i].zi = i; }
    }
    if (records.size > 6000) {            // forget elements that have not been used for a while
      for (const [key, rec] of records) if (frameNo - rec.seen > 600) { rec.el.remove(); records.delete(key); }
    }
  }

  // --- status / chat / errors -----------------------------------------------
  function updateStatus() {
    const st = $('status');
    const gone = [...tex.values()].filter((v) => v === 'missing').length;
    const parts = [];
    if (errors.length) parts.push(errors.length + (errors.length === 1 ? ' Lua error' : ' Lua errors'));
    if (warnings.length) parts.push(warnings.length + (warnings.length === 1 ? ' warning' : ' warnings'));
    if (gone) parts.push(gone + ' missing textures');
    st.textContent = parts.join(' · ') || 'no errors';
    st.classList.toggle('bad', errors.length > 0);
    const box = $('errors');
    box.innerHTML = '';
    const section = (title, items, cls) => {
      if (!items.length) return;
      const h = document.createElement('h3'); h.textContent = title; box.appendChild(h);
      for (const item of items) { const p = document.createElement('pre'); p.className = cls; p.textContent = item; box.appendChild(p); }
    };
    section('Lua errors', errors, '');
    section('Warnings', warnings, 'warn');
    section('Textures with no image', [...tex].filter(([, v]) => v === 'missing').map(([k]) => k), 'warn');
    if (!box.childElementCount) box.innerHTML = '<h3>Nothing to report</h3>';
  }
  function pushUnique(list, msg) {
    if (!list.includes(msg) && list.length < 200) { list.push(msg); updateStatus(); }
  }
  function chat(msg) {
    const box = $('chat');
    const line = document.createElement('div');
    line.innerHTML = toHtml(String(msg), 13);
    box.appendChild(line);
    while (box.childElementCount > 12) box.firstElementChild.remove();
    setTimeout(() => line.remove(), 15000);
    console.log('[chat]', String(msg).replace(/\|c[0-9a-fA-F]{8}|\|r/g, ''));
  }

  // --- host object the Lua side talks to ---------------------------------------
  window.__wowhost = {
    addonName: '', locale: 'enUS',
    readFile: (p) => (data && p in data.files ? data.files[p] : null),
    tocFields: () => Object.entries(data.tocFields).map(([k, v]) => k + '=' + v).join('\n'),
    addonFiles: () => data.tocFiles.join('\n'),
    startup: () => (data.startup || []).join('\n'),
    loadSaved: () => localStorage.getItem(savedKey) || '',
    measureW: (text, file, size, flags) => measure(text, file, size, flags, 0, 0).width + 0.5,
    measureH: (text, file, size, flags, width, spacing) => measure(text, file, size, flags, width >= 100000 ? 0 : width, spacing).height,
    render,
    chat,
    error: (m) => { console.error(m); pushUnique(errors, String(m)); },
    warn: (m) => { console.warn(m); pushUnique(warnings, String(m)); },
    missing: (k) => missingGlobals.push(k),
    sound: () => {},
    reload: () => location.reload(),
    ready: (tick, dispatch, slash, setState, saved, fire) => { cb = { tick, dispatch, slash, setState, saved, fire }; },
  };

  // --- input --------------------------------------------------------------------
  const BUTTONS = ['LeftButton', 'MiddleButton', 'RightButton'];
  const idOf = (target) => (target && target.dataset && target.parentNode === ui && target.dataset.id ? +target.dataset.id : 0);
  const call = (kind, id, a) => { if (cb) cb.dispatch(kind, id || 0, a); };

  function trackMouse(e) {
    const r = stage.getBoundingClientRect();
    mouseX = (e.clientX - r.left) / zoom;
    mouseY = (e.clientY - r.top) / zoom;
  }
  function hover(id) {
    if (id === hoverId) return;
    if (hoverId) call('leave', hoverId);
    hoverId = id;
    if (id) call('enter', id);
  }
  document.addEventListener('mousemove', trackMouse);
  stage.addEventListener('mouseover', (e) => hover(e.target.tagName === 'INPUT' ? 0 : idOf(e.target)));
  stage.addEventListener('mouseleave', () => hover(0));
  stage.addEventListener('mousedown', (e) => {
    trackMouse(e);
    const isInput = e.target.tagName === 'INPUT';
    if (!isInput) e.preventDefault();
    hover(isInput ? 0 : idOf(e.target));
    call('down', isInput ? 0 : idOf(e.target), BUTTONS[e.button] || 'LeftButton');
  });
  window.addEventListener('mouseup', (e) => {
    trackMouse(e);
    call('up', e.target && e.target.tagName !== 'INPUT' ? idOf(e.target) : 0, BUTTONS[e.button] || 'LeftButton');
  });
  stage.addEventListener('wheel', (e) => {
    e.preventDefault();
    const id = idOf(e.target);
    if (id) call('wheel', id, e.deltaY < 0 ? 1 : -1);
  }, { passive: false });
  stage.addEventListener('contextmenu', (e) => e.preventDefault());

  ui.addEventListener('input', (e) => call('text', idOf(e.target), e.target.value));
  ui.addEventListener('focusin', (e) => call('focus', idOf(e.target)));
  ui.addEventListener('focusout', (e) => call('blur', idOf(e.target)));
  ui.addEventListener('keydown', (e) => {
    if (e.key === 'Enter') { call('enterkey', idOf(e.target)); e.preventDefault(); }
    else if (e.key === 'Escape') { call('esckey', idOf(e.target)); e.preventDefault(); }
    e.stopPropagation();
  });
  document.addEventListener('keydown', (e) => {
    if (e.target.closest('#bar') || e.ctrlKey || e.metaKey || e.altKey) return;
    const key = e.key === 'Escape' ? 'ESCAPE' : e.key === 'Enter' ? 'ENTER' : e.key === ' ' ? 'SPACE' : e.key.length === 1 ? e.key.toUpperCase() : e.key.toUpperCase();
    call('key', 0, key);
  });

  // --- toolbar --------------------------------------------------------------------
  function applyZoom() {
    ui.style.transform = `scale(${zoom})`;
    $('zoom').value = String(zoom);
  }
  $('zoom').addEventListener('change', (e) => {
    zoom = parseFloat(e.target.value) || 1;
    localStorage.setItem('preview.zoom', String(zoom));
    applyZoom();
  });
  $('slash').addEventListener('submit', (e) => {
    e.preventDefault();
    const text = $('cmd').value.trim();
    if (text && cb) { localStorage.setItem('preview.cmd', text); cb.slash(text); }
  });
  for (const key of ['inGroup', 'isLeader', 'inCombat']) {
    $(key).addEventListener('change', (e) => { if (cb) cb.setState(key, e.target.checked); });
  }
  $('gaps').addEventListener('change', (e) => document.body.classList.toggle('hide-gaps', !e.target.checked));
  $('status').addEventListener('click', () => $('errors').classList.toggle('open'));
  $('reload').addEventListener('click', () => location.reload());
  $('reset').addEventListener('click', () => { resetting = true; localStorage.removeItem(savedKey); location.reload(); });

  function save() {
    if (!cb || resetting) return;
    try {
      const s = cb.saved();
      if (typeof s === 'string' && s !== lastSaved) { localStorage.setItem(savedKey, s); lastSaved = s; }
    } catch (err) { console.warn('could not save settings', err); }
  }
  window.addEventListener('beforeunload', save);

  // --- start ------------------------------------------------------------------------
  async function start() {
    applyZoom();
    data = await (await fetch('/api/bundle')).json();
    const host = window.__wowhost;
    host.addonName = data.addonName;
    host.locale = data.locale || 'enUS';
    savedKey = 'preview.saved.' + data.addonName;
    $('title').innerHTML = escapeHtml(data.addonName) + (data.tocFields.Version ? ` <small>${escapeHtml(data.tocFields.Version)}</small>` : '');
    document.title = data.addonName + ' preview';
    $('cmd').value = localStorage.getItem('preview.cmd') || (data.startup && data.startup[0]) || '';
    // The game's own fonts are optional (see README): text is measured with them, so load them first.
    for (const [family, wanted] of [['WoWFriz', 'frizqt__.ttf'], ['WoWArialN', 'arialn.ttf']]) {
      const file = (data.fonts || []).find((f) => f.toLowerCase() === wanted);
      if (!file) continue;
      try {
        const face = new FontFace(family, 'url(/fonts/' + encodeURIComponent(file) + ')');
        document.fonts.add(await face.load());
      } catch (err) { console.warn('could not load font', file, err); }
    }
    try {
      fengari.load(data.files['shim/boot.lua'], '@shim/boot.lua')();
    } catch (err) {
      host.error('boot: ' + (err && err.message || err));
    }
    $('splash').remove();
    updateStatus();
    if (missingGlobals.length) console.debug('Globals the addon looked for that the preview does not provide:', missingGlobals.sort().join(', '));
    const loop = (t) => {
      if (cb) {
        const w = stage.clientWidth / zoom, h = stage.clientHeight / zoom;
        ui.style.width = w + 'px'; ui.style.height = h + 'px';
        try { cb.tick(t / 1000, mouseX, h - mouseY, w, h); } catch (err) { host.error('tick: ' + (err && err.message || err)); }
      }
      requestAnimationFrame(loop);
    };
    requestAnimationFrame(loop);
    setInterval(save, 2000);
    new EventSource('/api/events').onmessage = () => { save(); location.reload(); };
  }
  start().catch((err) => { $('splash').textContent = 'Could not start: ' + err.message; console.error(err); });
})();
