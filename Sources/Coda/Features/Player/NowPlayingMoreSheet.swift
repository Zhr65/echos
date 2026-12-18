import SwiftUI

/// iOS 播放页「更多」面板：玻璃卡片样式，分组清晰。
/// 替代原生 Menu（截图里那套系统菜单显得简陋），保留全部原有能力：
/// 播放平台、音源优选、歌词来源、歌词时间调节、睡眠定时、专辑/歌手、分享、下载。
#if os(iOS)
struct NowPlayingMoreSheet: View {
    @EnvironmentObject private var player: PlayerService
    let track: Track
    var showsLyricsAdjustment = true
    var showsPlaybackControls = false
    var onAddToPlaylist: (() -> Void)? = nil
    var onOpenDestination: ((Destination) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var showsSleepTimer = false
    @State private var showsLyricsTiming = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    header
                    playbackSection
                    lyricsSection
                    trackSection
                    actionSection
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .background(background)
            .navigationTitle("更多操作")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var background: some View {
        ZStack {
            Color.black
            LinearGradient(colors: [Color(red: 0.12, green: 0.10, blue: 0.12), .black],
                           startPoint: .top, endPoint: .center)
        }
        .ignoresSafeArea()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                CachedAsyncImage(url: track.album.picUrl?.resizedImageURL(128)) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(.white.opacity(0.10))
                }
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(track.name)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(track.artistNames)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            EchosSoundPrintView(printValue: .of(track: track), height: 30,
                                color: Theme.accent, animated: false)
        }
        .padding(.top, 8)
    }

    // MARK: - Sections

    private var playbackSection: some View {
        sheetCard {
            if showsPlaybackControls {
                VStack(alignment: .leading, spacing: 10) {
                    sheetTitle("播放模式")
                    ForEach(PlaybackMode.allCases) { mode in
                        sheetRow(mode.title, symbol: mode.symbolName,
                                 selected: mode == PlaybackMode.current(player)) {
                            mode.apply(to: player)
                        }
                    }
                }
                sheetDivider
            }
            PlaybackPlatformMenu(track: track)
            sheetRow("音源优选", symbol: "slider.horizontal.3") {
                dismiss()
                MeteredDownloadCenter.shared.playbackSourceRequest = DownloadSourceRequest(track: track)
            }
        }
    }

    private var lyricsSection: some View {
        sheetCard {
            LyricsSourceMenu()
            if showsLyricsAdjustment {
                sheetDivider
                sheetRow("歌词时间调节", symbol: "clock.arrow.circlepath") {
                    showsLyricsTiming.toggle()
                }
                if showsLyricsTiming {
                    lyricsTiming
                }
            }
        }
    }

    private var lyricsTiming: some View {
        HStack(spacing: 10) {
            timingButton("-0.2s") { player.adjustLyricsTiming(by: -2) }
            timingButton("还原") { player.setLyricsTiming(steps: 0) }
            timingButton("+0.2s") { player.adjustLyricsTiming(by: 2) }
        }
        .padding(.vertical, 6)
        .disabled(player.lyrics?.isEmpty != false || player.currentTrack?.id != track.id)
    }

    private func timingButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var trackSection: some View {
        sheetCard {
            if track.album.id != 0 {
                sheetRow("前往专辑", symbol: "music.note.list",
                         detail: track.album.name) {
                    dismiss()
                    onOpenDestination?(.album(track.album.id))
                }
            }
            let artists = track.artists.filter { $0.id != 0 }
            if !artists.isEmpty {
                sheetRow("前往歌手", symbol: "music.mic",
                         detail: artists.map(\.name).joined(separator: " / ")) {
                    dismiss()
                    onOpenDestination?(.artist(artists[0].id))
                }
            }
        }
    }

    private var actionSection: some View {
        sheetCard {
            SleepTimerMenu(player: player)
            sheetDivider
            if let url = track.musicShareURL {
                ShareLink(item: url) {
                    Label("分享", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(.white)
                sheetDivider
            }
            TrackDownloadActions(track: track, showsIcons: true)
        }
    }

    // MARK: - Building blocks

    private func sheetCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.white.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.white.opacity(0.09), lineWidth: 0.5)
        )
        .foregroundStyle(.white)
        .tint(.white)
    }

    private var sheetDivider: some View {
        Rectangle().fill(.white.opacity(0.08)).frame(height: 0.5)
    }

    private func sheetTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white.opacity(0.45))
    }

    private func sheetRow(_ title: String, symbol: String, detail: String? = nil,
                          selected: Bool = false,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(selected ? Theme.accent : .white.opacity(0.85))
                    .frame(width: 22)
                Text(title)
                    .font(.system(size: 16))
                    .foregroundStyle(.white)
                Spacer(minLength: 8)
                if let detail {
                    Text(detail)
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(1)
                }
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// iOS 上的「更多」按钮：打开玻璃面板。
struct NowPlayingMoreMenu: View {
    @EnvironmentObject private var player: PlayerService
    let track: Track
    var tint: Color = .white
    var accessibilityID = "immersiveMoreMenu"
    var showsLyricsAdjustment = true
    var showsPlaybackControls = false
    var showsPlaybackPanels = false
    var usesPortraitStyle = true
    var onAddToPlaylist: (() -> Void)? = nil
    var onOpenDestination: ((Destination) -> Void)? = nil

    @State private var showsSheet = false

    var body: some View {
        Button {
            showsSheet = true
        } label: {
            Image(systemName: "ellipsis")
                .font(usesPortraitStyle ? .title3.weight(.semibold) : .system(size: 22, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: usesPortraitStyle ? 40 : 44, height: usesPortraitStyle ? 40 : 44)
                .contentShape(Circle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel("更多操作")
        .accessibilityIdentifier(accessibilityID)
        .sheet(isPresented: $showsSheet) {
            NowPlayingMoreSheet(
                track: track,
                showsLyricsAdjustment: showsLyricsAdjustment,
                showsPlaybackControls: showsPlaybackControls,
                onAddToPlaylist: onAddToPlaylist,
                onOpenDestination: onOpenDestination
            )
            .environmentObject(player)
        }
    }
}
#endif
