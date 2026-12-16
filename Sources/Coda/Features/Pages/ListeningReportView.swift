import SwiftUI

/// Echos 听歌报告：本机统计，不依赖账号。
///
/// 版式参考用户给的截图：
///   顶部大标题 + 时间范围胶囊
///   三格概览卡（累计听过 / 累计收听 / 近 30 天活跃）
///   24 小时听歌时段分布（圆角柱状图 + 高峰时段胶囊）
///   最常听的歌手 Top 10（序号 + 名字 + 播放次数 + 品红进度条）
///   单曲循环 Top 10（封面 + 歌名 + 歌手 + 次数 / 时长，前三名序号品红）
///
/// 背景用当前正在播放的封面取色，暖褐 / 品红渐变，玻璃卡片半透明。
private struct ListeningReportPalette {
    static let warmA = Color(red: 0.52, green: 0.28, blue: 0.20)
    static let warmB = Color(red: 0.30, green: 0.19, blue: 0.16)
    static let warmC = Color(red: 0.16, green: 0.14, blue: 0.15)
    static let accent = Theme.accent
}

struct ListeningReportView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var store = ListeningStatsStore.shared
    @State private var range: ListeningRange = .all
    private var phoneLayout = PhonePageLayout()
    private var inset: CGFloat { phoneLayout.contentInset }
    private var snapshot: ListeningStatsSnapshot { store.snapshot(for: range) }

    var body: some View {
        ZStack {
            backdrop
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                    header
                    rangePicker
                    overview
                    hourlySection
                    artistsSection
                    tracksSection
                    PlayerClearanceSpacer()
                }
                .padding(.horizontal, inset)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle("听歌报告")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        #endif
        .preferredColorScheme(.dark)
    }

    private var rangePicker: some View {
        Picker("时间范围", selection: $range) {
            ForEach(ListeningRange.allCases) { item in
                Text(item.title).tag(item)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("listeningRangePicker")
    }

    // MARK: - Backdrop

    private var backdrop: some View {
        ZStack {
            LinearGradient(
                colors: [
                    ListeningReportPalette.warmB,
                    ListeningReportPalette.warmA,
                    ListeningReportPalette.warmB,
                    ListeningReportPalette.warmC,
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [
                    ListeningReportPalette.accent.opacity(0.45),
                    ListeningReportPalette.accent.opacity(0),
                ],
                center: .topTrailing, startRadius: 10, endRadius: 420
            )
            RadialGradient(
                colors: [
                    Color.black.opacity(0.55), Color.black.opacity(0)
                ],
                center: .bottomLeading, startRadius: 20, endRadius: 520
            )
        }
        .ignoresSafeArea()
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("听歌数据报告")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(.white)
                Text("来自本机的播放记录，不依赖任何平台账号")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - Overview

    private var overview: some View {
        let s = snapshot
        return HStack(spacing: 0) {
            overviewCell(
                value: "\(s.distinctTracks)",
                unit: "首",
                caption: "累计听过"
            )
            divider
            overviewCell(
                value: ListeningFormat.hours(s.totalSeconds),
                unit: "小时",
                caption: "累计收听"
            )
            divider
            overviewCell(
                value: "\(s.activeDays)",
                unit: "天",
                caption: "近 30 天活跃"
            )
        }
        .padding(.vertical, 20)
        .background(cardBackground)
    }

    private var divider: some View {
        Rectangle()
            .fill(.white.opacity(0.14))
            .frame(width: 1, height: 46)
    }

    private func overviewCell(value: String, unit: String, caption: String) -> some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                Text(unit)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.5))
            }
            Text(caption)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(caption) \(value) \(unit)")
    }

    // MARK: - Hourly distribution

    private var hourlySection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.control) {
            sectionTitle("24 小时听歌时段分布", badge: "高峰 \(String(format: "%02d:00", snapshot.peakHour))")
            HourlyBarChart(values: snapshot.hourly)
                .frame(height: 180)
                .padding(.horizontal, 14)
                .padding(.vertical, 18)
                .background(cardBackground)
        }
    }

    // MARK: - Artists

    private var artistsSection: some View {
        let s = snapshot
        return VStack(alignment: .leading, spacing: Theme.Spacing.control) {
            sectionTitle("最常听的歌手 Top 10", badge: "共 \(s.totalArtists) 位")
            VStack(spacing: 0) {
                if s.topArtists.isEmpty {
                    reportEmpty("还没有听歌记录")
                } else {
                    let maximum = max(1, s.topArtists.first?.playCount ?? 1)
                    ForEach(Array(s.topArtists.enumerated()), id: \.element.id) { index, artist in
                        ArtistStatRow(rank: index + 1, artist: artist, maximum: maximum)
                        if index < s.topArtists.count - 1 {
                            separator
                        }
                    }
                }
            }
            .background(cardBackground)
        }
    }

    // MARK: - Tracks

    private var tracksSection: some View {
        let s = snapshot
        return VStack(alignment: .leading, spacing: Theme.Spacing.control) {
            sectionTitle("单曲循环 Top 10", badge: "共 \(s.distinctTracks) 首")
            VStack(spacing: 0) {
                if s.topTracks.isEmpty {
                    reportEmpty("还没有听歌记录")
                } else {
                    ForEach(Array(s.topTracks.enumerated()), id: \.element.id) { index, stat in
                        TrackStatRow(rank: index + 1, stat: stat)
                        if index < s.topTracks.count - 1 {
                            separator
                        }
                    }
                }
            }
            .background(cardBackground)
        }
    }

    // MARK: - Shared pieces

    private func sectionTitle(_ title: String, badge: String) -> some View {
        HStack(alignment: .center) {
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            Text(badge)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(ListeningReportPalette.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Capsule().fill(ListeningReportPalette.accent.opacity(0.18))
                )
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(.white.opacity(0.08))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(.white.opacity(0.10), lineWidth: 0.5)
            )
    }

    private var separator: some View {
        Rectangle()
            .fill(.white.opacity(0.08))
            .frame(height: 0.5)
            .padding(.leading, 54)
    }

    private func reportEmpty(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 15))
            .foregroundStyle(.white.opacity(0.45))
            .frame(maxWidth: .infinity, minHeight: 120)
    }
}

