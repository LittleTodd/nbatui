# NBA Bar (macOS Menu Bar Companion)

Native macOS 26 (Tahoe) menu bar companion for `nbatui`, built with SwiftUI, AppKit, and Liquid Glass. It talks to the existing FastAPI `data-service` backend without altering the TUI.

## Features

- **Micro Scoreboard Status Bar**: Two-row live scoreboard rendered with a minimal Lucide basketball icon and live indicator. Right-click menu provides quick access to Standings, Settings, and Quit.
- **Dual-Mode Liquid Glass Themes**: Paired **Team-Tinted Prism** (dark) and **Alpine Cobalt** (light) translucent glass palettes.
- **2-Column Game Grid & Animations**:
  - Tilted home-team logo watermarks, cursor-tracking specular highlights, subtle 3D card tilt, and pin rebound / border ripple effects.
  - Directional staggered cascade when switching dates and synchronized shimmer skeleton screens.
  - Numeric score rolling, score delta badges, lead-change prism tint, 5-minute tip-off spotlight, Canvas-rendered halftime top performers marquee, and OT label alignment.
  - Off-day empty court scene with a hover-triggered rolling basketball animation.
- **Matchup Detail View**: Horizontal scoreboard, dynamic rivalry clash glow, quarter momentum wave, starter/bench grouping, two-tab full player stats, and team stats comparison. Team logos, names, and scheduled standing rows open the Team Hub.
- **Team Hub**: Compact floating glass mini-panel (~340 pt) with Overview / Roster / Franchise tabs. Overview shows recent-form W/L dots with a hover score line and a 2×2 season-rank grid. Open it from game detail, standings rows, or a game-card context menu; clicking another team updates the open panel in place.
- **Anchored Conference Standings**: Non-activating child panel aligned beneath the main popover showing all 15 teams per conference, with auto-refresh 15 minutes after games end and manual force-refresh. Clicking a team opens that club's floating Team Hub beside the standings panel.
- **Settings Panel**: Grouped liquid glass cards with a Favourite Team picker (native `NSMenu` with team logos), Chinese/English language switcher (system auto-detection), Broadcast / Minimal font theme switcher, repo path setting, and manual backend restart.
- **Adaptive Polling & Local Cache**:
  - Polls every 60 s during regular play and accelerates to 15 s during official clutch time (with App Nap guard and live boxscore sync).
  - Restores from local disk snapshot cache on launch for instant rendering.
  - Checks `/health` first to reuse a running backend; otherwise spawns `<repo>/data-service/venv/bin/python3 main.py` and manages its lifecycle with app launch/quit.

## Build (Xcode Command Line Tools only)

Requires macOS 26 Tahoe and Xcode Command Line Tools:

```sh
xcode-select --install
cd menubar
swift build -c release --arch arm64
./Scripts/bundle.sh       # produces dist/NBA Bar.app
open "dist/NBA Bar.app"
```

The app is ad-hoc signed by default: on first launch, go to **System Settings → Privacy & Security → Open Anyway**.

## Release Build (GitHub Actions)

`.github/workflows/release-menubar.yml` runs on `macos-26` when pushing a `v*` tag or via manual dispatch, producing and uploading `NBA-Bar-macos-arm64.zip`.

## Layout

```text
menubar/
├── Package.swift                  # swift-tools 6.2, .macOS(.v26), no external deps
├── AppBundle/                     # Info.plist (LSUIElement = YES) & AppIcon.icns
├── Scripts/bundle.sh              # Assemble dist/NBA Bar.app
└── Sources/NbaTuiMenuBar/
    ├── NbaTuiMenuBarApp.swift     # MenuBarExtra(.window) entry
    ├── Models/                    # GameModels, BoxScoreModels, ScoreCurveModels, TeamModels, NBATeams
    ├── Services/                  # Client, TeamHubStore, TeamHub/Standings windows, Supervisor, Cache, Themes
    ├── Views/                     # MenuBarLabel, Panel, Cards, Detail, Team Hub, Standings, Settings, Skeletons
    └── Resources/                 # Fonts, Logos (30 teams SVG), Empty-court & basketball images
```

## Icon

Menubar icon: Lucide Lab `basketball` (`Assets/lucide-lab-basketball.svg`), ISC License, Lucide Contributors.
