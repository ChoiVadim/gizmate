# Releasing Gizmate

The identifiers that must never change are in CLAUDE.md, "Names that stay".

## Cutting a release

The release flow is fully scripted. Do **not** run individual steps manually unless debugging.

```sh
source .envrc.local   # DEVELOPER_ID and NOTARIZE_PROFILE
export SPARKLE_BIN="$PWD/.build/artifacts/sparkle/Sparkle/bin"
bash Scripts/release.sh X.Y.Z             # checks, builds, signs, notarizes: about 15 minutes
bash Scripts/publish.sh X.Y.Z notes.md    # checks the DMG and CI, then tag, GitHub release, and the feed last
```

What `Scripts/release.sh` does, in order:

0. Stops at once when something is missing: uncommitted changes, a commit not on `origin/main`, the certificate, the
   notary profile (it vanished from the Keychain once, 2026-12-22, and cost a whole build), the Telegram and Sparkle keys.
1. Bumps `CFBundleShortVersionString` to the supplied version and increments `CFBundleVersion`.
2. Runs `Scripts/build-app-bundle.sh` to produce `dist/Gizmate.app` and `dist/Gizmate.dmg` (universal, signed and notarized, Sparkle.framework bundled and signed).
3. Signs the DMG via Sparkle's `sign_update` (uses the EdDSA private key in macOS Keychain).
4. Appends an `<item>` to `appcast-gizmate.xml` with `sparkle:edSignature`, length, version metadata.
5. Renames `dist/Gizmate.dmg` → `dist/Gizmate-<version>.dmg` so the URL in the appcast matches the GitHub Release asset name.

`Scripts/publish.sh` checks the DMG as a stranger's Mac would (notarization, both architectures, version, feed, EdDSA
signature), waits for CI on the commit it was built from, and pushes the feed only after the public DMG is byte for
byte this one. The tag is `gizmate-vX.Y.Z`; betas are pre-releases.

CI (`.github/workflows/macos-ci.yml`) tests every commit on `main`, and builds the app and disk image as a release does,
signed ad hoc, and starts it. It never holds a signing key: whoever could change a workflow could then sign as us.
A run that ends with "not acquired by Runner" is GitHub having no free Mac: run it again.

Step 1 goes through `PlistBuddy`, which rewrites `Resources/Info.plist` whole: it
strips every XML comment and re-sorts the keys. So do not explain anything in that
file expecting it to survive. The reasoning for the bundle ID, the feed URL and the
version reset lives here instead.

After the GitHub Release is published, all installed copies of Gizmate will see the new version on their next daily Sparkle check (or immediately when the user clicks "Check for Updates...").

## Sparkle keys

