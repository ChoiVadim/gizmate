import AppKit

/// What Gizmate writes into `~/Gizmos` for the agent on every launch. The words here are the product's
/// API documentation: the runtime they describe is `WebGizmoAssets.swift` and `Components/`.
extension WebGizmoAssets {
    /// What a coding agent started in `~/Gizmos` reads: AGENTS.md (Codex, and
    /// Claude Code through CLAUDE.md's import), the README it points to, and the
    /// `gizmo` skill both harnesses load when asked to build or change one.
    /// Gizmate owns all of them but CLAUDE.md, which is the person's (and their
    /// agent's) to add to, so it is written once.
    @MainActor
    static func writeAgentFiles(into root: URL) {
        let fm = FileManager.default
        let readme = Self.readme.replacingOccurrences(of: "__BUNDLED__", with: WebGizmoLibrary.bundled?.path ?? "(not in this build)")
            .replacingOccurrences(of: "__COMPONENT_DOCS__", with: WebComponentRegistry.docs)
        try? readme.write(to: root.appending(path: "README.md"), atomically: true, encoding: .utf8)
        try? agents.write(to: root.appending(path: "AGENTS.md"), atomically: true, encoding: .utf8)
        try? design.write(to: root.appending(path: "DESIGN.md"), atomically: true, encoding: .utf8)
        // RULES.md is the maker's remarks, kept as a file in Resources so each one is added the day it is said.
        if let url = GizmateResources.bundle.url(forResource: "RULES", withExtension: "md"),
           let rules = try? String(contentsOf: url, encoding: .utf8) {
            try? rules.write(to: root.appending(path: "RULES.md"), atomically: true, encoding: .utf8)
        }
        let claude = root.appending(path: "CLAUDE.md")
        if !fm.fileExists(atPath: claude.path) {
            try? "@AGENTS.md\n\n## Notes\n\nAnything worth remembering about this person's tools goes here; Gizmate never rewrites this file.\n"
                .write(to: claude, atomically: true, encoding: .utf8)
        }
        for harness in [".claude", ".agents"] {
            let folder = root.appending(path: "\(harness)/skills/gizmo")
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try? skill.write(to: folder.appending(path: "SKILL.md"), atomically: true, encoding: .utf8)
        }
    }

    static let agents = #"""
    # This folder is Gizmate's

    You are running in ~/Gizmos, the folder of tools Gizmate runs on this Mac.
    The person opened you from Gizmate to make a tool, or to change one they have.

