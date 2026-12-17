import Foundation
import JavaScriptCore
import os.log

/// 单个 Echos 扩展的 JavaScriptCore 运行时。
/// 扩展脚本通过 `globalThis.echos` 使用宿主能力：
///   echos.request(url, options) -> Promise
///   echos.storage.get/set
///   echos.on('songChanged', fn) / echos.on('playState', fn)
///   echos.reorder(list)            // 排序规则（rules@1）
///   echos.log / echos.toast
///
/// 网络访问受 manifest.hosts 白名单限制，且需要 `net` 权限。
final class EchosExtensionRuntime: @unchecked Sendable {
    struct HostRequest: Codable, Sendable {
        var id: String
        var url: String
        var method: String
        var headers: [String: String]?
        var body: String?
        var timeout: Double?
    }

    private static let log = Logger(subsystem: "com.echos.music", category: "extensions")

    let manifest: EchosExtensionManifest
    private let queue = DispatchQueue(label: "com.echos.music.extension")
    private var context: JSContext?
    private var isClosed = false

    init(manifest: EchosExtensionManifest) {
        self.manifest = manifest
    }

    func load(script: String) throws {
        try queue.sync {
            guard let context = JSContext(virtualMachine: JSVirtualMachine()) else {
                throw EchosExtensionFailure.script(String(localized: "无法创建脚本运行环境"))
            }
            self.context = context
            context.exceptionHandler = { [manifest] _, exception in
                Self.log.error("extension=\(manifest.id, privacy: .public) exception=\(exception?.toString() ?? "", privacy: .public)")
            }
            installHost(in: context)
            context.evaluateScript(EchosExtensionHost.script)
            // 先装垫片，再执行扩展脚本；脚本用 `activate()` 注册监听/规则。
            context.objectForKeyedSubscript("__echos_hostsetup__")?.call(withArguments: [])
            if let error = context.exception {
                context.exception = nil
                throw EchosExtensionFailure.script(error.toString())
            }
            context.evaluateScript(script)
            if let error = context.exception {
                context.exception = nil
                throw EchosExtensionFailure.script(error.toString())
            }
            // 调用可选的 activate()。
            context.objectForKeyedSubscript("activate")?.call(withArguments: [])
            if let error = context.exception {
                context.exception = nil
                throw EchosExtensionFailure.script(error.toString())
            }
        }
    }

    /// 发出播放事件；回调异常只记录到日志，不影响播放。
    func emit(_ event: String, payload: [String: Any]) {
        queue.async { [weak self] in
            guard let self, let context = self.context, !self.isClosed,
                  let data = try? JSONSerialization.data(withJSONObject: payload),
                  let json = String(data: data, encoding: .utf8) else { return }
            context.objectForKeyedSubscript("__echos_emit__")?.call(withArguments: [event, json])
            if let error = context.exception {
                context.exception = nil
                Self.log.warning("extension=\(self.manifest.id, privacy: .public) event=\(event, privacy: .public) error=\(error, privacy: .public)")
            }
        }
    }

    /// 让扩展对即将播放的队列做一次排序（rules@1）。返回新的下标顺序（0..<count），失败返回 nil。
    func reorder(count: Int, context payload: [String: Any]) -> [Int]? {
        guard manifest.capabilitySet.contains("rules@1") else { return nil }
        return queue.sync {
            guard let context = self.context, !self.isClosed,
                  let data = try? JSONSerialization.data(withJSONObject: payload),
                  let json = String(data: data, encoding: .utf8) else { return nil }
            let result = context.objectForKeyedSubscript("__echos_reorder__")?.call(withArguments: [json])
            if let error = context.exception {
                context.exception = nil
                Self.log.warning("extension=\(self.manifest.id, privacy: .public) reorder error=\(error, privacy: .public)")
                return nil
            }
            guard let array = result?.toArray() as? [Int], array.count == count else { return nil }
            return array
        }
    }

