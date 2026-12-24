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
    @State private var introMusic: IntroMusicPlayer?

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
            stopMusic()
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
                IntroMascot(isAnimating: mascotPulse)
                    .frame(width: 190, height: 190)
                    .shadow(color: .cyan.opacity(0.65), radius: mascotPulse ? 30 : 12)
                    .scaleEffect(mascotPulse ? 1.035 : 0.97)
                    .animation(.spring(response: 1.0, dampingFraction: 0.58).repeatForever(autoreverses: true), value: mascotPulse)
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
            startMusic()
            if !speech.isSpeaking {
                speakIntroduction()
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
            stopMusic()
            phase = .copyright
        }
    }

    private func acceptAgreement() {
        stopMusic()
        agreementAccepted = true
        introCompleted = true
        UserDefaults.standard.set(true, forKey: "hasSeenNeonWelcome")
        phase = .app
    }

    private func speakIntroduction() {
        let lines = [
            "Xin chào! Mình là trợ lý của Troll Store VIP. Chào mừng bạn đến với không gian quản lý ứng dụng iOS.",
            "Trong Thư viện, bạn có thể tập trung các tệp IPA, TIPA, ZIP và những định dạng được ứng dụng hỗ trợ. Bạn có thể chọn tệp, xem thông tin và sắp xếp nội dung thuận tiện hơn.",
            "Với tệp tương thích, phần thông tin ứng dụng giúp bạn kiểm tra tên, phiên bản và mã định danh. Công cụ metadata hỗ trợ chỉnh sửa một số thông tin trước khi đóng gói lại. Hãy kiểm tra kỹ trước khi lưu thay đổi.",
            "Khu vực chứng chỉ giúp bạn quản lý tệp chứng chỉ và hồ sơ cấp phép. Việc ký và cài đặt chỉ khả dụng khi chứng chỉ, hồ sơ, thiết bị và phiên bản iOS tương thích. Không phải IPA nào cũng có thể cài đặt.",
            "Khu vực Cloud và Dự án đưa các công cụ liên quan vào cùng một giao diện. Những chức năng cần máy chủ hoặc Internet phụ thuộc vào tình trạng dịch vụ thực tế; hãy xem thông báo trạng thái trong ứng dụng.",
            "Troll Store VIP hướng tới thao tác rõ ràng: chọn tệp, xem chi tiết, kiểm tra thông tin rồi mới thực hiện. Bạn nên sao lưu dữ liệu quan trọng và chỉ sử dụng phần mềm mà bạn có quyền.",
            "Cảm ơn bạn đã xem phần giới thiệu. Tiếp theo, hãy đọc kỹ Thỏa thuận dịch vụ và quyền riêng tư. Chỉ nhấn Đồng ý và tiếp tục nếu bạn chấp thuận các điều khoản."
        ]
        for (index, line) in lines.enumerated() {
            let utterance = AVSpeechUtterance(string: line)
            utterance.voice = AVSpeechSynthesisVoice(language: "vi-VN") ?? AVSpeechSynthesisVoice(language: "en-US")
            utterance.rate = 0.47
            utterance.pitchMultiplier = 1.04
            utterance.postUtteranceDelay = index == lines.count - 1 ? 0.4 : 0.7
            speech.speak(utterance)
        }
    }
    private func startMusic() {
        guard introMusic == nil else { return }
        let player = IntroMusicPlayer()
        player.start()
        introMusic = player
    }

    private func stopMusic() {
        introMusic?.stop()
        introMusic = nil
    }

    private func speak(_ text: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "vi-VN")
        utterance.rate = 0.48
        utterance.pitchMultiplier = 1.02
        speech.speak(utterance)
    }
}

private struct IntroMascot: View {
    let isAnimating: Bool

    var body: some View {
        ZStack {
            Circle().fill(Color.cyan.opacity(0.10)).frame(width: 178, height: 178)
            RoundedRectangle(cornerRadius: 42, style: .continuous)
                .fill(LinearGradient(colors: [Color.cyan, Color.blue, Color.purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 126, height: 116)
                .overlay(RoundedRectangle(cornerRadius: 42, style: .continuous).stroke(Color.white.opacity(0.7), lineWidth: 2))
                .overlay(VStack(spacing: 15) {
                    HStack(spacing: 24) {
                        Capsule().fill(Color.white).frame(width: 13, height: 20)
                        Capsule().fill(Color.white).frame(width: 13, height: 20)
                    }
                    Capsule().fill(Color.white.opacity(0.85)).frame(width: 34, height: 5)
                })
                .offset(y: 10)
            Capsule().fill(Color.cyan).frame(width: 5, height: 22).offset(y: -65)
            Circle().fill(Color.white).frame(width: 13, height: 13).offset(y: -78)
            Capsule().fill(Color.cyan.opacity(0.9)).frame(width: 22, height: 42).rotationEffect(.degrees(-18)).offset(x: -76, y: 20)
            Capsule().fill(Color.cyan.opacity(0.9)).frame(width: 22, height: 42).rotationEffect(.degrees(18)).offset(x: 76, y: 20)
            Capsule().fill(Color.blue).frame(width: 62, height: 16).offset(y: 78)
        }
        .rotationEffect(.degrees(isAnimating ? 2 : -2))
    }
}