    - Every folder here is a gizmo: a button on the ring (the menu that opens under
      the pointer over selected text, or with a shortcut), a tab on a screen edge,
      a widget on the desktop, or something running in the background. A gizmo is plain web code over
      `window.gizmate`, which is the Mac: the selection, the screen, the person's
      models, their notes, files, the clipboard. README.md is the whole API, how a
      gizmo is placed and how to check it. Read it before building or changing one.
    - DESIGN.md is how a gizmo looks: macOS's own panels, drawn with Gizmate's kit
      of controls. Read it before writing any HTML or CSS, and follow it.
    - RULES.md is every correction Gizmate's maker gave while building its tools.
      Read it with DESIGN.md and follow it, so the person never has to repeat one.
    - The tools Gizmate ships are gizmos here too, listed with what each shows
      under "Learn from the shipped tools" in README.md.
      They are the best examples of how things are done here; read the one closest
      to what you are asked for before writing anything. They belong to the person:
      "make Explain shorter" means editing explain/index.html.
    - A shipped tool updates with Gizmate, file by file, except a file the person
      changed and the update changes too. Then the tool stays as it is and the new
      version waits in <gizmo>/.gizmate/update/, with the version both came from in
      .gizmate/shipped/ (none on a tool from before Gizmate kept one: keep what
      reads as the person's own, their wording, prompts and choices). To merge, put
      every change the person made on top of the new version and write the result
      into the tool, then delete .gizmate/shipped and rename .gizmate/update to it.
      That rename tells Gizmate it is settled.
    - Saving a file reloads its gizmo. After every save, read <gizmo>/.gizmate/log.txt
      and look at <gizmo>/.gizmate/preview.png. Fix every error before saying it works.
    - layout.json is the person's arrangement of the ring and the edges. Change it
      only when asked to move something. To remove a tool, delete its folder.
    - settings.json is every Gizmate setting, the same values the Settings pages
      show: general, edges (style glass/black; displays all/main/builtin, which
      screens have edges), languages, models (jobs fast and standard: model, "auto"
      or one of `available`, and thinking; each job's read-only `order` is what a
      call tries, with why a model is skipped; `backups` is `on` and the `order`
      of sources, each {source, on: true or false}; a source left out keeps its
      switch; `speech` is the model that hears dictation: one of its `available`,
      downloaded first when it is not in `ready`), providers (openCode needs no key: installed is "signed in"), shortcuts
      (each gizmo's key by its id, and the app's own `ring`, `invisibility`,
      `writingLanguage`; written like ⌃⌥E, ⌥Space, ⌘⌘ for a double tap, Mouse 4,
      3-finger tap; null for none), style per app category, apps per category
      (bundle IDs), aboutYou, dictionary, snippets. "Use that model", "add this
      about me", "give Explain ⌃E" mean editing it. Saving applies it at once and
      Gizmate rewrites it with what it took; a value it refused goes back, and the
      reason is in .gizmate/settings-error.txt, so read that after every save.
      A provider says "set" or "not set": write an API key in place of the status
      to add one, and the file goes back to "set". Subscriptions (openAICodex,
      anthropicClaudeCode through `claude`, antigravity through `agy`) sign in on
      the Providers page and take no key.
    - `connections` in settings.json are MCP servers gizmos call through
      `gizmate.mcp` (treg, Composio, any server with a URL): add
      "name": {"url": "https://...", "auth": "its key"}, where auth is a bare token
      (sent as Bearer) or a whole header like "x-api-key: abc". The key reads "set"
      afterwards, like a provider's. treg and Composio are on the Providers page,
      where the person signs in through the browser: when one is "not set", ask them to.
    - Do not edit README.md, AGENTS.md, DESIGN.md, RULES.md or the skills: Gizmate rewrites them.
      Anything worth remembering goes in CLAUDE.md.
    - Gizmate has no chat of its own and nothing here should add one: you are the chat.
    - When done, say in a sentence or two where the tool lives (the ring, which
      edge) and how to use it.
    """#

    static let skill = #"""
    ---
    name: gizmo
    description: Build a new Gizmate tool (a gizmo on the ring, a screen edge, the desktop or in the background) or change, fix, restyle or check one in ~/Gizmos. Use for any request to make, edit or debug a Mac tool, button, panel, edge or desktop widget here.
    ---

    # Building or changing a gizmo

    1. Find the shipped gizmo closest to the request (README.md lists them by
       pattern) and read its gizmo.json and index.html. Read README.md for the API.
    2. For a new tool, make `~/Gizmos/<id>/` (lowercase-with-dashes) with gizmo.json
       and index.html. For a change, edit the existing folder in place.
    3. Use `window.gizmate` for anything on the Mac and plain HTML, CSS and
       JavaScript for everything else. Build the interface from the kit in
       DESIGN.md (buttons, modules, menus, lists, SF Symbols through `data-symbol`)
       so it looks like macOS, and follow RULES.md. Prompts belong in the gizmo, filled from
       `gizmate.context()`. Scripts go in the folder and run through `gizmate.exec`;
       run them in your own shell first.
    4. Save, wait about two seconds, then read `.gizmate/log.txt` and look at
       `.gizmate/preview.png`. A ring-only gizmo previews with sample inputs
       (choose them in test.json) and nothing reaches the person's apps; a resident
       runs for real. Fix what the log and the picture show and save again.
    5. Stop when the log has no errors and the picture is what the person asked
       for. Say where it lives and how to use it.

    If something cannot be done with window.gizmate, say exactly what is missing
    rather than delivering half of it.
    """#

    /// `~/Gizmos/DESIGN.md`: how a gizmo looks. macOS's own panels (Control
    /// Center, a menu bar extra's menu) are the reference; the kit in `css`
    /// draws them. Written on every launch, like README.md.
    static let design = #"""
    # How a gizmo looks

    A gizmo should look like part of macOS: a Control Center module or a menu
    bar extra's menu, never a web page. Gizmate puts the page on the system's own
    dark glass and gives it a kit of controls drawn to Apple's measurements (the
    Human Interface Guidelines, and AppKit's values in Dark Mode). Use the kit;
    write CSS only for layout.

    ## Rules

    1. The page background stays transparent. The glass is Gizmate's; never paint
       a background, a gradient or a shadow of your own, and no glass inside glass.
       Every control lets it through, fields and search included: a fill of `--fill-2` or
       `--control`, never a solid color (Vadim, 2026-12-22).
    2. Colours come from the variables below, never from a hex code. Text is
       `--label`, then `--label-2` for what supports it, `--label-3` for what is
       nearly off. Hierarchy comes from weight and these three, not from new greys.
    3. The accent (`--accent`, the person's own from System Settings) goes on one
       thing per view: the primary button, the selected option, a switch that is
       on. Everything else is monochrome. It is always `--accent`, which follows
       System Settings live: never a colour of your own in its place, Graphite's
       grey included (Vadim, 2026-12-15).
    4. "On" is a shape, not a hue: a white disc with a dark glyph (`.on`), a
       filled switch, a checkmark. Never colour alone.
    5. Type: 13px body (16px line), 15px semibold for a title, 13px bold for a
       headline, 11px for a value under a name, never under 10px. `.stat` (28px)
       is for the one figure a panel is about: a timer, a rate, a result. Weights
       Regular to Bold only. No letter-spacing.
    6. Icons are SF Symbols, always: `<span data-symbol="wifi"></span>`. They take
       the text's size and colour. Outline beside text, `.fill` for a selected or
       on state. No emoji, no icon fonts, no drawn SVG for something SF Symbols has.
    7. One control size per panel: 24px controls (28px with `.large`), rows of 24
       to 28px, never a target under 20px.
    8. Space: the page's own 12px padding is the only gutter, the same in a ring
       window, an edge panel and a widget, so never add an outer margin or wrap
       the page in a card. Inside: 12px in a module, 10px between modules, 8px
       between related controls. Everything starts at the same leading edge; a
       note under a control is not indented. The panel or window already names
       the gizmo: no title heading.
    8b. Corners are concentric, as in macOS 26: a shape that lies along its
       container's edge shares the container corner's centre, so its radius is
       the container's less the gap between them. Gizmate sets
       `--window-radius` to the real corner of the window or panel the page is
       in, and `--concentric` is the right radius wherever you are: the window's
       less 12px at the page's edge, less 24px inside a module or card. Every
       surface you draw along an edge (a card, a preview, a well, a tile) takes
       `border-radius: var(--concentric)`, never a number. What does not lie
       along an edge keeps its own shape: an avatar is round, a thumbnail or
       chip inside a row has a small fixed radius. Buttons, pop-ups and
       segmented controls follow the window too, as AppKit's sizes do: a capsule
       in a window with 24px corners (the ring, a floating edge panel), a 6px
       corner in one of 18px or less and inside a module. The kit does it, so
       never set a control's radius; anything inside `.segmented` (a tab of
       your own) takes the segment's shape from it.
    9. A ring tool's window already has Gizmate's bar (✕, name, pin): no close
       button, title or drag handle of your own.
    10. Every control shows pressed, disabled and focus, and hover where macOS
       shows one (a menu item, a plain button); the kit does.
       An icon-only button has a `title` attribute, its tooltip.
    11. Words: Title Case for buttons, menu items and segments ("Charge to Full
       Now"), sentence case for everything else. "…" on a button or item that asks
       for more before it acts. Never an em dash; never "translate".
    12. A panel is a menu, a grid of modules or a list (below). Choose one and
       keep to it; prefer sliders, switches and pop-ups to typing.
    13. Motion is short and only to show a change. The kit's transitions honour
       Reduce Motion.
    14. Size the gizmo to what it shows. A ring window takes `size` from
       gizmo.json: make it as tall as its usual content, and call
       `gizmate.ui.fit()` once when the script starts: from then on the window
       is as tall as what the page shows and never stands half empty. The top
       panel (596 wide) follows `gizmate.ui.fit()` the same way, so a tool that
       may be put there calls it too; without it the top is `size` tall. A side
       panel is the dock's 360×514: a list scrolls inside it, anything shorter
       sits at the top.
       A list that scrolls takes no room for a scrollbar: the kit draws macOS's
       overlay thumb while it scrolls. Never style `::-webkit-scrollbar`.
    15. Nothing yet is said in words, not drawn as a card: one `.empty` line
       that names the next step ("Nothing copied yet."). No empty module.
       A press answers on its own frame (the tab is selected, the row is
       chosen), and what it loads arrives into the view that already changed,
       never after a pause on the old one. What has a shape (a list, a grid)
       shows `gizmate.ui.skeleton(...)` in that shape until it comes; a
       refresh of what is already shown keeps it, dimmed by
       `gizmate.ui.busy(el)`; a wait inside a button shows a `.spinner` in
       place of its icon. Only a read with no shape says it in the `.empty`
       line ("Reading Homebrew…"), and the content replaces it.
    18. A row in a `.list` starts with its icon: an `<img>` (28px) for a file
       or an app, an SF Symbol (18px in a 28px column) otherwise, so names line
       up down the list whatever the icon. Leave both sizes to the kit.
    16. A button that every row repeats (a delete ✕, a pin) is `.reveal`: it
       shows when the row is pointed at. A row's one real action stays visible.
    17. Numbers that change are `.numeric`; a figure at the end of a row is
       `.value`, so percentages line up down the panel.
    19. A panel of several sections (kinds of output, services) switches them
       with a `.rail` down its leading side, as ChatGPT's sidebar: the rail on
       a lighter ground, and the element right after it becomes a darker area
       that runs to the glass, its two leading corners 8px round. Every panel
       with sections looks the same. Its buttons are a symbol, or a service's
       logo as a 20px `<img>`/`<svg>`, with a `title`; the open one is
       `.selected`. Leave its sizes, gaps, fills and that area to the kit. The
       page sets `body { padding: 0 }`, lays the rail and its content side by
       side, and gives the content its 12px gutter itself.
    20. A field the person writes a message, a question or a follow-up in is
       an `.input-bar`: a capsule holding its tools (attach, screenshot) at its
       start and the send button, a white disc, at its end. Never a button
       beside the field (Vadim, 2026-12-17).

    ## Variables

    `--concentric` the radius of a surface along an edge (8b), `--window-radius` the window's.
    `--label --label-2 --label-3 --label-4` text, `--separator`, `--fill --fill-2
    --fill-3` backgrounds, `--control` a button's face, `--accent`, `--on` and
    `--on-label` (a module that is on), and the system colours `--red --orange
    --yellow --green --blue --purple --pink --teal`, for meaning only (a warning,
    a level), never decoration.

    ## The kit

    ```html
    <!-- Buttons: 24px, their corners concentric with the window (8b); .large is a 28px capsule -->
    <button>Edit Controls</button>
    <button class="primary">Install</button>            <!-- the one accent button -->
    <button class="destructive">Move to Trash</button>  <!-- drawn as any push button, as macOS 26 draws one -->
    <button class="plain" title="Settings"><span data-symbol="gearshape"></span></button>

    <!-- A round button, as in Control Center; .on is a white disc, .on.accent the accent -->
    <button class="circle large on" title="Wi-Fi"><span data-symbol="wifi"></span></button>

    <!-- A module: a Control Center tile. .tile lays out a round button and two lines -->
    <div class="module tile">
      <button class="circle large on"><span data-symbol="wifi"></span></button>
      <div><div class="name">Wi-Fi</div><div class="value">Home</div></div>
    </div>
    <div class="module">
      <div class="headline">Sound</div>
      <div class="row"><span data-symbol="speaker.wave.1"></span><input type="range" class="grow"></div>
    </div>
    <div class="grid">…modules…</div>              <!-- a grid of modules, two or more across -->

    <!-- A menu, as in the battery menu: title row with its value, items, sections -->
    <div class="menu">
      <div class="menu-title">Battery<span class="value">80%</span></div>
      <div class="menu-item">Charge to Full Now</div>
      <hr>
      <div class="menu-section">Energy Mode</div>
      <div class="menu-item"><button class="circle on accent"><span data-symbol="battery.100"></span></button>Automatic</div>
      <div class="menu-item"><button class="circle"><span data-symbol="battery.25"></span></button>Low Power</div>
    </div>

    <!-- A rail: a panel's sections down its leading side (19), its content beside it -->
    <body style="padding: 0"><div style="display: flex; height: 100vh">
      <nav class="rail"><button class="selected" title="Image"><span data-symbol="photo"></span></button>
        <button title="Video"><span data-symbol="film"></span></button></nav>
      <div style="flex: 1; min-width: 0; padding: 12px">…</div>
    </div></body>

    <!-- A list: rows with a separator between them -->
    <div class="list">
      <div class="row"><img src="…"><div class="grow">Name<div class="subheadline secondary">detail</div></div><button>Open</button></div>
    </div>

    <!-- Inputs -->
    <input type="checkbox" switch>                     <!-- a switch, for a setting -->
    <input type="checkbox"> <input type="radio">       <!-- checkbox, radio -->
    <input type="range" min="0" max="100" value="40">  <!-- the fill follows the value, also when code sets it -->
    <select><option>Built-in Display</option></select> <!-- a pop-up button -->
    <input placeholder="Search"> <input type="search"> <textarea></textarea>
    <div class="segmented"><button class="selected">Day</button><button>Week</button></div>  <!-- the selection slides to whichever segment you mark .selected -->
    <progress value="0.6"></progress>

    <!-- A field that holds its own buttons, for a message, a question or a follow-up: a capsule, its tools inside at
         the start (.on when set), the text, and the send disc inside at the end. Never a button beside the field -->
    <div class="input-bar">
      <button title="Attach a screenshot"><span data-symbol="camera"></span></button>
      <textarea rows="1" placeholder="Ask Gizmate"></textarea>
      <button class="send" title="Send"><span data-symbol="arrow.up"></span></button>
    </div>

    <!-- A form: a label and its field a line; .wide takes the whole line (the buttons) -->
    <div class="form">
      <label>Title</label><input value="Lunch with Anna">
      <label>Add to</label><select><option>Calendar</option></select>
      <div class="wide row"><span class="grow"></span><button>Cancel</button><button class="primary">Add Event</button></div>
    </div>

    <!-- Search and its results: the field has its magnifier; the chosen row is .selected -->
    <input type="search" placeholder="Search">
    <div class="menu">
      <div class="menu-section">Apps</div>
      <div class="menu-item selected"><img src="…">Safari<span class="value">/Applications</span></div>
    </div>
    <div class="hints">↩ open · ↑↓ choose · esc close</div>

    <!-- The figure a panel is about, a badge, parts of a whole, a table -->
    <div class="stat">132,677</div><div class="subheadline secondary">KRW for 100 USD</div>
    <span class="badge">5037</span>
    <div class="segments"><i style="width:40%; background:var(--blue)"></i><i style="width:25%; background:var(--orange)"></i></div>
    <table><tr><th>Region</th><th class="numeric">Q1</th></tr><tr><td>North</td><td class="numeric">1,200</td></tr></table>
    ```

    A chart is `gizmate.ui.chart(...)`, which returns markup:
    `chart({type: 'bars', series: [{values, color: 'var(--orange)'}], height: 28, titles})`
    for counts a day, `chart({series: [{values, color}, …], height: 56, slots: 60})`
    for readings over time. It has no axes; put the number beside it.

    Text classes: `.title` `.headline` `.callout` `.subheadline` `.caption`,
    `.secondary` `.tertiary` `.error`, and `.numeric` for numbers that change in
    place (steady digit widths), `.truncate` for one line that may be cut,
    `.empty` for a panel with nothing in it yet. Layout: `.row` (a line of
    things: `.grow` takes the rest, an `<img>` is 28px, `.value` is the figure
    at its end), `.column` (modules one under another), `.grid` (modules side by
    side), `.list` (rows with a separator, 6px above and below), `.tile`,
    `.spread` (a name at one end and its value at the other, as a module's top
    line), `.reveal` (shown when its row or module is pointed at).

    ## The three kinds of panel

    - **A menu** (a status, a few choices, actions): `.menu` with a `.menu-title`,
      `.menu-section` headings, `.menu-item` rows and `<hr>` between groups. Like
      the Battery menu. Items act on a click; a chosen option shows a filled disc.
    - **A grid of modules** (several controls at once): `.grid` of `.module`s, as
      Control Center, or `.column` when each takes the whole width. A module is
      one thing: a toggle tile, a slider, a player. Its top line is a `.spread`
      of a `.headline` and its value. Modules side by side are one height (the
      grid stretches them; never `align-items: start`), and an odd last one
      takes the whole row (`grid-column: 1 / -1`): a grid has no ragged edge.
    - **A list** (files, apps, results): `.list` of `.row`s, each with its icon
      (`gizmate.thumbnail(path)` for files and apps, `data-symbol` otherwise), a name
      and a secondary detail, and at most one or two buttons at the trailing end.
      Never a card a row: a `.module` holds a control, not one of many results.

    Inside any of them: fields to fill in are a `.form`; a search is
    `<input type="search">` over a `.menu` of results, with ↑↓ and Return
    working from the field and a `.hints` line under it for the keys.

    Before any of them, a panel that waits for the person (sign in, connect
    an account, a first setup) is a `.gate`, as macOS's own sign-in sheets
    are: centred in the panel, an SF Symbol, a `.title` saying what it opens,
    one sentence, then the field or QR code (`.qr`) and one primary button,
    each as wide as the gate; any other way in is a plain button under them.
    It is the only centred layout and the only one with a title, because a
    form pinned to the top of an empty panel reads as broken:

    ```html
    <div class="gate">
      <span data-symbol="paperplane"></span>
      <div class="title">Sign in to Telegram</div>
      <div class="subheadline secondary">Your number, with its country code.</div>
      <input type="tel" placeholder="+82 10 1234 5678">
      <button class="primary">Send Code</button>
      <button class="plain">Log In with QR Code</button>
    </div>
    ```

    Connecting through the browser (Composio, an OAuth sign-in) is the same
    gate: its title names the service ("Connect Gmail"), its sentence says
    what the gizmo will do with it, and its button ("Connect Gmail…") opens
    the page. While the browser is out, the gate says so ("Finish signing in
    in your browser") with a button to open the page again, and checks by
    itself until the account is there; the person never reloads anything.
    For Composio that whole screen is `gizmate.ui.connect(toolkit, {name,
    why, into})`: use it, never a connect screen of your own.

    A panel that cannot show what it is for (signed out, a service that did
    not answer, a permission missing) is a gate too, never a red line at the
    top of an empty panel: a symbol for the trouble (`wifi.slash`, `lock`,
    `exclamationmark.triangle`), a title in plain words ("Gmail Is Not
    Connected", "Telegram Did Not Answer"), one sentence on what to do, and
    the button that does it (Connect…, Try Again, Open Settings…). A
    service's raw message, JSON or code is never the message: say it in
    words, and keep the raw text, when it helps, as one `.caption .tertiary`
    line under the button. `gizmate.ui.trouble(into, {title, text, detail})`
    draws it. A failure of one action (a send, a save) is a `toast` or a
    line under that control, and the panel stays as it was.

    A panel that takes files says so while they are over it:
    `gizmate.ui.dropTarget({symbol, title, text})` dims the page and shows a
    well with what a drop does ("Drop to Save to Telegram", and where they
    land). Never only a coloured outline: the person has to see the panel
    is listening and what will happen. A drop onto one item of many (a
    task, a folder in a list) highlights that item instead.

    Look at `.gizmate/preview.png` after every save and compare it with Control
    Center: if it would look out of place there, it is not done.
    """#

    static let readme = #"""
    # Gizmate gizmos

    Every folder here is a tool on this Mac, and that includes the ones Gizmate
    ships (Explain, Ask, Note, Clipboard, Live...): they are ordinary gizmos the
    person may change like any other. Gizmate watches this folder: create or save
    a file and the gizmo (re)loads within a second. Nothing to register or install.

    ```
    ~/Gizmos/<id>/        the id is the folder name: lowercase-with-dashes
      gizmo.json          what it is and where it lives (below)
      index.html          the whole tool: HTML, CSS, JavaScript, any library from a CDN
      ...                 anything else: scripts, images, a main.py
      test.json           optional: the inputs a preview uses (below)
      .gizmate/           written by Gizmate: log.txt, preview.png, storage.json, data/
    ~/Gizmos/layout.json  the person's arrangement of the ring and the edges
    ~/Gizmos/settings.json  every Gizmate setting, two-way (AGENTS.md says how)
    ```

    ## Learn from the shipped tools

    Read them before writing one of your own; each is short and shows a pattern:

    - `explain`, `reply`: a ring button that answers about the selection in a panel at the pointer (`gizmate.ui.answer`).
    - `rewrite`, `gen-z`: a ring button with no window that replaces the selection (`paste`, a held `toast`).
    - `summarize-page`: a ring button only in certain apps (`apps`), with a fan of choices (`options`), wearing the app's icon.
    - `screenshot`, `capture`, `capture-extract`: screen capture, its modes as a fan (`options`), a model looking at a picture, on-device OCR with boxes.
    - `screenshots`: an edge of the Mac's screenshots that takes new ones (`hide` first), and a picture editor in a window of its
      own (`openWindow`, a canvas: arrows, text, pixelate, crop) that saves into the file. Another gizmo opens one in it with
      `send('screenshots', { edit: path })` while it is on an edge.
    - `note`: an edge list that is also a ring button (`place` with two places, the `press` event), tags as ring choices (`setOptions`), Gizmate's notes.
    - `clipboard`: an edge that hears every copy, keeps pictures in its data folder, drags cards out, pastes into the app in front.
    - `folder-hub`: a file grid with Quick Look thumbnails, drag out, drop in, Finder's context menu, a watched folder.
    - `ask`: a chat on an edge that sends the screen and draws its answer on it (`screenshot`, `annotate`).
    - `live`: a floating window of its own, streaming audio translation, a window you drag by its header.
    - `todo`: a desktop widget: a list on glass that takes files dropped on it.
    - `place-lookup`, `generate`: treg through `mcp.call`: a catalog id with a price cap, a long render polled to the end and saved with `fs.download`, a cache so a second look costs nothing. `generate` offers every image, video, music and voice model from `catalog_search`'s call templates, the Mac's own voices (`speak`), and `transcribe` beside Gemini on treg for speech to text; a picture dropped (`ui.dropTarget`) or pasted (⌘V, `clipboard.read`) is shrunk with `sips` through `exec` and sent inline as base64 to the models whose schema takes one (Gemini's parts, `frame_images`).
    - `add-to-calendar`: Composio through `mcp.call`, and the app's own sign-in when Calendar is not connected yet. It says `"needs"` in gizmo.json.
    - `inbox`: several services' conversations, read and unread, in one list paged as it scrolls (each source's next page read where the merged list would run out; earlier messages as a conversation scrolls up) (Telegram through `telegram.send` and its updates, Messages through `imessage`, Slack, Instagram, Gmail and Outlook through Composio in batched calls, each offered with `ui.connect` when missing), read and answered in place; a rail of the services with their waiting counts, put in order by dragging (`ui.reorder`), a reply drafted with `llm` and `context`; files opened with `quickLook` and dragged out (`data-drag-files`), attached by `pickFiles`, a drop (`ui.dropTarget`) or ⌘V (`clipboard.read`), sent as files or as `share.link` links; link cards read with `http`.
    - `company-research`: `gizmate.agent` for open work: readOnly, steps shown as they come, Stop, a window pinned while it runs.
    - `drive-drop`: an edge and a Finder Quick Action that put dropped files and folders in Google Drive with `share.link`, one at a time.
    - `telegram-saved`: the person's own Telegram (`telegram.send`, TDLib's requests), signing in by QR code (`image.qr`) on a `.gate`; Saved Messages by folder, files dragged in and out.
    - `screenshare-hide`: reacting to the Mac's state (`system.on('screenCapture')`, `focus.set`), and covers over an area
      as click-through windows of its own (`screenshot('area')`, `openWindow` with `clickThrough`).
    - `image-batch`, `dictate`: files picked in a panel and processed with `exec`; dictation typed into the app.
    - `window-layout`, `paste-plain`: a ring button with no window that acts on the app in front, its fan picking how (`windows.snap`, `paste`).
    - `keep-awake`, `mic-mute`, `screen-recorder`: a ring button whose effect outlives the press (ring and background, the `press` event), with a menu bar item while it is on.
    - `system-monitor`, `network`: live readings on an edge (`sensors`, `power.battery`, `system.usage`), taken only while someone looks;
      System Monitor's switches add a menu bar readout, alerts and a CPU hog warning that run while the panel is closed.
    - `clean-url`, `dmg-installer`: background gizmos that act when something happens (`system.on`, the `clipboard` event, `volumes`), with `notify` or a window of their own.
    - `login-codes`: a background gizmo with a small window that shows by itself (`show` at the top, `private`) when a text message or a mail brings a code (`imessage`, and Mail's own database through `exec` with `private`).
    - `just-downloaded`, `join-call`: the same kind of card for a folder's new file (`watch`, dragged out with `data-drag-files`) and for the next meeting (`calendar.events`, read every 30 s).
    - `sound`, `displays`, `now-playing`: sliders and buttons over devices that follow changes made elsewhere (`audio`, `display`, `media` and their events).
    - `quick-toggles`: a grid of switches over the Mac; anything that cannot be undone asks for a second press.
    - `command-bar`: one search field over apps, files and the front app's menu commands (`apps.installed`, `spotlight.search`, `menus`).
    - `color-picker`, `qr-from-screen`: picking from the screen (`pickColor`, `screenshot('area')` with `barcodes`), with a picture in test.json for the preview.
    - `task-manager`: every app and process with its CPU, memory, energy, disk and network, as Activity Monitor's tabs
      (`system.processes` with `network`, an app's helpers counted with it through `apps.running`), a live chart of each
      from `ui.chart`, read only while seen; an app opens to its processes, and either is quit or stopped after one confirmation.
    - `port-manager`, `homebrew`, `app-updates`, `uninstaller`: the Mac's own programs from a panel: readings through `exec` with `readOnly`, live output through `spawn`, a look before anything is removed.
    - `cleaner`: a disk as a map of rings (`volumes.scan` with its progress and Stop, a canvas that zooms), items dragged to a tray and only then moved to the Trash.
    - `shelf`, `scratchpad`: an edge that keeps things: files and text dropped in and dragged out (another gizmo shelves files with
      `send('shelf', { add: paths })` while the Shelf is on); tabs of Markdown saved as you type
      (another gizmo adds text to the open tab with `send('scratchpad', { text })` while the Scratchpad is on).
    - `ai-usage`, `app-updates`: a Python script run from the page (`uv run`, dependencies in the script), its results cached in the data folder.

    The prompts they use are in their index.html, verbatim, to be edited.
    The originals as shipped stay inside the app: `__BUNDLED__`.

    ## gizmo.json

    ```json
    { "name": "Title Case", "description": "Changes the selected text to Title Case, in place.", "icon": "textformat", "place": "ring" }
    ```

    - `name`: what the person sees.
    - `description`: what it does, in one or two plain sentences for someone who has never seen it: what they
      press or drop, and what they get. Gizmate's Tools page shows it under the tool's picture. Always write one.
    - `icon`: an SF Symbol name, a .svg/.png file in the folder, or `"frontApp"` (the icon of the app the person is in).
    - `place`: one of these, or a list such as `["left", "ring"]`:
      - `"ring"`: a button on the ring the person opens over selected text or
        with a shortcut. A gizmo that lives only on the ring loads index.html fresh
        on every press, in a small window at the pointer, with the selection
        captured at the press. `"window": false` runs it with no window (it can
        still `gizmate.show()` one); call `gizmate.close()` when done.
        `"size": [w, h]` sets the window (default 360×280); `gizmate.resize` changes it.
        Gizmate draws the window's bar (✕, the tool's name, a pin): a click elsewhere
        closes the window unless it is pinned, and ✕, Esc and ⌘W always do, also for
        a window `show()` opens. Draw no close button or title of your own;
        `show({pinned: true})` opens it pinned.
      - `"left"`, `"right"`, `"top"`: a tab on that screen edge; hovering the
        edge opens the page as a panel: a side is 360×514, the top 596 wide and as
        tall as `ui.fit()` measures, or `size` says (320 otherwise). `size` cannot change those widths.
      - `"background"`: no tab; it may open a window of its own (`show`).
      - `"desktop"`: a widget on the desktop, under every window and above the icons,
        on every Space, staying through Show Desktop. It shows itself when Gizmate
        starts, at `size` (default 360×514), centred the first time. The person moves
        it by its empty space, or by any element with `data-move` (give a character
        `data-move` on itself); Gizmate remembers where (layout.json's `desktop`).
        Its right-click menu has Keep on Top (over every window, full-screen apps
        too) and Remove from Desktop. `"glass": false` in gizmo.json drops the glass
        behind it: only what the page draws is seen, for a character or a sticker.
        Esc does not close it. Windows it opens with `openWindow` live on the desktop
        too and are remembered by name. Not together with an edge.
      A gizmo with an edge, background or desktop is **resident**: its page is loaded once,
      when Gizmate starts and on every save, and keeps running while closed
      (timers, listeners, fetches). If it is also on the ring, a press does not
      load a new page: the resident page hears a `press` event.
    - `options`: a fan of choices around the ring button, `["Today", "Week"]` or
      `[{ "label": "Work", "icon": "briefcase" }]`; the pick is `gizmate.option`
      (or the press event's `option`). Pressing the button itself gives null.
      `gizmate.setOptions([...])` replaces them from the page.
    - `apps`: bundle IDs the ring button shows in (`["com.apple.Safari"]`); left out, everywhere.
    - `finder`: `true`, or file extensions (`["pdf", "heic"]`): Gizmate puts the gizmo in Finder's
      right-click menu (Quick Actions) for those files; picking it presses the gizmo, and
      `finderSelection()` (a resident: the press event's `files`) gives the files. Never write a
      Quick Action or anything in ~/Library/Services yourself.
    - `sites`: web pages the ring button shows on, in any browser `browser.tabs` reads: a host
      (`"github.com"`, its subdomains too) or a host and path with `*` (`"github.com/*/pull/*"`).
    - `needs`: the connections it calls through `gizmate.mcp` (`["treg"]`, `["composio"]`).
      Switching it on in Tools signs the person in to a missing one, step by step;
      in the page, `mcp.connect(server)` does the same from a "Connect…" button.
      A call with no login opens that window by itself once the person has opened the page. An edge page
      loads at launch with nobody looking, and there it fails: check `mcp.servers()` first and draw
      `ui.gate` with the button (`ui.connect` does it all for a Composio app).

    `layout.json` says which ring slot holds what (`null` a gap, `{ "folder": "Work",
    "icon": "briefcase", "items": [...] }` a folder, `"*"` every ring gizmo not named
    anywhere), the order of each edge's tabs, and `off`: gizmos taken off the ring
    and the edges, which then do not run at all, background and desktop ones included,
    and `desktop`: each desktop window's `{x, y, width, height, onTop?}` by gizmo id
    (`"todo"`) or id and window name (`"pets/rex"`), in points from the top-left of the main
    display; write one to move a widget, `onTop: true` keeps it over every window. Leave it alone unless asked:
    a new ring gizmo lands in the folder holding `"*"` while its fan has room
    (a fan holds 16), a new edge gizmo at the end of its edge.

    ## The page

    It sits on the system's dark glass. `body` is transparent with 12px padding
    and 13px system text, and every control is already drawn as macOS draws it:
    DESIGN.md is the kit (buttons, round buttons, modules, menus, lists, switches,
    sliders, pop-ups, segments, SF Symbols through `data-symbol`) and the rules
    for using it. Read it before writing HTML. Your own CSS overrides any of it;
    write CSS for layout, not for the look. Keep it compact: the window or the tab
    already shows the gizmo's name.

    - Persist with `localStorage`: it is this gizmo's own and survives restarts.
      Bigger things (pictures) go in `${gizmate.folder}/.gizmate/data/`.
    - `fetch()` works against any site (no CORS from here). It is still a browser's request (Origin: null), which
      some services refuse with 403: `gizmate.http()` sends the same request from the Mac, as curl does.
    - The camera and the microphone are the web's own: `navigator.mediaDevices.getUserMedia`
      into a `<video>` (macOS asks the person once). Open them only when the person asks, never on load.
    - `<img src>` takes any local file through `gizmate.fileURL(path)`, any file's
      Quick Look thumbnail through `gizmate.thumbnail(path, size)`, and any SF
      Symbol through `gizmate.symbol(name, {size, weight, color})`.
    - A link opens in the browser. Pages are UTF-8.
    - `document.hidden` is true while an edge panel is closed: stop work only a
      viewer needs (`visibilitychange`, `gizmate.on('show', ...)`), and never add
      a refresh button; a resident keeps itself current.

    ## window.gizmate

    Every method returns a Promise and rejects with a readable message.

    ```ts
    gizmate.id; gizmate.name; gizmate.places; gizmate.edge; gizmate.folder; gizmate.home
    gizmate.preview            // true in a test render
    gizmate.option             // the ring choice this press was made with, or null

    // What the person has
    selection(): Promise<string>                  // selected text ("" if none). Ring: captured at the press
    finderSelection({clipboard?: false}?): Promise<string[]>   // paths selected in Finder, or files on the clipboard when none are;
        // clipboard: false gives only Finder's selection, empty when nothing is selected
    finderFolder(): Promise<string | null>        // the folder of Finder's front window, the Desktop when none is open: where a new file goes
    finderRecentFolders(): Promise<{name, path}[]>   // Finder's Go › Recent Folders, newest first
    frontApp(): Promise<{name, bundleID, pid} | null>
    clipboard.read(): Promise<{text?, image?, file?, files?}>   // image: path of a PNG; file: a copied file's path; files: all of them when several
    screenshot(mode?: 'area' | 'text' | 'screen' | 'window' | 'draw' | 'drawArea', {id}?): Promise<{path, text?, rect?} | null>
        // area: the person drags a rectangle; text: same, plus the text in it (OCR); rect: where the drag was
        //   (points from the top-left of the main display; missing when they picked a window with Space);
        // screen: the display under the pointer, no interaction;
        // window: one window (id from windows.list, default the front one), whole even if covered, no shadow, with its rect;
        // draw: the person draws on the whole screen; drawArea: drags an area, then draws. null if cancelled
    ask(prompt?): Promise<string | null>          // a one-line text box at the pointer
    confirm({title, text?, button, destructive?}): Promise<boolean>   // macOS's alert before what cannot be undone ("Delete 3
        // Messages?", "You can't undo this.", button 'Delete', destructive: true makes it red); false on Cancel and in a preview.
        // Only for the irreversible: what goes to a trash just goes, and says so
    dictate(): Promise<string | null>             // speech to text, returned; on the speech
        //   model picked in Settings › Dictation (models.speech in settings.json), most of them free and on this Mac
    pickFiles({multiple?, folders?, files?, types?: ['png'], message?, prompt?}?): Promise<string[]>
    readPage(): Promise<{app, title, url, text}>  // the page open in the browser in front
        // asks the person once before page contents go to a cloud model
    context(): Promise<{language: {id, name}, draftLanguage, app: {name, bundleID, category},
        style: {id, directive, resultsDirective}, glossary, aboutYou, notes}>
        // Settings' raw pieces ("" when empty), for a label, speech or a prompt llm's voice does not fit;
        // to apply the person's Voice to an answer, pass llm's voice instead of gluing these
    ocr(path): Promise<{text, lines: [{text, x, y, width, height}], width, height}>   // on this Mac; boxes are 0–1 from top-left
    notes.list(): Promise<{notes: [{id, title, text, tag, images: [{id, path, thumb}], created, updated}], tags: [{id, name, symbol}]}>

    // Doing things for the person
    paste(text | {image: path}): Promise<true>    // into the app they were in, replacing its selection
    type(text, {backspaces?}?): Promise<true>     // types it into that app key by key, in any keyboard layout: for a field that
        // refuses paste or an app that reads keys; paste is faster for anything else. backspaces: deletes that many
        // characters before the caret first (a snippet replacing its trigger, heard with keys.on)
    clipboard.write(text | {text} | {image: path | dataURL} | {file: path | paths}): Promise<true>   // file: the file itself, as Finder copies it
    toast(text, {held?}?): Promise<true>          // a word at the pointer ("Copied"); toast(null) ends a held one
    notify(title, body?, {onClick?}?): Promise<true>   // a banner; onClick runs when the person clicks it (the installed app; a development build cannot hear clicks)
    speak(text, {language?: 'ko-KR', rate?: 'slow' | 'normal' | 'fast', voice?, file?}?): Promise<true | string>
        // voice: a macOS voice's name or id from voices(); file: write it there (.m4a, .wav, .aiff) instead of playing, returns the path
    voices(): Promise<[{id, name, language, quality: 'premium' | 'enhanced' | 'default'}]>   // installed voices, best first
    open(urlOrPath, {app?: bundleID | path, args?}?): Promise<boolean>; reveal(path): Promise<true>; quickLook(paths, index?): Promise<true>
    // args: launch arguments, which start a new copy of the app as `open -na` does, urlOrPath going last:
    // open(url, {app: 'com.google.Chrome', args: ['--profile-directory=Profile 1']}) opens it in that Chrome profile
    fileMenu(paths): Promise<boolean>             // Finder's menu: Open With, Get Info, Rename, Trash...
    menu(items): Promise<id | null>              // a right-click menu drawn by macOS at the pointer: items are {title, id?, symbol?,
        // enabled?, checked?, items?: [...] (a submenu)}, {separator: true} or {section: 'Title'}; resolves with the chosen id
        // (its title when it has none), null when dismissed. Use it, never a menu drawn in HTML
    annotate(marks, {screenshot}): Promise<number> // draws over the real screen a screenshot('screen'|'draw'|'drawArea') came from;
        // marks: {type: 'ellipse'|'rect', cx, cy, w, h} | {type: 'arrow', fromX, fromY, toX, toY} | {type: 'label', x, y, text},
        // 0–1 over the screenshot, optional color: green red blue yellow orange purple pink cyan. annotate([]) clears
    markup(path): Promise<{path} | null>          // the person draws on a picture in red; a new file, never the original
    dictate({into: 'app'}): Promise<true>         // types what is said into the app with the caret; again to stop
    notes.add({text, title?, tag?}): Promise<id>; notes.update(id, {title?, text?, tag?}); notes.delete(id)
    notes.move(id, beforeId); notes.attach(id, paths); notes.removeImage(id, imageId)
    notes.addTag(name, symbol?); notes.updateTag(id, {name?, symbol?}); notes.deleteTag(id)

    // Thinking
    llm(prompt, {system?, voice?: 'write' | 'read', images?: string[], model?: 'fast' | 'standard' | 'deep', onText?: (soFar) => void,
                 signal?: AbortSignal, picturesOptional?: true}?): Promise<string>
        // picturesOptional: a model that only reads text answers without the images, told that none reached it; else it is an error
        // the person's own model from Settings; images: paths or data URLs; onText streams the answer so far
        // signal: an AbortController's. abort() (a Stop button) ends the model call itself, the request or the CLI
        //   behind it, with no backup tried, and the promise rejects at once with an AbortError
        // model: fast (the default, quick tools), standard (Ask and screen questions), deep (standard thinking hard).
        //   When a model can't answer (signed out, limit, down), the next in that job's order answers and the person
        //   sees a toast; once words have streamed it is an error instead. .gizmate/log.txt says which model answered
        // voice: Gizmate adds Settings › Voice to the end of system: the language to answer in, the writing style for the
        //   app they are in, dictionary and snippets, notes and About you. 'write' for the person's own message (Rewrite,
        //   Reply: Writing language), 'read' for an answer to them (Explain: Reading language). Refer to "the target
        //   language" in system rather than naming one
    transcribe(path, {language?: 'ko', timestamps?: true, local?: true}?): Promise<{text, seconds, segments?: [{start, end, text}]}>
        // any audio or video file, any length, on the same speech model as dictate; local keeps it off
        //   OpenAI. Pass language when you know it: macOS's own model takes the keyboard's otherwise; start and end in seconds (for subtitles)
    text.clean(answer): Promise<string>           // the cleanup every Gizmate answer gets (no em dashes...)
    text.unwrap(selection): Promise<string>       // joins hard-wrapped lines of selected prose
    markdown(text): string                        // model Markdown as HTML, synchronous
    ui.answer({label?, loading?, run: (onText) => Promise<string>, followUp?: (instruction, previous, onText) => Promise<string>,
               replace?, empty?})                 // the result panel Explain uses: streams, Copy, ⌘C, Replace, follow-up field
    ui.chart({type?: 'line' | 'bars', series: [{values, color?}], height?, slots?, min?, max?, titles?}): string
                                                  // a small chart as markup: bars for counts, lines over time (DESIGN.md)
    ui.connect(toolkit, {name, why?, symbol?, into}): Promise<{connected, account}>   // the connect screen for a Composio app
        // ('gmail', 'instagram', 'twitter'...): resolves at once when it is connected, else draws DESIGN.md's gate in `into`
        // (Connect Name…, then "Finish in Your Browser") and resolves once the account is there. Draw the panel again after it
    ui.unset(error): boolean                      // a call failed because nothing is set up for it (no AI model, no key):
    ui.settings(page?)                            // ...then a gate with a button to this, Settings › Providers. ui.answer does both
    ui.uv(into): Promise                          // before `uv run --quiet x.py`: resolves once uv is installed, after a gate that
        // installs it if it is not. A new Mac has no Python, uv or Homebrew: check for any command that macOS does not ship
    ui.trouble(into, {title, text, detail?, button?, symbol?}): Promise   // a panel that cannot go on: the gate in words, the raw
        // error as detail; resolves when its button (Try Again) is pressed
    ui.gate(into, {symbol, title, text?, button?, plain?, detail?}): {button, plain}   // any other gate (sign-in steps)
    ui.dropTarget({symbol?, title, text?}): {set(options), off(stop?)}   // a page that takes files: while they are dragged over it,
        // it dims under a well saying what a drop does ('Drop to Put in Drive', where they go). on('drop') still takes the
        // files; set() changes the words, off() stops it (before sign-in). Not for drops onto one item of many (todo)
    ui.skeleton({kind?: 'rows' | 'tiles', count?, thumb?, square?, lines?}): string   // placeholders shaped like what is coming:
        // put them in your .list or grid on the press that asked (a tab, a folder, the first read), so no press waits on the old view
    ui.busy(el, on?)                              // a refresh of what is shown (search, Refresh): it stays, dimmed, until busy(el, false)
        // <span class="spinner"></span> is macOS's spinner, for a wait inside a control (in place of a Refresh button's icon)
    ui.reveal(el)                                 // fades in what replaced a skeleton, only while the page is seen
    ui.reorder(container, {items?, onMove(elements)})   // drag to reorder, as the Dock: the item lifts, the others slide aside,
        // it settles in place, a press that does not move stays a click. `items` is a selector for what moves (leave out
        // what stays put, an All button); onMove gets them in their new order, already moved: save it. Call once, on a
        // container you refill; skip refilling it while it has .g-reordering. Items of one size (a rail, tabs)
    ui.fit({max?}?)                               // makes the window (or the top panel) as tall as the page's content, up to max (540), and keeps
                                                  // it so as the page changes: call it once; past max a `flex: 1; overflow: auto` list scrolls

    // Anything else
    exec(command, {args?, cwd?, stdin?, env?, timeout?, readOnly?, private?}?): Promise<{code, stdout, stderr}>
        // zsh -c command, args as "$1" "$2"...; env: extra environment variables (hand a script a secret here);
        // cwd defaults to the gizmo folder; timeout seconds (120);
        // readOnly: true promises it changes nothing, and then it runs in a ring preview too
        // private: true keeps what it prints out of log.txt: for a command that reads the person's mail, messages or keys
    fs.read(path, {encoding?: 'utf8' | 'base64'}?): Promise<string>
    fs.write(path, data, {encoding?, append?}?): Promise<true>    // creates folders
    fs.list(path, {hidden?}?): Promise<{name, path, isDirectory, size, modified, created, added}[]>   // ms timestamps; added: Finder's Date Added
    fs.stat(path, {deep?}?): Promise<{name, path, isDirectory, size, modified, created, added} | null>   // null if nothing is there;
        // a folder's size is 0, or with deep: true all it holds, as Get Info counts it (seconds for a big folder)
    fs.put(paths, folder, {copy?}?): Promise<string[]>   // Finder's rules: same disk moves, else copies; never overwrites
    fs.move(path, to): Promise<string>            // moves or renames a file to the path to, making its folder; never overwrites ("a 2.mov"); returns where it went
    http(url, {method?, headers?, body?: string | object, file?: path, timeout?}?): Promise<{status, headers, text}>   // a request from the Mac,
        // not the page: no Origin or browser headers, for a service that refuses fetch(); an object body is sent as JSON
        // file: that file is the body, sent from disk (an upload to Drive, S3, a resumable session)
    daily('09:00', (due) => {...}, {days?: [1,2,3,4,5], catchUp?: true}?)   // runs fn every day at that local time (days: 0 Sunday);
        // a time missed while the Mac slept or Gizmate was closed runs once on wake or launch (catchUp false skips it). Lives as
        // long as the page: a resident gizmo (background or an edge)
    every('1h', fn)                               // every 45s, 30m, 1h or 1d, counted across reloads; a turn missed while the Mac
        // slept runs once on wake. For a resident gizmo
    fs.download(url, path?, {headers?}?): Promise<string>   // a file a service links to (a finished video, a picture) saved straight to disk,
        // to path or .gizmate/data/<its name>; never overwrites; returns where it went. Not through fetch + base64.
        // A path with no extension gets the one the answer's Content-Type names (.mp4, .webp, .mp3)
    fs.trash(paths): Promise<true>
    fs.remove(paths): Promise<true>               // deletes for good, only inside this gizmo's folder or a temporary folder
        // (fs.temp, screenshots, clipboard pictures); anywhere else use fs.trash
    fs.mkdir(path): Promise<path>                 // makes the folder and any missing parents
    fs.temp(): Promise<path>                      // a new empty folder for scratch files, in the Mac's temporary folder
    watch(folder, () => void): () => void         // called when the folder changes; returns unwatch
    symbols(query?, limit?): Promise<string[]>    // SF Symbol names, for an icon picker
    live.start({language?, source?: 'microphone' | 'system'}?); live.pause(); live.resume(); live.stop()
    live.setSource(source); live.setLanguage(id)  // events on 'live': {status, rows: [{source, translation}], translation, seconds, message?}

    __COMPONENT_DOCS__

    // The gizmo itself
    on('press', ({selection, option, app}) => void)   // a resident's ring button or shortcut
    on('show', () => void)                        // its panel or window opened
    on('clipboard', ({text?, image?, file?}) => void) // every copy the person makes
    on('notes', ({notes, tags}) => void)          // Gizmate's notes changed, by anyone
    on('drop', ({paths, x, y, option, tab?}) => void); on('dragover', ({x, y}) => void)  // files dropped on the page;
        // an edge tool also gets the files dropped on its button (tab: true), from Finder or from another tool on the edge
    on('live', (event) => void)
    show(options?): Promise<true>                 // an edge panel opens; a background gizmo, or a ring press, gets a window of its own:
        // at: 'pointer' (default) 'bottomRight' 'center' 'top' 'bottom', on the screen under the pointer or on screen: id (windows.screens);
        // frame: {x?, y?, width?, height?} in points from the top-left of the main display, or 'screen' to cover the whole screen;
        // level: 'top' (default: over other apps, full-screen ones too) 'overlay' (over the menu bar and the Dock too)
        //   'desktop' (on the desktop, under every window) 'wallpaper' (the desktop picture itself, under the icons:
        //   it gets no clicks, so hear them with pointer.on) 'normal' (an ordinary window, which takes the keyboard as it shows);
        // clickThrough: true passes clicks to what is under it; glass: false draws only the page, for a transparent overlay;
        // private: true keeps it out of screen sharing, recordings and screenshots, so only the person sees it.
        // It is on every Space. show() again with a place moves it
    bar([{symbol, title, onClick}]): Promise<boolean>   // a ring window's own buttons (Copy, Save) in Gizmate's bar, before
        // the pin, drawn as the bar's: never a row of them under it. false where there is no bar (an edge, a preview):
        // show them in the page then. Call again to change them; ⌘C and the like stay the page's keydown
    openWindow(page, {name?, ...show's options}?): Promise<name>   // another window of this gizmo: page is an .html in its folder
        // ('note.html?id=3'), with every gizmate call; again with the same name moves it. A sticky per note, a cover per screen.
        // It keeps no localStorage (the main page does: send it what it needs). gizmate.window is its name, null on the main page
    closeWindow(name)                             // the windows go too when the page that opened them closes or reloads
    send(to, data): Promise<true>                 // to: 'main', a window's name, or another gizmo's id (an edge or background one,
        // which has a page running); it hears on('message', ({from: {gizmo, window}, data}) => ...)
    press(id, {option?}?): Promise<true>          // runs another gizmo as its ring button would, option one of its ring choices
        // (its gizmo.json options' labels): Screenshots' Area button is press('screenshot', {option: 'Area'})
    frame(): Promise<{x, y, width, height} | null>   // its own window, where it is now; on('frame', ...) hears it moved or resized
    hide(); close(); resize(width, height); dragWindow()   // dragWindow on mousedown moves its window;
        // hide on an edge puts its panel away at once: await it before screenshot('screen') or the panel is in the picture
    setOptions(options); fileURL(path); thumbnail(path, size); symbol(name, opts)
    ```

    Drag out: give an element `data-drag-files='["/path"]'`, `data-drag-text="..."` or
    `data-drag-image="/path.png"` and dragging it carries that to Finder or any app
    (a picture goes as its file, shown as the picture). The file has to still exist.

    From outside: `open "gizmate://run/<id>?text=hello&option=Week"` (Terminal, a
    Shortcuts "Open URLs" action, a Stream Deck, a launcher, a Finder Quick Action)
    presses a gizmo as its ring button would: text is the selection, option the
    fan choice, and a resident's press event also has `url` and `query` (every
    parameter). `gizmate://show/<id>` opens its edge panel or its window; another
    gizmo does it with `gizmate.open('gizmate://show/scratchpad')`.

    Python, or any other program: write the script into the folder and run it
    with `exec`, e.g. `gizmate.exec('uv run main.py "$1"', {args: [path]})`
    (`uv` reads PEP 723 dependencies from the script itself). Run it yourself in
    your own shell before wiring it in.

    A command-line tool the person has (git, gh, op, ffmpeg, a vendor's CLI): `exec` it. That is the way,
    not a gap: Gizmate has no call of its own for each tool.

    Another app: `apps.script(source)` for apps with a scripting dictionary
    (Music, Finder, Safari, Mail, Calendar, Reminders, System Events'
    appearance). macOS asks the person once per app. To act in an app with no
    dictionary, press its controls with `ax.find` and `ax.press`, type with
    `type` and send shortcuts with `keys.press`; never click at screen
    coordinates or send keystrokes through System Events.

    ## Check your work: read .gizmate after every save

    About a second after each save Gizmate writes:

    - `.gizmate/log.txt`: the load, every console line and uncaught error, and
      every gizmate call with its arguments, result and time (what the person
      had, such as the selection or the clipboard, only by its size).
      "Not loaded: ..." means gizmo.json or index.html is wrong. A call that
      fails is "rejected: ..." and the page gets the reason; "error: ..." is
      what the page left unhandled (an exception, a rejection, console.error).
    - `.gizmate/preview.png`: the page as rendered, once it has loaded and its
      gizmate calls (llm, fetch...) have settled.

    A gizmo that lives only on the ring renders a preview with sample inputs, and
    nothing reaches the person's apps: paste, clipboard.write, notify, speak, open,
    reveal, exec (unless `readOnly`), mcp.call (unless the tool is readOnlyHint), agent, fs.write, fs.download, toast and notes changes are logged as
    "not performed" instead, and `gizmate.preview` is true. llm, fetch, fs.read and
    every reading (windows, audio, apps...) are real, so a preview shows real data:
    never put made-up samples in a gizmo for its picture. Choose
    the sample inputs with test.json:

    ```json
    { "selection": "text", "clipboard": "text", "ask": "typed answer", "files": ["/path"], "folder": "/path", "screenshot": "sample.png", "screenshotText": "text", "page": "text", "chat": "Sam: hi" }
    ```

    `screenshot` is a picture in the folder that `screenshot()` returns in the preview.

    A resident runs for real on every save; its preview.png is the panel as the
    person will see it. So its load only reads: anything that deletes, quits,
    installs, toggles, moves a window or changes a volume waits for the person
    to press for it. Read both files, fix every error, look at the picture,
    and save again until it is right.

    To change a gizmo, edit its files. To remove one, delete its folder.
    """#
}
