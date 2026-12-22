import SwiftUI

private struct VirtualApp: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let tint: Color

    static let catalogue: [VirtualApp] = [
        .init(id: "settings", title: "Cài đặt", symbol: "gearshape.fill", tint: .gray),
        .init(id: "photos", title: "Ảnh", symbol: "photo.fill", tint: .pink),
        .init(id: "files", title: "Tệp", symbol: "folder.fill", tint: .blue),
        .init(id: "notes", title: "Ghi chú", symbol: "note.text", tint: .yellow),
        .init(id: "safari", title: "Safari", symbol: "safari.fill", tint: .cyan),
        .init(id: "calculator", title: "Máy tính", symbol: "calculator.fill", tint: .orange),
        .init(id: "calendar", title: "Lịch", symbol: "calendar", tint: .red),
        .init(id: "clock", title: "Đồng hồ", symbol: "clock.fill", tint: .orange),
        .init(id: "chatgpt", title: "ChatGPT AI", symbol: "sparkles", tint: .green)
    ]
}

struct IOS28VirtualView: View {
    @AppStorage("IOS28VirtualWallpaper") private var wallpaper = "midnight"
    @AppStorage("IOS28VirtualWiFi") private var wifiEnabled = true
    @AppStorage("IOS28VirtualBluetooth") private var bluetoothEnabled = true
    @AppStorage("IOS28VirtualDarkMode") private var darkMode = true
    @AppStorage("IOS28VirtualInstalledApps") private var installedAppsRaw = "settings,photos,files,notes,safari,calculator,calendar,clock,chatgpt"
    @AppStorage("IOS28VirtualNotes") private var savedNote = ""
    @State private var activeApp: String?
    @State private var showingControlCenter = false
    @State private var showingAppSwitcher = false
    @State private var showingAppLibrary = false
    @State private var showingResetConfirmation = false
    @State private var calculatorDisplay = "0"
    @State private var calculatorStoredValue: Double?
    @State private var calculatorOperation: String?

    private var installedApps: Set<String> {
        Set(installedAppsRaw.split(separator: ",").map(String.init))
    }

    private var visibleApps: [VirtualApp] {
        VirtualApp.catalogue.filter { installedApps.contains($0.id) }
    }

    private var wallpaperColors: [Color] {
        switch wallpaper {
        case "ocean":
            return [Color(red: 0.10, green: 0.48, blue: 0.78), Color(red: 0.015, green: 0.08, blue: 0.25)]
        case "sunset":
            return [Color(red: 0.95, green: 0.39, blue: 0.34), Color(red: 0.28, green: 0.08, blue: 0.30)]
        case "violet":
            return [Color(red: 0.40, green: 0.25, blue: 0.78), Color(red: 0.06, green: 0.04, blue: 0.20)]
        default:
            return [Color(red: 0.12, green: 0.20, blue: 0.42), Color(red: 0.015, green: 0.025, blue: 0.11)]
        }
    }

