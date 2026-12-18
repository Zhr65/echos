import SwiftUI

/// 歌单跨平台传输：本平台歌单 → 另一个已登录平台的同名新歌单。
/// 流程：读取源歌单 → 目标平台匹配 → 确认 → 创建并写入。
struct PlaylistTransferView: View {
    let sourceProvider: MusicProvider
    let playlistID: Int
    let playlistName: String

    @EnvironmentObject private var account: AccountStore
    @ObservedObject private var mode = AggregateMode.shared
    @Environment(\.openDestination) private var openDestination
    @Environment(\.dismiss) private var dismiss

    @State private var target: MusicProvider?
    @State private var session: PlaylistTransferSession?
    @State private var showAll = false
    @State private var task: Task<Void, Never>?

    private var targets: [MusicProvider] {
        mode.providers.filter { provider in
            provider != sourceProvider && account.isLoggedIn(on: provider)
                && provider.supports(.searchSongs)
                && provider.supports(.playlistCreation)
                && provider.supports(.playlistTrackAddition)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    sourceCard
                    if let session {
                        targetSection(session)
                    } else {
                        targetPicker
                    }                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }
            .background(EchosSettingsBackground())
            .navigationTitle("传输歌单")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        task?.cancel()
                        session?.cancel()
                        dismiss()
                    }
                }
            }
        }
        #if os(iOS)
        .presentationDetents([.large])
        #endif
    }

    private var sourceCard: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.accent.opacity(0.14))
                    .frame(width: 42, height: 42)
                    .overlay(PlatformMark(provider: sourceProvider, size: 20))
                VStack(alignment: .leading, spacing: 2) {
                    Text("源歌单")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(playlistName)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(EchosSettingsPalette.card))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(EchosSettingsPalette.cardStroke, lineWidth: 0.5))
    }

    private var targetPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            EchosSectionHeader("传输到")
            if targets.isEmpty {
                Text("没有其他已登录、支持新建歌单的平台")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
            } else {
                ForEach(targets) { provider in
                    Button {
                        let newSession = PlaylistTransferSession(source: sourceProvider,
                                                                 playlistID: playlistID,
                                                                 name: playlistName,
                                                                 target: provider)
                        target = provider
                        session = newSession
                    } label: {
                        HStack(spacing: 12) {
                            PlatformMark(provider: provider, size: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(provider.name + " 音乐".replacingOccurrences(of: "音乐 音乐", with: " 音乐"))
                                    .font(.system(size: 15, weight: .semibold))
                                Text("将新建一个同名歌单，逐首匹配并写入")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(EchosSettingsPalette.card))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(EchosSettingsPalette.cardStroke, lineWidth: 0.5))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func targetSection(_ session: PlaylistTransferSession) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                if let target {
                    PlatformMark(provider: target, size: 18)
                    Text(target.name)
                        .font(.system(size: 14, weight: .semibold))
                }
                Spacer(minLength: 0)
                if session.stage == .matching || session.stage == .loading || session.stage == .writing {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            Text(session.stage.title)
                .font(.system(size: 15, weight: .semibold))
            if let error = session.resultMessage {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            switch session.stage {
            case .idle:
                Button {
                    task?.cancel()
                    task = Task { await session.match() }
                } label: {
                    primaryLabel("开始匹配")
                }
                .buttonStyle(.plain)
            case .loading, .matching:
                progressBlock(session.progress, label: "匹配中 \(Int(session.progress * 100))%")
                Button {
                    session.cancel()
                    task?.cancel()
                } label: {
                    secondaryLabel("取消匹配")
                }
                .buttonStyle(.plain)
            case .matched:
                let counts = session.items.reduce(into: [PlaylistTransferItem.State: Int]()) { $0[$1.state, default: 0] += 1 }
                summary(counts, session: session)
                VStack(alignment: .leading, spacing: 6) {
                    Text("目标歌单名")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    TextField("歌单名称", text: Binding(
                        get: { session.targetPlaylistName },
                        set: { session.targetPlaylistName = $0 }))
                        .textFieldStyle(.plain)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.04)))
                }
                itemList(session)
                Button {
                    task?.cancel()
                    task = Task { await session.write() }
                } label: {
                    primaryLabel("创建并写入 \(counts[.matched, default: 0]) 首")
                }
                .buttonStyle(.plain)
                .disabled(counts[.matched, default: 0] == 0)
            case .creating, .writing:
                progressBlock(session.progress, label: "写入中 \(Int(session.progress * 100))%")
            case .finished:
                if let id = session.targetPlaylistID {
                    Button {
                        dismiss()
                        openDestination(.playlist(id))
                    } label: {
                        primaryLabel("打开新歌单")
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    dismiss()
                } label: {
                    secondaryLabel("完成")
                }
                .buttonStyle(.plain)
            case .failed(let message):
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Button {
                    task?.cancel()
                    task = Task {
                        session.stage = .idle
                        await session.match()
                    }
                } label: {
                    primaryLabel("重新匹配")
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(EchosSettingsPalette.card))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(EchosSettingsPalette.cardStroke, lineWidth: 0.5))
    }

    private func progressBlock(_ value: Double, label: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ProgressView(value: min(max(value, 0), 1))
                .tint(Theme.accent)
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private func summary(_ counts: [PlaylistTransferItem.State: Int], session: PlaylistTransferSession) -> some View {
        let items = [
            ("已匹配", counts[.matched, default: 0]),
            ("未找到", counts[.skipped, default: 0]),
            ("已有", counts[.existing, default: 0]),
            ("失败", counts[.failed, default: 0]),
        ]
        return HStack(spacing: 8) {
            ForEach(items, id: \.0) { label, value in
                VStack(spacing: 2) {
                    Text("\(value)")
                        .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                    Text(label)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.04)))
            }
        }
    }

    @ViewBuilder
    private func itemList(_ session: PlaylistTransferSession) -> some View {
        let uncertain = session.items.filter { $0.match?.quality == .uncertain || $0.state == .skipped }
        if !uncertain.isEmpty {
            let shown = showAll ? uncertain : Array(uncertain.prefix(5))
            VStack(alignment: .leading, spacing: 6) {
                Text("待确认 \(uncertain.count) 首")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                ForEach(Array(shown.enumerated()), id: \.offset) { _, item in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.sourceTrack.name)
                                .font(.system(size: 13, weight: .medium))
                                .lineLimit(1)
                            Text(item.sourceTrack.artistNames)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Text(item.match?.targetTrack?.name ?? "未找到")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                if uncertain.count > 5 {
                    Button {
                        showAll.toggle()
                    } label: {
                        Text(showAll ? "收起" : "展开全部")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.03)))
        }
    }

    private func primaryLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.accent))
    }

    private func secondaryLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.04)))
    }
}
