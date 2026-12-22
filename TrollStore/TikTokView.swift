import SwiftUI
import SafariServices
import UIKit
import WebKit

/// TikTok and YouTube viewing entry points grouped in one screen.
/// AI services are displayed inside the app using WKWebView.
struct TikTokView: View {
    @State private var showingTikTok = false
    @State private var activeAssistant: AIAssistant?

    private let tiktokURL = URL(string: "https://www.tiktok.com/")!

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "play.rectangle.fill")
                        .font(.system(size: 38, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 68, height: 68)
                        .background(
                            LinearGradient(
                                colors: [Color.black, Color(red: 0.12, green: 0.12, blue: 0.16)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: RoundedRectangle(cornerRadius: 18)
                        )

                    VStack(alignment: .leading, spacing: 5) {
                        Text("TikTok").font(.title2.bold())
                        Text("Xem video trên trang chính thức của TikTok.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 5)

                Button {
                    showingTikTok = true
                } label: {
                    Label("Mở TikTok", systemImage: "play.fill")
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .buttonStyle(.borderedProminent)
                .tint(.black)
                .foregroundStyle(.white)

                Link(destination: tiktokURL) {
                    Label("Mở TikTok trên Safari", systemImage: "safari")
                }

                Text("Đăng nhập và xác minh được xử lý trên trang chính thức của TikTok. Troll Store không thu thập mật khẩu hoặc mã xác minh.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } header: {
                Text("TikTok")
            }

            Section("Trợ lý AI") {
                HStack(spacing: 12) {
                    Button {
                        activeAssistant = .gemini
                    } label: {
                        Label("Gemini", systemImage: "sparkles")
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Color.blue.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)

                    Button {
                        activeAssistant = .chatGPT
                    } label: {
                        Label("ChatGPT", systemImage: "bubble.left.and.bubble.right.fill")
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Color.green.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }

                Text("Hai trợ lý được mở ngay trong cửa sổ của Troll Store, không chuyển sang ứng dụng trình duyệt bên ngoài. Đăng nhập và hạn mức sử dụng do từng nhà cung cấp quản lý.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            // Reuse the existing YouTube viewer and its playback session.
            YouTubeWebViewSection()
        }
        .listStyle(.insetGrouped)
        .navigationTitle("TikTok")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingTikTok) {
            TikTokSafariView(url: tiktokURL)
                .ignoresSafeArea()
        }
        .sheet(item: $activeAssistant) { assistant in
            InAppAIAssistantView(assistant: assistant)
                .ignoresSafeArea(edges: .bottom)
        }
    }
}

private enum AIAssistant: String, Identifiable {
    case gemini
    case chatGPT

    var id: String { rawValue }
    var title: String { self == .gemini ? "Gemini" : "ChatGPT" }
    var url: URL {
        URL(string: self == .gemini ? "https://gemini.google.com/" : "https://chatgpt.com/")!
    }
}

private struct InAppAIAssistantView: View {
    let assistant: AIAssistant
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            InAppAIWebView(url: assistant.url)
                .navigationTitle(assistant.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Đóng") { dismiss() }
                    }
                }
        }
    }
}

private struct InAppAIWebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        webView.load(URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 30))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}

private struct TikTokSafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.dismissButtonStyle = .done
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
