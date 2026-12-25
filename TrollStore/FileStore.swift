import Foundation
import Combine

@MainActor
final class FileStore: ObservableObject {
    @Published private(set) var files: [URL] = []

    private let fileManager = FileManager.default

    init() { reload() }

    var libraryUsageBytes: Int64 {
        files.reduce(Int64(0)) { total, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return total + Int64(size)
        }
    }

    var availableDeviceBytes: Int64 {
        let root = URL(fileURLWithPath: NSHomeDirectory())
        return Int64((try? root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? 0)
    }

    func reload() {
        do {
            let directory = try libraryDirectory()
            files = try fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
                options: [.skipsHiddenFiles]
            )
            .filter { $0.lastPathComponent != ".DS_Store" }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
        } catch { files = [] }
    }

    func importFiles(_ urls: [URL]) throws {
        let destinationDirectory = try libraryDirectory()
        defer { reload() }
        for source in urls {
            let hasAccess = source.startAccessingSecurityScopedResource()
            defer { if hasAccess { source.stopAccessingSecurityScopedResource() } }

            let values = try source.resourceValues(forKeys: [.fileSizeKey])
            let expectedSize = Int64(values.fileSize ?? 0)
            let free = availableDeviceBytes
            if expectedSize > 0 && free > 0 && expectedSize + 32 * 1024 * 1024 > free {
                throw libraryError("Không đủ dung lượng iPhone để lưu video/tệp này. Hãy giải phóng bộ nhớ rồi thử lại.")
            }

            let destination = uniqueDestination(for: source, in: destinationDirectory)
            do {
                try fileManager.copyItem(at: source, to: destination)
                let copiedSize = Int64((try destination.resourceValues(forKeys: [.fileSizeKey])).fileSize ?? 0)
                if expectedSize > 0 && copiedSize != expectedSize {
                    try? fileManager.removeItem(at: destination)
                    throw libraryError("Tệp sao chép chưa đầy đủ. Video chưa được thêm vào thư viện.")
                }
            } catch {
                try? fileManager.removeItem(at: destination)
                throw error
            }
        }
    }

    /// Moves a picker-created temporary video into the library without making a second full-size copy.
    /// Both locations are inside this app container, so this is normally a same-volume rename.
    func moveImportedFileAsync(from source: URL) async throws -> URL {
        let directory = try libraryDirectory()
        let destination = uniqueDestination(for: source, in: directory)
        let savedURL = try await Task.detached(priority: .utility) { () throws -> URL in
            let manager = FileManager.default
            guard source.isFileURL, manager.fileExists(atPath: source.path) else {
                throw NSError(domain: "TrollStoreLibrary", code: 31, userInfo: [
                    NSLocalizedDescriptionKey: "Không tìm thấy video tạm để lưu."
                ])
            }
            let expectedSize = Int64((try source.resourceValues(forKeys: [.fileSizeKey])).fileSize ?? 0)
            guard expectedSize > 0 else {
                throw NSError(domain: "TrollStoreLibrary", code: 32, userInfo: [
                    NSLocalizedDescriptionKey: "Video trống hoặc không đọc được."
                ])
            }
            try manager.moveItem(at: source, to: destination)
            let actualSize = Int64((try destination.resourceValues(forKeys: [.fileSizeKey])).fileSize ?? 0)
            guard actualSize == expectedSize else {
                try? manager.removeItem(at: destination)
                throw NSError(domain: "TrollStoreLibrary", code: 33, userInfo: [
                    NSLocalizedDescriptionKey: "Video được chuyển chưa đầy đủ; tệp chưa được thêm vào thư viện."
                ])
            }
            return destination
        }.value
        reload()
        return savedURL
    }

