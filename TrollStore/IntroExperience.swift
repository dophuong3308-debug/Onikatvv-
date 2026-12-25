import SwiftUI
import AVFoundation

private enum IntroLanguage: String, CaseIterable, Identifiable {
    case vietnamese = "Tiếng Việt"
    case english = "English"
    var id: String { rawValue }
    var speechCode: String { self == .vietnamese ? "vi-VN" : "en-US" }
}

private enum IntroStage {
    case splash, language, playing, agreement, declined
}

struct IntroExperienceGate<Content: View>: View {
    @AppStorage("acceptedServiceAgreementVersion") private var acceptedAgreementVersion = ""
    private let currentAgreementVersion = "2026-12-25.1"
    @State private var stage: IntroStage = .splash
    @State private var language: IntroLanguage = .vietnamese
    @State private var durationMinutes = 2
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        Group {
            if acceptedAgreementVersion == currentAgreementVersion {
                content
            } else {
                switch stage {
                case .splash:
                    IntroSplashView()
                        .task {
                            try? await Task.sleep(for: .seconds(1.5))
                            guard !Task.isCancelled else { return }
                            withAnimation(.easeInOut(duration: 0.35)) { stage = .language }
                        }
                case .language:
                    IntroLanguageView(language: $language, durationMinutes: $durationMinutes) {
                        withAnimation(.easeInOut(duration: 0.35)) { stage = .playing }
                    }
                case .playing:
                    AnimatedIntroPlayer(language: language, durationMinutes: durationMinutes) {
                        withAnimation(.easeInOut(duration: 0.4)) { stage = .agreement }
                    }
                case .agreement:
                    IntroAgreementView(language: language, onAccept: {
                        acceptedAgreementVersion = currentAgreementVersion
                    }, onDecline: {
                        withAnimation(.easeInOut(duration: 0.3)) { stage = .declined }
                    })
                case .declined:
                    IntroDeclinedView {
                        withAnimation(.easeInOut(duration: 0.3)) { stage = .agreement }
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct IntroSplashView: View {
    @State private var pulse = false
    var body: some View {
        ZStack {
            IntroBackdrop()
            VStack(spacing: 14) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 58, weight: .black))
                    .foregroundStyle(.yellow)
                    .shadow(color: .cyan, radius: pulse ? 28 : 8)
                    .scaleEffect(pulse ? 1.08 : 0.92)
                Text("TROLL STORE VIP")
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Text("Copyright © 2026 Troll Store VIP. All rights reserved.")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
                    .multilineTextAlignment(.center)
            }
            .padding(24)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

private struct IntroLanguageView: View {
    @Binding var language: IntroLanguage
    @Binding var durationMinutes: Int
    let onStart: () -> Void

    var body: some View {
        ZStack {
            IntroBackdrop()
            VStack(spacing: 22) {
                Image(systemName: "play.rectangle.fill")
                    .font(.system(size: 54, weight: .bold))
                    .foregroundStyle(.cyan)
                    .shadow(color: .cyan.opacity(0.8), radius: 20)
                Text("Khám phá Troll Store VIP")
                    .font(.system(size: 27, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text("Chọn ngôn ngữ và thời lượng video giới thiệu.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
                    .multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: 10) {
                    Label("Ngôn ngữ / Language", systemImage: "globe")
                        .font(.headline)
                        .foregroundStyle(.cyan)
                    Picker("Language", selection: $language) {
                        ForEach(IntroLanguage.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    Label("Thời lượng video", systemImage: "clock")
                        .font(.headline)
                        .foregroundStyle(.cyan)
                        .padding(.top, 8)
                    Picker("Duration", selection: $durationMinutes) {
                        ForEach([2, 5, 10, 15, 30, 45, 60], id: \.self) { value in
                            Text(value == 60 ? "1 giờ" : "\(value) phút").tag(value)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(.white)
                    Text("Phim giới thiệu mặc định 2 phút. Bạn có thể chọn từ 2 phút đến 1 giờ và nhấn Bỏ qua bất cứ lúc nào. Khi phim kết thúc hoặc bạn nhấn Bỏ qua, ứng dụng sẽ chuyển thẳng đến Thỏa thuận dịch vụ.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.62))
                }
                .padding(16)
                .frame(maxWidth: 430, alignment: .leading)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
                Button(action: onStart) {
                    Label("Bắt đầu giới thiệu", systemImage: "play.fill")
                        .font(.headline.bold())
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(LinearGradient(colors: [.cyan, .blue], startPoint: .leading, endPoint: .trailing), in: Capsule())
                }
                .frame(maxWidth: 430)
            }
            .padding(24)
        }
    }
}

private struct IntroMascot: View {
    let sceneSymbol: String
    @State private var bob = false
    @State private var waving = false
    @State private var blink = false

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [.cyan.opacity(0.22), .clear], center: .center, startRadius: 24, endRadius: 105))
                .frame(width: 210, height: 210)
            VStack(spacing: 0) {
                Capsule().fill(Color.cyan).frame(width: 7, height: 18)
                    .overlay(alignment: .top) {
                        Circle().fill(Color.yellow).frame(width: 13, height: 13).offset(y: -6)
                    }
                ZStack {
                    RoundedRectangle(cornerRadius: 34, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.25, green: 0.92, blue: 1), Color(red: 0.08, green: 0.38, blue: 0.82)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 126, height: 108)
                        .overlay(RoundedRectangle(cornerRadius: 34).stroke(.white.opacity(0.85), lineWidth: 2))
                        .shadow(color: .cyan.opacity(0.55), radius: 18, y: 7)
                    VStack(spacing: 12) {
                        HStack(spacing: 23) {
                            Capsule().fill(.white).frame(width: 13, height: blink ? 3 : 17)
                            Capsule().fill(.white).frame(width: 13, height: blink ? 3 : 17)
                        }
                        Capsule().fill(Color.black.opacity(0.68)).frame(width: 34, height: 7)
                    }
                    Image(systemName: "crown.fill")
                        .font(.system(size: 19, weight: .black))
                        .foregroundStyle(.yellow)
                        .offset(y: -62)
                }
                HStack(spacing: 64) {
                    Capsule().fill(.cyan).frame(width: 13, height: 34).rotationEffect(.degrees(-18))
                    Capsule().fill(.cyan).frame(width: 13, height: 34).rotationEffect(.degrees(waving ? -55 : 18))
                }
                .offset(y: -12)
                HStack(spacing: 35) {
                    Capsule().fill(.white.opacity(0.9)).frame(width: 17, height: 27)
                    Capsule().fill(.white.opacity(0.9)).frame(width: 17, height: 27)
                }
                .offset(y: -12)
            }
            .offset(y: bob ? -7 : 5)
            .rotationEffect(.degrees(waving ? 2 : -2))
            Image(systemName: sceneSymbol)
                .font(.system(size: 22, weight: .black))
                .foregroundStyle(.white)
                .padding(12)
                .background(.purple.gradient, in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 1))
                .shadow(color: .purple.opacity(0.7), radius: 12)
                .offset(x: 78, y: -70)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { bob = true }
            withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) { waving = true }
            withAnimation(.easeInOut(duration: 0.12).repeatForever(autoreverses: true).delay(2.2)) { blink = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Troll Store VIP animated mascot")
    }
}

private struct AnimatedIntroPlayer: View {
    let language: IntroLanguage
    let durationMinutes: Int
    let onFinish: () -> Void

    @State private var elapsedSeconds = 0
    @State private var sceneIndex = 0
    @State private var isAnimating = false
    @State private var soundtrack: IntroSoundtrack?
    @State private var speech = AVSpeechSynthesizer()

    private var totalSeconds: Int { durationMinutes * 60 }
    private var progress: Double { min(Double(elapsedSeconds) / Double(totalSeconds), 1) }

    private var canSkip: Bool { true }

    private var scenes: [(String, String, String)] {
        if language == .vietnamese {
            return [
                ("Mê cung bí ẩn", "Nhân vật hoạt hình 3D bước vào mê cung đầu tiên và tìm đường qua những lối rẽ phát sáng.", "point.topleft.down.to.point.bottomright.curvepath"),
                ("Cánh cửa Disco", "Một cánh cửa kỳ ảo mở ra sân khấu Disco rực sáng, nơi nhân vật hòa mình vào âm nhạc.", "music.note"),
                ("Khu rừng lạ", "Rời sân khấu, nhân vật đi sâu vào khu rừng huyền ảo và tìm lối thoát.", "tree.fill"),
                ("Mê cung thứ hai", "Nhân vật khám phá mê cung trong rừng và lần theo ánh sáng dẫn đến lối ra.", "signpost.right.fill"),
                ("Cánh cửa cuối cùng", "Cánh cửa cuối mở ra, đưa nhân vật rời khỏi khu rừng.", "door.left.hand.open"),
                ("Du hành vũ trụ", "Máy quay theo nhân vật bay qua các vì sao, tinh vân và những hành tinh xa xôi.", "sparkles"),
                ("Troll Store VIP", "Trong không gian vũ trụ, nhân vật giới thiệu thư viện, quản lý tệp và các khu vực của ứng dụng.", "square.stack.3d.up.fill"),
                ("Tên ứng dụng xuất hiện", "Logo TROLL STORE VIP bừng sáng trong hiệu ứng kết thúc, trước khi chuyển sang thỏa thuận dịch vụ.", "crown.fill")
            ]
        }
        return [
            ("The first maze", "The animated character enters a glowing maze and searches for the way through.", "point.topleft.down.to.point.bottomright.curvepath"),
            ("The Disco door", "A mysterious door opens onto a bright disco stage filled with music.", "music.note"),
            ("The forest", "After the dance, the character wanders into an enchanted forest.", "tree.fill"),
            ("The second maze", "A new maze appears among the trees, leading toward a final exit.", "signpost.right.fill"),
            ("The final door", "The character opens the last door and leaves the forest behind.", "door.left.hand.open"),
            ("Journey through space", "The camera follows the character past stars, nebulae and distant planets.", "sparkles"),
            ("Troll Store VIP", "In space, the character introduces the app library, file tools and main areas.", "square.stack.3d.up.fill"),
            ("App name reveal", "The TROLL STORE VIP logo shines into view before the service agreement.", "crown.fill")
        ]
    }

    var body: some View {
        ZStack {
            IntroBackdrop()
            VStack(spacing: 20) {
                HStack {
                    Text("TROLL STORE VIP")
                        .font(.caption.bold())
                        .tracking(2)
                        .foregroundStyle(.cyan)
                    Spacer()
                    Button(action: finish) {
                        HStack(spacing: 6) {
                            Text(language == .vietnamese ? "Bỏ qua" : "Skip")
                            Image(systemName: "forward.end.fill")
                        }
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 9)
                        .background(.white.opacity(0.16), in: Capsule())
                        .overlay(Capsule().stroke(.white.opacity(0.35), lineWidth: 1))
                    }
                    .accessibilityHint(language == .vietnamese ? "Bỏ qua phim và chuyển đến thỏa thuận dịch vụ" : "Skip the film and continue to the service agreement")
                }
                Spacer()
                ZStack {
                    Circle().stroke(.cyan.opacity(0.15), lineWidth: 2).frame(width: 250, height: 250)
                    Circle().trim(from: 0, to: progress).stroke(AngularGradient(colors: [.cyan, .purple, .blue, .cyan], center: .center), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .frame(width: 250, height: 250)
                        .rotationEffect(.degrees(-90))
                    Circle().fill(.cyan.opacity(0.08)).frame(width: 205, height: 205)
                    IntroMascot(sceneSymbol: scenes[sceneIndex].2)
                        .frame(width: 210, height: 210)
                        .id(sceneIndex)
                        .transition(.scale.combined(with: .opacity))
                }
                VStack(spacing: 12) {
                    Text(scenes[sceneIndex].0)
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    Text(scenes[sceneIndex].1)
                        .font(.body)
                        .foregroundStyle(.white.opacity(0.76))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 340)
                        .id(sceneIndex)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    HStack(spacing: 7) {
                        ForEach(0..<scenes.count, id: \.self) { index in
                            Capsule().fill(index == sceneIndex ? Color.cyan : Color.white.opacity(0.22))
                                .frame(width: index == sceneIndex ? 24 : 7, height: 7)
                        }
                    }
                    .padding(.top, 8)
                }
                Spacer()
                VStack(spacing: 8) {
                    ProgressView(value: progress).tint(.cyan)
                    HStack {
                        Text(timeString(elapsedSeconds))
                        Spacer()
                        Text("\(durationMinutes) min")
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.68))
                }
            }
            .padding(22)
        }
        .onAppear(perform: start)
        .onDisappear(perform: stop)
        .task {
            while elapsedSeconds < totalSeconds {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                elapsedSeconds += 1
                if elapsedSeconds % 15 == 0 {
                    withAnimation(.easeInOut(duration: 0.45)) { sceneIndex = (sceneIndex + 1) % scenes.count }
                    speakCurrentScene()
                }
            }
            finish()
        }
    }

    private func start() {
        isAnimating = true
        soundtrack = IntroSoundtrack()
        soundtrack?.start()
        speakCurrentScene()
    }

    private func speakCurrentScene() {
        guard sceneIndex < scenes.count else { return }
        speech.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: scenes[sceneIndex].0 + ". " + scenes[sceneIndex].1)
        utterance.voice = AVSpeechSynthesisVoice(language: language.speechCode)
        utterance.rate = 0.49
        speech.speak(utterance)
    }

    private func stop() {
        isAnimating = false
        speech.stopSpeaking(at: .immediate)
        soundtrack?.stop()
        soundtrack = nil
    }

    private func finish() {
        stop()
        onFinish()
    }

    private func timeString(_ seconds: Int) -> String {
        String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}


private struct IntroDeclinedView: View {
    let onReturn: () -> Void

    var body: some View {
        ZStack {
            IntroBackdrop()
            VStack(spacing: 18) {
                Image(systemName: "hand.raised.slash.fill")
                    .font(.system(size: 52, weight: .bold))
                    .foregroundStyle(.orange)
                Text("Bạn đã từ chối thỏa thuận")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                Text("Bạn chưa thể vào Troll Store VIP. Hãy đóng ứng dụng nếu không muốn tiếp tục, hoặc quay lại thỏa thuận để xem và lựa chọn lại.")
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.78))
                Button(action: onReturn) {
                    Text("Quay lại thỏa thuận")
                        .font(.headline.bold())
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Color.cyan, in: Capsule())
                }
            }
            .padding(28)
            .frame(maxWidth: 440)
        }
    }
}

private struct IntroAgreementView: View {
    let language: IntroLanguage
    let onAccept: () -> Void
    let onDecline: () -> Void
    @State private var confirmed = false

    private var isVietnamese: Bool { language == .vietnamese }

    var body: some View {
        ZStack {
            IntroBackdrop()
            VStack(spacing: 16) {
                Image(systemName: "doc.text.fill")
                    .font(.system(size: 38, weight: .bold))
                    .foregroundStyle(.cyan)
                Text(isVietnamese ? "Thỏa thuận dịch vụ và quyền riêng tư Troll Store VIP" : "Troll Store VIP Service and Privacy Agreement")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        agreementSection(isVietnamese ? "1. Giới thiệu và phạm vi dịch vụ" : "1. Introduction and service scope",
                            isVietnamese ? "Xin chào! Chào mừng bạn đến với Troll Store VIP. Ứng dụng cung cấp các khu vực quản lý thư viện, tệp IPA/TIPA/ZIP/TAR, nội dung ảnh, video, âm thanh và các tiện ích được hiển thị trong phiên bản hiện tại. Một số chức năng có thể phụ thuộc phiên bản iOS, thiết bị, quyền truy cập hoặc dịch vụ bên thứ ba; giao diện xuất hiện không đồng nghĩa mọi dịch vụ máy chủ đã sẵn sàng." : "Hello! Welcome to Troll Store VIP. The app provides library management, IPA/TIPA/ZIP/TAR files, photos, videos, audio and utilities shown in the current version. Some features may depend on the iOS version, device, permissions or third-party services; a visible interface does not mean every server-side service is available.")
                        agreementSection(isVietnamese ? "2. Quy tắc sử dụng" : "2. Rules of use",
                            isVietnamese ? "Bạn chịu trách nhiệm bảo đảm mình có quyền đối với tệp, ứng dụng và nội dung được nhập, lưu, chia sẻ hoặc xử lý. Không sử dụng Troll Store VIP để phát tán mã độc, xâm phạm quyền riêng tư, vi phạm pháp luật hoặc quyền sở hữu trí tuệ. Việc ký, cài đặt hay chia sẻ gói IPA là thao tác do người dùng chủ động thực hiện và phải tuân thủ quy định áp dụng." : "You are responsible for having the rights to files, apps and content you import, store, share or process. Do not use Troll Store VIP to distribute malware, violate privacy, break the law or infringe intellectual property. Signing, installing or sharing IPA packages is user-initiated and must comply with applicable rules.")
                        agreementSection(isVietnamese ? "3. Dữ liệu và quyền riêng tư" : "3. Data and privacy",
                            isVietnamese ? "Tệp và nội dung bạn chọn thêm vào thư viện có thể được lưu trên thiết bị hoặc tại dịch vụ lưu trữ bên ngoài nếu bạn chủ động sử dụng chức năng đó. Việc đăng nhập, tải lên, sao lưu hoặc chia sẻ qua dịch vụ bên thứ ba có thể khiến dữ liệu được xử lý theo chính sách của nhà cung cấp đó. Không nhập mật khẩu, mã xác thực hoặc thông tin nhạy cảm vào nơi không được ứng dụng yêu cầu rõ ràng. Chính sách này không khẳng định ứng dụng có máy chủ đám mây hay dung lượng lưu trữ trực tuyến nếu tính năng đó chưa được triển khai." : "Files and content you add to the library may be stored on your device or with an external storage provider if you choose to use that feature. Signing in, uploading, backing up or sharing through a third party may subject data to that provider's policies. Do not enter passwords, verification codes or sensitive information where the app does not explicitly request them. This notice does not claim that a cloud server or online storage quota exists when that feature has not been implemented.")
                        agreementSection(isVietnamese ? "4. Khả năng hoạt động và trách nhiệm" : "4. Availability and responsibility",
                            isVietnamese ? "Ứng dụng được cung cấp theo trạng thái của phiên bản hiện tại. Nhà phát triển không bảo đảm mọi tệp, thiết bị, phiên bản iOS hoặc dịch vụ bên ngoài đều tương thích, hoạt động liên tục hay không phát sinh lỗi. Bạn nên giữ bản sao lưu của dữ liệu quan trọng và kiểm tra nguồn gốc tệp trước khi sử dụng." : "The app is provided according to the current version's capabilities. The developer does not guarantee that every file, device, iOS version or external service will be compatible, continuously available or error-free. Keep backups of important data and check file sources before use.")
                        agreementSection(isVietnamese ? "5. Sở hữu trí tuệ và nội dung" : "5. Intellectual property and content",
                            isVietnamese ? "Tên Troll Store VIP, biểu tượng, giao diện và mã nguồn thuộc quyền của chủ sở hữu tương ứng. Tên thương hiệu, phần mềm và nội dung của bên thứ ba vẫn thuộc chủ sở hữu của chúng. Bạn chỉ được tải lên, lưu trữ hoặc chia sẻ nội dung mà bạn có quyền sử dụng." : "The Troll Store VIP name, icons, interface and source code remain the property of their respective owners. Third-party names, software and content remain the property of their owners. Upload, store or share only content you are authorized to use.")
                        agreementSection(isVietnamese ? "6. Dịch vụ bên thứ ba và cập nhật" : "6. Third-party services and updates",
                            isVietnamese ? "Các trang web, dịch vụ đăng nhập, lưu trữ hoặc chia sẻ được tích hợp có thể có điều khoản và chính sách riêng. Troll Store VIP có thể cập nhật tính năng hoặc nội dung thỏa thuận khi ứng dụng thay đổi; phiên bản mới sẽ hiển thị nội dung cập nhật để bạn xem lại." : "Integrated websites, sign-in, storage or sharing providers may have their own terms and policies. Troll Store VIP may update features or these terms as the app changes; updated text will be presented for review.")
                        agreementSection(isVietnamese ? "7. Quyền đối với nội dung do người dùng cung cấp" : "7. User-provided content",
                            isVietnamese ? "Bạn giữ trách nhiệm đối với ảnh, video, âm thanh, tài liệu, ứng dụng và những dữ liệu do bạn lựa chọn nhập vào hoặc tạo ra bằng ứng dụng. Khi sử dụng chức năng xem trước, chuyển đổi, nén, giải nén, sao lưu hoặc chia sẻ, hãy kiểm tra kỹ tệp đích và người nhận. Ứng dụng không tự xác minh rằng bạn có giấy phép hoặc sự cho phép cần thiết đối với mọi nội dung." : "You remain responsible for photos, videos, audio, documents, apps and other data that you import or create with the app. When previewing, converting, compressing, extracting, backing up or sharing, verify the destination file and recipient. The app does not independently verify that you have all required licenses or permissions for every item.")
                        agreementSection(isVietnamese ? "8. Lưu trữ, sao lưu và xóa dữ liệu" : "8. Storage, backup and deletion",
                            isVietnamese ? "Dung lượng hiển thị trong giao diện có thể chỉ là thông tin mô phỏng hoặc giới hạn giao diện, không phải cam kết về dung lượng máy chủ trực tuyến. Dữ liệu lưu cục bộ có thể bị mất khi bạn xóa ứng dụng, đặt lại thiết bị hoặc gặp sự cố lưu trữ. Bạn nên tự sao lưu dữ liệu quan trọng và kiểm tra bản sao lưu trước khi xóa bản gốc. Việc xóa tệp trong thư viện có thể không xóa bản sao mà bạn đã xuất hoặc chia sẻ sang nơi khác." : "Storage figures shown in the interface may be simulated or represent interface limits, not a promise of online server capacity. Local data may be lost if you delete the app, reset the device or experience storage failure. Back up important data and verify backups before deleting originals. Deleting a library item may not delete copies previously exported or shared elsewhere.")
                        agreementSection(isVietnamese ? "9. An toàn tài khoản và thiết bị" : "9. Account and device security",
                            isVietnamese ? "Bạn có trách nhiệm bảo vệ thiết bị, mã khóa, thông tin đăng nhập và phương thức xác thực của mình. Chỉ cấp quyền truy cập cần thiết cho chức năng bạn muốn sử dụng. Không chia sẻ mã xác minh hoặc thông tin đăng nhập cho người khác. Nếu nghi ngờ tài khoản hoặc thiết bị bị truy cập trái phép, hãy sử dụng công cụ bảo mật của nhà cung cấp liên quan để bảo vệ tài khoản." : "You are responsible for protecting your device, passcode, sign-in details and authentication methods. Grant only the permissions needed for the feature you choose to use. Do not share verification codes or credentials. If you suspect unauthorized access to an account or device, use the relevant provider's security tools to protect it.")
                        agreementSection(isVietnamese ? "10. Thay đổi điều khoản và liên hệ" : "10. Changes to these terms and contact",
                            isVietnamese ? "Thỏa thuận có thể được cập nhật khi tính năng, yêu cầu kỹ thuật hoặc quy định áp dụng thay đổi. Khi phiên bản điều khoản thay đổi, ứng dụng sẽ yêu cầu bạn xem lại và xác nhận trước khi tiếp tục sử dụng. Nếu có câu hỏi về nội dung thỏa thuận, hãy liên hệ qua kênh hỗ trợ chính thức được công bố cùng bản phát hành ứng dụng. Không có địa chỉ hỗ trợ cụ thể nào được giả định trong văn bản này." : "These terms may be updated when features, technical requirements or applicable rules change. When the agreement version changes, the app will ask you to review and accept it before continuing. For questions, use the official support channel published with the app release. No specific support address is assumed in this document.")
                        Rectangle().fill(.white.opacity(0.22)).frame(height: 1).padding(.vertical, 8)
                        VStack(spacing: 5) {
                            Text("TROLL STORE VIP")
                                .font(.headline.weight(.black))
                                .tracking(2)
                                .foregroundStyle(.white)
                            Text("Copyright © 2026 Troll Store VIP. All rights reserved.")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.72))
                                .multilineTextAlignment(.center)
                            Text(isVietnamese ? "Mọi nhãn hiệu và nội dung của bên thứ ba thuộc về chủ sở hữu tương ứng." : "All third-party trademarks and content belong to their respective owners.")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.60))
                                .multilineTextAlignment(.center)
                            Text(isVietnamese ? "Phiên bản thỏa thuận: 2026-12-25.1" : "Agreement version: 2026-12-25.1")
                                .font(.caption2.monospaced())
                                .foregroundStyle(.cyan)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        Text(isVietnamese ? "Nếu bạn chưa đủ tuổi thành niên, hãy nhờ cha mẹ hoặc người giám hộ đọc và đồng ý cùng bạn trước khi tiếp tục." : "If you are under the age of majority, ask a parent or guardian to read and agree with you before continuing.")
                            .font(.footnote.bold())
                            .foregroundStyle(.yellow)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.yellow.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .padding(14)
                }
                .frame(maxWidth: 480)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
                Toggle(isVietnamese ? "Tôi đã đọc và hiểu nội dung trên." : "I have read and understood the terms above.", isOn: $confirmed)
                    .font(.footnote)
                    .tint(.cyan)
                    .foregroundStyle(.white)
                    .frame(maxWidth: 460)
                Button(action: onAccept) {
                    Text(isVietnamese ? "Đồng ý và tiếp tục" : "Agree and continue")
                        .font(.headline.bold())
                        .foregroundStyle(.black)
                        .frame(maxWidth: 460)
                        .padding(.vertical, 15)
                        .background(confirmed ? Color.cyan : Color.gray, in: Capsule())
                }
                .disabled(!confirmed)
                Button(action: onDecline) {
                    Text(isVietnamese ? "Từ chối và thoát" : "Decline and exit")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(maxWidth: 460)
                        .padding(.vertical, 11)
                }
            }
            .padding(20)
        }
    }

    private func agreementSection(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.headline).foregroundStyle(.cyan)
            Text(body).font(.subheadline).foregroundStyle(.white.opacity(0.78))
        }
    }
}

