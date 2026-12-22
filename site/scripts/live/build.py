"""Builds site/live/: the real edge and ring tools, running in a web page on sample data.

Each page is the shipped gizmo's own index.html with the app's own bridge and kit; `assets/live.js` answers
`window.gizmate` in the browser instead of the app, and `assets/ring.js` what only a tool on the ring asks for. What a service would answer (Telegram, Drive, treg) is
patched in here, and nothing else about a tool changes, so a tool changed in the app is changed here by a rebuild.

The bridge comes from the app. Dump it with a TEMPORARY test (never commit it) that writes
    WebGizmoAssets.bridgeScript(gizmo: WebGizmo.load(id: "inbox", folder:), mode: .live, storage: [:], option: nil)
to a file, then:  python3 build.py <bridge.js>
Run it in a clean checkout (`git archive HEAD`): it takes the tools as they are on disk, another session's half-done edits too.
"""
import base64, glob, json, os, re, shutil, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__)); SITE = os.path.abspath(HERE + '/../..'); REPO = os.path.dirname(SITE)
SRC = REPO + '/Sources/Gizmate/WebGizmos'; OUT = SITE + '/live'
SIDES = {'left': ['clipboard', 'screenshots', 'folder-hub', 'drive-drop', 'telegram-saved'], 'right': ['inbox', 'note', 'ask', 'generate'],
         'top': ['sound', 'now-playing', 'task-manager', 'system-monitor', 'displays', 'network', 'shelf', 'scratchpad', 'homebrew']}
APPS = {'Music': '/System/Applications/Music.app', 'Safari': '/Applications/Safari.app', 'FaceTime': '/System/Applications/FaceTime.app',
        'Podcasts': '/System/Applications/Podcasts.app', 'Xcode': '/Applications/Xcode.app', 'Photos': '/System/Applications/Photos.app',
        'Mail': '/System/Applications/Mail.app', 'Notes': '/System/Applications/Notes.app', 'Finder': '/System/Library/CoreServices/Finder.app',
        'Folder': '/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/GenericFolderIcon.icns', 'Document': '/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/GenericDocumentIcon.icns'}
DRIVE, TELEGRAM = '/Users/alex/Gizmos/drive-drop/.gizmate/data/cache', '/Users/alex/Gizmos/telegram-saved/.gizmate/data'
SHOTS = '/Users/alex/Desktop/Screenshots'

# The ring as it ships: layout.json's slots, and a folder's own tools without "*" (every tool nobody placed).
manifest = lambda i: json.load(open(f'{SRC}/{i}/gizmo.json'))
def tool(i):
    m = manifest(i); place = m['place'] if isinstance(m['place'], list) else [m['place']]
    return {'id': i, 'name': m['name'], 'icon': m['icon'], 'size': m.get('size', [360, 480]), 'hidden': m.get('window') is False, 'press': place != ['ring'], 'options': m.get('options', [])}
RING = [{'id': 'folder', 'name': s['folder'], 'icon': s['icon'], 'items': [tool(i) for i in s['items'] if i != '*']} if isinstance(s, dict) else tool(s) for s in json.load(open(f'{SRC}/layout.json'))['ring']]
ON_RING = [t['id'] for s in RING for t in s.get('items', [s])]

pages = {i: open(f'{SRC}/{i}/index.html').read() for i in dict.fromkeys([i for s in SIDES.values() for i in s] + ON_RING)}
pages['editor'] = open(f'{SRC}/screenshots/editor.html').read()
def patch(name, *subs):
    for a, b in subs:
        assert pages[name].count(a) == 1, (name, pages[name].count(a), a[:70]); pages[name] = pages[name].replace(a, b)
def until(name, start, end, new):
    s = pages[name]; i = s.index(start); j = s.index(end, i); pages[name] = s[:i] + new + s[j:]

