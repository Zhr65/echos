import SwiftUI

/// 探索页的「场景」入口：通勤 / 深夜 / 专注 / 运动。
/// 点一下把对应的搜索词交给搜索框。
struct ExploreScenePills: View {
    let onSelect: (String) -> Void

    private static let scenes: [(title: String, symbol: String, query: String)] = [
        ("通勤", "tram.fill", "通勤 歌单"),
        ("深夜", "moon.stars.fill", "深夜 歌单"),
        ("专注", "target", "专注 轻音乐"),
        ("运动", "figure.run", "运动 燃脂"),
    ]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Self.scenes, id: \.title) { scene in
                    Button {
                        onSelect(scene.query)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: scene.symbol)
                                .font(.system(size: 12, weight: .semibold))
                            Text(scene.title)
                                .font(.system(size: 13, weight: .medium))
                        }
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.primary.opacity(0.06), in: Capsule())
                        .overlay(Capsule().strokeBorder(.primary.opacity(0.08), lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Theme.Layout.contentInset)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("exploreScenePills")
    }
}
