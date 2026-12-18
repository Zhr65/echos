import SwiftUI

// MARK: - Echos 视觉语言：冰蓝波纹 / 玻璃卡片 / 柔和光斑

enum EchosSettingsPalette {
    static let card = Color.primary.opacity(0.045)
    static let cardStroke = Color.primary.opacity(0.06)
    static let heroColors = [
        Color(red: 0.14, green: 0.36, blue: 0.78),
        Color(red: 0.28, green: 0.55, blue: 0.95),
        Color(red: 0.52, green: 0.78, blue: 1.0),
    ]
}

/// Echos 的设置页背景：一层冷白/深蓝底 + 两团很淡的冰蓝光斑。
struct EchosSettingsBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            Theme.LikedMusic.background(colorScheme)
            RadialGradient(
                colors: [Theme.accent.opacity(colorScheme == .dark ? 0.16 : 0.13), .clear],
                center: .topTrailing, startRadius: 0, endRadius: 440
            )
            RadialGradient(
                colors: [Color(red: 0.55, green: 0.80, blue: 1.0).opacity(colorScheme == .dark ? 0.09 : 0.13), .clear],
                center: .bottomLeading, startRadius: 0, endRadius: 400
            )
        }
        .ignoresSafeArea()
    }
}

/// Echos 的应用标记：圆角玻璃底 + 三条声波（与桌面图标同一语言）。
struct EchosWaveMark: View {
    var size: CGFloat = 30
    var colors: [Color] = [
        Color(red: 0.62, green: 0.85, blue: 1.0),
        Color(red: 0.28, green: 0.56, blue: 0.96),
    ]

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
                .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            EchosWaveShape()
                .stroke(Color.white.opacity(0.94),
                        style: StrokeStyle(lineWidth: size * 0.072, lineCap: .round, lineJoin: .round))
                .padding(size * 0.18)
        }
        .frame(width: size, height: size)
        .shadow(color: colors.last?.opacity(0.45) ?? .clear, radius: size * 0.22, y: size * 0.10)
    }
}

struct EchosWaveShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let lines: CGFloat = 3
        for index in 0..<3 {
            let y = rect.minY + rect.height * (CGFloat(index) + 1) / (lines + 1)
            let amplitude = rect.height * (index == 1 ? 0.18 : 0.12)
            let width = rect.width

            func wave(from startX: CGFloat, to endX: CGFloat, base: CGFloat, up: Bool) -> (CGPoint, CGPoint, CGPoint) {
                let middle = (startX + endX) / 2
                let control1 = CGPoint(x: startX + (middle - startX) * 0.5, y: base + (up ? -amplitude : amplitude))
                let control2 = CGPoint(x: middle + (endX - middle) * 0.5, y: base + (up ? amplitude : -amplitude))
                return (control1, control2, CGPoint(x: endX, y: base))
            }

            path.move(to: CGPoint(x: rect.minX, y: y))
            let third = width / 3
            let first = wave(from: rect.minX, to: rect.minX + third, base: y, up: true)
            path.addCurve(to: first.2, control1: first.0, control2: first.1)
            let second = wave(from: rect.minX + third, to: rect.minX + third * 2, base: y, up: false)
            path.addCurve(to: second.2, control1: second.0, control2: second.1)
            let thirdWave = wave(from: rect.minX + third * 2, to: rect.maxX, base: y, up: true)
            path.addCurve(to: thirdWave.2, control1: thirdWave.0, control2: thirdWave.1)
        }
        return path
    }
}

/// 设置页的分组标题：一个小波纹点 + 标题，不加系统大写。
struct EchosSectionHeader: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(LinearGradient(colors: [Color(red: 0.62, green: 0.85, blue: 1.0), Theme.accentDeep],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 6, height: 6)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .textCase(nil)
        .accessibilityAddTraits(.isHeader)
        .padding(.horizontal, 8)
    }
}

