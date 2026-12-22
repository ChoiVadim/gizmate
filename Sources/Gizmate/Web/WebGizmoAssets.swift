import AppKit

/// The page-side half of a web gizmo: `window.gizmate`, the console capture,
/// a localStorage of its own, and the kit's CSS. The guides an agent reads are in `WebGizmoGuides.swift`.
enum WebGizmoAssets {
    static let sampleSelection = "Gizmate preview: this is sample selected text. Lunch with Sam on Friday at 12:30 costs $42."

    @MainActor
    static func bridgeScript(gizmo: WebGizmo, mode: WebGizmoInstance.Mode, storage: [String: String], option: String?, window: String? = nil,
                             windowRadius: CGFloat = WebGizmoPanel.cornerRadius) -> String {
        let places = WebGizmo.Place.allCases.filter(gizmo.places.contains).map(\.rawValue)
        let info: [String: Any] = ["id": gizmo.id, "name": gizmo.name, "places": places, "folder": gizmo.folder.path,
                                   "home": FileManager.default.homeDirectoryForCurrentUser.path, "edge": gizmo.edge?.rawValue ?? NSNull(),
                                   "mode": mode.rawValue, "preview": mode == .preview, "option": option ?? NSNull(), "window": window ?? NSNull()]
        let values = ["__GIZMO__": json(info), "__STORAGE__": json(storage), "__CSS__": style(accent: accentHex, radius: windowRadius)]
        return pieces.map { $0.utf8.count < 16 ? values[$0] ?? $0 : $0 }.joined()
    }

    /// The script cut at its placeholders once: searching all of it for each of them was 2 ms a page.
    @MainActor private static let pieces: [String] = {
        var pieces = [script.replacingOccurrences(of: "__COMPONENTS__", with: WebComponentRegistry.js)]
        for name in ["__GIZMO__", "__STORAGE__", "__CSS__"] {
            pieces = pieces.flatMap { piece -> [String] in
                guard let at = piece.range(of: name) else { return [piece] }
                return [String(piece[..<at.lowerBound]), name, String(piece[at.upperBound...])]
            }
        }
        return pieces
    }()

    /// The kit's CSS as a JavaScript string, the same for every page until the accent colour changes.
    @MainActor private static func style(accent: String, radius: CGFloat) -> String {
        let key = "\(accent) \(radius)"
        if let known = styles[key] { return known }
        let made = json(css.replacingOccurrences(of: "__ACCENT__", with: accent).replacingOccurrences(of: "__RADIUS__", with: "\(radius)"))
        styles[key] = made
        return made
    }
    @MainActor private static var styles: [String: String] = [:]

    /// The person's accent colour (System Settings › Appearance), as CSS:
    /// WebKit's own accent keywords stay blue whatever it is.
    @MainActor static var accentHex: String {
        let color = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue
        return String(format: "#%02X%02X%02X", Int(color.redComponent * 255), Int(color.greenComponent * 255), Int(color.blueComponent * 255))
    }

