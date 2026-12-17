import Foundation
import zlib

/// Echos 扩展包读取：`.echosplugin` / `.zip`，仅支持 stored(0) 与 deflated(8)，
/// 拒绝加密、ZIP64 与越界路径。没有第三方依赖，全部由 zlib 完成。
enum EchosExtensionArchive {
    static let sizeLimit = 5 * 1024 * 1024

    private struct Entry {
        let name: String
        let method: UInt16
        let compressedSize: Int
        let size: Int
        let localOffset: Int
        let crc: UInt32
    }

    /// 把 `data` 解包到 `directory`。支持包内顶层只有一个文件夹的情况。
    static func extract(_ data: Data, to directory: URL) throws {
        guard data.count <= sizeLimit else { throw EchosExtensionFailure.tooLarge }
        let entries = try centralDirectory(data)
        let names = entries.map(\.name).filter { !$0.hasSuffix("/") && !$0.hasPrefix("__MACOSX/") }
        let prefix: String = {
            guard !names.contains("echos.json") else { return "" }
            let tops = Set(names.compactMap {
                let parts = $0.split(separator: "/")
                return parts.count == 2 ? String(parts[0]) : nil
            })
            if tops.count == 1, let top = tops.first, names.contains("\(top)/echos.json") {
                return top + "/"
            }
            return ""
        }()
        var total = 0
        for entry in entries {
            guard !entry.name.hasSuffix("/"), !entry.name.hasPrefix("__MACOSX/"),
                  entry.name.hasPrefix(prefix) else { continue }
            let relative = String(entry.name.dropFirst(prefix.count))
            let parts = relative.split(separator: "/")
            guard !relative.hasPrefix("/"), !parts.contains(".."), !parts.isEmpty,
                  !relative.contains("\\") else {
                throw EchosExtensionFailure.invalidManifest("不安全的路径：\(entry.name)")
            }
            let content = try contents(of: entry, in: data)
            total += content.count
            guard total <= sizeLimit * 2 else { throw EchosExtensionFailure.tooLarge }
            let target = directory.appendingPathComponent(relative)
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try content.write(to: target)
        }
    }

    static func digest(of directory: URL) throws -> String {
        var parts: [String] = []
        let base = directory.standardizedFileURL.path
        guard let enumerator = FileManager.default.enumerator(at: directory,
                                                             includingPropertiesForKeys: [.isRegularFileKey]) else {
            throw EchosExtensionFailure.missingFile
        }
        for case let url as URL in enumerator {
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            var relative = url.standardizedFileURL.path
            if relative.hasPrefix(base) { relative = String(relative.dropFirst(base.count)) }
            relative = relative.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard !relative.hasPrefix(".") else { continue }
            let data = try Data(contentsOf: url)
            parts.append(relative + ":" + String(data.count) + ":" + data.prefix(32).base64EncodedString())
        }
        return parts.sorted().joined(separator: "|")
    }

    // MARK: - Zip