/// 设置行：渐变圆角图标块 + 标题 + 说明。
struct EchosRowLabel: View {
    let icon: String
    let title: LocalizedStringKey
    var tint: Color = Theme.accent
    var detail: LocalizedStringKey?

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.55)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 34, height: 34)
                .overlay(
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                )
                .shadow(color: tint.opacity(0.30), radius: 5, y: 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.primary)
                if let detail {
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

extension View {
    /// 把设置里的某一行做成一张独立的玻璃胶囊卡。
    func echosSettingsRow(horizontal: CGFloat = 16, vertical: CGFloat = 12) -> some View {
        self
            .padding(.horizontal, horizontal)
            .padding(.vertical, vertical)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(EchosSettingsPalette.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(EchosSettingsPalette.cardStroke, lineWidth: 0.5)
            )
            .listRowInsets(EdgeInsets(top: 3, leading: 16, bottom: 3, trailing: 16))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

// MARK: - 设置首页主视觉

struct EchosSettingsHero: View {
    @EnvironmentObject private var account: AccountStore
    @ObservedObject private var stats = ListeningStatsStore.shared
    @ObservedObject private var aggregate = AggregateMode.shared
    private let info = AppAboutInfo()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                EchosWaveMark(size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Echos")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("把声音，装进自己的空间")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.72))
                }
                Spacer(minLength: 8)
                Text("v\(info.version) (\(info.build))")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.86))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.16), in: Capsule())
            }

            HStack(spacing: 8) {
                chip(icon: "dot.radiowaves.left.and.right", text: account.provider.name)
                chip(icon: "clock", text: "收听 \(ListeningFormat.hours(stats.snapshot.totalSeconds)) 小时")
                if aggregate.providers.count > 0 {
                    chip(icon: "square.stack.3d.up.fill", text: "\(aggregate.providers.count) 个平台")
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(.white.opacity(0.16), lineWidth: 0.75)
        )
        .shadow(color: Color(red: 0.16, green: 0.38, blue: 0.78).opacity(0.30), radius: 18, y: 10)
    }

    private var background: some View {
        ZStack {
            LinearGradient(colors: EchosSettingsPalette.heroColors,
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [.white.opacity(0.20), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 220)
            EchosWaveShape()
                .stroke(.white.opacity(0.10), lineWidth: 22)
                .frame(width: 300, height: 120)
                .rotationEffect(.degrees(-12))
                .offset(x: 90, y: 54)
                .clipped()
        }
    }

    private func chip(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
        }
        .foregroundStyle(.white.opacity(0.92))
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.white.opacity(0.14), in: Capsule())
    }
}

// MARK: - 网格密度选择