    private static func json(_ value: Any) -> String {
        if let s = value as? String, let data = try? JSONSerialization.data(withJSONObject: [s]) {
            return String(String(decoding: data, as: UTF8.self).dropFirst().dropLast())
        }
        return (try? JSONSerialization.data(withJSONObject: value)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }

    private static let script = #"""
    (() => {
      const handlers = window.webkit.messageHandlers;
      const post = (m, a) => handlers.gizmate.postMessage({ m, a: a ?? {} });
      const say = (level, text) => { try { handlers.gizmateLog.postMessage({ level, text }) } catch (_) {} };
      const fmt = (v) => v instanceof Error ? (v.stack ? `${v.message}\n${v.stack}` : String(v))
        : typeof v === 'string' ? v : (() => { try { return JSON.stringify(v) } catch (_) { return String(v) } })();
      for (const level of ['log', 'info', 'warn', 'error', 'debug']) {
        const original = console[level].bind(console);
        console[level] = (...args) => { say(level, args.map(fmt).join(' ')); original(...args) };
      }
      window.addEventListener('error', (e) => say('error', `${e.message} (${(e.filename || '').split('/').pop()}:${e.lineno}:${e.colno})`));
      window.addEventListener('unhandledrejection', (e) => say('error', 'unhandled rejection: ' + fmt(e.reason)));

      // A localStorage of this gizmo's own, kept in .gizmate/storage.json.
      const data = __STORAGE__;
      const save = () => handlers.gizmateStore.postMessage(JSON.stringify(data));
      const has = (k) => Object.prototype.hasOwnProperty.call(data, k);
      const api = {
        getItem: (k) => has(String(k)) ? data[String(k)] : null,
        setItem: (k, v) => { data[String(k)] = String(v); save() },
        removeItem: (k) => { delete data[String(k)]; save() },
        clear: () => { for (const k of Object.keys(data)) delete data[k]; save() },
        key: (i) => Object.keys(data)[i] ?? null,
        get length() { return Object.keys(data).length },
      };
      const storage = new Proxy(api, {
        get: (t, p) => (p in t ? t[p] : (typeof p === 'string' && has(p) ? data[p] : undefined)),
        set: (t, p, v) => { api.setItem(p, v); return true },
        deleteProperty: (t, p) => { api.removeItem(p); return true },
        has: (t, p) => p in t || has(p),
        ownKeys: () => Object.keys(data),
        getOwnPropertyDescriptor: (t, p) => has(p) ? { value: data[p], enumerable: true, configurable: true, writable: true } : undefined,
      });
      try { Object.defineProperty(window, 'localStorage', { get: () => storage, configurable: true }) }
      catch (e) { say('warn', 'localStorage: ' + e) }

      const listeners = {};
      let barPress = [], barHeard = false;
      const sub = (event, fn) => { (listeners[event] ||= []).push(fn); post('subscribe', { event }) };

      // Markdown a model writes, as HTML: headings, emphasis, code, lists, quotes, links.
      const esc = (s) => s.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);
      const inline = (s) => esc(s)
        .replace(/`([^`]+)`/g, '<code>$1</code>')
        .replace(/\*\*([^*]+)\*\*/g, '<b>$1</b>').replace(/__([^_]+)__/g, '<b>$1</b>')
        .replace(/(^|[^*])\*([^*\s][^*]*)\*/g, '$1<i>$2</i>')
        .replace(/\[([^\]]+)\]\((https?:[^)\s]+)\)/g, '<a href="$2">$1</a>');
      function markdown(text) {
        const out = []; let list = null, para = [];
        const flush = () => { if (para.length) out.push('<p>' + para.map(inline).join('<br>') + '</p>'); para = [] };
        const close = () => { if (list) { out.push(`</${list}>`); list = null } };
        const lines = text.replace(/\r/g, '').split('\n');
        for (let i = 0; i < lines.length; i++) {
          const line = lines[i];
          if (/^\s*```/.test(line)) {
            flush(); close(); const code = [];
            while (++i < lines.length && !/^\s*```/.test(lines[i])) code.push(lines[i]);
            out.push('<pre><code>' + esc(code.join('\n')) + '</code></pre>'); continue;
          }
          let m;
          if ((m = line.match(/^(#{1,6})\s+(.*)/))) { flush(); close(); const n = Math.min(m[1].length, 3); out.push(`<h${n}>${inline(m[2])}</h${n}>`) }
          else if ((m = line.match(/^\s*[-*+]\s+(.*)/)) || (m = line.match(/^\s*\d+[.)]\s+(.*)/))) {
            flush(); const kind = /^\s*\d/.test(line) ? 'ol' : 'ul';
            if (list !== kind) { close(); out.push(`<${kind}>`); list = kind }
            out.push('<li>' + inline(m[1]) + '</li>');
          }
          else if ((m = line.match(/^>\s?(.*)/))) { flush(); close(); out.push('<blockquote>' + inline(m[1]) + '</blockquote>') }
          else if (!line.trim()) { flush(); close() }
          else { close(); para.push(line) }
        }
        flush(); close();
        return out.join('');
      }
      window.gizmate = {
        ...__GIZMO__,
        selection: () => post('selection'),
        finderSelection: (options = {}) => post('finderSelection', options),
        finderFolder: () => post('finderFolder'),
        finderRecentFolders: () => post('finderRecentFolders'),
        frontApp: () => post('frontApp'),
        clipboard: {
          read: () => post('clipboard.read'),
          write: (value) => post('clipboard.write', typeof value === 'string' ? { text: value } : value),
        },
        paste: (value) => post('paste', typeof value === 'object' && value ? value : { text: String(value) }),
        type: (text, options = {}) => post('type', { text: String(text), ...options }),
        openWindow: (page, options = {}) => post('openWindow', { page: String(page), ...options }),
        closeWindow: (name) => post('closeWindow', { name: String(name) }),
        frame: () => post('frame'),
        send: (to, data) => post('send', { to: String(to), data: data ?? null }),
        press: (id, options = {}) => post('press', { id: String(id), option: options.option ?? null }),
        transcribe: (path, options = {}) => post('transcribe', { path: String(path), ...options }),
        screenshot: (mode = 'area', options = {}) => post('screenshot', { mode, ...options }),
        ask: (prompt = '') => post('ask', { prompt: String(prompt) }),
        confirm: (options = {}) => post('confirm', options),
        dictate: (options = {}) => post('dictate', options),
        pickFiles: (options = {}) => post('pickFiles', options),
        llm: (prompt, options = {}) => {
          const { onText, signal, ...rest } = options;
          const id = 'llm:' + Math.random().toString(36).slice(2);
          const stopped = () => new DOMException('Stopped', 'AbortError');
          if (signal?.aborted) return Promise.reject(stopped());
          if (typeof onText === 'function') listeners[id] = [(d) => onText(d.text)];
          const call = post('llm', { prompt: String(prompt), ...rest, ...(typeof onText === 'function' ? { stream: id } : {}), ...(signal ? { call: id } : {}) })
            .finally(() => { delete listeners[id] });
          if (!signal) return call;
          // abort() stops the call itself in Gizmate; the page hears it at once, not when the model would have finished.
          return new Promise((resolve, reject) => {
            const stop = () => { delete listeners[id]; post('llm.stop', { call: id }); reject(stopped()) };
            signal.addEventListener('abort', stop, { once: true });
            call.then(resolve, reject).finally(() => signal.removeEventListener('abort', stop));
          });
        },
        markdown: (text) => markdown(String(text ?? '')),
        annotate: (marks, options = {}) => post('annotate', { marks: marks || [], ...options }),
        markup: (path) => post('markup', { path: String(path) }),
        show: (options = {}) => post('show', options),
        // A ring window's own buttons go in Gizmate's bar beside the pin; false where there is no bar.
        bar: (items = []) => {
          barPress = items.map((item) => item.onClick);
          if (!barHeard) { barHeard = true; sub('bar', ({ index }) => barPress[index]?.()) }
          return post('bar', { items: items.map(({ symbol, title }) => ({ symbol, title })) });
        },
        hide: () => post('hide'),
        dragWindow: () => post('dragWindow'),
        live: {
          start: (options = {}) => post('live.start', options),
          pause: () => post('live.pause'),
          resume: () => post('live.resume'),
          stop: () => post('live.stop'),
          setSource: (source) => post('live.setSource', { source }),
          setLanguage: (language) => post('live.setLanguage', { language }),
        },
        toast: (text, options = {}) => post('toast', { text: text == null ? null : String(text), ...options }),
        ocr: (path) => post('ocr', { path: String(path) }),
        symbols: (query = '', limit = 120) => post('symbols', { query: String(query), limit }),
        context: () => post('context'),
        readPage: () => post('readPage'),
        text: {
          clean: (text) => post('text.clean', { text: String(text) }),
          unwrap: (text) => post('text.unwrap', { text: String(text) }),
        },
        setOptions: (options) => post('setOptions', { options }),
        notify: (title, body = '', options = {}) => {
          let click = null;
          if (typeof options.onClick === 'function') { click = 'n' + Math.random().toString(36).slice(2); listeners['notify:' + click] = [() => options.onClick()]; }
          return post('notify', { title: String(title), body: String(body), click });
        },
        speak: (text, options = {}) => post('speak', { text: String(text), ...options }),
        voices: () => post('voices'),
        http: (url, options = {}) => post('http', { url: String(url), ...options }),
        every: (spec, fn) => {
          const units = { s: 1000, m: 60000, h: 3600000, d: 86400000 };
          const match = String(spec).match(/^(\d+(?:\.\d+)?)\s*([smhd])$/);
          const ms = match ? Number(match[1]) * units[match[2]] : Number(spec) * 60000;
          if (!(ms >= 1000)) throw new Error('every: write it like "30m", "1h" or "45s"');
          const key = 'gizmate.every:' + spec;
          const last = () => { try { return Number(localStorage.getItem(key) || 0) } catch (e) { return 0 } };
          if (!last()) { try { localStorage.setItem(key, String(Date.now())) } catch (e) {} }
          const check = () => {
            if (Date.now() - last() < ms) return;
            try { localStorage.setItem(key, String(Date.now())) } catch (e) {}
            try { fn() } catch (e) { console.error('every ' + spec + ': ' + (e.message || e)) }
          };
          setInterval(check, Math.min(ms, 30000));
          sub('system', (e) => { if (e.type === 'wake' || e.type === 'unlock') setTimeout(check, 3000) });
        },
        daily: (time, fn, options = {}) => {
          const [h, m = 0] = String(time).split(':').map(Number);
          const days = options.days ? [].concat(options.days) : null;
          const key = 'gizmate.daily:' + time + ':' + (days || []).join(',');
          // The last time it was due at or before now, on one of its days.
          const latest = (now) => {
            for (let back = 0; back < 8; back++) {
              const at = new Date(now); at.setDate(at.getDate() - back); at.setHours(h, m, 0, 0);
              if (at <= now && (!days || days.includes(at.getDay()))) return at;
            }
            return null;
          };
          const store = (t) => { try { localStorage.setItem(key, String(t)) } catch (e) {} };
          const last = () => { try { return Number(localStorage.getItem(key) || 0) } catch (e) { return 0 } };
          // Set up after today's time has passed: the first run is the next one, not a late one now.
          if (!last()) { const at = latest(new Date()); store(at ? at.getTime() : Date.now()); }
          const check = () => {
            const now = new Date(), at = latest(now);
            if (!at || last() >= at.getTime()) return;
            store(now.getTime());
            if (options.catchUp === false && now - at > 5 * 60 * 1000) return;
            try { fn(at) } catch (e) { console.error('daily ' + time + ': ' + (e.message || e)) }
          };
          setInterval(check, 30 * 1000);
          sub('system', (e) => { if (e.type === 'wake' || e.type === 'unlock') setTimeout(check, 3000) });
          check();
        },
        open: (target, options = {}) => post('open', { target: String(target), ...options }),
        reveal: (path) => post('reveal', { path: String(path) }),
        exec: (command, options = {}) => post('exec', { command: String(command), ...options }),
        fs: {
          read: (path, options = {}) => post('fs.read', { path: String(path), ...options }),
          put: (paths, folder, options = {}) => post('fs.put', { paths: [].concat(paths), folder: String(folder), ...options }),
          move: (path, to) => post('fs.move', { path: String(path), to: String(to) }),
          download: (url, path, options = {}) => post('fs.download', { url: String(url), ...(path == null ? {} : { path: String(path) }), ...options }),
          trash: (paths) => post('fs.trash', { paths: [].concat(paths) }),
          remove: (paths) => post('fs.remove', { paths: [].concat(paths) }),
          mkdir: (path) => post('fs.mkdir', { path: String(path) }),
          temp: () => post('fs.temp'),
          write: (path, data, options = {}) => post('fs.write', { path: String(path), data: String(data), ...options }),
          list: (path, options = {}) => post('fs.list', { path: String(path), ...options }),
          stat: (path, options = {}) => post('fs.stat', { path: String(path), ...options }),
        },
        notes: {
          list: () => post('notes.list'),
          add: (text, title = '', tag) => post('notes.add', typeof text === 'object' ? text : { text: String(text), title: String(title), ...(tag !== undefined ? { tag } : {}) }),
          update: (id, fields) => post('notes.update', { id, ...fields }),
          delete: (id) => post('notes.delete', { id }),
          move: (id, to) => post('notes.move', { id, to }),
          attach: (id, paths) => post('notes.attach', { id, paths }),
          removeImage: (id, image) => post('notes.removeImage', { id, image }),
          addTag: (name, symbol) => post('notes.addTag', { name, symbol }),
          updateTag: (id, fields) => post('notes.updateTag', { id, ...fields }),
          deleteTag: (id) => post('notes.deleteTag', { id }),
        },
        quickLook: (paths, index = 0) => post('quickLook', { paths: [].concat(paths), index }),
        fileMenu: (paths) => post('fileMenu', { paths: [].concat(paths) }),
        menu: (items) => post('menu', { items: items || [] }),
        watch: (path, fn) => {
          const id = Math.random().toString(36).slice(2);
          listeners['watch:' + id] = [fn];
          post('watch', { path: String(path), id });
          return () => { delete listeners['watch:' + id]; post('unwatch', { id }) };
        },
        drag: (what) => post('dragArm', what),
        symbol: (name, { size = 14, weight = 'regular', color = '#ffffff' } = {}) =>
          `sf://${name}?size=${size}&weight=${weight}&color=${encodeURIComponent(color)}`,
        thumbnail: (path, size = 128) => `thumb://${String(path).split('/').map(encodeURIComponent).join('/')}?size=${size}`,
        fileURL: (path) => 'file://' + String(path).split('/').map(encodeURIComponent).join('/'),
        close: () => post('close'),
        resize: (width, height) => post('resize', { width, height }),
        on: (event, fn) => sub(event, fn),
    __COMPONENTS__
        _emit: (event, payload) => { for (const fn of listeners[event] || []) { try { fn(payload) } catch (e) { say('error', fmt(e)) } } },
      };

      // Drag out: an element with data-drag-files (a JSON list of paths), data-drag-text or
      // data-drag-image carries that to Finder or another app. Bubble phase, so the page's
      // own mousedown can set the attribute first (say, to the whole selection).
      document.addEventListener('mousedown', (e) => {
        const el = e.target.closest && e.target.closest('[data-drag-files],[data-drag-text],[data-drag-image]');
        if (!el || e.button !== 0) return;
        post('dragArm', { files: el.dataset.dragFiles ? JSON.parse(el.dataset.dragFiles) : [],
                          text: el.dataset.dragText ?? null, image: el.dataset.dragImage ?? null });
      });

      // A press on an .input-bar's own padding puts the caret in its field, as a click anywhere in a text field does.
      document.addEventListener('mousedown', (e) => {
        if (e.button !== 0 || !e.target.classList || !e.target.classList.contains('input-bar')) return;
        e.preventDefault();
        e.target.querySelector('input, textarea')?.focus();
      });

      // A desktop window moves by its empty space (the page itself, its padding) or by any element
      // with data-move, like a widget; controls, text and the rest stay the page's own.
      if (window.gizmate.places.includes('desktop') && window.gizmate.mode === 'live') {
        document.addEventListener('mousedown', (e) => {
          if (e.button !== 0 || e.defaultPrevented) return;
          const t = e.target;
          if (t === document.documentElement || t === document.body || (t.closest && t.closest('[data-move]'))) post('dragWindow');
        });
      }

      // UI components: the app's own pieces, the same in every gizmo.
      const icons = {
        copy: '<svg viewBox="0 0 16 16" width="14" height="14" fill="none" stroke="currentColor" stroke-width="1.4"><rect x="5" y="5" width="8.5" height="8.5" rx="2"/><path d="M3 10.5V4a1.5 1.5 0 0 1 1.5-1.5H10"/></svg>',
        insert: '<svg viewBox="0 0 16 16" width="14" height="14" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round"><path d="M8 2v8m-3-3 3 3 3-3M3 13.5h10"/></svg>',
        send: '<svg viewBox="0 0 16 16" width="14" height="14" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"><path d="M8 13V3m-4 4 4-4 4 4"/></svg>',
        pencil: '<svg viewBox="0 0 16 16" width="13" height="13" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linejoin="round"><path d="m10.5 2.5 3 3L6 13H3v-3z"/></svg>',
      };
      const el = (tag, cls, html) => { const n = document.createElement(tag); if (cls) n.className = cls; if (html != null) n.innerHTML = html; return n };
      const fit = (() => {
        let queued = false, cap = 540, following = false;
        const fit = (options = {}) => {
          if (options.max) cap = options.max;
          // Called once, it follows the page: a draw, a row shown or hidden, a picture loaded.
          // Not `style`, which it changes itself while measuring.
          if (!following) {
            following = true;
            new MutationObserver(() => fit()).observe(document.body, { childList: true, subtree: true, characterData: true,
              attributes: true, attributeFilter: ['class', 'hidden', 'open', 'src', 'value'] });
            document.addEventListener('load', () => fit(), true);
            // A page moved to a panel of another width (a side's, the top's) lays out anew. Width only:
            // the height is the one fit itself asked for.
            let width = window.innerWidth;
            window.addEventListener('resize', () => { if (window.innerWidth !== width) { width = window.innerWidth; fit() } });
          }
          if (queued) return; queued = true;
          // A timer, not requestAnimationFrame: a preview's page is off screen and gets no frames.
          setTimeout(() => {
            queued = false;
            // What the page holds, not what the window is: scrollHeight is never less than the
            // window, so the body is laid out at its content's height for the reading. A list
            // that scrolls counts whole, and the cap is what makes it scroll.
            const body = document.body, was = body.style.height;
            body.style.height = 'max-content';
            const h = Math.ceil(body.getBoundingClientRect().height);
            body.style.height = was;
            gizmate.resize(window.innerWidth, Math.min(cap, Math.max(64, h))).catch(() => {});
          }, 0);
        };
        return fit;
      })();
      // A test render is a window nobody sees, where animations and transitions never advance: what fades in would
      // stay invisible in preview.png. There everything is shown in its end state.
      if (window.gizmate.preview) document.documentElement.classList.add('g-preview');
      window.gizmate.ui = {
        icon: (name) => icons[name] || '',
        fit,
        /** A small chart, as markup to put in the page: 'bars' for counts (one bar a value, a
            zero a faint stub) or 'line' for readings over time (one line a series, the newest
            at the right; `slots` is how many points the width holds). No axes: the figure
            beside it says the number. */
        chart({ type = 'line', series = [], height = 40, slots, min = 0, max, titles = [] } = {}) {
          const all = (Array.isArray(series[0]) || typeof series[0] === 'number' ? [{ values: typeof series[0] === 'number' ? series : series[0] }] : series)
            .map((s) => ({ values: (s.values || []).map(Number), color: s.color || 'var(--label)' }));
          const top = max ?? Math.max(1, ...all.flatMap((s) => s.values));
          const part = (v) => Math.max(0, Math.min(1, (v - min) / ((top - min) || 1)));
          if (type === 'bars') {
            const s = all[0] || { values: [] };
            return `<div class="g-chart g-bars" style="height:${height}px">${s.values.map((v, i) =>
              `<i${v ? '' : ' class="zero"'} style="height:${v ? Math.max(4, part(v) * 100) : 0}%;${v ? `background:${esc(s.color)}` : ''}"${titles[i] ? ` title="${esc(String(titles[i]))}"` : ''}></i>`).join('')}</div>`;
          }
          const w = 300, n = slots || Math.max(2, ...all.map((s) => s.values.length));
          return `<svg class="g-chart" viewBox="0 0 ${w} ${height}" preserveAspectRatio="none" style="height:${height}px">${all.map((s) =>
            `<polyline style="stroke:${esc(s.color)}" vector-effect="non-scaling-stroke" points="${s.values.map((v, i) =>
              `${((i + n - s.values.length) / (n - 1)) * w},${height - 2 - part(v) * (height - 4)}`).join(' ')}"/>`).join('')}</svg>`;
        },
        /** Placeholders shaped like what is coming (DESIGN.md 15), shown on the press that asked for it:
            'rows' for a .list (an icon, a line, a value) or 'tiles' for a grid (a picture, with lines under it
            unless square). Markup for inside the gizmo's own .list or grid. */
        skeleton({ kind = 'rows', count = 6, thumb = 72, square = false, lines = 2 } = {}) {
          const widths = [72, 54, 86, 61, 44, 78, 66, 50];
          return Array.from({ length: count }, (_, i) => kind === 'tiles'
            ? `<div class="g-sk-tile" aria-hidden="true"><span class="g-sk g-sk-pic" style="${square ? 'aspect-ratio: 1' : `height: ${thumb}px`}"></span>${
                square ? '' : Array.from({ length: lines }, (_, j) => `<span class="g-sk g-sk-line" style="width: ${j ? 40 : 70}%"></span>`).join('')}</div>`
            : `<div class="row g-sk-row" aria-hidden="true"><span class="g-sk g-sk-icon"></span><span class="grow"><span class="g-sk g-sk-line" style="width: ${
                widths[i % widths.length]}%"></span></span><span class="g-sk g-sk-line g-sk-value"></span></div>`).join('');
        },
        /** A refresh of what is on screen (a search, Refresh): it stays, dimmed, until busy(el, false). */
        busy(el, on = true) { if (el) on ? el.setAttribute('aria-busy', 'true') : el.removeAttribute('aria-busy') },
        /** What replaced a skeleton fades in, only where someone sees it: a closed panel's page is hidden, its
            animations stand still, and a fade from nothing would leave the content invisible until it opens. */
        reveal(el) {
          if (!el || document.visibilityState !== 'visible' || window.gizmate.preview) return;
          el.classList.remove('g-in'); void el.offsetWidth; el.classList.add('g-in');
          el.addEventListener('animationend', () => el.classList.remove('g-in'), { once: true });
        },
        /** Drag to reorder, as the Dock does: the item lifts under the pointer, the others slide aside, and on release
            it settles into its place. `items` picks what moves (what it leaves out, an All button, stays put); a press
            that does not move stays a click. onMove(elements) gets them in their new order, already moved in the page.
            While a drag runs the container has .g-reordering: do not redraw it then. */
        reorder(container, { items = ':scope > *', onMove } = {}) {
          // ponytail: one step between slots, measured from the first two, so items of one size, as a rail or tabs.
          const ease = 'cubic-bezier(.3,0,0,1)';
          const shift = (n, px, vertical) => { n.style.transform = px ? `translate${vertical ? 'Y' : 'X'}(${px}px)` : '' };
          let d = null;
          container.addEventListener('dragstart', (e) => { if (e.target.closest?.(items)) e.preventDefault() });
          container.addEventListener('pointerdown', (e) => {
            const el = e.button === 0 && !container.classList.contains('g-reordering') && e.target.closest(items);
            d = el && container.contains(el) ? { el, x: e.clientX, y: e.clientY, pointer: e.pointerId } : null;
          });
          container.addEventListener('pointermove', (e) => {
            if (!d || e.pointerId !== d.pointer) return;
            if (!d.all) {
              if (Math.hypot(e.clientX - d.x, e.clientY - d.y) < 4 || !d.el.isConnected) return;
              d.all = [...container.querySelectorAll(items)];
              const r = d.all.map((n) => n.getBoundingClientRect());
              d.vertical = r.length < 2 || Math.abs(r[1].top - r[0].top) >= Math.abs(r[1].left - r[0].left);
              d.at = r.map((q) => d.vertical ? q.top : q.left);
              d.step = r.length < 2 ? 0 : d.at[1] - d.at[0];
              d.from = d.to = d.all.indexOf(d.el);
              container.setPointerCapture(e.pointerId);
              container.classList.add('g-reordering');
              d.all.forEach((n) => { n.style.transition = n === d.el ? `scale .18s ${ease}, filter .18s` : `transform .25s ${ease}` });
              d.el.classList.add('g-lifted');
            }
            const i = d.from, last = d.at.length - 1;
            const px = Math.min(Math.max(d.vertical ? e.clientY - d.y : e.clientX - d.x, d.at[0] - d.at[i]), d.at[last] - d.at[i]);
            d.to = d.step ? Math.max(0, Math.min(last, i + Math.round(px / d.step))) : i;
            d.all.forEach((n, j) => n !== d.el && shift(n, j > i && j <= d.to ? -d.step : j < i && j >= d.to ? d.step : 0, d.vertical));
            shift(d.el, px, d.vertical);
          });
          const end = (e) => {
            if (!d || e.pointerId !== d.pointer) return;
            const { el, all, from, at, vertical } = d, to = e.type === 'pointerup' ? d.to : from;
            d = null;
            if (!all) return;
            // The click this release makes belongs to the drag.
            const eat = (c) => { c.stopPropagation(); c.preventDefault() };
            window.addEventListener('click', eat, true);
            setTimeout(() => window.removeEventListener('click', eat, true));
            el.classList.remove('g-lifted');
            el.style.transition = `transform .25s ${ease}, scale .25s ${ease}, filter .25s`;
            shift(el, at[to] - at[from], vertical);
            if (to === from) all.forEach((n) => n !== el && shift(n, 0, vertical));
            setTimeout(() => {
              all.forEach((n) => { n.style.transition = 'none'; shift(n, 0, vertical) });
              if (to !== from && el.isConnected) to > from ? all[to].after(el) : all[to].before(el);
              void container.offsetWidth;
              all.forEach((n) => { n.style.transition = '' });
              container.classList.remove('g-reordering');
              if (to !== from) onMove?.([...container.querySelectorAll(items)]);
            }, 250);
          };
          container.addEventListener('pointerup', end);
          container.addEventListener('pointercancel', end);
        },
        /** The drop well (DESIGN.md): while files are dragged over the page it dims, and a well in the
            middle says what a drop does. The page's own on('drop') still takes the files. Returns {set}
            to change the words (another folder, another destination) and {off} to stop showing it. */
        dropTarget(options = {}) {
          const g = window.gizmate;
          let o = { symbol: 'arrow.down', title: 'Drop to Add', text: '', ...options }, el = null, enabled = true;
          const paint = () => {
            el.innerHTML = `<div class="g-drop-well"><span class="g-drop-badge"><span data-symbol="${esc(o.symbol)}"></span></span>
              <div class="title">${esc(o.title)}</div>${o.text ? `<div class="subheadline secondary">${esc(o.text)}</div>` : ''}</div>`;
          };
          const show = () => {
            if (!enabled) return;
            if (!el) { el = document.createElement('div'); el.className = 'g-drop'; document.body.append(el); paint() }
            void el.offsetWidth; el.classList.add('on');   // a reflow first, so it fades in; rAF never fires in a hidden window
            document.body.classList.add('g-dropping');
          };
          const hide = () => { if (el) el.classList.remove('on'); document.body.classList.remove('g-dropping') };
          g.on('dragover', ({ x }) => (x === null ? hide() : show()));
          g.on('drop', hide);
          return { set(next) { o = { ...o, ...next }; if (el) paint() }, off(stop = true) { enabled = !stop; if (stop) hide() } };
        },
        /** DESIGN.md's gate, drawn into `into` (the panel's main element): a symbol, a title, one
            sentence, a primary and a plain button, the raw detail small. Returns the two buttons. */
        gate(into, { symbol = 'exclamationmark.triangle', title = '', text = '', button, plain, detail } = {}) {
          into.innerHTML = `<div class="gate"><span data-symbol="${esc(symbol)}"></span><div class="title">${esc(title)}</div>
            ${text ? `<div class="subheadline secondary">${esc(text)}</div>` : ''}
            ${button ? `<button class="primary" data-g="button">${esc(button)}</button>` : ''}
            ${plain ? `<button class="plain" data-g="plain">${esc(plain)}</button>` : ''}
            ${detail ? `<div class="caption tertiary">${esc(String(detail).replace(/^[\w.]+: /, '').slice(0, 240))}</div>` : ''}</div>`;
          return { button: into.querySelector('[data-g="button"]'), plain: into.querySelector('[data-g="plain"]') };
        },
        /** Something stopped the panel: a gate in words with the button that tries again; resolves on its press. */
        trouble(into, { title = 'Something Went Wrong', text = 'Try again in a moment.', detail, button = 'Try Again', symbol } = {}) {
          return new Promise((resolve) => { window.gizmate.ui.gate(into, { symbol, title, text, detail, button }).button.onclick = () => resolve() });
        },
        /** Connects a Composio app the one way every gizmo does (DESIGN.md): a gate with Connect…, the
            browser, then a gate that waits and checks by itself. Resolves with the account once it is
            connected, at once when it already was. */
        async connect(toolkit, { name = toolkit, why, symbol = 'link', into = document.body } = {}) {
          const g = window.gizmate, ui = g.ui;
          const now = async () => (await g.composio.accounts([toolkit]))[toolkit];
          const first = await now().catch(() => null);
          if (first?.connected) return first;
          return new Promise((resolve) => {
            let poll = null, link = null;
            // Not signed in to Composio yet: Gizmate's sign-in window, then straight on to the app's own page.
            const begin = async (state) => {
              if (state?.connected) return resolve(state);
              if (state?.status === 'nokey') {
                return ui.gate(into, { symbol, title: `Connect ${name}`, button: `Connect ${name}…`,
                  text: `Two sign-ins, once: Composio, which keeps your app logins, then ${name}. ${why || ''}` })
                  .button.onclick = async () => {
                    if (!await g.mcp.connect('composio')) return;
                    const state = await now().catch(() => null);
                    if (state?.connected) resolve(state); else go();
                  };
              }
              ask(state && state.status !== 'none' ? `Your ${name} account needs signing in again.` : '');
            };
            const ask = (text, detail) => {
              ui.gate(into, { symbol, title: `Connect ${name}`, button: `Connect ${name}…`, detail,
                text: text || why || `${name} is connected once, through your Composio account.` }).button.onclick = go;
            };
            async function go() {
              clearInterval(poll);
              try {
                link = await g.composio.link(toolkit);
                if (!link) return ask('A preview does not open the sign-in page.');
                g.show({ pinned: true }).catch(() => {});   // a ring window stays while the browser has the focus
                await g.open(link);
                ui.gate(into, { symbol: 'safari', title: 'Finish in Your Browser', plain: 'Open the Page Again',
                  text: `Sign in to ${name} on the page that opened. This updates by itself.` }).plain.onclick = () => g.open(link);
                const until = Date.now() + 10 * 60 * 1000;
                poll = setInterval(async () => {
                  if (Date.now() > until) { clearInterval(poll); return ask(`The sign-in was not finished. Connect ${name} again when you are ready.`) }
                  const now_ = await now().catch(() => null);
                  if (now_?.connected) { clearInterval(poll); resolve(now_) }
                }, 3000);
              } catch (e) { ask(`Composio could not start the sign-in. Try again in a moment.`, e.message || String(e)) }
            }
            begin(first);
          });
        },
        /** True when `error` says something is not set up in Gizmate (no AI model, no key): the message names
            Settings › Providers, and `settings()` opens that page. */
        unset: (error) => /Settings › Providers/.test(String(error?.message || error)),
        settings: (page = 'providers') => window.gizmate.open(`gizmate://settings/${page}`),
        /** Resolves once uv is on this Mac: at once when it is, else after a gate in `into` installs it. For a
            gizmo with a Python script (`uv run --quiet x.py`), since a new Mac has no Python. */
        async uv(into) {
          const g = window.gizmate, has = async () => (await g.exec('command -v uv', { readOnly: true })).code === 0;
          let detail = '';
          while (!await has()) {
            await new Promise((resolve) => {
              const { button } = g.ui.gate(into, { symbol: 'arrow.down.circle', title: 'One Small Download', button: 'Install uv', detail,
                text: `${g.name} runs on uv, a free tool from Astral. It takes a few seconds, once.` });
              button.onclick = async () => {
                button.disabled = true; button.textContent = 'Installing…';
                const run = await g.exec('set -o pipefail; curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh', { timeout: 300 });
                detail = run && run.code !== 0 ? 'uv did not install. Check the connection and try again.' : '';
                resolve();
              };
            });
          }
          into.innerHTML = '';
        },
        /** The result panel Explain, Reply and Summarize share: a header, the answer
            (streamed, then rendered as Markdown and cleaned), Copy, optional Replace,
            and a follow-up field. ⌘C copies and closes; Esc closes. */
        answer(options) {
          const { label = '', loading = 'Thinking', run, followUp, replace = false, empty } = options;
          let text = '', busy = false, source = '';
          document.body.classList.add('g-answer-page');
          // A ring window is a side edge's width, at least half its height and at most all of it (Vadim, 2026-12-17):
          // the follow-up field stays at its foot and a longer answer scrolls above it.
          if (window.gizmate.mode === 'run') document.body.classList.add('g-answer-window');
          const root = el('div', 'g-answer');
          const head = el('div', 'g-head');
          const title = el('span', 'g-label', '');
          // A ring window's bar already names the tool.
          title.textContent = window.gizmate.mode === 'run' ? '' : label;
          const tools = el('span', 'g-tools');
          const copy = el('button', 'g-icon', icons.copy); copy.title = 'Copy';
          tools.append(copy);
          let put;
          if (replace) { put = el('button', 'g-icon', icons.insert); put.title = 'Replace'; tools.append(put) }
          head.append(title, tools);
          // A ring window's bar already has the name and a row of buttons: Copy and Replace go there, beside the pin,
          // not in a row of their own under it (Vadim, 2026-12-17).
          if (window.gizmate.mode === 'run') {
            head.hidden = true;
            gizmate.bar([{ symbol: 'doc.on.doc', title: 'Copy', onClick: () => copy.click() },
              ...(put ? [{ symbol: 'arrow.down.to.line', title: 'Replace', onClick: () => put.click() }] : [])])
              .then((inBar) => { if (!inBar) { head.hidden = false; fit() } }).catch(() => { head.hidden = false });
          }
          const body = el('div', 'g-body');
          root.append(head, body);
          let field, send;
          if (followUp) {
            const foot = el('div', 'g-foot'), bar = el('div', 'input-bar');
            field = el('input'); field.placeholder = 'Revise or ask a follow-up';
            send = el('button', 'send', '<span data-symbol="arrow.up"></span>'); send.title = 'Send';
            bar.append(field, send); foot.append(bar); root.append(foot);
          }
          document.body.append(root);
          const show = (value, final) => {
            if (final) body.innerHTML = gizmate.markdown(value); else body.textContent = value;
            fit();
          };
          const working = (word) => { body.innerHTML = `<span class="g-shimmer">${word}…</span>`; fit() };
          async function go(job, word) {
            busy = true; working(word);
            try {
              const raw = await job((partial) => show(partial, false));
              text = await gizmate.text.clean(raw || '');
              show(text, true);
            } catch (e) {
              // Nothing answers yet: what to connect and the button to it, not a red line.
              if (gizmate.ui.unset(e)) {
                gizmate.ui.gate(body, { symbol: 'sparkles', title: 'Connect an AI Model', button: 'Choose a Model…',
                  text: 'Use the Claude or ChatGPT plan you already have, a free model, or an API key.',
                  detail: /^Connect an AI model/.test(e.message) ? '' : e.message })
                  .button.onclick = () => { gizmate.ui.settings(); gizmate.close() };
                root.querySelector('.g-foot')?.remove(); tools.hidden = true;
                return fit();
              }
              body.innerHTML = ''; const err = el('div', 'error'); err.textContent = e.message || String(e); body.append(err); fit();
            } finally { busy = false }
          }
          const finish = async (act) => { if (!text || busy) return; await act(text); gizmate.close() };
          copy.onclick = () => finish(async (t) => { await gizmate.clipboard.write(t); await gizmate.toast('Copied') });
          if (put) put.onclick = () => finish((t) => gizmate.paste(t));
          document.addEventListener('keydown', (e) => {
            // e.code, not e.key: ⌘C on a Russian or Korean layout is still KeyC.
            if (e.metaKey && e.code === 'KeyC' && window.getSelection().isCollapsed && document.activeElement !== field) {
              e.preventDefault(); copy.click();
            }
          });
          const revise = () => {
            if (busy || !field.value.trim() || !text) return;
            const instruction = field.value.trim(); field.value = '';
            const previous = text;
            go((onText) => followUp(instruction, previous, onText), 'Revising');
          };
          if (field) {
            field.addEventListener('keydown', (e) => { if (e.key === 'Enter' && !e.isComposing) revise() });
            send.onclick = revise;
          }
          if (empty) { body.innerHTML = ''; const n = el('div', 'secondary'); n.textContent = empty; body.append(n); fit(); return { root } }
          go(run, loading);
          return { root, get text() { return text } };
        },
      };

      // The house style, at zero specificity: any rule the page writes wins.
      // A slider's fill and a [data-symbol] icon need a value CSS cannot read,
      // so they are kept here: on every change, and for markup added later.
      const fill = (r) => {
        const min = r.min === '' ? 0 : +r.min, max = r.max === '' ? 100 : +r.max;
        r.style.setProperty('--value', `${((+r.value - min) / ((max - min) || 1)) * 100}%`);
      };
      const kit = () => {
        for (const r of document.querySelectorAll('input[type=range]')) fill(r);
        for (const el of document.querySelectorAll('[data-symbol]')) {
          const key = el.dataset.symbol + '/' + (el.dataset.weight || '');
          if (el.dataset.sf === key) continue;
          el.dataset.sf = key;
          el.style.setProperty('--sf', `url("${gizmate.symbol(el.dataset.symbol, { size: 32, weight: el.dataset.weight || 'medium' })}")`);
        }
      };
      const value = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value');
      Object.defineProperty(HTMLInputElement.prototype, 'value', { ...value,
        set(v) { value.set.call(this, v); if (this.type === 'range') fill(this) } });
      document.addEventListener('input', (e) => { if (e.target.type === 'range') fill(e.target) }, true);
      // macOS's overlay scroller: the page's scrollbars take no room (the gutters stay even), and a
      // thumb shows over the edge of whatever is scrolling, fades out a moment after, and can be dragged.
      (() => {
        const bar = document.createElement('div');
        bar.className = 'g-scroller';
        let target = null, timer = 0, drag = null;
        const metrics = () => {
          const root = target === document.scrollingElement;
          const r = root ? { top: 0, height: innerHeight, right: innerWidth } : target.getBoundingClientRect();
          const track = r.height - 6, span = target.scrollHeight - target.clientHeight;
          const h = Math.max(24, track * target.clientHeight / target.scrollHeight);
          return { r, track, span, h };
        };
        const place = () => {
          const { r, track, span, h } = metrics();
          bar.style.height = h + 'px';
          bar.style.top = r.top + 3 + (track - h) * target.scrollTop / span + 'px';
          bar.style.left = r.right - 10 + 'px';
        };
        const show = (el) => {
          target = el;
          if (!bar.isConnected) document.documentElement.append(bar);
          place();
          bar.classList.add('on');
          clearTimeout(timer);
          timer = setTimeout(() => drag || bar.classList.remove('on'), 900);
        };
        addEventListener('scroll', (e) => {
          const el = e.target === document ? document.scrollingElement : e.target;
          if (el && el.nodeType === 1 && el.scrollHeight > el.clientHeight + 1) show(el);
        }, true);
        bar.addEventListener('pointerdown', (e) => {
          e.preventDefault();
          bar.setPointerCapture(e.pointerId);
          drag = { y: e.clientY, top: target.scrollTop };
          bar.classList.add('drag');
        });
        bar.addEventListener('pointermove', (e) => {
          if (!drag) return;
          const { track, span, h } = metrics();
          target.scrollTop = drag.top + (e.clientY - drag.y) * span / (track - h);
        });
        bar.addEventListener('pointerup', () => { drag = null; bar.classList.remove('drag'); show(target) });
      })();
      document.addEventListener('DOMContentLoaded', () => {
        const style = document.createElement('style');
        style.textContent = __CSS__;
        document.head.prepend(style);
        kit();
        new MutationObserver(kit).observe(document.documentElement,
          { childList: true, subtree: true, attributes: true, attributeFilter: ['data-symbol', 'data-weight', 'value', 'min', 'max'] });
      });
      // After the kit's CSS is in. A segmented control's selection slides to the segment the page marks .selected (or aria-selected),
      // however it marks it: a class flip, a re-render of the segments, a new control.
      (() => {
        const seen = new WeakSet();
        const sizes = new ResizeObserver((es) => es.forEach((e) => place(e.target)));
        const place = (seg) => {
          if (!seen.has(seg)) { seen.add(seg); sizes.observe(seg) }   // a control shown later, a window resized
          const on = seg.querySelector(':scope > .selected, :scope > [aria-selected="true"]');
          seg.classList.toggle('g-slide', !!on?.offsetWidth);
          if (!on?.offsetWidth) return;
          // A closed panel's page stands still: a slide started there would play out when it opens.
          seg.classList.toggle('g-still', document.visibilityState !== 'visible');
          seg.style.setProperty('--seg-x', on.offsetLeft + 'px');
          seg.style.setProperty('--seg-w', on.offsetWidth + 'px');
        };
        // A control re-rendered whole (`box.innerHTML = '<div class="segmented">...'`) is a new element with no
        // pill yet: it starts where the one it replaced had its pill, so the slide still plays.
        const from = (seg, gone) => {
          const box = [...gone.keys()].find((b) => b.contains(seg));
          const was = box && gone.get(box).shift();
          if (!was) return;
          seg.style.setProperty('--seg-x', was[0]);
          seg.style.setProperty('--seg-w', was[1]);
          seg.classList.add('g-slide', 'g-still');
          void seg.offsetWidth;   // the pill is laid out there before it moves (a hidden page has no frames to wait for)
          seg.classList.remove('g-still');
        };
        document.addEventListener('DOMContentLoaded', () => {
          document.querySelectorAll('.segmented').forEach(place);
          new MutationObserver((ms) => {
            const segs = new Set(), gone = new Map();
            for (const m of ms) {
              const seg = m.target.closest?.('.segmented');
              if (seg) segs.add(seg);
              for (const n of m.removedNodes) if (n.nodeType === 1) {
                const old = n.matches('.segmented.g-slide') ? [n] : [...n.querySelectorAll('.segmented.g-slide')];
                for (const o of old) {
                  if (!gone.has(m.target)) gone.set(m.target, []);
                  gone.get(m.target).push([o.style.getPropertyValue('--seg-x'), o.style.getPropertyValue('--seg-w')]);
                }
              }
              for (const n of m.addedNodes) if (n.nodeType === 1) {
                if (n.matches('.segmented')) segs.add(n);
                n.querySelectorAll('.segmented').forEach((x) => segs.add(x));
              }
            }
            segs.forEach((seg) => { if (!seen.has(seg) && seg.isConnected) from(seg, gone); place(seg); });
          }).observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ['class', 'aria-selected'] });
        });
      })();
    })();
    """#

    /// The gizmo kit: macOS's own controls and colours as CSS, at zero
    /// specificity so any rule a page writes wins. Values are AppKit's in Dark
    /// Mode (measured on macOS 26 with `Scripts/kit-compare.swift`, which draws the
    /// kit beside AppKit's own controls on the same glass) and the HIG's; `~/Gizmos/DESIGN.md` is the
    /// guide an agent builds from. `__ACCENT__` is the person's accent colour,
    /// which WebKit does not know.
    private static let css = """
    [hidden] { display: none !important; }
    :root { color-scheme: dark; --accent: __ACCENT__; --window-radius: __RADIUS__px;
      --concentric: max(8px, calc(var(--window-radius) - 12px));
      /* A push button, pop-up or segmented control is concentric too (8b): AppKit's 6px corner in a
         window of 18px or less, a capsule (AppKit's large shape) 12px in from a 24px corner. */
      --control-radius: clamp(6px, calc(var(--window-radius) - 12px), 12px);
      --label: rgba(255,255,255,.897); --label-2: rgba(255,255,255,.55); --label-3: rgba(255,255,255,.25);
      --label-4: rgba(255,255,255,.10); --separator: rgba(255,255,255,.10);
      --fill: rgba(255,255,255,.10); --fill-2: rgba(255,255,255,.08); --fill-3: rgba(255,255,255,.05);
      --control: rgba(255,255,255,.102); --lift: brightness(1.114);
      --corner-6: url("data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' width='22' height='22'><path d='M9.172 0L12.828 0C15.469 0 16.79 0 18.211 0.449C19.763 1.014 20.986 2.237 21.551 3.789C22 5.21 22 6.531 22 9.172L22 12.828C22 15.469 22 16.79 21.551 18.211C20.986 19.763 19.763 20.986 18.211 21.551C16.79 22 15.469 22 12.828 22L9.172 22C6.531 22 5.21 22 3.789 21.551C2.237 20.986 1.014 19.763 0.449 18.211C0 16.79 0 15.469 0 12.828L0 9.172C0 6.531 0 5.21 0.449 3.789C1.014 2.237 2.237 1.014 3.789 0.449C5.21 0 6.531 0 9.172 0Z'/></svg>") 10 / 10px; --accent-on: color-mix(in srgb, var(--accent) 93%, #fff); --rim: rgba(255,255,255,.12); --on: #fff; --on-label: rgba(0,0,0,.85);
      --red: rgb(255,66,69); --orange: rgb(255,146,48); --yellow: rgb(255,214,0); --green: rgb(48,209,88);
      --blue: rgb(0,145,255); --purple: rgb(219,52,242); --pink: rgb(255,55,95); --teal: rgb(0,210,224);
      --ink: var(--label); --ink-2: var(--label-2); --ink-3: var(--label-3); --card: var(--fill-2);
      --hairline: var(--separator); --danger: var(--red); --accent-soft: var(--fill); }
    :where(html, body) { margin: 0; background: transparent; color: var(--label);
      font: 13px/16px system-ui, -apple-system, sans-serif; }
    :where(body) { padding: 12px; box-sizing: border-box; cursor: default; }
    :where(*, *::before, *::after) { box-sizing: border-box; }
    :where(h1, .title) { font-size: 15px; line-height: 20px; font-weight: 600; margin: 0 0 8px; }
    :where(h2, h3, .headline) { font-size: 13px; line-height: 16px; font-weight: 700; margin: 0 0 6px; }
    :where(p) { margin: 0 0 8px; }
    :where(.callout) { font-size: 12px; line-height: 15px; }
    :where(small, .subheadline) { font-size: 11px; line-height: 14px; }
    :where(.caption) { font-size: 10px; line-height: 13px; }
    :where(small, .secondary) { color: var(--label-2); }
    :where(.tertiary) { color: var(--label-3); }
    :where(.numeric) { font-variant-numeric: tabular-nums; }
    :where(.error, .destructive-text) { color: var(--red); }
    :where(a) { color: var(--accent); text-decoration: none; }
    :where(a:hover) { text-decoration: underline; }
    :where(code, pre, kbd) { font: 12px/15px ui-monospace, SFMono-Regular, Menlo, monospace; }
    :where(pre) { white-space: pre-wrap; background: var(--fill-3); padding: 8px 10px; border-radius: var(--concentric); margin: 0 0 8px; }
    :where(kbd) { padding: 1px 5px; border-radius: 4px; background: var(--fill); }
    :where(blockquote) { margin: 0 0 8px; padding-left: 10px; border-left: 2px solid var(--separator); color: var(--label-2); }
    :where(ul, ol) { margin: 0 0 8px; padding-left: 20px; }
    :where(li) { margin: 2px 0; }
    :where(hr, .separator) { border: 0; height: 1px; background: var(--separator); margin: 5px 0; }
    :where([data-symbol]) { display: inline-block; width: 1em; height: 1em; flex: none; vertical-align: -0.15em;
      background: currentColor; -webkit-mask: var(--sf) center / contain no-repeat; }

    :where(button, .button) { font: 13px/16px system-ui, -apple-system, sans-serif; color: var(--label); min-height: 24px;
      padding: 0 12.25px; border: 0; border-radius: var(--control-radius); background: var(--control); -webkit-backdrop-filter: var(--lift); backdrop-filter: var(--lift);
      display: inline-flex; align-items: center; justify-content: center; gap: 6px; white-space: nowrap; }
    :where(button:not(.circle), .button, select) { -webkit-mask-box-image: var(--corner-6); }
    :where(button:active, .button:active) { background: rgba(255,255,255,.18); }
    :where(button:disabled) { color: rgba(255,255,255,.345); background: rgba(255,255,255,.051); -webkit-backdrop-filter: brightness(1.054); backdrop-filter: brightness(1.054); }
    :where(button:focus-visible, select:focus-visible, input:focus-visible, textarea:focus-visible) {
      outline: 3px solid color-mix(in srgb, var(--accent) 50%, transparent); outline-offset: 1px; }
    /* A text field's ring sits on its edge, as macOS draws it: a gap shows the panel as a second border. */
    :where(input:focus-visible, textarea:focus-visible) { outline-offset: 0; }
    :where(button.primary) { background: var(--accent); color: #fff; box-shadow: none; -webkit-backdrop-filter: none; backdrop-filter: none;
      -webkit-mask-box-image: none; border-radius: calc(var(--control-radius) - .25px); }
    :where(button.primary:hover) { background: color-mix(in srgb, var(--accent) 85%, #fff); }
    :where(button.primary:disabled, button.circle:disabled) { background: var(--fill-3); color: var(--label-3); }
    :where(button.plain) { background: transparent; box-shadow: none; padding: 0 6px; -webkit-backdrop-filter: none; backdrop-filter: none; }
    :where(button.plain:hover) { background: var(--fill); }
    :where(button.large:not(.circle)) { min-height: 28px; padding: 0 14px; border-radius: 14px; -webkit-mask-box-image: url("data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' width='48' height='28'><path d='M21.4 0L26.6 0C33.6 0 38.3.15 41.5 2.18A14 14 0 0 1 41.5 25.82C38.3 27.85 33.6 28 26.6 28L21.4 28C14.4 28 9.7 27.85 6.5 25.82A14 14 0 0 1 6.5 2.18C9.7.15 14.4 0 21.4 0Z'/></svg>") 14 22 / 14px 22px; }
    /* The corner masks draw the corners; a border-radius under them would cut the first pixels twice,
       so there is one only where the control is rounder than the mask: 0 at 6px, a capsule at 12px. */
    :where(button:not(.circle, .primary, .segmented > *, :focus-visible), .button:not(:focus-visible), select:not(:focus-visible)) {
      border-radius: calc((var(--control-radius) - 6px) * 2); }
    :where(button.circle) { width: 28px; height: 28px; min-height: 0; padding: 0; border-radius: 50%; font-size: 13px;
      background: var(--fill); box-shadow: none; -webkit-backdrop-filter: none; backdrop-filter: none; }
    :where(button.circle.large) { width: 38px; height: 38px; font-size: 17px; }
    :where(button.circle:hover) { background: rgba(255,255,255,.18); }
    /* A rail (DESIGN.md 19), as ChatGPT's and Arc's sidebars (Vadim 2026-12-15): the rail on a lighter ground, what it
       switches on a darker area that runs to the glass, its leading corners 8px round, the kit's smallest
       surface corner (Vadim 2026-12-15; the window's 24 was too much). Its other corners are the window's, so the radii inside it stay the window's. 32px buttons 4px apart,
       12px off the glass; the open one on DockPick's quiet fill at full ink, the rest at secondary ink. */
    :where(:has(> .rail:not([hidden]))) { background: rgba(255,255,255,.05); border-radius: var(--window-radius); }
    :where(.rail) { position: relative; flex: none; display: flex; flex-direction: column; gap: 4px; padding: 12px; }
    :where(.rail:not([hidden]) + *) { background: rgba(0,0,0,.24); overflow: hidden;
      border-radius: 8px var(--window-radius) var(--window-radius) 8px; }
    :where(.rail > button) { position: relative; width: 32px; height: 32px; min-height: 0; padding: 0; display: grid; place-items: center;
      border-radius: var(--concentric); background: transparent; box-shadow: none; -webkit-backdrop-filter: none; backdrop-filter: none;
      -webkit-mask-box-image: none; color: var(--label-2); font-size: 15px; }
    :where(.rail > button:hover) { background: rgba(255,255,255,.07); color: var(--label); }
    :where(.rail > button.selected) { background: rgba(255,255,255,.15); color: var(--label); }
    :where(.rail > button:active) { background: rgba(255,255,255,.18); }
    :where(.rail > button > img, .rail > button > svg) { width: 20px; height: 20px; }
    :where(.on, [aria-pressed="true"]) { background: var(--on); color: var(--on-label); }
    :where(.on.accent, [aria-pressed="true"].accent) { background: var(--accent); color: #fff; }

    :where(input:not([type]), input[type=text], input[type=search], input[type=email], input[type=url],
      input[type=number], input[type=password], input[type=tel], textarea) { font: 13px/16px system-ui, -apple-system, sans-serif;
      color: var(--label); background: var(--fill-2); border: 0; box-shadow: 0 0 0 1px rgba(255,255,255,.043);
      border-radius: 6px; padding: 4px 6px; min-height: 24px; }
    :where(input[type=search]) { border-radius: 12px; padding: 4px 10px 4px 24px;
      background: var(--fill-2) url("sf://magnifyingglass?size=13&weight=regular&color=%239b9b9b") 6px center no-repeat; }
    :where(input, textarea)::placeholder { color: rgba(255,255,255,.5); }
    :where(select) { -webkit-appearance: none; appearance: none; font: 13px/16px system-ui, -apple-system, sans-serif;
      color: var(--label); min-height: 24px; padding: 0 36px 0 12px; border: 0; border-radius: var(--control-radius);
      background: var(--control) url("sf://chevron.up.chevron.down?size=10.5&weight=semibold&color=%23ecedef") right 8px center no-repeat;
      -webkit-backdrop-filter: var(--lift); backdrop-filter: var(--lift); }
    :where(input[type=checkbox]:not([switch]):not(.switch), input[type=radio]) { -webkit-appearance: none; appearance: none;
      width: 16px; height: 16px; margin: 0; flex: none; background: rgba(255,255,255,.137); -webkit-backdrop-filter: brightness(1.159); backdrop-filter: brightness(1.159);
      border-radius: 5.25px; vertical-align: -3px; }
    :where(input[type=checkbox]:not([switch]):not(.switch):not(:focus-visible)) { border-radius: 0; -webkit-mask: url("data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' width='16' height='16'><path d='M7.873 0L8.127 0C10.394 0 11.528 0 12.748 0.386C14.08 0.871 15.129 1.92 15.614 3.252C16 4.472 16 5.606 16 7.873L16 8.127C16 10.394 16 11.528 15.614 12.748C15.129 14.08 14.08 15.129 12.748 15.614C11.528 16 10.394 16 8.127 16L7.873 16C5.606 16 4.472 16 3.252 15.614C1.92 15.129 0.871 14.08 0.386 12.748C0 11.528 0 10.394 0 8.127L0 7.873C0 5.606 0 4.472 0.386 3.252C0.871 1.92 1.92 0.871 3.252 0.386C4.472 0 5.606 0 7.873 0Z'/></svg>") center / 100% 100%; }
    :where(input[type=radio]) { border-radius: 50%; }
    :where(input[type=checkbox]:not([switch]):not(.switch):checked) { background: var(--accent-on)
      url("sf://checkmark?size=10.5&weight=heavy&color=%23ffffff") center no-repeat; }
    :where(input[type=radio]:checked) { background: url("data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' width='6' height='6'><circle cx='3' cy='3' r='2.5' fill='white'/></svg>") center no-repeat, var(--accent-on); }
    :where(input[type=checkbox][switch], input.switch) { -webkit-appearance: none; appearance: none; width: 54px; height: 24px;
      margin: 0; flex: none; border-radius: 12px; vertical-align: middle; --x: 2px; --k: #e5e6e9;
      background: rgba(255,255,255,.137); -webkit-backdrop-filter: brightness(1.159); backdrop-filter: brightness(1.159); }
    :where(input[type=checkbox][switch], input.switch)::before { content: ""; display: block; width: 32px; height: 20px;
      margin: 2px 0 0 var(--x); border-radius: 10px; background: var(--k); filter: drop-shadow(0 1px 3.5px rgba(0,0,0,.13)) drop-shadow(0 0 18px rgba(0,0,0,.08)); }
    :where(input[type=checkbox][switch]:checked, input.switch:checked) { --x: 20px; --k: #efefef; background: var(--accent-on); }
    :where(input[type=range]) { -webkit-appearance: none; appearance: none; width: 100%; height: 18px; margin: 0;
      background: transparent; --value: 50%; }
    :where(input[type=range])::-webkit-slider-runnable-track { height: 6px; border-radius: 3px;
      background: linear-gradient(to right, var(--accent-on) var(--value), rgba(255,255,255,.137) var(--value));
      -webkit-backdrop-filter: brightness(1.159); backdrop-filter: brightness(1.159); }
    :where(input[type=range])::-webkit-slider-thumb { -webkit-appearance: none; width: 20px; height: 16px; margin-top: -5px;
      border-radius: 8px; background: #e0e1e3; box-shadow: 0 0 1.5px rgba(0,0,0,.1), 0 3px 12px rgba(0,0,0,.11), 0 2px 24px rgba(0,0,0,.04); }
    :where(progress) { -webkit-appearance: none; appearance: none; width: 100%; height: 8px; border: 0; }
    :where(progress)::-webkit-progress-bar { background: rgba(255,255,255,.079); border-radius: 4px; padding-right: 1.9px; box-shadow: inset 0 0 0 .5px rgba(255,255,255,.04); }
    :where(progress)::-webkit-progress-value { background: var(--accent); border-radius: 4px; }

    /* A corner mask would hide the focus ring, which is drawn outside the box. */
    :where(button:focus-visible, select:focus-visible) { -webkit-mask-box-image: none; }

    :where(.segmented) { display: inline-flex; border-radius: calc(var(--control-radius) - .25px); background: var(--control); -webkit-backdrop-filter: var(--lift); backdrop-filter: var(--lift); }
    :where(.segmented > *) { border-radius: calc(var(--control-radius) - .25px); }
    :where(.segmented > button) { position: relative; flex: 1; padding: 0 10.25px 0 11.25px; background: transparent; -webkit-backdrop-filter: none; backdrop-filter: none;
      -webkit-mask-box-image: none; }
    :where(.segmented > button:first-child) { padding: 0 10.5px 0 10px; }
    /* The divider is its own box: as a background, a capsule segment's round end would clip it. */
    :where(.segmented > :not(.selected, [aria-selected="true"]) + button:not(.selected, [aria-selected="true"]))::before {
      content: ""; position: absolute; left: 0; top: calc(50% - 7px); width: 1px; height: 14px; background: rgba(255,255,255,.2); }
    :where(.segmented > .selected, .segmented > [aria-selected="true"]) { background: var(--accent-on); color: #fff; }
    /* The selection slides, as AppKit's does: the bridge sets --seg-x/--seg-w from .selected, and one pill under
       the segments moves there. Isolated so the pill stays above the control's own background. */
    :where(.segmented) { position: relative; isolation: isolate; }
    :where(.segmented.g-slide)::before { content: ""; position: absolute; z-index: -1; top: 0; bottom: 0; left: var(--seg-x); width: var(--seg-w);
      border-radius: calc(var(--control-radius) - .25px); background: var(--accent-on); transition: left .22s cubic-bezier(.3,0,0,1), width .22s cubic-bezier(.3,0,0,1); }
    :where(.segmented.g-still)::before { transition: none; }
    :where(.segmented.g-slide > .selected, .segmented.g-slide > [aria-selected="true"]) { background: transparent; }

    /* Concentric corners: a shape along its container's edge takes var(--concentric), the container's
       radius less the gap between them. The page's gutter is 12px and so is a module's, so inside a
       module (or a card) it is the window's radius less 24px. */
    :where(.module *, .card *) { --concentric: max(4px, calc(var(--window-radius) - 24px));
      --control-radius: clamp(6px, calc(var(--window-radius) - 24px), 12px); }
    :where(.module, .card) { background: var(--fill-2); border-radius: var(--concentric); padding: 12px; box-shadow: inset 0 0 0 .5px rgba(255,255,255,.16); }
    :where(.tile) { display: flex; align-items: center; gap: 10px; }
    :where(.module.tile) { border-radius: 999px; padding: 8px 14px 8px 8px; align-self: start; }
    :where(.tile .name) { font-weight: 600; }
    :where(.tile .value) { font-size: 11px; line-height: 14px; color: var(--label-2); }
    :where(.grid) { display: grid; grid-template-columns: repeat(auto-fill, minmax(140px, 1fr)); gap: 10px; }
    :where(.row) { display: flex; align-items: center; gap: 10px; min-height: 28px; }
    :where(.row > .grow, .row > .fill) { flex: 1; min-width: 0; }
    :where(.row > img) { width: 28px; height: 28px; flex: none; object-fit: contain; }
    :where(.list > .row > [data-symbol]:first-child) { font-size: 18px; width: 28px; }
    :where(.menu-item > img) { width: 20px; height: 20px; flex: none; object-fit: contain; }
    :where(.row > .value) { min-width: 44px; text-align: right; color: var(--label-2); font-variant-numeric: tabular-nums; }
    :where(.list > * + *) { border-top: 1px solid var(--separator); }
    :where(.list > .row) { padding: 6px 0; }
    :where(.column) { display: grid; gap: 10px; }
    :where(.spread) { display: flex; justify-content: space-between; align-items: baseline; gap: 8px; }
    :where(.spread > *) { margin: 0; }
    :where(.truncate) { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    :where(.empty) { padding: 24px 12px; text-align: center; color: var(--label-2); }
    :where(.gate) { min-height: 100%; box-sizing: border-box; display: flex; flex-direction: column; align-items: center;
      justify-content: center; gap: 10px; padding: 12px 8px; text-align: center; }
    :where(.gate > [data-symbol]:first-child) { font-size: 36px; color: var(--label-2); margin-bottom: 2px; }
    :where(.gate > .subheadline) { max-width: 280px; margin-top: -4px; }
    :where(.gate > input, .gate > textarea, .gate > button.primary) { width: 100%; max-width: 260px; box-sizing: border-box; }
    :where(.gate > input) { min-height: 28px; text-align: center; }
    :where(.gate > button.primary) { min-height: 28px; border-radius: 14px; }
    :where(.qr) { width: 176px; height: 176px; border-radius: var(--concentric); image-rendering: pixelated; }
    /* ui.reorder: the item being dragged, lifted above the others. */
    .g-lifted { scale: 1.1; filter: drop-shadow(0 6px 12px rgba(0,0,0,.4)); z-index: 2; }
    /* ui.dropTarget: while files are dragged over the panel it dims under a well that says what a drop does. */
    .g-drop { position: fixed; inset: 0; z-index: 1000; pointer-events: none; display: grid; padding: 8px; opacity: 0;
      background: rgba(0,0,0,.3); transition: opacity .14s ease-out; }
    .g-drop.on { opacity: 1; }
    /* The page under it steps back: blurred and dimmed, so the well is the one thing to read. */
    :where(body > :not(.g-drop)) { transition: filter .14s ease-out, opacity .14s ease-out; }   /* zero weight: a page's own transition wins */
    body.g-dropping > :not(.g-drop) { filter: blur(3px) saturate(.6); opacity: .3; }
    .g-drop-well { display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 6px; padding: 16px;
      text-align: center; color: var(--label); border: 2px dashed color-mix(in srgb, var(--accent) 75%, transparent);
      border-radius: max(6px, calc(var(--window-radius) - 8px)); background: color-mix(in srgb, var(--accent) 10%, transparent);
      transform: scale(.97); transition: transform .18s cubic-bezier(.2,.9,.3,1.2); }
    .g-drop.on .g-drop-well { transform: none; }
    .g-drop-badge { width: 52px; height: 52px; border-radius: 50%; display: grid; place-items: center; margin-bottom: 6px;
      background: var(--accent); color: #fff; font-size: 24px; box-shadow: 0 6px 18px rgba(0,0,0,.25); }
    .g-drop-well .subheadline { max-width: 240px; }
    @media (prefers-reduced-motion: reduce) { .g-drop, .g-drop-well, :where(body > :not(.g-drop)) { transition: none; } .g-drop-well { transform: none; } }
    /* Loading (DESIGN.md 15): skeletons shaped like what is coming, busy for a refresh, a spinner inside a control. */
    .g-sk { display: block; border-radius: 4px; background: linear-gradient(90deg, var(--fill-2) 35%, var(--fill) 50%, var(--fill-2) 65%)
      var(--fill-2); background-size: 300% 100%; animation: g-shine 1.5s ease-in-out infinite; }
    .g-sk-row { pointer-events: none; }
    .g-sk-icon { width: 28px; height: 28px; flex: none; border-radius: 6px; }
    .g-sk-line { height: 9px; border-radius: 4.5px; }
    .g-sk-value { width: 40px; flex: none; }
    .g-sk-tile { pointer-events: none; min-width: 0; }
    .g-sk-pic { border-radius: var(--concentric); }
    .g-sk-tile .g-sk-line { margin: 8px auto 0; }
    @keyframes g-shine { from { background-position: 100% 0; } to { background-position: 0 0; } }
    [aria-busy="true"] { opacity: .45; pointer-events: none; transition: opacity .2s ease-out .1s; }   /* a fast answer never flashes */
    .g-in { animation: g-in .2s ease-out; }
    @keyframes g-in { from { opacity: 0; } }
    .spinner { display: inline-block; flex: none; width: 1.15em; height: 1.15em; vertical-align: -0.2em; color: var(--label-2);
      background: conic-gradient(transparent 8%, currentColor);
      -webkit-mask: repeating-conic-gradient(from -6deg, #000 0 12deg, transparent 12deg 30deg), radial-gradient(farthest-side, transparent 45%, #000 47%);
      -webkit-mask-composite: source-in; mask-composite: intersect; animation: g-spin .9s steps(12) infinite; }
    @keyframes g-spin { to { transform: rotate(360deg); } }
    @media (prefers-reduced-motion: reduce) { .g-sk, .g-in { animation: none; } }
    .g-preview *, .g-preview *::before, .g-preview *::after { animation: none !important; transition: none !important; }
    :where(.form) { display: grid; grid-template-columns: auto 1fr; gap: 8px 10px; align-items: center; }
    :where(.form > label) { color: var(--label-2); }
    :where(.form > input, .form > select, .form > textarea) { width: 100%; min-width: 0; }
    :where(.form > .wide) { grid-column: 1 / -1; }
    :where(.stat) { font-size: 28px; line-height: 32px; font-weight: 600; font-variant-numeric: tabular-nums; }
    :where(.badge) { display: inline-flex; align-items: center; padding: 1px 6px; border-radius: 5px; background: var(--fill);
      color: var(--label-2); font-size: 11px; line-height: 14px; white-space: nowrap; }
    :where(.hints) { margin-top: 8px; padding-top: 6px; border-top: 1px solid var(--separator); color: var(--label-2);
      font-size: 11px; line-height: 14px; }
    :where(table) { width: 100%; border-collapse: collapse; font: inherit; color: inherit; }
    :where(th, td) { padding: 4px 10px 4px 0; text-align: left; border-bottom: 1px solid var(--separator); }
    :where(th) { font-size: 11px; line-height: 14px; font-weight: 400; color: var(--label-2); }
    :where(tr:last-child > td) { border-bottom: 0; }
    :where(td.numeric, th.numeric) { text-align: right; padding-right: 0; }
    :where(.segments) { display: flex; height: 6px; border-radius: 3px; overflow: hidden; background: rgba(255,255,255,.18); }
    :where(.segments > *) { display: block; height: 100%; background: var(--label); }
    :where(.g-chart) { display: block; width: 100%; }
    :where(.g-bars) { display: flex; align-items: flex-end; gap: 1px; }
    :where(.g-bars > i) { flex: 1; min-height: 1px; border-radius: 1px; background: var(--label); }
    :where(.g-bars > i.zero) { background: var(--fill); }
    :where(.g-chart polyline) { fill: none; stroke: var(--label); stroke-width: 1.5; }
    :where(.reveal) { opacity: 0; transition: opacity .12s; }
    :where(.row:hover, .module:hover, .menu-item:hover) :where(.reveal), :where(.reveal:focus-within) { opacity: 1; }
    :where(.menu) { display: flex; flex-direction: column; margin: 0 -8px; }
    :where(.menu-title) { display: flex; justify-content: space-between; align-items: baseline; gap: 12px;
      font-weight: 700; padding: 4px 8px; }
    :where(.menu-title .value, .menu-item .value) { font-weight: 400; color: var(--label-2); margin-left: auto; }
    :where(.menu-section) { font-weight: 700; color: var(--label-2); padding: 6px 8px 2px; }
    :where(.menu-item) { display: flex; align-items: center; gap: 8px; min-height: 24px; padding: 2px 8px;
      border-radius: max(6px, calc(var(--window-radius) - 4px)); color: var(--label); }
    :where(.menu-item:hover) { background: var(--fill); }
    :where(.menu-item.selected, .menu-item[aria-selected="true"]) { background: var(--accent); color: #fff; }
    :where(.menu-item.selected .value, .menu-item[aria-selected="true"] .value) { color: inherit; opacity: .75; }
    :where(.menu-item.disabled) { color: var(--label-3); background: transparent; }
    :where(.menu-item > button.circle) { pointer-events: none; }
    :where(.menu > hr, .menu > .separator) { margin: 5px 8px; }

    .g-answer-page { padding: 0; }
    .g-answer { display: flex; flex-direction: column; }
    .g-head { display: flex; align-items: center; justify-content: space-between; padding: 10px 12px 4px 14px; }
    .g-label { font-size: 12px; font-weight: 600; color: var(--label-2); }
    .g-tools { display: flex; gap: 2px; }
    .g-icon { background: transparent; box-shadow: none; padding: 5px; min-height: 0; border-radius: 7px; color: var(--label-2); display: grid; place-items: center; }
    .g-icon:hover { background: var(--fill); color: var(--label); }
    .g-head[hidden] + .g-body { padding-top: 12px; }
    .g-body { padding: 2px 14px 12px; font-size: 13px; line-height: 18px; user-select: text; -webkit-user-select: text; }
    .g-body > :last-child { margin-bottom: 0; }
    .g-foot { padding: 0 12px 12px; }
    /* A side edge's glass is 514 tall; the bar takes 36 of a ring window's: the page is 221 (half the glass) to 478.
       In px, not vh: ui.fit measures the page, and a height in vh would hold the window at whatever it is. */
    .g-answer-window .g-answer { min-height: 221px; max-height: 478px; }
    .g-answer-window .g-body { flex: 1; min-height: 0; overflow: auto; }
    /* A field that holds its own buttons (Vadim, 2026-12-17, after ChatGPT's): a 36px capsule on a faint fill, the
       text in it, tools inside at its start bare until pointed at or .on (the edges' quiet fill), and the send
       button inside at its end, a white disc with a dark arrow. 24px buttons 6px in: concentric with the capsule.
       Focus rings the capsule, not the text inside it. */
    :where(.input-bar) { display: flex; align-items: flex-end; gap: 2px; min-height: 36px; padding: 6px; border-radius: 18px;
      background: rgba(255,255,255,.06); box-shadow: inset 0 0 0 1px rgba(255,255,255,.12); cursor: text; }
    :where(.input-bar:focus-within) { box-shadow: inset 0 0 0 1px rgba(255,255,255,.24); }
    :where(.input-bar > input, .input-bar > textarea) { flex: 1; min-width: 0; min-height: 24px; padding: 4px 6px; resize: none;
      background: transparent; box-shadow: none; border-radius: 0; outline: none; }
    :where(.input-bar > button) { flex: none; width: 24px; height: 24px; min-height: 0; padding: 0; border-radius: 50%;
      -webkit-mask-box-image: none; background: transparent; box-shadow: none; -webkit-backdrop-filter: none; backdrop-filter: none;
      color: var(--label-2); display: grid; place-items: center; cursor: default; }
    :where(.input-bar > button:hover) { background: rgba(255,255,255,.08); color: var(--label); }
    :where(.input-bar > button.on) { background: rgba(255,255,255,.18); color: var(--label); }
    :where(.input-bar > button.send) { background: var(--on); color: var(--on-label); }
    :where(.input-bar > button.send:disabled) { background: rgba(255,255,255,.12); color: var(--label-3); }
    .g-shimmer { color: var(--label-3); animation: g-pulse 1.2s ease-in-out infinite; }
    :where(*) { scrollbar-width: none; }
    ::-webkit-scrollbar { display: none; }
    .g-scroller { position: fixed; z-index: 2147483647; width: 7px; border-radius: 4px; background: rgba(255,255,255,.45);
      box-shadow: 0 0 0 .5px rgba(0,0,0,.25); opacity: 0; pointer-events: none; transition: opacity .3s .1s, width .12s, margin .12s; }
    .g-scroller.on { opacity: 1; pointer-events: auto; transition: opacity .1s, width .12s, margin .12s; }
    .g-scroller:hover, .g-scroller.drag { width: 11px; margin-left: -4px; background: rgba(255,255,255,.6); }
    @keyframes g-pulse { 50% { opacity: .45; } }
    @media (prefers-reduced-motion: reduce) { :where(*), :where(.segmented)::before { transition: none !important; } }
    """
}
