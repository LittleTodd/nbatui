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

    private var isValidRepo: Bool {
        if case .valid = validation { return true }
        return false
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

                    HStack(alignment: .center, spacing: 6) {
                        if model.isRestartingBackend {
                            HStack(spacing: 5) {
                                ProgressView()
                                    .controlSize(.mini)
                                Text(l10n.t("Restarting…", "重启中…"))
                                    .font(typography.ui(size: 11, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            validationStatusView
                        }

                        Spacer(minLength: 4)

                        Button {
                            Task {
                                await model.restartBackend()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 10, weight: .semibold))
                                Text(l10n.t("Restart", "重启后台"))
                                    .font(typography.ui(size: 11, weight: .medium))
                            }
                        }
                        .buttonStyle(GlassInlinePillButtonStyle(colorScheme: colorScheme))
                        .disabled(model.isRestartingBackend || !isValidRepo)
                        .opacity((model.isRestartingBackend || !isValidRepo) ? 0.45 : 1.0)
                        .help(l10n.t("Restart the local Python data service", "重启本地 Python 数据服务"))

                        Button {
                            model.revealBackendLog()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.text.magnifyingglass")
                                    .font(.system(size: 10, weight: .semibold))
                                Text(l10n.t("Log", "日志"))
                                    .font(typography.ui(size: 11, weight: .medium))
                            }
                        }
                        .buttonStyle(GlassInlinePillButtonStyle(colorScheme: colorScheme))
                        .disabled(!model.backendLogExists)
                        .opacity(model.backendLogExists ? 1.0 : 0.45)
                        .help(l10n.t("Reveal backend log in Finder", "在访达中显示后台日志"))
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
        FavoriteTeamMenuButton(
            selectedTeam: selectedFavoriteTeam,
            selectedTricode: model.favoriteTeamTricode,
            l10n: l10n,
            typography: typography,
            colorScheme: colorScheme
        ) { newTricode in
            model.favoriteTeamTricode = newTricode
        }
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

private struct FavoriteTeamMenuButton: View {
    let selectedTeam: NBATeam?
    let selectedTricode: String
    let l10n: L10n
    let typography: AppTypography
    let colorScheme: ColorScheme
    let onSelect: (String) -> Void

    @State private var anchorView: NSView?
    @State private var isHovered: Bool = false
    @State private var isPressed: Bool = false

    private var fillColor: Color {
        if isPressed {
            return colorScheme == .dark ? Color.white.opacity(0.18) : Color.primary.opacity(0.12)
        }
        if isHovered {
            return colorScheme == .dark ? Color.white.opacity(0.12) : Color.white.opacity(0.68)
        }
        return colorScheme == .dark ? Color.black.opacity(0.26) : Color.white.opacity(0.45)
    }

    private var borderColor: Color {
        if isHovered {
            return colorScheme == .dark ? Color.white.opacity(0.22) : Color.white.opacity(0.85)
        }
        return colorScheme == .dark ? Color.white.opacity(0.12) : Color.white.opacity(0.65)
    }

    var body: some View {
        Button {
            presentNativeMenu()
        } label: {
            HStack(spacing: 8) {
                if let team = selectedTeam {
                    TeamLogoView(tricode: team.tricode, size: 18)
                    Text(team.fullName)
                        .font(typography.teamName(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(team.tricode)
                        .font(typography.ui(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.07))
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
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
                    .background(
                        Circle()
                            .fill(Color.primary.opacity(isHovered ? (colorScheme == .dark ? 0.14 : 0.09) : (colorScheme == .dark ? 0.08 : 0.05)))
                    )
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                ZStack {
                    MenuAnchorAccessor { resolved in
                        if anchorView !== resolved {
                            anchorView = resolved
                        }
                    }
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(fillColor)
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .scaleEffect(isPressed ? 0.99 : 1.0)
        .animation(.easeInOut(duration: 0.12), value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
    }

    private func presentNativeMenu() {
        guard let view = anchorView else { return }
        isPressed = true
        defer { isPressed = false }

        let proxy = TeamMenuActionProxy(onSelect: onSelect)
        let menu = NSMenu(title: l10n.t("Favourite Team", "主队"))
        menu.minimumWidth = max(220, view.bounds.width)

        let noneItem = NSMenuItem(
            title: l10n.t("None (earliest tip-off)", "无（按最早开球）"),
            action: #selector(TeamMenuActionProxy.didSelectItem(_:)),
            keyEquivalent: ""
        )
        noneItem.target = proxy
        noneItem.representedObject = ""
        noneItem.state = selectedTricode.isEmpty ? .on : .off
        menu.addItem(noneItem)

        menu.addItem(.separator())

        for team in NBATeams.all {
            let item = NSMenuItem(
                title: "\(team.fullName) (\(team.tricode))",
                action: #selector(TeamMenuActionProxy.didSelectItem(_:)),
                keyEquivalent: ""
            )
            item.target = proxy
            item.representedObject = team.tricode
            item.state = team.tricode.caseInsensitiveCompare(selectedTricode) == .orderedSame ? .on : .off
            item.image = menuLogoImage(for: team.tricode)
            menu.addItem(item)
        }

        let anchorY: CGFloat = view.isFlipped ? (view.bounds.maxY + 4) : -4
        withExtendedLifetime(proxy) {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: anchorY), in: view)
        }
    }

    private func menuLogoImage(for tricode: String) -> NSImage? {
        guard let source = TeamLogoCache.image(forTricode: tricode) else { return nil }
        let srcSize = source.size
        guard srcSize.width > 0, srcSize.height > 0 else { return nil }

        let targetPt: CGFloat = 16
        let scale: CGFloat = 2
        let px = Int((targetPt * scale).rounded())
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: px,
            pixelsHigh: px,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return nil
        }

        let pointSize = NSSize(width: targetPt, height: targetPt)
        rep.size = pointSize

        let fitScale = min(targetPt / srcSize.width, targetPt / srcSize.height)
        let drawSize = NSSize(width: srcSize.width * fitScale, height: srcSize.height * fitScale)
        let drawRect = NSRect(
            x: (targetPt - drawSize.width) / 2,
            y: (targetPt - drawSize.height) / 2,
            width: drawSize.width,
            height: drawSize.height
        )

        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.current = ctx
        ctx.imageInterpolation = .high
        source.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)

        let rendered = NSImage(size: pointSize)
        rendered.addRepresentation(rep)
        return rendered
    }
}

@MainActor
private final class TeamMenuActionProxy: NSObject {
    private let onSelect: (String) -> Void

    init(onSelect: @escaping (String) -> Void) {
        self.onSelect = onSelect
    }

    @objc func didSelectItem(_ sender: NSMenuItem) {
        guard let tricode = sender.representedObject as? String else { return }
        onSelect(tricode)
    }
}

private struct MenuAnchorAccessor: NSViewRepresentable {
    let onResolve: (NSView) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        Task { @MainActor [weak view] in
            if let view {
                onResolve(view)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        Task { @MainActor [weak nsView] in
            if let nsView {
                onResolve(nsView)
            }
        }
    }
}
