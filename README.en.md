[🇨🇳 中文](README.md) · [🇺🇸 English](README.en.md)

MacTools is a lightweight macOS toolbox: **everyday tools are built in, and nothing is downloaded.** Open it and use it.

## What it does

- **Mouse scroll**: Windows-style wheel direction, frame-synced smoothing. One default speed plus per-app speed multipliers — simple and straightforward.
- **Finder right-click → New File**: TXT / Markdown / JSON / Python / Shell in any folder, with automatic numbering on duplicates. Plus a ⌃⌥⌘N global hotkey and Dock right-click menu.
- **Unarchive**: zip and tar-family formats use built-in macOS tools; rar / 7z reuse locally installed `unar` / `7zz`. Nothing is bundled or downloaded. Extraction only; no compression.
- **Companion Apps**: one page detects and launches sibling apps by the same author (SkillReader, AI Mac Cleaner); if not installed, it links to GitHub Releases.

## Install

**DMG**: open it and drag `MacTools.app` into Applications. If Gatekeeper blocks the first launch, right-click the app and choose Open.

**From source**: macOS 14+ and Xcode Command Line Tools required.

```bash
./build_app.sh
open /Applications/MacTools.app
```

`build_app.sh` builds release, generates the icon and Info.plist, compiles the Finder Sync extension, signs everything with an adhoc signature, and replaces the installed app. Release gate:

```bash
./verify_self.sh
```

## Use

1. Click any of the three tools in the sidebar. Nothing to install or enable.
2. **Mouse scroll** needs a one-time Accessibility grant: open Mouse Scroll → Fix Authorization, allow MacTools in System Settings, and the app retries automatically. The pane shows a live **Event listener** status.
3. **New File**: right-click an empty Finder folder (first enable **MacToolsFinder** under New File → Open Extensions Settings; restart Finder if needed), or press **⌃⌥⌘N**, or right-click the Dock icon. The sandboxed extension only supplies the menu — the host writes the file, so no Automation grant is needed.
4. **Unarchive**: drop an archive into the window; it extracts beside the source.
5. The menu bar wrench icon opens any tool or the new-file panel. Settings toggles launch at login and menu bar / Dock icon visibility; at least one entry stays visible.
6. **Companion Apps** shows whether SkillReader / AI Mac Cleaner are installed: Open launches them, Get it jumps to GitHub. MacTools never bundles or downloads them.

> Adhoc re-signing changes the code hash while the Accessibility grant stays pinned to the old one. After a rebuild, run Fix Authorization once in Mouse Scroll and switch MacTools back on in System Settings; returning to the app rebuilds the listener automatically.

## Architecture

A single SwiftPM executable target with zero SwiftPM dependencies. Tool logic lives in `Tools/`, SwiftUI views in `UI/`, and `MacToolsApp.swift` handles the menu bar, Dock menu, hotkey, URL routing and CLI. `Providers/ScrollEngine.swift` + `ScrollSmoother.swift` own the CGEventTap / CVDisplayLink pipeline. `FinderExtension/` is a separately compiled Finder Sync extension that only supplies the right-click menu and hands the directory to the host through `mactool://newfile`.

See `docs/ARCHITECTURE.md`.

## License

MIT. Third-party licenses live in `THIRD_PARTY_LICENSES/`.
