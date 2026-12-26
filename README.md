# 🏀 NBA-TUI
终端 NBA 观赛工具 | Terminal-based NBA viewer

![Terminal](https://img.shields.io/badge/Terminal-TUI-green) ![React](https://img.shields.io/badge/React-Ink-blue) ![Python](https://img.shields.io/badge/Python-FastAPI-yellow)

![Screenshot](src/gif/screenshot.png)


## ✨ 最近更新 | What's New

### macOS 原生菜单栏应用：`NBA Bar` (`menubar/`)
- **双色液态玻璃主题 (Dual-Mode Liquid Glass)**: 适配 macOS 26 Tahoe，内置 **Team-Tinted Prism**（深色）与 **Alpine Cobalt**（浅色）两套玻璃配色方案，支持随系统外观切换。
- **双行微型记分牌状态栏 (Micro Scoreboard)**: 状态栏实时展示单场焦点比赛比分（含极简篮球图标与 Live 指示灯），右键菜单可快速进入设置、积分榜或退出。
- **双列赛程与比赛详情 (2-Column Grid & Matchup Detail)**:
  - 双列卡片布局，倾斜队标水印、悬停光影折射与 3D 微倾、方向性级联切日动画、同步微光骨架屏。
  - 比分滚动与闪烁提示、浮动分差徽章、领先易主色调过渡、开赛前 5 分钟聚光灯、中场休息 Top Performers 走马灯、OT 加时标签对齐。
  - 详情页含横向记分牌、宿敌对决动态光效、单节势能波纹图，以及先发/替补分组的双标签完整数据表与球队对比。
  - 休赛日空球场场景（悬停滚动篮球动画）。
- **球队资料页 (Team Hub)**: 独立浮动玻璃迷你面板，查看球队概览、阵容与球队资料；近期状态圆点悬停显示比分，可从比赛详情、积分榜行或比赛卡片右键菜单进入，支持中英双语。
- **独立锚定积分榜面板 (Anchored Standings Panel)**: 一键展开东西部完整 15 队积分榜，支持手动强制刷新与比赛结束后 15 分钟自动刷新。点击球队行可在积分榜旁打开对应球队浮动面板。
- **设置面板 (Settings)**: 主队选择器（原生菜单显示队标）、中/英文语言切换（自动检测系统语言）、Broadcast / Minimal 字体主题切换、手动重启后端服务。
- **智能轮询与离线缓存 (Adaptive Polling & Local Snapshot Cache)**: 常规比赛 60s 轮询、官方 Clutch Time 自动提速至 15s（带 App Nap 防护），支持本地磁盘快照秒开并自动复用或托管后端进程。

### 数据服务增强 (`data-service/`)
- **多源兜底与熔断机制**: 新增 ESPN 比分牌兜底数据源与 stats API 熔断器，降低官方接口限流或故障影响。
- **积分榜高可用**: 改用 ESPN 主源并增加完整性校验，支持强制刷新（45s 冷却）与旧缓存降级。
- **赛程稳定性**: 赛季赛程从 NBA CDN 获取，配合旧缓存与比分回退；缩短 TBD 对阵缓存 TTL。

## 功能 | Features

### 1. 终端界面 (NBA-TUI)
- **地图视图 (Map View)**: 比赛按实际城市位置显示在 ASCII 美国地图上，进行中比赛绿色闪烁标记，支持日期切换与按纬度选择比赛。
- **比赛详情 (Game Detail)**: 按节得分表、球队数据对比、Top 10 球员表现，支持 `1-4`/`Tab` 切换 BoxScore、Live Lineups、Play-by-Play、LeadTracker。
- **特色观赛组件**:
  - 决胜时刻模式 (`z/Z` NBA RedZone 自动跳场)
  - 盲文半场投篮图 (`c` BrailleCourt™ Shot Chart & Heatmap)
  - 巨星对决格斗面板 (`d` Superstar Duel Showdown HUD)
  - 复古街机球星卡 (`v` ASCII Holographic Trading Card，`y` 复制到剪贴板)
- **球队详情中心 (Team Hub)**: 在积分榜选中球队查看完整阵容 (`Roster`)、近期战绩与排名 (`Record`)、历史荣誉 (`Info`)，并内置智能缓存。
- **动画速度调节 (Glitch Speed Control)**: 自定义故障艺术动画速度。

### 2. macOS 菜单栏应用 (`NBA Bar`)
- 无需打开终端即可实时关注比分、赛程、单场技术统计、球队资料页与东西部积分榜。
- 详见 [`menubar/README.md`](menubar/README.md)。

### 数据源 | Data Sources
- NBA Official API / NBA CDN（实时比分、赛程、球员统计）
- ESPN API（比分牌兜底、积分榜主源）
- Polymarket（预测市场赔率）

## 安装与启动 | Installation & Usage

### 终端应用 (NBA-TUI)
前置要求：Python 3.9+、Bun（或 Node.js）

```bash
git clone https://github.com/LittleTodd/nbatui.git
cd nbatui

./setup.sh          # 安装依赖（可选: --force, --auto-install-bun）
./nbatui            # 启动应用
```

### macOS 菜单栏应用 (NBA Bar)
前置要求：macOS 26 Tahoe、Xcode Command Line Tools

```bash
cd menubar
swift build -c release --arch arm64
./Scripts/bundle.sh
open "dist/NBA Bar.app"
```

也可以直接从 GitHub Actions（`release-menubar.yml`，通过 `v*` 标签触发）下载预构建的 `NBA-Bar-macos-arm64.zip`。首次打开未签名版本时，请在「系统设置 → 隐私与安全性」中点击「仍要打开」。

## 操作快捷键 | TUI Controls

| 按键 Key | 功能 Action |
|----------|-------------|
| `← / →` | 切换日期 (`t` 回到今天) |
| `↑ / ↓` | 选择比赛 (按纬度上下切换) |
| `z / Z` | 决胜时刻模式 (Clutch Mode Auto-Hop) |
| `Enter` | 查看详情 / 选择球员 |
| `1 / 2 / 3 / 4` 或 `Tab` | 详情页工作区 (BoxScore / Lineups / PBP / LeadTracker) |
| `c` | 盲文半场投篮图 (BrailleCourt™) |
| `d` | 巨星对决面板 (Superstar Duel HUD) |
| `v` | 复古街机球星卡 |
| `y` | 复制球星卡到剪贴板 (OSC 52) |
| `s` | 切换积分榜抽屉 / 文字流仅看得分 |
| `f` | 文字流仅看犯规失误 |
| `/` | 搜索球队 |
| `r` | 刷新数据 |
| `q / Esc` | 返回 / 退出 |

## 技术栈 | Tech Stack

| 组件 Component | 技术 Technology |
|----------------|-----------------|
| TUI 前端 | React + Ink, Zustand, Bun |
| macOS 菜单栏 | Swift 6.2, SwiftUI, AppKit, Liquid Glass (macOS 26) |
| 后端服务 | Python FastAPI, SQLite |
| 数据源 | `nba_api`, NBA CDN, ESPN, Polymarket |

## 项目结构 | Structure

```text
nbatui/
├── src/                    # TUI 前端 React/Ink 代码
│   ├── components/         # UI 组件 (Map, Charts, Tabs, Cards 等)
│   ├── pages/              # 页面视图
│   ├── store/              # Zustand 状态管理
│   ├── services/           # API 客户端
│   ├── data/               # 球队配色、坐标与地图数据
│   └── utils/              # 画布渲染、导航与势能检测工具
├── data-service/           # Python FastAPI 数据后端
│   ├── main.py             # FastAPI 入口
│   ├── routers/            # API 路由
│   ├── services/           # NBA / ESPN / 赛程 / 缓存 / Polymarket 服务
│   └── tests/              # Python 单元测试（供 GitHub Actions CI 使用）
├── menubar/                # macOS 原生菜单栏应用 (NBA Bar)
│   ├── Package.swift       # SwiftPM 配置
│   ├── AppBundle/          # Info.plist 与 AppIcon
│   ├── Scripts/bundle.sh   # 打包 .app 脚本
│   └── Sources/            # Models, Services, Views 与 Resources
├── .github/workflows/      # CI 与 menubar 自动打包发布流程
├── bin/cli.js              # CLI 入口
├── setup.sh                # 环境安装脚本
└── nbatui                  # 启动脚本
```

## 缓存策略 | Caching

- 已结束比赛的 boxscore 永久缓存。
- 进行中比赛使用 Live API 实时获取比分（`NBA Bar` 常规 60s / 决胜时刻 15s）。
- TBD 对阵缩短缓存 TTL；积分榜强制刷新带 45s 冷却与旧缓存回退。
- `NBA Bar` 额外提供本地磁盘快照缓存，启动时先展示缓存再后台同步。

## 开发与测试 | Development

```bash
bun run typecheck   # TypeScript 类型检查
bun run test        # Bun 本地测试（测试文件不入库）
bun run test:py     # Python 单元测试（CI 自动运行）
```

GitHub Actions (`.github/workflows/ci.yml`) 会在每次 push 和 PR 时执行 TypeScript 类型检查与 `data-service/tests/` 单元测试。

## License

MITNC-1.0 (`LicenseRef-MITNC-1.0`) — see [LICENSE](LICENSE) for full terms. Source-available MIT-style license excluding Anthropic, PBC.

> Note: Third-party assets and dependencies remain under their original licenses (e.g., Lucide Lab `basketball` icon under ISC License).
