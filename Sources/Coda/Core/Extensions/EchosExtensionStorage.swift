import Foundation

/// 每个扩展独立的一小块键值存储（UserDefaults 命名空间），最大 1 MB。
/// 脚本回调在扩展队列上执行，因此这些方法不绑定到主线程；UserDefaults 本身线程安全。
final class EchosExtensionStorage: @unchecked Sendable {
    static let shared = EchosExtensionStorage()

    private let defaults = UserDefaults.standard
    private let limit = 1024 * 1024

    private func namespace(_ id: String, _ key: String) -> String {
        "echos.ext.\(id).\(key)"
    }

    func get(_ id: String, key: String) -> String? {
        defaults.string(forKey: namespace(id, key))
    }

    func set(_ id: String, key: String, value: String) {
        let current = defaults.string(forKey: namespace(id, key)) ?? ""
        let next = value
        // 简单容量保护：同一个扩展总量不超过约 1 MB。
        if next.utf8.count > limit || current.utf8.count + next.utf8.count > limit * 2 { return }
        defaults.set(next, forKey: namespace(id, key))
    }

    func clear(_ id: String) {
        let prefix = "echos.ext.\(id)."
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(prefix) {
            defaults.removeObject(forKey: key)
        }
    }
}
