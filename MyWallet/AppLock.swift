import LocalAuthentication
import Combine
import SwiftUI

@MainActor
final class AppLockManager: ObservableObject {
    static let shared = AppLockManager()

    @Published private(set) var isLocked: Bool
    @Published private(set) var isAuthenticating = false
    @Published var errorMessage: String?

    private let enabledKey = "appLockEnabled"

    var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey)
    }

    var protectionName: String {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return appLocalized("Cihaz Parolası")
        }
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return appLocalized("Cihaz Parolası")
        }
    }

    private init() {
        isLocked = UserDefaults.standard.bool(forKey: enabledKey)
    }

    func setEnabled(_ enabled: Bool) async -> Bool {
        errorMessage = nil
        if enabled {
            guard await authenticate(reason: appLocalized("Uygulama kilidini etkinleştirmek için kimliğinizi doğrulayın.")) else {
                return false
            }
            UserDefaults.standard.set(true, forKey: enabledKey)
            isLocked = false
        } else {
            UserDefaults.standard.set(false, forKey: enabledKey)
            isLocked = false
        }
        objectWillChange.send()
        return true
    }

    func lock() {
        guard isEnabled else { return }
        isLocked = true
        errorMessage = nil
    }

    func unlockIfNeeded() async {
        guard isEnabled, isLocked, !isAuthenticating else { return }
        _ = await authenticate(reason: appLocalized("MyWallet verilerinize erişmek için kilidi açın."))
    }

    @discardableResult
    private func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = appLocalized("Vazgeç")
        context.localizedFallbackTitle = appLocalized("Cihaz Parolasını Kullan")

        var authorizationError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &authorizationError) else {
            errorMessage = authorizationError?.localizedDescription ?? appLocalized("Bu cihazda ekran kilidi ayarlı değil.")
            return false
        }

        isAuthenticating = true
        defer { isAuthenticating = false }
        do {
            let success = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
            if success {
                isLocked = false
                errorMessage = nil
            }
            return success
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

struct AppLockView: View {
    @ObservedObject var manager: AppLockManager

    var body: some View {
        ZStack {
            PremiumBackground()
            VStack(spacing: 22) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 68))
                    .foregroundStyle(Color.brandSecondary)
                Text("MyWallet Kilitli")
                    .font(.title2.bold())
                    .foregroundStyle(Color.brandText)
                Text(LocalizedStringKey("Finansal kayıtlarınız yalnızca bu cihazda ve kilitli olarak korunur."))
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.brandText.opacity(0.6))

                if let error = manager.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.red.opacity(0.9))
                }

                Button {
                    Task { await manager.unlockIfNeeded() }
                } label: {
                    HStack {
                        if manager.isAuthenticating { ProgressView().tint(.brandBackground) }
                        Label("Kilidi Aç", systemImage: "lock.open.fill")
                    }
                    .font(.headline)
                    .foregroundStyle(Color.brandTextOnAccent)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.brandSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(manager.isAuthenticating)
            }
            .padding(28)
            .frame(maxWidth: 440)
        }
    }
}
