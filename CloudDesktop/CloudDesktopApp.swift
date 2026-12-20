import SwiftUI

private enum CloudConfig {
    static let repository = "dophuong3308-debug/Onikatvv-"
    static let repositoryURL = URL(string: "https://github.com/" + repository)!
    static let contentsURL = URL(string: "https://api.github.com/repos/" + repository + "/contents")!
    static let actionsURL = URL(string: "https://github.com/" + repository + "/actions")
    static let unsignedWorkflowURL = URL(string: "https://github.com/" + repository + "/actions/workflows/ios-unsigned-ipa.yml")!
    static let signedWorkflowURL = URL(string: "https://github.com/" + repository + "/actions/workflows/ios-signed-ipa.yml")!
}

@main
struct CloudDesktopApp: App {
    var body: some Scene {
        WindowGroup {
            CloudDesktopRootView()
                .preferredColorScheme(.dark)
        }
    }
}

private struct GitHubItem: Decodable, Identifiable {
    let name: String
    let path: String
    let type: String
    let html_url: URL?
    var id: String { path }
}

private enum CloudTab: String, CaseIterable {
    case overview = "Tổng quan"
    case github = "GitHub"
    case build = "Build IPA"
    case info = "Thông tin"

    var symbol: String {
        switch self {
        case .overview: return "square.grid.2x2.fill"
        case .github: return "chevron.left.forwardslash.chevron.right"
        case .build: return "hammer.fill"
        case .info: return "info.circle.fill"
        }
    }
}

struct CloudDesktopRootView: View {
    @State private var selection: CloudTab = .overview
    @State private var files: [GitHubItem] = []
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var selectedFileText = "Chọn một tệp để xem nội dung."
    @State private var selectedFileName = ""

    var body: some View {
        TabView(selection: $selection) {
            overview.tag(CloudTab.overview)
            github.tag(CloudTab.github)
            build.tag(CloudTab.build)
            info.tag(CloudTab.info)
        }
        .tint(Color.cyan)
        .background(Color(red: 0.035, green: 0.055, blue: 0.10))
        .task { await loadRepository() }
    }

