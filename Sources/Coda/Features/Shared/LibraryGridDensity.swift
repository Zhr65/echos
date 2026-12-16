import SwiftUI

/// 音乐库歌单网格的密度：舒适（2 列大卡）/ 紧凑（3 列小卡）。
@MainActor
final class LibraryGridDensity: ObservableObject {
    static let shared = LibraryGridDensity()

    enum Density: String, CaseIterable, Identifiable {
        case comfortable, compact

        var id: String { rawValue }

        var title: String {
            switch self {
            case .comfortable: return "舒适"
            case .compact: return "紧凑"
            }
        }

        var symbol: String {
            switch self {
            case .comfortable: return "square.grid.2x2"
            case .compact: return "square.grid.3x3"
            }
        }

        /// CardGrid 的最小列宽；紧凑时更窄，一行放更多。
        var minimumCardWidth: CGFloat {
            switch self {
            case .comfortable: return Theme.Layout.cardSize
            case .compact: return 132
            }
        }
    }

    private static let key = "echos.libraryGridDensity"

    @Published var density: Density {
        didSet { defaults.set(density.rawValue, forKey: Self.key) }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        density = Density(rawValue: defaults.string(forKey: Self.key) ?? "") ?? .comfortable
    }

    func toggle() {
        density = density == .comfortable ? .compact : .comfortable
    }
}
