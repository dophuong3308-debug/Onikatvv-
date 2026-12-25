import SwiftUI
import PhotosUI
import Photos
import WebKit
import UIKit
import UniformTypeIdentifiers
import AVKit
import ImageIO

private final class PhotosImportWriteState: @unchecked Sendable {
    private let lock = NSLock()
    private let handle: FileHandle
    private var writeError: Error?

    init(handle: FileHandle) { self.handle = handle }

    func append(_ data: Data) {
        lock.lock()
        defer { lock.unlock() }
        guard writeError == nil else { return }
        do { try handle.write(contentsOf: data) }
        catch { writeError = error }
    }

    func finish(providerError: Error?, continuation: CheckedContinuation<Void, Error>) {
        lock.lock()
        let savedError = writeError
        lock.unlock()
        do { try handle.close() }
        catch {
            continuation.resume(throwing: savedError ?? providerError ?? error)
            return
        }
        if let error = savedError ?? providerError {
            continuation.resume(throwing: error)
        } else {
            continuation.resume()
        }
    }
}

/// Fallback for picker items that do not expose a PHAsset local identifier.
private struct PickedVideoFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let source = received.file
            let ext = source.pathExtension.isEmpty ? "mov" : source.pathExtension
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent("TrollStore-Picker-\\(UUID().uuidString)")
                .appendingPathExtension(ext)
            try FileManager.default.copyItem(at: source, to: destination)
            return PickedVideoFile(url: destination)
        }
    }
}

/// Streams the original Photos video resource to disk without loading the whole movie into RAM.
private enum PhotosVideoResourceImporter {
    static func importOriginalFile(for item: PhotosPickerItem) async throws -> URL {
        guard let identifier = item.itemIdentifier,
              let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject else {
            guard let picked = try await item.loadTransferable(type: PickedVideoFile.self) else {
                throw NSError(domain: "TrollStoreLibrary", code: 41, userInfo: [
                    NSLocalizedDescriptionKey: "Mục đã chọn không cung cấp tệp video tương thích. Hãy thử chọn lại video."
                ])
            }
            return picked.url
        }

        let resources = PHAssetResource.assetResources(for: asset)
        guard let resource = resources.first(where: { $0.type == .fullSizeVideo })
                ?? resources.first(where: { $0.type == .video }) else {
            throw NSError(domain: "TrollStoreLibrary", code: 42, userInfo: [
                NSLocalizedDescriptionKey: "Ảnh không cung cấp tệp video gốc cho mục đã chọn."
            ])
        }

        let ext = URL(fileURLWithPath: resource.originalFilename).pathExtension
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("TrollStore-Photos-\(UUID().uuidString)")
            .appendingPathExtension(ext.isEmpty ? "mov" : ext)
        guard FileManager.default.createFile(atPath: destination.path, contents: nil) else {
            throw NSError(domain: "TrollStoreLibrary", code: 43, userInfo: [
                NSLocalizedDescriptionKey: "Không thể tạo tệp tạm để nhập video."
            ])
        }

        let handle = try FileHandle(forWritingTo: destination)
        let writeState = PhotosImportWriteState(handle: handle)
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true

        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                PHAssetResourceManager.default().requestData(
                    for: resource,
                    options: options,
                    dataReceivedHandler: { data in
                        writeState.append(data)
                    },
                    completionHandler: { error in
                        writeState.finish(providerError: error, continuation: continuation)
                    }
                )
            }
            let size = (try destination.resourceValues(forKeys: [.fileSizeKey])).fileSize ?? 0
            guard size > 0 else {
                throw NSError(domain: "TrollStoreLibrary", code: 44, userInfo: [
                    NSLocalizedDescriptionKey: "Video tải về bị rỗng."
                ])
            }
            return destination
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }
}

private enum StoreTab: String, CaseIterable {
    case library = "Thư viện"
    case beta = "BETA"
    case admin = "VIP Admin"
    case cloud = "Cloud"
    case project = "Project"
    case virtual = "iOS 28 Ảo"
    case tiktok = "TikTok"
    case browser = "Trình duyệt"
    case vault = "Kho tổng"
    case mediaCloud = "Media Cloud"
    case aiAssistant = "AI Assistant"

    var symbol: String {
        switch self {
        case .library: return "square.stack.3d.up"
        case .beta: return "crown"
        case .admin: return "lock.shield"
        case .cloud: return "cloud"
        case .project: return "hammer"
        case .virtual: return "iphone.gen3"
        case .tiktok: return "play.rectangle.fill"
        case .browser: return "safari"
        case .vault: return "externaldrive.fill"
        case .mediaCloud: return "photo.on.rectangle.angled"
        case .aiAssistant: return "sparkles"
        }
    }
}

private extension Notification.Name {
    static let trollStoreRefreshRequested = Notification.Name("TrollStoreRefreshRequested")
    static let trollStoreLibraryChanged = Notification.Name("TrollStoreLibraryChanged")
}

struct MainTabView: View {
    @State private var selection: StoreTab = .library
    @State private var isRefreshing = false
    @StateObject private var api = RemoteAPI()
    @AppStorage("hasSeenNeonWelcome") private var hasSeenNeonWelcome = false

    var body: some View {
        ZStack {
            NeonBackdrop()
            VStack(spacing: 0) {
                VStack(spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "cloud.fill")
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(.cyan)
                            .shadow(color: .cyan.opacity(0.9), radius: 12)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                Text("TrollStore").foregroundStyle(.white).fixedSize(horizontal: true, vertical: false)
                                Text("VIP").foregroundStyle(Color(red: 1, green: 0.78, blue: 0.22)).fixedSize(horizontal: true, vertical: false)
                                Image(systemName: "crown.fill")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(.yellow)
                                    .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 2 }
                            }
                            .font(.system(size: 23, weight: .black, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                            Text("3 Ứng Dụng • 1 Hệ Thống Cloud • IPA · TIPA · ZIP · TAR")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.75))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        Spacer(minLength: 2)
                        Button {
                            isRefreshing = true
                            NotificationCenter.default.post(name: .trollStoreRefreshRequested, object: nil)
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(500))
                                isRefreshing = false
                            }
                        } label: {
                            Image(systemName: isRefreshing ? "hourglass" : "arrow.clockwise")
                                .font(.headline.bold())
                                .foregroundStyle(.white)
                                .padding(10)
                                .background(.white.opacity(0.10), in: Circle())
                                .overlay(Circle().stroke(.white.opacity(0.22), lineWidth: 1))
                        }
                        .disabled(isRefreshing)
                        .accessibilityLabel("Làm mới")
                    }
                    HStack(spacing: 8) {
                        NeonEditionCard(title: "TrollStore", subtitle: "OFFICIAL", symbol: "app.fill", tint: .cyan)
                        NeonEditionCard(title: "TrollStore BETA", subtitle: "PLUS TIPA", symbol: "star.fill", tint: .purple)
                        NeonEditionCard(title: "BETA VIP", subtitle: "ADMIN", symbol: "crown.fill", tint: .yellow)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 10)

                TabView(selection: $selection) {
                    LibraryView()
                        .environmentObject(api)
                        .tabItem { Label(StoreTab.library.rawValue, systemImage: StoreTab.library.symbol) }
                        .tag(StoreTab.library)
                    BetaView()
                        .environmentObject(api)
                        .tabItem { Label(StoreTab.beta.rawValue, systemImage: StoreTab.beta.symbol) }
                        .tag(StoreTab.beta)
                    AdminView()
                        .environmentObject(api)
                        .tabItem { Label(StoreTab.admin.rawValue, systemImage: StoreTab.admin.symbol) }
                        .tag(StoreTab.admin)
                    CloudView()
                        .environmentObject(api)
                        .tabItem { Label(StoreTab.cloud.rawValue, systemImage: StoreTab.cloud.symbol) }
                        .tag(StoreTab.cloud)
                    ProjectView()
                        .environmentObject(api)
                        .tabItem { Label(StoreTab.project.rawValue, systemImage: StoreTab.project.symbol) }
                        .tag(StoreTab.project)
                    NavigationStack {
                        IOS28VirtualView()
                    }
                    .tabItem { Label(StoreTab.virtual.rawValue, systemImage: StoreTab.virtual.symbol) }
                    .tag(StoreTab.virtual)
                    NavigationStack {
                        TikTokView()
                    }
                    .tabItem { Label(StoreTab.tiktok.rawValue, systemImage: StoreTab.tiktok.symbol) }
                    .tag(StoreTab.tiktok)
                    BrowserHubView()
                        .tabItem { Label(StoreTab.browser.rawValue, systemImage: StoreTab.browser.symbol) }
                        .tag(StoreTab.browser)
                    CloudView(title: "Kho tổng — dùng chung 10 tab")
                        .tabItem { Label(StoreTab.vault.rawValue, systemImage: StoreTab.vault.symbol) }
                        .tag(StoreTab.vault)
                    MediaCloudView()
                        .tabItem { Label(StoreTab.mediaCloud.rawValue, systemImage: StoreTab.mediaCloud.symbol) }
                        .tag(StoreTab.mediaCloud)
                    NavigationStack {
                        TrollStoreAIAssistantView()
                    }
                    .tabItem { Label(StoreTab.aiAssistant.rawValue, systemImage: StoreTab.aiAssistant.symbol) }
                    .tag(StoreTab.aiAssistant)
                }
                .tint(.cyan)
                .toolbar(.hidden, for: .tabBar)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    HStack(spacing: 4) {
                        ForEach(StoreTab.allCases, id: \.self) { tab in
                            Button {
                                withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                                    selection = tab
                                }
                            } label: {
                                Image(systemName: tab.symbol)
                                    .font(.system(size: 21, weight: selection == tab ? .bold : .medium))
                                    .symbolVariant(selection == tab ? .fill : .none)
                                    .foregroundStyle(selection == tab ? Color.cyan : Color.white.opacity(0.92))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 52)
                                    .background {
                                        if selection == tab {
                                            Capsule().fill(Color.white.opacity(0.20))
                                                .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 0.7))
                                        }
                                    }
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(tab.rawValue)
                            .accessibilityAddTraits(selection == tab ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity)
                    .background {
                        Capsule()
                            .fill(.ultraThinMaterial)
                            .overlay(Capsule().fill(Color.white.opacity(0.13)))
                    }
                    .overlay(Capsule().stroke(Color.white.opacity(0.42), lineWidth: 1))
                    .shadow(color: .black.opacity(0.22), radius: 16, x: 0, y: 7)
                    .padding(.horizontal, 25)
                    .padding(.top, 6)
                    .padding(.bottom, 4)
                    .background {
                        Color.clear.ignoresSafeArea(edges: .bottom)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .overlay {
            if !hasSeenNeonWelcome {
                NeonWelcomeView {
                    hasSeenNeonWelcome = true
                }
                .transition(.opacity)
                .zIndex(2)
            }
        }
    }
}

