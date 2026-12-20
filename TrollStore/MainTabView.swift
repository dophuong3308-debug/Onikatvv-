import SwiftUI
import UniformTypeIdentifiers

private enum StoreTab: String, CaseIterable {
    case library = "Thư viện"
    case beta = "BETA"
    case admin = "VIP Admin"
    case cloud = "Cloud"
    case project = "Project"

    var symbol: String {
        switch self {
        case .library: return "square.stack.3d.up"
        case .beta: return "crown"
        case .admin: return "lock.shield"
        case .cloud: return "cloud"
        case .project: return "hammer"
        }
    }
}

struct MainTabView: View {
    @State private var selection: StoreTab = .library

    var body: some View {
        TabView(selection: $selection) {
            LibraryView()
                .tabItem { Label(StoreTab.library.rawValue, systemImage: StoreTab.library.symbol) }
                .tag(StoreTab.library)
            BetaView()
                .tabItem { Label(StoreTab.beta.rawValue, systemImage: StoreTab.beta.symbol) }
                .tag(StoreTab.beta)
            AdminView()
                .tabItem { Label(StoreTab.admin.rawValue, systemImage: StoreTab.admin.symbol) }
                .tag(StoreTab.admin)
            CloudView()
                .tabItem { Label(StoreTab.cloud.rawValue, systemImage: StoreTab.cloud.symbol) }
                .tag(StoreTab.cloud)
            ProjectView()
                .tabItem { Label(StoreTab.project.rawValue, systemImage: StoreTab.project.symbol) }
                .tag(StoreTab.project)
        }
        .tint(.indigo)
    }
}

private struct LibraryView: View {
    @StateObject private var store = FileStore()
    @State private var showingImporter = false
    @State private var searchText = ""
    @State private var errorMessage: String?

    private var visibleFiles: [URL] {
        guard !searchText.isEmpty else { return store.files }
        return store.files.filter { $0.lastPathComponent.localizedCaseInsensitiveContains(searchText) }
    }

    private var allowedTypes: [UTType] {
        ["ipa", "tipa", "zip", "tar", "gz"].compactMap { UTType(filenameExtension: $0) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Troll Store").font(.largeTitle.bold())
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
                                ShareLink(item: url) {
                                    Image(systemName: "square.and.arrow.up")
                                }
                                .accessibilityLabel("Chia sẻ \(url.lastPathComponent)")
                            }
                        }
                        .onDelete { offsets in
                            let targets = offsets.map { visibleFiles[$0] }
                            targets.forEach { store.remove($0) }
                        }
                    }
                }

                Section {
                    Text("Thư viện hiện hỗ trợ nhập, lưu cục bộ, tìm kiếm, chia sẻ và xóa tệp. Chức năng ký/cài đặt IPA chưa được tích hợp.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Thư viện")
            .searchable(text: $searchText, prompt: "Tìm tên tệp")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingImporter = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Nhập tệp")
                }
            }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: allowedTypes, allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls):
                    do { try store.importFiles(urls) }
                    catch { errorMessage = error.localizedDescription }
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

private struct BetaView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label("Troll Store BETA", systemImage: "crown.fill")
                        .font(.title2.bold())
                    Text("Khu vực dành cho các tính năng thử nghiệm.")
                        .foregroundStyle(.secondary)
                }
                Section("Trạng thái") {
                    Label("Giao diện BETA", systemImage: "checkmark.circle")
                    Label("Tính năng thử nghiệm trực tuyến", systemImage: "clock")
                        .foregroundStyle(.secondary)
                }
                Section {
                    Text("Chưa có hệ thống tài khoản, cấp phép hoặc máy chủ BETA. Không hiển thị trạng thái đăng ký giả.")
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
            List {
                Section {
                    Label("VIP Admin", systemImage: "lock.shield.fill")
                        .font(.title2.bold())
                    Text("Khu vực quản trị dự án.")
                        .foregroundStyle(.secondary)
                }
                Section("Bảo mật") {
                    Label("Chưa cấu hình xác thực quản trị", systemImage: "exclamationmark.shield")
                        .foregroundStyle(.orange)
                    Text("Không có tài khoản hoặc mật khẩu quản trị mặc định được nhúng trong ứng dụng.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("VIP Admin")
        }
    }
}

private struct CloudView: View {
    @AppStorage("CloudAddress") private var cloudAddress = ""
    @State private var status = "Chưa kiểm tra kết nối"
    @State private var isChecking = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Máy chủ Cloud") {
                    TextField("https://example.com", text: $cloudAddress)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        Task { await checkConnection() }
                    } label: {
                        HStack {
                            if isChecking { ProgressView() }
                            Text(isChecking ? "Đang kiểm tra..." : "Kiểm tra /health")
                        }
                    }
                    .disabled(isChecking || cloudAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Section("Kết quả") {
                    Text(status)
                        .foregroundStyle(.secondary)
                }
                Section {
                    Text("Đây mới là phần cấu hình và kiểm tra máy chủ. Chưa có dịch vụ lưu trữ 100 GB, sao lưu hoặc khôi phục thực tế.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Cloud")
        }
    }

    @MainActor
    private func checkConnection() async {
        guard let base = URL(string: cloudAddress.trimmingCharacters(in: .whitespacesAndNewlines)),
              let url = URL(string: "/health", relativeTo: base)?.absoluteURL,
              url.scheme == "https" || url.scheme == "http" else {
            status = "Địa chỉ máy chủ không hợp lệ."
            return
        }
        isChecking = true
        defer { isChecking = false }
        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 12
            let (_, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse {
                status = "Máy chủ phản hồi HTTP \(http.statusCode)."
            } else {
                status = "Đã nhận phản hồi từ máy chủ."
            }
        } catch {
            status = "Không kết nối được: \(error.localizedDescription)"
        }
    }
}

private struct ProjectView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("Dự án") {
                    LabeledContent("Tên", value: "Troll Store VIP All-in-One")
                    LabeledContent("Nền tảng", value: "iOS 16 trở lên")
                    LabeledContent("Gói", value: "IPA · TIPA · TAR · ZIP")
                }
                Section("Năm khu vực") {
                    Label("Thư viện", systemImage: "square.stack.3d.up")
                    Label("BETA", systemImage: "crown")
                    Label("VIP Admin", systemImage: "lock.shield")
                    Label("Cloud", systemImage: "cloud")
                    Label("Project", systemImage: "hammer")
                }
                Section("Phần chưa hoàn tất") {
                    Text("Ký IPA, cài đặt ứng dụng, xác thực VIP Admin, backend Cloud và đồng bộ dữ liệu chưa được triển khai.")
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