until('inbox', "(async () => {\n  draw();\n  try { ready.telegram", "</script>", r"""
// The sample conversations: what each service would answer.
const T = (m) => Date.now() - m * 60000;
const PEOPLE = {
  telegram: [{ id: 1, name: 'Mia Torres', count: 1, time: T(2), text: 'Can you send me the poster?' },
             { id: 3, name: 'Leo Park', count: 2, time: T(14), text: 'Coffee at ten tomorrow?' },
             { id: 2, name: 'Weekend riders', group: true, count: 3, time: T(26), text: 'Leo: Saturday at nine?' }],
  imessage: [{ id: 'm1', name: 'Dad', count: 1, time: T(11), text: 'Did you see the photos?' }, { id: 'm2', name: 'Nora Lind', count: 1, time: T(41), text: 'Landed! Taxi in ten minutes' }],
  slack: [{ id: 's1', name: '#launch', group: true, count: 4, time: T(7), text: 'Priya: the page is ready to look at' }],
  gmail: [{ id: 'g1', name: 'Anna Weber', subject: 'Invoice for December', count: 1, time: T(34), text: 'Could you confirm the address?' }],
  instagram: [{ id: 'i1', name: 'studio.north', count: 2, time: T(48), text: 'Love the new poster!' }],
};
const TALK = {
  1: [[0, 'Morning! The client call is at three.', 18], [1, 'I will be there.', 15], [0, 'Can you send me the poster?', 2]],
  2: [[0, 'Leo: Saturday at nine?', 26]], 3: [[0, 'The print shop opens at eight.', 15], [0, 'Coffee at ten tomorrow?', 14]],
  m1: [[0, 'Did you see the photos?', 11]], m2: [[0, 'Landed! Taxi in ten minutes', 41]], s1: [[0, 'The page is ready to look at', 7, 'Priya']],
  g1: [[0, 'Hi, I am sending the December invoice today. Could you confirm the billing address is still 12 Maple Street?\n\nThanks,\nAnna', 34, 'Anna Weber']],
  i1: [[0, 'Love the new poster!', 49], [0, 'Who made it?', 48]],
};
const talk = {}, wait = (ms) => new Promise((r) => setTimeout(r, ms));
const line = ([mine, text, m, who], i) => ({ id: `t${i}-${m}`, mine: !!mine, text, time: T(m), who: who || '', files: [] });
for (const s of Object.keys(READ)) {
  const list = (PEOPLE[s] || []).map((r) => ({ src: s, muted: false, ...r }));
  READ[s] = async () => ({ next: null, rows: list });
  THREAD[s] = async (c) => { await wait(140); return talk[c.id] ||= TALK[c.id].map(line) };
  OLDER[s] = async () => [];
  SEND[s] = async (to, text, files = []) => {
    const words = [text, files.length ? files[0].split('/').pop() : ''].find(Boolean);
    if (s === 'telegram') {
      const m = { id: `n${Date.now()}`, mine: true, text, time: Date.now(), files: files.map((p) => localFile(p)), pending: true };
      (talk[to.id] ||= []).push(m); if (open === to && messages !== talk[to.id]) messages.push(m);
      draw(); await wait(600); m.pending = false;
    } else if (files.length) {   // as withLinks does it: these services get a link, never the file
      gizmate.toast('Sharing the file as a link…', { held: true }); await wait(1100); gizmate.toast(null);
      const m = messages.at(-1); m.files = []; m.text = [text, 'https://drive.google.com/file/d/1sAmPLe/view'].filter(Boolean).join('\n');
    } else await wait(600);
    Object.assign(to, { text: `You: ${words}`, time: Date.now(), count: 0 });
    if (files.length && !to.thanked) {
      to.thanked = true;
      setTimeout(() => { const m = { id: `r${Date.now()}`, mine: false, text: 'Got it, thank you!', time: Date.now(), who: '', files: [] };
        (talk[to.id] ||= []).push(m); if (open === to && messages !== talk[to.id]) messages.push(m); to.text = m.text; draw() }, 1500);
    }
  };
  ready[s] = !!PEOPLE[s];
}
// A file brought here with no conversation open goes to whoever asked for one.
gizmate.on('dragover', ({ x }) => { if (x !== null && !open) openRow(rows.telegram[0]) });
draw(); read();
""")
patch('drive-drop', ("const text = (r) => (r?.content", """const DRIVE = [['Brand guide.pdf','application/pdf',2411724],['Kyoto trip.jpg','image/webp',3204110],['Moodboard.png','image/webp',1840233]]
  .map(([name, mimeType, size], i) => ({ id: `s${i}`, name, mimeType, size, path: `${CACHE}/${name}`, modifiedTime: `2026-12-20T0${i}:00:00Z`, webViewLink: '' }));
const text = (r) => (r?.content"""),
 ("async function drive(method, endpoint, query, body) {", """async function drive(method, endpoint, query, body) {
  await new Promise((r) => setTimeout(r, 160));
  if (method === 'POST') return { id: crypto.randomUUID(), name: body?.name, mimeType: FOLDER, webViewLink: '' };
  const q = query?.q || '', named = q.match(/name contains '([^']*)'/)?.[1]?.toLowerCase(), inside = /'f1' in parents/.test(q);
  const shown = inside ? [] : DRIVE.filter((f) => (!named || f.name.toLowerCase().includes(named)) && (!/contains 'image/.test(q) || f.mimeType.startsWith('image/'))
    && (!/contains 'video/.test(q) || f.mimeType.startsWith('video/')) && (!/contains 'pdf/.test(q) || !/^(image|video)/.test(f.mimeType)));
  return { files: [...(named || inside ? [] : [{ id: 'f1', name: 'Clients', mimeType: FOLDER, webViewLink: '' }]), ...shown] };"""),
 ("const fetchable = (f) =>", "const fetchable = (f) => false &&"),
 ("    files = fresh.files; folders = fresh.folders;", "    files = fresh.files; folders = fresh.folders; for (const f of files) if (f.path) local[f.id] = f.path;"),
 ("const previewOf = (f) =>", "const previewOf = (f) => f.path ? gizmate.thumbnail(f.path, 176) :"),
 ("await gizmate.share.link(u.path, { anyone, folder: u.into })", """await (async () => {
      await new Promise((r) => setTimeout(r, 1000));
      const st = await gizmate.fs.stat(u.path), [path] = await gizmate.fs.put([u.path], CACHE, { copy: true });
      DRIVE.unshift({ id: `u${Date.now()}`, name: path.split('/').pop(), mimeType: st.mime || 'application/octet-stream', size: st.size, path, modifiedTime: new Date().toISOString(), webViewLink: '' });
      return { url: 'https://drive.google.com/file/d/1sAmPLe/view' };
    })()"""))