    private var overview: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    hero
                    HStack(spacing: 12) {
                        metricCard("GitHub", value: "Kết nối", icon: "checkmark.icloud.fill")
                        metricCard("Build", value: "Actions", icon: "gearshape.2.fill")
                    }
                    actionCard(
                        title: "GitHub Workspace",
                        subtitle: "Duyệt cấu trúc mã nguồn của repository.",
                        symbol: "chevron.left.forwardslash.chevron.right"
                    ) { selection = .github }
                    actionCard(
                        title: "macOS Build Runner",
                        subtitle: "Theo dõi và chạy build trên máy macOS của GitHub Actions.",
                        symbol: "hammer.fill"
                    ) { selection = .build }
                    Text("Cloud Desktop là ứng dụng iOS độc lập. Các tác vụ Xcode được chạy trên GitHub Actions, không chạy trực tiếp trong iPhone.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                }
                .padding()
            }
            .background(CloudBackground())
            .navigationTitle("Cloud Desktop")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Image(systemName: "cloud.fill").foregroundStyle(.cyan)
                }
            }
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "apple.terminal.fill")
                    .font(.system(size: 28, weight: .semibold))
                Spacer()
                Label("ONLINE UI", systemImage: "circle.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.green)
            }
            Text("Your Cloud Workspace")
                .font(.title2.bold())
            Text("Không gian làm việc GitHub gọn gàng trên iPhone, với giao diện lấy cảm hứng từ desktop.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.76))
            Link(destination: CloudConfig.repositoryURL) {
                Label("Mở repository", systemImage: "arrow.up.right")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.white.opacity(0.14), in: Capsule())
            }
            .tint(.white)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Color.blue.opacity(0.62), Color.purple.opacity(0.48), Color.indigo.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 22)
        )
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.15)))
    }

    private var github: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(CloudConfig.repository).font(.headline)
                            Text("Danh sách tệp công khai từ GitHub API").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button { Task { await loadRepository() } } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .disabled(loading)
                    }
                    .padding(.vertical, 4)
                }
                Section("Repository files") {
                    if loading {
                        ProgressView("Đang tải repository…")
                    } else if let errorMessage {
                        Text(errorMessage).foregroundStyle(.orange)
                    } else if files.isEmpty {
                        Text("Chưa có dữ liệu.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(files) { item in
                            Button {
                                Task { await open(item) }
                            } label: {
                                HStack {
                                    Image(systemName: item.type == "dir" ? "folder.fill" : "doc.text")
                                        .foregroundColor(item.type == "dir" ? Color.cyan : Color.secondary)
                                    Text(item.name).foregroundStyle(.primary)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                                }
                            }
                        }
                    }
                }
                if !selectedFileName.isEmpty {
                    Section(selectedFileName) {
                        Text(selectedFileText)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(CloudBackground())
            .navigationTitle("GitHub Explorer")
        }
    }

    private var build: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Build IPA")
                        .font(.largeTitle.bold())
                    Text("Chọn workflow để mở GitHub Actions. Build được thực thi trên macOS runner của GitHub.")
                        .foregroundStyle(.secondary)
                    workflowCard(
                        title: "Unsigned IPA",
                        detail: "Tạo IPA chưa ký để tải xuống và ký bằng chứng chỉ hợp lệ của bạn.",
                        icon: "shippingbox",
                        url: CloudConfig.unsignedWorkflowURL
                    )
                    workflowCard(
                        title: "Signed IPA",
                        detail: "Dùng workflow ký có sẵn. Cần cấu hình certificate và provisioning profile trong GitHub Secrets.",
                        icon: "checkmark.seal",
                        url: CloudConfig.signedWorkflowURL
                    )
                    Link(destination: CloudConfig.actionsURL!) {
                        Label("Xem tất cả build", systemImage: "arrow.up.right.square")
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(.blue.gradient, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .tint(.white)
                    Text("Không nhập GitHub token, mật khẩu, P12 hoặc private key vào ứng dụng. Hãy quản lý thông tin ký trong GitHub Secrets.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .background(CloudBackground())
            .navigationTitle("Build Center")
        }
    }

    private var info: some View {
        NavigationStack {
            List {
                Section("Ứng dụng") {
                    LabeledContent("Tên", value: "Cloud Desktop")
                    LabeledContent("Nền tảng", value: "iOS 16 trở lên")
                    LabeledContent("Repository", value: CloudConfig.repository)
                }
                Section("Tính năng hiện có") {
                    Label("GitHub Explorer chỉ đọc", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    Label("Liên kết workflow IPA", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    Label("Giao diện iPhone độc lập", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                }
                Section("Giới hạn hiện tại") {
                    Text("Bản này chưa phải máy macOS ảo, chưa có ổ đĩa cloud 100 GB, OAuth ghi/commit mã nguồn hoặc máy chủ ký IPA riêng. Không hiển thị trạng thái build trực tiếp trong ứng dụng ở phiên bản đầu.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section {
                    Link("Mở trang Cloud Desktop Web", destination: URL(string: "https://dophuong3308-debug.github.io/Onikatvv-/")!)
                    Link("Mở GitHub", destination: CloudConfig.repositoryURL)
                }
            }
            .scrollContentBackground(.hidden)
            .background(CloudBackground())
            .navigationTitle("Thông tin")
        }
    }

    private func metricCard(_ title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).font(.title3).foregroundStyle(.cyan)
            Text(value).font(.headline)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
    }

    private func actionCard(title: String, subtitle: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.title2).foregroundStyle(.cyan).frame(width: 38)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding(16)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private func workflowCard(title: String, detail: String, icon: String, url: URL) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(.secondary)
            Link(destination: url) {
                Label("Mở workflow trên GitHub", systemImage: "arrow.up.right")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.blue.opacity(0.8), in: Capsule())
            }
            .tint(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(17)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.1)))
    }

    @MainActor
    private func loadRepository() async {
        loading = true
        errorMessage = nil
        defer { loading = false }
        do {
            var request = URLRequest(url: CloudConfig.contentsURL)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("CloudDesktop-iOS", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            files = try JSONDecoder().decode([GitHubItem].self, from: data)
        } catch {
            errorMessage = "Không tải được GitHub: \(error.localizedDescription)"
        }
    }

    @MainActor
    private func open(_ item: GitHubItem) async {
        selectedFileName = item.path
        guard item.type == "file", let url = item.html_url else {
            selectedFileText = "Đây là thư mục. Mở repository trên GitHub để duyệt sâu hơn."
            return
        }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            selectedFileText = String(data: data, encoding: .utf8) ?? "Không đọc được nội dung văn bản."
        } catch {
            selectedFileText = "Không thể mở tệp: \(error.localizedDescription)"
        }
    }
}

private struct CloudBackground: View {
    var body: some View {
        LinearGradient(
            colors: [Color(red: 0.055, green: 0.09, blue: 0.17), Color(red: 0.025, green: 0.035, blue: 0.075)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}