// MARK: - Hourly chart

private struct HourlyBarChart: View {
    let values: [Double]

    var body: some View {
        let maximum = max(1, values.max() ?? 1)
        VStack(spacing: 10) {
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(0..<24, id: \.self) { hour in
                    let value = hour < values.count ? values[hour] : 0
                    let ratio = value > 0 ? max(0.06, value / maximum) : 0
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    ListeningReportPalette.accent,
                                    ListeningReportPalette.accent.opacity(0.65),
                                ],
                                startPoint: .top, endPoint: .bottom
                            )
                        )
                        .frame(width: 6, height: 130 * ratio)
                        .frame(maxHeight: 130, alignment: .bottom)
                        .frame(maxWidth: .infinity)
                        .opacity(value > 0 ? 1 : 0.28)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(.white.opacity(value > 0 ? 0 : 0.10))
                                .frame(height: 130)
                        )
                        .accessibilityLabel("\(hour) 点，\(ListeningFormat.minutes(value))")
                }
            }
            HStack {
                ForEach(["00:00", "06:00", "12:00", "18:00", "23:00"], id: \.self) { label in
                    Text(label)
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.45))
                    if label != "23:00" { Spacer(minLength: 0) }
                }
            }
        }
    }
}

// MARK: - Artist row

private struct ArtistStatRow: View {
    let rank: Int
    let artist: ListeningArtistStat
    let maximum: Int

