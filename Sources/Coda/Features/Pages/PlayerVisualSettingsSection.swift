import SwiftUI

/// 设置 → 播放外观：皮肤、动态流体背景、节拍响应、动态封面。
/// 每项动效支持 自动 / 开启 / 关闭：自动会跟随系统「减弱动态效果」与低电量模式。
struct PlayerVisualSettingsSection: View {
    @ObservedObject private var visuals = PlayerVisualSettings.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Section {
            Picker("播放页皮肤", selection: $visuals.style) {
                ForEach(PlayerVisualStyle.allCases) { style in
                    Label(style.title, systemImage: style.symbol).tag(style)
                }
            }
            Text(visuals.style.subtitle)
                .font(Theme.Typography.caption)
                .foregroundStyle(.secondary)

            effectPicker("流体背景", icon: "aqi.medium",
                         detail: "背景随封面色彩流动", selection: $visuals.fluid)
            effectPicker("节拍响应", icon: "waveform.path.ecg",
                         detail: "流体与封面随低频节奏起伏", selection: $visuals.beat)
            effectPicker("封面舞台动效", icon: "sparkles",
                         detail: "封面呼吸、高光与随拍缩放", selection: $visuals.coverMotion)
            effectPicker("动态封面", icon: "photo.stack",
                         detail: "为支持的歌曲启用动态封面效果", selection: $visuals.dynamicCover)

            if reduceMotion {
                Text("系统已开启「减弱动态效果」，自动模式下动效不会播放")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            SettingsSectionLabel("播放外观")
        } footer: {
            Text("「自动」会在系统开启减弱动态效果或设备进入低电量模式时自动关闭动效，其余情况正常播放。")
        }
    }

    @ViewBuilder
    private func effectPicker(_ title: LocalizedStringKey, icon: String,
                              detail: LocalizedStringKey,
                              selection: Binding<PlayerEffectMode>) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
            Picker(selection: selection) {
                ForEach(PlayerEffectMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            } label: {
                SettingsRowLabel(icon: icon, title: title, detail: detail)
            }
            .pickerStyle(.menu)
        }
    }
}
