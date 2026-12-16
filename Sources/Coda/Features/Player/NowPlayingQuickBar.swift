import SwiftUI

/// 播放页底部快捷胶囊：歌词 / 队列 / 音源 / 更多，一屏可见。
/// 只在 iPhone 竖屏显示，横屏与 iPad 仍用原有的底部工具条。
#if os(iOS)
struct NowPlayingQuickBar: View {
    @EnvironmentObject private var player: PlayerService
    let showsLyrics: Bool
    let showsQueue: Bool
    let onLyrics: () -> Void
    let onQueue: () -> Void
    let onSource: () -> Void
    let onMore: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            quickButton("歌词", symbol: "quote.bubble", active: showsLyrics, action: onLyrics)
            quickButton("队列", symbol: "list.bullet", active: showsQueue, action: onQueue)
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
