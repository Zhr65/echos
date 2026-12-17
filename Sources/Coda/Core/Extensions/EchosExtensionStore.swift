import Combine
import CryptoKit
import Foundation
import os.log

/// Echos 的轻量扩展系统：安装、启用、运行时、事件分发与排序规则。
///
/// 与上游 Coda 的插件系统相比，这里刻意做小：
///  - 一个扩展 = `echos.json` + `index.js`（可打包成 `.echosplugin`）
///  - 三种能力：`sources@1`（当前不接管官方平台，保留给未来）、`rules@1`、`events@1`
///  - 权限：`net`（受 hosts 白名单约束）+ `storage`
///  - 不预置扩展源、不预置任何扩展，也不从云端同步；用户自己装。
@MainActor
final class EchosExtensionStore: ObservableObject {
    static let shared = EchosExtensionStore()

    enum Status: Equatable {
        case idle
        case running
        case failed(String)
    }

    @Published private(set) var extensions: [InstalledExtension] = []
    @Published private(set) var statuses: [String: Status] = [:]
    @Published private(set) var lastErrors: [String: String] = [:]

    private static let log = Logger(subsystem: "com.echos.music", category: "extensions")
    private var runtimes: [String: EchosExtensionRuntime] = [:]
    private let fileURL: URL

    private struct Registry: Codable {
        var extensions: [InstalledExtension] = []
    }

    init(fileURL: URL = CodaPaths.applicationSupport
        .appendingPathComponent("Extensions", isDirectory: true)
        .appendingPathComponent("registry.json")) {
        self.fileURL = fileURL
        load()
    }

    private var packagesDirectory: URL {
        fileURL.deletingLastPathComponent().appendingPathComponent("packages", isDirectory: true)
    }

    private func package(_ id: String) -> URL {
        packagesDirectory.appendingPathComponent(id, isDirectory: true)
    }

    // MARK: - Persistence

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let registry = try? JSONDecoder().decode(Registry.self, from: data) else { return }
        extensions = registry.extensions.filter {
            FileManager.default.fileExists(atPath: package($0.id).path)
        }
        for ext in extensions where !ext.isEnabled {
            statuses[ext.id] = .idle
        }
    }

    private func save() {
        let registry = Registry(extensions: extensions)
        guard let data = try? JSONEncoder().encode(registry) else { return }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }

    // MARK: - Install

    /// 从 zip / `.echosplugin` 数据安装。
    func install(data: Data, origin: InstalledExtension.Origin, replacing: Bool = false) throws -> InstalledExtension {
        let staging = FileManager.default.temporaryDirectory
            .appendingPathComponent("echos-ext-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: staging) }

        try EchosExtensionArchive.extract(data, to: staging)
        let manifestURL = staging.appendingPathComponent("echos.json")
        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            throw EchosExtensionFailure.missingManifest
        }
        let manifest: EchosExtensionManifest
        do {
            manifest = try JSONDecoder().decode(EchosExtensionManifest.self,
                                                from: Data(contentsOf: manifestURL))
        } catch {
            throw EchosExtensionFailure.invalidManifest(error.localizedDescription)
        }
        guard manifest.echos == EchosExtensionManifest.formatVersion else {
            throw EchosExtensionFailure.unsupportedFormat
        }
        guard !manifest.id.isEmpty, manifest.id.count <= 64 else {
            throw EchosExtensionFailure.invalidManifest("id 为空或过长")
        }
        guard let mainData = try? Data(contentsOf: staging.appendingPathComponent(manifest.main)),
              !mainData.isEmpty else {
            throw EchosExtensionFailure.missingMain
        }
        if !replacing, extensions.contains(where: { $0.id == manifest.id }) {
            throw EchosExtensionFailure.duplicateID(manifest.id)
        }
        // 安装前先验证脚本能加载。
        let runtime = EchosExtensionRuntime(manifest: manifest)
        do {
            try runtime.load(script: String(decoding: mainData, as: UTF8.self))
        } catch {
            throw EchosExtensionFailure.script(error.localizedDescription)
        }
        runtime.close()

        let digest = try EchosExtensionArchive.digest(of: staging)
        let target = package(manifest.id)
        if FileManager.default.fileExists(atPath: target.path) {
            try? FileManager.default.removeItem(at: target)
        }
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: staging, to: target)
        let installed = InstalledExtension(manifest: manifest, digest: digest, origin: origin,
                                           installedAt: Date(), isEnabled: true)
        if let index = extensions.firstIndex(where: { $0.id == manifest.id }) {
            extensions[index] = installed
        } else {
            extensions.append(installed)
        }
        save()
        return installed
    }

    func install(url: URL) async throws -> InstalledExtension {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw EchosExtensionFailure.script("HTTP \(http.statusCode)")
        }
        return try install(data: data, origin: .url(url.lastPathComponent))
    }

    func remove(_ id: String) {
        stopRuntime(id)
        extensions.removeAll { $0.id == id }
        statuses[id] = nil
        lastErrors[id] = nil
        EchosExtensionStorage.shared.clear(id)
        try? FileManager.default.removeItem(at: package(id))
        save()
    }

    // MARK: - Enable / disable

    func setEnabled(_ id: String, _ enabled: Bool) {
        guard let index = extensions.firstIndex(where: { $0.id == id }) else { return }
        extensions[index].isEnabled = enabled
        save()
        if enabled {
            start(id)
        } else {
            stopRuntime(id)
            statuses[id] = .idle
        }
    }

    /// 启动全部已启用的扩展。
    func bootstrap() async {
        for ext in extensions where ext.isEnabled {
            start(ext.id)
        }
    }

    private func start(_ id: String) {
        guard let ext = extensions.first(where: { $0.id == id }) else { return }
        guard runtimes[id] == nil else {
            statuses[id] = .running
            return
        }
        let dir = package(id)
        let scriptURL = dir.appendingPathComponent(ext.manifest.main)
        guard let data = try? Data(contentsOf: scriptURL) else {
            statuses[id] = .failed(String(localized: "找不到入口脚本"))
            return
        }
        let runtime = EchosExtensionRuntime(manifest: ext.manifest)
        do {
            try runtime.load(script: String(decoding: data, as: UTF8.self))
            runtimes[id] = runtime
            statuses[id] = .running
            lastErrors[id] = nil
        } catch {
            statuses[id] = .failed(error.localizedDescription)
            lastErrors[id] = error.localizedDescription
            Self.log.error("extension=\(id, privacy: .public) start failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func stopRuntime(_ id: String) {
        runtimes.removeValue(forKey: id)?.close()
    }

    // MARK: - Events & rules

    /// 播放事件：songChanged / playState，所有已启用的扩展都会收到。
    func emit(_ event: String, payload: [String: Any]) {
        for (id, runtime) in runtimes where extensions.first(where: { $0.id == id })?.isEnabled == true {
            runtime.emit(event, payload: payload)
        }
    }

    /// 若启用了 `rules@1` 的扩展给出合法顺序，就据此重排队列。
    /// `indices` 是即将播放的队列下标，返回扩展排好后的下标序列。
    func reordered(indices: [Int], payload: [String: Any]) -> [Int]? {
        for ext in extensions where ext.isEnabled && ext.manifest.capabilitySet.contains("rules@1") {
            guard let runtime = runtimes[ext.id],
                  let order = runtime.reorder(count: indices.count, context: payload),
                  order.count == indices.count,
                  Set(order) == Set(0..<indices.count) else { continue }
            return order.map { indices[$0] }
        }
        return nil
    }
}

