<div align="center">

<a href="https://gizmate.app"><img src="docs/screenshots/social-preview.png" width="1280" alt="Gizmate. 50+ Mac tools. Change any by asking. Cloud with Google Drive files and Inbox with every messenger's unread messages, beside the round buttons on the screen edges."></a>

# Gizmate

**50+ Mac tools. Change any by asking.**

Clipboard history, screenshots, a volume for every app, dictation and more,<br>
on a ring under your pointer and tabs on the screen edges.<br>
Your own Claude Code or Codex can change any of them, or make you a new one.

<a href="https://gizmate.app"><img src="https://img.shields.io/badge/Download_for_Mac-0071E3?style=for-the-badge&logo=apple&logoColor=white" alt="Download for Mac" height="40"></a>
&nbsp;
<a href="https://gizmate.app"><img src="https://img.shields.io/badge/Website-2C2C2E?style=for-the-badge" alt="Website" height="40"></a>

<a href="https://github.com/ChoiVadim/gizmate/releases"><img src="https://img.shields.io/github/v/release/ChoiVadim/gizmate?include_prereleases&filter=gizmate-*&sort=semver&style=flat-square&label=release&color=0071E3" alt="Latest release"></a>
<a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-34C759?style=flat-square" alt="MIT License"></a>
<img src="https://img.shields.io/badge/macOS-14%2B-555?style=flat-square" alt="macOS 14+">
<a href="https://github.com/ChoiVadim/gizmate/actions/workflows/macos-ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/ChoiVadim/gizmate/macos-ci.yml?branch=main&style=flat-square&label=CI" alt="CI"></a>

</div>

<br>

<p align="center"><a href="https://gizmate.app"><img src="docs/screenshots/demo.webp" width="900" alt="Clipboard and System Monitor open from the screen edges. Selected text is explained by the ring's Explain button. In Home, the agent is asked to make Explain answer like I'm five, in one sentence with an emoji, and the same button then does."></a></p>

The tools work together. Here a screenshot is taken from the left edge, its private
line blurred, and the picture dragged into a chat on the right edge (sample chats):

<p align="center"><a href="https://gizmate.app/assets/films/screenshot-to-chat.mp4"><img src="docs/screenshots/screenshot-to-chat.webp" width="900" alt="A screenshot is taken from the left screen edge, one line is blurred, an arrow is drawn, and the picture is dragged across the screen into a Telegram chat in Inbox."></a></p>

