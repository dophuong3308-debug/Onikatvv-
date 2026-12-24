import SwiftUI
import AVKit
import AVFoundation
import AuthenticationServices
import CryptoKit
import Security
import UIKit
import WebKit

@MainActor
final class AudioPlaybackModel: ObservableObject {
    @Published private(set) var currentURL: URL?
    @Published private(set) var isPlaying = false
    private var player: AVPlayer?

    func toggle(_ url: URL) {
        if currentURL == url, let player {
            if isPlaying { player.pause(); isPlaying = false }
            else { player.play(); isPlaying = true }
            return
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch { }
        player?.pause()
        currentURL = url
        player = AVPlayer(url: url)
        player?.play()
        isPlaying = true
    }

    func stop() {
        player?.pause()
        player = nil
        currentURL = nil
        isPlaying = false
    }
}

@MainActor
final class VideoPlaybackModel: ObservableObject {
    @Published private(set) var currentTime: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var isPlaying = false
    @Published private(set) var isMuted = false
    @Published var volume: Double = 1.0 {
        didSet { player.volume = Float(min(max(volume, 0), 1)) }
    }
    @Published private(set) var sourceResolution = "Đang đọc…"
    @Published private(set) var sourceFrameRate = "Đang đọc…"
    @Published private(set) var hasAudioTrack = false
    @Published private(set) var isLoading = true
    @Published private(set) var playbackError: String?

    let player: AVPlayer
    private let url: URL
    private let asset: AVURLAsset
    private var timeObserver: Any?
    private var didPrepare = false

    init(url: URL) {
        self.url = url
        asset = AVURLAsset(
            url: url,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]
        )
        player = AVPlayer()
        player.isMuted = false
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            let seconds = CMTimeGetSeconds(time)
            Task { @MainActor [weak self] in
                guard let self else { return }
                if seconds.isFinite && seconds >= 0 {
                    self.currentTime = seconds
                }
                let total = CMTimeGetSeconds(self.player.currentItem?.duration ?? .invalid)
                if total.isFinite && total > 0 {
                    self.duration = total
                }
                self.isPlaying = self.player.timeControlStatus == .playing
            }
        }
    }

    func prepareAndPlay() async {
        guard !didPrepare else {
            player.play()
            return
        }
        isLoading = true
        playbackError = nil
        defer { isLoading = false }

        guard url.isFileURL, FileManager.default.fileExists(atPath: url.path) else {
            playbackError = "Không tìm thấy tệp video trong Thư viện. Có thể tệp đã bị di chuyển hoặc xóa."
            return
        }

        do {
            let playable = try await asset.load(.isPlayable)
            guard playable else {
                playbackError = "Định dạng hoặc codec của video này không được iPhone hỗ trợ."
                return
            }
            let tracks = try await asset.load(.tracks)
            guard let videoTrack = tracks.first(where: { $0.mediaType == .video }) else {
                playbackError = "Tệp đã chọn không chứa luồng hình ảnh video hợp lệ."
                return
            }
            hasAudioTrack = tracks.contains(where: { $0.mediaType == .audio })
            let naturalSize = try await videoTrack.load(.naturalSize)
            let width = Int(abs(naturalSize.width).rounded())
            let height = Int(abs(naturalSize.height).rounded())
            sourceResolution = width > 0 && height > 0 ? "\(width) × \(height)" : "Không xác định"
            let nominalFPS = try await videoTrack.load(.nominalFrameRate)
            sourceFrameRate = nominalFPS > 0 ? String(format: "%.2f FPS", nominalFPS) : "Không xác định"

            let item = AVPlayerItem(asset: asset)
            player.replaceCurrentItem(with: item)
            player.volume = Float(volume)
            do {
                try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, options: [])
                try AVAudioSession.sharedInstance().setActive(true)
            } catch {
                // Continue video playback; iOS may still provide audio using the current session.
            }
            didPrepare = true
            playbackError = nil
            player.play()
            isPlaying = true
        } catch {
            playbackError = "Không thể đọc video: \(error.localizedDescription)"
        }
    }

    func togglePlayback() {
        if !didPrepare {
            Task { await prepareAndPlay() }
            return
        }
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            if duration > 0 && currentTime >= duration {
                seek(to: 0)
            }
            player.play()
            isPlaying = true
        }
    }

    func seek(to seconds: Double) {
        guard didPrepare else { return }
        let upperBound = duration > 0 ? duration : max(seconds, 0)
        let target = min(max(seconds, 0), upperBound)
        player.seek(
            to: CMTime(seconds: target, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
        currentTime = target
    }

    func skip(by seconds: Double) {
        seek(to: currentTime + seconds)
    }

    func setVolume(_ value: Double) {
        volume = min(max(value, 0), 1)
        player.volume = Float(volume)
        isMuted = volume == 0
        player.isMuted = isMuted
    }

    func toggleMute() {
        if isMuted {
            isMuted = false
            if volume == 0 { volume = 0.7 }
        } else {
            isMuted = true
        }
        player.isMuted = isMuted
    }

    func stop() {
        player.pause()
        isPlaying = false
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
            self.timeObserver = nil
        }
    }
}

