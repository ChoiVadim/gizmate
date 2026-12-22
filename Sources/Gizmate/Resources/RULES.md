# Rules from Gizmate's maker

Each line here is a correction Vadim, who makes Gizmate, had to give at least
once while building its tools. Follow them in every gizmo, so nobody has to
give them again. DESIGN.md is the kit in full; where it spells a rule out, the
rule's number is given. A line ends with the date it was said.

Gizmate rewrites this file on every launch. A rule of this person's own goes
in CLAUDE.md.

## Words

- Never an em dash in anything the person reads. Split the sentence
  (DESIGN.md 11; 2026-08-05).
- Short copy: a title and one sentence. Cut words before adding any
  (2026-08-05).
- Gizmate is not a translator. In its own words say results, replies or
  output, not "translate", unless the person asks for a translator
  (DESIGN.md 11).

## Behaviour

- Speech to text is free and on this Mac by default; an OpenAI key is for
  those who have one, never a condition. The person picks the model from a
  short list, each there for what it is best at (2026-12-22).
- Stop ends the model call itself, not only the wait for it: a page with a
  Stop button passes `llm` an AbortController's signal and aborts it, and no
  backup is asked after a Stop (2026-12-21).
- Providers shows every model source, nothing behind "Advanced", in three
  cards by what they cost (Subscriptions, Free, API keys), then Connections,
  which are services for tools, not models. A row says what it is now and what
  it gives ("Signed in · 4 models · Backup", "Not a backup", "Picked by hand")
  in one set of words ("Signed in", "Key saved", "Installed", "Checking…" while
  a check runs, never a guess), shows a button only when something needs doing
  (Sign In…, Install…, Add Key…, Cancel while a sign-in waits on the browser) and
  keeps Test, Sign Out and Change Key in its "…" menu. Test says which model
  answered and how fast, never the reply. Ollama on this Mac lists its three
  setup steps until it is ready. Connecting keeps the person on the page
  (DESIGN.md 5; 2026-12-21).
- A press answers on the same frame. The tab, chip or row is selected at once,
  and what it loads fills a view that has already switched, shaped by
  `ui.skeleton` until it comes (DESIGN.md 15; 2026-08-06).
- Connect, sign-in, setup and error screens get the care the main screen gets:
  a centred gate (`ui.gate`, `ui.trouble`, `ui.connect`) with the easiest way
  in first, a QR code before a phone number. Never a form pinned to the top, a
  red line or a service's raw JSON. A single action that fails is a toast, and
  the panel stays (2026-12-14).
- Connecting an outside service is a sign-in in the browser, with a small
  window beside it that says each step in turn and finishes by itself.
  A key is the second way, never the first. A gizmo gets
  it all from `ui.connect` and `mcp.connect` (2026-12-22).
- A permission is asked for in one card, on the press of the tool that needs it,
  with the button to it. Never "Select some text first" when macOS is what keeps
  the text away, never a line that goes by itself, and nothing opens because the
  person dragged over text (2026-12-22).
- Nothing asks at launch. A tool reaches for a service, a login or the Keychain
  once the person has opened it and seen why, never because its page loaded
  (`telegram.start` waits for that by itself; 2026-12-22).
- A tool works or says what to do on a new Mac: no model, no login, no
  Homebrew, no uv. A gate with the button, never a command's error
  (`ui.unset`, `ui.uv`; 2026-12-22).
- A tool that takes files takes them every way the Mac hands them over: dropped
  on the panel (`ui.dropTarget`) or on its edge tab, pasted with ⌘V (a `paste`
  listener and `clipboard.read`), and Choose File… (2026-12-15).
- A picture shown on an edge can be dragged off it (`data-drag-image`), and
  every edge tool that can do something with a picture takes one, so pictures
  go from any edge to any other, not only from the Desktop (2026-12-22).
- An edge's buttons (the side orbs and tabs, the top panel's column) are
  dragged along their column into a new order, as a messenger's sidebar: the
  others step aside, and the drop writes the edge's order to `layout.json`
  (2026-12-17).
- A screenshot opens as a small thumbnail at the pointer, as Shottr's,
  always the same size whatever the picture's shape: ⌘C copies it, ⌘S saves
  it in the folder macOS keeps screenshots in, and Pin leaves the picture
  alone over every window. Nothing is copied or saved until asked
  (2026-12-17).
- A screenshot is saved where macOS saves them. No tool makes a Screenshots
  folder of its own, on the Desktop or anywhere (2026-12-17).
- Editing a screenshot, from the thumbnail or from the edge, opens our own
  editor (Screenshots', with arrows, boxes, text, steps and crop, as Shottr's),
  never macOS's Markup. Pressing a screenshot on the edge opens it there
  (2026-12-17).
- In that editor ⌘C copies the picture and ⌘S saves it, and either puts the
  window away: the edit is done (2026-12-17).
- Screenshot offers two choices, Area and Screen, and nothing to draw with
  (2026-12-17).
