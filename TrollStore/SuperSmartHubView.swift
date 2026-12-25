import SwiftUI

enum HubFeature: String, CaseIterable, Identifiable {
    case ai = "AI Assistant"
    case media = "Media Center"
    case widgets = "Widget Center"
    case library = "Smart Library"
    case security = "Security Center"
    case language = "Global Language"
    case vision = "AI Vision"
    case voice = "AI Voice"
    case translator = "AI Translator"
    case search = "Smart Search"
    case automation = "Automation Center"
    case cloud = "Cloud Sync"
    case privacy = "Passkey & Privacy"
    case tasks = "Task Manager"
    case backup = "Smart Backup"
    case accessibility = "Accessibility Center"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .ai: "sparkles"
        case .media: "play.rectangle.on.rectangle"
        case .widgets: "square.grid.2x2"
        case .library: "books.vertical"
        case .security: "shield.lefthalf.filled"
        case .language: "globe"
        case .vision: "viewfinder"
        case .voice: "waveform"
        case .translator: "character.bubble"
        case .search: "magnifyingglass"
        case .automation: "gearshape.2"
        case .cloud: "cloud"
        case .privacy: "key.horizontal"
        case .tasks: "checklist"
        case .backup: "externaldrive.badge.timemachine"
        case .accessibility: "figure.mixed"
        }
    }
    var detail: String {
        switch self {
        case .ai: "Khu vực truy cập các trợ lý AI hiện có như ChatGPT và Gemini."
        case .media: "Quản lý ảnh, video, âm thanh và tệp; các thao tác lưu, chia sẻ, xuất và xóa."
        case .widgets: "Không gian tập trung cho các tiện ích và công cụ nhanh."
        case .library: "Kho dữ liệu dùng chung cho thư viện và kho lưu trữ trong ứng dụng."
        case .security: "Cài đặt khóa ứng dụng và xác thực trên thiết bị."
        case .language: "Chọn ngôn ngữ giao diện và quản lý tùy chọn ngôn ngữ."
        case .vision: "Khu vực dành cho nhận dạng văn bản và phân tích hình ảnh."
        case .voice: "Khu vực dành cho tương tác giọng nói và chuyển giọng nói thành văn bản."
        case .translator: "Công cụ dịch nội dung giữa các ngôn ngữ."
        case .search: "Tìm kiếm tập trung các mục và công cụ trong ứng dụng."
        case .automation: "Tập trung các tác vụ tự động hóa được hỗ trợ."
        case .cloud: "Đồng bộ dữ liệu khi máy chủ Cloud và tài khoản đã được cấu hình."
        case .privacy: "Quản lý quyền riêng tư, khóa truy cập và các tùy chọn bảo vệ."
        case .tasks: "Theo dõi và tổ chức các tác vụ trong ứng dụng."
        case .backup: "Sao lưu và khôi phục dữ liệu khi có đích lưu trữ khả dụng."
        case .accessibility: "Các tùy chọn hỗ trợ điều hướng và khả năng tiếp cận."
        }
    }
    var availability: String {
        switch self {
        case .ai, .media, .library, .security: "Có nền tảng hiện tại"
        default: "Cần triển khai / kết nối"
        }
    }
}

struct SuperSmartHubView: View {
    @State private var searchText = ""
    @State private var selectedFeature: HubFeature?

    private var filteredFeatures: [HubFeature] {
        guard !searchText.isEmpty else { return HubFeature.allCases }
        return HubFeature.allCases.filter {
            $0.rawValue.localizedCaseInsensitiveContains(searchText) ||
            $0.detail.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(colors: [Color(red: 0.015, green: 0.025, blue: 0.075), .black],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Troll Store VIP", systemImage: "crown.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.yellow)
                            Text("Super Smart Hub")
                                .font(.system(size: 28, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                            Text("Một bảng điều khiển • 16 nhóm công cụ • Chọn từng tính năng riêng")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.7))
                        }
                        .padding(.top, 8)

                        HStack(spacing: 9) {
                            Image(systemName: "magnifyingglass").foregroundStyle(.cyan)
                            TextField("Tìm kiếm tính năng...", text: $searchText)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .foregroundStyle(.white)
                        }
                        .padding(13)
                        .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.15)))

                        LazyVStack(spacing: 10) {
                            ForEach(filteredFeatures) { feature in
                                Button {
                                    selectedFeature = feature
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: feature.symbol)
                                            .font(.title3.weight(.semibold))
                                            .foregroundStyle(.cyan)
                                            .frame(width: 42, height: 42)
                                            .background(.cyan.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(feature.rawValue)
                                                .font(.headline)
                                                .foregroundStyle(.white)
                                            Text(feature.availability)
                                                .font(.caption2)
                                                .foregroundStyle(.white.opacity(0.6))
                                        }
                                        Spacer(minLength: 4)
                                        Text("VÀO")
                                            .font(.caption.weight(.black))
                                            .foregroundStyle(.black)
                                            .padding(.horizontal, 13)
                                            .padding(.vertical, 8)
                                            .background(Color.cyan, in: Capsule())
                                    }
                                    .padding(12)
                                    .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
                                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.11)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .navigationBarHidden(true)
            .navigationDestination(item: $selectedFeature) { feature in
                HubFeatureDetailView(feature: feature) {
                    selectedFeature = nil
                }
            }
        }
    }
}

private struct HubFeatureDetailView: View {
    let feature: HubFeature
    let onExit: () -> Void

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.015, green: 0.025, blue: 0.075), .black],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: feature.symbol)
                    .font(.system(size: 52, weight: .semibold))
                    .foregroundStyle(.cyan)
                Text(feature.rawValue)
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                Text(feature.detail)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.78))
                Text(feature.availability)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.yellow)
                Button(action: onExit) {
                    Label("THOÁT — Về Super Smart Hub", systemImage: "arrow.uturn.backward")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.cyan, in: Capsule())
                }
                .padding(.top, 8)
            }
            .padding(24)
            .frame(maxWidth: 440)
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}