struct EchosGridDensityControl: View {
    @ObservedObject private var density = LibraryGridDensity.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            EchosRowLabel(icon: "square.grid.2x2.fill", title: "歌单网格",
                          tint: Color(red: 0.42, green: 0.60, blue: 0.95),
                          detail: "音乐库的封面密度")
            VStack(spacing: 8) {
                ForEach(LibraryGridDensity.Density.allCases) { option in
                    optionRow(option)
                }
            }
        }
        .echosSettingsRow()
    }

    private func optionRow(_ option: LibraryGridDensity.Density) -> some View {
        let selected = density.density == option
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) { density.density = option }
        } label: {
            HStack(spacing: 12) {
                densityPreview(option)
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title)
                        .font(.system(size: 15, weight: .semibold))
                    Text(option == .comfortable ? "大封面，留白从容" : "一屏更多歌单，翻找更快")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(selected ? Theme.accent : Color.secondary.opacity(0.4))
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected ? Theme.accent.opacity(0.12) : Color.primary.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(selected ? Theme.accent.opacity(0.55) : .clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func densityPreview(_ option: LibraryGridDensity.Density) -> some View {
        let count = option == .comfortable ? 2 : 3
        let cellWidth: CGFloat = option == .comfortable ? 18 : 11
        let cellHeight: CGFloat = option == .comfortable ? 15 : 11
        return VStack(spacing: 3) {
            ForEach(0..<2, id: \.self) { _ in
                HStack(spacing: 3) {
                    ForEach(0..<count, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: option == .comfortable ? 4 : 2.5, style: .continuous)
                            .fill(Theme.accent.opacity(0.42))
                            .frame(width: cellWidth, height: cellHeight)
                    }
                }
            }
        }
        .frame(width: 50, height: 36)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

// MARK: - 外观选择

struct EchosAppearanceControl: View {
    @EnvironmentObject private var settings: SettingsManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            EchosRowLabel(icon: "circle.lefthalf.filled", title: "外观",
                          tint: Color(red: 0.42, green: 0.55, blue: 0.95),
                          detail: "跟随系统，或固定浅色 / 深色")
            HStack(spacing: 8) {
                ForEach(AppAppearance.allCases) { option in
                    let selected = settings.appearance == option
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { settings.appearance = option }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: symbol(option))
                                .font(.system(size: 12, weight: .semibold))
                            Text(option.displayName)
                                .font(.system(size: 13, weight: .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(selected ? Color.white : Color.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.primary.opacity(0.05)))
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                }
            }
        }
        .echosSettingsRow()
    }

    private func symbol(_ option: AppAppearance) -> String {
        switch option {
        case .auto: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }
}

// MARK: - 菜单行

struct EchosMenuItem<Value: Hashable>: Identifiable {
    let id = UUID()
    let title: String
    let value: Value
    var symbol: String = "checkmark"
}

struct EchosMenuRow<Value: Hashable>: View {
    let icon: String
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    var tint: Color = Theme.accent
    @Binding var selection: Value
    let options: [EchosMenuItem<Value>]

    private var currentTitle: String {
        options.first { $0.value == selection }?.title ?? ""
    }

    var body: some View {
        Menu {
            ForEach(options) { option in
                Button {
                    selection = option.value
                } label: {
                    if option.value == selection {
                        Label(option.title, systemImage: "checkmark")
                    } else {
                        Text(option.title)
                    }
                }
            }
        } label: {
            HStack(spacing: 12) {
                EchosRowLabel(icon: icon, title: title, tint: tint, detail: detail)
                Text(currentTitle)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.accent)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .buttonStyle(.plain)
        .echosSettingsRow()
        .accessibilityValue(currentTitle)
    }
}

// MARK: - 开关行

struct EchosToggleRow: View {
    @Binding var isOn: Bool
    let icon: String
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    var tint: Color = Theme.accent

    var body: some View {
        Toggle(isOn: $isOn) {
            EchosRowLabel(icon: icon, title: title, tint: tint, detail: detail)
        }
        .tint(Theme.accent)
        .echosSettingsRow()
    }
}

// MARK: - Echos 排行榜

/// Echos 自己的排行榜设计：玻璃卡槽 + 冠军/亚军/季军分层，其余为列表。
struct EchosRankingShelf: View {
    @EnvironmentObject private var account: AccountStore
    @ObservedObject private var aggregate = AggregateMode.shared
    @ObservedObject private var model = HomeViewModel.aggregateToplists
    @Environment(\.openDestination) private var openDestination
    @State private var selectedProvider: MusicProvider?

    private var providers: [MusicProvider] {
        aggregate.browsingProviders.filter { $0.supports(.toplists) }
    }

    private var activeProvider: MusicProvider? {
        if let selectedProvider, providers.contains(selectedProvider) { return selectedProvider }
        return providers.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if let provider = activeProvider {
                content(provider: provider)
            } else {
                Text("登录任意平台后查看排行榜")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 90)
            }
        }
        .task(id: providers) { await model.loadToplists(of: providers) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                EchosWaveMark(size: 28,
                              colors: [Color(red: 0.68, green: 0.88, blue: 1.0), Color(red: 0.24, green: 0.50, blue: 0.94)])
                VStack(alignment: .leading, spacing: 1) {
                    Text("声浪榜")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                    Text("每一座城市，都有一首正在上升的歌")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 6)
                Button {
                    openDestination(.toplists)
                } label: {
                    HStack(spacing: 3) {
                        Text("全部")
                            .font(.system(size: 12, weight: .semibold))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Theme.accent.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("查看全部排行榜")
            }
            if providers.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(providers) { provider in
                            let active = provider == activeProvider
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) { selectedProvider = provider }
                            } label: {
                                HStack(spacing: 5) {
                                    PlatformMark(provider: provider, size: 14)
                                    Text(provider.shortName)
                                        .font(.system(size: 12, weight: active ? .semibold : .regular))
                                }
                                .foregroundStyle(active ? Color.primary : Color.secondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule().fill(active ? Theme.accent.opacity(0.18) : Color.primary.opacity(0.05))
                                )
                                .overlay(
                                    Capsule().strokeBorder(active ? Theme.accent.opacity(0.45) : .clear, lineWidth: 0.8)
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(active ? [.isSelected] : [])
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 2)
    }

    @ViewBuilder
    private func content(provider: MusicProvider) -> some View {
        let charts = model.toplistsByProvider[provider] ?? []
        let top = Array(charts.prefix(3))
        let rest = Array(charts.dropFirst(3))
        if charts.isEmpty {
            if model.failedToplistProviders.contains(provider) {
                HStack(spacing: 10) {
                    Text("排行榜暂时没有加载出来").font(.system(size: 13)).foregroundStyle(.secondary)
                    Button("重试") { Task { await model.loadToplists(of: providers, force: true) } }
                        .font(.system(size: 13, weight: .semibold))
                }
                .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 90)
            }
        } else {
            VStack(spacing: 12) {
                if let champion = top.first {
                    EchosChartHero(chart: champion, rank: 1, provider: provider) {
                        openDestination(.playlist(champion.id))
                    }
                    .task { await model.loadToplistTracks(id: champion.id) }
                }
                if top.count > 1 {
                    HStack(spacing: 12) {
                        ForEach(Array(top.dropFirst().enumerated()), id: \.element.id) { index, chart in
                            EchosChartSideCard(chart: chart, rank: index + 2, provider: provider) {
                                openDestination(.playlist(chart.id))
                            }
                            .task { await model.loadToplistTracks(id: chart.id) }
                        }
                    }
                }
                if !rest.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(Array(rest.enumerated()), id: \.element.id) { index, chart in
                            EchosChartRow(chart: chart, rank: index + 4, provider: provider) {
                                openDestination(.playlist(chart.id))
                            }
                            .task { await model.loadToplistTracks(id: chart.id) }
                        }
                    }
                }
            }
        }
    }
}