    /// Copies external files off the main actor, one at a time, to keep peak memory and I/O bounded.
    func importFilesAsync(_ urls: [URL]) async throws {
        let directory = try libraryDirectory()
        try await Task.detached(priority: .utility) {
            let manager = FileManager.default
            func nextDestination(for source: URL) -> URL {
                let originalName = source.lastPathComponent
                var candidate = directory.appendingPathComponent(originalName)
                guard manager.fileExists(atPath: candidate.path) else { return candidate }
                let base = source.deletingPathExtension().lastPathComponent
                let ext = source.pathExtension
                var index = 2
                repeat {
                    let name = ext.isEmpty ? "\(base) (\(index))" : "\(base) (\(index)).\(ext)"
                    candidate = directory.appendingPathComponent(name)
                    index += 1
                } while manager.fileExists(atPath: candidate.path)
                return candidate
            }

            for source in urls {
                let hasAccess = source.startAccessingSecurityScopedResource()
                defer { if hasAccess { source.stopAccessingSecurityScopedResource() } }

                let expectedSize = Int64((try source.resourceValues(forKeys: [.fileSizeKey])).fileSize ?? 0)
                let root = URL(fileURLWithPath: NSHomeDirectory())
                let free = Int64((try? root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? 0)
                let reserve: Int64 = 32 * 1024 * 1024
                if expectedSize > 0 && free > 0 && expectedSize > max(0, free - reserve) {
                    throw NSError(domain: "TrollStoreLibrary", code: 20, userInfo: [
                        NSLocalizedDescriptionKey: "Không đủ dung lượng iPhone để lưu video/tệp này. Hãy giải phóng bộ nhớ rồi thử lại."
                    ])
                }

                let destination = nextDestination(for: source)
                do {
                    try manager.copyItem(at: source, to: destination)
                    let copiedSize = Int64((try destination.resourceValues(forKeys: [.fileSizeKey])).fileSize ?? 0)
                    if expectedSize > 0 && copiedSize != expectedSize {
                        try? manager.removeItem(at: destination)
                        throw NSError(domain: "TrollStoreLibrary", code: 21, userInfo: [
                            NSLocalizedDescriptionKey: "Tệp sao chép chưa đầy đủ. Video chưa được thêm vào thư viện."
                        ])
                    }
                } catch {
                    try? manager.removeItem(at: destination)
                    throw error
                }
            }
        }.value
        reload()
    }

    func archiveVideoAsTAR(_ videoURL: URL) throws -> URL {
        let directory = try libraryDirectory()
        let hasAccess = videoURL.startAccessingSecurityScopedResource()
        defer { if hasAccess { videoURL.stopAccessingSecurityScopedResource() } }

        let size = Int64((try videoURL.resourceValues(forKeys: [.fileSizeKey])).fileSize ?? 0)
        guard size > 0 else { throw libraryError("Video trống hoặc không đọc được.") }
        let archiveName = videoURL.deletingPathExtension().lastPathComponent + ".tar"
        let archiveURL = uniqueDestination(for: URL(fileURLWithPath: archiveName), in: directory)
        fileManager.createFile(atPath: archiveURL.path, contents: nil)
        do {
            let output = try FileHandle(forWritingTo: archiveURL)
            defer { try? output.close() }
            var header = Data(repeating: 0, count: 512)
            let entryName = videoURL.lastPathComponent
            guard entryName.utf8.count <= 100 else {
                throw libraryError("Tên video quá dài để đóng gói TAR.")
            }
            header.replaceSubrange(0..<entryName.utf8.count, with: entryName.utf8)
            writeOctal(0o644, into: &header, range: 100..<108)
            writeOctal(0, into: &header, range: 108..<116)
            writeOctal(0, into: &header, range: 116..<124)
            writeOctal(UInt64(size), into: &header, range: 124..<136)
            writeOctal(UInt64(Date().timeIntervalSince1970), into: &header, range: 136..<148)
            for index in 148..<156 { header[index] = 32 }
            header[156] = 48
            header.replaceSubrange(257..<263, with: Array("ustar\0".utf8))
            header.replaceSubrange(263..<265, with: Array("00".utf8))
            let checksum = header.reduce(0) { $0 + Int($1) }
            let checksumText = String(format: "%06o", checksum)
            header.replaceSubrange(148..<154, with: checksumText.utf8)
            header[154] = 0
            header[155] = 32
            try output.write(contentsOf: header)

            let input = try FileHandle(forReadingFrom: videoURL)
            defer { try? input.close() }
            var copied: Int64 = 0
            while true {
                let chunk = try input.read(upToCount: 1024 * 1024) ?? Data()
                if chunk.isEmpty { break }
                try output.write(contentsOf: chunk)
                copied += Int64(chunk.count)
            }
            let padding = (512 - (copied % 512)) % 512
            if padding > 0 { try output.write(contentsOf: Data(repeating: 0, count: Int(padding))) }
            try output.write(contentsOf: Data(repeating: 0, count: 1024))
            let archiveSize = Int64((try archiveURL.resourceValues(forKeys: [.fileSizeKey])).fileSize ?? 0)
            guard archiveSize >= size else { throw libraryError("Tệp TAR chưa được tạo đầy đủ.") }
            reload()
            return archiveURL
        } catch {
            try? fileManager.removeItem(at: archiveURL)
            throw error
        }
    }

    /// Extracts regular files from a TAR archive into TrollStoreLibrary.
    /// Reads in bounded chunks so large video archives are not loaded into memory.
    func extractTAR(_ archiveURL: URL) throws -> [URL] {
        let hasAccess = archiveURL.startAccessingSecurityScopedResource()
        defer { if hasAccess { archiveURL.stopAccessingSecurityScopedResource() } }

        let input = try FileHandle(forReadingFrom: archiveURL)
        defer { try? input.close() }
        let directory = try libraryDirectory()
        var extracted: [URL] = []

        func readExact(_ count: Int) throws -> Data {
            var result = Data()
            while result.count < count {
                let part = try input.read(upToCount: count - result.count) ?? Data()
                if part.isEmpty { break }
                result.append(part)
            }
            guard result.count == count else {
                throw libraryError("Tệp TAR bị cắt hoặc không hợp lệ.")
            }
            return result
        }

        func octalValue(_ data: Data, _ range: Range<Int>) throws -> Int64 {
            let bytes = data[range]
            let text = String(decoding: bytes, as: UTF8.self)
                .trimmingCharacters(in: CharacterSet(charactersIn: " \0"))
            guard !text.isEmpty else { return 0 }
            guard let value = Int64(text, radix: 8), value >= 0 else {
                throw libraryError("Tiêu đề TAR có kích thước không hợp lệ.")
            }
            return value
        }

        do {
            while true {
                guard let header = try input.read(upToCount: 512), header.count == 512 else { break }
                if header.allSatisfy({ $0 == 0 }) { break }

                let nameBytes = header[0..<100].prefix { $0 != 0 }
                let name = String(decoding: nameBytes, as: UTF8.self)
                let prefixBytes = header[345..<500].prefix { $0 != 0 }
                let prefix = String(decoding: prefixBytes, as: UTF8.self)
                let relativeName = prefix.isEmpty ? name : prefix + "/" + name
                let size = try octalValue(header, 124..<136)
                let type = header[156]
                guard size <= Int64.max - 511 else {
                    throw libraryError("Kích thước mục trong TAR vượt giới hạn.")
                }

                let isRegularFile = type == 0 || type == 48
                if isRegularFile {
                    let safeComponents = relativeName.split(separator: "/").filter {
                        $0 != "." && $0 != ".."
                    }
                    guard !safeComponents.isEmpty,
                          !relativeName.hasPrefix("/"),
                          safeComponents.count == relativeName.split(separator: "/").count else {
                        throw libraryError("TAR chứa đường dẫn không an toàn; đã dừng giải nén.")
                    }
                    let safeName = safeComponents.joined(separator: "_")
                    let proposed = directory.appendingPathComponent(safeName)
                    let destination = uniqueDestination(for: proposed, in: directory)
                    guard fileManager.createFile(atPath: destination.path, contents: nil) else {
                        throw libraryError("Không thể tạo tệp khi giải nén TAR.")
                    }

                    do {
                        let output = try FileHandle(forWritingTo: destination)
                        defer { try? output.close() }
                        var remaining = size
                        while remaining > 0 {
                            let amount = Int(min(remaining, 1024 * 1024))
                            let chunk = try readExact(amount)
                            try output.write(contentsOf: chunk)
                            remaining -= Int64(chunk.count)
                        }
                        let actual = Int64((try destination.resourceValues(forKeys: [.fileSizeKey])).fileSize ?? 0)
                        guard actual == size else {
                            throw libraryError("Tệp giải nén chưa đầy đủ.")
                        }
                        extracted.append(destination)
                    } catch {
                        try? fileManager.removeItem(at: destination)
                        throw error
                    }
                } else {
                    var remaining = size
                    while remaining > 0 {
                        let amount = Int(min(remaining, 1024 * 1024))
                        _ = try readExact(amount)
                        remaining -= Int64(amount)
                    }
                }

                let padding = (512 - (size % 512)) % 512
                if padding > 0 { _ = try readExact(Int(padding)) }
            }
            reload()
            return extracted
        } catch {
            extracted.forEach { try? fileManager.removeItem(at: $0) }
            reload()
            throw error
        }
    }

    func saveImage(data: Data, preferredName: String) throws -> URL {
        guard !data.isEmpty else { throw libraryError("Ảnh trống hoặc không đọc được.") }
        let directory = try libraryDirectory()
        let cleaned = URL(fileURLWithPath: preferredName).lastPathComponent
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        let name = cleaned.isEmpty ? "Image-\(UUID().uuidString).jpg" : cleaned
        let destination = uniqueDestination(for: directory.appendingPathComponent(name), in: directory)
        try data.write(to: destination, options: .atomic)
        reload()
        return destination
    }

    func saveVideo(data: Data, preferredName: String) throws -> URL {
        guard !data.isEmpty else { throw libraryError("Video trống hoặc không đọc được.") }
        let directory = try libraryDirectory()
        let cleaned = URL(fileURLWithPath: preferredName).lastPathComponent
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        let name = cleaned.isEmpty ? "Video-\(UUID().uuidString).mov" : cleaned
        let destination = uniqueDestination(for: directory.appendingPathComponent(name), in: directory)
        try data.write(to: destination, options: .atomic)
        reload()
        return destination
    }

    func remove(_ url: URL) {
        do { try fileManager.removeItem(at: url); reload() }
        catch { }
    }

    private func writeOctal(_ value: UInt64, into data: inout Data, range: Range<Int>) {
        let width = range.count - 1
        let text = String(value, radix: 8)
        let padded = String(repeating: "0", count: max(0, width - text.count)) + text
        data.replaceSubrange(range.lowerBound..<(range.upperBound - 1), with: padded.suffix(width).utf8)
        data[range.upperBound - 1] = 0
    }

    private func libraryError(_ message: String) -> NSError {
        NSError(domain: "TrollStoreLibrary", code: 20, userInfo: [NSLocalizedDescriptionKey: message])
    }

    private func libraryDirectory() throws -> URL {
        let documents = try fileManager.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let directory = documents.appendingPathComponent("TrollStoreLibrary", isDirectory: true)
        if !fileManager.fileExists(atPath: directory.path) {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        return directory
    }

    private func uniqueDestination(for source: URL, in directory: URL) -> URL {
        let originalName = source.lastPathComponent
        var candidate = directory.appendingPathComponent(originalName)
        guard fileManager.fileExists(atPath: candidate.path) else { return candidate }
        let base = source.deletingPathExtension().lastPathComponent
        let ext = source.pathExtension
        var index = 2
        repeat {
            let name = ext.isEmpty ? "\(base) (\(index))" : "\(base) (\(index)).\(ext)"
            candidate = directory.appendingPathComponent(name)
            index += 1
        } while fileManager.fileExists(atPath: candidate.path)
        return candidate
    }
}
