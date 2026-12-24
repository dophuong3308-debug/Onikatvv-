import SwiftUI
import UIKit

/// Download IPA/TIPA from a user-provided direct HTTPS URL and save under the app name.
struct IPADownloadManagerView: View {
    @State private var appName = ""
    @State private var downloadURL = ""
    @State private var isDownloading = false
    @State private var message: String?
    @State private var files: [URL] = []
    @State private var shareURL: URL?

    private var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TrollStoreLibrary", isDirectory: true)
    }

    var body: some View {
        List {
            Section("Tải ứng dụng IPA/TIPA") {
                TextField("Tên ứng dụng (ví dụ: Nova AI)", text: $appName)
                TextField("Liên kết tải trực tiếp HTTPS", text: $downloadURL)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button { Task { await download() } } label: {
                    if isDownloading { HStack { ProgressView(); Text("Đang tải…") } }
                    else { Label("Tải tệp về", systemImage: "arrow.down.circle.fill") }
                }
                .disabled(isDownloading || appName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !validURL)
            }
            Section("Tệp đã tải về") {
                if files.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "arrow.down.doc").font(.largeTitle).foregroundStyle(.secondary)
                        Text("Chưa có tệp tải về").font(.headline)
                        Text("Tệp tải thành công sẽ xuất hiện tại đây với tên ứng dụng.")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 24)
                } else {
                    ForEach(files, id: \.absoluteString) { file in
                        HStack {
                            Image(systemName: "app.fill").foregroundStyle(.cyan)
                            VStack(alignment: .leading) {
                                Text(file.lastPathComponent).lineLimit(1)
                                Text(Self.size(file)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button { shareURL = file } label: { Image(systemName: "square.and.arrow.up") }
                                .buttonStyle(.borderless)
                        }
                    }
                    .onDelete(perform: delete)
                }
            }
            Section {
                Text("Chỉ dùng liên kết tải trực tiếp từ nguồn đáng tin cậy. Tải về không xác minh, ký hoặc cài đặt ứng dụng. Tên tệp được đặt theo tên ứng dụng bạn nhập.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Tải tệp ứng dụng")
        .onAppear(perform: reload)
        .sheet(item: Binding(get: { shareURL.map(DownloadShareItem.init(url:)) },
                             set: { shareURL = $0?.url })) { item in
            DownloadShareSheet(url: item.url)
        }
        .alert("Thông báo", isPresented: Binding(get: { message != nil },
                                                 set: { if !$0 { message = nil } })) {
            Button("Đóng", role: .cancel) { message = nil }
        } message: { Text(message ?? "") }
    }

    private var validURL: Bool {
        guard let url = URL(string: downloadURL.trimmingCharacters(in: .whitespacesAndNewlines)) else { return false }
        return url.scheme?.lowercased() == "https" && url.host != nil
    }

    @MainActor private func download() async {
        guard let url = URL(string: downloadURL.trimmingCharacters(in: .whitespacesAndNewlines)) else { return }
        isDownloading = true
        defer { isDownloading = false }
        do {
            let (temp, response) = try await URLSession.shared.download(from: url)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw NSError(domain: "IPADownload", code: http.statusCode,
                              userInfo: [NSLocalizedDescriptionKey: "Máy chủ trả về HTTP \(http.statusCode)."])
            }
            let httpResponse = response as? HTTPURLResponse
            let finalURL = httpResponse?.url ?? url
            guard finalURL.scheme?.lowercased() == "https" else {
                throw NSError(domain: "IPADownload", code: 5,
                              userInfo: [NSLocalizedDescriptionKey: "Máy chủ chuyển hướng sang kết nối không an toàn. Chỉ chấp nhận HTTPS."])
            }
            let suggestedName = httpResponse?.suggestedFilename ?? finalURL.lastPathComponent
            let ext = URL(fileURLWithPath: suggestedName).pathExtension.lowercased()
            guard ["ipa", "tipa"].contains(ext) else {
                throw NSError(domain: "IPADownload", code: 2,
                              userInfo: [NSLocalizedDescriptionKey: "Không nhận diện được phần mở rộng .ipa hoặc .tipa từ phản hồi tải xuống."])
            }
            let handle = try FileHandle(forReadingFrom: temp)
            let signature = try handle.read(upToCount: 4) ?? Data()
            try handle.close()
            let isZipArchive = signature.count >= 4 && signature[0] == 0x50 && signature[1] == 0x4B
                && ([0x03, 0x05, 0x07].contains(signature[2]))
            guard isZipArchive else {
                throw NSError(domain: "IPADownload", code: 3,
                              userInfo: [NSLocalizedDescriptionKey: "Tệp tải về không phải kho ZIP hợp lệ."])
            }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let rawName = appName.trimmingCharacters(in: .whitespacesAndNewlines)
            let noControlCharacters = String(rawName.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) })
            let safeName = noControlCharacters
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
                .replacingOccurrences(of: "\\", with: "-")
                .replacingOccurrences(of: "?", with: "-")
                .replacingOccurrences(of: "*", with: "-")
                .trimmingCharacters(in: CharacterSet(charactersIn: " ."))
            guard !safeName.isEmpty else {
                throw NSError(domain: "IPADownload", code: 4,
                              userInfo: [NSLocalizedDescriptionKey: "Tên ứng dụng không hợp lệ."])
            }
            var target = folder.appendingPathComponent("\(safeName).\(ext)")
            if FileManager.default.fileExists(atPath: target.path) {
                target = folder.appendingPathComponent("\(safeName)-\(UUID().uuidString.prefix(8)).\(ext)")
            }
            try FileManager.default.moveItem(at: temp, to: target)
            reload()
            message = "Đã tải xong: \(target.lastPathComponent)"
        } catch { message = "Không tải được tệp: \(error.localizedDescription)" }
    }

    private func reload() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let directoryContents = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        files = directoryContents
            .filter { ["ipa", "tipa"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }

    private func delete(_ offsets: IndexSet) {
        offsets.forEach { try? FileManager.default.removeItem(at: files[$0]) }
        reload()
    }

    private static func size(_ url: URL) -> String {
        let n = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file)
    }
}

private struct DownloadShareItem: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
    init(url: URL) { self.url = url }
}

private struct DownloadShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let popover = controller.popoverPresentationController {
            popover.sourceView = controller.view
            popover.sourceRect = CGRect(x: controller.view.bounds.midX, y: controller.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        return controller
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
