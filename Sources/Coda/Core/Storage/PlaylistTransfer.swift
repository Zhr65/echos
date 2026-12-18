import Foundation

// MARK: - 歌单跨平台传输
//
// Echos 自有实现：源平台读歌单 → 目标平台搜索匹配 → 新建歌单 → 分批写入 → 报告。
// 不依赖 Coda 的任何私有结构，全部使用 Echos 自己的统一模型（Track / PlaylistSummary）。

// MARK: 匹配

enum TransferMatchQuality: String, Codable {
    case exact, probable, uncertain
    var title: String {
        switch self {
        case .exact: return "精确匹配"
        case .probable: return "大致匹配"
        case .uncertain: return "待确认"
        }
    }
}

struct PlaylistTransferMatch: Codable, Hashable {
    let sourceTitle: String
    let sourceArtists: String
    let targetTrack: Track?
    let quality: TransferMatchQuality
    let score: Double
    /// 目标平台上原本就在歌单里的歌（用于去重）
    var alreadyInTarget: Bool = false
}

struct PlaylistTransferItem: Codable, Hashable {
    let sourceTrack: Track
    var match: PlaylistTransferMatch?
    var state: State = .pending
    var error: String?

    enum State: String, Codable {
        case pending, matched, skipped, added, existing, failed
    }
}

/// 在目标平台上为一批歌曲找同一录音的目标歌曲。
enum PlaylistTransferMatcher {
    private static let versionWords = ["live", "remix", "伴奏", "instrumental", "karaoke", "dj", "demo", "acoustic", "现场"]

    /// 归一化：小写、去括号版本词、去空白与标点。
    static func normalize(_ text: String) -> String {
        var value = text.lowercased()
        if let range = value.range(of: "（[^）]*）|"[^"]*"|【[^】]*】", options: .regularExpression) {
            value.removeSubrange(range)
        }
        if let range = value.range(of: "\\([^)]*\\)", options: .regularExpression) {
            value.removeSubrange(range)
        }
        let dropped = CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)
        value = value.components(separatedBy: dropped).joined()
        return value
    }

    private static func hasVersionTag(_ text: String) -> Bool {
        let lowered = text.lowercased()
        return versionWords.contains { lowered.contains($0) }
    }

    /// 匹配加分：标题归一化相等 + 艺人集合交集 + 时长容差。
    static func score(source: Track, candidate: Track) -> Double {
        let sourceTitle = normalize(source.name)
        let candidateTitle = normalize(candidate.name)
        var total = 0.0

        if sourceTitle == candidateTitle {
            total += 0.55
        } else if !sourceTitle.isEmpty, !candidateTitle.isEmpty,
                  sourceTitle.contains(candidateTitle) || candidateTitle.contains(sourceTitle) {
            total += 0.3
        } else {
            return 0
        }

        if hasVersionTag(source.name) != hasVersionTag(candidate.name) { total -= 0.25 }

        let sourceArtists = Set(source.artists.map { normalize($0.name) })
        let candidateArtists = Set(candidate.artists.map { normalize($0.name) })
        if !sourceArtists.isDisjoint(with: candidateArtists) {
            total += 0.25
        } else if source.artistNames.contains(candidate.artistNames) || candidate.artistNames.contains(source.artistNames) {
            total += 0.15
        }

        let diff = abs(Double(source.durationMS) - Double(candidate.durationMS))
        if source.durationMS > 0, candidate.durationMS > 0, diff <= 5000 {
            total += 0.2
        } else if diff <= 15000 {
            total += 0.08
        }

        if source.album.name == candidate.album.name, !source.album.name.isEmpty { total += 0.05 }
        return total
    }

    static func quality(for score: Double) -> TransferMatchQuality {
        if score >= 0.85 { return .exact }
        if score >= 0.55 { return .probable }
        return .uncertain
    }

    /// 目标平台搜索关键词：优先使用「歌名 歌手」。
    static func query(for track: Track) -> String {
        let artist = track.artists.first?.name ?? ""
        return artist.isEmpty ? track.name : "\(track.name) \(artist)"
    }
}

// MARK: 传输任务

@MainActor
final class PlaylistTransferSession: ObservableObject {
    enum Stage: Equatable {
        case idle, loading, matching, matched, creating, writing, finished, failed(String)
        var title: String {
            switch self {
            case .idle: return "等待开始"
            case .loading: return "读取歌单…"
            case .matching: return "匹配歌曲…"
            case .matched: return "等待确认"
            case .creating: return "新建目标歌单…"
            case .writing: return "写入目标歌单…"
            case .finished: return "完成"
            case .failed(let message): return message
            }
        }
    }

    let sourceProvider: MusicProvider
    let sourcePlaylistID: Int
    let sourcePlaylistName: String
    let targetProvider: MusicProvider

