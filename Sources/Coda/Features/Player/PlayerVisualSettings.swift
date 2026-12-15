import SwiftUI

// MARK: - 播放页外观设置

enum PlayerVisualStyle: String, CaseIterable, Identifiable {
    case fluid, aurora, minimal, lyricFocus

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fluid: return "流体"
        case .aurora: return "极光"
        case .minimal: return "极简"
        case .lyricFocus: return "歌词聚焦"
        }
    }

    var subtitle: String {
        switch self {
        case .fluid: return "封面取色，随节拍流动"
        case .aurora: return "多层光带，缓慢呼吸"
        case .minimal: return "纯暗背景，专注封面"
        case .lyricFocus: return "弱化背景，突出歌词"
        }
    }

    var symbol: String {
        switch self {
        case .fluid: return "aqi.medium"
        case .aurora: return "sparkles"
        case .minimal: return "moon.stars"
        case .lyricFocus: return "text.quote"
        }
    }
}

/// 动效开关：自动模式在低电量或系统开启「减弱动态效果」时自动关闭。
enum PlayerEffectMode: String, CaseIterable, Identifiable {
    case automatic, on, off

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: return "自动"
        case .on: return "开启"
        case .off: return "关闭"
        }
    }

    /// 当前是否应生效。
    func resolved(reduceMotion: Bool) -> Bool {
        switch self {
        case .on: return true
        case .off: return false
        case .automatic:
            return !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }
}

/// 用户对播放页外观的选择；立即生效并持久化。
@MainActor
final class PlayerVisualSettings: ObservableObject {
    static let shared = PlayerVisualSettings()

    private enum Keys {
        static let style = "echos.player.style"
        static let fluid = "echos.player.fluid"
        static let beat = "echos.player.beat"
        static let coverMotion = "echos.player.coverMotion"
        static let dynamicCover = "echos.player.dynamicCover"
    }

    private let defaults: UserDefaults

    /// 背景皮肤。
    @Published var style: PlayerVisualStyle {
        didSet { defaults.set(style.rawValue, forKey: Keys.style) }
    }

    /// 流体背景（封面取色流动）是否启用。
    @Published var fluid: PlayerEffectMode {
        didSet { defaults.set(fluid.rawValue, forKey: Keys.fluid) }
    }

    /// 流体与封面是否随低频节拍响应。
    @Published var beat: PlayerEffectMode {
        didSet { defaults.set(beat.rawValue, forKey: Keys.beat) }
    }

    /// 封面舞台动效（呼吸、随拍起伏、高光）。
    @Published var coverMotion: PlayerEffectMode {
        didSet { defaults.set(coverMotion.rawValue, forKey: Keys.coverMotion) }
    }

    /// 动态封面：为支持的歌曲（有封面）播放动态封面效果。
    @Published var dynamicCover: PlayerEffectMode {
        didSet { defaults.set(dynamicCover.rawValue, forKey: Keys.dynamicCover) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        style = PlayerVisualStyle(rawValue: defaults.string(forKey: Keys.style) ?? "") ?? .fluid
        fluid = PlayerEffectMode(rawValue: defaults.string(forKey: Keys.fluid) ?? "") ?? .automatic
        beat = PlayerEffectMode(rawValue: defaults.string(forKey: Keys.beat) ?? "") ?? .automatic
        coverMotion = PlayerEffectMode(rawValue: defaults.string(forKey: Keys.coverMotion) ?? "") ?? .automatic
        dynamicCover = PlayerEffectMode(rawValue: defaults.string(forKey: Keys.dynamicCover) ?? "") ?? .automatic
    }
}
