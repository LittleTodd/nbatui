import AppKit
import SwiftUI

struct SettingsPanelView: View {
    @Bindable var model: MenubarModel
    @State private var draftRepoPath: String = ""

    private var validation: RepoValidation {
        BackendSupervisor.validateRepoPath(draftRepoPath)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Favourite Team")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Picker("Favourite Team", selection: $model.favoriteTeamTricode) {
                    Text("None (earliest tip-off)").tag("")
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
                Text("nbatui Repository")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    TextField("/path/to/nbatui", text: $draftRepoPath)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                        .onSubmit {
                            model.updateRepoPath(draftRepoPath)
                        }

                    Button("Choose…") {
                        chooseFolder()
                    }
                    .controlSize(.small)
                }

                if draftRepoPath.trimmingCharacters(in: .whitespacesAndNewlines) != model.repoPath {
                    HStack {
                        Spacer()
                        Button("Save Path") {
                            model.updateRepoPath(draftRepoPath)
                        }
                        .controlSize(.small)
                    }
                }

                validationStatusView
            }

            HStack {
                Spacer()
                GlassEffectContainer(spacing: 8) {
                    Button {
                        if draftRepoPath.trimmingCharacters(in: .whitespacesAndNewlines) != model.repoPath {
                            model.updateRepoPath(draftRepoPath)
                        }
                        model.showingSettings = false
                    } label: {
                        Text("Done")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                    .contentShape(.capsule)
                    .glassEffect(.regular.interactive(), in: .capsule)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .onAppear {
            draftRepoPath = model.repoPath
        }
    }

    @ViewBuilder
    private var validationStatusView: some View {
        switch validation {
        case .valid:
            Label("Backend ready (data-service/venv found)", systemImage: "checkmark.circle.fill")
                .font(.caption2)
                .foregroundStyle(.secondary)
        case .missingRepoPath:
            Label("Pick the nbatui folder to enable backend auto-start & Open nbatui.", systemImage: "folder.badge.questionmark")
                .font(.caption2)
                .foregroundStyle(.secondary)
        case .invalidRepo:
            Label("data-service/main.py not found in this folder.", systemImage: "exclamationmark.triangle")
                .font(.caption2)
                .foregroundStyle(.secondary)
        case .missingVenv:
            Label("data-service/venv is missing. Run ./setup.sh in this folder first.", systemImage: "wrench.and.screwdriver")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose nbatui Repository Folder"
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
}
