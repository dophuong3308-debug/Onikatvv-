import SwiftUI
import SafariServices
import UIKit

/// TikTok and YouTube viewing entry points grouped in one screen.
/// Sign-in and playback are handled by the official services' web pages.
struct TikTokView: View {
    @State private var showingTikTok = false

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
                        Text("TikTok")
                            .font(.title2.bold())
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
                    Link(destination: URL(string: "https://gemini.google.com/")!) {
                        Label("Gemini", systemImage: "sparkles")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    }
                    Link(destination: URL(string: "https://chatgpt.com/")!) {
                        Label("ChatGPT", systemImage: "bubble.left.and.bubble.right.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                Text("Mở trợ lý AI chính thức. Bạn có thể đăng nhập và sử dụng các chức năng gửi nội dung mà dịch vụ hỗ trợ; hạn mức miễn phí do từng nhà cung cấp quy định.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            // Reuse the app's existing YouTube in-app viewer, including its
            // full-screen presentation, minimize/restore and exit controls.
            YouTubeWebViewSection()
        }
        .listStyle(.insetGrouped)
        .navigationTitle("TikTok")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingTikTok) {
            TikTokSafariView(url: tiktokURL)
                .ignoresSafeArea()
        }
    }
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
