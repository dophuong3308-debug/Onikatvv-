import SwiftUI
import WebKit
import UIKit
import UniformTypeIdentifiers

private enum AIWebProvider: String, CaseIterable, Identifiable {
    case chatgpt = "ChatGPT"
    case gemini = "Gemini"

    var id: String { rawValue }
    var url: URL {
        switch self {
        case .chatgpt: return URL(string: "https://chatgpt.com/")!
        case .gemini: return URL(string: "https://gemini.google.com/app")!
        }
    }
    var symbol: String {
        switch self {
        case .chatgpt: return "sparkles"
        case .gemini: return "diamond"
        }
    }
}

struct ChatGPTVirtualView: View {
    @AppStorage("AIWebProvider") private var providerRaw = AIWebProvider.chatgpt.rawValue
    @AppStorage("AIWebTargetFPS") private var targetFPS = 60
    @AppStorage("AIWebAnimationScale") private var animationScale = 1.0
    @AppStorage("AIWebReasoningProfile") private var reasoningProfile = "balanced"
    @AppStorage("AIWebCompactMode") private var compactMode = false

    @State private var showingSettings = false
    @State private var showingStorage = false
    @State private var showingImporter = false
    @State private var storedFiles: [URL] = []
    @State private var reloadID = UUID()
    @State private var importMessage: String?

