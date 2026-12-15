import SwiftUI

// MARK: - 播放页背景皮肤

/// 极光皮肤：多层缓慢呼吸的色带，颜色来自当前封面。
struct AuroraBackdrop: View {
    let colors: ArtworkColors
    var playing: Bool
    var beat: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: Double = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !playing)) { timeline in
            Canvas { context, size in
                let t = phase + (playing ? timeline.date.timeIntervalSinceReferenceDate : 0)
                let bass = beat ? Double(AudioSpectrum.shared.backgroundLevel(at: 0)) : 0
                drawAurora(context: context, size: size, time: t, bass: bass)
            }
            .opacity(playing ? 1 : 0.75)
        }
        .overlay {
            LinearGradient(
                colors: [Color.black.opacity(0.15), Color.black.opacity(0.55)],
                startPoint: .top, endPoint: .bottom
            )
        }
    }

    private func drawAurora(context: GraphicsContext, size: CGSize, time: Double, bass: Double) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color.black))
        let bands: [(Color, Double, Double, Double)] = [
            (colors.primary, 0.55, 0.28, 1.1),
            (colors.secondary, 0.38, 0.42, 0.9),
            (colors.primary.opacity(0.7), 0.45, 0.55, 1.4),
        ]
        for (index, band) in bands.enumerated() {
            let (color, opacity, yBase, speed) = (band.0, band.1, band.2, band.3)
            let offset = sin(time * 0.22 * speed + Double(index) * 1.7) * 0.10
            let y = size.height * (yBase + offset + bass * 0.05)
            let height = size.height * 0.42
            let rect = CGRect(x: -size.width * 0.2, y: y - height / 2,
                              width: size.width * 1.4, height: height)
            let gradient = Gradient(stops: [
                .init(color: color.opacity(0), location: 0),
                .init(color: color.opacity(opacity), location: 0.45),
                .init(color: color.opacity(0), location: 1),
            ])
            context.fill(
                Path(ellipseIn: rect),
                with: .linearGradient(gradient, startPoint: CGPoint(x: 0, y: rect.minY),
                                      endPoint: CGPoint(x: 0, y: rect.maxY))
            )
        }
    }
}

/// 极简皮肤：纯暗背景 + 很淡的封面色光。
struct MinimalBackdrop: View {
    let colors: ArtworkColors
    var body: some View {
        ZStack {
            Color.black
            RadialGradient(
                colors: [colors.primary.opacity(0.18), .clear],
                center: .top, startRadius: 40, endRadius: 420
            )
        }
    }
}

/// 歌词聚焦皮肤：暗化背景，只在顶部留一层淡淡的封面光。
struct LyricFocusBackdrop: View {
    let colors: ArtworkColors
    var body: some View {
        ZStack {
            Color.black
            LinearGradient(
                colors: [colors.secondary.opacity(0.35), Color.black.opacity(0.95)],
                startPoint: .top, endPoint: .center
            )
        }
    }
}

// MARK: - 动态歌曲封面

/// 动态封面：给封面加随节拍起伏的舞台效果（缩放、高光、缓慢漂移）。
/// 只有当前歌曲有真实封面且开启「动态封面」时才生效；否则返回静态封面。
struct DynamicArtworkStage: View {
    let image: PlatformImage?
    let size: CGFloat
    let playing: Bool
    let beatEnabled: Bool
    let motionEnabled: Bool
    var cornerRadius: CGFloat? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var artwork: some View {
        ZStack {
            Rectangle().fill(.white.opacity(0.06))
                .overlay {
                    if image == nil {
                        Image(systemName: "music.note")
                            .font(.system(size: 48, weight: .light))
                            .foregroundStyle(.white.opacity(0.3))
                    }
                }
            if let image {
                Image(platformImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius ?? min(18, max(6, size * 18 / 340)),
                                    style: .continuous))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !playing || !motionEnabled)) { timeline in
            stage(time: timeline.date.timeIntervalSinceReferenceDate)
        }
    }

    private func stage(time: TimeInterval) -> some View {
        let bass = beatEnabled ? Double(AudioSpectrum.shared.backgroundLevel(at: 0)) : 0
        let scale = motionEnabled && playing && !reduceMotion ? 1 + bass * 0.028 : 1
        let hueShift = motionEnabled && playing ? sin(time * 0.15) * 0.02 : 0
        return artwork
            .scaleEffect(scale)
            .overlay {
                if motionEnabled && playing && image != nil {
                    LinearGradient(
                        colors: [.white.opacity(0), .white.opacity(0.10 + bass * 0.10), .white.opacity(0)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                    .blendMode(.plusLighter)
                    .allowsHitTesting(false)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius ?? 12, style: .continuous))
                }
            }
            .hueRotation(.degrees(hueShift * 10))
            .animation(.easeInOut(duration: 0.25), value: bass)
    }
}

