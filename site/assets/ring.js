// The ring, as in the app: select words below the first screen and it opens at the pointer. Its tools are the app's own
// pages (live/, listed in live/ring.js) in windows of their own; what only they ask Gizmate for is answered here.
window.Ring = (() => {
  const { put, stream, toast, wait, esc, LOOK, abs, blobOf, seen, tags, carry } = Live;
  const calm = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const BAR = 36, sf = (n) => `live/sf/${n}.png`;
  const make = (html) => { const t = document.createElement("template"); t.innerHTML = html.trim(); return t.content.firstChild };
  const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));

  // ---------------------------------------------------------------- what a model would say about this page
  // No model runs here, so each text of the page has its answers written down: explained, and rewritten.
  const TEXTS = [
    [/^Free and open source/, "You can use it without paying, and anyone can read how it is built. It needs a Mac with macOS 14 or newer. The names and chats here are made up, and your own files never leave this page.", "Free, open source, and ready for any Mac on macOS 14 or later. Everything you see here is sample data, and your files stay with you."],
    [/^Get the highlights/, "Below are short films. Each one shows one thing the tools can do.", "See the best parts."],
    [/^One picture, five tools/, "One photo goes on a trip: copied, saved, put in the cloud, sent to one friend, then shared with another as a link. Nobody opened five apps to do it.", "Copy a picture once, then drop it into your files, Drive, Telegram and Instagram."],
    [/^From a screenshot to the chat/, "Take a picture of your screen, smudge the secret bits, and drag it to a friend (like sliding a note across the table).", "Snap it, blur the private part, drop it in the chat."],
    [/^Make a picture, send it/, "Say what you want to see and a picture gets made. Hold it over your messages and the chat opens to take it.", "Say what you want, then drop the picture straight into a chat."],
    [/^Everything you copied/, "Usually a Mac remembers only the last thing you copied. This remembers all of it, and one click puts any of it back.", "Every copy is kept. Click one to paste it, or drag it anywhere."],
    [/^A file to a link/, "Drop a file on the cloud and you get a web address for it. Send the address, and people can open the file.", "Drop a file on Cloud and its Drive link is already copied."],
    [/^Every message in one list/, "All your chat apps in one place (like one mailbox for the whole street), and it suggests what to answer.", "Telegram, Slack and Gmail in one list, with replies ready to send."],
    [/^Like a tool, but not quite/, "If a tool is almost right, tell your AI helper what to change. Each tool is a small web page, so the helper can open it and fix it.", "Almost the tool you want? Say what to change, and your agent rewrites it."],
    [/^Ask in plain words/, "You talk to the helper the way you would talk to a friend. It already has the instructions for building tools.", "Just say it. Your agent already sits in the tools' folder with the guide open."],
    [/^It checks its work/, "After each change the tool starts again, and the helper gets a photo and a diary of what happened. So it can see its own mistakes.", "Every save reloads the tool and hands the agent a log and a picture."],
    [/^It stays yours/, "If you changed a tool, an update will not erase your version.", "Updates never overwrite a tool you changed."],
    [/^There from the first launch/, "You do not have to set these up. They are there when you open the app.", "Ready the first time you open it."],
    [/^\d+ tools wait/, "Most of the tools work right away. You do not need to sign up, pay, or have an AI for them.", "27 tools are in place from the start, and 17 need no AI, account or key."],
    [/^Explain\./, "Mark some words and it tells you what they mean, simply. That is what you are reading right now.", "Select any text and read it in plain words, in your language."],
    [/^Sound\./, "Make the music quiet and the call loud, both at once.", "Give every app its own volume."],
    [/^Screenshots\./, "Draw on a picture of your screen, hide the secret parts, and drag it where you need it.", "Draw on them, hide what is private, drop them anywhere."],
    [/^Task Manager\./, "See everything your Mac is busy with, and stop one thing with a click.", "See every app and process live, and quit any of them in its row."],
    [/^Reply\./, "Somebody wrote to you? It suggests an answer, and you decide whether to send it.", "Select a message and get a reply to send."],
    [/^Now Playing\./, "Shows the song that is on, with buttons to pause it or skip it.", "See the cover, then play, pause or skip."],
    [/^Color Picker\./, "Point at any color and get its exact name in code (HEX looks like #FF9500).", "Take any color on the screen as HEX, RGB or HSL."],
    [/^System Monitor\./, "Tells you if your Mac is hot, tired or full, and warns you.", "Watch heat, fans, battery and memory, and hear when something is wrong."],
    [/^Displays\./, "Make each screen brighter or darker from one place.", "Set the brightness of every screen you own."],
    [/^Scan QR\./, "Those square black and white codes: draw a box around one and your Mac reads it, no phone needed.", "Drag over any QR code to read it."],
    [/^Inbox\./, "All your messages from different apps wait in one place, and it suggests what to answer.", "See every unread message in one place, with a reply ready."],
    [/^Clipboard\./, "Your Mac forgets what you copied before. This one remembers, so you can use it again.", "Everything you copy is kept. Click to paste, or drag it out."],
    [/^Cloud\./, "Put a file in and you get a web address to send to anyone.", "Drop a file and its Drive link is ready to paste."],
    [/^Generate\./, "Describe a picture, a video or a song in words, and it gets made.", "Say it in a sentence and get a picture, video, music or speech."],
    [/^Live\./, "Somebody speaks another language, and you read it in yours while they talk.", "Read what you hear, in your own language, as it is said."],
    [/^Note\./, "Mark some words, press once, and they are saved in the right pile.", "Keep any selection in one press, under its tag."],
    [/^Folder hub\./, "Your favorite folders live on the side of the screen, like drawers.", "Open your folders from the edge and move files in or out."],
    [/^Ask\./, "You ask about what you see, and it can draw a circle around the answer.", "Ask about your screen and get the answer shown on it."],
    [/^Network\./, "Shows your computer's address on the internet and how fast things move.", "See your addresses and live traffic, and test your speed."],
    [/^Saved Messages\./, "Throw a file or a thought into your own Telegram chat and find it later.", "Send anything to your own Telegram and find it by kind."],
    [/^Shelf\./, "A small table to put things on while your hands are busy.", "Put files and text down here, then pick them up in another window."],
    [/^Screenshot\./, "You take a picture of the screen and a tiny copy waits next to your mouse.", "A thumbnail at the pointer, ready to edit, copy, save or pin."],
    [/^Homebrew\./, "Homebrew installs programs. This shows which ones you have and which need a newer version.", "See your packages and update the old ones in one press."],
    [/^Scratchpad\./, "A quick piece of paper that is always there.", "Tabs of Markdown notes, there when you need them."],
    [/^A ring under your pointer/, "A small circle of buttons shows up right where your mouse is.", "The tools come to your pointer."],
    [/^Select any words/, "Mark a few words with the mouse and a circle of buttons appears next to them. You just did it.", "Highlight anything here and the ring opens where you are."],
    [/^On your Mac it works/, "It is not only for this page. It works in mail, chats, the browser and everywhere else, and folders on the ring hold even more tools.", "It works on any selection, in any app, and folders make room for more."],
    [/^The hard parts of macOS/, "Some things are tricky to build on a Mac. Gizmate already built them, so your tool can just use them.", "We did the difficult Mac parts."],
    [/^What you selected/, "A tool can read the words you marked, change them, and put them back in the same spot.", "Read the selection in any app and paste the result right back."],
    [/^The screen\./, "A tool can take a picture of the screen, draw on it, and read the words in it.", "Capture it, draw on it, and read its text without leaving the Mac."],
    [/^Your models/, "You choose which AI answers: one you already pay for, or a free one on your own Mac.", "Use the plan you have, an API key, or Ollama."],
    [/^Your voice/, "Talk and it writes. Somebody talks in another language, and you read it in yours.", "Dictate, keep notes, and read live subtitles in your language."],
    [/^Files and Finder/, "Tools can peek inside files, take them when you drag them in, and hand them back.", "Preview files, drag them in and out, and act on Finder's selection."],
    [/^The system\./, "Tools can move windows, change the volume, check the battery and more.", "Reach windows, apps, sound, displays, sensors and power."],
    [/^Other services/, "Tools can talk to other websites for you. The secret key stays locked away, and the tool never sees it.", "Connect any MCP server once, with a key no tool can read."],
    [/^An agent of its own/, "A tool can hand a big job to your AI helper, which works on it alone and comes back with the result.", "Give a tool your Claude Code or Codex for the open-ended work."],
    [/^What should it make first/, "Think of a small helper you wish you had. Write it down and it gets built.", "What would you build first?"],
    [/^Copies your request/, "The button copies what you wrote and downloads the app. Then paste it into the app's chat.", "One click copies your request and downloads Gizmate, so just paste it into Home."],
    [/^To change tools/, "Using the tools is free. To change them you need an AI helper of your own, and a few tools need you to sign in somewhere.", "Changing tools takes your own Claude Code or Codex, and a few tools need a sign-in."],
  ];
  const REPLIES = ["Love this! I'll try it on my Mac tonight and tell you how it goes.", "Sounds great, thank you for sending it over. Does it work with the apps I already use?", "Nice! Can you send me the link?"];
  const known = new Map(), own = (el) => (el.querySelector(":scope > strong:first-child") ? [...el.childNodes].slice(1) : [...el.childNodes]);
  for (const el of $$("main h2, main p, footer p")) {
    if (el.closest("#desk")) continue;
    const t = TEXTS.find(([re]) => re.test(el.textContent.replace(/\s+/g, " ").trim()));
    if (t) known.set(el, { explain: t[1], other: t[2] });
  }
  const touched = (range) => [...known.keys()].filter((el) => range.intersectsNode(el));
  const DEMO = "This page has no model, so it can't do that one. In Gizmate your own model answers here, in the same window.";

  // ---------------------------------------------------------------- the windows
  const open = [];   // the tools open now, the last one in front
  const of = (frame) => open.find((r) => r.frame === frame);
  const tell = (id, event, data) => open.filter((r) => r.id === id).forEach((r) => r.emit(event, data));
  let samples = [], z = 54;

  function run(tool, { option = null, words = "", range = null, x = innerWidth / 2, y = innerHeight / 2 } = {}) {
    const there = open.find((r) => r.id === tool.id);
    if (there && tool.id === "live") return there.front();
    loose(); there?.close();
    if (!["window-layout", "live"].includes(tool.id)) samples.slice().forEach((s) => s.close());
    const live = tool.id === "live", bar = live ? 0 : BAR;
    const el = make(`<div class="tool glass" role="dialog" aria-label="${esc(tool.name)}">${live ? "" : `<header><button type="button" data-close aria-label="Close" title="Close"><img src="${sf("xmark")}" alt=""></button><b>${esc(tool.name)}</b><span></span><button type="button" data-pin aria-pressed="false" aria-label="Pin" title="Pin: keep open when you click elsewhere"><img src="${sf("pin")}" alt=""></button></header>`}</div>`);
    const frame = document.createElement("iframe"), ends = [];
    const r = { id: tool.id, el, frame, option, press: tool.press, pinned: live, closed: false,
      emit: (event, data) => frame.contentWindow?.gizmate?._emit(event, data),
      front: () => { el.style.zIndex = ++z; return r },
      ready: () => { if (tool.press) setTimeout(() => r.emit("press", { selection: words, option }), 60) },
      show: () => { if (r.closed || el.classList.contains("on")) return; el.classList.add("on"); settle(); r.front(); frame.contentWindow?.focus() },
      close: () => { if (r.closed) return; r.closed = true; ends.forEach((f) => f()); open.splice(open.indexOf(r), 1); el.classList.add("off"); el.classList.remove("on"); setTimeout(() => el.remove(), calm ? 0 : 160) } };
    const pin = (on) => { r.pinned = on; const b = $("[data-pin]", el); if (b) { b.setAttribute("aria-pressed", String(on)); b.firstChild.src = sf(on ? "pin.fill" : "pin") } };
    let w = 0, h = 0, corner = false;
    const settle = () => {   // under the words, and always whole on the screen
      const left = corner ? innerWidth - w - 20 : el.style.left ? el.offsetLeft : x - w / 2, top = corner ? innerHeight - h - bar - 20 : el.style.top ? el.offsetTop : y + 20;
      el.style.left = `${clamp(left, 8, Math.max(8, innerWidth - w - 8))}px`; el.style.top = `${clamp(top, 52, Math.max(52, innerHeight - h - bar - 12))}px`;
    };
    const size = (a, b) => { w = Math.min(a || w, innerWidth - 16); h = Math.min(b || h, innerHeight - bar - 64); el.style.width = `${w}px`; el.style.height = `${h + bar}px`; if (el.classList.contains("on")) settle() };

    const picture = async (rect) => {   // a page cannot photograph the screen, so the area is cut out of a sample picture
      const img = await loaded("assets/og.png"), full = !rect, k = full ? 1 : Math.min(img.naturalWidth / innerWidth, img.naturalHeight / innerHeight);
      const c = document.createElement("canvas"); c.width = full ? img.naturalWidth : Math.max(1, rect.width * k); c.height = full ? img.naturalHeight : Math.max(1, rect.height * k);
      c.getContext("2d").drawImage(img, full ? 0 : rect.x * k, full ? 0 : rect.y * k, c.width, c.height, 0, 0, c.width, c.height);
      const blob = await new Promise((f) => c.toBlob(f, "image/png")), path = `/private/tmp/ring-${Date.now()}.png`;
      put(path, { url: URL.createObjectURL(blob), size: blob.size, mime: "image/png", picture: true });
      return { path };
    };
    let scanned = [];
    r.calls = {
      selection: () => words, bar: (a) => { items(a.items); return true }, close: () => { r.close(); return true }, hide: () => { r.close(); return true },
      show: (a) => { if (a.at === "bottomRight") corner = true; if (a.pinned) pin(true); r.show(); return true },
      resize: (a) => { size(a.width, a.height); return true }, dragWindow: () => { corner = false; return carry(el, frame.contentWindow) },
      context: () => ({ language: { id: "en", name: "English" }, draftLanguage: { id: "en", name: "English" }, style: { directive: "" }, glossary: "", notes: "", aboutYou: "" }),
      llm: (a, id, win) => stream(a, win, answer(a)),
      paste: (a) => replace(a.text),
      screenshot: async (a) => {
        if (tool.id === "ask") return { path: "/Users/alex/Desktop/Screenshots/Screenshot 2026-12-21 at 16.40.52.png" };
        const codes = tool.id === "qr-from-screen" && sample("codes");
        if (codes) await wait(260);
        const rect = a.mode === "screen" ? null : await area(codes ? "Drag over the codes" : "Drag over an area");
        if (a.mode !== "screen" && !rect) return null;
        if (codes) { scanned = $$("[data-qr]", codes.el).filter((q) => { const b = q.getBoundingClientRect(); return b.left < rect.x + rect.width && b.right > rect.x && b.top < rect.y + rect.height && b.bottom > rect.y }).map((q) => ({ payload: q.dataset.qr, symbology: "QR" })); return { path: "codes" } }
        document.body.append(make('<div class="flash"></div>')); setTimeout(() => $(".flash")?.remove(), 500);
        toast("A live demo: this is a sample picture");
        return picture(rect);
      },
      "pick.barcodes": () => scanned,
      "pick.color": pickColor,
      "windows.front": async () => { const there = samples.find((s) => s.kind === "picture"), s = there || sample("picture"); if (!there) await wait(520); return { id: 1, screen: 0, ...box(s.el) } },
      "windows.screens": () => [{ id: 1, main: true, visible: SCREEN() }],
      "windows.snap": (a) => { samples.find((s) => s.kind === "picture")?.snap(a.layout); return true },
      dictate: () => dictate(ends),
      ...(live ? subtitles(r, ends) : {}),
    };
    const answer = (a) => {
      if (tool.id === "ask") return !/(^|\n)User question:/.test(a.prompt) && a.images?.length ? LOOK : "This is a live demo, so I can't see your screen.\n\nIn Gizmate the camera sends a **screenshot** with your question, and the answer can circle things right on your screen.";
      if (live) return /^Summarize/.test(a.system) ? "A short talk about a new spring poster.\n\n- It shows a corgi on a skateboard at sunset\n- It goes to print on Friday\n- It is on the wall on Monday" : DEMO;
      if (/^Original text:/.test(a.prompt)) return DEMO;
      const blocks = range ? touched(range) : [];
      if (tool.id === "reply") return REPLIES[words.length % REPLIES.length];
      if (tool.id === "rewrite") return blocks.length === 1 ? known.get(blocks[0]).other : "";
      return blocks.slice(0, 4).map((b) => known.get(b).explain).join("\n\n") || DEMO;
    };
    const replace = (text) => {
      if (!range?.startContainer.isConnected) { toast("Select the words again"); return true }
      const blocks = touched(range), el = blocks.length === 1 && tool.id === "rewrite" ? blocks[0] : null, lead = el && own(el).length !== el.childNodes.length ? " " : "";
      if (el) { const parts = own(el); known.get(el).other = parts.map((n) => n.textContent).join("").replace(/\s+/g, " ").trim(); range.setStartBefore(parts[0]); range.setEndAfter(parts.at(-1)) }
      else if (blocks.length > 1) { toast("Select words in one paragraph"); return true }
      range.deleteContents();
      const span = document.createElement("span"); span.className = "pasted"; span.textContent = lead + text; range.insertNode(span); getSelection().selectAllChildren(span);
      return true;
    };
    const items = (list) => { const s = $("header span", el); if (!s) return; s.innerHTML = list.map((i, n) => `<button type="button" data-n="${n}" aria-label="${esc(i.title)}" title="${esc(i.title)}"><img src="${sf(i.symbol)}" alt=""></button>`).join("") };
    el.addEventListener("click", (e) => { const b = e.target.closest("button"); if (!b) return; if ("close" in b.dataset) r.close(); else if ("pin" in b.dataset) pin(!r.pinned); else r.emit("bar", { index: Number(b.dataset.n) }) });
    $("header", el)?.addEventListener("pointerdown", (e) => { r.front(); if (!e.target.closest("button")) { e.preventDefault(); carry(el, window) } });
    if (tool.id === "rewrite" && range) {
      const blocks = touched(range);
      if (blocks.length > 1) { toast("Select words in one paragraph"); return null }
      blocks.forEach((b) => { b.classList.add("writing"); ends.push(() => b.classList.remove("writing")) });
      if (!blocks.length) { toast("Try it on a sentence of this page"); return null }
    }
    size(tool.size[0], tool.size[1]); frame.title = tool.name; frame.allow = "clipboard-write"; frame.src = `live/${tool.id}.html`;
    open.push(r); el.append(frame); document.body.append(el);
    if (!tool.hidden && !live) r.show();
    return r;
  }
  const loose = () => open.filter((r) => !r.pinned).forEach((r) => r.close());
  const loaded = (src) => new Promise((f, no) => { const i = new Image(); i.onload = () => f(i); i.onerror = no; i.src = src });
  const box = (el) => { const b = el.getBoundingClientRect(); return { x: b.left, y: b.top, width: b.width, height: b.height } };
  const SCREEN = () => ({ x: 0, y: 44, width: innerWidth, height: innerHeight - 44 });

  // Something for a tool to work on: a window to snap, a page of codes, a text to speak into.
  const KINDS = {
    picture: ["Moodboard.png", () => '<img src="live/files/Moodboard.webp" alt="Sample picture">', 440, 320],
    codes: ["Studio wall", () => `<figure><img data-qr="WIFI:S:Studio North;T:WPA;P:sample-1234;;" src="live/files/QR%20Wi-Fi.webp" alt="QR code"><figcaption>Guest Wi-Fi</figcaption></figure><figure><img data-qr="https://gizmate.app" src="live/files/QR%20site.webp" alt="QR code"><figcaption>Our tools</figcaption></figure>`, 420, 270],
    text: ["Untitled", () => '<div class="page" contenteditable="true" role="textbox" aria-label="Sample text" spellcheck="false"></div>', 440, 240],
  };
  function sample(kind) {
    samples.find((s) => s.kind === kind)?.close();
    const [title, body, w, h] = KINDS[kind], el = make(`<div class="sample ${kind}" role="dialog" aria-label="${title}"><header><button type="button" aria-label="Close"></button><b>${title}</b></header><div>${body()}</div></div>`);
    const width = Math.min(w, innerWidth - 32), s = { kind, el, ends: [], before: null,
      close: () => { if (!samples.includes(s)) return; samples = samples.filter((x) => x !== s); s.ends.forEach((f) => f()); el.classList.add("off"); setTimeout(() => el.remove(), calm ? 0 : 160) },
      snap: (to) => {
        const v = SCREEN(), g = 8, third = v.width / 3, at = { left: [0, v.width / 2], right: [v.width / 2, v.width / 2], maximize: [0, v.width], "left-third": [0, third], "center-third": [third, third], "right-third": [2 * third, third] }[to];
        const now = box(el); el.classList.add("snapping"); setTimeout(() => el.classList.remove("snapping"), 500);
        if (at) { s.before ||= now; set(el, { x: at[0], y: v.y, width: at[1], height: v.height }) } else if (s.before) { set(el, s.before); s.before = null }
      } };
    set(el, { x: (innerWidth - width) / 2, y: Math.max(56, (innerHeight - h) / 2 - 40), width, height: h });
    $("header button", el).onclick = s.close; $("header", el).addEventListener("pointerdown", (e) => { if (!e.target.closest("button")) { e.preventDefault(); carry(el, window) } });
    document.body.append(el); samples.push(s); return s;
  }
  const set = (el, b) => Object.assign(el.style, { left: `${b.x}px`, top: `${b.y}px`, width: `${b.width}px`, height: `${b.height}px` });

  // A crosshair over everything: drag an area, or take one point.
  let cancel = null;
  function shade(hint, point) {
    cancel?.();
    return new Promise((done) => {
      const el = make('<div class="shade"><i></i></div>'), mark = el.firstChild; let from = null;
      const end = (v) => { cancel = null; el.remove(); toast(null); done(v) };
      cancel = () => end(null);
      const rect = (e) => ({ x: Math.min(from[0], e.clientX), y: Math.min(from[1], e.clientY), width: Math.abs(e.clientX - from[0]), height: Math.abs(e.clientY - from[1]) });
      el.addEventListener("pointerdown", (e) => { e.preventDefault(); from = [e.clientX, e.clientY]; el.setPointerCapture(e.pointerId) });
      el.addEventListener("pointermove", (e) => { if (point || !from) return; el.classList.add("drawing"); set(mark, rect(e)) });
      el.addEventListener("pointerup", (e) => { if (!from) return; if (point) return end([e.clientX, e.clientY]); const b = rect(e); end(b.width > 8 && b.height > 8 ? b : null) });
      el.addEventListener("pointercancel", () => end(null));
      document.body.append(el); toast(hint, { held: true });
    });
  }
  const area = (hint) => shade(hint, false);

  // macOS's own eyedropper where the browser has it (Chrome); anywhere else the color is read from the page.
  async function pickColor() {
    if (window.EyeDropper) try { const { sRGBHex } = await new EyeDropper().open(); return color(sRGBHex) } catch (e) { if (e.name === "AbortError") return null }
    const at = await shade("Click a color", true); if (!at) return null;
    let doc = document, [x, y] = at, el = doc.elementFromPoint(x, y);
    if (el?.tagName === "IFRAME" && el.contentDocument) { const b = el.getBoundingClientRect(); x = ((x - b.left) * el.offsetWidth) / b.width; y = ((y - b.top) * el.offsetHeight) / b.height; el = el.contentDocument.elementFromPoint(x, y) || el }
    if (/^(IMG|VIDEO)$/.test(el?.tagName)) {   // object-fit: cover or contain, centred
      const b = el.getBoundingClientRect(), W = el.naturalWidth || el.videoWidth, H = el.naturalHeight || el.videoHeight;
      if (W && H) { const k = (getComputedStyle(el).objectFit === "cover" ? Math.max : Math.min)(b.width / W, b.height / H), c = document.createElement("canvas"); c.width = c.height = 1;
        const g = c.getContext("2d"); g.drawImage(el, -((x - b.left - (b.width - W * k) / 2) / k), -((y - b.top - (b.height - H * k) / 2) / k)); const [r, gr, bl, a] = g.getImageData(0, 0, 1, 1).data; if (a) return { r, g: gr, b: bl, alpha: 1 } }
    }
    for (let n = el; n; n = n.parentElement) {
      const s = getComputedStyle(n), c = color(s.backgroundColor); if (c?.alpha) return { ...c, alpha: 1 };
      const g = s.backgroundImage.match(/rgba?\([^)]+\)/); if (g) return { ...color(g[0]), alpha: 1 };
    }
    return { r: 0, g: 0, b: 0, alpha: 1 };
  }
  function color(s) {
    if (s[0] === "#") { const n = parseInt(s.slice(1, 7), 16); return { r: n >> 16, g: (n >> 8) & 255, b: n & 255, alpha: 1 } }
    const v = s.match(/[\d.]+/g)?.map(Number); return v && { r: v[0], g: v[1], b: v[2], alpha: v[3] ?? 1 };
  }

  // Dictate types where the caret is; here nobody listens, and a sample is spoken into a sample text.
  function dictate(ends) {
    toast("A live demo: your microphone stays off");
    return new Promise((done) => {
      const s = sample("text"), page = $(".page", s.el), pill = make('<button type="button" class="rec glass" aria-label="Stop dictation"><i></i><span>00:00</span></button>'), t0 = Date.now();
      let on = true; const clock = setInterval(() => { pill.lastChild.textContent = `00:${String(Math.min(59, Math.floor((Date.now() - t0) / 1000))).padStart(2, "0")}` }, 500);
      const stop = () => { if (!on) return; on = false; clearInterval(clock); pill.remove(); done({ text: page.textContent }) };
      pill.onclick = stop; s.ends.push(stop); ends.push(stop); document.body.append(pill); page.focus({ preventScroll: true });
      (async () => {
        for (const phrase of ["Hi Mia, the poster is ready.", " I'll bring two prints to the studio on Friday,", " and we can choose the red together."]) {
          await wait(900); for (const word of phrase.split(/(?<=\s)/)) { if (!on) return; page.append(word); await wait(70) }
        }
        await wait(900); stop();
      })();
    });
  }

  // Live: somebody speaks Spanish, and the window reads it in English.
  function subtitles(r, ends) {
    const SAID = [["Buenos días a todos, gracias por venir.", "Good morning everyone, thank you for coming."], ["Hoy les mostramos el nuevo cartel de primavera.", "Today we are showing you the new spring poster."],
      ["Es un corgi en patineta, con el atardecer detrás.", "It is a corgi on a skateboard, with the sunset behind."], ["Lo imprimimos el viernes.", "We print it on Friday."], ["El lunes ya estará en la pared.", "By Monday it will be on the wall."], ["¿Alguna pregunta?", "Any questions?"]];
    const s = { status: "stopped", rows: [], seconds: 0, source: "microphone", translation: "", language: { id: "en", name: "English" } }; let at = 0, timer = 0, began = 0;
    const send = (f) => { Object.assign(s, f); r.emit("live", structuredClone(s)) }, secs = () => Math.round((Date.now() - began) / 1000);
    const next = () => {
      const [src, tr] = SAID[at++]; send({ seconds: secs(), rows: [...s.rows, { source: src }] });
      timer = setTimeout(() => { send({ rows: [...s.rows, { translation: tr }], translation: `${s.translation} ${tr}`.trim() }); if (at < SAID.length) timer = setTimeout(next, 1500) }, 900);
    };
    const halt = () => clearTimeout(timer); ends.push(halt);
    return {
      "live.start": (a) => { toast("A live demo: nothing is recorded"); at = 0; began = Date.now(); send({ status: "connecting", rows: [], seconds: 0, translation: "", source: a.source || "microphone" }); timer = setTimeout(() => { send({ status: "listening" }); timer = setTimeout(next, 900) }, 700); return true },
      "live.pause": () => { halt(); s.seconds = secs(); send({ status: "paused" }); return true }, "live.resume": () => { began = Date.now() - s.seconds * 1000; send({ status: "listening" }); if (at < SAID.length) timer = setTimeout(next, 700); return true },
      "live.stop": () => { halt(); send({ status: "stopped" }); return true }, "live.setSource": (a) => { send({ source: a.source ?? a }); return true },
    };
  }

  // ---------------------------------------------------------------- the ring
  // The app's own numbers (RadialMenuLayoutPolicy): slots by their place in layout.json, three orbits, 46 pt buttons as
  // far apart on each. Pointing at a folder fans it out; pointing at a tool with choices fans those out beyond it.
  const SLOT = [90, 180, 45, 135, 225, 270, 0, 315], ORBIT = [78, 152, 226], CHORD = 2 * 78 * Math.sin(Math.PI / 8);
  const ring = $("#ring"), fans = []; let sel = null, resting = 0, hint = 0, hinted = false, by = "mouse", home = [0, 0];
  const kids = (t) => t.items || (t.id === "note" ? tags().map((g) => ({ label: g.name, icon: g.symbol })) : t.options || []);
  function button(t, layer, deg, i, parent) {
    const name = t.name || t.label, b = make(`<button type="button" aria-label="${esc(name)}" style="--a:${deg}deg;--r:${ORBIT[layer]}px;--i:${i}"><img src="${sf(t.icon)}" alt=""></button>`);
    Object.assign(b, { tool: t, layer, deg, from: parent }); if (kids(t).length) b.setAttribute("aria-expanded", "false");
    b.addEventListener("pointerenter", (e) => { if (e.pointerType !== "touch") point(b) });
    b.addEventListener("pointerleave", () => name_(null));
    b.addEventListener("focus", () => { if (b.matches(":focus-visible")) point(b) });
    b.addEventListener("click", (e) => {
      const has = kids(t).length, is = fans[layer]?.parent === b;
      if (t.items || (has && by === "touch" && !is)) { if (!is) fan(b); if (e.detail === 0) fans[layer].buttons[0].focus(); return }
      const tool = t.id ? t : b.from.tool, s = sel; shut();
      run(tool, { option: t.id ? null : t.label, words: s?.words, range: s?.range, x: home[0] - scrollX, y: home[1] - scrollY });
    });
    return b;
  }
  function point(b) {
    clearTimeout(resting); clearTimeout(hint); name_(b);
    const there = fans[b.layer]; if (there?.parent === b) return;
    if (kids(b.tool).length) { if (there) resting = setTimeout(() => fan(b), 120); else fan(b) }
    else if (there) resting = setTimeout(() => fold(b.layer), 300);   // the pointer may only be crossing on its way out
  }
  function fan(b) {
    fold(b.layer); const list = kids(b.tool), layer = b.layer + 1, step = (2 * Math.asin(CHORD / (2 * ORBIT[layer])) * 180) / Math.PI;
    const buttons = list.map((t, i) => button(t, layer, b.deg + ((list.length - 1) / 2 - i) * step, i, b));
    buttons.forEach((n) => n.classList.add("in")); b.after(...buttons); b.setAttribute("aria-expanded", "true"); fans[b.layer] = { parent: b, buttons };
    if (b.matches(":hover")) name_(null);
    ring.offsetWidth; buttons.forEach((n) => n.classList.remove("in"));
  }
  function fold(from) {
    for (const f of fans.splice(from)) { if (!f) continue; f.parent.setAttribute("aria-expanded", "false"); f.buttons.forEach((n) => { n.classList.add("in"); n.inert = true; setTimeout(() => n.remove(), 200) }) }
  }
  const tip = make('<span class="tip" aria-hidden="true"></span>');
  function name_(b) {   // the name stands outside its button, on the side the button is on
    const show = b && fans[b.layer]?.parent !== b && !(b.tool.items); tip.classList.toggle("on", !!show); if (!show) return;
    const a = (b.deg * Math.PI) / 180, r = ORBIT[b.layer] + 33, x = Math.sin(a), y = -Math.cos(a);
    tip.textContent = b.tool.name || b.tool.label; tip.style.transform = `translate(${x * r}px, ${y * r}px) translate(${(x - 1) * 50}%, ${(y - 1) * 50}%)`;
  }
  const centre = make(`<button type="button" class="x" aria-label="Close" title="Close"><img src="${sf("xmark")}" alt=""></button>`);
  centre.addEventListener("click", () => shut()); centre.addEventListener("pointerenter", () => { clearTimeout(resting); if (fans.length) resting = setTimeout(() => fold(0), 300) });
  ring.append(centre, ...RING.map((t, i) => button(t, 0, SLOT[i], i)), tip); ring.classList.add("shut");
  ring.addEventListener("mousedown", (e) => e.preventDefault());   // the words stay selected
  ring.addEventListener("pointerdown", (e) => (by = e.pointerType));

  function shut() { clearTimeout(resting); clearTimeout(hint); if (ring.hidden || ring.classList.contains("shut")) return false; fold(0); name_(null); ring.classList.add("shut"); setTimeout(() => { if (ring.classList.contains("shut")) ring.hidden = true }, 200); return true }
  function summon(x, y) {   // whole on the screen with its folder open, choices included on the left, where there is no scrolling to them
    home = [scrollX + clamp(x, Math.min(257, innerWidth - 109), innerWidth - 109), scrollY + clamp(y, 200, Math.max(200, innerHeight - 132))];
    ring.style.left = `${home[0]}px`; ring.style.top = `${home[1]}px`; ring.hidden = false; ring.offsetWidth; ring.classList.remove("shut");
    // Once a visit the folder opens by itself: nobody looks for a second layer they have not seen.
    if (!hinted) hint = setTimeout(() => { hinted = true; if (!fans.length) fan($$("button", ring).find((b) => b.tool?.items)) }, 800);
  }
  const OURS = "#ring, .tool, .sample, .shade, .rec, .popup, .look, .editor, .hud";
  document.addEventListener("pointerup", (e) => {
    if (e.target.closest?.(`${OURS}, #desk`)) return;
    setTimeout(() => {
      const s = getSelection(), words = s.isCollapsed ? "" : s.toString().trim();
      if (!words || document.activeElement?.id === "ask") return shut();
      const range = s.getRangeAt(0).cloneRange(), r = range.getBoundingClientRect(), mouse = e.pointerType === "mouse"; sel = { words, range }; fold(0);
      summon(mouse ? e.clientX : r.left + r.width / 2, mouse ? e.clientY : r.bottom + 120);
    }, 10);
  });

  return {
    of, tell, run,
    at: (x, y) => open.filter((r) => r.el.classList.contains("on")).sort((a, b) => b.el.style.zIndex - a.el.style.zIndex).find((r) => { const b = r.el.getBoundingClientRect(); return x >= b.left && x <= b.right && y >= b.top && y <= b.bottom }),
    // A press outside puts away what is not pinned, as in the app.
    pressed: (target, id) => { if (String(id).startsWith("ring:") || id === "editor" || target.closest?.(OURS)) return; loose() },
    escape: () => { if (cancel) { cancel(); return true } if (shut()) return true; const r = open.at(-1) || samples.at(-1); r?.close(); return !!r },
  };
})();