struct VideoPlaybackSheet: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @StateObject private var playback: VideoPlaybackModel

    init(url: URL) {
        self.url = url
        _playback = StateObject(wrappedValue: VideoPlaybackModel(url: url))
    }

    private var progress: Binding<Double> {
        Binding(
            get: { playback.currentTime },
            set: { playback.seek(to: $0) }
        )
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                ZStack {
                    VideoPlayer(player: playback.player)
                    if playback.isLoading {
                        ProgressView("Đang tải video…")
                            .padding(14)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                    } else if let error = playback.playbackError {
                        VStack(spacing: 10) {
                            Image(systemName: "video.slash")
                                .font(.system(size: 34))
                            Text(error)
                                .font(.footnote)
                                .multilineTextAlignment(.center)
                            Button("Thử phát lại") {
                                Task { await playback.prepareAndPlay() }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(18)
                        .foregroundStyle(.white)
                        .background(.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 14))
                        .padding()
                    }
                }
                .background(.black)
                .frame(maxHeight: .infinity)

                VStack(spacing: 12) {
                    Slider(value: progress, in: 0...max(playback.duration, 0.1))
                        .tint(.accentColor)
                        .disabled(playback.duration <= 0)

                    HStack {
                        Text(Self.timeString(playback.currentTime))
                        Spacer()
                        Text(Self.timeString(playback.duration))
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)

                    HStack(spacing: 34) {
                        Button { playback.skip(by: -10) } label: {
                            Image(systemName: "gobackward.10")
                                .font(.system(size: 27))
                        }
                        .accessibilityLabel("Tua lùi 10 giây")

                        Button { playback.togglePlayback() } label: {
                            Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 30, weight: .semibold))
                                .frame(width: 54, height: 54)
                                .background(.thinMaterial, in: Circle())
                        }
                        .accessibilityLabel(playback.isPlaying ? "Tạm dừng video" : "Phát video")

                        Button { playback.skip(by: 10) } label: {
                            Image(systemName: "goforward.10")
                                .font(.system(size: 27))
                        }
                        .accessibilityLabel("Tua tới 10 giây")

                        Button { playback.toggleMute() } label: {
                            Image(systemName: playback.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.system(size: 22))
                        }
                        .accessibilityLabel(playback.isMuted ? "Bật âm thanh" : "Tắt âm thanh")
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 4)

                    VStack(spacing: 8) {
                        HStack {
                            Image(systemName: playback.isMuted || playback.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .foregroundStyle(.secondary)
                            Slider(value: $playback.volume, in: 0...1)
                                .tint(.cyan)
                                .disabled(!playback.hasAudioTrack)
                            Text("\(Int(playback.volume * 100))%")
                                .font(.caption.monospacedDigit())
                                .frame(width: 42, alignment: .trailing)
                        }
                        .accessibilityElement(children: .contain)
                        HStack(spacing: 12) {
                            Label("Hình ảnh: \(playback.sourceResolution)", systemImage: "rectangle.expand.vertical")
                            Spacer(minLength: 4)
                            Label(playback.sourceFrameRate, systemImage: "film")
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        if !playback.hasAudioTrack && !playback.isLoading {
                            Text("Tệp này không có luồng âm thanh.")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                        }
                        Text("Độ phân giải và FPS hiển thị theo tệp gốc. Với video lưu cục bộ, trình phát không thể tự tạo tùy chọn chất lượng/FPS khác nếu tệp không có bản tương ứng.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 12)
            }
            .navigationTitle(url.lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Đóng") {
                        playback.stop()
                        dismiss()
                    }
                }
            }
            .task { await playback.prepareAndPlay() }
            .onDisappear { playback.stop() }
        }
    }

    private static func timeString(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let remainingSeconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, remainingSeconds)
        }
        return String(format: "%d:%02d", minutes, remainingSeconds)
    }
}

struct AudioPlaybackSection: View {
    let files: [URL]
    @ObservedObject var playback: AudioPlaybackModel

    var body: some View {
        Section("Nhạc trong Thư viện") {
            if files.isEmpty {
                Text("Chưa có nhạc. Dùng nút thêm nhạc để nhập tệp âm thanh từ thiết bị.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                ForEach(files, id: \.absoluteString) { url in
                    HStack(spacing: 10) {
                        Image(systemName: "music.note")
                            .foregroundStyle(.pink)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(url.lastPathComponent).lineLimit(1)
                            Text(playback.currentURL == url ? (playback.isPlaying ? "Đang phát" : "Đã tạm dừng") : "Tệp âm thanh")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            playback.toggle(url)
                        } label: {
                            Image(systemName: playback.currentURL == url && playback.isPlaying ? "pause.fill" : "play.fill")
                                .frame(width: 36, height: 36)
                        }
                        .buttonStyle(.bordered)
                        ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
                    }
                }
                Button(role: .destructive) { playback.stop() } label: {
                    Label("Dừng phát nhạc", systemImage: "stop.fill")
                }
                .disabled(playback.currentURL == nil)
            }
        }
    }
}

