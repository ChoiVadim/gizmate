"""Pictures of the tools for the landing's gallery: site/assets/cards/<id>.webp, from the live pages.

    CHROME=<chrome> python3 cards.py [id ...]       after build.py, when a tool or the kit changed
    CHROME=<chrome> python3 cards.py --posters      the two panels the page shows until its tools have loaded

Every picture is a 360 pt window (WIDE: wider) at 2x on nothing, cut at the end of its content or of a whole row, so the card
draws the glass and its corners (24 of its width in points, as in the app: --of in index.html). Needs playwright and Pillow.
"""
import functools, http.server, io, os, sys, threading
from PIL import Image
from playwright.sync_api import sync_playwright
SITE = os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + '/../..'); OUT = SITE + '/assets/cards'; MAX = 372
WIDE = {'sound': 440}
class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), functools.partial(Quiet, directory=SITE)); threading.Thread(target=server.serve_forever, daemon=True).start()

EDGE = ['inbox', 'clipboard', 'drive-drop', 'sound', 'screenshots', 'generate', 'note', 'task-manager', 'folder-hub', 'now-playing', 'telegram-saved', 'system-monitor', 'network', 'shelf', 'ask', 'homebrew', 'displays', 'scratchpad']
RING = ['explain', 'reply', 'screenshot', 'live', 'color-picker', 'qr-from-screen']
# Where a tall page is cut: the last thing that is shown whole, by selector (its last match that fits).
ROWS = {'inbox': '.row', 'clipboard': '.item', 'drive-drop': '.cell', 'sound': '.module', 'screenshots': '.shot', 'note': '.note', 'task-manager': '.row', 'folder-hub': '.cell', 'telegram-saved': '.row, .item, [data-id]',
        'system-monitor': '.module, .card', 'network': '.module', 'shelf': '.row, .zone', 'homebrew': '.row', 'displays': '.module'}
FULL = {'generate': 412, 'ask': 330, 'scratchpad': 300, 'live': 318, 'now-playing': 150, 'sound': 456}
SAY = {'explain': 'Blue light bounces around in the air much more than red light does. That is why the sky looks blue: the blue comes at you from everywhere.',
       'reply': 'Sure, sending it over now. Pro is $12 and Team is $29, both per month. Talk at three!'}

BARE = """html, body, .desk { background: none !important; } body > *:not(main):not(.tool), main > *:not(.desk), .desk > *:not(.shot-me), .poster { display: none !important; }
.shot-me { position: fixed !important; inset: 0 auto auto 0 !important; margin: 0 !important; transform: none !important; animation: none !important; transition: none !important; background: none !important; box-shadow: none !important; backdrop-filter: none !important; border-radius: 0 !important; z-index: 99; }
.shot-me iframe { background: none !important; border-radius: 0 !important; left: 0 !important; width: 100% !important; } .desk { overflow: visible !important; isolation: auto; } .shot-me .dock { display: none !important; }"""
CUT = """([sel, max, bar]) => { const f = [...document.querySelectorAll('.shot-me iframe')].find((f) => f.matches('.on') || f.closest('.tool')), d = f.contentDocument;
  if (sel) { const ends = [...d.querySelectorAll(sel)].map((e) => e.getBoundingClientRect()).filter((r) => r.height && r.bottom + 12 + bar <= max).map((r) => r.bottom); if (ends.length) { const end = Math.max(...ends); for (const e of d.querySelectorAll(sel)) if (e.getBoundingClientRect().bottom > end + 1) e.style.visibility = 'hidden'; return Math.ceil(end + 12 + bar) } }
  const all = [...d.body.querySelectorAll('*')].map((e) => e.getBoundingClientRect()).filter((r) => r.height && r.width).map((r) => r.bottom); return Math.min(max, Math.ceil(Math.max(...all) + 12 + bar)) }"""

