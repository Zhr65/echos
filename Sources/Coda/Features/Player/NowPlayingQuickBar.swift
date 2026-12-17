import SwiftUI

/// 播放页底部快捷胶囊：歌词 / 队列 / 播放模式 / 音源 / 更多，一屏可见。
/// 播放模式只在这里出现（播放键那一行不再重复随机 / 循环按钮）。
#if os(iOS)
struct NowPlayingQuickBar: View {
    @EnvironmentObject private var player: PlayerService
    let showsLyrics: Bool
    let showsQueue: Bool
    let onLyrics: () -> Void
    let onQueue: () -> Void
    let onSource: () -> Void
    let onMore: () -> Void

    @State private var showsModePicker = false

    private var mode: PlaybackMode { PlaybackMode.current(player) }

    var body: some View {
        HStack(spacing: 0) {
            quickButton("歌词", symbol: "quote.bubble", active: showsLyrics, action: onLyrics)
            quickButton("队列", symbol: "list.bullet", active: showsQueue, action: onQueue)
            quickButton("模式", symbol: mode.symbolName, active: false) {
                showsModePicker = true
            }
            .accessibilityLabel("播放模式：\(mode.title)")
            quickButton("音源", symbol: "slider.horizontal.3", active: false, action: onSource)
            quickButton("更多", symbol: "ellipsis", active: false, action: onMore)
        }
        .padding(.horizontal, 6)
        .frame(height: 46)
        .background(
            Capsule(style: .continuous)
                .fill(.white.opacity(0.10))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 0.5)
        )
        .contentShape(Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nowPlayingQuickBar")
        .confirmationDialog("播放模式", isPresented: $showsModePicker, titleVisibility: .visible) {
            ForEach(PlaybackMode.allCases) { item in
                Button {
                    item.apply(to: player)
                    ToastCenter.shared.show("已切换：\(item.title)")
                } label: {
                    Text(item.title + (item == mode ? " ✓" : ""))
                }
            }
        } message: {
            Text(mode.description)
        }
    }

    private func quickButton(_ title: String, symbol: String, active: Bool,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .medium))
                Text(title)
                    .font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(active ? Theme.accent : Color.white.opacity(0.82))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }
}
#endif