patch('telegram-saved', ("const tg = (type, fields = {}) => gizmate.telegram.send({ '@type': type, ...fields });", """const KEPT = `${gizmate.folder}/.gizmate/data`, now = () => Math.floor(Date.now() / 1000);
let nextId = 100;
const docOf = (path, bytes, date, mime) => { const id = nextId++, name = path.split('/').pop();
  return { id, chat_id: 1, date, topic_id: null, content: { '@type': 'messageDocument', document: { file_name: name, mime_type: mime,
    document: { id, size: bytes, local: { is_downloading_completed: true, path } } } } } };
const textOf = (text, date) => ({ id: nextId++, chat_id: 1, date, content: { '@type': 'messageText', text: { text } } });
const saved = [textOf('Ideas for the spring poster', now() - 3600), docOf(`${KEPT}/Hills.jpg`, 940233, now() - 7200, 'image/webp'), textOf('https://www.alltrails.com/ridge-loop', now() - 90000), docOf(`${KEPT}/Invoice 1042.pdf`, 184233, now() - 95000, 'application/pdf')];
const tg = async (type, f = {}) => {
  if (type === 'getMe') return { id: 1 };
  if (type === 'getChatHistory') return { messages: f.from_message_id ? [] : saved.slice() };
  if (type === 'searchChatMessages') return { messages: f.from_message_id ? [] : saved.filter((m) => JSON.stringify(m.content).toLowerCase().includes(f.query.toLowerCase())), next_from_message_id: 0 };
  if (type === 'deleteMessages') { for (const id of f.message_ids) { const i = saved.findIndex((m) => m.id === id); if (i >= 0) saved.splice(i, 1) } return {} }
  if (type === 'sendMessage') {
    const from = f.input_message_content.document.document.path, st = await gizmate.fs.stat(from), [path] = await gizmate.fs.put([from], KEPT, { copy: true });
    await new Promise((r) => setTimeout(r, 200));
    const m = docOf(path, st.size, now(), st.mime || ''); m.sending_state = { '@type': 'messageSendingStatePending' }; saved.unshift(m);
    setTimeout(() => { delete m.sending_state; transfers.delete(m.content.document.document.id); draw(); fetchLocal(m.content.document.document).then(() => { armDrag(); foot() }) }, 800);
    return m;
  }
  return {};
};"""), ("onAuth(await gizmate.telegram.start())", "ready()"))
patch('generate', ("async function treg(tool, args) {", """const ROW = { endpoint_id: 'replicate.image-gen.gpt-image-2', name: 'openai/gpt-image-2', job: 'image-gen.gpt-image-2.generate', no_key_needed: true, usd_per_call: 0.012,
  call_template: JSON.stringify({ endpoint_id: 'replicate.image-gen.gpt-image-2', params: { input: { prompt: 'x', quality: 'high', aspect_ratio: '1:1', number_of_images: 1 } } }) };
let turn = 0;
async function treg(tool, args) {
  if (tool === 'catalog_search') return { results: kind === 'image' ? [ROW] : [] };
  if (tool === 'catalog_get') return { endpoint: { input: { body: { input: { properties: { quality: { enum: ['low', 'medium', 'high'] }, aspect_ratio: { enum: ['1:1', '3:2', '16:9', '9:16'] }, number_of_images: { min: 1, max: 4 } } } } },
    cost: { table: [['low', 0.012], ['medium', 0.047], ['high', 0.128]].map(([q, value]) => ({ when: { 'body.input.quality': q }, value, times: 'body.input.number_of_images' })), fallback: { value: 0.513 } } } };
  await sleep(2600);
  gizmate.toast('A live demo: this is a sample picture');
  const pick = /corgi|dog|poster|skate/i.test(items[0]?.prompt || '') ? 'Party corgi' : ['Bubbles', 'Moodboard', 'Artwork', 'Party corgi'][turn++ % 4];
  return { body: { data: { mimeType: 'image/png', data: await gizmate.fs.read(`${DATA}/${pick}.png`, { encoding: 'base64' }) } } };
}
async function realTreg(tool, args) {"""), ("  if (!(await gizmate.mcp.servers()).includes('treg')) throw NO_KEY;\n", ""))
# A visitor's own address is nobody's business here: a sample one (RFC 5737), and no call to the service that knows it.
patch('network', ("await fetch('https://ipinfo.io/json', { cache: 'no-store' })", "new Response(JSON.stringify({ ip: '203.0.113.24', city: 'Sample City', country: 'KR', org: 'AS64500 Sample Broadband' }))"),
      ("await fetch('https://api.ipify.org?format=json', { cache: 'no-store' })", "new Response('{}')"))