private struct NeonBackdrop: View {
    var body: some View {
        ZStack {
            Color(red: 0.015, green: 0.025, blue: 0.075)
            RadialGradient(colors: [.blue.opacity(0.30), .clear], center: .topLeading, startRadius: 8, endRadius: 430)
            RadialGradient(colors: [.purple.opacity(0.20), .clear], center: .bottomTrailing, startRadius: 5, endRadius: 390)
        }
        .ignoresSafeArea()
    }
}

private struct NeonEditionCard: View {
    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(tint)
                .shadow(color: tint.opacity(0.9), radius: 7)
            Text(title)
                .font(.system(size: 10, weight: .heavy))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(subtitle)
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(tint)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
        .padding(.horizontal, 9)
        .background(
            LinearGradient(colors: [tint.opacity(0.22), Color.black.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 13)
        )
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(tint.opacity(0.85), lineWidth: 1))
        .shadow(color: tint.opacity(0.18), radius: 8)
    }
}

private struct NeonWelcomeView: View {
    let onContinue: () -> Void

    var body: some View {
        ZStack {
            NeonBackdrop()
            VStack(spacing: 20) {
                Image(systemName: "cloud.fill")
                    .font(.system(size: 64, weight: .bold))
                    .foregroundStyle(.cyan)
                    .shadow(color: .cyan, radius: 22)
                VStack(spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text("TrollStore").foregroundStyle(.white).fixedSize(horizontal: true, vertical: false)
                        Text("VIP").foregroundStyle(.yellow).fixedSize(horizontal: true, vertical: false)
                        Image(systemName: "crown.fill")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(.yellow)
                            .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 3 }
                    }
                    .font(.system(size: 34, weight: .black, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    Text("3 Ứng Dụng • 1 Hệ Thống Cloud")
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.85))
                    Text("Trải nghiệm giao diện neon thế hệ mới")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.65))
                }
                VStack(spacing: 10) {
                    NeonWelcomeRow(title: "TrollStore (Official)", subtitle: "Miễn phí vĩnh viễn", symbol: "app.fill", tint: .cyan)
                    NeonWelcomeRow(title: "TrollStore BETA (PLUS TIPA)", subtitle: "Get KEY hoặc Mua KEY", symbol: "star.fill", tint: .purple)
                    NeonWelcomeRow(title: "TrollStore BETA VIP (ADMIN)", subtitle: "Admin Access", symbol: "crown.fill", tint: .yellow)
                }
                Button(action: onContinue) {
                    HStack {
                        Text("Trải nghiệm ngay")
                        Image(systemName: "arrow.right")
                    }
                    .font(.headline.bold())
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(LinearGradient(colors: [.cyan, .blue], startPoint: .leading, endPoint: .trailing), in: Capsule())
                    .shadow(color: .cyan.opacity(0.55), radius: 14)
                }
                .padding(.top, 4)
            }
            .padding(24)
            .frame(maxWidth: 440)
        }
    }
}

private struct NeonWelcomeRow: View {
    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.title2.bold())
                .foregroundStyle(tint)
                .frame(width: 42, height: 42)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.bold()).foregroundStyle(.white)
                Text(subtitle).font(.caption).foregroundStyle(.white.opacity(0.65))
            }
            Spacer()
        }
        .padding(12)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(tint.opacity(0.65), lineWidth: 1))
    }
}

private struct LibraryView: View {
    @StateObject private var store = FileStore()
    @StateObject private var appVault = AppVaultStore()
    @State private var showingAddVaultApp = false
    @State private var selectedVaultApp: AppVaultItem?
    @State private var appVaultError: String?
    @State private var showingImporter = false
    @State private var searchText = ""
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var selectedVideos: [PhotosPickerItem] = []
    @State private var showingAudioImporter = false
    @State private var showingVideoPlayer = false
    @State private var selectedVideoURL: URL?
    @StateObject private var audioPlayback = AudioPlaybackModel()
    @State private var showingImageSearch = false
    @State private var imageSearchQuery = ""
    @State private var showingGoogleSearch = false
    @State private var googleSearchQuery = ""
    @State private var errorMessage: String?
    @State private var shareFile: ShareableFile?
    @State private var exportFile: ExportableFile?
    @State private var shareSaveError: String?
    @State private var isSelectingMediaForPhotos = false
    @State private var selectedMediaForPhotos: Set<URL> = []

    private var imageFiles: [URL] {
        store.files.filter { ["jpg", "jpeg", "png", "heic", "gif", "webp", "tiff", "bmp"].contains($0.pathExtension.lowercased()) }
    }

    private var videoFiles: [URL] {
        store.files.filter { ["mov", "mp4", "m4v", "avi", "mkv"].contains($0.pathExtension.lowercased()) }
    }

    private var audioFiles: [URL] {
        store.files.filter { ["mp3", "m4a", "aac", "wav", "aiff", "caf", "flac"].contains($0.pathExtension.lowercased()) }
    }
    @AppStorage("SigningServerEnabled") private var signingServerEnabled = true
    @AppStorage("SigningGitHubEnabled") private var signingGitHubEnabled = true
    @AppStorage("PreferredSigningProvider") private var preferredSigningProvider = "github"
    @AppStorage("SigningServerAddress") private var signingServerAddress = ""

    private var visibleFiles: [URL] {
        guard !searchText.isEmpty else { return store.files }
        return store.files.filter { $0.lastPathComponent.localizedCaseInsensitiveContains(searchText) }
    }

    private var allowedTypes: [UTType] {
        ["ipa", "tipa", "zip", "tar", "gz"].compactMap { UTType(filenameExtension: $0) }
    }