private enum YouTubeOAuthConfig {
    // Replace this placeholder with an iOS OAuth client ID from Google Cloud.
    static let clientID = "REPLACE_WITH_GOOGLE_IOS_CLIENT_ID.apps.googleusercontent.com"
    static var callbackScheme: String {
        let prefix = clientID.replacingOccurrences(of: ".apps.googleusercontent.com", with: "")
        return "com.googleusercontent.apps.\(prefix)"
    }
    static var redirectURI: String { "\(callbackScheme):/oauth2redirect" }
    static var isConfigured: Bool { !clientID.hasPrefix("REPLACE_WITH_") && clientID.hasSuffix(".apps.googleusercontent.com") }
}

@MainActor
final class YouTubeAnalyticsModel: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    @Published private(set) var channelName: String?
    @Published private(set) var estimatedRevenueUSD: Double?
    @Published private(set) var status = "Chưa kết nối YouTube."
    @Published private(set) var isBusy = false
    private var authSession: ASWebAuthenticationSession?

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first(where: \.isKeyWindow) ?? UIWindow(frame: .zero)
    }

    func connectAndLoad() async {
        await connectAndLoad(prompt: "select_account consent")
    }

    func connectAndLoad(prompt: String) async {
        guard YouTubeOAuthConfig.isConfigured else {
            status = "Chưa thể đăng nhập: cần cấu hình Google iOS OAuth Client ID và URL Scheme của ứng dụng."
            return
        }
        isBusy = true
        defer { isBusy = false }
        do {
            let refreshToken = try await authorizationCodeFlow(prompt: prompt)
            KeychainTokenStore.save(refreshToken, account: "youtube.refresh")
            try await loadAnalytics()
        } catch {
            status = "Không thể kết nối: \(error.localizedDescription)"
        }
    }

    func openGoogleAccountCreation() {
        guard let url = URL(string: "https://accounts.google.com/signup") else { return }
        UIApplication.shared.open(url)
        status = "Đã mở trang đăng ký chính thức của Google. Sau khi tạo tài khoản, quay lại đây và chọn đăng nhập Google."
    }

    func refresh() async {
        isBusy = true
        defer { isBusy = false }
        do { try await loadAnalytics() }
        catch { status = "Không thể tải số liệu: \(error.localizedDescription)" }
    }

    func disconnect() {
        KeychainTokenStore.delete(account: "youtube.refresh")
        channelName = nil
        estimatedRevenueUSD = nil
        status = "Đã ngắt kết nối YouTube."
    }

    private func authorizationCodeFlow(prompt: String) async throws -> String {
        let verifier = Self.randomVerifier()
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URLEncodedString()
        let state = UUID().uuidString
        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: YouTubeOAuthConfig.clientID),
            URLQueryItem(name: "redirect_uri", value: YouTubeOAuthConfig.redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "https://www.googleapis.com/auth/youtube.readonly https://www.googleapis.com/auth/yt-analytics.readonly https://www.googleapis.com/auth/yt-analytics-monetary.readonly"),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: prompt),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]
        guard let authURL = components.url else { throw YouTubeError.invalidURL }
        let callbackURL = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            let session = ASWebAuthenticationSession(url: authURL, callbackURLScheme: YouTubeOAuthConfig.callbackScheme) { url, error in
                if let error { continuation.resume(throwing: error); return }
                guard let url else { continuation.resume(throwing: YouTubeError.missingCallback); return }
                continuation.resume(returning: url)
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            authSession = session
            if !session.start() { continuation.resume(throwing: YouTubeError.cannotStartLogin) }
        }
        guard let callback = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
              callback.queryItems?.first(where: { $0.name == "state" })?.value == state,
              let code = callback.queryItems?.first(where: { $0.name == "code" })?.value else {
            throw YouTubeError.invalidCallback
        }
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.formBody([
            "client_id": YouTubeOAuthConfig.clientID,
            "code": code,
            "code_verifier": verifier,
            "redirect_uri": YouTubeOAuthConfig.redirectURI,
            "grant_type": "authorization_code"
        ])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw YouTubeError.tokenExchangeFailed
        }
        guard let payload = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = payload["refresh_token"] as? String else {
            throw YouTubeError.noRefreshToken
        }
        return token
    }

    private func loadAnalytics() async throws {
        guard let refreshToken = KeychainTokenStore.read(account: "youtube.refresh") else {
            status = "Hãy đăng nhập tài khoản Google có quyền quản lý kênh YouTube."
            return
        }
        let accessToken = try await refreshAccessToken(refreshToken)
        var channelRequest = URLRequest(url: URL(string: "https://www.googleapis.com/youtube/v3/channels?part=snippet&mine=true")!)
        channelRequest.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (channelData, channelResponse) = try await URLSession.shared.data(for: channelRequest)
        guard (channelResponse as? HTTPURLResponse).map({ (200...299).contains($0.statusCode) }) == true else { throw YouTubeError.apiRequestFailed }
        let channelJSON = try JSONSerialization.jsonObject(with: channelData) as? [String: Any]
        let items = channelJSON?["items"] as? [[String: Any]]
        channelName = (items?.first?["snippet"] as? [String: Any])?["title"] as? String

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let end = Date()
        let start = Calendar.current.date(byAdding: .day, value: -28, to: end) ?? end
        var query = URLComponents(string: "https://youtubeanalytics.googleapis.com/v2/reports")!
        query.queryItems = [
            URLQueryItem(name: "ids", value: "channel==MINE"),
            URLQueryItem(name: "startDate", value: formatter.string(from: start)),
            URLQueryItem(name: "endDate", value: formatter.string(from: end)),
            URLQueryItem(name: "metrics", value: "estimatedRevenue")
        ]
        var analyticsRequest = URLRequest(url: query.url!)
        analyticsRequest.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (analyticsData, analyticsResponse) = try await URLSession.shared.data(for: analyticsRequest)
        guard (analyticsResponse as? HTTPURLResponse).map({ (200...299).contains($0.statusCode) }) == true else { throw YouTubeError.apiRequestFailed }
        let analyticsJSON = try JSONSerialization.jsonObject(with: analyticsData) as? [String: Any]
        if let rows = analyticsJSON?["rows"] as? [[Any]], let first = rows.first, let value = first.first as? NSNumber {
            estimatedRevenueUSD = value.doubleValue
            status = "Doanh thu ước tính trong 28 ngày gần đây."
        } else {
            estimatedRevenueUSD = 0
            status = "Chưa có dữ liệu doanh thu cho khoảng thời gian này hoặc kênh chưa đủ quyền Analytics."
        }
    }

    private func refreshAccessToken(_ refreshToken: String) async throws -> String {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.formBody([
            "client_id": YouTubeOAuthConfig.clientID,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token"
        ])
        let (data, _) = try await URLSession.shared.data(for: request)
        let payload = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let token = payload?["access_token"] as? String else { throw YouTubeError.tokenRefreshFailed }
        return token
    }

    private static func formBody(_ values: [String: String]) -> Data {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        let encoded = values.map { key, value in
            let k = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
            let v = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(k)=\(v)"
        }.joined(separator: "&")
        return Data(encoded.utf8)
    }

    private static func randomVerifier() -> String {
        let bytes = (0..<32).map { _ in UInt8.random(in: 0...255) }
        return Data(bytes).base64URLEncodedString()
    }
}