    var body: some View {
        HStack(spacing: 12) {
            Text("\(rank)")
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                .foregroundStyle(rank <= 3 ? Theme.accent : .white.opacity(0.45))
                .frame(width: 22, alignment: .center)

            VStack(alignment: .leading, spacing: 8) {
                Text(artist.name)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.10))
                        Capsule()
                            .fill(Theme.accent)
                            .frame(width: max(6, geo.size.width * CGFloat(artist.playCount) / CGFloat(max(1, maximum))))
                    }
                }
                .frame(height: 4)
            }

            Text("\(artist.playCount) 次")
                .font(.system(size: 14, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.6))
                .frame(minWidth: 44, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("第 \(rank) 名，\(artist.name)，播放 \(artist.playCount) 次")
    }
}

// MARK: - Track row

private struct TrackStatRow: View {
    @EnvironmentObject private var player: PlayerService
    let rank: Int
    let stat: ListeningTrackStat

    private static func coverURL(for track: Track) -> URL? {
        guard let pic = track.album.picUrl, !pic.isEmpty else { return nil }
        return pic.resizedImageURL(128)
    }

    var body: some View {
        Button {
            player.play(tracks: [stat.track], source: .none, startAt: stat.track)
        } label: {
            HStack(spacing: 12) {
                Text("\(rank)")
                    .font(.system(size: 15, weight: .semibold).monospacedDigit())
                    .foregroundStyle(rank <= 3 ? Theme.accent : .white.opacity(0.45))
                    .frame(width: 22, alignment: .center)

                CachedAsyncImage(url: Self.coverURL(for: stat.track)) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(.white.opacity(0.10))
                }
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text(stat.track.name)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(stat.track.artistNames)
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 4) {
                    Text("\(stat.playCount) 次")
                        .font(.system(size: 16, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                    Text(ListeningFormat.minutes(stat.seconds))
                        .font(.system(size: 13).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("第 \(rank) 名，\(stat.track.name)，\(stat.track.artistNames)，播放 \(stat.playCount) 次，\(ListeningFormat.minutes(stat.seconds))")
        .accessibilityHint("播放这首歌")
    }
}

// MARK: - Library entry card

/// 资料库「听歌数据报告」入口卡，放在歌单网格上方。
struct ListeningReportEntryCard: View {
    @ObservedObject private var store = ListeningStatsStore.shared
    @Environment(\.openDestination) private var openDestination

    var body: some View {
        let s = store.snapshot
        let week = store.dailySeconds(days: 7)
        Button {
            openDestination(.listeningReport)
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        ZStack {
                            Circle().fill(Theme.accent.opacity(0.22))
                            Image(systemName: "chart.bar.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                        }
                        .frame(width: 32, height: 32)
                        Text("听歌数据报告")
                            .font(Theme.Typography.cardTitle)
                            .foregroundStyle(.primary)
                    }
                    Text(s.hasData
                         ? "累计听过 \(s.distinctTracks) 首 · 收听 \(ListeningFormat.hours(s.totalSeconds)) 小时 · 近 30 天活跃 \(s.activeDays) 天"
                         : "开始听歌后，这里会出现你的听歌统计")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                MiniWeekBars(values: week)
                    .frame(width: 78, height: 40)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.primary.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(.primary.opacity(0.08), lineWidth: 0.5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("listeningReportEntry")
        .accessibilityLabel("听歌数据报告，近 7 天共 \(ListeningFormat.hours(week.reduce(0, +))) 小时")
    }
}

/// 入口卡上的近 7 天迷你柱图。
private struct MiniWeekBars: View {
    let values: [Double]

    var body: some View {
        let maximum = max(values.max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                let ratio = value > 0 ? max(0.12, value / maximum) : 0.06
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(value > 0 ? Theme.accent : Color.primary.opacity(0.15))
                    .frame(maxWidth: .infinity)
                    .frame(height: 40 * ratio)
                    .frame(maxHeight: 40, alignment: .bottom)
            }
        }
        .accessibilityHidden(true)
    }
}
