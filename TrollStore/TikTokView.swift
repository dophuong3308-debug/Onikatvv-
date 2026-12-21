import SwiftUI
import SafariServices
import UIKit

/// Opens TikTok in an in-app Safari sheet. Authentication remains on TikTok's
/// official domain and is handled by Safari; this app never reads credentials.
struct TikTokView: View {
    @State private var showingTikTok = false

    private let tiktokURL = URL(string: "https://www.tiktok.com/")!

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "play.rectangle.fill")
                .font(.system(size: 54, weight: .semibold))
                .foregroundStyle(.white)
                .padding(22)
                .background(
                    LinearGradient(colors: [Color.black, Color(red: 0.12, green: 0.12, blue: 0.16)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 24)
                )

            Text("TikTok")
                .font(.largeTitle.bold())
                .foregroundStyle(.primary)

            Text("Xem video và đăng nhập bằng trang chính thức của TikTok. Thông tin đăng nhập được TikTok xử lý; Troll Store không thu thập mật khẩu hoặc mã xác minh.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)

            Button {
                showingTikTok = true
            } label: {
                Label("Mở TikTok", systemImage: "play.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .tint(.black)
            .foregroundStyle(.white)

            Link(destination: tiktokURL) {
                Label("Mở trên Safari", systemImage: "safari")
                    .font(.subheadline.weight(.semibold))
            }

            Spacer(minLength: 0)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemGroupedBackground))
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
