import SwiftUI
import WebKit
import UIKit

/// A single in-app browser tab for the two user-selected media websites.
/// Authentication remains inside each provider's own website UI.
struct MediaCloudView: View {
    private enum Provider: String, CaseIterable, Identifiable {
        case files = "Files.fm"
        case images = "Postimages"

        var id: String { rawValue }

        var url: URL {
            switch self {
            case .files:
                return URL(string: "https://files.fm/filebrowser")!
            case .images:
                return URL(string: "https://postimg.cc/gallery/hVMSVsh/288d37be")!
            }
        }

        var subtitle: String {
            switch self {
            case .files: return "Cloud • Ảnh • Video • Tệp"
            case .images: return "Album ảnh • Xem và quản lý"
            }
        }

        var symbol: String {
            switch self {
            case .files: return "externaldrive.fill"
            case .images: return "photo.stack.fill"
            }
        }
    }

    @State private var provider: Provider = .files
    @State private var reloadToken = UUID()

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.title2.bold())
                            .foregroundStyle(.cyan)
                            .frame(width: 44, height: 44)
                            .background(.cyan.opacity(0.14), in: RoundedRectangle(cornerRadius: 13))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Media Cloud")
                                .font(.headline.bold())
                                .foregroundStyle(.primary)
                            Text("Hai dịch vụ • Một tab • Đăng nhập riêng")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }

                    HStack(spacing: 9) {
                        ForEach(Provider.allCases) { item in
                            Button {
                                guard provider != item else { return }
                                provider = item
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: item.symbol)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.rawValue).font(.subheadline.bold())
                                        Text(item.subtitle)
                                            .font(.system(size: 9, weight: .medium))
                                            .lineLimit(1)
                                    }
                                }
                                .foregroundStyle(provider == item ? Color.black : Color.primary)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .padding(.horizontal, 8)
                                .background(
                                    provider == item ? Color.cyan : Color(uiColor: .secondarySystemBackground),
                                    in: RoundedRectangle(cornerRadius: 13)
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(provider == item ? .isSelected : [])
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)

                HStack(spacing: 8) {
                    Label(provider == .files ? "Kho lưu trữ" : "Album Postimages",
                          systemImage: provider.symbol)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        reloadToken = UUID()
                    } label: {
                        Label("Tải lại", systemImage: "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .tint(.cyan)
                    Button {
                        UIApplication.shared.open(provider.url)
                    } label: {
                        Image(systemName: "safari")
                    }
                    .buttonStyle(.bordered)
                    .tint(.cyan)
                    .accessibilityLabel("Mở website trong Safari")
                }
                .padding(.horizontal, 12)

                ProviderWebView(url: provider.url, reloadToken: reloadToken)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Media Cloud")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

private struct ProviderWebView: UIViewRepresentable {
    let url: URL
    let reloadToken: UUID

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        // Use the persistent website data store so provider cookies can remain
        // available between switching the two websites and reopening this tab.
        configuration.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if webView.url != url {
            webView.load(URLRequest(url: url))
        } else if context.coordinator.reloadToken != reloadToken {
            webView.reload()
        }
        context.coordinator.reloadToken = reloadToken
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var reloadToken = UUID()
    }
}
