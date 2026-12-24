import SwiftUI
import AVFoundation

/// First-launch sequence: 120-second animated introduction, copyright card,
/// then an explicit service-agreement decision before the main interface.
struct StartupAgreementFlow<Content: View>: View {
    @AppStorage("trollStoreIntroCompleted_v1") private var introCompleted = false
    @AppStorage("trollStoreAgreementAccepted_v1") private var agreementAccepted = false
    @State private var phase: Phase = .loading
    @State private var secondsRemaining = 120
    @State private var introTask: Task<Void, Never>?
    @State private var mascotPulse = false
    @State private var speech = AVSpeechSynthesizer()

    private let agreementVersion = "1.0"
    private let content: Content

    private enum Phase {
        case loading, intro, copyright, agreement, app
    }

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        Group {
            switch phase {
            case .loading:
                Color.black.ignoresSafeArea()
                    .onAppear(perform: chooseInitialPhase)
            case .intro:
                introScreen
            case .copyright:
                copyrightScreen
            case .agreement:
                agreementScreen
            case .app:
                content
            }
        }
        .preferredColorScheme(.dark)
        .onDisappear {
            introTask?.cancel()
            speech.stopSpeaking(at: .immediate)
        }
    }

    private func chooseInitialPhase() {
        if agreementAccepted {
            UserDefaults.standard.set(true, forKey: "hasSeenNeonWelcome")
            phase = .app
        } else if introCompleted {
            phase = .agreement
        } else {
            phase = .intro
            startIntroduction()
        }
    }

    private var introScreen: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.015, green: 0.025, blue: 0.09), .black, Color.purple.opacity(0.45)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            VStack(spacing: 24) {
                Spacer()
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 112, weight: .regular))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.cyan, .white.opacity(0.16))
                    .shadow(color: .cyan.opacity(0.8), radius: mascotPulse ? 32 : 12)
                    .scaleEffect(mascotPulse ? 1.08 : 0.94)
                    .rotationEffect(.degrees(mascotPulse ? 5 : -5))
                    .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: mascotPulse)
                VStack(spacing: 8) {
                    HStack(spacing: 7) {
                        Text("Troll Store").foregroundStyle(.white)
                        Text("VIP").foregroundStyle(.yellow)
                    }
                    .font(.system(size: 34, weight: .black, design: .rounded))
                    Text("Chào mừng bạn đến với Troll Store VIP")
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.85))
                    Text("Thư viện ứng dụng • IPA • Ký ứng dụng • Cloud")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.62))
                        .multilineTextAlignment(.center)
                }
                VStack(spacing: 10) {
                    ProgressView(value: Double(120 - secondsRemaining), total: 120)
                        .tint(.cyan)
                    Text("Giới thiệu ứng dụng · \(secondsRemaining) giây còn lại")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.8))
                }
                .padding(.horizontal, 30)
                Spacer()
                Text("Vui lòng xem hết phần giới thiệu để tiếp tục.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.bottom, 24)
            }
            .padding(24)
        }
        .onAppear {
            mascotPulse = true
            if !speech.isSpeaking {
                speak("Xin chào! Chào mừng bạn đến với Troll Store VIP. Ứng dụng hỗ trợ quản lý thư viện, tệp IPA và các công cụ dành cho thiết bị iOS.")
            }
        }
    }

    private var copyrightScreen: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            Text("Copyright © 2026 Troll Store VIP. All rights reserved.")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)
                .padding(24)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            phase = .agreement
        }
    }

    private var agreementScreen: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("Troll Store VIP Service and Privacy Agreement")
                            .font(.title3.bold())
                        Text("Chào mừng bạn đến với Troll Store VIP. Vui lòng đọc thỏa thuận trước khi tiếp tục.")
                            .foregroundStyle(.secondary)

                        agreementSection("1. Giới thiệu", [
                            "Thỏa thuận quy định quyền và trách nhiệm khi bạn sử dụng Troll Store VIP.",
                            "Nếu bạn chưa thành niên, hãy đọc và sử dụng ứng dụng với sự hướng dẫn và đồng ý của cha mẹ hoặc người giám hộ.",
                            "Các chức năng khả dụng phụ thuộc vào phiên bản iOS, thiết bị và quyền hệ thống."
                        ])
                        agreementSection("2. Nội dung dịch vụ", [
                            "Ứng dụng cung cấp công cụ quản lý thư viện, nhập và tải tệp IPA, giải nén, xem thông tin ứng dụng, chỉnh sửa metadata, quản lý chứng chỉ và hỗ trợ quy trình ký ứng dụng.",
                            "Một số chức năng cần Internet, quyền truy cập tệp, chứng chỉ và provisioning profile tương thích."
                        ])
                        agreementSection("3. Quy tắc sử dụng", [
                            "Chỉ tải xuống, chỉnh sửa, ký hoặc cài đặt phần mềm mà bạn có quyền sử dụng hoặc được chủ sở hữu cho phép.",
                            "Không sử dụng ứng dụng để phân phối phần mềm độc hại, nội dung trái pháp luật hoặc vi phạm bản quyền.",
                            "Bạn cần kiểm tra nguồn gốc và độ an toàn của IPA trước khi cài đặt; việc sửa Bundle ID, entitlements hoặc xóa tệp có thể khiến ứng dụng không hoạt động."
                        ])
                        agreementSection("4. Trách nhiệm và giới hạn", [
                            "Khả năng ký và cài đặt phụ thuộc chứng chỉ, provisioning profile, phiên bản iOS và chính sách của Apple. Không bảo đảm mọi IPA đều cài đặt được.",
                            "Hãy sao lưu dữ liệu quan trọng trước khi chỉnh sửa hoặc cài đặt ứng dụng. Dịch vụ bên ngoài có điều khoản và chính sách riêng."
                        ])
                        agreementSection("5. Sở hữu trí tuệ", [
                            "Tên, biểu tượng, giao diện và mã nguồn do dự án phát triển thuộc chủ sở hữu tương ứng. Thành phần bên thứ ba tuân theo giấy phép riêng.",
                            "Quyền đối với tệp do người dùng nhập hoặc tạo thuộc về chủ sở hữu hợp pháp của các tệp đó."
                        ])
                        agreementSection("6. Quyền riêng tư", [
                            "Ứng dụng chỉ nên truy cập dữ liệu cần thiết cho chức năng mà bạn sử dụng và cấp quyền.",
                            "Tệp IPA, chứng chỉ, mật khẩu và dữ liệu cá nhân phải được bảo vệ. Nếu dữ liệu được gửi lên máy chủ hoặc dịch vụ đám mây, việc truyền và mục đích xử lý cần được thông báo rõ.",
                            "Không nhập chứng chỉ hoặc mật khẩu vào nguồn không đáng tin cậy."
                        ])
                        agreementSection("7. Cập nhật thỏa thuận", [
                            "Thỏa thuận có thể được cập nhật khi dịch vụ thay đổi. Các thay đổi quan trọng sẽ được thông báo và có thể yêu cầu bạn xác nhận lại.",
                            "Bạn có thể ngừng sử dụng ứng dụng nếu không đồng ý với nội dung cập nhật."
                        ])
                        Text("Phiên bản thỏa thuận: \(agreementVersion)\nCopyright © 2026 Troll Store VIP. All rights reserved.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(20)
                }
                Divider()
                Button(action: acceptAgreement) {
                    Text("Đồng ý và tiếp tục")
                        .font(.headline)
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Color.cyan, in: Capsule())
                }
                .padding(16)
            }
            .background(Color.black)
            .navigationTitle("Thỏa thuận dịch vụ")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func agreementSection(_ title: String, _ paragraphs: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            ForEach(paragraphs, id: \.self) { paragraph in
                Text(paragraph)
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func startIntroduction() {
        introTask?.cancel()
        introTask = Task { @MainActor in
            for remaining in stride(from: 120, through: 1, by: -1) {
                secondsRemaining = remaining
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            introCompleted = true
            speech.stopSpeaking(at: .immediate)
            phase = .copyright
        }
    }

    private func acceptAgreement() {
        agreementAccepted = true
        introCompleted = true
        UserDefaults.standard.set(true, forKey: "hasSeenNeonWelcome")
        phase = .app
    }

    private func speak(_ text: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "vi-VN")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        speech.speak(utterance)
    }
}
