import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var lockManager = AppLockManager.shared
    @AppStorage(AppStorageKey.hasCompletedOnboarding) private var hasCompletedOnboarding = false

    var body: some View {
        ZStack {
            if hasCompletedOnboarding {
                MainView()
                if lockManager.isLocked {
                    AppLockView(manager: lockManager)
                        .transition(.opacity)
                        .zIndex(10)
                }
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .task { await lockManager.unlockIfNeeded() }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                Task { await lockManager.unlockIfNeeded() }
            case .background:
                lockManager.lock()
            default:
                break
            }
        }
    }
}

#Preview {
    ContentView()
}