until('screenshots', "async function folders() {", "const reload =", "async function folders() { return ['%s', '%s/none'] }\n" % (SHOTS, SHOTS))

# ---------------------------------------------------------------- the bridge, once for every page
b = open(sys.argv[1]).read()
b, n = re.subn(r'window\.gizmate = \{\s*\.\.\.\{.*?\},\n', 'window.gizmate = {\n    ...window.__LIVE__.gizmo,\n', b, count=1, flags=re.S); assert n
def once(a, c):
    global b; assert b.count(a) == 1, (b.count(a), a); b = b.replace(a, c)
once('const data = {};', 'const data = window.__LIVE__.storage;')
once("`sf://${name}?size=${size}&weight=${weight}&color=${encodeURIComponent(color)}`", "`sf/${name}.png`")
once("`thumb://${String(path).split('/').map(encodeURIComponent).join('/')}?size=${size}`", "window.__LIVE__.thumb(String(path))")
once("'file://' + String(path).split('/').map(encodeURIComponent).join('/')", "window.__LIVE__.file(String(path))")
b = re.sub(r'--accent: #[0-9A-Fa-f]{6}', '--accent: #0A84FF', b)
tmp = tempfile.mkdtemp(); mac = tmp + '/macimage'; subprocess.run(['swiftc', '-O', HERE + '/macimage.swift', '-o', mac], check=True)
def inline(m):   # a background is drawn at its own size, so the picture sits in an SVG of that many points
    name, q = m.group(1), dict(x.split('=') for x in m.group(2).split('&')); f = tmp + '/s.png'
    subprocess.run([mac, 'sf', name, q['size'], q['weight'], f], check=True)
    from PIL import Image
    w, h = Image.open(f).size; rgb = tuple(int(q['color'][3:][i:i + 2], 16) for i in (0, 2, 4))
    im = Image.open(f).convert('RGBA'); solid = Image.new('RGBA', im.size, rgb + (255,)); solid.putalpha(im.split()[3]); solid.save(f)
    data = base64.b64encode(open(f, 'rb').read()).decode()
    svg = f"<svg xmlns='http://www.w3.org/2000/svg' width='{w/2}' height='{h/2}'><image width='{w/2}' height='{h/2}' href='data:image/png;base64,{data}'/></svg>"
    return 'data:image/svg+xml;base64,' + base64.b64encode(svg.encode()).decode()
