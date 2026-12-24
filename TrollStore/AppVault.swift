import SwiftUI
import UIKit
import WebKit
import UniformTypeIdentifiers

struct AppVaultItem: Identifiable, Codable, Equatable {
    var id: UUID
    var anonymousID: String?
    var name: String
    var bundleIdentifier: String
    var launchURL: String
    var symbol: String
    var userData: String
    var appStoreURL: String?
    var websiteURL: String?
    var sourceFileName: String?

    init(id: UUID = UUID(), name: String, bundleIdentifier: String = "", launchURL: String = "", symbol: String = "app.fill", userData: String = "", appStoreURL: String? = nil, websiteURL: String? = nil, sourceFileName: String? = nil) {
        self.id = id
        self.anonymousID = UUID().uuidString
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.launchURL = launchURL
        self.symbol = symbol
        self.userData = userData
        self.appStoreURL = appStoreURL
        self.websiteURL = websiteURL
        self.sourceFileName = sourceFileName
    }
}

@MainActor
final class AppVaultStore: ObservableObject {
    @Published private(set) var items: [AppVaultItem] = []
    private let fileManager = FileManager.default

    private var storageURL: URL? {
        guard let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        return documents.appendingPathComponent("TrollStoreLibrary", isDirectory: true)
            .appendingPathComponent("AppVault.json", isDirectory: false)
    }

    var importedFilesDirectory: URL? {
        guard let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        return documents.appendingPathComponent("TrollStoreLibrary", isDirectory: true)
            .appendingPathComponent("AppVaultFiles", isDirectory: true)
    }

    init() { load() }

    func load() {
        guard let url = storageURL,
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([AppVaultItem].self, from: data) else {
            items = []
            return
        }
        items = decoded
    }

    func add(name: String, bundleIdentifier: String, launchURL: String, appStoreURL: String = "", websiteURL: String = "", sourceFileName: String? = nil) {
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedName.isEmpty else { return }
        items.append(AppVaultItem(
            name: cleanedName,
            bundleIdentifier: bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines),
            launchURL: launchURL.trimmingCharacters(in: .whitespacesAndNewlines),
            appStoreURL: appStoreURL.trimmingCharacters(in: .whitespacesAndNewlines),
            websiteURL: websiteURL.trimmingCharacters(in: .whitespacesAndNewlines),
            sourceFileName: sourceFileName
        ))
        save()
    }

    func update(_ item: AppVaultItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index] = item
        save()
    }

    func remove(_ id: UUID) {
        if let item = items.first(where: { $0.id == id }),
           let fileName = item.sourceFileName,
           let directory = importedFilesDirectory {
            try? fileManager.removeItem(at: directory.appendingPathComponent(fileName))
        }
        items.removeAll { $0.id == id }
        save()
    }

    private func save() {
        guard let url = storageURL else { return }
        do {
            try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(items)
            try data.write(to: url, options: .atomic)
        } catch {
            // Keep the in-memory list intact; the next successful save persists it.
        }
    }
}

