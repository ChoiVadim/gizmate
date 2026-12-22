# Gizmate — Maintainer Instructions

Loaded as project context by Claude Code: operational instructions for every
session working on Gizmate, not user-facing documentation.

## What Gizmate is (since 2026-12-03, when the web version became `main`)

Gizmate is a macOS menu-bar app with 50+ tools on a ring under the pointer, tabs
on the screen edges and in the background, and the person's own agent can change
any of them or make a new one. Vadim chose this version and asked to forget the
old one. The manifests, the MCP server, the Python worker and the closed catalog
are gone, and nothing should be built that brings them back.

- **Outside, the tools come first and the agent second** (council, 2026-12-22).
  "50+ Mac tools. Change any by asking." opens the README, the landing, GitHub's
  description and the social preview: first what works right after install, then
  that any of it can be changed, then how agents build here. "A platform for
  agents" is how we build, never how we open. Written for Mac people who already
  run Claude Code or Codex. Claims stay checkable: no paid app is named as
  replaced, and the counts (27 placed by default, 17 of those with no AI or account)
  are recounted when `WebGizmos/` or its `layout.json` changes. "50+" stands until
  there are really a hundred (Vadim, 2026-12-22): never a number we do not have yet.
- **A gizmo is a folder of web code.** `~/Gizmos/<id>/` holds `gizmo.json`
  (name, icon, place: ring/left/right/top/background/desktop or a list, options, apps)
  and `index.html`. It runs in a WKWebView with `window.gizmate` as the Mac
  (`Sources/Gizmate/Web/`). Every tool is one, the shipped ones included. A
  request never fails for a missing enum case, because the page composes what
  it needs.
- **We build components, and agents reuse them.** The product is the
  `gizmate.*` calls, and their user is the agent, which composes them into a
  gizmo for a person. A call is done when a stranger's agent finds it in the
  README and uses it right (the eval below), so its name, README entry and
  errors are written for that agent. The calls:
  - selection and the clipboard; capture, drawing, annotate, markup and OCR;
  - the model slots (`llm`, streaming) and Settings as prompt pieces (`context`);
  - page reading behind a one-time cloud consent;
  - notes, dictation, and Live's realtime session;
  - Quick Look, dragging in and out, and Finder's file rules and menu;
  - other services' MCP servers (treg, Composio...) through `mcp`, set up as
    `connections` in settings.json with a write-only key;
  - a headless agent (`agent`: the person's Claude Code or Codex with tools and
    those connections, in a folder of its own) for open work like research;
  - the system components in `Web/Components/` (windows, apps, audio,
    displays, media, menu bar, recorder, sensors, power, processes).

  A capability a request lacks becomes a new call there, never a special case in one gizmo.
- **The look is macOS's own** (Vadim, 2026-12-03; Control Center and a menu bar
  extra's menu are the reference). Gizmos are built from the kit in
  `WebGizmoAssets.css` (AppKit's Dark Mode values, the person's accent passed in
  as `--accent`), and `~/Gizmos/DESIGN.md` (`WebGizmoAssets.design`) is the guide
  an agent builds from. The main window follows System Settings: its
  settings are macOS's grouped form (`SettingsForm`), in `FlowTheme`'s AppKit colours. `mkdir /tmp/gizmate-pages` on
  the Mac that runs the tests makes `MainWindowPagesTests` draw every page there as a PNG. DESIGN.md §1-§3 say why.
- **Every remark Vadim makes goes into `Sources/Gizmate/Resources/RULES.md`, the
  same turn** (asked 2026-12-15). A correction or a decision about how a gizmo
  looks, behaves or is worded becomes one dated line in the section it belongs
  to, committed with the change it came with. Gizmate writes the file into
  `~/Gizmos/RULES.md` on every launch, and AGENTS.md and the `gizmo` skill send
  every agent to it, so his remarks ship with the app. A rule the kit draws also
  goes into the shipped DESIGN.md, and its line in RULES.md gives the number.
  Remarks about this repo (releases, commits) stay in this file.
- **Prompts live in the gizmos.** Explain, Reply, Rewrite, Gen Z, Summarize,
  Ask and Live carry their prompts in their own `index.html`, to be edited.