    func close() {
        queue.async { [weak self] in
            self?.isClosed = true
            self?.context = nil
        }
    }

    // MARK: - Host bridge

    private func installHost(in context: JSContext) {
        let host = JSValue(newObjectIn: context)
        let manifest = self.manifest

        let logFunction: @convention(block) (String) -> Void = { message in
            Self.log.info("extension=\(manifest.id, privacy: .public) \(message, privacy: .public)")
        }
        host?.setObject(logFunction, forKeyedSubscript: "log" as NSString)

        let toastFunction: @convention(block) (String) -> Void = { message in
            Task { @MainActor in
                ToastCenter.shared.show(message)
            }
        }
        host?.setObject(toastFunction, forKeyedSubscript: "toast" as NSString)

        let storageGet: @convention(block) (String) -> String? = { key in
            EchosExtensionStorage.shared.get(manifest.id, key: key)
        }
        let storageSet: @convention(block) (String, String) -> Void = { key, value in
            EchosExtensionStorage.shared.set(manifest.id, key: key, value: value)
        }
        host?.setObject(storageGet, forKeyedSubscript: "storageGet" as NSString)
        host?.setObject(storageSet, forKeyedSubscript: "storageSet" as NSString)

        let requestFunction: @convention(block) (String) -> Void = { [weak self] json in
            self?.performRequest(json)
        }
        host?.setObject(requestFunction, forKeyedSubscript: "request" as NSString)

        context.setObject(host, forKeyedSubscript: "__echos_host__" as NSString)
    }

    private func performRequest(_ json: String) {
        guard manifest.permissionSet.contains("net") else {
            Self.log.warning("extension=\(self.manifest.id, privacy: .public) request denied: no net permission")
            return
        }
        guard let data = json.data(using: .utf8),
              let request = try? JSONDecoder().decode(HostRequest.self, from: data),
              let url = URL(string: request.url), url.host != nil else { return }
        guard Self.allowed(url, hosts: manifest.hosts ?? []) else {
            Self.log.warning("extension=\(self.manifest.id, privacy: .public) request denied: host not allowed")
            return
        }
        var urlRequest = URLRequest(url: url, timeoutInterval: min(request.timeout ?? 15, 30))
        urlRequest.httpMethod = (request.method ?? "GET").uppercased()
        for (key, value) in request.headers ?? [:] {
            urlRequest.setValue(value, forHTTPHeaderField: key)
        }
        if let body = request.body, !body.isEmpty {
            urlRequest.httpBody = Data(body.utf8)
        }
        let id = request.id
        let task = URLSession.shared.dataTask(with: urlRequest) { [weak self] data, response, error in
            guard let self else { return }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let text = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let payload: [String: Any] = [
                "id": id,
                "ok": error == nil && (200..<300).contains(status),
                "status": status,
                "body": text,
                "error": error?.localizedDescription ?? "",
            ]
            self.deliver(payload)
        }
        task.resume()
    }

    private func deliver(_ payload: [String: Any]) {
        queue.async { [weak self] in
            guard let self, let context = self.context, !self.isClosed,
                  let data = try? JSONSerialization.data(withJSONObject: payload),
                  let json = String(data: data, encoding: .utf8) else { return }
            context.objectForKeyedSubscript("__echos_request_done__")?.call(withArguments: [json])
        }
    }

    /// `*` 任意网站；`*.example.com` 匹配子域名（含本身）；其余按后缀匹配。
    static func allowed(_ url: URL, hosts: [String]) -> Bool {
        guard let host = url.host?.lowercased(), !host.isEmpty else { return false }
        for entry in hosts {
            let rule = entry.lowercased()
            if rule == "*" { return true }
            if rule.hasPrefix("*.") {
                let suffix = String(rule.dropFirst(2))
                if host == suffix || host.hasSuffix("." + suffix) { return true }
            } else if host == rule || host.hasSuffix("." + rule) {
                return true
            }
        }
        return false
    }
}