- The Screenshots edge's Area and Full Screen take the shot with the
  Screenshot tool, its thumbnail at the pointer, never an instant copy
  (2026-12-17).
- Cleaner is DaisyDisk's idea and screen: the disk as rings, a click into a
  folder, a list beside it, and a tray at the foot that things are dragged to
  before anything is removed (2026-12-22).
- A window's shortcuts work the moment it shows, with no click into it first
  (2026-12-17).
- A video plays in the same panel, as in a messenger: a press on its ▶ opens
  it bigger there, over the grid, and plays it with sound; ‹ or Esc goes back
  to the grid where it was. Never a separate window for ▶; a double-click
  opens it whole in Quick Look (2026-12-17).
- Keys are matched by `event.code` (`KeyV`), never by the letter in
  `event.key`: the person may type in a Russian or Korean layout, where ⌘V
  arrives as "м".
- Content fades in only through `ui.reveal`. A closed panel is a hidden page:
  its CSS animations and `requestAnimationFrame` stop, and what fades in from
  zero stays invisible, in preview.png too (2026-12-14).

## Look

- Every control is translucent, so the wallpaper shows through the whole panel:
  buttons, pop-ups, and fields and search too, never a solid dark slab
  (DESIGN.md 1; 2026-12-22).
- A gizmo's own window (a ring press, `show()`, a widget) is the edges'
  glass: Liquid Glass with Apple's rim and shadow, never a dark outline. Its
  bar (✕, name, pin) lies on that glass, the buttons round and 12pt off the
  corners, drawn as the edges' buttons are: bare, a faint disc on hover, the
  quiet fill when pinned, no accent (2026-12-17).
- A window with an answer (Explain, Reply, Summarize, Capture) is a side
  edge's width, 360, and at least half its height: its glass grows with the
  answer from 257 to the edge's 514, then the answer scrolls, the follow-up
  field always at the foot (2026-12-17).
- A ring window's own buttons (Copy, Replace) sit in that bar beside the pin
  (`gizmate.bar`), never in a row of their own under it (2026-12-17).
- A field for a message, a question or a follow-up is the kit's `.input-bar`:
  its icons inside the capsule, the send disc at its end, never buttons beside
  it (DESIGN.md 20; 2026-12-17).
- Gizmate's own window keeps these rules too: macOS's text sizes only, its own
  controls, no fifty rows where a menu does (2026-12-22).
- One look everywhere. A panel with sections uses the kit's `.rail` and the
  darker area after it, never a rail of its own (DESIGN.md 19; 2026-12-15).
- That area runs to the glass with no inset, as ChatGPT's window, and only its
  corners facing the rail are rounded, 8pt: an inset card, 12pt and the
  window's 24pt were tried and looked worse (DESIGN.md 19; 2026-12-15).
- Corners are concentric: a shape inside another takes the outer radius less
  the gap between them. Never write a radius; use `--concentric` and
  `--control-radius` (2026-12-11).
- The same text sizes and parts on every page of a tool. A page that needs
  room changes its layout, not its text size.
- A composer's settings are one row, the model first at its own width, not
  across the card. A row that runs past the edge scrolls, fades where it runs
  off, and ends in an arrow that moves it along (2026-12-15).
- Colour comes from the theme. What is coloured is `--accent`, the person's
  own from System Settings, which follows a change live. Never a colour of your
  own in its place, Graphite's grey included (DESIGN.md 3; 2026-12-15).
  Cleaner's rings are the exception: their hues tell folders apart, as
  DaisyDisk's do (2026-12-22).
- A picture of a tool shown to people (a README, a page, a post) puts its
  glass over a colourful gradient, as a wallpaper is, so the Liquid Glass shows.
  Never over a flat colour (2026-12-17). The gradient is one calm horizon, dark
  to a thin warm light, with fine film grain: several bright blobs of colour
  look like AI slop (2026-12-22).

## Building

- Use what the person already has: their models through `llm`, any MCP
  connection through `mcp`. Never one vendor written in.
- A prompt's "never write X" needs a cleanup of the answer too, because small
  local models ignore bans (2026-06-17).
- A model call never just fails while another model could answer: each job
  (Quick answers, Bigger questions) tries its pick, then the backups in the
  order on Settings › Models, says in a toast which one answered, and shows that
  order with each model's live status (2026-12-21). Paid keys and OpenCode's
  free models become backups only once connected in Gizmate (a key saved, OpenCode
  installed here); one already on this Mac stays off (DESIGN.md 14). Codex and
  Claude Code signed in on this Mac are used from the first launch, with no
  second sign-in; with neither, the first press offers a free model (2026-12-22).
- Settings › Voice reaches a model through `llm`'s `voice`: 'write' for the
  person's own message (Rewrite answers in the Writing language, Korean when
  that is set), 'read' for an answer to them. Never glue `context()` pieces
  into a prompt or drop the language from it (2026-12-21).
- Done means seen. Read `.gizmate/log.txt`, open `.gizmate/preview.png` and
  look at it as you would at Control Center, the gates and errors too
  (2026-12-14).
