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
            LibraryView().tabItem { Label(StoreTab.library.rawValue, systemImage: StoreTab.library.symbol) }.tag(StoreTab.library)
            InfoView(title: "Troll Store BETA", detail: "Khu vực BETA đang được xây dựng.", symbol: "crown").tabItem { Label(StoreTab.beta.rawValue, systemImage: StoreTab.beta.symbol) }.tag(StoreTab.beta)
            InfoView(title: "VIP Admin", detail: "Giao diện quản trị. Xác thực quản trị chưa được tích hợp.", symbol: "lock.shield").tabItem { Label(StoreTab.admin.rawValue, systemImage: StoreTab.admin.symbol) }.tag(StoreTab.admin)
            InfoView(title: "Cloud", detail: "Giao diện Cloud đã có. Cần triển khai máy chủ và lưu trữ thực tế trước khi sử dụng.", symbol: "cloud").tabItem { Label(StoreTab.cloud.rawValue, systemImage: StoreTab.cloud.symbol) }.tag(StoreTab.cloud)
            InfoView(title: "Project", detail: "Thông tin dự án và trạng thái build.", symbol: "hammer").tabItem { Label(StoreTab.project.rawValue, systemImage: StoreTab.project.symbol) }.tag(StoreTab.project)
        }
        .tint(.indigo)
    }
}

private struct LibraryView: View {
    @State private var files: [URL] = []
    @State private var showingImporter = false
    @State private var errorMessage: String?

    private let supportedTypes: [UTType] = [.zip, .data]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Troll Store").font(.largeTitle.bold())
                        Text("VIP PRO IPA · TIPA · TAR · ZIP").font(.subheadline).foregroundStyle(.secondary)
                        Button { showingImporter = true } label: {
                            Label("Nhập tệp", systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.vertical, 8)
                }
                Section("Tệp đã nhập") {
                    if files.isEmpty {
                        ContentUnavailableView("Chưa có tệp", systemImage: "tray", description: Text("Chọn Nhập tệp để thêm tệp từ thiết bị."))
                    } else {
                        ForEach(files, id: \.absoluteString) { url in
                            Label(url.lastPathComponent, systemImage: "doc.archive")
                        }
                        .onDelete { files.remove(atOffsets: $0) }
                    }
                }
                Section {
                    Text("Lưu ý: ứng dụng hiện chỉ quản lý danh sách tệp. Chức năng ký/cài đặt IPA cần được triển khai và kiểm thử riêng.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Thư viện")
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: supportedTypes, allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls):
                    files.append(contentsOf: urls)
                case .failure(let error):
                    errorMessage = error.localizedDescription
                }
            }
            .alert("Không thể nhập tệp", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("Đóng", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }
}

private struct InfoView: View {
    let title: String
    let detail: String
    let symbol: String

    var body: some View {
        NavigationStack {
            ContentUnavailableView(title, systemImage: symbol, description: Text(detail))
                .navigationTitle(title)
        }
    }
}
