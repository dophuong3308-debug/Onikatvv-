import SwiftUI

@main
struct TrollStoreAllInOneApp: App {
    var body: some Scene {
        WindowGroup {
            IntroExperienceGate {
                MainTabView()
                    .modifier(AppLockGate())
            }
        }
    }
}
