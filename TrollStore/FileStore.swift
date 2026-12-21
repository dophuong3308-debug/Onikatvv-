import Foundation
import Combine

@MainActor
final class FileStore: ObservableObject {
    @Published private(set) var files: [URL] = []

    private let fileManager = FileManager.default

    init() {
        reload()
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
        } catch {
            files = []
        }
    }

    func importFiles(_ urls: [URL]) throws {
        let destinationDirectory = try libraryDirectory()
        // Refresh even if a later item in a multi-file import fails.
        defer { reload() }
        for source in urls {
            let hasAccess = source.startAccessingSecurityScopedResource()
            defer {
                if hasAccess { source.stopAccessingSecurityScopedResource() }
            }

            let destination = uniqueDestination(for: source, in: destinationDirectory)
            try fileManager.copyItem(at: source, to: destination)
        }
    }


    func saveImage(data: Data, preferredName: String) throws -> URL {
        guard !data.isEmpty else {
            throw NSError(domain: "TrollStoreLibrary", code: 1, userInfo: [NSLocalizedDescriptionKey: "Ảnh trống hoặc không đọc được."])
        }
        let directory = try libraryDirectory()
        let cleaned = URL(fileURLWithPath: preferredName).lastPathComponent
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        let name = cleaned.isEmpty ? "Image-\(UUID().uuidString).jpg" : cleaned
        let source = directory.appendingPathComponent(name)
        let destination = uniqueDestination(for: source, in: directory)
        try data.write(to: destination, options: .atomic)
        reload()
        return destination
    }

    func saveVideo(data: Data, preferredName: String) throws -> URL {
        guard !data.isEmpty else {
            throw NSError(domain: "TrollStoreLibrary", code: 3, userInfo: [NSLocalizedDescriptionKey: "Video trống hoặc không đọc được."])
        }
        let directory = try libraryDirectory()
        let cleaned = URL(fileURLWithPath: preferredName).lastPathComponent
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        let name = cleaned.isEmpty ? "Video-\(UUID().uuidString).mov" : cleaned
        let source = directory.appendingPathComponent(name)
        let destination = uniqueDestination(for: source, in: directory)
        try data.write(to: destination, options: .atomic)
        reload()
        return destination
    }

    func remove(_ url: URL) {
        do {
            try fileManager.removeItem(at: url)
            reload()
        } catch {
            // Keep the item visible if the file could not be removed.
        }
    }

    private func libraryDirectory() throws -> URL {
        let documents = try fileManager.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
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