private struct EchosChartArtwork: View {
    let chart: ToplistItem
    var side: CGFloat

    var body: some View {
        PlaylistArtwork(coverURL: chart.coverImgUrl?.resizedImageURL(Int(side * 2)), playlistID: chart.id)
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: side * 0.20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: side * 0.20, style: .continuous)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 0.6)
            )
    }
}

private func echosTopline(_ chart: ToplistItem, provider: MusicProvider) -> String {
    [provider.shortName, chart.updateFrequency].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
}

private struct EchosChartHero: View {
    let chart: ToplistItem
    let rank: Int
    let provider: MusicProvider
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            ZStack(alignment: .bottomLeading) {
                EchosChartArtwork(chart: chart, side: 320)
                    .frame(maxWidth: .infinity)
                    .frame(height: 190)
                    .clipped()
                LinearGradient(colors: [.clear, .black.opacity(0.62)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("NO.1")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.white.opacity(0.22), in: Capsule())
                        Text(echosTopline(chart, provider: provider))
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.82))
                    }
                    Text(chart.name)
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .padding(14)
            }
            .frame(height: 190)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(.white.opacity(0.16), lineWidth: 0.8)
            )
            .shadow(color: .black.opacity(0.16), radius: 12, y: 6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("第 1 名，\(chart.name)")
    }
}

