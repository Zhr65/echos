import Combine
import Foundation

/// A song's total plays and listening time across this device.
struct ListeningTrackStat: Identifiable, Equatable {
    let track: Track
    let playCount: Int
    let seconds: Double
    var id: Int { track.id }
}

/// One artist's aggregated plays and listening time.
struct ListeningArtistStat: Identifiable, Equatable {
    let name: String
    let playCount: Int
    let seconds: Double
    var id: String { name }
}

/// Everything the listening report renders.
struct ListeningStatsSnapshot: Equatable {
    var totalSeconds: Double = 0
    var distinctTracks: Int = 0
    var activeDays: Int = 0
    var hourly: [Double] = Array(repeating: 0, count: 24)
    var peakHour: Int = 0
    var totalArtists: Int = 0
    var topArtists: [ListeningArtistStat] = []
    var topTracks: [ListeningTrackStat] = []

    var hasData: Bool { distinctTracks > 0 || totalSeconds > 0 }
}

/// 听歌报告的时间范围。
enum ListeningRange: String, CaseIterable, Identifiable {
    case all, month, week

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .month: return "近 30 天"
        case .week: return "近 7 天"
        }
    }

    var days: Int? {
        switch self {
        case .all: return nil
        case .month: return 30
        case .week: return 7
        }
    }
}

/// Local listening statistics, independent of platform accounts: total time per
/// song, plays, the hour of day a song was heard, and which days were active.
/// Written to Application Support as JSON; updates are batched so a playback
/// sample never triggers a disk write or a UI refresh by itself.
@MainActor
final class ListeningStatsStore: ObservableObject {
    static let shared = ListeningStatsStore()

    @Published private(set) var snapshot = ListeningStatsSnapshot()

    private struct StoredTrack: Codable {
        var track: Track
        var playCount: Int
        var seconds: Double
        var lastPlayedAt: Date?
    }

    private struct DayTrack: Codable {
        var plays: Int = 0
        var seconds: Double = 0
    }

    private struct Stored: Codable {
        var tracks: [StoredTrack] = []
        var hourly: [Double] = Array(repeating: 0, count: 24)
        var days: [String: Double] = [:]
        /// 每日每首歌的明细，用于按周 / 月筛选报告。
        var daily: [String: [String: DayTrack]] = [:]
        /// 是否已从旧的播放历史（playback-history.json）补录过播放次数。
        var historyMigrated: Bool = false