// MARK: - 播放模式

/// 播放模式选择：列表循环 / 单曲循环 / 顺序播放 / 随机播放。
/// 顺序播放与列表循环的区别：顺序播放到结尾就停，列表循环会回到第一首。
struct PlaybackModePicker: View {
    @EnvironmentObject private var player: PlayerService
    @ObservedObject private var settings = PlayerVisualSettings.shared

    @State private var showsPicker = false

    var body: some View {
        Button {
            showsPicker = true
        } label: {
            Image(systemName: currentSymbol)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("播放模式：\(currentTitle)")
        .accessibilityIdentifier("playbackModeButton")
        .confirmationDialog("播放模式", isPresented: $showsPicker, titleVisibility: .visible) {
            ForEach(PlaybackMode.allCases) { mode in
                Button {
                    apply(mode)
                } label: {
                    Text(mode.title + (mode == current ? " ✓" : ""))
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(currentDescription)
        }
    }

    private var current: PlaybackMode { PlaybackMode.current(player) }

    private var currentTitle: String { current.title }

    private var currentDescription: String { current.description }

    private var currentSymbol: String {
        if player.shuffleEnabled { return "shuffle" }
        switch player.repeatMode {
        case .one: return "repeat.1"
        case .all: return "repeat"
        case .off: return "arrow.right.to.line"
        }
    }

    private func apply(_ mode: PlaybackMode) {
        mode.apply(to: player)
        ToastCenter.shared.show("已切换：\(mode.title)")
    }
}

/// 播放模式枚举，把 shuffle 与 repeat 组合成用户能理解的四种状态。
enum PlaybackMode: String, CaseIterable, Identifiable {
    case listLoop, oneLoop, sequential, shuffle

    var id: String { rawValue }

    var title: String {
        switch self {
        case .listLoop: return "列表循环"
        case .oneLoop: return "单曲循环"
        case .sequential: return "顺序播放"
        case .shuffle: return "随机播放"
        }
    }

    var symbolName: String {
        switch self {
        case .listLoop: return "repeat"
        case .oneLoop: return "repeat.1"
        case .sequential: return "arrow.right.to.line"
        case .shuffle: return "shuffle"
        }
    }

    var description: String {
        switch self {
        case .listLoop: return "播完最后一首后回到第一首继续播放"
        case .oneLoop: return "一直重复当前这一首"
        case .sequential: return "按列表顺序播放，播完就停"
        case .shuffle: return "随机打乱队列顺序播放"
        }
    }

    static func current(_ player: PlayerService) -> PlaybackMode {
        if player.shuffleEnabled { return .shuffle }
        switch player.repeatMode {
        case .one: return .oneLoop
        case .all: return .listLoop
        case .off: return .sequential
        }
    }

    func apply(to player: PlayerService) {
        if self == .shuffle {
            if !player.shuffleEnabled { player.toggleShuffle() }
            if player.repeatMode != .all { player.repeatMode = .all }
            return
        }
        if player.shuffleEnabled { player.toggleShuffle() }
        switch self {
        case .listLoop: player.repeatMode = .all
        case .oneLoop: player.repeatMode = .one
        case .sequential: player.repeatMode = .off
        case .shuffle: break
        }
    }
}
