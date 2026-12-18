import SwiftUI

/// Echos 原创功能：声纹页。
/// 当前播放歌曲的声纹（大图、随进度点亮），下方是最近常听歌曲的声纹列表。
/// 声纹是确定性身份图案：同一首歌在任何设备、任何时间生成的声纹都一样。
struct EchosSoundPrintPage: View {
    @ObservedObject private var player = PlayerService.shared
    @ObservedObject private var stats = ListeningStatsStore.shared
    @EnvironmentObject private var account: AccountStore
    @Environment(\.openDestination) private var openDestination
    @State private var range: ListeningRange = .all
    private var phoneLayout = PhonePageLayout()

    private var tracks: [ListeningTrackStat] {
        stats.snapshot(for: range).topTracks
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let current = player.currentTrack {
                    currentCard(current)
                }
                rangePicker
                if tracks.isEmpty {
                    emptyState
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        EchosSectionHeader("常听声纹")
                        ForEach(tracks) { item in
                            row(item)
                        }
                    }
                }
                PlayerClearanceSpacer()
            }
            .padding(.horizontal, phoneLayout.contentInset)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(EchosSettingsBackground())
        .navigationTitle("声纹")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private var rangePicker: some View {
        Picker("时间范围", selection: $range) {
            ForEach(ListeningRange.allCases) { item in
                Text(item.title).tag(item)
            }
        }
        .pickerStyle(.segmented)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            EchosWaveMark(size: 46)
            Text("还没有听歌记录")
                .font(.system(size: 15, weight: .semibold))
            Text("播放一首歌后，它的声纹会出现在这里")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 180)
    }

    private func currentCard(_ track: Track) -> some View {
        let printValue = EchosSoundPrint.of(track: track)
        let duration = max(1, Double(track.durationMS) / 1000)
        let progress = player.isPlaying || player.progress > 0
            ? min(1, max(0, player.progress / duration)) : nil
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                EchosWaveMark(size: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text("正在播放")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(track.name)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Text(track.artistNames)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            EchosSoundPrintView(printValue: printValue, height: 110, color: Theme.accent,
                                progress: progress, animated: player.isPlaying)
            HStack(spacing: 12) {
                Label("\(printValue.bars.count) 条声纹", systemImage: "waveform")
                Label(track.album.name, systemImage: "opticaldisc")
                Spacer(minLength: 0)
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(EchosSettingsPalette.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(EchosSettingsPalette.cardStroke, lineWidth: 0.6)
        )
    }

    private func row(_ item: ListeningTrackStat) -> some View {
        Button {
            player.play(tracks: tracks.map(\.track), source: .playlist(item.track.id),
                        startAt: item.track)
        } label: {
            HStack(spacing: 12) {
                EchosSoundPrintView(printValue: .of(track: item.track), height: 34, color: Theme.accent)
                    .frame(width: 54)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.track.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(item.track.artistNames)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Text("\(item.playCount) 次")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(EchosSettingsPalette.card))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(EchosSettingsPalette.cardStroke, lineWidth: 0.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 资料库入口卡：显示当前歌曲的声纹缩略图。
struct EchosSoundPrintEntryCard: View {
    @ObservedObject private var player = PlayerService.shared
    @Environment(\.openDestination) private var openDestination

    var body: some View {
        Button {
            openDestination(.soundPrint)
        } label: {
            HStack(spacing: 12) {
                if let track = player.currentTrack {
                    EchosSoundPrintView(printValue: .of(track: track), height: 36, color: Theme.accent)
                        .frame(width: 56)
                } else {
                    EchosWaveMark(size: 30)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("声纹")
                        .font(.system(size: 15, weight: .semibold))
                    Text(player.currentTrack.map { "正在播放 · \($0.name)" } ?? "每首歌都有自己的一条声纹")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(EchosSettingsPalette.card))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(EchosSettingsPalette.cardStroke, lineWidth: 0.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
