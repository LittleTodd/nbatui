# nbatui menubar (macOS, SwiftUI + Liquid Glass)

Menubar-only companion to nbatui. It does NOT change the TUI or the FastAPI backend.

- Menubar title: live score of one game (`HOU 98–95 PHX · Q3 4:12`), or the next game today.
- Popover: today's games, then `Open nbatui` / `Quit`.
- Settings (gear, inside the popover): favourite-team picker (default: none) and the `nbatui` repo path.
- Title priority: favourite-team live game > earliest-tipoff live game > favourite-team scheduled game > next scheduled game > `NBA`.
- Polling: `GET http://127.0.0.1:8765/games/today` every 30 s. No backend changes needed.
- Backend: the app checks `/health` first. If the backend is already running it attaches (Quit will not kill it). If not, it spawns `<repo>/data-service/venv/bin/python3 main.py` and stops it on Quit.
- `Open nbatui`: if the backend is already up it runs `bun run start` in Terminal (so `./nbatui` does not `kill -9` port 8765); otherwise it runs `./nbatui`.

## Build (no full Xcode)

Requires macOS 26 Tahoe (Liquid Glass) and Xcode Command Line Tools only:

```sh
xcode-select --install
cd menubar
swift build -c release --arch arm64
./Scripts/bundle.sh   # produces dist/NbaTuiMenuBar.app
open dist/NbaTuiMenuBar.app
```

No `.xcodeproj`. The app is unsigned in v1: on first launch use System Settings → Privacy & Security → Open Anyway.

## Release build (GitHub Actions)

`.github/workflows/release-menubar.yml` runs on `macos-26`, builds and uploads `NbaTuiMenuBar-macos-arm64` (the `.app` + a zip). It only runs when `menubar/**` or the workflow itself changes, or on manual dispatch.

## Layout

```
menubar/
├── Package.swift                  # swift-tools 6.2, .macOS(.v26), no dependencies
├── AppBundle/Info.plist           # LSUIElement = YES (no Dock icon)
├── Scripts/bundle.sh              # assemble dist/NbaTuiMenuBar.app, ad-hoc codesign by default
└── Sources/NbaTuiMenuBar/
    ├── NbaTuiMenuBarApp.swift     # MenuBarExtra(.window) only
    ├── Models/                    # GameModels, NBATeams (static 30-team list)
    ├── Services/                  # NbaDataClient, BackendSupervisor, MenubarModel, GameTimeFormatter
    └── Views/                     # MenuBarLabel, MenuBarPanel, GameRowView, SettingsPanelView, AppKitMenuButton
```

## Icon

Menubar icon: Lucide Lab `basketball` (`Assets/lucide-lab-basketball.svg`), ISC License, Lucide Contributors.