private enum YouTubeError: LocalizedError {
    case invalidURL, missingCallback, cannotStartLogin, invalidCallback, noRefreshToken, tokenExchangeFailed, tokenRefreshFailed, apiRequestFailed
    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Địa chỉ đăng nhập không hợp lệ."
        case .missingCallback: return "Google không trả về kết quả đăng nhập."
        case .cannotStartLogin: return "Không thể mở cửa sổ đăng nhập."
        case .invalidCallback: return "Phản hồi OAuth không hợp lệ."
        case .noRefreshToken: return "Google không cấp refresh token. Hãy thử thu hồi quyền ứng dụng và đăng nhập lại."
        case .tokenExchangeFailed: return "Google từ chối đổi mã đăng nhập. Hãy kiểm tra OAuth Client ID, URL Scheme và quyền YouTube API."
        case .tokenRefreshFailed: return "Không thể làm mới phiên đăng nhập Google."
        case .apiRequestFailed: return "Google không cho phép truy cập số liệu. Hãy kiểm tra quyền YouTube Analytics và trạng thái kênh."
        }
    }
}

private enum KeychainTokenStore {
    static func save(_ value: String, account: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account]
        SecItemDelete(query as CFDictionary)
        var insert = query
        insert[kSecValueData as String] = data
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(insert as CFDictionary, nil)
    }

    static func read(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(account: String) {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account] as CFDictionary)
    }
}

private extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

struct YouTubeAnalyticsSection: View {
    @StateObject private var model = YouTubeAnalyticsModel()

    var body: some View {
        Section("YouTube • Doanh thu") {
            Label("Kết nối tài khoản Google", systemImage: "person.crop.circle.badge.checkmark")
                .font(.subheadline.weight(.semibold))
            if let channelName = model.channelName {
                Text("Kênh: \(channelName)")
                    .font(.footnote)
            }
            if let revenue = model.estimatedRevenueUSD {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Doanh thu ước tính · 28 ngày")
                        .font(.caption).foregroundStyle(.secondary)
                    Text(revenue, format: .currency(code: "USD"))
                        .font(.title2.bold()).foregroundStyle(.green)
                }
            }
            Text(model.status)
                .font(.caption).foregroundStyle(.secondary)

            if model.channelName == nil {
                Button {
                    Task { await model.connectAndLoad(prompt: "select_account consent") }
                } label: {
                    Label("Chọn tài khoản Google có sẵn", systemImage: "person.crop.circle")
                }
                .disabled(model.isBusy)

                Button {
                    Task { await model.connectAndLoad(prompt: "select_account consent") }
                } label: {
                    Label("Đăng nhập bằng email / tài khoản khác", systemImage: "envelope")
                }
                .disabled(model.isBusy)

                Button {
                    model.openGoogleAccountCreation()
                } label: {
                    Label("Đăng ký tài khoản Google mới", systemImage: "person.badge.plus")
                }
                .disabled(model.isBusy)

                Button {
                    Task { await model.connectAndLoad(prompt: "select_account consent") }
                } label: {
                    Label("Thêm tài khoản Google khác", systemImage: "person.crop.circle.badge.plus")
                }
                .disabled(model.isBusy)
            } else {
                Button("Làm mới số liệu") { Task { await model.refresh() } }
                    .disabled(model.isBusy)
                Button("Kết nối tài khoản Google khác") {
                    Task { await model.connectAndLoad(prompt: "select_account consent") }
                }
                .disabled(model.isBusy)
                Button("Ngắt kết nối", role: .destructive) { model.disconnect() }
            }

            if model.isBusy {
                ProgressView("Đang kết nối Google…")
            }
            Text("Mọi thao tác đăng nhập, mật khẩu và xác minh hai bước đều diễn ra trên trang chính thức của Google. Ứng dụng không thu thập mật khẩu. Google có thể hiển thị bộ chọn tài khoản hoặc yêu cầu nhập email, mật khẩu và xác minh tùy trạng thái phiên.")
                .font(.caption2).foregroundStyle(.secondary)
            Text("Cần cấu hình Google iOS OAuth Client ID và URL Scheme thật; bật YouTube Data API v3 cùng YouTube Analytics API. Chỉ tài khoản có quyền truy cập Analytics mới xem được số liệu.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .task { await model.refresh() }
    }
}

struct YouTubeWebViewSection: View {
    @State private var showingBrowser = false
    @State private var isMinimized = false