- **The shipped tools are the agent's examples.** They live in
  `Sources/Gizmate/WebGizmos/` and are seeded into `~/Gizmos` once (a deleted
  one is not re-seeded). Each launch then brings in our changes file by file,
  measured from the tool's `.gizmate/shipped/`: a file the person changed stays
  theirs, and when we changed it too the new version waits in `.gizmate/update/`
  for Tools (Keep Mine, Merge with Agent, Update) or their agent
  (`WebGizmoLibrary.update`, `WebGizmoUpdateTests`). A tool seeded before that
  base existed is matched against every committed version of the shipped files
  (`Resources/shipped-gizmo-history.txt`, frozen: never needs regenerating).
  Gizmate writes `README.md` (the whole API), `AGENTS.md`
  and the `gizmo` skill into the folder on every launch. `CLAUDE.md` there is
  written once and belongs to the person.
- **The agent checks its own work through files.** Every save reloads the
  gizmo and writes `.gizmate/log.txt` (every call, private values by shape
  only) and `.gizmate/preview.png`. A ring-only gizmo previews with stubbed side
  effects; its readings (and an `exec` marked `readOnly`) are real.
  `Scripts/web-gizmo-eval.py` checks whether a stranger's agent builds a request
  from the README and the shipped gizmos alone (cases in `Scripts/web-eval/cases.json`).
  Keep candidate gizmos out of `Sources/Gizmate/WebGizmos/` until they ship: a
  build seeds that folder into ~/Gizmos once, where eval agents would read them.
