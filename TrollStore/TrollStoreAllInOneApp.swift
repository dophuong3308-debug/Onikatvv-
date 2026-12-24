import SwiftUI

@main
struct TrollStoreAllInOneApp: App {
    var body: some Scene {
        WindowGroup {
            StartupAgreementFlow {
                MainTabView()
                    .modifier(AppLockGate())
            }
        }
    }
}
