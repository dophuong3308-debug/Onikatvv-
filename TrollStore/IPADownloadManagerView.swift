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
            .appendingPathComponent("TrollStoreLibrary/Downloads", isDirectory: true)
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
            let ext = url.pathExtension.lowercased()
            guard ["ipa", "tipa"].contains(ext) else {
                throw NSError(domain: "IPADownload", code: 2,
                              userInfo: [NSLocalizedDescriptionKey: "Liên kết phải tải trực tiếp tệp .ipa hoặc .tipa."])
            }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let safeName = appName.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
            var target = folder.appendingPathComponent("\(safeName).\(ext)")
            if FileManager.default.fileExists(atPath: target.path) {
                target = folder.appendingPathComponent("\(safeName)-\(Int(Date().timeIntervalSince1970)).\(ext)")
            }
            try FileManager.default.moveItem(at: temp, to: target)
            reload()
            message = "Đã tải xong: \(target.lastPathComponent)"
        } catch { message = "Không tải được tệp: \(error.localizedDescription)" }
    }

    private func reload() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey]))
            ?.filter { ["ipa", "tipa"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending } ?? []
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
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
