import Foundation
import os.log

/// Echos 扩展（Extension）清单：一个带 `echos.json` + `index.js` 的目录，
/// 或打包成 `.echosplugin`（zip）的安装包。
///
/// 机制参考 Coda 0.1.6 的插件系统，但这是 Echos 自己的格式：
///  - 声明式能力 `capabilities`：`sources@1`（音源）、`rules@1`（排序/过滤）、`events@1`（播放事件）
///  - 权限显式声明：`net`（网络）、`storage`（本机存储）
///  - 域名白名单 `hosts`：`*` 或 `*.example.com`
///  - 不认识的声明被忽略，方便以后加新能力
struct EchosExtensionManifest: Codable, Hashable, Sendable {
    static let formatVersion = 1
    static let knownCapabilities: Set<String> = ["sources@1", "rules@1", "events@1"]
    static let permissions: Set<String> = ["net", "storage"]

    /// 多语言文本：字符串或 `{ "zh-Hans": "…", "en": "…" }`。
    struct Text: Codable, Hashable, Sendable {
        var values: [String: String]

        init(_ text: String) { values = ["": text] }

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let text = try? container.decode(String.self) {
                values = ["": text]
            } else {
                values = try container.decode([String: String].self)
            }
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            if values.count == 1, let text = values[""] {
                try container.encode(text)
            } else {
                try container.encode(values)
            }
        }

        var localized: String {
            for language in Locale.preferredLanguages {
                if let text = values[language] { return text }
                let base = String(language.prefix { $0 != "-" })
                if let match = values.first(where: { $0.key == base || $0.key.hasPrefix(base + "-") }) {
                    return match.value
                }
            }
            return values[""] ?? values["zh-Hans"] ?? values["en"]
                ?? values.sorted { $0.key < $1.key }.first?.value ?? ""
        }
    }

    var echos: Int
    var id: String
    var name: Text
    var version: String
    var author: String?
    var description: Text?
    var main: String
    var permissions: [String]?
    var hosts: [String]?
    var capabilities: [String]?

    var permissionSet: Set<String> { Set(permissions ?? []) }
    var capabilitySet: Set<String> { Set(capabilities ?? []).intersection(Self.knownCapabilities) }
}

/// 已安装的扩展。
struct InstalledExtension: Codable, Identifiable, Hashable, Sendable {
    enum Origin: Codable, Hashable, Sendable {
        case file(String)
        case url(String)
        case development(String)

        var title: String {
            switch self {
            case .file(let name): return String(localized: "文件：\(name)")
            case .url(let url): return String(localized: "网址：\(url)")
            case .development(let path): return String(localized: "开发目录：\(path)")
            }
        }
    }

    var manifest: EchosExtensionManifest
    var digest: String
    var origin: Origin
    var installedAt: Date
    var isEnabled: Bool

    var id: String { manifest.id }
}

enum EchosExtensionFailure: LocalizedError, Equatable {
    case notZip
    case tooLarge
    case missingManifest
    case invalidManifest(String)
    case unsupportedFormat
    case missingMain
    case duplicateID(String)
    case missingFile
    case script(String)

    var errorDescription: String? {
        switch self {
        case .notZip: return String(localized: "扩展包不是有效的 zip / .echosplugin")
        case .tooLarge: return String(localized: "扩展包超过 5 MB 上限")
        case .missingManifest: return String(localized: "扩展包里没有 echos.json")
        case .invalidManifest(let reason): return String(localized: "扩展清单无效：\(reason)")
        case .unsupportedFormat: return String(localized: "不支持的扩展格式版本")
        case .missingMain: return String(localized: "扩展包里没有入口脚本")
        case .duplicateID(let id): return String(localized: "已安装同 ID 的扩展：\(id)")
        case .missingFile: return String(localized: "找不到这个扩展")
        case .script(let message): return message
        }
    }
}
