import Compression
import Foundation
import zlib

/// The little of the ZIP format a widget package needs, read and written in memory.
///
/// Nothing is extracted to disk here, so an archive is judged whole before any of it lands anywhere:
/// names that leave the folder, links and archives that unpack into something huge are refused.
enum ZipArchive {
    static let maximumSize = 50 * 1024 * 1024
    static let maximumEntries = 500

    /// The files of an archive by their path. Folders and what the Finder adds are left out.
    static func read(_ data: Data) throws -> [String: Data] {
        guard data.count <= maximumSize else { throw WidgetPackageError.tooBig }
        let bytes = [UInt8](data)
        func u16(_ at: Int) throws -> Int {
            guard at >= 0, at + 2 <= bytes.count else { throw WidgetPackageError.damaged }
            return Int(bytes[at]) | Int(bytes[at + 1]) << 8
        }
        func u32(_ at: Int) throws -> Int { try u16(at) | (try u16(at + 2)) << 16 }

        // The end record is last, followed only by a comment of at most 65535 bytes.
        var end = bytes.count - 22
        while end >= 0, end >= bytes.count - 22 - 0xFFFF, (try u32(end)) != 0x0605_4b50 { end -= 1 }
        guard end >= 0, try u32(end) == 0x0605_4b50 else { throw WidgetPackageError.damaged }
        let count = try u16(end + 10)
        guard count <= maximumEntries else { throw WidgetPackageError.tooBig }

        var files: [String: Data] = [:]
        var seen = Set<String>()
        var total = 0
        var at = try u32(end + 16)
        for _ in 0..<count {
            guard try u32(at) == 0x0201_4b50 else { throw WidgetPackageError.damaged }
            let flags = try u16(at + 8)
            let method = try u16(at + 10)
            let checksum = try u32(at + 16)
            let packed = try u32(at + 20)
            let size = try u32(at + 24)
            let nameLength = try u16(at + 28)
            let mode = try u32(at + 38) >> 16
            let local = try u32(at + 42)
            let next = at + 46 + nameLength + (try u16(at + 30)) + (try u16(at + 32))
            guard at + 46 + nameLength <= bytes.count,
                  let name = String(bytes: bytes[(at + 46)..<(at + 46 + nameLength)], encoding: .utf8) else {
                throw WidgetPackageError.damaged
            }
            at = next

            if name.hasPrefix("__MACOSX/") || (name as NSString).lastPathComponent == ".DS_Store" { continue }
            guard isSafe(name) else { throw WidgetPackageError.unsafePath(name) }
            // Links could point anywhere; folders come with the files in them.
            let type = mode & 0o170000
            guard type == 0 || type == 0o100000 || type == 0o040000 else { throw WidgetPackageError.unsafePath(name) }
            if name.hasSuffix("/") { continue }
            // The default file system ignores case: two such names would be one file.
            guard seen.insert(name.lowercased()).inserted else { throw WidgetPackageError.unsafePath(name) }
            guard flags & 1 == 0, method == 0 || method == 8 else { throw WidgetPackageError.damaged }
            total += size
            guard size <= maximumSize, total <= maximumSize else { throw WidgetPackageError.tooBig }

            guard try u32(local) == 0x0403_4b50 else { throw WidgetPackageError.damaged }
            let start = local + 30 + (try u16(local + 26)) + (try u16(local + 28))
            guard start + packed <= bytes.count else { throw WidgetPackageError.damaged }
            let stored = Data(bytes[start..<(start + packed)])
            let content = method == 0 ? stored : try inflate(stored, size: size)
            guard content.count == size, crc(content) == checksum else { throw WidgetPackageError.damaged }
            files[name] = content
        }
        return files
    }

    /// An archive of `files`, uncompressed. Paths in `executable` are marked as programs.
    static func write(_ files: [String: Data], executable: Set<String> = []) -> Data {
        var body = Data()
        var directory = Data()
        func append(_ value: Int, _ bytes: Int, to data: inout Data) {
            for shift in 0..<bytes { data.append(UInt8(truncatingIfNeeded: value >> (8 * shift))) }
        }
        for (name, content) in files.sorted(by: { $0.key < $1.key }) {
            let path = Data(name.utf8)
            // Version needed, UTF-8 names, stored, 1 January 1980, checksum, both sizes, name length.
            var common = Data()
            for (value, width) in [(20, 2), (0x0800, 2), (0, 2), (0, 2), (0x21, 2), (Int(crc(content)), 4),
                                   (content.count, 4), (content.count, 4), (path.count, 2), (0, 2)] {
                append(value, width, to: &common)
            }
            let offset = body.count
            append(0x0403_4b50, 4, to: &body)
            body += common + path + content

            append(0x0201_4b50, 4, to: &directory)
            append(0x0314, 2, to: &directory)  // made on Unix, so the permissions count
            directory += common
            append(0, 6, to: &directory)  // comment, disk, internal attributes
            append((executable.contains(name) ? 0o100755 : 0o100644) << 16, 4, to: &directory)
            append(offset, 4, to: &directory)
            directory += path
        }
        var result = body + directory
        append(0x0605_4b50, 4, to: &result)
        append(0, 4, to: &result)
        append(files.count, 2, to: &result)
        append(files.count, 2, to: &result)
        append(directory.count, 4, to: &result)
        append(body.count, 4, to: &result)
        append(0, 2, to: &result)
        return result
    }

    /// A relative path that stays where it is put.
    static func isSafe(_ path: String) -> Bool {
        guard !path.isEmpty, !path.hasPrefix("/"), !path.contains("\\"), !path.contains("\0") else { return false }
        var parts = path.split(separator: "/", omittingEmptySubsequences: false)
        if parts.last == "" { parts.removeLast() }
        return !parts.isEmpty && parts.allSatisfy { !$0.isEmpty && !$0.hasPrefix(".") }
    }

    /// Never writes more than `size`, so a file cannot grow past what it declares.
    private static func inflate(_ data: Data, size: Int) throws -> Data {
        // One byte more, to notice content longer than declared.
        var result = [UInt8](repeating: 0, count: size + 1)
        let written = data.withUnsafeBytes { source -> Int in
            guard let base = source.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return compression_decode_buffer(&result, result.count, base, data.count, nil, COMPRESSION_ZLIB)
        }
        guard written == size else { throw WidgetPackageError.damaged }
        return Data(result[0..<size])
    }

    private static func crc(_ data: Data) -> UInt32 {
        data.withUnsafeBytes {
            UInt32(crc32(0, $0.bindMemory(to: UInt8.self).baseAddress, uInt($0.count)))
        }
    }
}
