import SwiftUI
import AVFoundation

private enum IntroLanguage: String, CaseIterable, Identifiable {
    case vietnamese = "Tiếng Việt"
    case english = "English"
    var id: String { rawValue }
    var speechCode: String { self == .vietnamese ? "vi-VN" : "en-US" }
}

private enum IntroStage {
    case splash, language, playing
}

struct IntroExperienceGate<Content: View>: View {
    @AppStorage("hasCompletedIntroExperience") private var hasCompletedIntro = false
    @State private var stage: IntroStage = .splash
    @State private var language: IntroLanguage = .vietnamese
    @State private var durationMinutes = 2
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        Group {
            if hasCompletedIntro {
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
                        hasCompletedIntro = true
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
                    Text("Video dài tối thiểu 2 phút, có thể chọn đến 1 giờ. Bạn luôn có thể bỏ qua ngay khi muốn.")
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

    private var scenes: [(String, String, String)] {
        if language == .vietnamese {
            return [
                ("Tất cả trong một", "Một không gian tập trung cho thư viện và công cụ của bạn.", "square.stack.3d.up.fill"),
                ("Quản lý tệp", "Sắp xếp IPA, TIPA, ZIP và TAR trong thư viện.", "doc.zipper"),
                ("Thư viện đa phương tiện", "Quản lý ảnh, video và âm thanh do bạn thêm vào.", "play.rectangle.on.rectangle"),
                ("Cloud và kết nối", "Truy cập các tính năng kết nối được cấu hình trong ứng dụng.", "cloud.fill"),
                ("Không gian cá nhân", "Khám phá các khu vực và công cụ trong giao diện Troll Store VIP.", "sparkles"),
                ("Bắt đầu trải nghiệm", "Bạn có thể bỏ qua video bất cứ lúc nào để vào ứng dụng.", "bolt.fill")
            ]
        }
        return [
            ("Everything in one place", "A focused home for your library and app tools.", "square.stack.3d.up.fill"),
            ("File management", "Organize IPA, TIPA, ZIP and TAR files in your library.", "doc.zipper"),
            ("Media library", "Manage photos, videos and audio that you add.", "play.rectangle.on.rectangle"),
            ("Cloud and connectivity", "Explore connection features configured in the app.", "cloud.fill"),
            ("Your workspace", "Discover the areas and tools inside Troll Store VIP.", "sparkles"),
            ("Ready to explore", "You can skip the introduction at any time and enter the app.", "bolt.fill")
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
                }
                Spacer()
                ZStack {
                    Circle().stroke(.cyan.opacity(0.15), lineWidth: 2).frame(width: 250, height: 250)
                    Circle().trim(from: 0, to: progress).stroke(AngularGradient(colors: [.cyan, .purple, .blue, .cyan], center: .center), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .frame(width: 250, height: 250)
                        .rotationEffect(.degrees(-90))
                    Circle().fill(.cyan.opacity(0.08)).frame(width: 205, height: 205)
                    Image(systemName: scenes[sceneIndex].2)
                        .font(.system(size: 78, weight: .bold))
                        .foregroundStyle(.cyan)
                        .shadow(color: .cyan.opacity(0.9), radius: 24)
                        .symbolEffect(.pulse, options: .repeating)
                        .contentTransition(.symbolEffect(.replace))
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