def save(g, id, bar=0):
    W = WIDE.get(id, 360)
    if POSTERS:
        g.evaluate("() => Object.assign(document.querySelector('.shot-me').style, { width: '360px', height: '514px' })"); g.wait_for_timeout(500)
        return g.screenshot(omit_background=True, clip={'x': 0, 'y': 0, 'width': 360, 'height': 514}, path=f'{SITE}/assets/gizmos/{id}.png')
    size = lambda h: g.evaluate("([w, h]) => { const e = document.querySelector('.shot-me'); e.style.width = w + 'px'; e.style.height = h + 'px' }", [W, h])
    size(FULL.get(id, 900)); g.wait_for_timeout(450)
    h = FULL.get(id) or g.evaluate(CUT, [ROWS.get(id), MAX, bar]); size(h); g.wait_for_timeout(350)
    Image.open(io.BytesIO(g.screenshot(omit_background=True, clip={'x': 0, 'y': 0, 'width': W, 'height': h}))).save(f'{OUT}/{id}.webp', quality=88, method=6)
    print(id, h, os.path.getsize(f'{OUT}/{id}.webp') // 1024, 'KB', flush=True)

MORE = {'folder-hub': """() => { const D = '/Users/alex/Downloads/'; for (const [n, t] of [['Party corgi.png', 9], ['Moodboard.png', 8]]) Live.put(D + n, { url: `live/files/${n.slice(0, -4)}.webp`, size: 1.2e6, mime: 'image/png', picture: true, created: Date.now() - t * 6e4 }) }""",
        'screenshots': """() => ['one-picture', 'inbox'].forEach((n, i) => Live.put(`/Users/alex/Desktop/Screenshots/Screenshot ${i}.png`, { url: `assets/films/${n}.jpg`, size: 1e6, mime: 'image/png', picture: true, created: Date.now() - i * 3e6 }))"""}
def edge(g, id):
    if id in MORE: g.evaluate(MORE[id])
    g.evaluate("id => Live.open(id)", id); g.wait_for_timeout(1500)
    if id == 'drive-drop' and not POSTERS:
        g.frame_locator('#live-drive-drop').locator('body').evaluate("e => e.ownerDocument.defaultView.gizmate._emit('drop', { paths: ['/Users/alex/Desktop/Party corgi.png', '/Users/alex/Downloads/Hills.jpg'], x: 0, y: 0 })"); g.wait_for_timeout(4200)
    g.add_style_tag(content=BARE)
    g.evaluate("id => document.getElementById('live-' + id).closest('.pane').classList.add('shot-me')", id); save(g, id)

def ring(g, id):
    g.evaluate("""id => { const c = ['#34C759', '#0A84FF', '#5E5CE6', '#FF375F', '#FFD60A', '#FF9F0A'], rgb = (s) => ({ r: parseInt(s.slice(1, 3), 16), g: parseInt(s.slice(3, 5), 16), b: parseInt(s.slice(5), 16), alpha: 1 });
      const r = Ring.run(RING.flatMap((t) => t.items || [t]).find((t) => t.id === id), { words: 'sample', option: id === 'screenshot' ? 'Screen' : null }); if (id === 'color-picker') r.calls['pick.color'] = () => rgb(c.shift()) }""", id); g.wait_for_timeout(900)
    if id == 'qr-from-screen':
        g.mouse.move(480, 300); g.mouse.down(); g.mouse.move(980, 620, steps=5); g.mouse.up(); g.wait_for_timeout(1200)
    if id == 'color-picker':
        f = g.frame_locator('.tool iframe')
        for _ in range(5): f.locator('#pick').click(); g.wait_for_timeout(250)
    if id == 'live': g.wait_for_timeout(5600)
    if id in SAY: g.wait_for_timeout(1600); g.frame_locator('.tool iframe').locator('.g-body').evaluate("(e, t) => e.textContent = t", SAY[id])
    g.add_style_tag(content=BARE); g.evaluate("document.querySelector('.tool').classList.add('shot-me')"); save(g, id, 0 if id == 'live' else 36)

os.makedirs(OUT, exist_ok=True); POSTERS = '--posters' in sys.argv; want = ['drive-drop', 'inbox'] if POSTERS else sys.argv[1:] or EDGE + RING
with sync_playwright() as p:
    b = p.chromium.launch(executable_path=os.environ.get('CHROME')); c = b.new_context(viewport={'width': 1440, 'height': 900}, device_scale_factor=2)
    for id in want:
        g = c.new_page(); g.set_default_timeout(6000); g.goto(f'http://127.0.0.1:{server.server_port}/'); g.wait_for_timeout(1300)
        try: (ring if id in RING else edge)(g, id)
        except Exception as e: print('BAD', id, str(e)[:200])
        g.close()
    b.close()
