import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsManager
    @EnvironmentObject private var account: AccountStore
    @StateObject private var accountsPresentation = MusicAccountsPresentation()
    @Environment(\.openDestination) private var openDestination
    @StateObject private var storageModel = StorageSpaceModel()
    @State private var pendingStorageDeletion: StorageItem?
    @State private var automaticCacheLimitMB: Int?
    @State private var showsDisclaimer = false
    @StateObject private var customSourcesPresentation = CustomSourcesPresentation()
    @StateObject private var fileImporter = FilePicker()
    #if os(iOS)
    /// Edit mode for the whole Form; only the custom-source section turns it on, to reorder.
    @State private var editMode: EditMode = .inactive
    #endif

    /// 设置页内的二级页面（iPhone 与 iPad 共用）。
    private enum SettingsPage: Hashable {
        case licenses
        case about
        case storage
    }

    private var usesMainColumn: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad
        #else
        true
        #endif
    }

    var body: some View {
        // Login and custom-source sheets hang off this plain container, not the Form:
        // a sheet on the Form is rebuilt when iOS snapshots the app on the way to
        // the background, which reset a QR login the user was scanning elsewhere.
        VStack(spacing: 0) {
            settingsForm
                .accessibilityIdentifier("settingsForm")
        }
        .modifier(MusicAccountsPresenter(presentation: accountsPresentation))
        .modifier(CustomSourcesPresenter(presentation: customSourcesPresentation))
    }

    private var settingsForm: some View {
        Form {
            Group {
                MusicAccountsSection(presentation: accountsPresentation)
                #if os(macOS)

                AutoMixSettingsSection()
                #endif

                CustomSourcesSection(presentation: customSourcesPresentation)

                EchosExtensionsSection()

                #if os(iOS)
                PlayerVisualSettingsSection()

                Section {
                    Picker(selection: $settings.appearance) {
                        ForEach(AppAppearance.allCases) { appearance in
                            Text(appearance.displayName).tag(appearance)
                        }
                    } label: {
                        SettingsRowLabel(icon: "circle.lefthalf.filled", title: "外观",
                                         tint: Color(red: 0.42, green: 0.55, blue: 0.95))
                    }
                    Toggle(isOn: $settings.keepNowPlayingAwake) {
                        SettingsRowLabel(icon: "sun.max.fill", title: "播放页常亮",
                                         tint: Color(red: 0.96, green: 0.62, blue: 0.20),
                                         detail: "停留在播放页时屏幕不会自动锁定")
                    }
                    .accessibilityLabel("播放页常亮")
                    .accessibilityHint("停留在播放页时屏幕不会自动锁定")
                    Toggle(isOn: $settings.mixWithOtherApps) {
                        SettingsRowLabel(icon: "waveform", title: "与其他应用同时播放",
                                         tint: Color(red: 0.38, green: 0.72, blue: 0.56),
                                         detail: "锁屏、控制中心与车载将不显示播放的歌曲")
                    }
                    .accessibilityLabel("允许与其他应用同时播放")
                    .accessibilityHint("锁屏、控制中心与车载将不显示播放的歌曲")
                    if UIDevice.current.userInterfaceIdiom == .phone {
                        Toggle(isOn: $settings.shakeToRotate) {
                            SettingsRowLabel(icon: "iphone.gen2.radiowaves.left.and.right", title: "摇一摇切换横竖屏",
                                             tint: Color(red: 0.62, green: 0.50, blue: 0.95),
                                             detail: "开启系统竖排方向锁定时也可切换")
                        }
                        .accessibilityLabel("摇一摇切换横竖屏")
                        .accessibilityHint("开启系统竖排方向锁定时也可切换")
                    }
                } header: {
                    SettingsSectionLabel("个性化")
                }
                #endif

                #if os(macOS)
                Section("外观") {
                    Picker("主题", selection: $settings.appearance) {
                        ForEach(AppAppearance.allCases) { appearance in
                            Text(appearance.displayName).tag(appearance)
                        }
                    }
                    Toggle("桌面歌词", isOn: $settings.showDesktopLyrics)
                    if settings.showDesktopLyrics {
                        Toggle("桌面歌词水平居中", isOn: $settings.desktopLyricsCentered)
                    }
                    Text("在屏幕上悬浮显示当前歌词，可拖动调整位置")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                }
                #endif

                #if os(iOS)
                // iPhone / iPad：关于与存储空间收进二级页，不在设置首页直接铺开。
                moreSection
                #else
                storageSection
                #endif

                #if os(macOS)
                Section("通用") {
                    NavigationLink(value: Destination.shortcuts) {
                        Label("快捷键", systemImage: "keyboard")
                    }
                    .pageFormNavigationRow()
                }
                #endif

                if account.provider == .netease { SyncSettingsSection() }

                #if !os(iOS)
                AboutSections(licensesRoute: Destination.openSourceLicenses, showsDisclaimer: $showsDisclaimer)
                #endif
            }
            .pageFormRows()
        }
        .pageFormStyle()
        .nativeTabBarScrolling()
        .filePickerHost(fileImporter)
        #if os(iOS)
        // Only while reordering accounts or custom sources: native grips, as in the play queue.
        .environment(\.editMode, $editMode)
        #endif
        // Leaving settings ends any reordering; the edit mode above resets with the page.
        .onDisappear { SettingsReordering.shared.target = nil }
        .storageSpaceHost(model: storageModel, pendingDeletion: $pendingStorageDeletion,
                          automaticLimitMB: $automaticCacheLimitMB)
        .sheet(isPresented: $showsDisclaimer) { DisclaimerView() }
        .navigationDestination(for: SettingsPage.self) { page in
            switch page {
            case .licenses:
                OpenSourceLicensesView()
            case .about:
                aboutDetailPage
            case .storage:
                storageDetailPage
            }
        }
    }

    // MARK: - About & storage

    private var moreSection: some View {
        Section {
            NavigationLink(value: SettingsPage.about) {
                SettingsRowLabel(icon: "info.circle.fill", title: "关于 Echos",
                                 tint: Color(red: 0.42, green: 0.55, blue: 0.95),
                                 detail: "版本、更新与项目信息")
            }
            NavigationLink(value: SettingsPage.storage) {
                SettingsRowLabel(icon: "internaldrive.fill", title: "存储空间",
                                 tint: Color(red: 0.96, green: 0.62, blue: 0.20),
                                 detail: "缓存、下载与占用管理")
            }
        } header: {
            SettingsSectionLabel("更多")
        }
        .pageFormNavigationRow()
    }

    private var aboutDetailPage: some View {
        Form {
            AboutSections(licensesRoute: SettingsPage.licenses, showsDisclaimer: $showsDisclaimer)
                .pageFormRows()
        }
        .pageFormStyle()
        .navigationTitle("关于 Echos")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .sheet(isPresented: $showsDisclaimer) { DisclaimerView() }
    }

    private var storageSection: some View {
        StorageSpaceSections(model: storageModel, pendingDeletion: $pendingStorageDeletion,
                             automaticLimitMB: automaticCacheLimitMB) {
            openDestination(.downloaded)
        }
    }

    private var storageDetailPage: some View {
        Form {
            StorageSpaceSections(model: storageModel, pendingDeletion: $pendingStorageDeletion,
                                 automaticLimitMB: automaticCacheLimitMB) {
                openDestination(.downloaded)
            }
        }
        .pageFormStyle()
        .navigationTitle("存储空间")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .storageSpaceHost(model: storageModel, pendingDeletion: $pendingStorageDeletion,
                          automaticLimitMB: $automaticCacheLimitMB)
    }

}
