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