    @Published var stage: Stage = .idle
    @Published var items: [PlaylistTransferItem] = []
    @Published var targetPlaylistName: String
    @Published var progress: Double = 0
    @Published var targetPlaylistID: Int?
    @Published var resultMessage: String?

    init(source: MusicProvider, playlistID: Int, name: String, target: MusicProvider) {
        self.sourceProvider = source
        self.sourcePlaylistID = playlistID
        self.sourcePlaylistName = name
        self.targetProvider = target
        self.targetPlaylistName = name
        stage = .idle
    }

    private var isCancelled = false
    func cancel() { isCancelled = true }

    /// 读取源歌单全部曲目，逐首在目标平台搜索并打分。
    func match() async {
        stage = .loading
        isCancelled = false
        do {
            let detail = try await readPlaylist()
            let tracks = detail.tracks
            guard !tracks.isEmpty else {
                stage = .failed("源歌单没有歌曲")
                return
            }
            items = tracks.map { PlaylistTransferItem(sourceTrack: $0) }
            stage = .matching
            progress = 0
            for index in items.indices {
                if isCancelled { return }
                let source = items[index].sourceTrack
                do {
                    let found = try await searchOnTarget(source)
                    items[index].match = found
                    items[index].state = found?.targetTrack == nil ? .skipped : .matched
                } catch {
                    items[index].state = .failed
                    items[index].error = error.localizedDescription
                }
                progress = Double(index + 1) / Double(items.count)
            }
            stage = .matched
        } catch {
            stage = .failed(error.localizedDescription)
        }
    }

    /// 源平台读取完整歌单详情。
    private func readPlaylist() async throws -> PlaylistDetail {
        try await MusicProviderContext.scope(sourceProvider) {
            try await NeteaseAPI.playlistDetail(id: sourcePlaylistID).playlist
        }
    }

    /// 目标平台搜索并选最高分。
    private func searchOnTarget(_ track: Track) async throws -> PlaylistTransferMatch? {
        let query = PlaylistTransferMatcher.query(for: track)
        return try await MusicProviderContext.scope(targetProvider) {
            let result = try await NeteaseAPI.search(query, type: .songs, limit: 20, offset: 0)
            let candidates = result.songs ?? []
            let best = candidates
                .map { (candidate: $0, score: PlaylistTransferMatcher.score(source: track, candidate: $0)) }
                .max { $0.score < $1.score }
            guard let best, best.score > 0 else {
                return PlaylistTransferMatch(sourceTitle: track.name,
                                             sourceArtists: track.artistNames,
                                             targetTrack: nil,
                                             quality: .uncertain,
                                             score: 0)
            }
            return PlaylistTransferMatch(sourceTitle: track.name,
                                         sourceArtists: track.artistNames,
                                         targetTrack: best.candidate,
                                         quality: PlaylistTransferMatcher.quality(for: best.score),
                                         score: best.score)
        }
    }

    private func checkDuplicate(_ match: PlaylistTransferMatch?) -> Bool {
        guard let track = match?.targetTrack else { return false }
        return existingTargetIDs.contains(track.id)
    }

    /// 当前目标歌单已包含的歌曲 ID（新建歌单时为空）。
    private var existingTargetIDs: Set<Int> = []

    /// 创建目标歌单并写入所有已匹配曲目。
    func write() async {
        guard stage == .matched || stage == .finished else { return }
        stage = .creating
        do {
            let newID = try await createTargetPlaylist()
            targetPlaylistID = newID
            let matched = items.indices.filter { items[$0].match?.targetTrack != nil }
            guard !matched.isEmpty else {
                stage = .failed("没有匹配到可写入的歌曲")
                return
            }
            stage = .writing
            progress = 0
            var offset = 0
            while offset < matched.count {
                if isCancelled { return }
                let batch = Array(matched[offset..<min(offset + 100, matched.count)])
                try await writeTracks(batch.compactMap { items[$0].match?.targetTrack?.id }, into: newID)
                for index in batch where items[index].match?.targetTrack != nil {
                    items[index].state = .added
                }
                offset += batch.count
                progress = Double(offset) / Double(matched.count)
            }
            stage = .finished
            resultMessage = "已创建「\(targetPlaylistName)」并写入 \(matched.count) 首"
        } catch {
            stage = .failed(error.localizedDescription)
        }
    }

    private func createTargetPlaylist() async throws -> Int {
        try await MusicProviderContext.scope(targetProvider) {
            guard let id = try await NeteaseAPI.createPlaylist(name: targetPlaylistName, isPrivate: false) else {
                throw MusicProviderError.missingTrack
            }
            return id
        }
    }

    private func writeTracks(_ ids: [Int], into playlistID: Int) async throws {
        try await MusicProviderContext.scope(targetProvider) {
            try await NeteaseAPI.playlistTracks(op: "add", playlistID: playlistID, trackIDs: ids)
        }
    }
}
