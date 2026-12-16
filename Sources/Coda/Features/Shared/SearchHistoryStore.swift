import SwiftUI

/// 搜索页顶部的最近搜索记录（本地保存，最多 10 条）。
@MainActor
final class SearchHistoryStore: ObservableObject {
    static let shared = SearchHistoryStore()

    @Published private(set) var items: [String] = []

    private static let key = "echos.searchHistory"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        items = defaults.stringArray(forKey: Self.key) ?? []
    }

    func record(_ keyword: String) {
        let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 1 else { return }
        items.removeAll { $0.caseInsensitiveCompare(text) == .orderedSame }
        items.insert(text, at: 0)
        if items.count > 10 { items = Array(items.prefix(10)) }
        defaults.set(items, forKey: Self.key)
    }

    func remove(_ keyword: String) {
        items.removeAll { $0 == keyword }
        defaults.set(items, forKey: Self.key)
    }

    func clear() {
        items = []
        defaults.removeObject(forKey: Self.key)
    }
}