    private var provider: AIWebProvider {
        AIWebProvider(rawValue: providerRaw) ?? .chatgpt
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            HStack(spacing: 8) {
                ForEach(AIWebProvider.allCases) { item in
                    Button {
                        providerRaw = item.rawValue
                        reloadID = UUID()
                    } label: {
                        Label(item.rawValue, systemImage: item.symbol)
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .foregroundStyle(provider == item ? Color.white : Color.primary)
                            .background(provider == item ? Color.accentColor : Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            ZStack {
                Color(uiColor: .systemBackground)
                AIWebContainer(url: provider.url, reloadID: reloadID, compactMode: compactMode, animationScale: animationScale)
                    .id(reloadID)
            }
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: 8) {
                    Button {
                        showingStorage = true
                    } label: {
                        Label("Ổ lưu trữ", systemImage: "externaldrive.fill")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    Button {
                        reloadID = UUID()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption.weight(.bold))
                            .padding(10)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                }
                .padding(12)
            }
        }
        .navigationTitle("ChatGPT Web ảo")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    showingImporter = true
                } label: {
                    Image(systemName: "paperclip")
                }
                .accessibilityLabel("Nhập tệp vào ổ lưu trữ")
                Button {
                    showingSettings = true
                } label: {
                    Image(systemName: "gearshape.fill")
                }
                .accessibilityLabel("Cài đặt ChatGPT Web ảo")
            }
        }
        .sheet(isPresented: $showingSettings) { settingsSheet }
        .sheet(isPresented: $showingStorage) { storageSheet }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.item], allowsMultipleSelection: true, onCompletion: importFiles)
        .onAppear(perform: refreshStoredFiles)
        .alert("Ổ lưu trữ", isPresented: Binding(
            get: { importMessage != nil },
            set: { if !$0 { importMessage = nil } }
        )) {
            Button("Đóng", role: .cancel) { importMessage = nil }
        } message: {
            Text(importMessage ?? "")
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles.rectangle.stack.fill")
                .font(.title2)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text("AI Hub").font(.headline)
                Text("ChatGPT và Gemini trong cùng một khu vực")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("WEB")
                .font(.caption2.weight(.bold))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.secondary.opacity(0.12), in: Capsule())
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
    }

    private var settingsSheet: some View {
        NavigationStack {
            Form {
                Section("Nhà cung cấp AI") {
                    Picker("Dịch vụ mặc định", selection: $providerRaw) {
                        ForEach(AIWebProvider.allCases) { item in
                            Text(item.rawValue).tag(item.rawValue)
                        }
                    }
                    Text("Đăng nhập và hạn mức do chính dịch vụ ChatGPT hoặc Gemini quản lý. Ứng dụng không mở khóa Plus hoặc bỏ giới hạn tài khoản.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Hiệu năng hiển thị") {
                    Picker("FPS mục tiêu", selection: $targetFPS) {
                        ForEach([30, 60, 120, 360, 670], id: \.self) { fps in
                            Text("\(fps) FPS").tag(fps)
                        }
                    }
                    Text("Đây là mức mục tiêu giao diện. FPS thực tế phụ thuộc màn hình, iOS, WebKit và nội dung trang; 360/670 FPS không được bảo đảm.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    HStack {
                        Text("Độ nhảy hoạt ảnh")
                        Spacer()
                        Text("\(animationScale, specifier: "%.1f")×")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $animationScale, in: 0.5...1.5, step: 0.1)
                    Toggle("Giao diện gọn", isOn: $compactMode)
                }

                Section("Mức suy luận") {
                    Picker("Cấu hình", selection: $reasoningProfile) {
                        Text("Cân bằng").tag("balanced")
                        Text("Suy luận sâu").tag("deep")
                        Text("Ưu tiên tốc độ").tag("fast")
                    }
                    Text("Cấu hình này lưu lựa chọn của bạn. Độ thông minh và khả năng suy luận thực tế do mô hình và gói dịch vụ đang dùng quyết định; không có thiết lập IQ 1000.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Lưu trữ riêng") {
                    LabeledContent("Tệp đã lưu", value: "\(storedFiles.count)")
                    Button {
                        showingSettings = false
                        showingImporter = true
                    } label: {
                        Label("Thêm tệp vào ổ lưu trữ", systemImage: "plus.circle")
                    }
                    Text("Tệp được lưu cục bộ trong vùng dữ liệu riêng của ứng dụng. Đây chưa phải đồng bộ đám mây.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Cài đặt AI Web")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { showingSettings = false }
                }
            }
        }
    }

    private var storageSheet: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Image(systemName: "externaldrive.fill")
                            .font(.title2)
                            .foregroundStyle(.tint)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Ổ lưu trữ AI riêng")
                                .font(.headline)
                            Text("Lưu cục bộ trên thiết bị")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(storedFiles.count) tệp")
                            .font(.caption.weight(.semibold))
                    }
                    .padding(.vertical, 4)
                }
                Section("Tệp của bạn") {
                    if storedFiles.isEmpty {
                        VStack(spacing: 8) { Image(systemName: "folder").font(.largeTitle).foregroundStyle(.secondary); Text("Chưa có tệp").font(.headline); Text("Nhấn nút + để thêm ảnh hoặc tài liệu.").font(.caption).foregroundStyle(.secondary) }.frame(maxWidth: .infinity).padding(.vertical, 20)
                    } else {
                        ForEach(storedFiles, id: \.path) { file in
                            HStack(spacing: 10) {
                                Image(systemName: fileIcon(for: file))
                                    .foregroundStyle(.tint)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(file.lastPathComponent)
                                        .lineLimit(1)
                                    Text(fileSize(file))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                ShareLink(item: file) {
                                    Image(systemName: "square.and.arrow.up")
                                }
                            }
                        }
                        .onDelete(perform: deleteStoredFiles)
                    }
                }
            }
            .navigationTitle("Ổ lưu trữ riêng")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { EditButton() }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button { showingImporter = true } label: { Image(systemName: "plus") }
                    Button("Đóng") { showingStorage = false }
                }
            }
            .onAppear(perform: refreshStoredFiles)
        }
    }

    private func storageDirectory() throws -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let directory = documents.appendingPathComponent("AIWebStorage", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func refreshStoredFiles() {
        guard let directory = try? storageDirectory() else { storedFiles = []; return }
        storedFiles = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles])) ?? []
        storedFiles.sort { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }

    private func importFiles(_ result: Result<[URL], Error>) {
        do {
            let urls = try result.get()
            let directory = try storageDirectory()
            var count = 0
            for source in urls {
                let access = source.startAccessingSecurityScopedResource()
                defer { if access { source.stopAccessingSecurityScopedResource() } }
                let safeName = source.lastPathComponent.replacingOccurrences(of: "/", with: "_")
                var destination = directory.appendingPathComponent(safeName)
                if FileManager.default.fileExists(atPath: destination.path) {
                    destination = directory.appendingPathComponent(UUID().uuidString + "-" + safeName)
                }
                try FileManager.default.copyItem(at: source, to: destination)
                count += 1
            }
            refreshStoredFiles()
            importMessage = "Đã lưu \(count) tệp vào ổ lưu trữ cục bộ."
        } catch {
            importMessage = "Không thể nhập tệp: \(error.localizedDescription)"
        }
    }

    private func deleteStoredFiles(at offsets: IndexSet) {
        for index in offsets {
            try? FileManager.default.removeItem(at: storedFiles[index])
        }
        refreshStoredFiles()
    }

    private func fileIcon(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "png", "jpg", "jpeg", "heic", "gif", "webp": return "photo"
        case "pdf": return "doc.richtext"
        case "mov", "mp4", "m4v": return "video"
        default: return "doc"
        }
    }

    private func fileSize(_ url: URL) -> String {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: Int64(bytes))
    }
}

private struct AIWebContainer: UIViewRepresentable {
    let url: URL
    let reloadID: UUID
    let compactMode: Bool
    let animationScale: Double

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.allowsBackForwardNavigationGestures = true
        view.scrollView.contentInsetAdjustmentBehavior = .automatic
        view.isOpaque = false
        view.backgroundColor = .systemBackground
        view.scrollView.backgroundColor = .systemBackground
        view.load(URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 30))
        return view
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if webView.url?.host != url.host {
            webView.load(URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 30))
        }
        webView.scrollView.contentInsetAdjustmentBehavior = compactMode ? .never : .automatic
        webView.scrollView.decelerationRate = animationScale >= 1.2 ? .fast : (animationScale <= 0.8 ? .normal : UIScrollView.DecelerationRate(rawValue: 0.994))
    }
}
