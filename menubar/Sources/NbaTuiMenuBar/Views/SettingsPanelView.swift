import AppKit
import SwiftUI

struct SettingsPanelView: View {
    @Bindable var model: MenubarModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var languageSegmentNS
    @Namespace private var fontSegmentNS
    @State private var draftRepoPath: String = ""

    private var l10n: L10n { L10n(model.appLanguage) }
    private var typography: AppTypography { AppTypography(theme: model.fontTheme, language: model.appLanguage) }

    private var cardSurfaceColor: Color {
        colorScheme == .dark
            ? Color.black.opacity(0.32)
            : Color.white.opacity(0.28)
    }

    private var rowDividerColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.09)
            : Color.primary.opacity(0.07)
    }

    private var inputWellFill: Color {
        colorScheme == .dark
            ? Color.black.opacity(0.26)
            : Color.primary.opacity(0.055)
    }

    private var inputWellBorder: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.10)
            : Color.primary.opacity(0.08)
    }

    private var validation: RepoValidation {
        BackendSupervisor.validateRepoPath(draftRepoPath)
    }

    private var selectedFavoriteTeam: NBATeam? {
        NBATeams.team(forTricode: model.favoriteTeamTricode)
    }

    private var hasUnsavedRepoPath: Bool {
        draftRepoPath.trimmingCharacters(in: .whitespacesAndNewlines) != model.repoPath
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // MARK: Display
            settingsSection(title: l10n.t("Display", "显示")) {
                VStack(alignment: .leading, spacing: 10) {
                    // Language
                    VStack(alignment: .leading, spacing: 6) {
                        fieldLabel(l10n.t("Language", "语言"))
                        glassSegmentedControl(
                            items: AppLanguage.allCases,
                            selection: $model.appLanguage,
                            namespace: languageSegmentNS,
                            idPrefix: "lang"
                        ) { $0.displayName }
                    }

                    hairlineDivider

                    // Font Style
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            fieldLabel(l10n.t("Font Style", "字体风格"))
                            Spacer(minLength: 8)
                            Text(model.fontTheme.subtitle(l10n))
                                .font(typography.ui(size: 10, weight: .regular))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        glassSegmentedControl(
                            items: AppFontTheme.allCases,
                            selection: $model.fontTheme,
                            namespace: fontSegmentNS,
                            idPrefix: "font"
                        ) { $0.displayName(l10n) }
                    }

                    hairlineDivider

                    // Favourite Team
                    VStack(alignment: .leading, spacing: 6) {
                        fieldLabel(l10n.t("Favourite Team", "主队"))
                        favoriteTeamMenu
                    }
                }
            }

            // MARK: Behavior
            settingsSection(title: l10n.t("Behavior", "行为")) {
                VStack(alignment: .leading, spacing: 10) {
                    // Compact Menubar Ticker
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l10n.t("Compact Menubar Ticker", "精简菜单栏比分"))
                                .font(typography.ui(size: 12, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text(l10n.t(
                                "Hide quarter & clock on notched displays.",
                                "在刘海屏上隐藏节次与剩余时间。"
                            ))
                            .font(typography.ui(size: 10.5, weight: .regular))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 4)

                        Toggle("", isOn: $model.compactTickerEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }

                    hairlineDivider

                    // Launch at Login
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(l10n.t("Launch at Login", "开机自启动"))
                                    .font(typography.ui(size: 12, weight: .semibold))
                                    .foregroundStyle(.primary)

                                if !model.isRunningFromAppBundle {
                                    Text(l10n.t(
                                        "Available when running from NBA Bar.app.",
                                        "仅在以 .app 方式运行时可用。"
                                    ))
                                    .font(typography.ui(size: 10.5, weight: .regular))
                                    .foregroundStyle(.secondary)
                                } else if model.launchAtLoginRequiresApproval {
                                    Text(l10n.t(
                                        "Needs approval in Login Items.",
                                        "需要在系统设置 → 登录项中允许。"
                                    ))
                                    .font(typography.ui(size: 10.5, weight: .regular))
                                    .foregroundStyle(.secondary)
                                }
                            }

                            Spacer(minLength: 4)

                            Toggle("", isOn: Binding(
                                get: { model.isLaunchAtLoginEnabled },
                                set: { model.setLaunchAtLogin($0) }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .disabled(!model.isRunningFromAppBundle)
                        }

                        if model.isRunningFromAppBundle && model.launchAtLoginRequiresApproval {
                            HStack {
                                Spacer()
                                Button(l10n.t("Open Login Items", "打开登录项")) {
                                    model.openLoginItemsSettings()
                                }
                                .buttonStyle(GlassInlinePillButtonStyle(colorScheme: colorScheme))
                            }
                        }
                    }
                }
            }

            // MARK: Backend
            settingsSection(title: l10n.t("Backend", "本地服务")) {
                VStack(alignment: .leading, spacing: 8) {
                    fieldLabel(l10n.t("Repository Path", "nbatui 仓库路径"))

                    HStack(spacing: 6) {
                        TextField("/path/to/nbatui", text: $draftRepoPath)
                            .textFieldStyle(.plain)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(inputWellFill)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(inputWellBorder, lineWidth: 1)
                            )
                            .onSubmit {
                                model.updateRepoPath(draftRepoPath)
                            }

                        if hasUnsavedRepoPath {
                            Button(l10n.t("Save", "保存")) {
                                model.updateRepoPath(draftRepoPath)
                            }
                            .buttonStyle(GlassInlinePillButtonStyle(colorScheme: colorScheme))
                        }

                        Button(l10n.t("Choose…", "选择…")) {
                            chooseFolder()
                        }
                        .buttonStyle(GlassInlinePillButtonStyle(colorScheme: colorScheme))
                    }

                    HStack(alignment: .center, spacing: 8) {
                        validationStatusView

                        Spacer(minLength: 4)

                        Button {
                            model.revealBackendLog()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.text.magnifyingglass")
                                    .font(.system(size: 10, weight: .semibold))
                                Text(l10n.t("Backend Log", "后台日志"))
                                    .font(typography.ui(size: 11, weight: .medium))
                            }
                        }
                        .buttonStyle(GlassInlinePillButtonStyle(colorScheme: colorScheme))
                        .disabled(!model.backendLogExists)
                        .opacity(model.backendLogExists ? 1.0 : 0.45)
                    }
                }
            }
        }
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

    // MARK: - Section & Field Helpers

    private func settingsSection<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(typography.ui(size: 11, weight: .semibold))
                .foregroundStyle(.primary.opacity(colorScheme == .dark ? 0.84 : 0.72))
                .padding(.horizontal, 4)

            content()
                .padding(11)
                .background(cardBackground)
                .overlay(cardBorder)
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(typography.ui(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(rowDividerColor)
            .frame(height: 0.75)
    }

    // MARK: - Glass Segmented Control (matches StandingsView)

    private func glassSegmentedControl<T: Identifiable & Equatable>(
        items: [T],
        selection: Binding<T>,
        namespace: Namespace.ID,
        idPrefix: String,
        label: @escaping (T) -> String
    ) -> some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let isSelected = selection.wrappedValue == item
                Button {
                    if reduceMotion {
                        selection.wrappedValue = item
                    } else {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            selection.wrappedValue = item
                        }
                    }
                } label: {
                    Text(label(item))
                        .font(typography.ui(size: 11.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5.5)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                    .fill(
                                        colorScheme == .dark
                                            ? Color.white.opacity(0.16)
                                            : Color.white.opacity(0.85)
                                    )
                                    .shadow(
                                        color: Color.black.opacity(colorScheme == .dark ? 0.24 : 0.08),
                                        radius: 2,
                                        x: 0,
                                        y: 1
                                    )
                                    .matchedGeometryEffect(id: "\(idPrefix)-thumb", in: namespace)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(colorScheme == .dark ? Color.black.opacity(0.26) : Color.primary.opacity(0.07))
        )
    }

    // MARK: - Favourite Team Selector

    private var favoriteTeamMenu: some View {
        Menu {
            Button {
                model.favoriteTeamTricode = ""
            } label: {
                if model.favoriteTeamTricode.isEmpty {
                    Label(l10n.t("None (earliest tip-off)", "无（按最早开球）"), systemImage: "checkmark")
                } else {
                    Text(l10n.t("None (earliest tip-off)", "无（按最早开球）"))
                }
            }

            Divider()

            ForEach(NBATeams.all) { team in
                Button {
                    model.favoriteTeamTricode = team.tricode
                } label: {
                    if team.tricode.caseInsensitiveCompare(model.favoriteTeamTricode) == .orderedSame {
                        Label("\(team.fullName) (\(team.tricode))", systemImage: "checkmark")
                    } else {
                        Text("\(team.fullName) (\(team.tricode))")
                    }
                }
            }
        } label: {
            HStack(spacing: 8) {
                if let team = selectedFavoriteTeam {
                    TeamLogoView(tricode: team.tricode, size: 17)
                    Text(team.fullName)
                        .font(typography.teamName(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(team.tricode)
                        .font(typography.ui(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(
                            Capsule()
                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06))
                        )
                } else {
                    Image(systemName: "star")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(l10n.t("None (earliest tip-off)", "无（按最早开球）"))
                        .font(typography.ui(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                    .fill(inputWellFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                    .strokeBorder(inputWellBorder, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
    }

    // MARK: - Validation Status

    @ViewBuilder
    private var validationStatusView: some View {
        switch validation {
        case .valid:
            HStack(spacing: 5) {
                Circle()
                    .fill(Color.green)
                    .frame(width: 6, height: 6)
                Text(l10n.t("Backend ready", "后台就绪"))
                    .font(typography.ui(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        case .missingRepoPath:
            Label(
                l10n.t("Select nbatui folder", "请选择 nbatui 目录"),
                systemImage: "folder.badge.questionmark"
            )
            .font(typography.ui(size: 10.5, weight: .medium))
            .foregroundStyle(.orange)
        case .invalidRepo:
            Label(
                l10n.t("data-service/main.py not found", "未找到 data-service/main.py"),
                systemImage: "exclamationmark.triangle"
            )
            .font(typography.ui(size: 10.5, weight: .medium))
            .foregroundStyle(.orange)
        case .missingVenv:
            Label(
                l10n.t("Run ./setup.sh to create venv", "请先运行 ./setup.sh 创建 venv"),
                systemImage: "wrench.and.screwdriver"
            )
            .font(typography.ui(size: 10.5, weight: .medium))
            .foregroundStyle(.orange)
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

    // MARK: - Card Surface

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

private struct GlassInlinePillButtonStyle: ButtonStyle {
    let colorScheme: ColorScheme

    func makeBody(configuration: Configuration) -> some View {
        GlassInlinePillButtonBody(configuration: configuration, colorScheme: colorScheme)
    }
}

private struct GlassInlinePillButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let colorScheme: ColorScheme
    @State private var isHovered: Bool = false

    private var fillColor: Color {
        if configuration.isPressed {
            return colorScheme == .dark ? Color.white.opacity(0.22) : Color.primary.opacity(0.14)
        }
        if isHovered {
            return colorScheme == .dark ? Color.white.opacity(0.16) : Color.white.opacity(0.75)
        }
        return colorScheme == .dark ? Color.white.opacity(0.10) : Color.white.opacity(0.50)
    }

    private var borderColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.14) : Color.white.opacity(0.70)
    }

    var body: some View {
        configuration.label
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(
                Capsule()
                    .fill(fillColor)
            )
            .overlay(
                Capsule()
                    .strokeBorder(borderColor, lineWidth: 0.75)
            )
            .contentShape(.capsule)
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeInOut(duration: 0.10), value: configuration.isPressed)
            .animation(.easeInOut(duration: 0.12), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}