- Public key is committed to `Resources/Info.plist` as `SUPublicEDKey`. **Never** rotate this casually — every shipped build (Gizmate, Nugumi, and prior Yaku) has it baked in, and all updates must be signed with the matching private key.
- Private key lives in the maintainer's macOS Keychain (item name `https://sparkle-project.org`). It is **never** committed.
- If the private key is ever lost or compromised: generate a new pair (`./.build/artifacts/sparkle/Sparkle/bin/generate_keys`), update `SUPublicEDKey`, ship a new release manually (existing installs that haven't taken the rotation update will be stuck on the old key).

## Build script invariants

- Telegram sign-in needs `gizmate-telegram-app` in the login Keychain; without it the build only warns.
- `Scripts/build-app-bundle.sh` must remain idempotent. Running it twice should produce a clean `dist/Gizmate.app`.
- The script signs Sparkle's inner XPC services and helpers individually (Downloader.xpc, Installer.xpc, Autoupdate, Updater.app) before signing the framework wrapper, then signs the app bundle with `--options runtime`. Hardened runtime is **required** by Sparkle 2.x.
- The Sparkle framework must come from the universal `Sparkle.xcframework/macos-arm64_x86_64` slice. The script falls back to a generic `find` only if the universal slice is missing (e.g. host-arch only build).
- Designated requirement is pinned to `identifier "com.gizmate.app"` so accessibility/screen-recording permissions persist across rebuilds.
- The bundle must carry `Gizmate_Gizmate.bundle` with `WebGizmos/` (the shipped gizmos; the script asserts `WebGizmos/explain/index.html`). Never `Bundle.module`: it cannot resolve inside a shipped `.app`.

## Distribution signing modes

The build script picks the signing identity from `DEVELOPER_ID` env var. Three modes:

| Mode                     | Env vars                            | Outcome for end user                                                                                        |
| ------------------------ | ----------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| Ad-hoc (default)         | none                                | "unidentified developer" warning; right-click → Open required.                                              |
| Developer ID, no notary  | `DEVELOPER_ID`                      | Trusted by Gatekeeper but Apple notary check still pings online; first launch triggers a "verifying…" wait. |
| Developer ID + notarized | `DEVELOPER_ID` + `NOTARIZE_PROFILE` | Stapled ticket. Friend mounts DMG → drags to Applications → launches. Zero prompts, zero terminal.          |

### One-time setup for full notarization

1. Apple Developer Program enrollment ($99/yr): <https://developer.apple.com/programs/enroll/>.
2. Create a **Developer ID Application** certificate in Keychain Access (Xcode → Settings → Accounts → Manage Certificates). Note the full identity name, e.g. `Developer ID Application: Vadim Choi (XXXXXXXXXX)`.
3. Generate an app-specific password at <https://account.apple.com> → Sign-In and Security → App-Specific Passwords.
4. Store credentials in keychain so notarytool can read them non-interactively:
   ```sh
   xcrun notarytool store-credentials nugumi-notarize \
       --apple-id "you@example.com" \
       --team-id "XXXXXXXXXX" \
       --password "abcd-efgh-ijkl-mnop"
   ```
5. Save the env vars somewhere (a `.envrc`, shell rc file, or wrapper script — never committed):
   ```sh
   export DEVELOPER_ID='Developer ID Application: Vadim Choi (XXXXXXXXXX)'
   export NOTARIZE_PROFILE='nugumi-notarize'
   ```

Notarization adds 2–5 minutes per release; `xcrun notarytool submit --wait` blocks until Apple finishes. The DMG is sent twice (once for the bundled `.app`, once for the DMG container itself) so Gatekeeper can verify offline at every stage.

### Sharing the build with users

Send <https://gizmate.app>: its button always downloads the newest release from the feed. Never `/releases/latest`, which skips pre-releases.

## Beside Nugumi, the older app

macOS keys permissions and settings to the bundle ID, so a different one is the only way to install
Gizmate beside Nugumi rather than over it. What follows from that:

- **The feed is named only in `SUFeedURL`** (`Resources/Info.plist`). A `feedURLString` in
  `GizmateApp+Updates.swift` silently beats the plist, so keep that conformance empty.
- **A new install asks for permissions again and starts with empty settings.** Nothing migrates them.
- **Keys and sign-ins are carried over** by `GizmatePaths.seed`: a copy, once, of
  `~/Library/Application Support/Nugumi`, without its caches. Tools from before web gizmos come along as
  files and do not run. Checked by `SupportDirectorySeedTests`.
- Both apps can run at once and claim the same shortcuts. Say so in the notes; do not solve it in code.

## App icon

`Resources/AppIcon.icns` is generated from `Scripts/generate-icon.swift`. Regenerate after editing the renderer:

```sh
swift Scripts/generate-icon.swift Resources/AppIcon.icns
```

The DMG window's picture is `Resources/dmg-background.png`; after editing its renderer:

```sh
swift Scripts/generate-dmg-background.swift Resources/dmg-background.png
```

Where the icons sit in that window is `Resources/dmg.DS_Store`, which the build copies in. To move them, attach a
writable image named `Gizmate` holding the app, an `Applications` link and `.background/dmg-background.png`, arrange
the window in Finder, close it, and copy the volume's `.DS_Store` back.