struct AddVaultAppSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var bundleID = ""
    @State private var launchURL = ""
    @State private var appStoreURL = ""
    @State private var websiteURL = ""
    @State private var downloadURL = ""
    @State private var isDownloading = false
    @State private var selectedFileName: String?
    @State private var fileStatus: String?
    @State private var showingFileImporter = false
    @State private var importError: String?
    let onAdd: (String, String, String, String, String, String?) -> Void

    private var allowedImportTypes: [UTType] {
        ["ipa", "tipa", "zip"].compactMap { UTType(filenameExtension: $0) }
    }

    @MainActor
    private func downloadArchiveFromURL() async {
        let rawURL = downloadURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: rawURL), url.scheme?.lowercased() == "https", url.host != nil else {
            importError = "URL phải là liên kết HTTPS hợp lệ."
            return
        }
        isDownloading = true
        defer { isDownloading = false }
        do {
            let (temporaryURL, response) = try await URLSession.shared.download(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw NSError(domain: "AppVaultImport", code: 2, userInfo: [NSLocalizedDescriptionKey: "Máy chủ không trả về tệp thành công."])
            }
            let finalURL = http.url ?? url
            guard finalURL.scheme?.lowercased() == "https" else {
                throw NSError(domain: "AppVaultImport", code: 3, userInfo: [NSLocalizedDescriptionKey: "Đường dẫn chuyển hướng không còn dùng HTTPS."])
            }
            let suggested = http.suggestedFilename ?? finalURL.lastPathComponent
            let ext = URL(fileURLWithPath: suggested).pathExtension.lowercased()
            guard ["ipa", "tipa", "zip"].contains(ext) else {
                throw NSError(domain: "AppVaultImport", code: 4, userInfo: [NSLocalizedDescriptionKey: "URL phải trả về tệp có đuôi .ipa, .tipa hoặc .zip."])
            }
            let handle = try FileHandle(forReadingFrom: temporaryURL)
            let signature = try handle.read(upToCount: 4) ?? Data()
            try handle.close()
            guard signature.count >= 4, signature[0] == 0x50, signature[1] == 0x4B,
                  [0x03, 0x05, 0x07].contains(signature[2]) else {
                throw NSError(domain: "AppVaultImport", code: 5, userInfo: [NSLocalizedDescriptionKey: "Nội dung tải về không có chữ ký kho ZIP hợp lệ."])
            }
            let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("TrollStoreLibrary/AppVaultFiles", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let enteredName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let rawBase = URL(fileURLWithPath: suggested).deletingPathExtension().lastPathComponent
            let base = (enteredName.isEmpty ? rawBase : enteredName)
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
            let safeBase = String(base.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) })
                .trimmingCharacters(in: CharacterSet(charactersIn: " ."))
            guard !safeBase.isEmpty else {
                throw NSError(domain: "AppVaultImport", code: 6, userInfo: [NSLocalizedDescriptionKey: "Không tạo được tên tệp an toàn."])
            }
            var destination = directory.appendingPathComponent("\(safeBase).\(ext)")
            if FileManager.default.fileExists(atPath: destination.path) {
                destination = directory.appendingPathComponent("\(safeBase)-\(UUID().uuidString.prefix(8)).\(ext)")
            }
            try FileManager.default.moveItem(at: temporaryURL, to: destination)
            selectedFileName = destination.lastPathComponent
            if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { name = rawBase }
            fileStatus = "Đã tải và lưu tệp vào kho riêng. Chưa cài đặt hoặc ký ứng dụng."
        } catch {
            importError = "Không tải được tệp: \(error.localizedDescription)"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Thêm ứng dụng") {
                    TextField("Tên ứng dụng", text: $name)
                    TextField("Trang web / URL (ẩn thanh địa chỉ khi mở)", text: $websiteURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Bundle ID (không bắt buộc)", text: $bundleID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("URL scheme để mở app (không bắt buộc)", text: $launchURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Link App Store (không bắt buộc)", text: $appStoreURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section("Nhập tệp ứng dụng") {
                    TextField("URL tải trực tiếp IPA / TIPA / ZIP (HTTPS)", text: $downloadURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        Task { await downloadArchiveFromURL() }
                    } label: {
                        if isDownloading {
                            HStack { ProgressView(); Text("Đang tải tệp…") }
                        } else {
                            Label("Tải tệp từ URL", systemImage: "arrow.down.circle")
                        }
                    }
                    .disabled(isDownloading || downloadURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button {
                        showingFileImporter = true
                    } label: {
                        Label(selectedFileName == nil ? "Chọn IPA / TIPA / ZIP từ Tệp" : "Chọn tệp khác", systemImage: "doc.badge.plus")
                    }
                    if let selectedFileName {
                        Label(selectedFileName, systemImage: "checkmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(.green)
                    }
                    if let fileStatus {
                        Text(fileStatus).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section {
                    Label("iOS không cho ứng dụng này đọc danh sách app trên Màn hình chính hoặc trích xuất IPA từ ứng dụng App Store đã cài. Bạn có thể tự thêm mục, URL web và tệp IPA/TIPA/ZIP mà bạn có quyền truy cập.", systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Thêm vào Thư viện")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        onAdd(name, bundleID, launchURL, appStoreURL, websiteURL, selectedFileName)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .fileImporter(isPresented: $showingFileImporter, allowedContentTypes: allowedImportTypes, allowsMultipleSelection: false) { result in
                do {
                    guard let source = try result.get().first else { return }
                    let ext = source.pathExtension.lowercased()
                    guard ["ipa", "tipa", "zip"].contains(ext) else {
                        throw NSError(domain: "AppVaultImport", code: 1, userInfo: [NSLocalizedDescriptionKey: "Chỉ hỗ trợ tệp IPA, TIPA hoặc ZIP."])
                    }
                    let hasAccess = source.startAccessingSecurityScopedResource()
                    defer { if hasAccess { source.stopAccessingSecurityScopedResource() } }
                    let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                        .appendingPathComponent("TrollStoreLibrary/AppVaultFiles", isDirectory: true)
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    let base = source.deletingPathExtension().lastPathComponent
                    var destination = directory.appendingPathComponent(source.lastPathComponent)
                    if FileManager.default.fileExists(atPath: destination.path) {
                        destination = directory.appendingPathComponent("\(base)-\(UUID().uuidString.prefix(8)).\(ext)")
                    }
                    try FileManager.default.copyItem(at: source, to: destination)
                    selectedFileName = destination.lastPathComponent
                    if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        name = base
                    }
                    fileStatus = "Đã sao chép tệp vào kho riêng của ứng dụng."
                } catch {
                    importError = error.localizedDescription
                }
            }
            .alert("Không nhập được tệp", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
                Button("Đóng", role: .cancel) { importError = nil }
            } message: {
                Text(importError ?? "")
            }
        }
    }
}

struct VaultAppDataSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var app: AppVaultItem
    @State private var showingWebApp = false
    @State private var showingFileShare = false
    let onSave: (AppVaultItem) -> Void
    let onLaunch: (String) -> Void

    private var importedFileURL: URL? {
        guard let fileName = app.sourceFileName,
              let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        return documents.appendingPathComponent("TrollStoreLibrary/AppVaultFiles", isDirectory: true).appendingPathComponent(fileName)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: app.symbol)
                        .font(.system(size: 30))
                        .foregroundStyle(.cyan)
                        .frame(width: 54, height: 54)
                        .background(Color.cyan.opacity(0.13), in: RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.name).font(.headline)
                        Text("Mục riêng trong Troll Store VIP")
                            .font(.caption).foregroundStyle(.secondary)
                        Text("Mã ẩn danh: \(String((app.anonymousID ?? app.id.uuidString).prefix(12)))")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.tertiary)
                    }
                }
                Text("Dữ liệu ghi chú riêng").font(.headline)
                TextEditor(text: $app.userData)
                    .padding(8)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.25)))
                if let website = app.websiteURL, !website.isEmpty {
                    Button { showingWebApp = true } label: {
                        Label("Mở ứng dụng web (ẩn địa chỉ)", systemImage: "globe")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
                if let fileURL = importedFileURL, FileManager.default.fileExists(atPath: fileURL.path) {
                    VStack(alignment: .leading, spacing: 7) {
                        Label(fileURL.lastPathComponent, systemImage: "doc.zipper")
                            .font(.footnote)
                            .lineLimit(2)
                        ShareLink(item: fileURL) {
                            Label("Chia sẻ / Lưu tệp đã nhập", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        Text("Tệp ZIP được giữ nguyên dưới dạng ZIP; không tự chuyển ZIP/TIPA thành IPA. Việc nhập tệp không cài đặt ứng dụng.")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
                if !app.launchURL.isEmpty {
                    Button { onLaunch(app.launchURL) } label: {
                        Label("Mở bằng URL scheme", systemImage: "arrow.up.forward.app")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                if let appStoreURL = app.appStoreURL, !appStoreURL.isEmpty {
                    Button { onLaunch(appStoreURL) } label: {
                        Label("Mở trang App Store", systemImage: "app.store")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                Text("Xóa mục này khỏi Thư viện không gỡ ứng dụng gốc khỏi iPhone. iOS không cho phép ứng dụng bên thứ ba sao chép ứng dụng App Store thành IPA.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .padding()
            .navigationTitle("Kho ứng dụng")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Đóng") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu ghi chú") { onSave(app); dismiss() }
                }
            }
            .sheet(isPresented: $showingWebApp) {
                if let website = app.websiteURL, let url = Self.normalizedWebURL(website) {
                    HiddenAddressWebAppView(url: url, title: app.name)
                }
            }
        }
    }

    private static func normalizedWebURL(_ value: String) -> URL? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidate = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard let url = URL(string: candidate),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              url.host != nil else { return nil }
        return url
    }
}

private struct HiddenAddressWebAppView: View {
    @Environment(\.dismiss) private var dismiss
    let url: URL
    let title: String

    var body: some View {
        NavigationStack {
            HiddenAddressWebView(url: url)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Đóng") { dismiss() } }
                }
        }
    }
}

private struct HiddenAddressWebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let view = WKWebView(frame: .zero)
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if uiView.url == nil { uiView.load(URLRequest(url: url)) }
    }
}
