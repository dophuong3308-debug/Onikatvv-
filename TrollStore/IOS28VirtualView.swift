import SwiftUI

private struct VirtualApp: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let tint: Color

    static let all: [VirtualApp] = [
        .init(id: "settings", title: "Cài đặt", symbol: "gearshape.fill", tint: .gray),
        .init(id: "photos", title: "Ảnh", symbol: "photo.fill", tint: .pink),
        .init(id: "files", title: "Tệp", symbol: "folder.fill", tint: .blue),
        .init(id: "notes", title: "Ghi chú", symbol: "note.text", tint: .yellow),
        .init(id: "browser", title: "Safari", symbol: "safari.fill", tint: .cyan),
        .init(id: "calculator", title: "Máy tính", symbol: "calculator.fill", tint: .orange)
    ]
}

struct IOS28VirtualView: View {
    @AppStorage("IOS28VirtualWallpaper") private var wallpaper = "midnight"
    @AppStorage("IOS28VirtualWiFi") private var wifiEnabled = true
    @AppStorage("IOS28VirtualBluetooth") private var bluetoothEnabled = true
    @AppStorage("IOS28VirtualDarkMode") private var darkMode = true
    @AppStorage("IOS28VirtualInstalledApps") private var installedAppsRaw = "settings,photos,files,notes,browser,calculator"
    @State private var openWindows: [String] = []
    @State private var activeWindow: String?
    @State private var minimizedWindows: Set<String> = []
    @State private var noteText = ""
    @State private var showingResetConfirmation = false

    private var installedApps: Set<String> {
        Set(installedAppsRaw.split(separator: ",").map(String.init))
    }

