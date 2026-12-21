import SwiftUI
import LocalAuthentication

/// Locks the app locally. No biometric data leaves iOS; authentication is handled by the system.
struct AppLockGate: ViewModifier {
    @AppStorage("appLockEnabled") private var appLockEnabled = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var isLocked = false
    @State private var message = "Xác thực để tiếp tục sử dụng TrollStore VIP."

    func body(content: Content) -> some View {
        content
            .overlay {
                if appLockEnabled && isLocked {
                    lockScreen
                        .transition(.opacity)
                        .zIndex(100)
                }
            }
            .onAppear {
                if appLockEnabled {
                    isLocked = true
                    DispatchQueue.main.async { unlock() }
                }
            }
            .onChange(of: appLockEnabled) { enabled in
                isLocked = enabled
                if enabled {
                    DispatchQueue.main.async { unlock() }
                }
            }
            .onChange(of: scenePhase) { phase in
                if phase == .background && appLockEnabled {
                    isLocked = true
                } else if phase == .active && appLockEnabled && isLocked {
                    unlock()
                }
            }
    }

    private var lockScreen: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.015, green: 0.025, blue: 0.075), .black],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(spacing: 18) {
                Image(systemName: "faceid")
                    .font(.system(size: 66, weight: .medium))
                    .foregroundStyle(.cyan)
                    .padding(.bottom, 8)
                Text("TrollStore VIP")
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Text("Ứng dụng đã được khóa")
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.85))
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.65))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                Button(action: unlock) {
                    Label("Mở khóa bằng Face ID", systemImage: "faceid")
                        .font(.headline)
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(.cyan, in: RoundedRectangle(cornerRadius: 15))
                }
                .padding(.horizontal, 30)
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
    }

    private func unlock() {
        let context = LAContext()
        context.localizedCancelTitle = "Hủy"
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            message = error?.localizedDescription ?? "Thiết bị chưa thiết lập Face ID hoặc mật mã."
            return
        }
        context.evaluatePolicy(
            .deviceOwnerAuthentication,
            localizedReason: "Mở khóa TrollStore VIP"
        ) { success, authenticationError in
            DispatchQueue.main.async {
                if success {
                    isLocked = false
                    message = "Xác thực để tiếp tục sử dụng TrollStore VIP."
                } else {
                    message = authenticationError?.localizedDescription ?? "Không thể xác thực. Hãy thử lại."
                }
            }
        }
    }
}

struct FaceIDSettingsSection: View {
    @AppStorage("appLockEnabled") private var appLockEnabled = false
    @State private var status = ""

    var body: some View {
        Section("Bảo mật ứng dụng") {
            Toggle(isOn: $appLockEnabled) {
                Label("Khóa ứng dụng bằng Face ID", systemImage: "faceid")
            }
            .onChange(of: appLockEnabled) { enabled in
                if enabled {
                    let context = LAContext()
                    var error: NSError?
                    if !context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
                        appLockEnabled = false
                        status = error?.localizedDescription ?? "Hãy thiết lập Face ID hoặc mật mã iPhone trước."
                    } else {
                        status = "Đã bật khóa ứng dụng. Khi mở lại ứng dụng, iPhone sẽ yêu cầu xác thực."
                    }
                } else {
                    status = "Đã tắt khóa ứng dụng."
                }
            }
            Text("Face ID được xử lý trực tiếp bởi iOS. Nếu Face ID không khả dụng, iPhone có thể yêu cầu mật mã thiết bị.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if !status.isEmpty {
                Text(status).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}