    var body: some View {
        Section("YouTube • Xem video") {
            Label("Mở YouTube ngay trong Troll Store VIP", systemImage: "play.rectangle.fill")
                .font(.subheadline.weight(.semibold))
            Text("Xem YouTube trong cửa sổ toàn màn hình. Có thể thu nhỏ để quay lại ứng dụng hoặc thoát hẳn phiên xem.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if isMinimized {
                HStack(spacing: 12) {
                    Image(systemName: "play.rectangle.fill")
                        .font(.title2)
                        .foregroundStyle(.red)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("YouTube đang thu nhỏ")
                            .font(.subheadline.weight(.semibold))
                        Text("Trang xem được giữ lại để mở tiếp.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Button {
                        showingBrowser = true
                        isMinimized = false
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.headline)
                    }
                    .accessibilityLabel("Phóng to YouTube")
                    Button(role: .destructive) {
                        YouTubeBrowserSession.shared.close()
                        isMinimized = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                    }
                    .accessibilityLabel("Thoát hẳn YouTube")
                }
                .padding(.vertical, 6)
            } else {
                Button {
                    YouTubeBrowserSession.shared.open()
                    showingBrowser = true
                } label: {
                    Label("Mở YouTube toàn màn hình", systemImage: "arrow.up.left.and.arrow.down.right")
                }
            }
        }
        .fullScreenCover(isPresented: $showingBrowser) {
            YouTubeWebViewSheet(
                onMinimize: {
                    isMinimized = true
                    showingBrowser = false
                },
                onExit: {
                    YouTubeBrowserSession.shared.close()
                    isMinimized = false
                    showingBrowser = false
                }
            )
        }
    }
}

