import SwiftUI

struct MainView: View {
    @AppStorage(AppStorageKey.accountMode) private var accountModeRaw = AppAccountMode.personal.rawValue
    @State private var selectedTab = 0
    @State private var showingNotifications = false
    @State private var showingPaymentCalendar = false
    @State private var successMessage: String?
    @StateObject private var notificationViewModel = WalletNotificationViewModel()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var accountMode: AppAccountMode {
        AppAccountMode(rawValue: accountModeRaw) ?? .personal
    }

    var body: some View {
        VStack(spacing: 0) {
            appHeader

            TabView(selection: $selectedTab) {
                if accountMode == .personal {
                    HomeView(
                        openIncome: { selectedTab = 1 },
                        openExpense: { selectedTab = 2 }
                    )
                        .tabItem { Label("Ana Sayfa", systemImage: "house.fill") }
                        .tag(0)

                    IncomeView()
                        .tabItem { Label("Gelir", systemImage: "arrow.down.circle.fill") }
                        .tag(1)

                    ExpenseView()
                        .tabItem { Label("Gider", systemImage: "arrow.up.circle.fill") }
                        .tag(2)

                    SavingsView()
                        .tabItem { Label("Birikim", systemImage: "banknote.fill") }
                        .tag(3)

                    AccountView()
                        .tabItem { Label("Ayarlar", systemImage: "gearshape.fill") }
                        .tag(4)
                } else {
                    CariHomeView(
                        openReceivables: { selectedTab = 1 },
                        openPayables: { selectedTab = 2 }
                    )
                        .tabItem { Label("Ana Sayfa", systemImage: "house.fill") }
                        .tag(0)

                    ReceivablesView()
                        .tabItem { Label("Alacaklar", systemImage: "arrow.down.circle.fill") }
                        .tag(1)

                    PayablesView()
                        .tabItem { Label("Borçlar", systemImage: "arrow.up.circle.fill") }
                        .tag(2)

                    CustomersView()
                        .tabItem { Label("Kişiler", systemImage: "person.2.fill") }
                        .tag(3)

                    AccountView()
                        .tabItem { Label("Ayarlar", systemImage: "gearshape.fill") }
                        .tag(4)
                }
            }
            .tint(.brandSecondary)
        }
        .background { PremiumBackground() }
        .overlay(alignment: .top) {
            if let successMessage {
                Label(successMessage, systemImage: "checkmark.circle.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.brandTextOnAccent)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(Color.brandSecondary)
                    .clipShape(Capsule())
                    .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(50)
            }
        }
        .task {
            notificationViewModel.setMode(accountMode)
            await WalletNotificationService.shared.syncAllAccounts()
            notificationViewModel.reload()
        }
        .onChange(of: accountModeRaw) { _, _ in
            selectedTab = 0
            notificationViewModel.setMode(accountMode)
            Task { await notificationViewModel.sync() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    await WalletNotificationService.shared.syncAllAccounts()
                    notificationViewModel.reload()
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .walletDataChanged)) { _ in
            Task {
                await WalletNotificationService.shared.syncAllAccounts()
                notificationViewModel.reload()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .expensePaymentStatusChanged)) { _ in
            Task { await notificationViewModel.sync() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .walletNotificationPreferencesChanged)) { notification in
            guard let changedMode = notification.object as? AppAccountMode, changedMode == accountMode else { return }
            Task { await notificationViewModel.sync() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .appSuccessMessage)) { notification in
            guard let text = notification.object as? String else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82)) {
                successMessage = text
            }
            Task {
                try? await Task.sleep(for: .seconds(2.2))
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { successMessage = nil }
            }
        }
        .sheet(isPresented: $showingNotifications) {
            WalletNotificationsView(viewModel: notificationViewModel)
        }
        .sheet(isPresented: $showingPaymentCalendar) {
            PaymentCalendarView(mode: accountMode)
        }
    }

    private var appHeader: some View {
        HStack(spacing: 9) {
            Image(systemName: "wallet.pass.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.brandSecondary)

            Text("MyWallet")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.brandText)

            Spacer()

            Button {
                showingPaymentCalendar = true
            } label: {
                Image(systemName: "calendar")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.brandText.opacity(0.9))
                    .frame(width: 38, height: 38)
                    .background(Color.brandText.opacity(0.08))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(appLocalized(accountMode == .personal ? "Bireysel Takvim" : "Ticari Takvim")))

            Button {
                notificationViewModel.reload()
                showingNotifications = true
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "bell.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.brandText.opacity(0.9))
                        .frame(width: 38, height: 38)
                        .background(Color.brandText.opacity(0.08))
                        .clipShape(Circle())

                    if notificationViewModel.unreadCount > 0 {
                        Text("\(min(notificationViewModel.unreadCount, 99))")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(Color.red)
                            .clipShape(Circle())
                            .offset(x: 4, y: -3)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(appLocalized(accountMode == .personal ? "Bireysel Bildirimler" : "Ticari Bildirimler")))
            .accessibilityValue(Text(appLocalized("%lld okunmamış bildirim", notificationViewModel.unreadCount)))
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .background {
            Color.brandCard
                .ignoresSafeArea(edges: .top)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.brandText.opacity(0.08))
                .frame(height: 1)
        }
    }
}

#Preview {
    MainView()
}
