// The Mac on the first screen. The tools are the app's own pages (live/, built by scripts/live/build.py) in iframes;
// this file is what Gizmate is to them: a few sample files, the edges that open, and dragging between everything.
// Nothing leaves the browser: a file a visitor drops in is a blob URL here and is gone on reload.
window.Live = (() => {
  const HOME = "/Users/alex", DESK = `${HOME}/Desktop`, SHOTS = `${DESK}/Screenshots`, DOWN = `${HOME}/Downloads`;
  const CACHE = `${HOME}/Gizmos/drive-drop/.gizmate/data/cache`, SAVED = `${HOME}/Gizmos/telegram-saved/.gizmate/data`, MADE = `${HOME}/Gizmos/generate/.gizmate/data`;
  const BASE = "live/", now = Date.now(), MIN = 60e3;
  const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
  const calm = matchMedia("(prefers-reduced-motion: reduce)").matches, touch = matchMedia("(pointer: coarse)").matches;
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const nameOf = (p) => p.split("/").pop(), dirOf = (p) => p.slice(0, p.lastIndexOf("/"));
  const esc = (s) => String(s).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

  // ---------------------------------------------------------------- files
  const files = new Map();      // path → { path, url, size, mime, created, modified, picture, text }
  const seen = new Map();       // every path there ever was → its entry, so a card outlives the file it shows
  const watches = new Map();    // watch id → { win, path }
  function put(path, entry) {
    const file = { created: Date.now(), modified: Date.now(), ...entry, path };
    files.set(path, file); seen.set(path, file); changed(dirOf(path));
    return file;
  }
  function drop(path) { if (files.delete(path)) changed(dirOf(path)) }
  const pending = new Set();
  function changed(dir) {
    if (!pending.size) setTimeout(() => {
      const dirs = [...pending]; pending.clear();
      for (const [id, w] of watches) if (dirs.includes(w.path)) w.win.gizmate?._emit(`watch:${id}`, {});
      if (dirs.includes(DESK)) drawDesk();
    }, 30);
    pending.add(dir);
  }
  const free = (dir, name) => {
    const dot = name.lastIndexOf("."), stem = dot > 0 ? name.slice(0, dot) : name, ext = dot > 0 ? name.slice(dot) : "";
    for (let i = 1; ; i++) { const p = `${dir}/${i > 1 ? `${stem} ${i}` : stem}${ext}`; if (!files.has(p)) return p }
  };
  // The app's own rule: a move, a copy with ⌥, and always a copy out of a tool's own data.
  function place(paths, dir, { copy = false } = {}) {
    return paths.filter((p) => seen.has(p)).map((from) => {
      if (dirOf(from) === dir && !copy) return from;
      const to = free(dir, nameOf(from)), f = seen.get(from);
      put(to, { ...f, modified: Date.now(), created: Date.now() });
      if (!copy && !from.includes("/.gizmate/")) drop(from);
      return to;
    });
  }
  const sample = (dir, name, size, ago, mime = "image/webp") =>
    put(`${dir}/${name}`, { url: `${BASE}files/${encodeURIComponent(name.replace(/\.[^.]+$/, ""))}.webp`, size, mime, picture: true, created: now - ago * MIN, modified: now - ago * MIN });
  const PDF = "application/pdf";
  sample(DESK, "Party corgi.png", 1258291, 4); sample(DESK, "Launch plan.pdf", 840233, 60, PDF);
  sample(DOWN, "Coast.jpg", 1840233, 30); sample(DOWN, "Hills.jpg", 940233, 48); sample(DOWN, "Invoice 1042.pdf", 184233, 90, PDF); sample(DOWN, "Kyoto trip.jpg", 3204110, 200);
  sample(CACHE, "Brand guide.pdf", 2411724, 300, PDF); sample(CACHE, "Kyoto trip.jpg", 3204110, 400); sample(CACHE, "Moodboard.png", 1840233, 500);
  sample(SAVED, "Hills.jpg", 940233, 120); sample(SAVED, "Invoice 1042.pdf", 184233, 1500, PDF);
  for (const [i, n] of ["Party corgi", "Bubbles", "Moodboard", "Artwork"].entries()) sample(MADE, `${n}.png`, 900000, 60 * (i + 1));
  const shot = (n, url, ago) => put(`${SHOTS}/${n}`, { url, size: 640000, mime: "image/png", picture: true, created: now - ago * MIN, modified: now - ago * MIN });
  shot("Screenshot 2026-12-21 at 16.40.52.png", "assets/og.png", 900); shot("Screenshot 2026-12-20 at 10.02.11.png", "live/files/Kyoto%20trip.webp", 3000);

  const ICON = { app: (n) => `${BASE}icons/${n}.webp`, folder: `${BASE}icons/Folder.webp`, doc: `${BASE}icons/Document.webp` };
  const abs = (u) => new URL(u, document.baseURI).href;
  const picture = (path) => {
    if (/\.app$/.test(path)) return ICON.app(nameOf(path).slice(0, -4));
    if (/FolderIcon/.test(path)) return ICON.folder;
    const f = seen.get(path);
    return f?.picture ? f.url : ICON.doc;
  };
  // Pages add "?v=" or "&v=" to these, which a blob URL takes only after a "#".
  const link = (u) => (u.startsWith("blob:") ? `${u}#` : `${abs(u)}?`);

  async function adopt(list, dir = DESK) {
    return [...list].slice(0, 12).map((f) => put(free(dir, f.name), { url: URL.createObjectURL(f), size: f.size, mime: f.type, picture: /^image\/(?!hei)/.test(f.type) }).path);
  }
  const blobOf = async (f) => (await fetch(f.url)).blob();
  const base64 = (blob) => new Promise((r) => { const x = new FileReader(); x.onload = () => r(x.result.split(",")[1]); x.readAsDataURL(blob) });
  const fromBase64 = (data, type) => new Blob([Uint8Array.from(atob(data), (c) => c.charCodeAt(0))], { type });

  // ---------------------------------------------------------------- what the Mac would answer
  const note = (id, title, text, tag, ...pics) => ({ id, title, text, tag, images: pics.map((p, i) => ({ id: id + i, path: p, thumb: p })) });
  const notes = {
    tags: [{ id: "t1", name: "Ideas", symbol: "lightbulb" }, { id: "t2", name: "Work", symbol: "briefcase" }, { id: "t3", name: "Trip", symbol: "airplane" }],
    notes: [note("n1", "Spring poster", "Corgi on a skateboard, sunset behind.\nTry two reds and one with no text.", "t1", `${MADE}/Party corgi.png`),
      note("n2", "Client call", "Pro at $12, Team at $29. Send the new pricing after three.", "t2"),
      note("n3", "Weekend in the mountains", "Boots, lamp, rain jacket, tea.\nCabin 4, the door code comes on Friday.", "t3", `${DOWN}/Kyoto trip.jpg`, `${DOWN}/Hills.jpg`)],
  };
  const devices = [
    { uid: "spk", name: "MacBook Air Speakers", transport: "built-in", input: false, output: true, defaultOutput: true, systemOutput: true, volume: 0.62, muted: false },
    { uid: "pods", name: "AirPods Pro", transport: "bluetooth", input: true, output: true, volume: 0.5, inputVolume: 0.7 },
    { uid: "mic", name: "MacBook Air Microphone", transport: "built-in", input: true, output: false, defaultInput: true, inputVolume: 0.74, inputMuted: false }];
  const SYS = (n) => `/System/Applications/${n}.app`;
  const sounds = [["Music", 501, true, 1], ["Safari", 502, false, 0.8], ["FaceTime", 503, false, 1], ["Podcasts", 504, false, 1.2]]
    .map(([name, pid, playing, volume]) => ({ pid, name, bundleID: `com.apple.${name}`, path: SYS(name), playing, volume, output: null }));
  const TRACKS = [["Weightless", "Marconi Union", 485, "Artwork"], ["Harbor Lights", "Sample Band", 214, "Bubbles"], ["Orange Hour", "Sample Band", 187, "Moodboard"]];
  const music = { at: Date.now() - 172e3, held: null, i: 0 };
  const track = () => {
    const [title, artist, duration, art] = TRACKS[music.i], position = music.held ?? ((Date.now() - music.at) / 1000) % duration;
    return { app: "Music", title, artist, album: "", duration, position, playing: music.held === null, artwork: `${MADE}/${art}.png` };
  };
  const displays = [{ id: 1, screen: 1, name: "This Page", builtin: true, main: true, brightness: 1, dim: 1, ddc: false },
    { id: 2, screen: 2, name: "Studio Display", builtin: false, main: false, brightness: 0.64, volume: 0.4, dim: 1, ddc: true }];
  let procs = [["Safari", 610, 18, 820e6], ["Xcode", 611, 31, 1.9e9], ["Music", 612, 4, 240e6], ["Photos", 613, 7, 410e6], ["Mail", 614, 2, 190e6], ["Notes", 615, 1, 120e6], ["Finder", 616, 1, 150e6]];
  const about = (v, k = 0.15) => v * (1 - k + Math.random() * 2 * k);
  let rx = 48.2e9, tx = 6.1e9, beat = 0;
  const brew = [["ffmpeg", "Play, record, convert, and stream audio and video", "8.1.2"], ["gh", "GitHub command-line tool", "2.87.0"], ["git", "Distributed revision control system", "2.53.0"],
    ["node", "Platform built on V8 to build network applications", "25.6.1"], ["ripgrep", "Search tool like grep and The Silver Searcher", "15.1.0"]];
  const clip = { text: "" };
  async function copied(value, from) {
    if (value.image?.startsWith?.("data:")) {
      const path = free("/private/tmp", "Picture.png"), blob = await (await fetch(value.image)).blob();
      put(path, { url: URL.createObjectURL(blob), size: blob.size, mime: "image/png", picture: true });
      value = { image: path };
    }
    const file = [].concat(value.file || [])[0];
    Object.assign(clip, { text: undefined, image: undefined, file: undefined }, value, file ? { file } : {});
    if (from !== "clipboard") frames.clipboard?.contentWindow.gizmate?._emit("clipboard", { ...clip });
  }
  const SEEDED = {
    clipboard: { items: JSON.stringify([
      { id: "c1", kind: "text", text: "https://developer.apple.com/design/human-interface-guidelines/materials", hash: "t1", time: "2:41 PM", pinned: true },
      { id: "c2", kind: "image", path: `${MADE}/Bubbles.png`, kept: true, hash: "i1", time: "2:38 PM" },
      { id: "c3", kind: "text", text: "Meet at the café at 3. I'll bring the prints.", hash: "t2", time: "2:30 PM" },
      { id: "c4", kind: "file", path: `${DOWN}/Invoice 1042.pdf`, hash: "f1", time: "2:12 PM" },
      { id: "c5", kind: "text", text: "Studio 4B, 12 Maple Street", hash: "t3", time: "1:58 PM" },
      { id: "c6", kind: "text", text: "const words = text.split(/\\s+/).filter(Boolean).length;", hash: "t4", time: "1:40 PM" }]) },
    ask: { chat: JSON.stringify({ at: now, turns: [{ question: "Which plan is cheaper for four people?", screen: true, answer: "**Team**, at $29 a month for everyone.\n\nFour seats on Pro would cost $48 a month, so Team saves you **$19**." }] }) },
    generate: { kind: '"image"', drafts: JSON.stringify({ image: "A corgi in a party hat riding a skateboard at sunset" }),
      items: JSON.stringify(["Party corgi", "Bubbles", "Moodboard", "Artwork"].map((n, i) => ({ id: `i${i}`, kind: "image", name: "Gpt Image 2", prompt: n, started: now - (i + 1) * 60 * MIN, state: "done", paths: [`${MADE}/${n}.png`] }))) },
    "folder-hub": { folders: JSON.stringify([DOWN, DESK]), root: DOWN },
    shelf: { items: JSON.stringify([{ id: "s1", kind: "file", path: `${DOWN}/Coast.jpg` }, { id: "s3", kind: "text", text: "Studio 4B, 12 Maple Street. Ring twice." }]) },
    scratchpad: { scratchpad: JSON.stringify({ active: "a", tabs: [
      { id: "a", name: "Today", text: "# Today\n\n- [x] Send the new pricing to Mia\n- [ ] Pick the poster red\n- [ ] Book the cabin for **Friday**\n\nCall the printer after three." },
      { id: "b", name: "Names", text: "Poster names\n\n- Sunset corgi\n- Four wheels, four legs" }] }) },
    "system-monitor": { switches: '{"alerts":true}' },
    network: { lastTest: JSON.stringify({ down: 612e6, up: 318e6, ping: 9, iface: "Wi-Fi", at: now - 180 * MIN }) },
  };

  // What a model would say, streamed. Honest about being a page.
  const ANSWERS = [
    [/invoice|billing address/i, "Hi Anna,\n\nYes, 12 Maple Street is still the right address. Please go ahead and send it.\n\nThanks!"], [/poster/i, "Of course, here it comes!"],
    [/coffee/i, "Ten works. See you there!"], [/saturday/i, "Nine is good, I'm in."], [/photos/i, "Just saw them, they're great!"], [/landed/i, "Welcome back! See you soon."], [/ready to look/i, "Looking now, thank you!"]];
  const LOOK = "This is a live demo, so no model looks at your picture.\n\nIn Gizmate it goes to **your own model** with the question, and the answer comes back here.";
  async function say(a, id, win) {
    const talk = id === "ask" ? !/(^|\n)User question:/.test(a.prompt) && a.images?.length ? LOOK : "This is a live demo, so I can't see your screen.\n\nIn Gizmate the camera sends a **screenshot** with your question, and the answer can circle things right on your screen."
      : (ANSWERS.find(([re]) => re.test(a.prompt.slice(-400))) || [, "Sounds good, thank you!"])[1];
    return stream(a, win, talk);
  }
  async function stream(a, win, talk) {
    const words = talk.split(/(?<=\s)/);
    await wait(450);
    for (let i = 1; i <= words.length; i++) {
      if (a.call && stopped.delete(a.call)) return "";
      if (a.stream) win.gizmate._emit(a.stream, { text: words.slice(0, i).join("") });
      await wait(28);
    }
    return talk;
  }
  const stopped = new Set();

  const ok = { code: 0, stdout: "", stderr: "" };
  const CALLS = {
    "clipboard.write": (a, id) => copied(a, id), "clipboard.read": () => ({ ...clip }),
    paste: (a, id) => paste(a, id),
    toast: (a) => toast(a.text, a), menu: (a) => popup(a.items), fileMenu: (a) => fileMenu(a.paths), quickLook: (a) => look(a.paths, a.index), confirm: (a) => confirmBox(a),
    open: (a) => { const u = String(a.url ?? a.path ?? ""); if (/^https?:/.test(u)) toast("A link opens in your browser"); else if (seen.has(u)) look([u]); return true },
    reveal: () => toast("Shows the file in Finder"), notify: (a) => toast(a.title || a.text),
    pickFiles: (a) => pick(a), resize: (a, id) => fit(id, a.height), hide: (a, id) => { close(sideOf(id)); return true }, show: (a, id) => { open(id); return true },
    close: (a, id) => { if (id === "editor") closeEditor(); return true },
    openWindow: (a) => { openEditor(a); return a.name }, dragWindow: () => moveEditor(),
    dragArm: (a, id, win) => arm(a, id, win),
    send: async (a, id) => { const to = a.to === "main" ? "screenshots" : a.to; if (SIDE[to]) { load(to); await ready(to) } tell(to, "message", { from: id, data: a.data }); return true },
    press: (a) => snap(a), screenshot: () => ({ path: `${SHOTS}/Screenshot 2026-12-21 at 16.40.52.png` }), annotate: () => true, ocr: () => ({ text: "50+ Mac tools. Change any by asking." }),
    watch: (a, id, win) => { watches.set(a.id, { win, path: a.path }); return true }, unwatch: (a) => watches.delete(a.id),
    "fs.list": (a) => [...files.values()].filter((f) => dirOf(f.path) === a.path).map(entry), "fs.stat": (a) => (files.has(a.path) ? entry(files.get(a.path)) : a.path === SHOTS || a.path === DOWN || a.path === DESK ? { path: a.path, name: nameOf(a.path), isDirectory: true, size: 0 } : null),
    "fs.put": (a) => place(a.paths, a.folder, a), "fs.move": (a) => { const f = seen.get(a.path); if (!f) return a.to; const to = files.has(a.to) ? free(dirOf(a.to), nameOf(a.to)) : a.to; put(to, f); drop(a.path); return to },
    "fs.trash": (a) => { a.paths.forEach(drop); toast(a.paths.length > 1 ? `${a.paths.length} moved to the Trash` : "Moved to the Trash"); return true }, "fs.remove": (a) => { a.paths.forEach(drop); return true }, "fs.mkdir": (a) => a.path,
    "fs.read": async (a) => { const f = seen.get(a.path); if (!f) throw new Error("No such file"); return f.text ?? (a.encoding === "base64" ? base64(await blobOf(f)) : (await blobOf(f)).text()) },
    "fs.write": (a) => {
      if (a.encoding !== "base64") { put(a.path, { text: a.text ?? a.data ?? a.content, size: 1, mime: "text/plain" }); return a.path }
      const mime = /\.webp$/.test(a.path) ? "image/webp" : "image/png", blob = fromBase64(a.text ?? a.data ?? a.content, mime);
      put(a.path, { url: URL.createObjectURL(blob), size: blob.size, mime, picture: true }); return a.path;
    },
    exec: (a) => exec(a),
    "image.info": (a) => new Promise((r) => { const i = new Image(); i.onload = () => r({ width: i.naturalWidth, height: i.naturalHeight }); i.onerror = () => r({ width: 800, height: 600 }); i.src = seen.get(a.path)?.url || "" }),
    "pointer.position": () => ({ x: 0, y: 0, screen: 1 }), "windows.screens": () => [{ id: 1, main: true, visible: { x: 0, y: 0, width: innerWidth, height: innerHeight } }],
    llm: say, "llm.stop": (a) => stopped.add(a.call), "text.clean": (a) => a.text, "text.unwrap": (a) => a.text,
    context: () => ({ language: { name: "English" }, draftLanguage: { name: "English" }, style: { directive: "" }, glossary: "", notes: "", aboutYou: "" }),
    symbols: (a) => { const all = ["lightbulb", "briefcase", "airplane", "tag", "star", "house", "heart", "music.note", "folder", "paperplane", "camera", "pencil", "link", "photo", "bell", "flame"]; return all.filter((n) => n.includes((a.query || "").toLowerCase())) },
    "notes.list": () => structuredClone(notes), "notes.add": (a) => { const id = crypto.randomUUID(); notes.notes.unshift({ id, title: a.title || "", text: a.text || "", tag: a.tag ?? null, images: [] }); noted(); return id },
    "notes.update": ({ id, ...f }) => { Object.assign(notes.notes.find((n) => n.id === id) || {}, f); noted() }, "notes.delete": (a) => { notes.notes = notes.notes.filter((n) => n.id !== a.id); noted() },
    "notes.move": (a) => { const from = notes.notes.findIndex((n) => n.id === a.id), [n] = notes.notes.splice(from, 1); notes.notes.splice(notes.notes.findIndex((x) => x.id === a.to), 0, n); noted() },
    "notes.attach": (a) => { notes.notes.find((n) => n.id === a.id)?.images.push(...a.paths.map((path) => ({ id: crypto.randomUUID(), path, thumb: path }))); noted() },
    "notes.removeImage": (a) => { const n = notes.notes.find((x) => x.id === a.id); if (n) n.images = n.images.filter((i) => i.id !== a.image); noted() },
    "notes.addTag": (a) => { const id = crypto.randomUUID(); notes.tags.push({ id, name: a.name, symbol: a.symbol }); noted(); return id }, "notes.updateTag": ({ id, ...f }) => { Object.assign(notes.tags.find((t) => t.id === id) || {}, f); noted() },
    "notes.deleteTag": (a) => { notes.tags = notes.tags.filter((t) => t.id !== a.id); noted() },
    "audio.devices": () => devices, "audio.apps": () => sounds,
    "audio.setVolume": (a) => { const d = devices.find((x) => x.uid === a.uid); if (d) d[a.kind === "input" ? "inputVolume" : "volume"] = a.value }, "audio.setMuted": (a) => { const d = devices.find((x) => x.uid === a.uid); if (d) d[a.kind === "input" ? "inputMuted" : "muted"] = a.muted; tell("sound", "audio") },
    "audio.setDefault": (a) => { const k = a.kind === "input" ? "defaultInput" : "defaultOutput"; devices.forEach((d) => (d[k] = d.uid === a.uid)); tell("sound", "audio") },
    "audio.setAppVolume": (a) => { const s = sounds.find((x) => [String(x.pid), x.bundleID, x.name].includes(a.app)); if (s) s.volume = a.volume }, "audio.setAppOutput": (a) => { const s = sounds.find((x) => [String(x.pid), x.bundleID, x.name].includes(a.app)); if (s) s.output = a.uid || null },
    "media.nowPlaying": track,
    "media.command": (a) => {
      if (/next|prev/i.test(a.command)) { music.i = (music.i + (/next/i.test(a.command) ? 1 : 2)) % 3; music.at = Date.now(); if (music.held !== null) music.held = 0 }
      else if (music.held === null && !/^play$/i.test(a.command)) music.held = track().position;
      else if (music.held !== null) { music.at = Date.now() - music.held * 1000; music.held = null }
      setTimeout(() => tell("now-playing", "media", track()), 60);
    },
    "display.list": () => displays, "display.setBrightness": (a) => light(a, "brightness"), "display.dim": (a) => light(a, "dim"), "display.setVolume": (a) => { displays[1].volume = a.volume ?? a.value },
    "sensors.read": () => ({ cpu: about(48, 0.08), gpu: about(44, 0.08), fans: [0, 1].map((index) => ({ index, rpm: about(1460, 0.04), min: 1200, max: 5800 })) }),
    "power.battery": () => ({ present: true, percent: 82, charging: false, source: "Battery", minutesLeft: 412, cycles: 96, health: 97 }),
    "volumes.list": () => [{ root: true, name: "Macintosh HD", total: 994e9, available: 412e9 }], "system.info": () => ({ thermal: "nominal" }),
    "system.usage": () => ({ cpu: about(0.23), cores: 10, memory: { total: 25769803776, used: about(13.4e9, 0.02), app: 8.2e9, wired: 2.4e9, compressed: 1.9e9, cached: 6.1e9, swap: 0, pressure: "normal" } }),
    "apps.running": () => procs.map(([name, pid]) => ({ name, pid, bundleID: `com.apple.${name}`, path: SYS(name), active: name === "Safari" })),
    "apps.quit": (a) => { procs = procs.filter(([n, pid]) => ![n, String(pid), `com.apple.${n}`].includes(String(a.app ?? a.pid))); return true },
    "system.processes": () => [...procs.map(([name, pid, cpu, memory]) => [name, pid, `${SYS(name)}/Contents/MacOS/${name}`, cpu, memory]), ["WindowServer", 150, "/System/Library/WindowServer", 12, 380e6], ["kernel_task", 0, "kernel_task", 9, 60e6], ["mds_stores", 320, "/System/Library/mds_stores", 3, 90e6]]
      .map(([name, pid, command, cpu, memory]) => ({ pid, ppid: 1, name, command, tty: "??", cpu: about(cpu), memory, energy: about(cpu / 2), diskRead: about(2e5), diskWrite: about(1e5), netIn: about(3e4), netOut: about(1e4) })),
    spawn: (a, id, win) => { toast("A live demo: nothing is installed"); return { code: 0 } }, voices: () => [], speak: () => { throw new Error("Speech runs in the app") }, "share.link": () => ({ url: "https://drive.google.com/file/d/1sAmPLe/view" }),
    "composio.accounts": () => ({}), "mcp.servers": () => ["treg"], http: () => ({ status: 200, body: "" }),
  };
  const entry = (f) => ({ name: nameOf(f.path), path: f.path, isDirectory: false, size: f.size || 0, mime: f.mime, created: f.created, modified: f.modified, added: f.created });
  const tell = (id, event, data) => frames[id]?.contentWindow.gizmate?._emit(event, data);
  const noted = () => setTimeout(() => { tell("note", "notes"); window.Ring?.tell("note", "notes") }, 0);
  function light(a, key) {
    const d = displays.find((x) => String(x.id) === String(a.id ?? a.display ?? a.screen)) || displays[0]; d[key] = a.value ?? a.brightness ?? a.level ?? a.dim ?? 1;
    document.documentElement.style.setProperty("--night", String((1 - Math.max(0.25, displays[0].brightness * displays[0].dim)).toFixed(3)));
  }
  function exec({ command: c, args = [], stdin }) {
    if (c.includes("screencapture location")) return { ...ok, stdout: SHOTS };
    if (c.includes("sample.sh")) { beat++; rx += 1e6 * (3 + 2.4 * Math.sin(beat / 2) + Math.random()); tx += 1e6 * (0.9 + 0.5 * Math.cos(beat / 1.6)); return { ...ok, stdout: `en0 192.168.1.24 ${Math.round(rx)} ${Math.round(tx)} Wi-Fi` } }
    if (c.includes("networkQuality")) return wait(2400).then(() => ({ ...ok, stdout: JSON.stringify({ dl_throughput: about(612e6), ul_throughput: about(318e6), base_rtt: about(9), interface_name: "Wi-Fi" }) }));
    if (c.includes("info --json")) return { ...ok, stdout: JSON.stringify({ casks: [], formulae: brew.map(([name, desc, version]) => ({ name, full_name: name, desc, installed: [{ version, installed_on_request: true }] })) }) };
    if (c.includes("outdated --json")) return { ...ok, stdout: JSON.stringify({ casks: [], formulae: [{ name: "node", installed_versions: ["25.6.1"], current_version: "25.7.0" }] }) };
    if (c.includes("brew search")) return { ...ok, stdout: `@F\n${["jq", "wget", "fzf", "bat", "htop"].filter((n) => !args[0] || n.includes(args[0]) || args[0].length > 1).join("\n")}\n@C\n` };
    if (c.startsWith("/bin/kill")) { const pid = Number(args.at(-1)), there = procs.some((p) => p[1] === pid); if (!c.includes("-0")) procs = procs.filter((p) => p[1] !== pid); return { ...ok, code: there ? 0 : 1 } }
    if (c.startsWith("base64 -D")) { const blob = fromBase64(stdin, "image/png"); put(args[0], { ...seen.get(args[0]), url: URL.createObjectURL(blob), size: blob.size, mime: "image/png", picture: true, modified: Date.now() }); return ok }
    if (/\bcp\b|^cat |sips -s format/.test(c) && args.length > 1) { const f = seen.get(args[0]); if (!f) return { ...ok, code: 1 }; put(args[1], { ...f, created: Date.now(), modified: Date.now() }); return { ...ok, stdout: c.includes("shasum") ? f.url : "" } }
    if (c.startsWith("rm ")) args.forEach(drop);
    if (c.startsWith("sips -g dpi")) return { ...ok, stdout: "144" };
    return ok;
  }
  function paste(a, id) {
    const at = caret;
    const path = a.image || (typeof a.text === "string" && seen.has(a.text) ? a.text : null);
    if (path) { if (opened.right === "inbox") { tell("inbox", "drop", { paths: [path], x: 0, y: 0, option: false }); return true } toast("Open a chat in Inbox and press it again"); return true }
    if (!at || !at.isConnected || at.ownerDocument.defaultView.frameElement?.id === `live-${id}`) { toast("Pastes where you are typing"); return true }
    at.focus();
    if (!at.ownerDocument.execCommand("insertText", false, a.text)) { at.setRangeText?.(a.text, at.selectionStart, at.selectionEnd, "end"); at.dispatchEvent(new Event("input", { bubbles: true })) }
    return true;
  }
  let caret = null;   // the text field last typed in, in any tool
  function snap() {
    document.body.append(Object.assign(document.createElement("div"), { className: "flash" }));
    setTimeout(() => $(".flash")?.remove(), 500);
    const d = new Date(), p = (n) => String(n).padStart(2, "0");
    put(free(SHOTS, `Screenshot ${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())} at ${p(d.getHours())}.${p(d.getMinutes())}.${p(d.getSeconds())}.png`), { url: "assets/og.png", size: 340000, mime: "image/png", picture: true });
    setTimeout(() => open("screenshots"), 420);
    return true;
  }

  // ---------------------------------------------------------------- the edges
  const SIDE = {}, frames = {}, opened = { left: null, right: null, top: null }, heights = {};
  $$(".dock [data-tool]").forEach((b) => (SIDE[b.dataset.tool] = b.closest(".dock").dataset.edge));
  const sideOf = (id) => SIDE[id], panelOf = (side) => $(`.pane[data-edge="${side}"]`), one = () => innerWidth < 960;
  function load(id) {
    if (frames[id]) return frames[id];
    const f = document.createElement("iframe");
    f.id = `live-${id}`; f.title = $(`.dock [data-tool="${id}"]`).title; f.src = `${BASE}${id}.html`; f.allow = "clipboard-write";
    f.inert = true;
    frames[id] = f; panelOf(SIDE[id]).append(f);
    return f;
  }
  function join(win, id) {
    const run = window.Ring?.of(win.frameElement);   // opened from the ring, in a window of its own (ring.js)
    win.__LIVE__ = {
      gizmo: { option: run?.option ?? null, preview: false, mode: run && !run.press ? "run" : "live", home: HOME, folder: `${HOME}/Gizmos/${id === "editor" ? "screenshots" : id}`, name: id, places: [run ? "ring" : SIDE[id] || "background"], window: null, id, edge: run ? null : SIDE[id] || null },
      storage: { ...SEEDED[id] }, thumb: (p) => link(picture(p)), file: (p) => { const u = seen.get(p)?.url; return u ? (u.startsWith("blob:") ? `${u}#` : abs(u)) : abs(ICON.doc) },
    };
    win.webkit = { messageHandlers: {
      gizmate: { postMessage: async ({ m, a }) => { if (m === "subscribe" && a.event === "drop") win.takesFiles = true; const f = run?.calls[m] || CALLS[m]; return f ? JSON.parse(JSON.stringify((await f(a, id, win)) ?? null)) : null } },
      gizmateLog: { postMessage: (x) => { if (x.level === "error") console.warn(`[${id}]`, x.text) } }, gizmateStore: { postMessage() {} } } };
    // dragArm must be heard in the press itself, not a promise later.
    const post = win.webkit.messageHandlers.gizmate.postMessage;
    win.webkit.messageHandlers.gizmate.postMessage = (msg) => (msg.m === "dragArm" ? (arm(msg.a, id, win), Promise.resolve(true)) : post(msg));
    hands(win, run ? `ring:${id}` : id);
    if (run) win.addEventListener("load", () => run.ready());
    else win.addEventListener("load", () => { frames[id]?.classList.add("ready"); if (frames[id]) frames[id].parentElement.classList.add("loaded") });
    win.document.addEventListener("focusin", (e) => { if (e.target.matches?.("textarea, input:not([type=range]):not([type=checkbox]), [contenteditable]")) caret = e.target });
  }
  function open(id, { quiet = false } = {}) {
    const side = SIDE[id], pane = panelOf(side), was = opened[side];
    if (one() && side !== "top") for (const s of ["left", "right"]) if (s !== side && opened[s]) close(s);
    if (side !== "top" && opened.top && !dragging) close("top");
    const f = load(id); opened[side] = id;
    $$(`.dock[data-edge="${side}"] [data-tool]`).forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.tool === id)));
    for (const x of $$("iframe", pane)) { x.classList.toggle("on", x === f); x.inert = x !== f }
    pane.classList.add("open"); pane.inert = false; $("#desk").classList.toggle("top-open", !!opened.top);
    if (side === "top") pane.style.setProperty("--h", `${heights[id] || 344}px`);
    if (!quiet && was !== id) f.contentWindow?.gizmate?._emit("show", {});
    if (touch) f.contentWindow?.document.activeElement?.blur?.();
  }
  function close(side) {
    if (!opened[side]) return;
    opened[side] = null; const pane = panelOf(side); pane.classList.remove("open"); pane.inert = true; $("#desk").classList.toggle("top-open", !!opened.top);
    $$(`.dock[data-edge="${side}"] [data-tool]`).forEach((b) => b.setAttribute("aria-pressed", "false"));
    if (side !== "top") approach(...mouse);
  }
  // The round buttons of a closed side stay off the screen, as in the app: they fly out for a pointer that comes to the
  // edge and go back as it turns away. An open tool keeps its own out. A finger has nothing to come near with: there they stay.
  const dockOf = (side) => $(`.desk > .dock[data-edge="${side}"]`), turning = {};
  let mouse = [-1e4, -1e4];
  const tuck = (side, ms) => { turning[side] ||= setTimeout(() => { turning[side] = 0; if (!opened[side] && !touch && !one()) dockOf(side).classList.add("away") }, ms) };
  const stay = (side) => { clearTimeout(turning[side]); turning[side] = 0; dockOf(side).classList.remove("away") };
  function approach(x, y) {
    mouse = [x, y]; const r = $("#desk").getBoundingClientRect(), k = parseFloat(document.documentElement.style.getPropertyValue("--k")) || 1;
    for (const side of ["left", "right"]) {
      const far = side === "left" ? x - r.left : r.right - x, out = !dockOf(side).classList.contains("away");
      // Out, they hold while the pointer is on them or 24 points past; away, only the edge itself brings them.
      if (opened[side] || (y > 48 && y < r.bottom && far < (out ? 10 * k + Math.max(40 * k, 36) + 24 : 28))) stay(side); else if (out) tuck(side, 120);
    }
  }
  // A browser window has no bezel to stop at: a pointer that runs out through its side has come to the edge too.
  document.documentElement.addEventListener("mouseleave", (e) => {
    for (const side of ["left", "right"]) if (!opened[side] && e.clientY > 48 && e.clientY < $("#desk").getBoundingClientRect().bottom && (side === "left" ? e.clientX <= 0 : e.clientX >= innerWidth - 1)) { stay(side); tuck(side, 1500) }
  });
  function fit(id, h) { if (SIDE[id] !== "top") return true; heights[id] = Math.min(Math.max(h, 120), 480); if (opened.top === id) panelOf("top").style.setProperty("--h", `${heights[id]}px`); return true }

  $$(".dock [data-tool]").forEach((b) => {
    b.addEventListener("click", () => { if (Date.now() - dropped < 250) return; opened[SIDE[b.dataset.tool]] === b.dataset.tool && SIDE[b.dataset.tool] !== "top" ? close(SIDE[b.dataset.tool]) : open(b.dataset.tool) });
    b.addEventListener("pointerenter", () => load(b.dataset.tool), { once: true });
  });
  // The top edge opens for a pointer at the top of the page, as in the app, and goes a moment after it leaves.
  let lastTop = "sound", leaving = 0;
  const top = (on) => { clearTimeout(leaving); leaving = 0; if (on) { if (!opened.top) open(lastTop) } else if (opened.top) { lastTop = opened.top; close("top") } };
  const nearTop = (x, y) => scrollY < innerHeight / 2 && y < 48;
  let resting = 0;
  addEventListener("pointermove", (e) => {
    if (e.pointerType !== "mouse" || dragging || e.buttons) return;
    const over = e.target.closest?.(".pane[data-edge=top], .grip");
    if (over) { clearTimeout(leaving); leaving = 0; if (!opened.top && !resting) resting = setTimeout(() => { resting = 0; top(true) }, 60) }
    else if (nearTop(e.clientX, e.clientY)) { clearTimeout(leaving); leaving = 0; if (!opened.top && !resting) resting = setTimeout(() => { resting = 0; top(true) }, 140) }
    else { clearTimeout(resting); resting = 0; if (opened.top && !leaving) leaving = setTimeout(() => top(false), 450) }
  });
  let gripBy = "";
  $(".grip").addEventListener("pointerdown", (e) => (gripBy = e.pointerType));
  $(".grip").addEventListener("click", () => { if (gripBy !== "mouse") top(!opened.top); gripBy = "" });
  addEventListener("keydown", (e) => { if (e.key === "Escape") escape() });
  function escape() { if ($(".look")) return $(".look").remove(); if ($(".popup")) return dismiss(null); if ($(".editor")) return closeEditor(); if (window.Ring?.escape()) return; top(false) }

  // ---------------------------------------------------------------- dragging
  // A press arms what it carries, as WebGizmoView does; four points later it is a drag. One pointer, one ghost, and
  // whatever is under it: a round button that springs open after half a second, an open tool, or the desktop.
  let armed = null, dragging = null, dropped = 0;
  function arm(a, id, win) {
    const paths = [...(a.files || []), a.image].filter(Boolean);
    if (paths.length || a.text) armed = { paths, text: paths.length ? null : a.text, id, win };
  }
  const toPage = (win, x, y) => {
    const f = win === window ? null : win.frameElement; if (!f) return [x, y];
    const r = f.getBoundingClientRect(); return [r.left + (x * r.width) / f.offsetWidth, r.top + (y * r.height) / f.offsetHeight];
  };
  function hands(win, id) {   // the pointer in one document, the page's own or a tool's
    const doc = win.document; let start = null, hold = 0;
    const at = (e) => toPage(win, e.clientX, e.clientY);
    win.addEventListener("pointerdown", (e) => {
      window.Ring?.pressed(e.target, id);
      if ($(".popup") && !e.target.closest?.(".popup")) dismiss(null);
      if (e.button) return; start = [e.clientX, e.clientY]; armed = null; clearTimeout(hold);
      if (e.pointerType === "mouse") return;
      const el = e.target;   // a finger holds first, so a swipe still scrolls
      hold = setTimeout(() => {
        const o = { bubbles: true, button: 0, clientX: e.clientX, clientY: e.clientY };
        el.dispatchEvent(new win.MouseEvent("mousedown", o));
        if (armed) { begin(...at(e)); navigator.vibrate?.(8) }
      }, 320);
    }, true);
    win.addEventListener("pointermove", (e) => {
      if (e.pointerType === "mouse") approach(...at(e));
      if (dragging) { if (!start) return; e.preventDefault(); return track_(...at(e), e.altKey) }
      if (win !== window && id !== "editor" && SIDE[id] !== "top" && opened.top && !leaving) leaving = setTimeout(() => top(false), 450);
      if (!start) return;
      const far = Math.hypot(e.clientX - start[0], e.clientY - start[1]);
      if (e.pointerType !== "mouse") { if (far > 8) { clearTimeout(hold); start = null } return }
      if (armed && far > 4) { e.preventDefault(); begin(...toPage(win, ...start)); track_(...at(e), e.altKey) }
    }, true);
    const up = (e) => { clearTimeout(hold); if (dragging && start) { finish(...at(e), e.type === "pointerup", e.altKey) } start = null; armed = null };
    win.addEventListener("pointerup", up, true); win.addEventListener("pointercancel", (e) => { if (e.pointerType === "mouse" || !dragging) up(e) }, true);
    win.addEventListener("touchmove", (e) => { if (!dragging) return; e.preventDefault(); const t = e.touches[0]; track_(...toPage(win, t.clientX, t.clientY)) }, { passive: false, capture: true });
    win.addEventListener("touchend", (e) => { if (!dragging) return; const t = e.changedTouches[0]; finish(...toPage(win, t.clientX, t.clientY), true) }, true);
    win.addEventListener("click", (e) => { if (Date.now() - dropped < 120) { e.preventDefault(); e.stopImmediatePropagation() } }, true);
    for (const t of ["dragstart", "selectstart"]) win.addEventListener(t, (e) => { if (armed || dragging) e.preventDefault() }, true);
    win.addEventListener("contextmenu", (e) => { [popup.x, popup.y] = at(e); if (win === window && e.target.closest?.(".icon")) { e.preventDefault(); fileMenu([e.target.closest(".icon").dataset.path]) } else if (touch) e.preventDefault() }, true);
    win.addEventListener("pointerdown", (e) => { [popup.x, popup.y] = at(e) }, true);
    if (win !== window) win.addEventListener("keydown", (e) => { if (e.key === "Escape") escape() });
    // Files from the visitor's own Finder.
    const real = (e) => [...(e.dataTransfer?.types || [])].includes("Files");
    win.addEventListener("dragover", (e) => { if (!real(e)) return; e.preventDefault(); if (!dragging) dragging = { paths: [], real: true, id: null }; clearTimeout(gone); track_(...at(e)) }, true);
    win.addEventListener("dragleave", (e) => { if (dragging?.real) { clearTimeout(gone); gone = setTimeout(() => { leave(); dragging = null; body(false) }, 160) } }, true);
    win.addEventListener("drop", async (e) => { if (!real(e)) return; e.preventDefault(); e.stopImmediatePropagation(); clearTimeout(gone); const [x, y] = at(e); if (!dragging) dragging = { real: true }; dragging.paths = await adopt(e.dataTransfer.files); finish(x, y, true) }, true);
  }
  let gone = 0;
  const body = (on) => { document.documentElement.classList.toggle("dragging", on); if (!on) document.documentElement.classList.remove("from-page"); for (const f of Object.values(frames)) f.contentDocument?.documentElement.style.setProperty("cursor", on ? "grabbing" : "") };
  function begin(x, y) {
    clearTimeout(leaving); clearTimeout(resting); leaving = resting = 0;   // the top edge stays as it is while something is carried
    dragging = { ...armed, from: [x, y] }; armed = null; body(true); document.documentElement.classList.toggle("from-page", dragging.win === window); getSelection()?.removeAllRanges(); dragging.win?.getSelection?.()?.removeAllRanges();
    const g = document.createElement("div"); g.className = "ghost";
    g.innerHTML = dragging.paths.length ? dragging.paths.slice(0, 3).map((p) => `<img src="${esc(picture(p))}" alt="">`).join("") + (dragging.paths.length > 1 ? `<b>${dragging.paths.length}</b>` : "")
      : `<span>${esc(dragging.text.trim().slice(0, 60))}</span>`;
    document.body.append(g); dragging.ghost = g; dragging.at = [x, y]; dragging.to = [x, y]; step();
    if (dragging.icon) dragging.icon.classList.add("lifted");
  }
  // The ghost follows on its own clock, a little behind the pointer, and leans into the move.
  function step() {
    const d = dragging; if (!d?.ghost) return;
    const k = calm ? 1 : 0.42, dx = d.to[0] - d.at[0]; d.at = [d.at[0] + dx * k, d.at[1] + (d.to[1] - d.at[1]) * k];
    d.ghost.style.transform = `translate3d(${d.at[0]}px, ${d.at[1]}px, 0) rotate(${calm ? 0 : Math.max(-7, Math.min(7, dx * 0.12))}deg)`;
    d.raf = requestAnimationFrame(step);
  }
  const inside = (r, x, y, m = 0) => x >= r.left - m && x <= r.right + m && y >= r.top - m && y <= r.bottom + m;
  function under(x, y) {
    const w = window.Ring?.at(x, y); if (w) { const r = w.frame.getBoundingClientRect(); return { frame: w.frame, id: `ring:${w.id}`, x: x - r.left, y: y - r.top } }
    for (const b of $$(".dock [data-tool]")) if (b.offsetParent && !b.closest(".away") && (SIDE[b.dataset.tool] !== "top" || opened.top) && inside(b.getBoundingClientRect(), x, y, 5)) return { button: b, id: b.dataset.tool };
    for (const side of ["top", "right", "left"]) if (opened[side]) { const f = frames[opened[side]], r = f.getBoundingClientRect(); if (inside(r, x, y)) return { frame: f, id: opened[side], x: ((x - r.left) * f.offsetWidth) / r.width, y: ((y - r.top) * f.offsetHeight) / r.height } }
    return inside($("#desk").getBoundingClientRect(), x, y) ? { desk: true } : {};
  }
  let over = {}, spring = 0;
  function leave() {
    clearTimeout(spring); over.button?.classList.remove("over");
    if (over.frame && over.sent) over.frame.contentWindow.gizmate?._emit("dragover", { x: null, y: null });
    over = {};
  }
  function track_(x, y, option) {
    dragging.to = [x, y]; if (dragging.real) approach(x, y);   // a file from Finder moves no pointer events
    if (y < 48 && scrollY < innerHeight / 2 && !opened.top) { if (!resting) resting = setTimeout(() => { resting = 0; if (dragging) top(true) }, 200) } else if (y >= 48) { clearTimeout(resting); resting = 0 }
    const u = under(x, y);
    if (u.button !== over.button || u.frame !== over.frame) {
      leave(); over = u;
      if (u.button) { u.button.classList.add("over"); load(u.id); spring = setTimeout(() => { u.button.animate?.([{ scale: 1.2 }, { scale: 1.36 }, { scale: 1.2 }], { duration: 260 }); open(u.id) }, 500) }
    }
    over.x = u.x; over.y = u.y;
    // Files only, and never back onto the tool they came from, as in the app.
    if (u.frame && (dragging.paths.length || dragging.real) && u.id !== dragging.id) { over.sent = true; u.frame.contentWindow.gizmate?._emit("dragover", { x: u.x, y: u.y }) }
    dragging.ghost?.classList.toggle("can", !!(u.button || (u.frame && u.id !== dragging.id && (dragging.text || u.frame.contentWindow.takesFiles)) || (u.desk && dragging.paths.length)));
  }
  async function finish(x, y, real, option) {
    const d = dragging, u = real ? under(x, y) : {}; leave(); dragging = null; dropped = Date.now(); body(false); cancelAnimationFrame(d.raf); clearTimeout(resting); resting = 0;
    let took = false;
    if (d.paths.length && u.id && u.id !== d.id) took = await hand(u, d.paths, option);
    else if (d.text && u.frame) took = write(u, d.text);
    else if (d.paths.length && u.desk) { took = true; settle(d, x, y, option) }
    d.icon?.classList.remove("lifted");
    if (d.ghost) {
      const [gx, gy] = d.at, end = took ? [d.to[0], d.to[1]] : d.from;
      d.ghost.animate([{ transform: `translate3d(${gx}px, ${gy}px, 0)`, opacity: 1 }, { transform: `translate3d(${end[0]}px, ${end[1]}px, 0) scale(${took ? 0.4 : 0.9})`, opacity: 0 }],
        { duration: calm ? 1 : took ? 200 : 380, easing: "cubic-bezier(0.3, 0.8, 0.3, 1)", fill: "forwards" }).finished.then(() => d.ghost.remove());
    }
    if (took) document.dispatchEvent(new CustomEvent("live:drop", { detail: { to: u.id || "desk" } }));
  }
  async function hand(u, paths, option = false) {
    if (u.button) { open(u.id); await ready(u.id); if (u.id === "inbox") { tell("inbox", "dragover", { x: 1, y: 1 }); await wait(260); tell("inbox", "dragover", { x: null, y: null }) } }
    const w = (u.frame || frames[u.id]).contentWindow; if (!w.takesFiles) return false;   // back to where it came from
    w.gizmate._emit("drop", { paths, x: u.x ?? 0, y: u.y ?? 0, option: !!option }); return true;
  }
  const ready = async (id) => { for (let i = 0; i < 100 && !frames[id]?.classList.contains("ready"); i++) await wait(30) };
  function write(u, text) {   // text goes into the field under it, or to a page that takes text itself
    const w = u.frame.contentWindow, doc = w.document, el = doc.elementFromPoint(u.x, u.y);
    if (u.id === "shelf") { w.gizmate._emit("message", { data: { text } }); return true }
    const field = el?.closest("textarea, input[type=search], input:not([type]), [contenteditable]") || doc.querySelector(".composer textarea, #field, #editor");
    if (!field || field.closest("[hidden]")) return false;
    field.focus(); caret = field;
    if (!doc.execCommand("insertText", false, text)) { field.setRangeText?.(text); field.dispatchEvent(new w.Event("input", { bubbles: true })) }
    return true;
  }

  // ---------------------------------------------------------------- the desktop
  const spots = new Map();   // path → [x, y] as fractions of the desk
  const COLUMN = innerWidth < 960 ? [[0.36, 0.945], [0.62, 0.945], [0.14, 0.945], [0.86, 0.945]] : [[0.44, 0.79], [0.56, 0.79], [0.38, 0.79], [0.62, 0.79], [0.5, 0.79], [0.44, 0.9], [0.56, 0.9]];
  function settle(d, x, y, option) {
    const r = $("#desk").getBoundingClientRect();
    place(d.paths, DESK, { copy: option }).forEach((p, i) => spots.set(p, [(x - r.left) / r.width + i * 0.03, (y - r.top) / r.height + i * 0.03]));
    drawDesk();
  }
  function drawDesk() {
    const layer = $(".icons"), list = [...files.values()].filter((f) => dirOf(f.path) === DESK);
    const had = new Map($$(".icon", layer).map((n) => [n.dataset.path, n]));
    for (const f of list) {
      if (!spots.has(f.path)) { const used = [...spots.entries()].filter(([p]) => files.has(p)).map(([, s]) => s); spots.set(f.path, COLUMN.find((c) => !used.some((s) => Math.hypot(s[0] - c[0], s[1] - c[1]) < 0.07)) || [0.35 + Math.random() * 0.3, 0.72 + Math.random() * 0.15]) }
      let n = had.get(f.path); had.delete(f.path);
      if (!n) {
        n = document.createElement("div"); n.className = "icon"; n.dataset.path = f.path; n.tabIndex = 0; n.setAttribute("role", "button"); n.setAttribute("aria-label", `${nameOf(f.path)}, open`);
        n.innerHTML = `<img src="${esc(picture(f.path))}" alt="" draggable="false"><span>${esc(nameOf(f.path))}</span>`;
        n.addEventListener("mousedown", () => { $$(".icon.sel").forEach((o) => o.classList.remove("sel")); n.classList.add("sel"); armed = { paths: [n.dataset.path], id: null, win: window, icon: n } });
        n.addEventListener("dblclick", () => look([n.dataset.path])); n.addEventListener("keydown", (e) => { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); look([n.dataset.path]) } });
        layer.append(n);
      }
      const [x, y] = spots.get(f.path); n.style.left = `${Math.min(0.97, Math.max(0.03, x)) * 100}%`; n.style.top = `${Math.min(0.95, Math.max(0.09, y)) * 100}%`;
    }
    had.forEach((n) => n.remove());
  }

  // ---------------------------------------------------------------- small windows: words, menus, Quick Look, the editor
  let toasting = 0;
  function toast(text, { held } = {}) {
    clearTimeout(toasting); const t = $(".hud"); if (!text) { t.classList.remove("on"); return true }
    t.textContent = text; t.classList.add("on"); if (!held) toasting = setTimeout(() => t.classList.remove("on"), 1900); return true;
  }
  let answer = null;
  const dismiss = (v) => { $(".popup")?.remove(); const f = answer; answer = null; f?.(v) };
  function popup(items) {
    dismiss(null); const m = document.createElement("div"); m.className = "popup"; m.setAttribute("role", "menu");
    m.innerHTML = items.flatMap((i) => i.items ? [{ title: i.title, head: true }, ...i.items] : [i]).map((i) => i.separator ? "<hr>" : `<button role="menuitem" ${i.enabled === false || i.head ? "disabled" : ""} data-id="${esc(i.id ?? "")}">${i.symbol ? `<i style="--sf:url(${abs(`${BASE}sf/${i.symbol}.png`)})"></i>` : "<i></i>"}${esc(i.title || "")}${i.checked ? "<em></em>" : ""}</button>`).join("");
    document.body.append(m);
    m.style.left = `${Math.max(8, Math.min(popup.x || 100, innerWidth - m.offsetWidth - 8))}px`; m.style.top = `${Math.max(8, Math.min(popup.y || 100, innerHeight - m.offsetHeight - 8))}px`;
    m.addEventListener("click", (e) => { const b = e.target.closest("button"); if (b && !b.disabled) dismiss(b.dataset.id) });
    m.querySelector("button:not(:disabled)")?.focus({ preventScroll: true });
    return new Promise((r) => (answer = r));
  }
  async function fileMenu(paths) {
    const p = await popup([{ title: "Quick Look", id: "look", symbol: "eye" }, { title: "Copy", id: "copy", symbol: "doc.on.doc" }, { separator: true }, { title: "Move to Trash", id: "trash", symbol: "trash" }]);
    if (p === "look") look(paths); if (p === "copy") { copied({ file: paths }); toast("Copied") } if (p === "trash") paths.forEach(drop);
    return p;
  }
  async function confirmBox(a) { return (await popup([{ title: a.title, head: true }, { title: a.button || "OK", id: "yes" }, { title: "Cancel", id: "no" }])) === "yes" }
  function pick() {
    return new Promise((r) => { const i = document.createElement("input"); i.type = "file"; i.multiple = true; i.onchange = async () => r(await adopt(i.files, "/private/tmp")); i.oncancel = () => r([]); i.click() });
  }
  function look(paths, index = 0) {
    $(".look")?.remove(); const list = paths.filter((p) => seen.has(p)); if (!list.length) return true; let i = Math.min(index, list.length - 1);
    const w = document.createElement("div"); w.className = "look"; w.tabIndex = -1; w.setAttribute("role", "dialog");
    const draw = () => { w.setAttribute("aria-label", nameOf(list[i])); w.innerHTML = `<div class="glass"><header><button aria-label="Close"></button>${esc(nameOf(list[i]))}</header><img src="${esc(picture(list[i]))}" alt="${esc(nameOf(list[i]))}"></div>` };
    draw(); document.body.append(w); w.focus({ preventScroll: true });
    w.addEventListener("click", (e) => { if (!e.target.closest(".glass") || e.target.closest("header button")) w.remove() });
    w.addEventListener("keydown", (e) => { const by = { ArrowRight: 1, ArrowLeft: -1 }[e.key]; if (by) { i = (i + by + list.length) % list.length; draw() } if (e.key === " " || e.key === "Escape") { e.preventDefault(); e.stopPropagation(); w.remove() } });
    return true;
  }
  function openEditor(a) {
    closeEditor(); const w = document.createElement("div"); w.className = "editor glass"; const f = document.createElement("iframe"); f.title = "Screenshot editor"; f.src = BASE + a.page; w.append(f); frames.editor = f;
    const width = Math.min(innerWidth - 24, Math.max(720, Math.min(a.frame?.width || 900, 980)), innerWidth - 24), height = Math.min(innerHeight - 90, a.frame?.height || 600);
    Object.assign(w.style, { width: `${width}px`, height: `${height}px`, left: `${(innerWidth - width) / 2}px`, top: `${(innerHeight - height) / 2 + 10}px` }); document.body.append(w); f.addEventListener("load", () => f.contentWindow.focus());
  }
  function closeEditor() { $(".editor")?.remove(); delete frames.editor }
  const moveEditor = () => carry($(".editor"), frames.editor?.contentWindow);
  function carry(w, win) {   // a window follows the pointer that pressed it, in the page or in the window's own document
    if (!w) return true; let last = null;
    const move = (e) => { const p = [e.screenX, e.screenY]; if (last) { w.style.left = `${w.offsetLeft + p[0] - last[0]}px`; w.style.top = `${Math.max(48, w.offsetTop + p[1] - last[1])}px` } last = p };
    const end = () => { win.removeEventListener("pointermove", move); win.removeEventListener("pointerup", end) };
    win.addEventListener("pointermove", move); win.addEventListener("pointerup", end); return true;
  }

  // ---------------------------------------------------------------- start
  hands(window, null);
  function scale() { const r = document.documentElement; r.style.setProperty("--k", String(one() ? Math.min((innerWidth - 108) / 360, (innerHeight * 0.5) / 514, 1).toFixed(3) : Math.max(0.6, Math.min(1.25, innerWidth / 1440, (innerHeight - 150) / 600)).toFixed(3))) }
  scale(); addEventListener("resize", () => { scale(); approach(...mouse); if (one()) ["left", "right"].forEach(stay) });
  // The page comes first; the tools start once it is painted, the rest while nobody waits.
  addEventListener("load", () => {
    drawDesk(); open(one() ? "inbox" : "drive-drop", { quiet: true }); if (!one()) open("inbox", { quiet: true });
    const rest = Object.keys(SIDE).filter((id) => !frames[id] && SIDE[id] !== "top" || id === "sound"), idle = window.requestIdleCallback || ((f) => setTimeout(f, 200));
    const next = () => { const id = rest.shift(); if (id) { load(id); setTimeout(() => idle(next), 250) } }; setTimeout(() => idle(next), 1200);
  });
  return { join, open, close, files, put, stream, toast, wait, esc, LOOK, abs, blobOf, seen, carry, tags: () => notes.tags };
})();