        init() {}

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            tracks = try c.decodeIfPresent([StoredTrack].self, forKey: .tracks) ?? []
            hourly = try c.decodeIfPresent([Double].self, forKey: .hourly)
                ?? Array(repeating: 0, count: 24)
            days = try c.decodeIfPresent([String: Double].self, forKey: .days) ?? [:]
            daily = try c.decodeIfPresent([String: [String: DayTrack]].self, forKey: .daily) ?? [:]
            historyMigrated = try c.decodeIfPresent(Bool.self, forKey: .historyMigrated) ?? false
        }
    }

    private let file: URL
    private var stored = Stored()
    private var dirty = false
    private var flushTask: Task<Void, Never>?
    private var writeTask: Task<Void, Never>?

    init(file: URL = CodaPaths.applicationSupport.appendingPathComponent("listening-stats.json")) {
        self.file = file
        load()
    }

    // MARK: - Recording

    /// Adds audible listening time for a song. Called frequently while playing;
    /// only the in-memory totals change until `flush()` or the batch timer runs.
    func addListening(_ track: Track, seconds: Double, at date: Date = .now) {
        guard seconds.isFinite, seconds > 0 else { return }
        let clamped = min(seconds, 60)
        upsert(track) { item in
            item.seconds += clamped
            item.lastPlayedAt = date
        }
        let hour = Calendar.current.component(.hour, from: date)
        if stored.hourly.indices.contains(hour) { stored.hourly[hour] += clamped }
        let key = dayKey(date)
        stored.days[key, default: 0] += clamped
        var day = stored.daily[key] ?? [:]
        let id = String(track.id)
        var entry = day[id] ?? DayTrack()
        entry.seconds += clamped
        day[id] = entry
        stored.daily[key] = day
        dirty = true
        scheduleFlush()
    }

    /// Counts one play of a song. Publishes at once so the report and the
    /// library entry card reflect a new play without waiting for the batch.
    func addPlay(_ track: Track) {
        upsert(track) { item in
            item.playCount += 1
            item.lastPlayedAt = .now
        }
        let key = dayKey(.now)
        var day = stored.daily[key] ?? [:]
        let id = String(track.id)
        var entry = day[id] ?? DayTrack()
        entry.plays += 1
        day[id] = entry
        stored.daily[key] = day
        dirty = true
        flushTask?.cancel()
        flushTask = nil
        publishAndSave()
    }

    /// Publishes pending totals and writes them to disk.
    func flush() {
        flushTask?.cancel()
        flushTask = nil
        guard dirty else { return }
        publishAndSave()
    }

    private func upsert(_ track: Track, _ mutate: (inout StoredTrack) -> Void) {
        if let index = stored.tracks.firstIndex(where: { $0.track.id == track.id }) {
            stored.tracks[index].track = track
            mutate(&stored.tracks[index])
        } else {
            var item = StoredTrack(track: track, playCount: 0, seconds: 0, lastPlayedAt: nil)
            mutate(&item)
            stored.tracks.append(item)
        }
    }

    private func scheduleFlush() {
        guard flushTask == nil else { return }
        flushTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard !Task.isCancelled else { return }
            self?.flushTask = nil
            self?.publishAndSave()
        }
    }

    private func publishAndSave() {
        snapshot = makeSnapshot()
        guard dirty else { return }
        dirty = false
        guard let data = try? JSONEncoder().encode(stored) else { return }
        let previous = writeTask
        let file = self.file
        writeTask = Task.detached(priority: .utility) { [data, file] in
            await previous?.value
            do {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                try data.write(to: file, options: .atomic)
            } catch {
                // Statistics are best-effort; playback must never be affected.
            }
        }
    }

    // MARK: - Persistence

    private func load() {
        if let data = try? Data(contentsOf: file),
           let decoded = try? JSONDecoder().decode(Stored.self, from: data) {
            stored = decoded
            if stored.hourly.count != 24 { stored.hourly = Array(repeating: 0, count: 24) }
        }
        migrateLegacyHistory()
        snapshot = makeSnapshot()
    }

    /// 旧版本只记录了 playback-history.json（每首歌最近一次播放），
    /// 没有听歌统计。首次升级时把这些记录补进报告，避免报告看起来被清空。
    private func migrateLegacyHistory() {
        guard !stored.historyMigrated else { return }
        stored.historyMigrated = true
        dirty = true
        let legacy = file.deletingLastPathComponent().appendingPathComponent("playback-history.json")
        if let data = try? Data(contentsOf: legacy),
           let entries = try? JSONDecoder().decode([LegacyEntry].self, from: data) {
            for entry in entries {
                upsert(entry.track) { item in
                    item.playCount += 1
                    if let last = item.lastPlayedAt {
                        item.lastPlayedAt = max(last, entry.playedAt)
                    } else {
                        item.lastPlayedAt = entry.playedAt
                    }
                }
                let key = dayKey(entry.playedAt)
                var day = stored.daily[key] ?? [:]
                var trackDay = day[String(entry.track.id)] ?? DayTrack()
                trackDay.plays += 1
                day[String(entry.track.id)] = trackDay
                stored.daily[key] = day
            }
        }
        publishAndSave()
    }

    private struct LegacyEntry: Codable {
        let track: Track
        let playedAt: Date
    }

    private func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    // MARK: - Queries

    /// 近 N 天每天的收听秒数，用于入口卡上的迷你柱图（第 0 项是最早的一天）。
    func dailySeconds(days: Int) -> [Double] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        var result: [Double] = []
        for offset in stride(from: days - 1, through: 0, by: -1) {
            if let day = calendar.date(byAdding: .day, value: -offset, to: today) {
                result.append(stored.days[dayKey(day)] ?? 0)
            } else {
                result.append(0)
            }
        }
        return result
    }

    /// 指定范围的报告快照。
    func snapshot(for range: ListeningRange) -> ListeningStatsSnapshot {
        guard let days = range.days else { return snapshot }
        return makeSnapshot(days: days)
    }

    // MARK: - Snapshot

    private func makeSnapshot(days: Int? = nil) -> ListeningStatsSnapshot {
        var s = ListeningStatsSnapshot()
        if let days {
            return makeRangeSnapshot(days: days)
        }
        let items = stored.tracks.filter { $0.playCount > 0 || $0.seconds > 0 }
        s.totalSeconds = items.reduce(0) { $0 + $1.seconds }
        s.distinctTracks = items.count
        s.hourly = stored.hourly
        s.peakHour = stored.hourly.enumerated().max { $0.element < $1.element }?.offset ?? 0

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        var active = 0
        for offset in 0..<30 {
            if let day = calendar.date(byAdding: .day, value: -offset, to: today) {
                let key = dayKey(day)
                if (stored.days[key] ?? 0) > 0 || !(stored.daily[key] ?? [:]).isEmpty {
                    active += 1
                }
            }
        }
        s.activeDays = active

        let sortedTracks = items.sorted {
            if $0.playCount != $1.playCount { return $0.playCount > $1.playCount }
            if $0.seconds != $1.seconds { return $0.seconds > $1.seconds }
            return ($0.lastPlayedAt ?? .distantPast) > ($1.lastPlayedAt ?? .distantPast)
        }
        s.topTracks = sortedTracks.prefix(10).map {
            ListeningTrackStat(track: $0.track, playCount: $0.playCount, seconds: $0.seconds)
        }

        var artists: [String: (plays: Int, seconds: Double)] = [:]
        for item in items {
            for name in Set(item.track.artists.map(\.name).filter { !$0.isEmpty }) {
                var value = artists[name] ?? (plays: 0, seconds: 0)
                value.plays += item.playCount
                value.seconds += item.seconds
                artists[name] = value
            }
        }
        s.totalArtists = artists.count
        s.topArtists = artists.map {
            ListeningArtistStat(name: $0.key, playCount: $0.value.plays, seconds: $0.value.seconds)
        }
        .sorted {
            if $0.playCount != $1.playCount { return $0.playCount > $1.playCount }
            if $0.seconds != $1.seconds { return $0.seconds > $1.seconds }
            return $0.name < $1.name
        }
        .prefix(10)
        .map { $0 }

        return s
    }

    /// 按天明细聚合出近 N 天的报告。旧数据没有 daily 明细时，退化为按全部统计展示。
    private func makeRangeSnapshot(days: Int) -> ListeningStatsSnapshot {
        var s = ListeningStatsSnapshot()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let trackByID = Dictionary(stored.tracks.map { ($0.track.id, $0.track) },
                                   uniquingKeysWith: { first, _ in first })
        var perTrack: [Int: (plays: Int, seconds: Double)] = [:]
        var active = 0
        for offset in 0..<days {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            let key = dayKey(day)
            if (stored.days[key] ?? 0) > 0 || !(stored.daily[key] ?? [:]).isEmpty { active += 1 }
            for (idKey, entry) in stored.daily[key] ?? [:] {
                guard let id = Int(idKey) else { continue }
                var value = perTrack[id] ?? (plays: 0, seconds: 0)
                value.plays += entry.plays
                value.seconds += entry.seconds
                perTrack[id] = value
            }
        }
        s.activeDays = active
        s.totalSeconds = perTrack.values.reduce(0) { $0 + $1.seconds }
        s.distinctTracks = perTrack.count

        // 时段分布没有按天拆分，沿用全部统计的形状。
        s.hourly = stored.hourly
        s.peakHour = stored.hourly.enumerated().max { $0.element < $1.element }?.offset ?? 0

        let sorted = perTrack.compactMap { id, value -> ListeningTrackStat? in
            guard let track = trackByID[id] else { return nil }
            return ListeningTrackStat(track: track, playCount: value.plays, seconds: value.seconds)
        }
        .sorted {
            if $0.playCount != $1.playCount { return $0.playCount > $1.playCount }
            if $0.seconds != $1.seconds { return $0.seconds > $1.seconds }
            return $0.track.name < $1.track.name
        }
        s.topTracks = Array(sorted.prefix(10))

        var artists: [String: (plays: Int, seconds: Double)] = [:]
        for item in sorted {
            for name in Set(item.track.artists.map(\.name).filter { !$0.isEmpty }) {
                var value = artists[name] ?? (plays: 0, seconds: 0)
                value.plays += item.playCount
                value.seconds += item.seconds
                artists[name] = value
            }
        }
        s.totalArtists = artists.count
        s.topArtists = artists.map {
            ListeningArtistStat(name: $0.key, playCount: $0.value.plays, seconds: $0.value.seconds)
        }
        .sorted {
            if $0.playCount != $1.playCount { return $0.playCount > $1.playCount }
            if $0.seconds != $1.seconds { return $0.seconds > $1.seconds }
            return $0.name < $1.name
        }
        .prefix(10)
        .map { $0 }
        return s
    }
}

/// Shared formatting for listening durations.
enum ListeningFormat {
    static func hours(_ seconds: Double) -> String {
        let value = max(0, seconds) / 3600
        if value >= 10 { return String(Int(value.rounded())) }
        if value == 0 { return "0" }
        let text = String(format: "%.1f", value)
        return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
    }

    static func minutes(_ seconds: Double) -> String {
        guard seconds > 0 else { return "—" }
        if seconds < 60 { return "<1 分钟" }
        return "\(max(1, Int((seconds / 60).rounded()))) 分钟"
    }
}
