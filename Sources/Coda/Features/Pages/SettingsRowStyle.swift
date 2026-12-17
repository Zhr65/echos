import SwiftUI

/// 设置页行标签：彩色圆角图标块 + 标题 + 可选说明。
/// 统一设置页的视觉语言：图标块 30×30、圆角 9、柔和渐变，
/// 行标题 primary、说明 secondary 且行距紧凑。
struct SettingsRowLabel: View {
    let icon: String
    let title: LocalizedStringKey
    var tint: Color = Theme.accent
    var detail: LocalizedStringKey?

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(0.92), tint.opacity(0.62)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
                .frame(width: 30, height: 30)
                .overlay(
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                )
                .shadow(color: tint.opacity(0.30), radius: 4, y: 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16))
                    .foregroundStyle(.primary)
                if let detail {
                    Text(detail)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// 设置页分组标题：小号大写间距感，配一个细小的强调色竖条。
struct SettingsSectionLabel: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(Theme.accent)
                .frame(width: 3, height: 12)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .textCase(nil)
        .accessibilityAddTraits(.isHeader)
    }
}

/// 设置页里 `Label(title, systemImage:)` 图标统一成圆角小色块，
/// 让关于、存储、音源等所有行与 `SettingsRowLabel` 保持同一套视觉语言。
struct SettingsIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Theme.accent.opacity(0.16))
                .frame(width: 26, height: 26)
                .overlay(configuration.icon
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.accent))
            configuration.title
        }
    }
}