b = b.replace('sf:\\/\\/', 'sf://').replace('thumb:\\/\\/', 'thumb://')   # the kit's CSS sits in a JSON string
b = re.sub(r'sf://([a-z0-9.]+)\?(size=[^"\\)]+)', inline, b); assert 'sf://' not in b and 'thumb://' not in b

shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT + '/sf'); os.makedirs(OUT + '/files'); os.makedirs(OUT + '/icons')
open(OUT + '/kit.js', 'w').write(b)
open(OUT + '/ring.js', 'w').write('window.RING = ' + json.dumps(RING, ensure_ascii=False) + ';\n')
for i, html in pages.items():
    open(f'{OUT}/{i}.html', 'w').write(f'<!doctype html><html lang="en"><meta charset="utf-8"><meta name="robots" content="noindex"><title>{i}</title><script>parent.Live.join(window, "{i}")</script><script src="kit.js"></script><body>\n' + html)

# ---------------------------------------------------------------- symbols, icons and sample files
words = set(re.findall(r'[a-z0-9]+(?:\.[a-z0-9]+)*', ' '.join(pages.values()) + b + open(SITE + '/assets/live.js').read() + open(SITE + '/assets/ring.js').read() + open(SITE + '/index.html').read()))
for i in os.listdir(SRC):
    if os.path.exists(f'{SRC}/{i}/gizmo.json'): words |= {manifest(i)['icon'], *(o['icon'] for o in manifest(i).get('options', []) if 'icon' in o)}
subprocess.run([mac, 'sfall', OUT + '/sf'], input='\n'.join(sorted(words)), text=True, check=True)
from PIL import Image
for name, path in APPS.items():
    subprocess.run([mac, 'icon', path, '64', tmp + '/i.png'], check=True); Image.open(tmp + '/i.png').save(f'{OUT}/icons/{name}.webp', quality=90)
for f in glob.glob(HERE + '/samples/*.webp'): shutil.copy(f, OUT + '/files/')
print(len(os.listdir(OUT + '/sf')), 'symbols;', sum(os.path.getsize(os.path.join(d, f)) for d, _, fs in os.walk(OUT) for f in fs) // 1024, 'KB')
