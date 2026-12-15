import SwiftUI

/// 设置页行标签：彩色圆角图标块 + 标题 + 可选说明。
/// 统一设置页的视觉语言：图标块 28×28、圆角 8，
/// 行标题 primary、说明 secondary 且行距紧凑。
struct SettingsRowLabel: View {
    let icon: String
    let title: LocalizedStringKey
    var tint: Color = Theme.accent
    var detail: LocalizedStringKey?

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(tint.opacity(0.18))
                .frame(width: 28, height: 28)
                .overlay(
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(tint)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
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