private final class IntroSoundtrack {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()

    func start() {
        guard !engine.isRunning else { return }
        let sampleRate = 44100.0
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sampleRate * 8)),
              let channels = buffer.floatChannelData else { return }
        buffer.frameLength = buffer.frameCapacity
        let chordRoots: [Double] = [110.0, 130.81, 146.83, 98.0]
        for frame in 0..<Int(buffer.frameLength) {
            let t = Double(frame) / sampleRate
            let beat = Int(t / 2.0) % chordRoots.count
            let root = chordRoots[beat]
            let pulse = 0.5 + 0.5 * sin(2 * Double.pi * 2.0 * t)
            let pad = sin(2 * Double.pi * root * t) * 0.10
                + sin(2 * Double.pi * root * 1.5 * t) * 0.055
                + sin(2 * Double.pi * root * 2.0 * t) * 0.035
            let bass = sin(2 * Double.pi * root * 0.5 * t) * 0.12 * pulse
            let sample = Float((pad + bass) * 0.55)
            channels[0][frame] = sample
            channels[1][frame] = sample
        }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            try engine.start()
            player.scheduleBuffer(buffer, at: nil, options: .loops)
            player.play()
        } catch {
            stop()
        }
    }

    func stop() {
        player.stop()
        engine.stop()
        engine.detach(player)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

private struct IntroBackdrop: View {
    var body: some View {
        ZStack {
            Color(red: 0.012, green: 0.018, blue: 0.055)
            RadialGradient(colors: [.blue.opacity(0.38), .clear], center: .topLeading, startRadius: 10, endRadius: 420)
            RadialGradient(colors: [.purple.opacity(0.30), .clear], center: .bottomTrailing, startRadius: 10, endRadius: 400)
        }
        .ignoresSafeArea()
    }
}