    private var appVaultSection: some View {
        Section {
            HStack {
                Label("Ứng dụng đã lưu", systemImage: "square.stack.3d.up.fill")
                Spacer()
                Text("\(appVault.items.count)")
                    .fontWeight(.semibold)
                    .monospacedDigit()
                Button {
                    showingAddVaultApp = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                }
                .accessibilityLabel("Thêm ứng dụng vào Thư viện")
            }
            if appVault.items.isEmpty {
                Text("Thêm ứng dụng vào kho riêng. Mục đã lưu và dữ liệu của nó không bị xóa khi bạn xóa biểu tượng khỏi Màn hình chính iPhone.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(appVault.items) { app in
                    appVaultRow(app)
                }
            }
            Text("Nhấn giữ một ứng dụng trong Thư viện để xóa. Đây là kho ứng dụng/dữ liệu độc lập; iOS không cho phép ứng dụng này tự lấy hoặc chạy mọi app đã cài trên Màn hình chính.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        } header: {
            Text("Kho ứng dụng riêng")
        }
    }

    @ViewBuilder
    private func appVaultRow(_ app: AppVaultItem) -> some View {
        HStack(spacing: 12) {
                                Image(systemName: app.symbol)
                                    .font(.title2)
                                    .foregroundStyle(.cyan)
                                    .frame(width: 42, height: 42)
                                    .background(Color.cyan.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(app.name).font(.subheadline.weight(.semibold))
                                    Text(app.bundleIdentifier.isEmpty ? "Ứng dụng đã lưu trong Thư viện" : app.bundleIdentifier)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                Menu {
                                    Button {
                                        selectedVaultApp = app
                                    } label: {
                                        Label("Mở chi tiết / dữ liệu", systemImage: "folder")
                                    }
                                    if let appStoreURL = app.appStoreURL, !appStoreURL.isEmpty {
                                        Button {
                                            if let url = URL(string: appStoreURL) { UIApplication.shared.open(url) }
                                        } label: {
                                            Label("Mở trang App Store", systemImage: "app.store")
                                        }
                                    }
                                    if !app.launchURL.isEmpty {
                                        Button {
                                            if let url = URL(string: app.launchURL) { UIApplication.shared.open(url) }
                                        } label: {
                                            Label("Mở ứng dụng", systemImage: "arrow.up.forward.app")
                                        }
                                    }
                                    Button(role: .destructive) {
                                        appVault.remove(app.id)
                                    } label: {
                                        Label("Xóa khỏi Thư viện", systemImage: "trash")
                                    }
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                        .font(.title3)
                                        .frame(width: 36, height: 36)
                                        .contentShape(Rectangle())
                                }
                                .accessibilityLabel("Tùy chọn ứng dụng \(app.name)")
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { selectedVaultApp = app }
                            .contextMenu {
                                Button(role: .destructive) {
                                    appVault.remove(app.id)
                                } label: {
                                    Label("Xóa mục và tệp đã nhập khỏi Thư viện", systemImage: "trash")
                                }
                            }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Quản lý IPA") {
                    NavigationLink {
                        IPADownloadManagerView()
                    } label: {
                        Label("Tải IPA theo tên ứng dụng", systemImage: "arrow.down.app.fill")
                    }
                }
                appVaultSection

                Section("Cấu hình ký IPA") {
                    Toggle(isOn: $signingServerEnabled) {
                        Label("A. Máy chủ ký riêng", systemImage: "server.rack")
                    }
                    Toggle(isOn: $signingGitHubEnabled) {
                        Label("B. GitHub Actions", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    Picker("Phương án ưu tiên", selection: $preferredSigningProvider) {
                        if signingServerEnabled {
                            Text("Máy chủ riêng").tag("server")
                        }
                        if signingGitHubEnabled {
                            Text("GitHub Actions").tag("github")
                        }
                    }
                    .disabled(!signingServerEnabled && !signingGitHubEnabled)
                    if signingServerEnabled {
                        TextField("Địa chỉ máy chủ ký HTTPS", text: $signingServerAddress)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Text("Máy chủ ký riêng cần dịch vụ macOS worker tương thích. Backend Cloud hiện tại chưa thực hiện ký IPA.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if signingGitHubEnabled {
                        Text("GitHub Actions: workflow ký hiện có chạy thủ công và ký bản dựng của dự án; chưa nhận IPA tùy ý tải lên từ ứng dụng.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if !signingServerEnabled && !signingGitHubEnabled {
                        Text("Hãy bật ít nhất một phương án ký.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    } else if preferredSigningProvider == "server" && !signingServerEnabled {
                        Text("Phương án ưu tiên đang tắt. Hãy bật máy chủ riêng hoặc chọn GitHub Actions.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    } else if preferredSigningProvider == "github" && !signingGitHubEnabled {
                        Text("Phương án ưu tiên đang tắt. Hãy bật GitHub Actions hoặc chọn máy chủ riêng.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline, spacing: 7) {
                            Text("TrollStore").font(.largeTitle.bold()).fixedSize(horizontal: true, vertical: false)
                            Text("VIP").font(.title2.bold()).foregroundStyle(.tint).fixedSize(horizontal: true, vertical: false)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        Text("VIP PRO IPA · TIPA · TAR · ZIP")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button { showingImporter = true } label: {
                            Label("Nhập tệp", systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.vertical, 8)
                }

                Section {
                    HStack {
                        Label("Tổng số tệp", systemImage: "doc.on.doc")
                        Spacer()
                        Text("\(store.files.count)")
                            .fontWeight(.semibold)
                            .monospacedDigit()
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            Button(isSelectingMediaForPhotos ? "Hủy chọn" : "Chọn nhiều ảnh/video") {
                                isSelectingMediaForPhotos.toggle()
                                if !isSelectingMediaForPhotos { selectedMediaForPhotos.removeAll() }
                            }
                            .buttonStyle(.bordered)
                            .tint(.cyan)
                            Spacer()
                            if isSelectingMediaForPhotos {
                                Text("Đã chọn: \(selectedMediaForPhotos.count)")
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(.cyan)
                            }
                        }
                        if isSelectingMediaForPhotos {
                            VStack(spacing: 8) {
                                HStack(spacing: 8) {
                                    Button {
                                        shareFile = ShareableFile(urls: Array(selectedMediaForPhotos))
                                    } label: {
                                        Label("Chia sẻ", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.bordered)
                                    .disabled(selectedMediaForPhotos.isEmpty)
                                    Button {
                                        exportFile = ExportableFile(urls: Array(selectedMediaForPhotos))
                                    } label: {
                                        Label("Lưu vào Tệp", systemImage: "folder.badge.plus").frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.bordered)
                                    .disabled(selectedMediaForPhotos.isEmpty)
                                }
                                HStack(spacing: 8) {
                                    Button {
                                        saveMediaToPhotos(Array(selectedMediaForPhotos))
                                    } label: {
                                        Label("Lưu vào Ảnh", systemImage: "photo.badge.arrow.down").frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .disabled(selectedMediaForPhotos.isEmpty)
                                    Button {
                                        shareSaveError = "Các tệp đã được lưu trong thư mục dữ liệu dùng chung TrollStoreLibrary; tab Kho tổng đọc cùng kho này nên không cần sao chép thêm."
                                    } label: {
                                        Label("Kho ảo", systemImage: "externaldrive.fill").frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.bordered)
                                    .disabled(selectedMediaForPhotos.isEmpty)
                                }
                                Button(role: .destructive) {
                                    deleteSelectedMedia()
                                } label: {
                                    Label("Xóa đã chọn", systemImage: "trash").frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .disabled(selectedMediaForPhotos.isEmpty)
                            }
                        }
                    }
                }

                Section("Ảnh trong thư viện (\(imageFiles.count))") {
                    if imageFiles.isEmpty {
                        Text("Chưa có ảnh. Bạn có thể thêm ảnh từ Photos hoặc tìm ảnh trên Google.")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], alignment: .center, spacing: 12) {
                            ForEach(imageFiles, id: \.standardizedFileURL.path) { url in
                                VStack(alignment: .leading, spacing: 6) {
                                    ZStack(alignment: .topTrailing) {
                                        LibraryThumbnailView(url: url)
                                            .contentShape(RoundedRectangle(cornerRadius: 10))
                                            .onTapGesture {
                                                if isSelectingMediaForPhotos { toggleMediaSelection(url) }
                                            }

                                        // Quick-save control styled like the download action on generated images.
                                        Button {
                                            saveMediaToPhotos(url)
                                        } label: {
                                            Image(systemName: "arrow.down.to.line")
                                                .font(.system(size: 14, weight: .bold))
                                                .foregroundStyle(.white)
                                                .frame(width: 34, height: 34)
                                                .background(.black.opacity(0.68), in: Circle())
                                                .overlay(Circle().stroke(.white.opacity(0.22), lineWidth: 1))
                                        }
                                        .buttonStyle(.plain)
                                        .padding(7)
                                        .accessibilityLabel("Lưu ảnh vào Ảnh iPhone")

                                        if isSelectingMediaForPhotos {
                                            Image(systemName: selectedMediaForPhotos.contains(url) ? "checkmark.circle.fill" : "circle")
                                                .font(.title2)
                                                .symbolRenderingMode(.palette)
                                                .foregroundStyle(.white, .cyan)
                                                .padding(6)
                                                .background(.black.opacity(0.72), in: Circle())
                                                .padding(5)
                                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                                .allowsHitTesting(false)
                                        }
                                    }
                                    .overlay {
                                        if isSelectingMediaForPhotos && selectedMediaForPhotos.contains(url) {
                                            RoundedRectangle(cornerRadius: 10)
                                                .stroke(Color.cyan, lineWidth: 3)
                                                .allowsHitTesting(false)
                                        }
                                    }
                                    Text(url.lastPathComponent)
                                        .font(.caption2).lineLimit(1).truncationMode(.middle)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Menu {
                                        Button {
                                            shareFile = ShareableFile(url: url)
                                        } label: {
                                            Label("Chia sẻ tệp", systemImage: "square.and.arrow.up")
                                        }
                                        Button {
                                            exportFile = ExportableFile(url: url)
                                        } label: {
                                            Label("Lưu vào Tệp", systemImage: "folder.badge.plus")
                                        }
                                        Button {
                                            saveMediaToPhotos(url)
                                        } label: {
                                            Label("Lưu vào Ảnh", systemImage: "photo.badge.arrow.down")
                                        }
                                        Button(role: .destructive) {
                                            store.remove(url)
                                            selectedMediaForPhotos.remove(url)
                                        } label: {
                                            Label("Xóa khỏi thư viện", systemImage: "trash")
                                        }
                                    } label: {
                                        Label("Tùy chọn", systemImage: "ellipsis.circle")
                                            .font(.caption2)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }

                Section("Kho lưu trữ video") {
                    LabeledContent("Dung lượng thư viện", value: ByteCountFormatter.string(fromByteCount: store.libraryUsageBytes, countStyle: .file))
                    LabeledContent("Bộ nhớ iPhone còn trống", value: ByteCountFormatter.string(fromByteCount: store.availableDeviceBytes, countStyle: .file))
                    Text("Video trực tiếp được lưu nguyên tệp trong TrollStoreLibrary. Có thể đóng gói video thành TAR để chia sẻ hoặc giải nén; tệp TAR không làm giảm dung lượng video.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Video đã lưu") {
                    if videoFiles.isEmpty {
                        Text("Chưa có video. Nhấn nút video ở phía trên để chọn nhiều video từ Photos.")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        ForEach(videoFiles, id: \.absoluteString) { url in
                            HStack(spacing: 12) {
                                if isSelectingMediaForPhotos {
                                    Button {
                                        toggleMediaSelection(url)
                                    } label: {
                                        Image(systemName: selectedMediaForPhotos.contains(url) ? "checkmark.circle.fill" : "circle")
                                            .font(.title2)
                                            .foregroundStyle(selectedMediaForPhotos.contains(url) ? Color.cyan : Color.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                                Button {
                                    selectedVideoURL = url
                                    showingVideoPlayer = true
                                } label: {
                                    Image(systemName: "play.rectangle.fill")
                                        .font(.title2).foregroundStyle(.purple).frame(width: 30)
                                }
                                .accessibilityLabel("Phát video \(url.lastPathComponent)")
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(url.lastPathComponent).lineLimit(1)
                                    Text(fileSize(url)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Menu {
                                    Button {
                                        shareFile = ShareableFile(url: url)
                                    } label: {
                                        Label("Chia sẻ video", systemImage: "square.and.arrow.up")
                                    }
                                    Button {
                                        exportFile = ExportableFile(url: url)
                                    } label: {
                                        Label("Lưu video vào Tệp", systemImage: "folder.badge.plus")
                                    }
                                    Button {
                                        saveMediaToPhotos(url)
                                    } label: {
                                        Label("Lưu video vào Ảnh", systemImage: "photo.badge.arrow.down")
                                    }
                                    Button {
                                        do {
                                            let archiveURL = try store.archiveVideoAsTAR(url)
                                            shareFile = ShareableFile(url: archiveURL)
                                            errorMessage = nil
                                        } catch {
                                            errorMessage = "Không thể đóng gói video: \(error.localizedDescription)"
                                        }
                                    } label: {
                                        Label("Đóng gói video thành TAR", systemImage: "archivebox")
                                    }
                                    Button(role: .destructive) {
                                        store.remove(url)
                                        selectedMediaForPhotos.remove(url)
                                    } label: {
                                        Label("Xóa video khỏi thư viện", systemImage: "trash")
                                    }
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                }
                                .accessibilityLabel("Tùy chọn video \(url.lastPathComponent)")
                            }
                        }
                    }
                }

                AudioPlaybackSection(files: audioFiles, playback: audioPlayback)
                YouTubeWebViewSection()
                YouTubeAnalyticsSection()

                Section("Tệp đã nhập") {
                    if visibleFiles.isEmpty {
                        EmptyStateView(
                            title: searchText.isEmpty ? "Chưa có tệp" : "Không tìm thấy",
                            detail: searchText.isEmpty ? "Nhấn Nhập tệp để chọn tệp từ thiết bị." : "Thử một từ khóa khác.",
                            symbol: "tray"
                        )
                    } else {
                        ForEach(visibleFiles, id: \.absoluteString) { url in
                            HStack(spacing: 12) {
                                Image(systemName: iconForFile(url))
                                    .font(.title2)
                                    .foregroundStyle(.indigo)
                                    .frame(width: 30)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(url.lastPathComponent)
                                        .lineLimit(1)
                                    Text(fileSize(url))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Menu {
                                    Button {
                                        shareFile = ShareableFile(url: url)
                                    } label: {
                                        Label("Chia sẻ tệp", systemImage: "square.and.arrow.up")
                                    }
                                    Button {
                                        exportFile = ExportableFile(url: url)
                                    } label: {
                                        Label("Lưu vào Tệp", systemImage: "folder.badge.plus")
                                    }
                                    if url.pathExtension.lowercased() == "tar" {
                                        Button {
                                            do {
                                                let extracted = try store.extractTAR(url)
                                                errorMessage = extracted.isEmpty
                                                    ? "Không tìm thấy tệp thông thường trong TAR."
                                                    : "Đã giải nén \(extracted.count) tệp vào Thư viện."
                                            } catch {
                                                errorMessage = "Không thể giải nén TAR: \(error.localizedDescription)"
                                            }
                                        } label: {
                                            Label("Giải nén vào Thư viện", systemImage: "archivebox")
                                        }
                                    }
                                    if isPhotoFile(url) || isVideoFile(url) {
                                        Button {
                                            saveMediaToPhotos(url)
                                        } label: {
                                            Label("Lưu vào Ảnh", systemImage: "photo.badge.arrow.down")
                                        }
                                    }
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                }
                                .accessibilityLabel("Tùy chọn \(url.lastPathComponent)")
                            }
                        }
                        .onDelete { offsets in
                            let targets = offsets.map { visibleFiles[$0] }
                            targets.forEach { store.remove($0) }
                        }
                    }
                }

                Section {
                    Text("Thư viện hỗ trợ nhập, lưu cục bộ, tìm kiếm, chia sẻ và xóa tệp. Cấu hình ký IPA cho phép bật cả máy chủ riêng và GitHub Actions; chức năng ký thực tế chỉ hoạt động sau khi triển khai worker/API và cấu hình chứng chỉ hợp lệ.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Thư viện")
            .sheet(item: $shareFile) { item in
                ActivityShareSheet(items: item.urls)
            }
            .sheet(item: $exportFile) { item in
                DocumentExportPicker(urls: item.urls)
            }
            .alert("Thông báo", isPresented: Binding(
                get: { shareSaveError != nil },
                set: { if !$0 { shareSaveError = nil } }
            )) {
                Button("Đóng", role: .cancel) { shareSaveError = nil }
            } message: {
                Text(shareSaveError ?? "Đã xảy ra lỗi.")
            }
            .sheet(isPresented: $showingAddVaultApp) {
                AddVaultAppSheet { name, bundleID, launchURL, appStoreURL, websiteURL, sourceFileName in
                    appVault.add(
                        name: name,
                        bundleIdentifier: bundleID,
                        launchURL: launchURL,
                        appStoreURL: appStoreURL,
                        websiteURL: websiteURL,
                        sourceFileName: sourceFileName
                    )
                }
            }
            .sheet(item: $selectedVaultApp) { app in
                VaultAppDataSheet(
                    app: app,
                    onSave: { updated in appVault.update(updated) },
                    onLaunch: { urlString in
                        guard let url = URL(string: urlString), !urlString.isEmpty else { return }
                        UIApplication.shared.open(url)
                    }
                )
            }
            .alert("Không thể lưu ứng dụng", isPresented: Binding(
                get: { appVaultError != nil },
                set: { if !$0 { appVaultError = nil } }
            )) {
                Button("Đóng", role: .cancel) { appVaultError = nil }
            } message: {
                Text(appVaultError ?? "Đã xảy ra lỗi.")
            }
            .onReceive(NotificationCenter.default.publisher(for: .trollStoreRefreshRequested)) { _ in
                store.reload()
            }
            .onReceive(NotificationCenter.default.publisher(for: .trollStoreLibraryChanged)) { _ in
                store.reload()
            }
            .searchable(text: $searchText, prompt: "Tìm tên tệp")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    PhotosPicker(selection: $selectedPhotos, maxSelectionCount: 50, matching: .images, photoLibrary: .shared()) {
                        Image(systemName: "photo.badge.plus")
                    }
                    .accessibilityLabel("Thêm ảnh từ Photos")
                    PhotosPicker(selection: $selectedVideos, maxSelectionCount: nil, matching: .videos, photoLibrary: .shared()) {
                        Image(systemName: "video.badge.plus")
                    }
                    .accessibilityLabel("Thêm nhiều video từ Photos")
                    Menu {
                        Button {
                            showingGoogleSearch = true
                        } label: {
                            Label("Tìm kiếm Google", systemImage: "magnifyingglass")
                        }
                        Button {
                            showingImageSearch = true
                        } label: {
                            Label("Tìm ảnh Google", systemImage: "photo")
                        }
                        Button {
                            showingAudioImporter = true
                        } label: {
                            Label("Thêm nhạc", systemImage: "music.note")
                        }
                        Button {
                            showingImporter = true
                        } label: {
                            Label("Nhập tệp", systemImage: "square.and.arrow.down")
                        }
                        Button {
                            showingAddVaultApp = true
                        } label: {
                            Label("Thêm ứng dụng", systemImage: "app.badge.plus")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Thêm và tìm kiếm")
                }
            }
            .sheet(isPresented: $showingVideoPlayer) {
                if let selectedVideoURL { VideoPlaybackSheet(url: selectedVideoURL) }
            }
            .sheet(isPresented: $showingImageSearch) {
                ImageSearchSheet(query: $imageSearchQuery)
            }
            .sheet(isPresented: $showingGoogleSearch) {
                GoogleSearchSheet(query: $googleSearchQuery)
            }
            .onChange(of: selectedPhotos) { items in
                guard !items.isEmpty else { return }
                Task {
                    var savedCount = 0
                    var failures: [String] = []
                    for item in items {
                        do {
                            guard let data = try await item.loadTransferable(type: Data.self) else {
                                throw NSError(domain: "TrollStoreLibrary", code: 2, userInfo: [NSLocalizedDescriptionKey: "Không đọc được ảnh đã chọn."])
                            }
                            let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                            _ = try store.saveImage(data: data, preferredName: "Photo-\(UUID().uuidString).\(ext)")
                            savedCount += 1
                        } catch {
                            failures.append(error.localizedDescription)
                        }
                    }
                    selectedPhotos = []
                    if failures.isEmpty {
                        errorMessage = nil
                    } else {
                        errorMessage = "Đã lưu \(savedCount)/\(items.count) ảnh. Lỗi: \(failures.first ?? "Không rõ nguyên nhân")"
                    }
                }
            }
            .onChange(of: selectedVideos) { items in
                guard !items.isEmpty else { return }
                Task {
                    var savedCount = 0
                    var failures: [String] = []
                    for item in items {
                        do {
                            let importedURL = try await PhotosVideoResourceImporter.importOriginalFile(for: item)
                            defer { try? FileManager.default.removeItem(at: importedURL) }
                            // Move the original movie container into the library without duplicating a large file.
                            _ = try await store.moveImportedFileAsync(from: importedURL)
                            savedCount += 1
                        } catch {
                            failures.append(error.localizedDescription)
                        }
                    }
                    selectedVideos = []
                    errorMessage = failures.isEmpty ? nil : "Đã lưu \(savedCount)/\(items.count) video. Lỗi: \(failures.first ?? "Không rõ nguyên nhân")"
                }
            }
            .fileImporter(isPresented: $showingAudioImporter, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls):
                    Task {
                        do { try await store.importFilesAsync(urls) }
                        catch { errorMessage = error.localizedDescription }
                    }
                case .failure(let error):
                    errorMessage = error.localizedDescription
                }
            }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: allowedTypes, allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls):
                    Task {
                        do { try await store.importFilesAsync(urls) }
                        catch { errorMessage = error.localizedDescription }
                    }
                case .failure(let error):
                    errorMessage = error.localizedDescription
                }
            }
            .alert("Không thể xử lý tệp", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("Đóng", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "Đã xảy ra lỗi.")
            }
        }
    }

    private func iconForFile(_ url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "ipa", "tipa": return "app"
        case "zip", "tar", "gz": return "archivebox"
        default: return "doc"
        }
    }

    private func fileSize(_ url: URL) -> String {
        let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

private enum LibraryThumbnailCache {
    static let images = NSCache<NSString, UIImage>()
}

private struct LibraryThumbnailView: View {
    let url: URL
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(.secondary.opacity(0.12))
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                } else {
                    Image(systemName: "photo")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipped()
        .task(id: url) {
            let cacheKey = url.path as NSString
            if let cached = LibraryThumbnailCache.images.object(forKey: cacheKey) {
                image = cached
                return
            }

            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    let options: [CFString: Any] = [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceThumbnailMaxPixelSize: 360,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceShouldCacheImmediately: true
                    ]
                    var thumbnail: UIImage?
                    if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                       let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
                        thumbnail = UIImage(cgImage: cgImage)
                        if let thumbnail {
                            LibraryThumbnailCache.images.setObject(thumbnail, forKey: cacheKey)
                        }
                    }

                    DispatchQueue.main.async {
                        image = thumbnail
                        continuation.resume()
                    }
                }
            }
        }
    }
}

private struct BetaView: View {
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("Troll Store BETA PLUS", systemImage: "star.fill")
                        .font(.title2.bold())
                        .foregroundStyle(.purple)
                    Text("BETA được miễn phí vĩnh viễn, không giới hạn thời gian.")
                        .font(.headline)
                    Label("Không cần đăng nhập", systemImage: "person.crop.circle.badge.checkmark")
                    Label("Không cần mã kích hoạt", systemImage: "key.slash")
                    Label("Không gia hạn, không tự động hết hạn", systemImage: "infinity")
                }
                Section("Chính sách sử dụng") {
                    Text("Mọi người có thể mở và sử dụng khu vực BETA mà không cần tài khoản Cloud, mã VIP hoặc thanh toán.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("BETA")
        }
    }
}

private struct AdminView: View {
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("Tất cả tính năng người dùng: MIỄN PHÍ", systemImage: "crown.fill")
                        .font(.headline)
                        .foregroundStyle(.yellow)
                    Text("Không cần tài khoản, mật khẩu, mã VIP, gia hạn hoặc thanh toán để sử dụng các tab trong ứng dụng.")
                        .font(.footnote)
                }
                Section("Quyền truy cập") {
                    Label("TrollStore Official — miễn phí", systemImage: "checkmark.circle.fill")
                    Label("BETA PLUS — miễn phí", systemImage: "checkmark.circle.fill")
                    Label("Kho lưu trữ trên thiết bị — miễn phí", systemImage: "checkmark.circle.fill")
                    Label("Project, trình duyệt và các tab tiện ích — miễn phí", systemImage: "checkmark.circle.fill")
                }
                Section("Lưu ý") {
                    Text("Màn hình này là bảng thông tin quyền sử dụng miễn phí; không còn yêu cầu đăng nhập Admin và không cung cấp thao tác quản trị máy chủ hoặc cấp mã VIP.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("VIP Admin")
        }
    }
}

private struct CloudView: View {
    let title: String
    init(title: String = "Kho lưu trữ") { self.title = title }

    @StateObject private var localStore = FileStore()
    @State private var showingImporter = false
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var selectedVideoItems: [PhotosPickerItem] = []
    @State private var selectedFiles: Set<URL> = []
    @State private var isSelecting = false
    @State private var shareFile: ShareableFile?
    @State private var exportFile: ExportableFile?
    @State private var showingDeleteConfirmation = false
    @State private var searchText = ""
    @State private var status = "Kho lưu trữ cục bộ sẵn sàng — dùng chung với Thư viện."
    private let virtualQuotaBytes: Int64 = 99_999_000_000_000

    private var usedBytes: Int64 { localStore.libraryUsageBytes }
    private var usedPercent: Double {
        guard virtualQuotaBytes > 0 else { return 0 }
        return min(Double(usedBytes) / Double(virtualQuotaBytes), 1)
    }
    private var visibleFiles: [URL] {
        guard !searchText.isEmpty else { return localStore.files }
        return localStore.files.filter { $0.lastPathComponent.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Dung lượng kho") {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack {
                            Label("Đã sử dụng", systemImage: "externaldrive.fill")
                            Spacer()
                            Text(ByteCountFormatter.string(fromByteCount: usedBytes, countStyle: .file))
                                .font(.headline.monospacedDigit())
                        }
                        ProgressView(value: usedPercent).tint(.cyan)
                        HStack {
                            Text(String(format: "%.6f%% đã sử dụng", usedPercent * 100))
                            Spacer()
                            Text("\(localStore.files.count) mục")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        Text("\(String(format: "%.3f", Double(usedBytes) / 1_000_000_000)) / 99,999 GB")
                            .font(.caption.bold())
                            .foregroundStyle(.cyan)
                        Text("Kho tổng và Kho lưu trữ đọc cùng thư mục TrollStoreLibrary trên iPhone.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    PhotosPicker(selection: $selectedPhotoItems, maxSelectionCount: 50, matching: .images, photoLibrary: .shared()) {
                        Label("Chọn ảnh từ Photos", systemImage: "photo.badge.plus")
                    }
                    PhotosPicker(selection: $selectedVideoItems, maxSelectionCount: nil, matching: .videos, photoLibrary: .shared()) {
                        Label("Chọn nhiều video từ Photos", systemImage: "video.badge.plus")
                    }
                    Button { showingImporter = true } label: {
                        Label("Nhập ảnh / video / tệp từ ứng dụng Tệp", systemImage: "plus.circle.fill")
                    }
                    Button {
                        localStore.reload()
                        status = "Đã làm mới danh sách và dung lượng."
                    } label: {
                        Label("Làm mới kho", systemImage: "arrow.clockwise")
                    }
                }

                if isSelecting {
                    Section("Thao tác với mục đã chọn (\(selectedFiles.count))") {
                        HStack {
                            Button {
                                shareFile = ShareableFile(urls: Array(selectedFiles).sorted { $0.lastPathComponent < $1.lastPathComponent })
                            } label: {
                                Label("Chia sẻ", systemImage: "square.and.arrow.up")
                            }
                            .disabled(selectedFiles.isEmpty)
                            Spacer()
                            Button {
                                exportFile = ExportableFile(urls: Array(selectedFiles).sorted { $0.lastPathComponent < $1.lastPathComponent })
                            } label: {
                                Label("Xuất", systemImage: "folder.badge.plus")
                            }
                            .disabled(selectedFiles.isEmpty)
                        }
                        Button(role: .destructive) {
                            showingDeleteConfirmation = true
                        } label: {
                            Label("Xóa các mục đã chọn", systemImage: "trash")
                        }
                        .disabled(selectedFiles.isEmpty)
                    }
                }

                Section("Tệp trong kho (\(visibleFiles.count))") {
                    if visibleFiles.isEmpty {
                        ContentUnavailableView(searchText.isEmpty ? "Kho đang trống" : "Không tìm thấy tệp",
                                               systemImage: "tray",
                                               description: Text(searchText.isEmpty ? "Thêm ảnh, video hoặc tệp để bắt đầu." : "Thử từ khóa khác."))
                    } else {
                        ForEach(visibleFiles, id: \.standardizedFileURL.path) { url in
                            HStack(spacing: 10) {
                                Button {
                                    if isSelecting {
                                        toggleSelection(url)
                                    } else {
                                        shareFile = ShareableFile(url: url)
                                    }
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: symbol(for: url))
                                            .font(.title3)
                                            .foregroundStyle(.cyan)
                                            .frame(width: 34)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(url.lastPathComponent)
                                                .lineLimit(1)
                                                .foregroundStyle(.primary)
                                            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                                            Text(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer(minLength: 4)
                                        if isSelecting {
                                            Image(systemName: selectedFiles.contains(url) ? "checkmark.circle.fill" : "circle")
                                                .foregroundStyle(selectedFiles.contains(url) ? .cyan : .secondary)
                                        } else {
                                            Image(systemName: "square.and.arrow.up")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                if !isSelecting {
                                    Menu {
                                        Button {
                                            shareFile = ShareableFile(url: url)
                                        } label: {
                                            Label("Chia sẻ", systemImage: "square.and.arrow.up")
                                        }
                                        Button {
                                            exportFile = ExportableFile(urls: [url])
                                        } label: {
                                            Label("Lưu vào ứng dụng Tệp", systemImage: "folder")
                                        }
                                        Button(role: .destructive) {
                                            selectedFiles = [url]
                                            showingDeleteConfirmation = true
                                        } label: {
                                            Label("Xóa", systemImage: "trash")
                                        }
                                    } label: {
                                        Image(systemName: "ellipsis.circle")
                                            .font(.title3)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .contextMenu {
                                Button {
                                    shareFile = ShareableFile(url: url)
                                } label: {
                                    Label("Chia sẻ mục này", systemImage: "square.and.arrow.up")
                                }
                                Button {
                                    exportFile = ExportableFile(urls: [url])
                                } label: {
                                    Label("Xuất sang Tệp", systemImage: "folder")
                                }
                                Button(role: .destructive) {
                                    selectedFiles = [url]
                                    showingDeleteConfirmation = true
                                } label: {
                                    Label("Xóa mục này", systemImage: "trash")
                                }
                            }
                        }
                    }
                }

                Section("Trạng thái") {
                    Text(status).font(.footnote).foregroundStyle(.secondary)
                    Text("99,999 GB là chỉ số dung lượng ảo hiển thị, không phải dung lượng vật lý hay máy chủ Cloud. Tệp vẫn chiếm dung lượng thật trên iPhone.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .searchable(text: $searchText, prompt: "Tìm ảnh, video hoặc tên tệp")
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(isSelecting ? "Xong" : "Chọn") {
                        isSelecting.toggle()
                        if !isSelecting { selectedFiles.removeAll() }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Chọn tất cả") {
                            isSelecting = true
                            selectedFiles = Set(visibleFiles)
                        }
                        .disabled(visibleFiles.isEmpty)
                        Button("Bỏ chọn tất cả") { selectedFiles.removeAll() }
                            .disabled(selectedFiles.isEmpty)
                        Button("Nhập tệp") { showingImporter = true }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls):
                    Task {
                        do {
                            try await localStore.importFilesAsync(urls)
                            status = "Đã nhập \(urls.count) mục. Kho tổng và Thư viện sẽ thấy cùng các tệp này."
                        } catch {
                            status = "Không thể nhập tệp: \(error.localizedDescription)"
                        }
                    }
                case .failure(let error):
                    status = "Nhập tệp thất bại: \(error.localizedDescription)"
                }
            }
            .sheet(item: $shareFile) { item in
                ActivityShareSheet(items: item.urls)
            }
            .sheet(item: $exportFile) { item in
                DocumentExportPicker(urls: item.urls)
            }
            .confirmationDialog("Xóa \(selectedFiles.count) mục khỏi kho?", isPresented: $showingDeleteConfirmation, titleVisibility: .visible) {
                Button("Xóa vĩnh viễn", role: .destructive) {
                    let targets = selectedFiles
                    for url in targets { localStore.remove(url) }
                    selectedFiles.removeAll()
                    status = "Đã xóa \(targets.count) mục khỏi kho dùng chung."
                }
                Button("Hủy", role: .cancel) {}
            } message: {
                Text("Mục bị xóa khỏi thư mục dùng chung của Kho tổng và Thư viện trên thiết bị này.")
            }
            .onReceive(NotificationCenter.default.publisher(for: .trollStoreLibraryChanged)) { _ in
                localStore.reload()
            }
            .onReceive(NotificationCenter.default.publisher(for: .trollStoreRefreshRequested)) { _ in
                localStore.reload()
                status = "Đã làm mới dung lượng và danh sách."
            }
            .onChange(of: selectedPhotoItems) { items in
                guard !items.isEmpty else { return }
                Task {
                    var saved = 0
                    var failures: [String] = []
                    for item in items {
                        do {
                            guard let data = try await item.loadTransferable(type: Data.self) else {
                                throw NSError(domain: "TrollStoreLibrary", code: 51, userInfo: [NSLocalizedDescriptionKey: "Không đọc được ảnh đã chọn."])
                            }
                            let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                            _ = try localStore.saveImage(data: data, preferredName: "Photo-\(UUID().uuidString).\(ext)")
                            saved += 1
                        } catch { failures.append(error.localizedDescription) }
                    }
                    selectedPhotoItems = []
                    status = failures.isEmpty ? "Đã lưu \(saved) ảnh vào kho dùng chung." : "Đã lưu \(saved)/\(items.count) ảnh. Lỗi: \(failures.first ?? "Không rõ nguyên nhân")"
                }
            }
            .onChange(of: selectedVideoItems) { items in
                guard !items.isEmpty else { return }
                Task {
                    var saved = 0
                    var failures: [String] = []
                    for item in items {
                        do {
                            let tempURL = try await PhotosVideoResourceImporter.importOriginalFile(for: item)
                            defer { try? FileManager.default.removeItem(at: tempURL) }
                            _ = try await localStore.moveImportedFileAsync(from: tempURL)
                            saved += 1
                        } catch { failures.append(error.localizedDescription) }
                    }
                    selectedVideoItems = []
                    status = failures.isEmpty ? "Đã lưu \(saved) video gốc vào kho dùng chung." : "Đã lưu \(saved)/\(items.count) video. Lỗi: \(failures.first ?? "Không rõ nguyên nhân")"
                }
            }
        }
    }

    private func toggleSelection(_ url: URL) {
        if selectedFiles.contains(url) { selectedFiles.remove(url) }
        else { selectedFiles.insert(url) }
    }

    private func symbol(for url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        if isPhotoFile(url) { return "photo.fill" }
        if isVideoFile(url) { return "video.fill" }
        if ["mp3", "m4a", "aac", "wav", "aiff", "caf", "flac"].contains(ext) { return "music.note" }
        if ["zip", "tar", "gz", "tgz"].contains(ext) { return "doc.zipper" }
        return "doc.fill"
    }
}

private struct PasswordResetSheet: View {
    let cloudAddress: String
    let initialEmail: String
    @ObservedObject var api: RemoteAPI
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var resetToken = ""
    @State private var newPassword = ""
    @State private var status = "Gửi liên kết đặt lại mật khẩu đến email của bạn."
    @State private var isBusy = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Yêu cầu đặt lại") {
                    TextField("Email tài khoản", text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Gửi email đặt lại mật khẩu") { Task { await requestReset() } }
                        .disabled(isBusy || email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Section("Đặt mật khẩu mới") {
                    TextField("Mã token trong email", text: $resetToken)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Mật khẩu mới (12–128 ký tự)", text: $newPassword)
                    Button("Xác nhận mật khẩu mới") { Task { await confirmReset() } }
                        .disabled(isBusy || resetToken.isEmpty || !(12...128).contains(newPassword.count))
                }
                Section("Trạng thái") {
                    Text(status).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Khôi phục mật khẩu")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Đóng") { dismiss() } }
            }
            .onAppear { if email.isEmpty { email = initialEmail } }
        }
    }

    @MainActor
    private func requestReset() async {
        isBusy = true
        defer { isBusy = false }
        do {
            let result = try await api.requestPasswordReset(
                base: cloudAddress, email: email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            )
            status = result.message
        } catch { status = error.localizedDescription }
    }

    @MainActor
    private func confirmReset() async {
        isBusy = true
        defer { isBusy = false }
        do {
            let result = try await api.confirmPasswordReset(
                base: cloudAddress, token: resetToken.trimmingCharacters(in: .whitespacesAndNewlines),
                newPassword: newPassword
            )
            status = result.message
            resetToken = ""
            newPassword = ""
        } catch { status = error.localizedDescription }
    }
}

private struct ImageSearchSheet: View {
    @Binding var query: String
    @Environment(\.dismiss) private var dismiss
    @State private var submittedQuery = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                HStack {
                    TextField("Tìm ảnh trên Google...", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit { submittedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines) }
                    Button("Tìm") {
                        submittedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal)

                if submittedQuery.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 34))
                            .foregroundStyle(.secondary)
                        Text("Tìm kiếm hình ảnh").font(.headline)
                        Text("Nhập từ khóa để tìm ảnh trên Google ngay trong ứng dụng.")
                            .font(.footnote).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding()
                } else {
                    GoogleImageSearchWebView(query: submittedQuery)
                }
            }
            .padding(.top, 10)
            .navigationTitle("Tìm ảnh")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

private struct GoogleSearchSheet: View {
    @Binding var query: String
    @Environment(\.dismiss) private var dismiss
    @State private var submittedQuery = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    TextField("Tìm kiếm trên Google...", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit { submitSearch() }
                    Button("Tìm") { submitSearch() }
                        .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal)

                if submittedQuery.isEmpty {
                    EmptyStateView(
                        title: "Tìm kiếm Google",
                        detail: "Nhập từ khóa để mở kết quả tìm kiếm trên Google.",
                        symbol: "magnifyingglass"
                    )
                    .frame(maxHeight: .infinity)
                } else {
                    GoogleSearchResultsWebView(query: submittedQuery)
                }
            }
            .padding(.top, 12)
            .navigationTitle("Google")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }

    private func submitSearch() {
        submittedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct GoogleSearchResultsWebView: UIViewRepresentable {
    let query: String

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.allowsBackForwardNavigationGestures = true
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        guard var components = URLComponents(string: "https://www.google.com/search") else { return }
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        guard let url = components.url, webView.url != url else { return }
        webView.load(URLRequest(url: url))
    }
}

private struct GoogleImageSearchWebView: UIViewRepresentable {
    let query: String

    func makeUIView(context: Context) -> WKWebView {
        let view = WKWebView()
        view.allowsBackForwardNavigationGestures = true
        return view
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        guard var components = URLComponents(string: "https://www.google.com/search") else { return }
        components.queryItems = [
            URLQueryItem(name: "tbm", value: "isch"),
            URLQueryItem(name: "q", value: query)
        ]
        guard let url = components.url, webView.url != url else { return }
        webView.load(URLRequest(url: url))
    }
}

private struct ProjectView: View {
    var body: some View {
        NavigationStack {
            List {
                FaceIDSettingsSection()
                Section("Dự án") {
                    LabeledContent("Tên", value: "Troll Store VIP All-in-One")
                    LabeledContent("Phiên bản", value: "1.6.7")
                    LabeledContent("Build", value: "108")
                    LabeledContent("Nền tảng", value: "iOS 16 trở lên")
                    LabeledContent("Gói", value: "IPA · TIPA · TAR · ZIP")
                }
                Section("Nguồn chính thức") {
                    LabeledContent("Nhà phát triển", value: "dophuong3308-debug")
                    LabeledContent("Mã nguồn", value: "GitHub")
                    Link(destination: URL(string: "https://github.com/dophuong3308-debug/Onikatvv-")!) {
                        Label("Kho mã nguồn Troll Store", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    Link(destination: URL(string: "https://github.com/dophuong3308-debug/Onikatvv-/releases/latest")!) {
                        Label("Trang tải bản phát hành", systemImage: "arrow.down.circle")
                    }
                    Link(destination: URL(string: "https://github.com/dophuong3308-debug/Onikatvv-/commits/main/")!) {
                        Label("Lịch sử cập nhật và thay đổi", systemImage: "clock.arrow.circlepath")
                    }
                    Text("Chỉ tải bản cài đặt từ trang Releases của kho mã nguồn này. Chữ ký Apple phải được xác minh riêng; tên nguồn GitHub không thay thế chứng chỉ hoặc hồ sơ cấp phép hợp lệ.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("Năm khu vực") {
                    Label("Thư viện", systemImage: "square.stack.3d.up")
                    Label("BETA", systemImage: "crown")
                    Label("VIP Admin", systemImage: "lock.shield")
                    Label("Cloud", systemImage: "cloud")
                    Label("Project", systemImage: "hammer")
                }
                Section("Phần chưa hoàn tất") {
                    Text("Cấu hình ký IPA hỗ trợ bật đồng thời máy chủ riêng và GitHub Actions, đồng thời chọn phương án ưu tiên trong Thư viện. Máy chủ riêng vẫn cần macOS signing worker và API HTTPS; GitHub Actions cần cấu hình GitHub Secrets. Workflow hiện tại ký bản dựng của dự án, chưa nhận IPA tùy ý từ ứng dụng. Cài đặt OTA cần IPA đã ký hợp lệ và người dùng xác nhận trên iPhone.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Project")
        }
    }
}

private struct EmptyStateView: View {
    let title: String
    let detail: String
    let symbol: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.largeTitle).foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(detail).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
    }
}


private struct BrowserHubView: View {
    @State private var address = "https://www.google.com"
    @State private var currentURL = URL(string: "https://www.google.com")!
    @State private var reloadToken = UUID()
    @State private var showChromeNotice = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Nhập địa chỉ hoặc tìm kiếm Google", text: $address)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .onSubmit { navigate() }
                    Button(action: navigate) {
                        Image(systemName: "arrow.forward.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.cyan)
                    }
                }
                .padding(12)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))

                HStack(spacing: 8) {
                    Button { loadGoogle() } label: {
                        Label("Google", systemImage: "magnifyingglass")
                    }
                    .buttonStyle(.bordered)
                    Button { openSafari() } label: {
                        Label("Safari", systemImage: "safari")
                    }
                    .buttonStyle(.bordered)
                    Button { openChrome() } label: {
                        Label("Chrome", systemImage: "globe")
                    }
                    .buttonStyle(.bordered)
                }
                .font(.caption.weight(.semibold))
                .tint(.cyan)

                EmbeddedBrowser(url: currentURL, reloadToken: reloadToken)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.12), lineWidth: 1))
            }
            .padding(12)
            .background(Color.black.opacity(0.92))
            .navigationTitle("Trình duyệt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { reloadToken = UUID() } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    Button { openChrome() } label: {
                        Image(systemName: "arrow.up.right.square")
                    }
                }
            }
            .alert("Google Chrome chưa khả dụng", isPresented: $showChromeNotice) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("Hãy cài Google Chrome từ App Store. Nếu chưa cài, bạn vẫn có thể tiếp tục duyệt web trong ứng dụng hoặc mở bằng trình duyệt mặc định.")
            }
        }
    }

    private func navigate() {
        let raw = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        let candidate: String
        if raw.contains(" ") {
            candidate = "https://www.google.com/search?q=" + (raw.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")
        } else if raw.contains(".") && !raw.contains("://") {
            candidate = "https://" + raw
        } else if raw.hasPrefix("http://") || raw.hasPrefix("https://") {
            candidate = raw
        } else {
            candidate = "https://www.google.com/search?q=" + (raw.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")
        }
        guard let url = URL(string: candidate), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
        currentURL = url
        address = url.absoluteString
    }

    private func loadGoogle() {
        guard let url = URL(string: "https://www.google.com") else { return }
        currentURL = url
        address = url.absoluteString
    }

    private func openSafari() {
        guard var components = URLComponents(url: currentURL, resolvingAgainstBaseURL: false) else {
            UIApplication.shared.open(currentURL)
            return
        }
        components.scheme = currentURL.scheme?.lowercased() == "http" ? "x-safari-http" : "x-safari-https"
        guard let safariURL = components.url else {
            UIApplication.shared.open(currentURL)
            return
        }
        UIApplication.shared.open(safariURL, options: [:]) { success in
            if !success { UIApplication.shared.open(currentURL) }
        }
    }

    private func openChrome() {
        var components = URLComponents()
        components.scheme = "googlechrome"
        components.host = "navigate"
        components.queryItems = [URLQueryItem(name: "url", value: currentURL.absoluteString)]
        guard let chromeURL = components.url else {
            showChromeNotice = true
            return
        }
        UIApplication.shared.open(chromeURL, options: [:]) { success in
            if !success { showChromeNotice = true }
        }
    }
}

private struct EmbeddedBrowser: UIViewRepresentable {
    let url: URL
    let reloadToken: UUID

    func makeUIView(context: Context) -> WKWebView {
        let view = WKWebView(frame: .zero)
        view.allowsBackForwardNavigationGestures = true
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if webView.url != url {
            webView.load(URLRequest(url: url))
        } else if context.coordinator.reloadToken != reloadToken {
            webView.reload()
        }
        context.coordinator.reloadToken = reloadToken
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var reloadToken = UUID()
    }
}


private struct ShareableFile: Identifiable {
    let id = UUID()
    let urls: [URL]
    init(url: URL) { self.urls = [url] }
    init(urls: [URL]) { self.urls = urls }
}

// UIKit activity controller avoids URL ShareLink's blank presentation for local documents.

private struct ExportableFile: Identifiable {
    let id = UUID()
    let urls: [URL]
    init(url: URL) { self.urls = [url] }
    init(urls: [URL]) { self.urls = urls }
}

private struct DocumentExportPicker: UIViewControllerRepresentable {
    let urls: [URL]

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        UIDocumentPickerViewController(forExporting: urls, asCopy: true)
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
}

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        // UIActivityViewController must have a valid popover anchor on iPad.
        if let popover = controller.popoverPresentationController {
            popover.sourceView = controller.view
            popover.sourceRect = CGRect(
                x: controller.view.bounds.midX,
                y: controller.view.bounds.midY,
                width: 0,
                height: 0
            )
            popover.permittedArrowDirections = []
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

private func isPhotoFile(_ url: URL) -> Bool {
    ["jpg", "jpeg", "png", "heic", "gif", "webp", "tiff", "bmp"].contains(url.pathExtension.lowercased())
}

private func isVideoFile(_ url: URL) -> Bool {
    ["mov", "mp4", "m4v", "avi", "mkv"].contains(url.pathExtension.lowercased())
}

private extension LibraryView {
    func toggleMediaSelection(_ url: URL) {
        guard isPhotoFile(url) || isVideoFile(url) else { return }
        if selectedMediaForPhotos.contains(url) {
            selectedMediaForPhotos.remove(url)
        } else {
            selectedMediaForPhotos.insert(url)
        }
    }

    func deleteSelectedMedia() {
        let urls = Array(selectedMediaForPhotos)
        guard !urls.isEmpty else { return }
        for url in urls { store.remove(url) }
        selectedMediaForPhotos.removeAll()
        isSelectingMediaForPhotos = false
        shareSaveError = nil
    }

    func saveMediaToPhotos(_ url: URL) {
        saveMediaToPhotos([url])
    }

    func saveMediaToPhotos(_ urls: [URL]) {
        let mediaURLs = urls.filter { isPhotoFile($0) || isVideoFile($0) }
        guard !mediaURLs.isEmpty else {
            shareSaveError = "Không tìm thấy tệp ảnh hoặc video hợp lệ để lưu."
            return
        }

        guard mediaURLs.allSatisfy({ FileManager.default.fileExists(atPath: $0.path) }) else {
            shareSaveError = "Một hoặc nhiều tệp không còn tồn tại trong thư viện. Hãy làm mới thư viện rồi thử lại."
            return
        }

        let saveAuthorized: (PHAuthorizationStatus) -> Void = { status in
            guard status == .authorized else {
                DispatchQueue.main.async {
                    shareSaveError = "Troll Store VIP chưa được cấp quyền thêm ảnh vào Apple Photos. Mở Cài đặt > Quyền riêng tư & Bảo mật > Ảnh và cho phép Troll Store VIP."
                }
                return
            }

            PHPhotoLibrary.shared().performChanges {
                for url in mediaURLs {
                    let request = PHAssetCreationRequest.forAsset()
                    if isVideoFile(url) {
                        request.addResource(with: .video, fileURL: url, options: nil)
                    } else {
                        request.addResource(with: .photo, fileURL: url, options: nil)
                    }
                }
            } completionHandler: { success, error in
                DispatchQueue.main.async {
                    if success {
                        selectedMediaForPhotos.removeAll()
                        isSelectingMediaForPhotos = false
                        shareSaveError = "Đã lưu thành công \(mediaURLs.count) mục vào ứng dụng Ảnh."
                    } else {
                        shareSaveError = error?.localizedDescription ?? "Apple Photos không thể nhập tệp này. Hãy kiểm tra định dạng ảnh/video và dung lượng thiết bị."
                    }
                }
            }
        }

        let currentStatus = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if currentStatus == .notDetermined {
            PHPhotoLibrary.requestAuthorization(for: .addOnly, handler: saveAuthorized)
        } else {
            saveAuthorized(currentStatus)
        }
    }}