    private static func centralDirectory(_ data: Data) throws -> [Entry] {
        let bytes = [UInt8](data)
        guard bytes.count >= 22 else { throw EchosExtensionFailure.notZip }
        var end = -1
        var index = bytes.count - 22
        let lowest = max(0, bytes.count - 22 - 65_535)
        while index >= lowest {
            if bytes[index] == 0x50, bytes[index + 1] == 0x4b,
               bytes[index + 2] == 0x05, bytes[index + 3] == 0x06 {
                end = index; break
            }
            index -= 1
        }
        guard end >= 0 else { throw EchosExtensionFailure.notZip }
        let count = Int(u16(bytes, end + 10))
        var offset = Int(u32(bytes, end + 16))
        guard count != 0xffff, offset != 0xffff_ffff else { throw EchosExtensionFailure.notZip }
        var entries: [Entry] = []
        for _ in 0..<count {
            guard offset + 46 <= bytes.count, u32(bytes, offset) == 0x0201_4b50 else {
                throw EchosExtensionFailure.notZip
            }
            let flags = u16(bytes, offset + 8)
            guard flags & 0x1 == 0 else { throw EchosExtensionFailure.notZip }
            let method = u16(bytes, offset + 10)
            let crc = u32(bytes, offset + 16)
            let compressed = Int(u32(bytes, offset + 20))
            let size = Int(u32(bytes, offset + 24))
            let nameLength = Int(u16(bytes, offset + 28))
            let extraLength = Int(u16(bytes, offset + 30))
            let commentLength = Int(u16(bytes, offset + 32))
            let local = Int(u32(bytes, offset + 42))
            guard offset + 46 + nameLength <= bytes.count else { throw EchosExtensionFailure.notZip }
            let name = String(decoding: bytes[(offset + 46)..<(offset + 46 + nameLength)], as: UTF8.self)
            entries.append(Entry(name: name, method: method, compressedSize: compressed,
                                 size: size, localOffset: local, crc: crc))
            offset += 46 + nameLength + extraLength + commentLength
        }
        return entries
    }

    private static func contents(of entry: Entry, in data: Data) throws -> Data {
        guard entry.localOffset + 30 <= data.count else { throw EchosExtensionFailure.notZip }
        let bytes = [UInt8](data)
        let start = entry.localOffset
        guard u32(bytes, start) == 0x0403_4b50 else { throw EchosExtensionFailure.notZip }
        let nameLength = Int(u16(bytes, start + 26))
        let extraLength = Int(u16(bytes, start + 28))
        let body = start + 30 + nameLength + extraLength
        guard body + entry.compressedSize <= data.count else { throw EchosExtensionFailure.notZip }
        let raw = data.subdata(in: body..<(body + entry.compressedSize))
        let content: Data
        switch entry.method {
        case 0: content = raw
        case 8:
            do { content = try EchosExtensionSupport.inflate(raw) }
            catch { throw EchosExtensionFailure.notZip }
        default: throw EchosExtensionFailure.notZip
        }
        guard content.count == entry.size else { throw EchosExtensionFailure.notZip }
        return content
    }

    private static func u16(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
        UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8
    }

    private static func u32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
        UInt32(bytes[offset]) | UInt32(bytes[offset + 1]) << 8
            | UInt32(bytes[offset + 2]) << 16 | UInt32(bytes[offset + 3]) << 24
    }
}

/// 扩展运行时需要的最小原生工具：zlib inflate。
enum EchosExtensionSupport {
    static func inflate(_ data: Data) throws -> Data {
        var stream = z_stream()
        guard inflateInit2_(&stream, -15, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            throw EchosExtensionFailure.script("zlib init failed")
        }
        defer { inflateEnd(&stream) }
        var output = Data()
        let chunk = 64 * 1024
        var buffer = [UInt8](repeating: 0, count: chunk)
        var status: Int32 = Z_OK
        try data.withUnsafeBytes { (input: UnsafeRawBufferPointer) in
            stream.next_in = UnsafeMutablePointer(mutating: input.bindMemory(to: Bytef.self).baseAddress)
            stream.avail_in = uInt(data.count)
            repeat {
                try buffer.withUnsafeMutableBufferPointer { out in
                    stream.next_out = out.baseAddress
                    stream.avail_out = uInt(chunk)
                    status = zlib.inflate(&stream, Z_NO_FLUSH)
                    guard status == Z_OK || status == Z_STREAM_END
                            || (status == Z_BUF_ERROR && stream.avail_out == 0) else {
                        throw EchosExtensionFailure.script("zlib \(status)")
                    }
                    output.append(out.baseAddress!, count: chunk - Int(stream.avail_out))
                }
                if output.count > 32 * 1024 * 1024 {
                    throw EchosExtensionFailure.tooLarge
                }
                if status == Z_OK, stream.avail_in == 0, stream.avail_out != 0 { break }
            } while status != Z_STREAM_END
        }
        return output
    }
}