private struct YouTubeWebViewSheet: View {
    let onMinimize: () -> Void
    let onExit: () -> Void
    @State private var searchText = ""
    @State private var isSearchExpanded = false
    @State private var showingQualitySettings = false
    @State private var showingWebEditor = false
    @AppStorage("youtube.ui.topBarVisible") private var topBarVisible = true
    @AppStorage("youtube.ui.bottomBarVisible") private var bottomBarVisible = true
    @AppStorage("youtube.ui.barOpacity") private var barOpacity = 0.88
    @AppStorage("youtube.ui.iconScale") private var iconScale = 1.0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    if isSearchExpanded {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                            TextField("Tìm kiếm YouTube", text: $searchText)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .submitLabel(.search)
                                .onSubmit { submitYouTubeSearch() }
                                .foregroundStyle(.white)
                            Button {
                                searchText = ""
                                isSearchExpanded = false
                            } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.8))
                            }
                            .accessibilityLabel("Đóng tìm kiếm")
                        }
                        .padding(.horizontal, 11)
                        .frame(height: 38)
                        .background(Color.white.opacity(0.13), in: Capsule())
                    } else {
                        HStack(spacing: 6) {
                            Image(systemName: "play.rectangle.fill")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(.red)
                            Text("YouTube").font(.headline.weight(.bold)).foregroundStyle(.white)
                            Text("21.50.4")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.72))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Color.white.opacity(0.12), in: Capsule())
                        }
                        Spacer(minLength: 0)
                        Button {
                            YouTubeBrowserSession.shared.openNotifications()
                        } label: {
                            Image(systemName: "bell")
                                .font(.system(size: 21, weight: .medium))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 38)
                        }
                        .accessibilityLabel("Thông báo YouTube")
                        Button {
                            YouTubeBrowserSession.shared.openComments()
                        } label: {
                            Image(systemName: "bubble.left")
                                .font(.system(size: 21, weight: .medium))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 38)
                        }
                        .accessibilityLabel("Mở bình luận video hoặc Shorts")
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { isSearchExpanded = true }
                        } label: {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 22, weight: .medium))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 38)
                        }
                        .accessibilityLabel("Tìm kiếm YouTube")
                        Button {
                            showingQualitySettings = true
                        } label: {
                            Image(systemName: "gearshape")
                                .font(.system(size: 21, weight: .medium))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 38)
                        }
                        .accessibilityLabel("Cài đặt chất lượng video")
                        Button {
                            showingWebEditor = true
                        } label: {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 38)
                        }
                        .accessibilityLabel("Chỉnh sửa Web ảo YouTube")
                    }
                    Button {
                        UIApplication.shared.open(URL(string: "https://m.youtube.com")!)
                    } label: {
                        Image(systemName: "safari").font(.system(size: 18)).foregroundStyle(.white)
                    }
                    .accessibilityLabel("Mở YouTube bằng Safari")
                    Button(action: onMinimize) {
                        Image(systemName: "minus.magnifyingglass").font(.system(size: 18)).foregroundStyle(.white)
                    }
                    .accessibilityLabel("Thu nhỏ YouTube")
                    Button(role: .destructive, action: onExit) {
                        Image(systemName: "xmark").font(.system(size: 18, weight: .semibold))
                    }
                    .accessibilityLabel("Thoát hẳn YouTube")
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 10)
                .background(Color.black)
                .opacity(topBarVisible ? 1 : 0)
                .frame(height: topBarVisible ? nil : 0)
                .scaleEffect(iconScale, anchor: .center)
                .clipped()

                YouTubeEmbeddedBrowser(session: .shared)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.black)

                HStack(spacing: 0) {
                    youtubeTab("house.fill", title: "Trang chủ", path: "/")
                    youtubeTab("play.rectangle.on.rectangle", title: "Shorts", path: "/shorts")
                    youtubeTab("play.square.stack", title: "Kênh đăng ký", path: "/feed/subscriptions")
                    youtubeTab("rectangle.stack", title: "Thư viện", path: "/feed/you")
                }
                .padding(.top, 9)
                .padding(.bottom, 8)
                .background(.ultraThinMaterial.opacity(barOpacity))
                .overlay(alignment: .top) {
                    Rectangle().fill(Color.white.opacity(0.12)).frame(height: 0.5)
                }
                .opacity(bottomBarVisible ? 1 : 0)
                .frame(height: bottomBarVisible ? nil : 0)
                .scaleEffect(iconScale, anchor: .center)
                .clipped()
            }
        }
        .sheet(isPresented: $showingQualitySettings) {
            YouTubeQualitySettingsSheet { quality in
                YouTubeBrowserSession.shared.applyQuality(quality)
            }
        }
        .sheet(isPresented: $showingWebEditor) {
            YouTubeWebEditorSheet { html, css, javascript in
                YouTubeBrowserSession.shared.applyCustomization(
                    html: html,
                    css: css,
                    javascript: javascript
                )
            }
        }
        // Keep the full-screen YouTube surface from competing with system
        // accessibility overlays or interpreting a drag as a swipe-to-dismiss.
        .interactiveDismissDisabled()
        .statusBarHidden(false)
    }

    private func youtubeTab(_ symbol: String, title: String, path: String) -> some View {
        Button {
            YouTubeBrowserSession.shared.navigate(to: path)
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .medium))
                Text(title)
                    .font(.system(size: 9, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private func submitYouTubeSearch() {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        YouTubeBrowserSession.shared.search(query)
        isSearchExpanded = false
    }
}

/// A retained browser session prevents SwiftUI view reconstruction or app
/// interruptions (for example, opening Control Center) from creating a new
/// WKWebView and reloading the current YouTube page.
@MainActor
private final class YouTubeBrowserSession: ObservableObject {
    static let shared = YouTubeBrowserSession()

    let webView: WKWebView

    private init() {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.allowsPictureInPictureMediaPlayback = true
        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        webView.load(URLRequest(url: URL(string: "https://m.youtube.com")!))
    }

    func open() {
        if webView.url == nil || webView.url?.absoluteString == "about:blank" {
            webView.load(URLRequest(url: URL(string: "https://m.youtube.com")!))
        }
    }

    func navigate(to path: String) {
        let normalizedPath = path.hasPrefix("/") ? path : "/\(path)"
        guard let url = URL(string: "https://m.youtube.com\(normalizedPath)") else { return }
        webView.load(URLRequest(url: url))
    }

    func openNotifications() {
        webView.load(URLRequest(url: URL(string: "https://m.youtube.com/feed/notifications")!))
    }

    /// Opens the comments panel on the currently displayed YouTube video or Short.
    /// YouTube's DOM differs by layout, so this uses best-effort selectors and
    /// leaves the user on the same video when the panel cannot be found.
    func openComments() {
        let script = """
        (function() {
          const selectors = [
            'button[aria-label*="comment" i]',
            'button[aria-label*="bình luận" i]',
            '[role="button"][aria-label*="comment" i]',
            'ytd-comments',
            '#comments'
          ];
          for (const selector of selectors) {
            const element = document.querySelector(selector);
            if (element) {
              if (typeof element.click === 'function') element.click();
              if (element.scrollIntoView) element.scrollIntoView({behavior: 'smooth', block: 'start'});
              return 'comments-open-requested';
            }
          }
          return 'comments-not-found';
        })();
        """
        webView.evaluateJavaScript(script, completionHandler: nil)
    }

    func search(_ query: String) {
        guard var components = URLComponents(string: "https://m.youtube.com/results") else { return }
        components.queryItems = [URLQueryItem(name: "search_query", value: query)]
        guard let url = components.url else { return }
        webView.load(URLRequest(url: url))
    }

    /// Best-effort selection through YouTube's own player quality menu.
    /// YouTube controls differ between mobile and desktop layouts, so the
    /// native in-player quality menu remains the fallback when unavailable.
    func applyQuality(_ quality: String) {
        let target: String
        switch quality {
        case "2160p": target = "2160p"
        case "1440p": target = "1440p"
        case "1080p": target = "1080p"
        case "720p": target = "720p"
        case "480p": target = "480p"
        case "360p": target = "360p"
        case "240p": target = "240p"
        case "144p": target = "144p"
        default: target = "Auto"
        }
        let script = """
        (function() {
          const player = document.querySelector('.html5-video-player');
          if (!player) return 'player-not-found';
          const settings = player.querySelector('.ytp-settings-button');
          if (!settings) return 'settings-not-found';
          settings.click();
          setTimeout(function() {
            const items = Array.from(player.querySelectorAll('.ytp-menuitem'));
            const qualityItem = items.find(function(item) {
              return /quality|chất lượng/i.test(item.innerText || item.getAttribute('aria-label') || '');
            });
            if (!qualityItem) return;
            qualityItem.click();
            setTimeout(function() {
              const options = Array.from(player.querySelectorAll('.ytp-menuitem'));
              const selected = options.find(function(item) {
                return (item.innerText || '').toLowerCase().includes('\(target.lowercased())');
              });
              if (selected) selected.click();
            }, 180);
          }, 180);
          return 'requested';
        })();
        """
        webView.evaluateJavaScript(script, completionHandler: nil)
    }


    /// Applies user-authored HTML/CSS/JavaScript to the current page without
    /// replacing or copying YouTube's proprietary application code.
    func applyCustomization(html: String, css: String, javascript: String) {
        func jsString(_ value: String) -> String {
            let data = (try? JSONSerialization.data(withJSONObject: [value], options: [.fragmentsAllowed])) ?? Data("[]".utf8)
            let array = String(data: data, encoding: .utf8) ?? "[\"\"]"
            return String(array.dropFirst().dropLast())
        }
        let htmlValue = jsString(html)
        let cssValue = jsString(css)
        let jsValue = jsString(javascript)
        let script = """
        (function() {
          const old = document.getElementById('tsv-user-web-content');
          if (old) old.remove();
          const styleID = 'tsv-user-web-style';
          let style = document.getElementById(styleID);
          if (!style) { style = document.createElement('style'); style.id = styleID; document.head.appendChild(style); }
          style.textContent = \(cssValue);
          const wrapper = document.createElement('div');
          wrapper.id = 'tsv-user-web-content';
          wrapper.innerHTML = \(htmlValue);
          (document.body || document.documentElement).prepend(wrapper);
          try { (new Function(\(jsValue)))(); } catch (error) { console.error('Web editor:', error); }
          return 'customization-applied';
        })();
        """
        webView.evaluateJavaScript(script, completionHandler: nil)
    }

    func close() {
        webView.stopLoading()
        webView.load(URLRequest(url: URL(string: "about:blank")!))
    }
}

private struct YouTubeEmbeddedBrowser: UIViewRepresentable {
    let session: YouTubeBrowserSession

    func makeUIView(context: Context) -> WKWebView {
        let webView = session.webView
        // Keep ordinary page scrolling responsive without cancelling ongoing
        // touch sequences unnecessarily. System accessibility overlays remain
        // managed by iOS and are not replaced by app-level gestures.
        webView.scrollView.delaysContentTouches = false
        webView.scrollView.canCancelContentTouches = true
        webView.scrollView.panGestureRecognizer.cancelsTouchesInView = false
        webView.scrollView.isDirectionalLockEnabled = true
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        // Intentionally do not call load(_:): preserve the existing page,
        // navigation history, scroll position, cookies, and media state.
    }
}

private struct YouTubeQualitySettingsSheet: View {
    let onApply: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("youtube.preferredQuality") private var preferredQuality = "auto"
    @AppStorage("youtube.preferredFPS") private var preferredFPS = "60"

    private let frameRates = [
        ("30", "30 FPS • Tiết kiệm dữ liệu"),
        ("60", "60 FPS • Khuyến nghị"),
        ("120", "120 FPS • Cao nhất")
    ]

    private let qualities = [
        ("auto", "Tự động (khuyến nghị)"),
        ("2160p", "2160p • 4K"),
        ("1440p", "1440p • 2K"),
        ("1080p", "1080p • Full HD"),
        ("720p", "720p • HD"),
        ("480p", "480p"),
        ("360p", "360p"),
        ("240p", "240p"),
        ("144p", "144p")
    ]
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Độ phân giải") {
                    ForEach(qualities.indices, id: \.self) { index in
                        let item = qualities[index]
                        Button {
                            preferredQuality = item.0
                            onApply(item.0)
                            dismiss()
                        } label: {
                            HStack {
                                Text(item.1)
                                Spacer()
                                if preferredQuality == item.0 {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                }
                Section("Tốc độ khung hình") {
                    Picker("FPS ưu tiên", selection: $preferredFPS) {
                        ForEach(frameRates.indices, id: \.self) { index in
                            Text(frameRates[index].1).tag(frameRates[index].0)
                        }
                    }
                    Text("FPS thực tế phụ thuộc video gốc, thiết bị, mạng và trình phát YouTube. Cài đặt này không thể ép video 30 FPS thành 60 hoặc 120 FPS.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Chất lượng YouTube")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
    }
}

private struct YouTubeWebEditorSheet: View {
    let onApply: (String, String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("youtube.ui.topBarVisible") private var topBarVisible = true
    @AppStorage("youtube.ui.bottomBarVisible") private var bottomBarVisible = true
    @AppStorage("youtube.ui.barOpacity") private var barOpacity = 0.88
    @AppStorage("youtube.ui.iconScale") private var iconScale = 1.0
    @AppStorage("youtube.webEditor.html") private var html = "<div class=\"my-youtube-banner\">Không gian tùy chỉnh của tôi</div>"
    @AppStorage("youtube.webEditor.css") private var css = ".my-youtube-banner { padding: 12px; margin: 10px; border-radius: 14px; background: #202020; color: white; font-weight: 600; }"
    @AppStorage("youtube.webEditor.javascript") private var javascript = "// JavaScript tùy chỉnh chạy trong trang YouTube hiện tại.\nconsole.log('YouTube Web Editor 21.50.4');"
    @AppStorage("youtube.webEditor.bannerTitle") private var bannerTitle = "Không gian tùy chỉnh của tôi"
    @AppStorage("youtube.webEditor.accentColor") private var accentColor = "#ff0033"
    @AppStorage("youtube.webEditor.fontScale") private var fontScale = 100.0
    @State private var selectedTab = "Giao diện"

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Form {
                    Section("Giao diện trực quan") {
                        Toggle("Hiện thanh công cụ trên", isOn: $topBarVisible)
                        Toggle("Hiện thanh điều hướng dưới", isOn: $bottomBarVisible)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Độ trong suốt thanh dưới")
                                Spacer()
                                Text("\(Int(barOpacity * 100))%").monospacedDigit()
                            }
                            Slider(value: $barOpacity, in: 0.25...1.0, step: 0.05)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Kích thước biểu tượng")
                                Spacer()
                                Text("\(Int(iconScale * 100))%").monospacedDigit()
                            }
                            Slider(value: $iconScale, in: 0.75...1.3, step: 0.05)
                        }
                    }
                }
                .frame(maxHeight: 230)
                Picker("Ngôn ngữ", selection: $selectedTab) {
                    Text("Giao diện").tag("Giao diện")
                    Text("HTML").tag("HTML")
                    Text("CSS").tag("CSS")
                    Text("JavaScript").tag("JavaScript")
                }
                .pickerStyle(.segmented)
                Group {
                    if selectedTab == "Giao diện" {
                        Form {
                            Section("Nội dung thanh tùy chỉnh") {
                                TextField("Tiêu đề", text: $bannerTitle)
                                TextField("Màu nhấn CSS", text: $accentColor)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                            }
                            Section("Kích thước chữ") {
                                Slider(value: $fontScale, in: 80...130, step: 5)
                                Text("\(Int(fontScale))%")
                                    .font(.caption.monospacedDigit())
                            }
                            Section {
                                Text("Các thay đổi này chỉ tùy chỉnh lớp giao diện do bạn thêm vào Web ảo, không thay đổi mã hoặc chức năng nội bộ của YouTube.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else if selectedTab == "HTML" {
                        TextEditor(text: $html)
                    } else if selectedTab == "CSS" {
                        TextEditor(text: $css)
                    } else {
                        TextEditor(text: $javascript)
                    }
                }
                .font(.system(.footnote, design: .monospaced))
                .padding(8)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                HStack {
                    Label("Đã lưu tự động trên thiết bị", systemImage: "checkmark.icloud")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Áp dụng vào Web") {
                        if selectedTab == "Giao diện" {
                            let safeTitle = bannerTitle
                                .replacingOccurrences(of: "&", with: "&amp;")
                                .replacingOccurrences(of: "<", with: "&lt;")
                                .replacingOccurrences(of: ">", with: "&gt;")
                            let visualHTML = "<div class=my-youtube-banner>\(safeTitle)</div>"
                            let visualCSS = ".my-youtube-banner { box-sizing: border-box; padding: 12px; margin: 10px; border-radius: 14px; background: #202020; color: \(accentColor); font-weight: 700; font-size: \(fontScale)% ; }"
                            onApply(visualHTML, visualCSS + "\n" + css, javascript)
                        } else {
                            onApply(html, css, javascript)
                        }
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                }
                Text("HTML được thêm vào một vùng tùy chỉnh riêng; CSS và JavaScript được áp dụng trong trang đang mở. Đây không phải mã nguồn nội bộ của YouTube. Sau khi tải lại trang, có thể cần áp dụng lại.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .navigationTitle("Trình chỉnh sửa Web ảo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}