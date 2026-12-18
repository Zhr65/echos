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
    /// Edit mode for the whole Form; only the account cards use it on the root.
    @State private var editMode: EditMode = .inactive
    #endif

    /// 设置页内的二级页面（iPhone 与 iPad 共用）。
    private enum SettingsPage: Hashable {
        case general
        case playback
        case sources
        case extensions
        case sync
        case licenses
        case about
        case storage
    }

    var body: some View {
        // Login and custom-source sheets hang off this plain container, not the Form:
        // a sheet on the Form is rebuilt when iOS snapshots the app on the way to
        // the background, which reset a QR login the user was scanning elsewhere.
        VStack(spacing: 0) {
            settingsForm
                .accessibilityIdentifier("settingsForm")
        }
        .environmentObject(fileImporter)
        .modifier(MusicAccountsPresenter(presentation: accountsPresentation))
        .modifier(CustomSourcesPresenter(presentation: customSourcesPresentation))
    }

    private var settingsForm: some View {
        Form {
            // 登录 / 账号管理保持原样，放在最上面。
            MusicAccountsSection(presentation: accountsPresentation)

            Section {
                EchosSettingsHero()
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            Section {
                NavigationLink(value: SettingsPage.general) {
                    EchosRowLabel(icon: "circle.lefthalf.filled", title: "通用与外观",
                                  tint: Color(red: 0.42, green: 0.55, blue: 0.95),
                                  detail: "显示、网格与播放行为")
                }
                .echosSettingsRow(horizontal: 16, vertical: 6)

                NavigationLink(value: SettingsPage.playback) {
                    EchosRowLabel(icon: "aqi.medium", title: "播放页与动效",
                                  tint: Color(red: 0.30, green: 0.58, blue: 0.96),
                                  detail: "皮肤、流体背景、节拍与封面")
                }
                .echosSettingsRow(horizontal: 16, vertical: 6)
            } header: {
                EchosSectionHeader("体验")
            }

            Section {
                NavigationLink(value: SettingsPage.sources) {
                    EchosRowLabel(icon: "waveform.badge.plus", title: "音源管理",
                                  tint: Color(red: 0.38, green: 0.72, blue: 0.56),
                                  detail: "内置聚合音源与自定义音源")
                }
                .echosSettingsRow(horizontal: 16, vertical: 6)

                NavigationLink(value: SettingsPage.extensions) {
                    EchosRowLabel(icon: "puzzlepiece.extension.fill", title: "扩展",
                                  tint: Color(red: 0.62, green: 0.50, blue: 0.95),
                                  detail: "事件、规则与本机脚本")
                }
                .echosSettingsRow(horizontal: 16, vertical: 6)
            } header: {
                EchosSectionHeader("内容与能力")
            }

            #if !os(iOS)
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

            Section {
                NavigationLink(value: SettingsPage.storage) {
                    EchosRowLabel(icon: "internaldrive.fill", title: "存储空间",
                                  tint: Color(red: 0.96, green: 0.62, blue: 0.20),
                                  detail: "缓存、下载与占用管理")
                }
                .echosSettingsRow(horizontal: 16, vertical: 6)

                if account.provider == .netease {
                    NavigationLink(value: SettingsPage.sync) {
                        EchosRowLabel(icon: "icloud.fill", title: "iCloud 同步",
                                      tint: Color(red: 0.40, green: 0.62, blue: 0.98),
                                      detail: "多设备接续播放与同步")
                    }
                    .echosSettingsRow(horizontal: 16, vertical: 6)
                }

                NavigationLink(value: SettingsPage.about) {
                    EchosRowLabel(icon: "info.circle.fill", title: "关于 Echos",
                                  tint: Color(red: 0.42, green: 0.55, blue: 0.95),
                                  detail: "版本、更新与项目信息")
                }
                .echosSettingsRow(horizontal: 16, vertical: 6)
            } header: {
                EchosSectionHeader("更多")
            }

            #if os(macOS)
            Section("通用") {
                NavigationLink(value: Destination.shortcuts) {
                    Label("快捷键", systemImage: "keyboard")
                }
                .pageFormNavigationRow()
            }
            #endif
        }
        .scrollContentBackground(.hidden)
        .background(EchosSettingsBackground())
        .nativeTabBarScrolling()
        .filePickerHost(fileImporter)
        #if os(iOS)
        .environment(\.editMode, $editMode)
        #endif
        .onDisappear { SettingsReordering.shared.target = nil }
        .storageSpaceHost(model: storageModel, pendingDeletion: $pendingStorageDeletion,
                          automaticLimitMB: $automaticCacheLimitMB)
        .sheet(isPresented: $showsDisclaimer) { DisclaimerView() }
        .navigationDestination(for: SettingsPage.self) { page in
            switch page {
            case .general:
                EchosGeneralSettingsPage()
            case .playback:
                EchosPlaybackSettingsPage()
            case .sources:
                EchosSourcesSettingsPage(presentation: customSourcesPresentation)
            case .extensions:
                EchosExtensionsSettingsPage()
            case .sync:
                syncDetailPage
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

    private var syncDetailPage: some View {
        Form {
            SyncSettingsSection()
        }
        .pageFormRows()
        .pageFormStyle()
        .navigationTitle("iCloud 同步")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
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

/// 通用与外观：外观模式、网格密度、播放行为。
struct EchosGeneralSettingsPage: View {
    @EnvironmentObject private var settings: SettingsManager
    @ObservedObject private var gridDensity = LibraryGridDensity.shared

    var body: some View {
        Form {
            Section {
                EchosAppearanceControl()
                    .echosSettingsRow(horizontal: 0, vertical: 0)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                EchosGridDensityControl()
                    .echosSettingsRow(horizontal: 0, vertical: 0)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            } header: {
                EchosSectionHeader("外观")
            }

            #if os(iOS)
            Section {
                EchosToggleRow(isOn: $settings.keepNowPlayingAwake,
                               icon: "sun.max.fill", title: "播放页常亮",
                               detail: "停留在播放页时屏幕不会自动锁定",
                               tint: Color(red: 0.96, green: 0.62, blue: 0.20))
                EchosToggleRow(isOn: $settings.mixWithOtherApps,
                               icon: "waveform", title: "与其他应用同时播放",
                               detail: "锁屏、控制中心与车载将不显示播放的歌曲",
                               tint: Color(red: 0.38, green: 0.72, blue: 0.56))
                if UIDevice.current.userInterfaceIdiom == .phone {
                    EchosToggleRow(isOn: $settings.shakeToRotate,
                                   icon: "iphone.gen2.radiowaves.left.and.right", title: "摇一摇切换横竖屏",
                                   detail: "开启系统竖排方向锁定时也可切换",
                                   tint: Color(red: 0.62, green: 0.50, blue: 0.95))
                }
            } header: {
                EchosSectionHeader("播放行为")
            }
            #endif
        }
        .scrollContentBackground(.hidden)
        .background(EchosSettingsBackground())
        .navigationTitle("通用与外观")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// 音源管理：内置聚合音源与自定义 LX 音源。
struct EchosSourcesSettingsPage: View {
    @ObservedObject var presentation: CustomSourcesPresentation

    var body: some View {
        Form {
            CustomSourcesSection(presentation: presentation)
        }
        .pageFormStyle()
        .navigationTitle("音源管理")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// 扩展：Echos 自己的轻量扩展系统。
struct EchosExtensionsSettingsPage: View {
    var body: some View {
        Form {
            EchosExtensionsSection()
        }
        .pageFormStyle()
        .navigationTitle("扩展")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