private struct EchosChartSideCard: View {
    let chart: ToplistItem
    let rank: Int
    let provider: MusicProvider
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .topLeading) {
                    EchosChartArtwork(chart: chart, side: 150)
                        .frame(maxWidth: .infinity)
                        .frame(height: 110)
                        .clipped()
                    Text("#\(rank)")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(.black.opacity(0.42), in: Capsule())
                        .padding(6)
                }
                Text(chart.name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .foregroundStyle(.primary)
                Text(echosTopline(chart, provider: provider))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(EchosSettingsPalette.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(EchosSettingsPalette.cardStroke, lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("第 \(rank) 名，\(chart.name)")
    }
}

private struct EchosChartRow: View {
    let chart: ToplistItem
    let rank: Int
    let provider: MusicProvider
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Text("\(rank)")
                    .font(.system(size: 14, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(rank <= 3 ? Theme.accent : Color.secondary)
                    .frame(width: 24, alignment: .center)
                EchosChartArtwork(chart: chart, side: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(chart.name)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    Text(echosTopline(chart, provider: provider))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(EchosSettingsPalette.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(EchosSettingsPalette.cardStroke, lineWidth: 0.5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("第 \(rank) 名，\(chart.name)")
    }
}


struct EchosPlaybackSettingsPage: View {
    @ObservedObject private var visuals = PlayerVisualSettings.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("播放页皮肤")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 20)
                skinPicker
                    .padding(.horizontal, 16)

                VStack(alignment: .leading, spacing: 6) {
                    Text("动态与节拍")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 20)
                    EchosMenuRow(icon: "aqi.medium", title: "流体背景",
                                 detail: "背景随封面色彩流动",
                                 selection: $visuals.fluid,
                                 options: effectOptions)
                    EchosMenuRow(icon: "waveform.path.ecg", title: "节拍响应",
                                 detail: "流体与封面随低频节奏起伏",
                                 tint: Color(red: 0.36, green: 0.72, blue: 0.60),
                                 selection: $visuals.beat,
                                 options: effectOptions)
                    EchosMenuRow(icon: "sparkles", title: "封面舞台动效",
                                 detail: "封面呼吸、高光与随拍缩放",
                                 tint: Color(red: 0.62, green: 0.48, blue: 0.95),
                                 selection: $visuals.coverMotion,
                                 options: effectOptions)
                    EchosMenuRow(icon: "photo.stack", title: "动态封面",
                                 detail: "为支持的歌曲启用动态封面",
                                 tint: Color(red: 0.95, green: 0.62, blue: 0.24),
                                 selection: $visuals.dynamicCover,
                                 options: effectOptions)
                    Text("「自动」会在系统开启减弱动态效果或设备进入低电量模式时自动关闭动效，其余情况正常播放。")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 20)
                        .padding(.top, 4)
                    if reduceMotion {
                        Text("系统已开启「减弱动态效果」，自动模式下动效不会播放")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 20)
                    }
                }
            }
            .padding(.vertical, 16)
        }
        .background(EchosSettingsBackground())
        .navigationTitle("播放页与动效")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private var effectOptions: [EchosMenuItem<PlayerEffectMode>] {
        PlayerEffectMode.allCases.map { mode in
            EchosMenuItem(title: mode.title, value: mode)
        }
    }

    private var skinPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(PlayerVisualStyle.allCases) { style in
                    let selected = visuals.style == style
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { visuals.style = style }
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(LinearGradient(colors: skinColors(style),
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 136, height: 74)
                                .overlay(
                                    Image(systemName: style.symbol)
                                        .font(.system(size: 24, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.92))
                                )
                                .overlay(alignment: .topTrailing) {
                                    if selected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 18))
                                            .foregroundStyle(.white, Theme.accent)
                                            .padding(8)
                                    }
                                }
                            Text(style.title)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text(style.subtitle)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(width: 156, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(EchosSettingsPalette.card)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(selected ? Theme.accent.opacity(0.7) : EchosSettingsPalette.cardStroke,
                                              lineWidth: selected ? 1.2 : 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private func skinColors(_ style: PlayerVisualStyle) -> [Color] {
        switch style {
        case .fluid:
            return [Color(red: 0.16, green: 0.38, blue: 0.72), Color(red: 0.42, green: 0.70, blue: 0.98)]
        case .aurora:
            return [Color(red: 0.12, green: 0.42, blue: 0.44), Color(red: 0.36, green: 0.74, blue: 0.86), Color(red: 0.62, green: 0.50, blue: 0.94)]
        case .minimal:
            return [Color(white: 0.12), Color(white: 0.26)]
        case .lyricFocus:
            return [Color(red: 0.20, green: 0.18, blue: 0.30), Color(red: 0.44, green: 0.36, blue: 0.62)]
        }
    }
}