    private var backgroundColors: [Color] {
        switch wallpaper {
        case "ocean": return [Color(red: 0.02, green: 0.30, blue: 0.55), Color(red: 0.02, green: 0.04, blue: 0.18)]
        case "sunset": return [Color(red: 0.70, green: 0.20, blue: 0.35), Color(red: 0.12, green: 0.05, blue: 0.22)]
        default: return [Color(red: 0.12, green: 0.12, blue: 0.30), Color(red: 0.015, green: 0.025, blue: 0.10)]
        }
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                LinearGradient(colors: backgroundColors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
                VStack(spacing: 0) {
                    statusBar
                    HStack {
                        Text(Date.now.formatted(date: .abbreviated, time: .omitted))
                        Spacer()
                        Image(systemName: wifiEnabled ? "wifi" : "wifi.slash")
                        Image(systemName: bluetoothEnabled ? "bluetooth" : "bluetooth")
                        Image(systemName: "battery.100percent")
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 22)
                    .padding(.top, 6)

                    if openWindows.filter({ !minimizedWindows.contains($0) }).isEmpty {
                        homeScreen
                    } else {
                        windowWorkspace(size: geometry.size)
                    }

                    dock
                }
                .padding(.bottom, 4)
            }
            .confirmationDialog("Khôi phục iOS 28 Virtual?", isPresented: $showingResetConfirmation, titleVisibility: .visible) {
                Button("Khôi phục mặc định", role: .destructive) { resetEnvironment() }
                Button("Hủy", role: .cancel) {}
            } message: {
                Text("Chỉ đặt lại cài đặt và cửa sổ của môi trường mô phỏng. Dữ liệu các khu vực khác của Troll Store không bị xóa.")
            }
        }
        .preferredColorScheme(darkMode ? .dark : .light)
        .navigationTitle("iOS 28 Virtual")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var statusBar: some View {
        HStack {
            Text("iOS 28")
                .font(.system(size: 13, weight: .bold, design: .rounded))
            Spacer()
            Text("iPhone 18 Pro Max")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.75))
            Button {
                showingResetConfirmation = true
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.caption.bold())
                    .padding(7)
                    .background(.white.opacity(0.15), in: Circle())
            }
            .accessibilityLabel("Đặt lại môi trường ảo")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.top, 6)
    }

    private var homeScreen: some View {
        VStack(spacing: 22) {
            VStack(spacing: 4) {
                Text(Date.now.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 46, weight: .light, design: .rounded))
                Text("Môi trường iOS mô phỏng")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.72))
            }
            .foregroundStyle(.white)
            .padding(.top, 20)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: 3), spacing: 22) {
                ForEach(VirtualApp.all.filter { installedApps.contains($0.id) }) { app in
                    Button { open(app.id) } label: {
                        VStack(spacing: 7) {
                            Image(systemName: app.symbol)
                                .font(.system(size: 25, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 58, height: 58)
                                .background(app.tint.gradient, in: RoundedRectangle(cornerRadius: 17))
                            Text(app.title)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.white)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 26)

            Spacer(minLength: 12)
            Text("Chạm vào ứng dụng để mở cửa sổ")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.65))
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func windowWorkspace(size: CGSize) -> some View {
        ZStack {
            ForEach(openWindows.filter { !minimizedWindows.contains($0) }, id: \.self) { appID in
                if let app = VirtualApp.all.first(where: { $0.id == appID }) {
                    VStack(spacing: 0) {
                        HStack(spacing: 8) {
                            Image(systemName: app.symbol).foregroundStyle(app.tint)
                            Text(app.title).font(.subheadline.bold())
                            Spacer()
                            Button { minimize(appID) } label: {
                                Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                            }
                            Button { close(appID) } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                            }
                        }
                        .padding(12)
                        Divider()
                        appContent(appID)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.22), lineWidth: 1))
                    .shadow(color: .black.opacity(0.3), radius: 14, y: 8)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .zIndex(activeWindow == appID ? 2 : 1)
                    .onTapGesture { activeWindow = appID }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func appContent(_ appID: String) -> some View {
        switch appID {
        case "settings":
            Form {
                Section("Kết nối mô phỏng") {
                    Toggle("Wi-Fi", isOn: $wifiEnabled)
                    Toggle("Bluetooth", isOn: $bluetoothEnabled)
                }
                Section("Giao diện") {
                    Toggle("Chế độ tối", isOn: $darkMode)
                    Picker("Hình nền", selection: $wallpaper) {
                        Text("Midnight").tag("midnight")
                        Text("Ocean").tag("ocean")
                        Text("Sunset").tag("sunset")
                    }
                }
                Section("Thiết bị") {
                    LabeledContent("Mẫu máy", value: "iPhone 18 Pro Max")
                    LabeledContent("Hệ điều hành", value: "iOS 28 Virtual")
                }
            }
            .scrollContentBackground(.hidden)
        case "notes":
            TextEditor(text: $noteText)
                .padding(8)
                .background(.background)
        case "photos":
            emptyVirtualApp("Thư viện ảnh ảo", symbol: "photo.on.rectangle.angled", detail: "Đây là thư viện minh họa riêng của môi trường mô phỏng.")
        case "files":
            emptyVirtualApp("Tệp ảo", symbol: "folder", detail: "Các tệp thật trong Thư viện Troll Store không bị thay đổi.")
        case "browser":
            VStack(spacing: 10) {
                Image(systemName: "safari.fill").font(.largeTitle).foregroundStyle(.cyan)
                Text("Trình duyệt mô phỏng")
                Text("Chức năng duyệt web thật có thể được bổ sung bằng WKWebView.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding()
        default:
            VStack(spacing: 8) {
                Image(systemName: "calculator.fill").font(.largeTitle).foregroundStyle(.orange)
                Text("Máy tính mô phỏng")
                Text("Cửa sổ ứng dụng đang hoạt động.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func emptyVirtualApp(_ title: String, symbol: String, detail: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.largeTitle).foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(detail).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding()
    }

    private var dock: some View {
        HStack(spacing: 18) {
            ForEach(VirtualApp.all.filter { installedApps.contains($0.id) }.prefix(4)) { app in
                Button { open(app.id) } label: {
                    Image(systemName: app.symbol)
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(app.tint.gradient, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }
            if !openWindows.isEmpty {
                Button {
                    minimizedWindows.removeAll()
                    activeWindow = openWindows.last
                } label: {
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 14))
                }
                .accessibilityLabel("Hiện các cửa sổ")
            }
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
        .padding(.horizontal, 18)
        .padding(.top, 8)
    }

    private func open(_ appID: String) {
        guard installedApps.contains(appID) else { return }
        if !openWindows.contains(appID) { openWindows.append(appID) }
        minimizedWindows.remove(appID)
        activeWindow = appID
    }

    private func close(_ appID: String) {
        openWindows.removeAll { $0 == appID }
        minimizedWindows.remove(appID)
        activeWindow = openWindows.last
    }

    private func minimize(_ appID: String) {
        minimizedWindows.insert(appID)
        activeWindow = openWindows.last(where: { !minimizedWindows.contains($0) })
    }

    private func resetEnvironment() {
        wallpaper = "midnight"
        wifiEnabled = true
        bluetoothEnabled = true
        darkMode = true
        installedAppsRaw = "settings,photos,files,notes,browser,calculator"
        openWindows = []
        minimizedWindows = []
        activeWindow = nil
        noteText = ""
    }
}
