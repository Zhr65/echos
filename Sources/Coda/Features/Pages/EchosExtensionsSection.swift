import SwiftUI
import UniformTypeIdentifiers

/// 设置 → 扩展：本地扩展列表、文件/链接安装、启用开关与删除。
/// Echos 的扩展只做三件事：音源（保留）、播放规则（rules@1）与播放事件（events@1）。
struct EchosExtensionsSection: View {
    @ObservedObject private var store = EchosExtensionStore.shared
    @State private var showingImporter = false
    @State private var link = ""
    @State private var showingLinkPrompt = false
    @State private var errorMessage: String?
    @State private var pendingDeletion: InstalledExtension?

    private static let contentTypes: [UTType] = [.item, .data, .zip]

    var body: some View {
        Section {
            if store.extensions.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("还没有扩展")
                        .font(Theme.Typography.body.weight(.semibold))
                    Text("扩展可以监听播放事件、按规则调整播放顺序，或提供额外能力。以 echos.json + index.js 的目录打包为 .echosplugin 后安装。")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } else {
                ForEach(store.extensions) { ext in
                    extensionRow(ext)
                }
            }

            Button {
                showingImporter = true
            } label: {
                SettingsRowLabel(icon: "square.and.arrow.down.fill", title: "从文件安装",
                                 tint: Theme.accent, detail: "选择 .echosplugin 或 zip 包")
            }
            .modifier(AccountActionStyle())

            Button {
                link = ""
                showingLinkPrompt = true
            } label: {
                SettingsRowLabel(icon: "link", title: "从链接安装",
                                 tint: Color(red: 0.38, green: 0.72, blue: 0.56))
            }
            .modifier(AccountActionStyle())
        } header: {
            SettingsSectionLabel("扩展")
        } footer: {
            Text("扩展在独立的脚本环境里运行，只获得清单声明的权限（网络需另声明可访问的域名）。扩展不随账号同步，也不会随应用更新。")
        }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: Self.contentTypes) { result in
            handleImport(result)
        }
        .alert("从链接安装扩展", isPresented: $showingLinkPrompt) {
            TextField("https://", text: $link)
                .autocorrectionDisabled()
            Button("安装") {
                Task { await installFromLink() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("输入扩展包的下载地址")
        }
        .alert("扩展", isPresented: Binding(get: { errorMessage != nil },
                                        set: { if !$0 { errorMessage = nil } })) {
            Button("好", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .confirmationDialog("删除扩展？", isPresented: Binding(get: { pendingDeletion != nil },
                                                           set: { if !$0 { pendingDeletion = nil } }),
                            titleVisibility: .visible, presenting: pendingDeletion) { ext in
            Button("删除", role: .destructive) {
                store.remove(ext.id)
            }
            Button("取消", role: .cancel) {}
        } message: { ext in
            Text("将删除「\(ext.manifest.name.localized)」及其本地数据。")
        }
    }

    @ViewBuilder
    private func extensionRow(_ ext: InstalledExtension) -> some View {
        HStack(alignment: .top, spacing: Theme.Spacing.control) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(ext.manifest.name.localized)
                        .font(Theme.Typography.body.weight(.semibold))
                    Text("v\(ext.manifest.version)")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                    statusBadge(store.statuses[ext.id] ?? .idle)
                }
                if let description = ext.manifest.description?.localized, !description.isEmpty {
                    Text(description)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                }
                if let error = store.lastErrors[ext.id] {
                    Text(error)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.red)
                }
                if let author = ext.manifest.author, !author.isEmpty {
                    Text("作者：\(author)")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 0)
            Toggle("", isOn: Binding(get: { ext.isEnabled },
                                     set: { store.setEnabled(ext.id, $0) }))
                .labelsHidden()
                .tint(Theme.accent)
        }
        .contextMenu {
            Button(role: .destructive) {
                pendingDeletion = ext
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    private func statusBadge(_ status: EchosExtensionStore.Status) -> some View {
        let (color, title): (Color, String) = {
            switch status {
            case .idle: return (.secondary, String(localized: "未运行"))
            case .running: return (.green, String(localized: "运行中"))
            case .failed: return (.red, String(localized: "加载失败"))
            }
        }()
        return Text(title)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.12), in: Capsule())
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                _ = try store.install(data: data, origin: .file(url.lastPathComponent))
                Task { await self.startExtensions() }
            } catch {
                errorMessage = error.localizedDescription
            }
        case .failure(let error):
            if (error as NSError).code != NSUserCancelledError {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func installFromLink() async {
        let address = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: address), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
            errorMessage = EchosExtensionFailure.notZip.errorDescription
            return
        }
        do {
            _ = try await store.install(url: url)
            await startExtensions()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func startExtensions() async {
        await store.bootstrap()
    }
}