More films: [one picture through five tools](https://gizmate.app/assets/films/one-picture.mp4),
[make a picture and send it](https://gizmate.app/assets/films/generate-to-chat.mp4),
[a file to a link](https://gizmate.app/assets/films/cloud.mp4),
[everything you copied](https://gizmate.app/assets/films/clipboard.mp4),
[every message in one list](https://gizmate.app/assets/films/inbox.mp4).

## What's in the box

More than 50 tools ship with Gizmate. These 27 are on your ring and screen edges from the
first launch, the way its maker uses them; [browse all of them](Sources/Gizmate/WebGizmos),
each a folder you can read.

**17 of the 27 need no AI, no account and no key.** Explain, Rewrite, Reply, Ask
and Live use a [model](#models). Dictate is free and runs on your Mac: before macOS 26 it downloads a speech model first. Cloud, Saved Messages, Inbox and Generate
connect to a service you sign in to.

**The ring**

| Tool | What it does |
| --- | --- |
| [Explain](Sources/Gizmate/WebGizmos/explain) | Select text and get it explained in plain words, in your language. |
| [Rewrite](Sources/Gizmate/WebGizmos/rewrite) | Rewrites your draft in your own style for the app you are in, and puts it in place. |
| [Reply](Sources/Gizmate/WebGizmos/reply) | Drafts a reply to the selected message, or answers the selected question. |
| [Ask](Sources/Gizmate/WebGizmos/ask) | Ask anything about what is on your screen. It sees a screenshot and can point at the answer right on the screen. |
| [Screenshot](Sources/Gizmate/WebGizmos/screenshot) | Takes a screenshot of an area or the whole screen and shows it small at the pointer: ⌘C copies it, ⌘S saves it where macOS keeps screenshots, or pin it to the screen. |
| [Window Layout](Sources/Gizmate/WebGizmos/window-layout) | Snaps the window in front to a half, a third or the full screen, and puts it back. |
| [Color Picker](Sources/Gizmate/WebGizmos/color-picker) | Pick a color anywhere on the screen and copy it as HEX, RGB or HSL. |
| [Note](Sources/Gizmate/WebGizmos/note) | Saves the selected text as a note in one press, sorted by tag. Read and write your notes on the edge. |
| [Scan QR](Sources/Gizmate/WebGizmos/qr-from-screen) | Drag over a QR code on the screen. A link opens in the browser, anything else is copied. |
| [Dictate](Sources/Gizmate/WebGizmos/dictate) | Speak and your words are typed wherever the cursor is. Press again to stop. |
| [Live](Sources/Gizmate/WebGizmos/live) | Live subtitles in your language for what you hear, from the microphone or the Mac's own sound. |

**Left edge**

| Tool | What it does |
| --- | --- |
| [Clipboard](Sources/Gizmate/WebGizmos/clipboard) | Everything you copied: text, pictures and files. Click one to paste it again, drag it out, or pin it. |
| [Screenshots](Sources/Gizmate/WebGizmos/screenshots) | All your screenshots on the screen edge. Edit them, drag them out, or name them by what they show. |
| [Folder hub](Sources/Gizmate/WebGizmos/folder-hub) | Your favorite folders on the edge, newest files first. Drag files in and out of them. |
| [Cloud](Sources/Gizmate/WebGizmos/drive-drop) | Your Google Drive on the screen edge: browse it, drag files out to any app, or drop files in to upload them. |
| [Saved Messages](Sources/Gizmate/WebGizmos/telegram-saved) | Your Telegram Saved Messages on the screen edge. Drag files out, or drop files in to save them. |

**Top edge**

| Tool | What it does |
| --- | --- |
| [Sound](Sources/Gizmate/WebGizmos/sound) | Output and input devices, the volume, and a separate volume for every app that plays sound. |
| [Now Playing](Sources/Gizmate/WebGizmos/now-playing) | What is playing on your Mac, with its cover and play, pause and skip buttons. |
| [Task Manager](Sources/Gizmate/WebGizmos/task-manager) | Every app and process with the CPU, memory, energy, disk and network it uses, live. Quit an app or stop a process from its row. |
| [System Monitor](Sources/Gizmate/WebGizmos/system-monitor) | Temperatures, fans, battery, memory and disk at a glance, with alerts when the Mac runs hot or low. |
| [Displays](Sources/Gizmate/WebGizmos/displays) | Brightness for every screen, and the speaker volume of an external monitor. |
| [Network](Sources/Gizmate/WebGizmos/network) | Your public and local IP address, live download and upload speed, and a speed test. |
| [Shelf](Sources/Gizmate/WebGizmos/shelf) | A spot on the screen edge to drop files and text, then drag them out to any app later. |
| [Scratchpad](Sources/Gizmate/WebGizmos/scratchpad) | Tabs of notes on the screen edge that save as you type, with simple Markdown formatting. |
| [Homebrew](Sources/Gizmate/WebGizmos/homebrew) | What Homebrew has installed and what is outdated. Search, install, upgrade or remove packages. |

**Right edge**

| Tool | What it does |
| --- | --- |
| [Inbox](Sources/Gizmate/WebGizmos/inbox) | Telegram, Messages, Slack, Gmail and more in one list. Read and reply without opening each app. |
| [Generate](Sources/Gizmate/WebGizmos/generate) | Make pictures, video clips, music and speech from a description, or turn a recording into text. |

Note and Ask, from the ring, have a tab here too.

## Change one, or ask for a new one

Every tool is a small web page in `~/Gizmos`, the ones in the box included. Home is
a chat with your own Claude Code or Codex, already in that folder. Ask it for something:

- "A ring button that counts the words in what I selected."
- "Make Explain answer in Korean and shorter."
- "Keep everything I copy today on the right edge."
- "Use Claude Sonnet for the standard model and give Explain ⌃E."

It writes the files, and Gizmate reloads the tool on every save and leaves the
agent a log and a picture, so it can check its work. A tool you changed stays
yours when Gizmate updates.

This is the whole of the first request above, as the agent writes it:

```html
<!-- ~/Gizmos/word-count/gizmo.json -->
{ "name": "Word Count", "description": "Counts the words you selected.",
  "icon": "textformat.123", "place": "ring", "window": false }

<!-- ~/Gizmos/word-count/index.html -->
<script>
(async () => {
  const text = await gizmate.selection();
  const words = text.split(/\s+/).filter(Boolean).length;
  await gizmate.toast(`${words} words`);
  gizmate.close();
})();
</script>
```

### Why agents need this

An agent can write a useful tool in a few minutes. On a Mac, the hard part is
everything around it:

- **A place to live**: a button, a tab or a background job, instead of a script in a terminal.
- **A way into the Mac**: what you selected, the screen, the sound, your files, the app in front.
- **A model to think with**, on a plan you already pay for.

Gizmate has all three. `window.gizmate` reaches the selection and the clipboard, the screen (capture,
drawing, text recognition), your models, dictation and notes, files and Finder,
windows, apps, audio, displays, media, sensors and processes, other services'
MCP servers, and a headless agent of its own. The agent reads the full reference
in `~/Gizmos/README.md`, which Gizmate writes on every launch.

## Where tools live

- **The ring**: hold the shortcut or select text, and the buttons fan out
  under your pointer. Folders open more of them.
- **The edges**: move the pointer to the left, right or top edge to see its
  tabs.
- **The background**: tools that wait for something to happen, like Clean URL,
  Login Codes, which shows the code a text message or a mail brings, or Just
  Downloaded, which hands you the file that has just arrived.
- **Settings**: Ring and Edges are drawn as the ring and the screen; drag to
  arrange. Your agent can arrange them too (`~/Gizmos/layout.json`) and change
  any setting (`~/Gizmos/settings.json`).

## Models

Sign in with a plan you already pay for: Codex, Claude through your own
`claude` command, or Gemini through `agy` (Antigravity). Or add an API key
(OpenAI, Anthropic, Google, OpenRouter), or run models locally with Ollama.

Dictate has its own list, in **Settings › Dictation**, free and on your Mac: what macOS 26
has built in, Whisper, Parakeet, GigaAM (the best at Russian) and Cohere Transcribe (the best at Korean).
Or OpenAI's, with a key.
Each tool asks for a quick or a bigger model; choose both in Settings › Models.

## Install

1. Download Gizmate from [gizmate.app](https://gizmate.app), or `Gizmate-X.Y.Z.dmg` from the newest `gizmate-v` [release](https://github.com/ChoiVadim/gizmate/releases).
2. Open the DMG and drag **Gizmate.app** to **Applications**.
3. Launch it and grant the permissions onboarding asks for.

Gizmate is in beta, so expect some rough edges. [Tell us](https://github.com/ChoiVadim/gizmate/issues) when you hit one.

The app is signed with a Developer ID and notarized by Apple, for Apple Silicon and Intel. Updates
arrive through Sparkle: Gizmate checks once a day, and **Check for Updates** in
the menu bar checks now.

If you open it from the disk image or Downloads by mistake, Gizmate offers to move itself to Applications.

### First steps

Most tools work right away. Press **⌃⌥O** (or middle-click) for the ring, select text for the
button beside it, and move the pointer to a screen edge for the panels. These need one sign-in each,
and each asks when you first open it:

| For | Sign in to | How |
| --- | --- | --- |
| Explain, Rewrite, Reply, Ask | An AI model | **Settings › Providers**: your ChatGPT or Claude plan, a free model (OpenCode, Ollama), or an API key |
| Changing tools by asking | Claude Code or Codex | **Home**: Install, then Sign in |
| Cloud, and Gmail, Outlook, Slack, Instagram in Inbox | [Composio](https://composio.dev) | Press **Connect** in the tool, sign in to Composio in the browser and allow Gizmate, then sign in to the app itself |
| Generate, Place Lookup | [treg](https://treg.to) | Press **Connect treg**, sign in with Google, GitHub or an emailed code, and allow Gizmate. Calls are paid from your treg balance |
| Live | OpenAI | Paste an API key when it asks. Paid per use |
| Saved Messages, Telegram in Inbox | Telegram | Scan the QR code with your phone |

A small window beside the browser shows each step and closes by itself when it is done. Everything
connected is listed in **Settings › Providers**, where you can sign out.

**Requirements**: macOS 14 Sonoma or later. To change tools or make new ones,
Claude Code or Codex with your own plan (Gizmate can install either).

**Permissions**: Accessibility, to read what you selected and put a result back
in its place. Screen Recording, for tools that look at the screen. Microphone,
Calendar and others are asked the first time a tool needs them.

## Build from source

You need Xcode 26.

```sh
git clone https://github.com/ChoiVadim/gizmate.git gizmate && cd gizmate
swift run Gizmate    # a debug build; updates are off
swift test
```

`Scripts/build-app-bundle.sh` makes the signed `.app` and DMG.

## Contributing

New tools, fixes and ideas are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md)
first, share what you built in [Show and tell](https://github.com/ChoiVadim/gizmate/discussions/categories/show-and-tell),
and ask in [Discussions](https://github.com/ChoiVadim/gizmate/discussions).

If Gizmate is useful to you, a ⭐ helps other people find it.

## License

Gizmate is open source under the [MIT License](LICENSE).

It builds on other open-source work, each under its own license: the Home chat
is ported from [Orca](https://github.com/stablyai/orca) and
[T3 Code](https://github.com/pingdotgg/t3code) (MIT), updates come from
[Sparkle](https://github.com/sparkle-project/Sparkle), the permission guide from
[PermissionGuide](https://github.com/fcjr/PermissionGuide), Telegram from
[TDLib](https://github.com/tdlib/td), speech to text from
[transcribe.cpp](https://github.com/handy-computer/transcribe.cpp) (MIT), icons from [Phosphor](https://phosphoricons.com)
(MIT). The speech models you can download are their makers' own:
[Whisper](https://huggingface.co/openai/whisper-large-v3-turbo) by OpenAI, [GigaAM](https://huggingface.co/ai-sage) (MIT),
[Cohere Transcribe](https://huggingface.co/CohereLabs) (Apache 2.0), and
[Parakeet Ultra](https://huggingface.co/handy-computer/parakeet-ultra-gguf), Moondream's version of NVIDIA's Parakeet (CC BY 4.0).

<br>

<div align="center">

Made in Seoul.

</div>