- **Home is the person's own agent, in the folder.** Home is a chat window
  over the person's own Claude Code or Codex in `~/Gizmos`, copied from Orca's
  native chat and T3 Code (both MIT), not a harness of ours
  (`MainWindow/Chat/`).
  - Claude speaks the Agent SDK's stdio protocol (`--input-format stream-json
    --permission-prompt-tool stdio`); Codex is `codex app-server` JSON-RPC.
    Their login, settings, skills and MCP servers apply.
  - A missing CLI is installed with the vendor's own script (T3's
    `vendorCliInstall.ts`), then signed in through the CLI's own login.
  - Live check: `GIZMATE_LIVE_CLI=1 swift test --filter AgentChatLiveTests`.
- **Placement is `~/Gizmos/layout.json`.**
  - It holds the ring slots, with folders and `"*"` for unplaced ring gizmos;
    each edge's tabs; and `off`.
  - The Ring and Edges pages (`RingPage.swift`, `EdgesPage.swift`, the ring and
    screen figures Vadim prefers) write it, and so does the agent.
  - Emptying a ring slot puts the gizmo in `off`, or `"*"` would bring it
    straight back.
  - A gizmo in `off` that no edge names does not run, background ones included.
    The shipped `WebGizmos/layout.json` is Vadim's own ring and edges, the tools
    he uses every day (asked 2026-12-21); what he does not use ships in `off`, and
    seeding a new one into an existing folder carries that into the person's layout.
  - Gizmos can be dragged into, out of and along a folder's fan.
  - `WebGizmoLayoutTests` covers the moves.
- **The agent has every setting, through `~/Gizmos/settings.json`**
  (`App/SettingsFile.swift`). Gizmate rewrites the file on any change and
  applies it when someone else saves it, through `performSettingsIntent`.
  - A refused value goes back, and the reason goes to `.gizmate/settings-error.txt`.
  - Keys are write-only: "set" or "not set".
  - A new setting is a field there, or the agent cannot reach it.
- **Subscriptions run through the person's own CLI, speed first.**
  - **Claude** is one `claude --print` per call (`LLM/ClaudeCLI.swift`, 1.3 to
    1.8 s), signed in through `claude auth login`, the same login as Home.
    Gizmate holds no Claude token. `--bare` cannot read a subscription login.
  - **Antigravity** is `agy acp` kept alive (`LLM/AntigravityCLI.swift`). It is
    text only and takes about a minute an answer on Google's side, so it is never
    put in a slot automatically.
  - **Codex** is direct HTTP, because that is 2x faster than `codex app-server` (1.3 s vs ~3 s). The login is
    the person's `codex` when it is signed in (`LLM/CodexCLI.swift`: Codex hands over a token and renews it
    itself, Gizmate never uses its refresh token), else a sign-in of Gizmate's own.
  - **A new Mac answers at once** (Vadim, 2026-12-22): Codex, then Claude Code, when either is signed in. With
    neither, the first press of a tool that needs a model offers OpenCode's free ones (`offerFreeModel`), one
    button that downloads it, says where the text goes, and lets the tool go on. Never installed unasked.
  - **Speech to text** is `SpeechSource` (`Live/SpeechModels.swift`, Settings › Dictation): macOS 26's own
    models, a downloaded one, or the person's OpenAI key. Downloaded ones run on transcribe.cpp (`SpeechEngine`),
    pinned by revision and SHA-256; adding one is a line in `SpeechModel.all`, for something the list lacks.
    To check them, put the files in `SpeechModels/` of the support folder on the mini and run `LocalTranscriptionTests`.
  - Settings › Providers shows every source in three cards by cost
    (Subscriptions; Free: Ollama on this Mac, Ollama Cloud, OpenCode; API keys:
    OpenAI, Anthropic, Gemini, OpenRouter), nothing behind "Advanced".
  - Live checks: `GIZMATE_LIVE_CLI=1 swift test --filter CLIProviderLiveTests`.

## Project at a glance

- macOS menu-bar app, Swift Package Manager, deployment target macOS 14, Swift 6 tools in Swift 5 mode.
- Bundle ID `com.gizmate.app`. GitHub repo `ChoiVadim/gizmate` (`origin`); the repo name is load-bearing, see "Names that stay".
- GitHub as `ChoiVadim`: `GH_TOKEN=$(gh auth token -u ChoiVadim) gh …`. Never `gh auth switch`.
- Sources under `Sources/Gizmate/`, one subsystem per file:
  - `App/`: the `@main` delegate in `GizmateApp.swift`, domain extensions in `GizmateApp+*.swift`, `SettingsFile.swift`, shortcuts.
  - `Web/`: the gizmo runtime: `WebGizmos` (the library, docks, `+Placement` for the ring), `WebGizmoLayout` (`layout.json`), `WebGizmoLibrary` (seeding and updates), `WebGizmoInstance`/`WebGizmoBridge` (the page and `window.gizmate`), `WebGizmoAssets` (bridge JS and the kit's CSS), `WebGizmoGuides` (the README, AGENTS.md, DESIGN.md and skill written into `~/Gizmos`), `Components/`, `Support/`.
  - `WebGizmos/`: the shipped gizmos and the default `layout.json`.
  - `LLM/`: `LLMModel.swift` (every model and job), `WritingVoice.swift` (writing styles and what the person says about themselves), model clients, the CLI runtimes and model discovery.
  - `Ring/`: the radial menu and its geometry.
  - `Dock/`: the edge docks.
  - `MainWindow/`: Home, Ring, Edges, Tools and the settings pages.
  - `Selection/`, `Panels/`, `Ask/`, `Live/`: the selection reader and screen capture, the floating button, Ask's overlays, the realtime sessions and dictation.
- Distribution: signed `.app` and universal DMG from `Scripts/build-app-bundle.sh`; in-app updates through Sparkle 2.9.1.
- Read `DESIGN.md` before UI work. Never use em dashes in UI copy, and avoid "translate/translation" in visible strings.
- Match keys by keyCode, never by characters: Vadim types in Russian and Korean layouts.

## Names that stay

This repo starts on 2026-12-22 with a clean history. What came before, Nugumi (`com.nugumi.app`) included, is in the
private `ChoiVadim/nugumi`; nothing is copied from there without looking at it for private data. These stay:

| Never change                            | Where                                    | Why                                                        |
| --------------------------------------- | ---------------------------------------- | ---------------------------------------------------------- |
| `ChoiVadim/gizmate`, the repo's name    | `Info.plist`, `release.sh`, README, site | Every published DMG and feed URL goes through it           |
| `SUPublicEDKey`                         | `Info.plist`                             | Every shipped build checks its updates against it          |
| `~/Library/Application Support/Nugumi`  | `App/GizmatePaths.swift`                 | Read once, so a Nugumi user keeps their keys               |

Cutting a release, signing, notarization, the DMG and the icon: `docs/RELEASING.md`.

## Run it

```sh
# `-x` matches the process name. `pkill -f` matches this command's own shell and kills the launch (exit 143).
pkill -x Gizmate ; swift build && swift run Gizmate
```

- After any change Vadim wants to see, restart the app this way, in the background. It is a debug build
  with Sparkle inert (`updaterController` is nil).
- `bash Scripts/build-app-bundle.sh` (`dist/Gizmate.app` and the DMG) is only for releases, for testing
  updates, and for a feature whose permissions must belong to `com.gizmate.app` rather than the shell.
- The app is shared with Vadim and with other sessions. Say so whenever you restart it.
- **Speed is measured, never felt.** `GIZMATE_PERF=out.json` (`App/PerfRun.swift`) walks the real app through a launch, the
  ring, the edges, presses, the window and rest, and `Scripts/perf/` seeds a home and runs it. Compare two release builds of
  one commit, in turns, on a quiet Mac. The ring, an edge's glass, the page last shown on it and one blank page are kept
  between uses, and a launch starts pages one a turn, so anything slow added to those paths shows there first.
- A `swift run` from inside Claude Code inherits `ANTHROPIC_*` / `CLAUDE_*`; `CLITools.environment` strips
  them before any CLI starts, and a manual probe of `claude` must too, or it measures somebody else's endpoint.
- The README's picture is `docs/screenshots/social-preview.png`; `site/assets/og.png` is the same file, and so
  is the repo's social preview in GitHub's Settings. The landing's first screen is the same desktop, live.
- **The landing's first screen runs the real tools** (Vadim, 2026-12-22: "full функционал, как в реальном приложении"; the
  page's look follows apple.com). `site/live/` is built from `WebGizmos/` by `site/scripts/live/build.py` (its docstring
  says how), and `site/assets/live.js` answers `window.gizmate` there on sample files, with the edges and the dragging.
  The ring over selected words is `site/assets/ring.js`, in the app's geometry: ✕ in the middle, the folder's second layer, the
  choices' third, and every tool in its own real window. Its answers about the page's texts are written in `TEXTS`: a changed text needs its line there.
  The gallery shows every placed tool that has a window; its pictures are `site/scripts/live/cards.py`'s, never a screenshot by hand:
  whole, cut at the end of a row, corners in the picture's own scale (Vadim, 2026-12-22: no empty space, no wrong corners).
  On the pages the logo is the flat mark with no tile, as Apple's: `mark.svg` in the dark bars, `icon.svg` in the tab, black on a light one (Vadim, 2026-12-22).
  After changing an edge or ring tool, `layout.json`'s ring or the kit, rebuild it. Then `cards.py`. Never edit `site/live/` by hand.

## History

History has to stay something you can roll back to at any commit, so:

- One task, one commit, on `main`, with an imperative subject that names the
  change (`feat(web):`, `fix(llm):`, `docs(web):` like the rest of the log).
  No "wip", no "fixes", no half-built state.
- Work happens on `main` itself: no worktrees and no branches unless Vadim
  asks for one (2026-12-21).
- A worktree branch he did ask for lands by `git rebase main` inside the worktree, then
  `git merge --ff-only <task>` on `main`, then `git worktree remove
  .worktrees/<task>` and `git branch -d <task>`, in that order and in the same
  sitting. No merge commits. A merged branch is deleted the day it merges.
- A locked screen stays dark: while it is locked nobody moves the pointer,
  clicks or takes screenshots. Pointer checks run only while input has been
  idle 15 s, and the pointer goes back where it was.

## Commit when a task is done

Every change gets committed as soon as it is made, and a big one (a feature, a
new subsystem, a behaviour change people will notice) is pushed to `origin main`
right after its commit (Vadim, 2026-12-21). No need to ask: this file is the
standing authorization. Open PRs only when asked.

```sh
git add <the files you touched> && git commit -m "Short imperative summary"
```

- **Stage by path, never `git add -A` / `git add .`.** The user edits this same
  worktree while you work, so it routinely holds unrelated user WIP. Check
  `git status` before staging; sweeping that WIP into your commit buries it under
  a message that doesn't describe it.
- Run `git diff --cached --stat` before committing. The index may already hold
  work the user staged; unstage it (`git restore --staged <path>`), commit, then
  re-stage it so their index comes back exactly as it was.
- When one file mixes your edit with someone else's, write a patch of your hunks
  alone, read it, and `git apply --cached` it. `git add -p` is interactive and
  unavailable here.
- `git commit -- <path>` takes the whole file as it is on disk, other people's
  lines included. Read `git diff <path>` first.
- A build broken by that user WIP is not a reason to skip the commit — commit
  your files and say the build is red for an unrelated reason.
- Broken build from _your_ change: fix it first. Don't commit known-broken work.
- One task, one commit. Split only when a task really did two unrelated things.