    var body: some View {
        GeometryReader { geometry in
            deviceContent(size: geometry.size)
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    showingResetConfirmation = true
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .accessibilityLabel("Đặt lại môi trường ảo")
            }
        }
        .preferredColorScheme(darkMode ? .dark : .light)
    }

    private func deviceContent(size: CGSize) -> some View {
            ZStack {
                LinearGradient(colors: wallpaperColors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    deviceStatusBar
                    Group {
                        if showingControlCenter {
                            controlCenter
                                .transition(.move(edge: .top).combined(with: .opacity))
                        } else if showingAppSwitcher {
                            appSwitcher
                                .transition(.scale.combined(with: .opacity))
                        } else if showingAppLibrary {
                            appLibrary
                                .transition(.opacity)
                        } else if let appID = activeApp {
                            appWindow(appID)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        } else {
                            homeScreen
                                .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    bottomDock
                }
                .padding(.horizontal, 8)
                .padding(.top, 6)
                .padding(.bottom, 16)

                dynamicIsland
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 7)
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
            }
            .padding(.horizontal, 1)
            .padding(.vertical, 1)
            .frame(width: size.width, height: size.height)
            .animation(.spring(response: 0.38, dampingFraction: 0.88), value: activeApp)
            .animation(.spring(response: 0.38, dampingFraction: 0.88), value: showingControlCenter)
            .confirmationDialog("Đặt lại iOS 28 Virtual?", isPresented: $showingResetConfirmation, titleVisibility: .visible) {
                Button("Khôi phục mặc định", role: .destructive) { resetEnvironment() }
                Button("Hủy", role: .cancel) {}
            } message: {
                Text("Chỉ đặt lại môi trường mô phỏng. Dữ liệu ở các khu vực khác của Troll Store không bị xóa.")
            }
    }

    private var deviceStatusBar: some View {
        HStack(alignment: .center) {
            Text(Date.now.formatted(date: .omitted, time: .shortened))
                .font(.system(size: 13, weight: .semibold, design: .rounded))
            Spacer()
            Image(systemName: wifiEnabled ? "wifi" : "wifi.slash")
            Image(systemName: bluetoothEnabled ? "bluetooth" : "bluetooth")
            Image(systemName: "battery.100percent")
        }
        .foregroundStyle(.white)
        .font(.system(size: 12, weight: .semibold))
        .padding(.horizontal, 13)
        .padding(.top, 3)
    }

    private var dynamicIsland: some View {
        HStack(spacing: 7) {
            Circle().fill(Color.white.opacity(0.12)).frame(width: 5, height: 5)
            Capsule().fill(Color.white.opacity(0.08)).frame(width: 24, height: 5)
        }
        .padding(.horizontal, 13)
        .frame(width: 112, height: 29)
        .background(Color.black, in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.08), lineWidth: 1))
        .shadow(color: .black.opacity(0.22), radius: 5, y: 2)
    }

    private var homeScreen: some View {
        ScrollView(.vertical) {
            VStack(spacing: 0) {
                VStack(spacing: 2) {
                    Text("iOS 28 Virtual")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.72))
                    Text(Date.now.formatted(.dateTime.weekday(.wide)))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                    Text(Date.now.formatted(.dateTime.day()))
                        .font(.system(size: 38, weight: .light, design: .rounded))
                        .foregroundStyle(.white)
                    Text("iPhone 18 Pro Max")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .padding(.top, 8)
                .padding(.bottom, 14)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 14) {
                    ForEach(visibleApps) { app in
                        appIcon(app)
                    }
                }
                .padding(.horizontal, 3)

                Button {
                    withAnimation { showingAppLibrary = true }
                } label: {
                    Label("Thư viện ứng dụng", systemImage: "square.grid.2x2")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                .padding(.top, 14)
                .padding(.bottom, 12)
            }
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 35)
                .onEnded { value in
                    if value.translation.height < -45 {
                        withAnimation { showingControlCenter = true }
                    }
                }
        )
    }

    private func appIcon(_ app: VirtualApp) -> some View {
        Button {
            openApp(app.id)
        } label: {
            VStack(spacing: 6) {
                Image(systemName: app.symbol)
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .background(
                        LinearGradient(colors: [app.tint, app.tint.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.18), lineWidth: 0.8))
                    .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
                Text(app.title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
    }

    private var bottomDock: some View {
        HStack(spacing: 14) {
            ForEach(Array(visibleApps.prefix(4))) { app in
                Button { openApp(app.id) } label: {
                    Image(systemName: app.symbol)
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(app.tint.gradient, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            Button {
                withAnimation {
                    showingControlCenter = false
                    showingAppSwitcher = true
                    showingAppLibrary = false
                    activeApp = nil
                }
            } label: {
                Image(systemName: "square.stack.3d.up.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 42)
                    .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 15))
            }
            .accessibilityLabel("Đa nhiệm")
        }
        .padding(7)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 23).stroke(.white.opacity(0.18), lineWidth: 1))
        .padding(.bottom, 4)
    }

    private func appWindow(_ appID: String) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                if let app = VirtualApp.catalogue.first(where: { $0.id == appID }) {
                    Image(systemName: app.symbol)
                        .foregroundStyle(app.tint)
                    Text(app.title).font(.system(size: 16, weight: .semibold))
                }
                Spacer()
                Button {
                    withAnimation { activeApp = nil }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(Color.secondary.opacity(0.12), in: Circle())
                }
                .accessibilityLabel("Thu nhỏ ứng dụng")
                Button {
                    withAnimation { activeApp = nil; showingAppSwitcher = true }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(Color.secondary.opacity(0.12), in: Circle())
                }
                .accessibilityLabel("Đóng cửa sổ")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            Divider()
            Group {
                switch appID {
                case "settings": settingsContent
                case "notes": notesContent
                case "calculator": calculatorContent
                case "photos": placeholderContent("Ảnh", symbol: "photo.on.rectangle.angled", detail: "Thư viện ảnh minh họa của thiết bị ảo.")
                case "files": placeholderContent("Tệp", symbol: "folder", detail: "Không thay đổi tệp thật trong Thư viện Troll Store.")
                case "safari": placeholderContent("Safari", symbol: "safari", detail: "Trình duyệt đang ở chế độ giao diện mô phỏng.")
                case "chatgpt": ChatGPTVirtualView()
                case "calendar": placeholderContent("Lịch", symbol: "calendar", detail: Date.now.formatted(date: .complete, time: .omitted))
                default: placeholderContent("Đồng hồ", symbol: "clock", detail: Date.now.formatted(date: .omitted, time: .shortened))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 25).stroke(.white.opacity(0.25), lineWidth: 1))
        .shadow(color: .black.opacity(0.25), radius: 18, y: 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 6)
    }

    private var settingsContent: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "iphone.gen3")
                        .font(.system(size: 28))
                        .foregroundStyle(.blue)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("iPhone 18 Pro Max").font(.headline)
                        Text("iOS 28 Virtual").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 5)
            }
            Section("Kết nối") {
                Toggle(isOn: $wifiEnabled) { Label("Wi-Fi", systemImage: "wifi") }
                Toggle(isOn: $bluetoothEnabled) { Label("Bluetooth", systemImage: "bluetooth") }
            }
            Section("Giao diện") {
                Toggle(isOn: $darkMode) { Label("Chế độ tối", systemImage: "moon.fill") }
                Picker("Hình nền", selection: $wallpaper) {
                    Text("Midnight").tag("midnight")
                    Text("Ocean").tag("ocean")
                    Text("Sunset").tag("sunset")
                    Text("Violet").tag("violet")
                }
            }
            Section("Thông tin") {
                LabeledContent("Thiết bị", value: "iPhone 18 Pro Max")
                LabeledContent("Môi trường", value: "Mô phỏng")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private var notesContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ghi chú").font(.title2.bold()).padding(.horizontal, 14).padding(.top, 14)
            TextEditor(text: $savedNote)
                .font(.body)
                .padding(.horizontal, 8)
                .scrollContentBackground(.hidden)
        }
    }

    private var calculatorContent: some View {
        VStack(spacing: 10) {
            Spacer()
            Text(calculatorDisplay)
                .font(.system(size: 42, weight: .light, design: .rounded))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, 18)
            let keys = [["AC", "÷", "×", "−"], ["7", "8", "9", "+"], ["4", "5", "6", "="], ["1", "2", "3", "0"]]
            ForEach(0..<keys.count, id: \.self) { row in
                HStack(spacing: 9) {
                    ForEach(keys[row], id: \.self) { key in
                        Button { calculatorTap(key) } label: {
                            Text(key)
                                .font(.system(size: 20, weight: .medium))
                                .foregroundColor(key == "=" ? Color.white : Color.primary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(key == "=" ? Color.orange : Color.secondary.opacity(0.13), in: Circle())
                        }
                    }
                }
            }
            Spacer(minLength: 8)
        }
        .padding(12)
    }

    private func calculatorTap(_ key: String) {
        if key == "AC" {
            calculatorDisplay = "0"
            calculatorStoredValue = nil
            calculatorOperation = nil
        } else if ["+", "−", "×", "÷"].contains(key) {
            calculatorStoredValue = Double(calculatorDisplay)
            calculatorOperation = key
            calculatorDisplay = "0"
        } else if key == "=" {
            guard let lhs = calculatorStoredValue, let rhs = Double(calculatorDisplay), let operation = calculatorOperation else { return }
            var result = lhs
            switch operation {
            case "+": result = lhs + rhs
            case "−": result = lhs - rhs
            case "×": result = lhs * rhs
            case "÷": result = rhs == 0 ? 0 : lhs / rhs
            default: break
            }
            calculatorDisplay = result.isFinite ? String(result) : "0"
            calculatorStoredValue = nil
            calculatorOperation = nil
        } else {
            calculatorDisplay = calculatorDisplay == "0" ? key : calculatorDisplay + key
        }
    }

    private func placeholderContent(_ title: String, symbol: String, detail: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(.secondary)
            Text(title).font(.title3.weight(.semibold))
            Text(detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var controlCenter: some View {
        VStack(spacing: 16) {
            HStack {
                Text("Trung tâm điều khiển").font(.title3.bold())
                Spacer()
                Button("Đóng") { withAnimation { showingControlCenter = false } }
                    .font(.subheadline.weight(.semibold))
            }
            HStack(spacing: 12) {
                controlTile("Wi-Fi", symbol: wifiEnabled ? "wifi" : "wifi.slash", isOn: wifiEnabled) { wifiEnabled.toggle() }
                controlTile("Bluetooth", symbol: "bluetooth", isOn: bluetoothEnabled) { bluetoothEnabled.toggle() }
            }
            HStack(spacing: 12) {
                controlTile("Chế độ tối", symbol: "moon.fill", isOn: darkMode) { darkMode.toggle() }
                controlTile("Hình nền", symbol: "paintpalette.fill", isOn: true) {
                    wallpaper = wallpaper == "midnight" ? "ocean" : (wallpaper == "ocean" ? "sunset" : "midnight")
                }
            }
            Text("Các công tắc chỉ thay đổi trạng thái trong môi trường ảo.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.top, 28)
    }

    private func controlTile(_ title: String, symbol: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.title3)
                Text(title).font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                Circle().fill(isOn ? Color.green : Color.secondary.opacity(0.35)).frame(width: 8, height: 8)
            }
            .foregroundStyle(.primary)
            .padding(13)
            .frame(maxWidth: .infinity)
            .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }

    private var appSwitcher: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Đa nhiệm").font(.title2.bold())
                Spacer()
                Button("Xong") { withAnimation { showingAppSwitcher = false } }
            }
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(visibleApps) { app in
                        Button {
                            openApp(app.id)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: app.symbol)
                                    .font(.title2)
                                    .foregroundStyle(app.tint)
                                    .frame(width: 42, height: 42)
                                    .background(app.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                                Text(app.title).font(.headline)
                                Spacer()
                                Image(systemName: "arrow.up.left.and.arrow.down.right").foregroundStyle(.secondary)
                            }
                            .padding(12)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 17))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        .padding(.vertical, 20)
    }

    private var appLibrary: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Thư viện ứng dụng").font(.title2.bold())
                Spacer()
                Button("Đóng") { withAnimation { showingAppLibrary = false } }
            }
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(VirtualApp.catalogue) { app in
                        Button {
                            if installedApps.contains(app.id) {
                                openApp(app.id)
                            } else {
                                installedAppsRaw = (installedApps.union([app.id])).sorted().joined(separator: ",")
                            }
                        } label: {
                            HStack(spacing: 9) {
                                Image(systemName: app.symbol).foregroundStyle(app.tint).font(.title2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(app.title).font(.subheadline.weight(.semibold))
                                    Text(installedApps.contains(app.id) ? "Đã cài" : "Thêm vào máy")
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(10)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 15))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        .padding(.vertical, 18)
    }

    private func openApp(_ appID: String) {
        guard installedApps.contains(appID) else { return }
        withAnimation {
            showingControlCenter = false
            showingAppSwitcher = false
            showingAppLibrary = false
            activeApp = appID
        }
    }

    private func resetEnvironment() {
        wallpaper = "midnight"
        wifiEnabled = true
        bluetoothEnabled = true
        darkMode = true
        installedAppsRaw = "settings,photos,files,notes,safari,calculator,calendar,clock"
        savedNote = ""
        activeApp = nil
        showingControlCenter = false
        showingAppSwitcher = false
        showingAppLibrary = false
        calculatorDisplay = "0"
        calculatorStoredValue = nil
        calculatorOperation = nil
    }
}
