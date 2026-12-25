import SwiftUI

private struct TrollAIMessage: Identifiable, Codable {
    enum Role: String, Codable { case user, assistant }
    var id: UUID
    var role: Role
    var text: String
    var date: Date

    init(role: Role, text: String) {
        self.id = UUID()
        self.role = role
        self.text = text
        self.date = Date()
    }
}

struct TrollStoreAIAssistantView: View {
    @AppStorage("TrollStoreAIChatHistory") private var savedHistory = ""
    @State private var messages: [TrollAIMessage] = []
    @State private var draft = ""
    @State private var showClearConfirmation = false
    @FocusState private var inputFocused: Bool

    private let suggestions = [
        "Cách lưu video vào thư viện?",
        "Kho tổng dùng để làm gì?",
        "Cloud hiện có những chức năng nào?",
        "Cách phát video có âm thanh?"
    ]

    var body: some View {
        VStack(spacing: 0) {
            header
            if messages.isEmpty {
                welcomePanel
            } else {
                conversation
            }
            composer
        }
        .background(Color(red: 0.025, green: 0.035, blue: 0.085))
        .navigationTitle("AI Assistant")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showClearConfirmation = true
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityLabel("Xóa cuộc trò chuyện")
                .disabled(messages.isEmpty)
            }
        }
        .onAppear(perform: restoreHistory)
        .confirmationDialog("Xóa toàn bộ cuộc trò chuyện?", isPresented: $showClearConfirmation, titleVisibility: .visible) {
            Button("Xóa cuộc trò chuyện", role: .destructive) {
                messages.removeAll()
                persistHistory()
            }
            Button("Hủy", role: .cancel) {}
        }
    }

    private var header: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(
                    LinearGradient(colors: [.cyan, .blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                Image(systemName: "sparkles")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
            }
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text("Troll Store AI").font(.headline.bold()).foregroundStyle(.white)
                HStack(spacing: 5) {
                    Circle().fill(.green).frame(width: 7, height: 7)
                    Text("Trợ lý hướng dẫn nội bộ").font(.caption).foregroundStyle(.white.opacity(0.68))
                }
            }
            Spacer()
            Text("HELP").font(.caption2.bold()).tracking(1.2)
                .foregroundStyle(.cyan)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.cyan.opacity(0.12), in: Capsule())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.white.opacity(0.045))
    }

    private var welcomePanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Spacer(minLength: 24)
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 42))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.cyan, .purple)
                    .frame(maxWidth: .infinity)
                VStack(spacing: 7) {
                    Text("Xin chào! Mình có thể giúp gì?")
                        .font(.title3.bold()).foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    Text("Hỏi về cách tìm kiếm, sử dụng và xử lý sự cố trong Troll Store VIP.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.68))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 9) {
                    Text("GỢI Ý CÂU HỎI").font(.caption2.bold()).tracking(1.1)
                        .foregroundStyle(.cyan.opacity(0.9))
                    ForEach(suggestions, id: \.self) { suggestion in
                        Button {
                            send(suggestion)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "magnifyingglass").foregroundStyle(.cyan)
                                Text(suggestion).foregroundStyle(.white).font(.subheadline)
                                Spacer()
                                Image(systemName: "arrow.up.left").foregroundStyle(.white.opacity(0.4))
                            }
                            .padding(13)
                            .background(.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 13))
                            .overlay(RoundedRectangle(cornerRadius: 13).stroke(.white.opacity(0.08), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer(minLength: 20)
                Text("Trợ lý hiện sử dụng bộ hướng dẫn tích hợp trong ứng dụng; chưa kết nối mô hình AI trực tuyến.")
                    .font(.caption2).foregroundStyle(.white.opacity(0.42))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .padding(18)
        }
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 16) {
                    ForEach(messages) { message in
                        messageBubble(message)
                            .id(message.id)
                    }
                }
                .padding(15)
            }
            .onChange(of: messages.count) { _, _ in
                guard let last = messages.last else { return }
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(last.id, anchor: .bottom) }
            }
        }
    }

    private func messageBubble(_ message: TrollAIMessage) -> some View {
        HStack(alignment: .top, spacing: 9) {
            if message.role == .assistant {
                Image(systemName: "sparkles")
                    .font(.caption.bold()).foregroundStyle(.cyan)
                    .frame(width: 28, height: 28)
                    .background(.cyan.opacity(0.14), in: Circle())
            } else {
                Spacer(minLength: 34)
            }
            Text(message.text)
                .font(.subheadline)
                .foregroundStyle(.white)
                .textSelection(.enabled)
                .padding(13)
                .background(
                    message.role == .user ? Color.blue.opacity(0.48) : Color.white.opacity(0.075),
                    in: RoundedRectangle(cornerRadius: 16)
                )
                .frame(maxWidth: 310, alignment: message.role == .user ? .trailing : .leading)
            if message.role == .user {
                Image(systemName: "person.crop.circle.fill")
                    .font(.title3).foregroundStyle(.white.opacity(0.7))
            } else {
                Spacer(minLength: 20)
            }
        }
        .frame(maxWidth: .infinity, alignment: message.role == .user ? .trailing : .leading)
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 9) {
            TextField("Nhập câu hỏi về Troll Store VIP…", text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .focused($inputFocused)
                .submitLabel(.send)
                .onSubmit { sendDraft() }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .foregroundStyle(.white)
                .tint(.cyan)
                .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 22))
            Button(action: sendDraft) {
                Image(systemName: "arrow.up")
                    .font(.headline.bold()).foregroundStyle(.black)
                    .frame(width: 42, height: 42)
                    .background(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray : Color.cyan, in: Circle())
            }
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel("Gửi câu hỏi")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.black.opacity(0.22))
    }

    private func sendDraft() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        draft = ""
        send(text)
    }

    private func send(_ text: String) {
        messages.append(TrollAIMessage(role: .user, text: text))
        messages.append(TrollAIMessage(role: .assistant, text: answer(for: text)))
        persistHistory()
        inputFocused = false
    }

    private func answer(for question: String) -> String {
        let q = question.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        if q.contains("video") || q.contains("phim") {
            return "Để lưu video: mở Thư viện hoặc Media Cloud, chọn mục nhập video từ Ảnh/Tệp, chọn video rồi chờ quá trình nhập hoàn tất. Video được lưu trong vùng dữ liệu ứng dụng. Với video dài hoặc dung lượng lớn, hãy bảo đảm iPhone còn đủ dung lượng trống và không đóng ứng dụng khi đang nhập. Nếu ứng dụng bị thoát, hãy thử lại sau khi khởi động máy và kiểm tra dung lượng.\n\nNếu video phát không có tiếng, kiểm tra âm lượng, chế độ im lặng và thử phát lại bằng trình phát trong ứng dụng. Đây là hướng dẫn; cần kiểm thử trên thiết bị để xác nhận bản sửa lỗi."
        }
        if q.contains("kho tong") || q.contains("kho tổng") || q.contains("luu tru") || q.contains("lưu trữ") {
            return "Kho tổng là khu vực tập trung để duyệt các tệp trong thư viện. Mở tab “Kho tổng”, chọn tệp để xem hoặc dùng các thao tác chia sẻ/xóa nếu mục đó được hỗ trợ. Hãy kiểm tra kỹ trước khi xóa vì thao tác này có thể loại bỏ tệp khỏi vùng lưu trữ của ứng dụng."
        }
        if q.contains("cloud") {
            return "Tab Cloud hiện có giao diện quản lý và các mục liên quan đến sao lưu/khôi phục. Lưu ý: giao diện Cloud không đồng nghĩa đã có dịch vụ lưu trữ từ xa. Đồng bộ thật cần máy chủ và tài khoản được cấu hình; không nên xem dung lượng hiển thị trong giao diện là dung lượng đám mây đã cấp."
        }
        if q.contains("ai") || q.contains("tro ly") || q.contains("trợ lý") {
            return "AI Assistant là nơi đặt câu hỏi về tính năng, tìm vị trí chức năng và nhận hướng dẫn thao tác. Bạn có thể nhập câu hỏi ở ô phía dưới hoặc chọn một gợi ý. Phiên bản này dùng bộ hướng dẫn nội bộ, chưa phải chatbot AI trực tuyến."
        }
        if q.contains("beta") || q.contains("vip admin") || q.contains("admin") {
            return "BETA là khu vực các tính năng thử nghiệm. VIP Admin hiện có giao diện quản trị; không nên coi giao diện đó là hệ thống xác thực quản trị hoàn chỉnh nếu chưa cấu hình và kiểm thử quyền truy cập."
        }
        if q.contains("tim") || q.contains("tìm") || q.contains("chuc nang") || q.contains("chức năng") || q.contains("o dau") || q.contains("ở đâu") {
            return "Bạn có thể tìm chức năng theo nhóm: Thư viện/Kho tổng để quản lý tệp; Media Cloud cho nội dung đa phương tiện; Cloud cho giao diện sao lưu và dịch vụ liên quan; BETA cho tính năng thử nghiệm; Project cho thông tin dự án. Hãy nói tên chức năng cụ thể, mình sẽ hướng dẫn từng bước."
        }
        if q.contains("loi") || q.contains("lỗi") || q.contains("vang") || q.contains("văng") || q.contains("khong hoat dong") || q.contains("không hoạt động") {
            return "Mình có thể giúp khoanh vùng lỗi. Hãy cho biết bạn đang ở tab nào, thao tác ngay trước khi lỗi xảy ra và thông báo hiển thị (nếu có). Trước mắt, hãy kiểm tra dung lượng trống, cập nhật bản ứng dụng mới nhất và thử lại với một tệp nhỏ để phân biệt lỗi tệp với lỗi thao tác."
        }
        return "Mình đã nhận câu hỏi. Trợ lý hiện tập trung vào tìm kiếm, giải thích và hướng dẫn các chức năng Troll Store VIP bằng bộ kiến thức tích hợp. Bạn hãy nêu rõ tên tab hoặc tính năng cần dùng (ví dụ: Thư viện, Kho tổng, Cloud, Media Cloud, BETA), mình sẽ chỉ dẫn cụ thể hơn.\n\nLưu ý: câu trả lời hiện được tạo từ hướng dẫn nội bộ, chưa kết nối mô hình AI trực tuyến."
    }

    private func restoreHistory() {
        guard !savedHistory.isEmpty,
              let data = savedHistory.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([TrollAIMessage].self, from: data) else { return }
        messages = decoded
    }

    private func persistHistory() {
        guard let data = try? JSONEncoder().encode(messages),
              let string = String(data: data, encoding: .utf8) else { return }
        savedHistory = string
    }
}
