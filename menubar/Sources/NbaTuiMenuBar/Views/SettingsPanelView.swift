import AppKit
import SwiftUI

struct SettingsPanelView: View {
    @Bindable var model: MenubarModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var draftRepoPath: String = ""

    private var l10n: L10n { L10n(model.appLanguage) }

    private var cardSurfaceColor: Color {
        colorScheme == .dark
            ? Color.black.opacity(0.36)
            : Color.white.opacity(0.28)
    }

    private var validation: RepoValidation {
        BackendSupervisor.validateRepoPath(draftRepoPath)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.t("Language", "语言"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Picker(l10n.t("Language", "语言"), selection: $model.appLanguage) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.t("Font Style", "字体风格"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Picker(l10n.t("Font Style", "字体风格"), selection: $model.fontTheme) {
                    ForEach(AppFontTheme.allCases) { theme in
                        Text(theme.displayName(l10n)).tag(theme)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)

                Text(model.fontTheme.subtitle(l10n))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.t("Favourite Team", "主队"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Picker(l10n.t("Favourite Team", "主队"), selection: $model.favoriteTeamTricode) {
                    Text(l10n.t("None (earliest tip-off)", "无（按最早开球）")).tag("")
                    ForEach(NBATeams.all) { team in
                        Text("\(team.fullName) (\(team.tricode))")
                            .tag(team.tricode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.t("nbatui Repository", "nbatui 仓库路径"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    TextField("/path/to/nbatui", text: $draftRepoPath)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                        .onSubmit {
                            model.updateRepoPath(draftRepoPath)
                        }

                    Button(l10n.t("Choose…", "选择…")) {
                        chooseFolder()
                    }
                    .controlSize(.small)
                }

                if draftRepoPath.trimmingCharacters(in: .whitespacesAndNewlines) != model.repoPath {
                    HStack {
                        Spacer()
                        Button(l10n.t("Save Path", "保存路径")) {
                            model.updateRepoPath(draftRepoPath)
                        }
                        .controlSize(.small)
                    }
                }

                validationStatusView
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Toggle(l10n.t("Compact Menubar Ticker", "精简菜单栏比分"), isOn: $model.compactTickerEnabled)
                    .font(.caption.weight(.semibold))
                    .toggleStyle(.switch)
                    .controlSize(.small)

                Text(l10n.t(
                    "Show \"HOU 98–95 PHX\" without quarter & clock on notched displays.",
                    "在刘海屏上仅显示 \"HOU 98–95 PHX\"，隐藏节次与剩余时间。"
                ))
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Toggle(l10n.t("Launch at Login", "开机自启动"), isOn: Binding(
                    get: { model.isLaunchAtLoginEnabled },
                    set: { model.setLaunchAtLogin($0) }
                ))
                .font(.caption.weight(.semibold))
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(!model.isRunningFromAppBundle)

                if !model.isRunningFromAppBundle {
                    Text(l10n.t(
                        "Available when running from NbaTuiMenuBar.app (unavailable in swift run).",
                        "仅在以 .app 方式运行时可用（swift run 模式不支持）。"
                    ))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                } else if model.launchAtLoginRequiresApproval {
                    HStack(spacing: 8) {
                        Text(l10n.t(
                            "Needs approval in System Settings → Login Items.",
                            "需要在 系统设置 → 登录项 中允许。"
                        ))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        Spacer()
                        Button(l10n.t("Open Login Items", "打开登录项")) {
                            model.openLoginItemsSettings()
                        }
                        .controlSize(.small)
                    }
                }
            }

            Divider()

            HStack {
                Button {
                    model.revealBackendLog()
                } label: {
                    Label(l10n.t("Reveal Backend Log", "在访达中显示后台日志"), systemImage: "doc.text.magnifyingglass")
                        .font(.caption)
                }
                .controlSize(.small)
                .disabled(!model.backendLogExists)

                Spacer()
            }
        }
        .padding(12)
        .background(cardBackground)
        .overlay(cardBorder)
        .onAppear {
            draftRepoPath = model.repoPath
            model.refreshLaunchAtLoginStatus()
        }
        .onDisappear {
            let trimmed = draftRepoPath.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed != model.repoPath {
                model.updateRepoPath(trimmed)
            }
        }
    }

    @ViewBuilder
    private var validationStatusView: some View {
        switch validation {
        case .valid:
            Label(
                l10n.t("Backend ready (data-service/venv found)", "后台就绪（已找到 data-service/venv）"),
                systemImage: "checkmark.circle.fill"
            )
            .font(.caption2)
            .foregroundStyle(.secondary)
        case .missingRepoPath:
            Label(
                l10n.t(
                    "Pick the nbatui folder to enable backend auto-start & Open nbatui.",
                    "请选择 nbatui 目录以启用后台自启和打开 nbatui。"
                ),
                systemImage: "folder.badge.questionmark"
            )
            .font(.caption2)
            .foregroundStyle(.secondary)
        case .invalidRepo:
            Label(
                l10n.t(
                    "data-service/main.py not found in this folder.",
                    "该目录中未找到 data-service/main.py。"
                ),
                systemImage: "exclamationmark.triangle"
            )
            .font(.caption2)
            .foregroundStyle(.secondary)
        case .missingVenv:
            Label(
                l10n.t(
                    "data-service/venv is missing. Run ./setup.sh in this folder first.",
                    "缺少 data-service/venv，请先在该目录运行 ./setup.sh。"
                ),
                systemImage: "wrench.and.screwdriver"
            )
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = l10n.t("Choose nbatui Repository Folder", "选择 nbatui 仓库目录")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false

        if !draftRepoPath.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: (draftRepoPath as NSString).expandingTildeInPath)
        }

        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            draftRepoPath = url.path
            model.updateRepoPath(url.path)
        }
    }

    private var cardBackground: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return ZStack {
            if colorScheme == .light {
                shape.fill(.ultraThinMaterial)
            }
            shape.fill(cardSurfaceColor)
            if colorScheme == .light {
                shape.fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.24), Color.white.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        }
        .clipShape(shape)
    }

    private var cardBorder: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Group {
            if colorScheme == .light {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.65), Color.primary.opacity(0.10)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
            } else {
                shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
            }
        }
    }
}
