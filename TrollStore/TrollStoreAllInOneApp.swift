import SwiftUI

@main
struct TrollStoreAllInOneApp: App {
    var body: some Scene {
        WindowGroup {
            MainTabView()
                .modifier(AppLockGate())
        }
    }
}
