import SwiftUI
import UniformTypeIdentifiers

struct AccountView: View {
    @AppStorage("cycleStartDay") private var cycleStartDay = 1
    @AppStorage("appLanguage") private var appLanguage = AppLanguage.tr.rawValue
    @AppStorage("appTheme") private var appTheme = AppTheme.dark.rawValue
    @AppStorage(AppStorageKey.accountMode) private var accountModeRaw = AppAccountMode.personal.rawValue
    @ObservedObject private var appLock = AppLockManager.shared
    @State private var showingDeleteConfirmation = false
    @State private var showingResetConfirmation = false
    @State private var showingPrivacyPolicy = false
    @State private var showingContact = false
    @State private var showingAppLockSettings = false
    @State private var showingNotificationSettings = false
    @State private var showingFileExporter = false
    @State private var showingBackupImporter = false
    @State private var showingRestoreConfirmation = false
    @State private var exportDocument: WalletExportDocument?
    @State private var exportContentType: UTType = .json
    @State private var exportFilename = "MyWallet-Yedek"
    @State private var pendingRestoreData: Data?
    @State private var isWorking = false
    @State private var message: String?
    private let settingsAccent = Color(red: 0.47, green: 0.56, blue: 0.98)

    private var accountMode: AppAccountMode {
        AppAccountMode(rawValue: accountModeRaw) ?? .personal
    }

    private var appVersionText: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return appLocalized("Sürüm %@ (%@)", version, build)
    }

    var body: some View {
        ZStack {
            PremiumBackground()

            ScrollView {
                VStack(spacing: 20) {
                    header

                    settingsSection(title: "Hesap Türü") {
                        accountModeSetting
                    }

                    settingsSection(title: "Tercihler") {
                        languageSetting
                        themeSetting
                        if accountModeRaw == AppAccountMode.personal.rawValue {
                            cycleStartSetting
                        }
                        settingsButton(
                            title: "Bildirim Tercihleri",
                            subtitle: accountModeRaw == AppAccountMode.personal.rawValue
                                ? "Bireysel hatırlatma ve uyarıları yönet."
                                : "Ticari vade ve gecikme hatırlatmalarını yönet.",
                            icon: "bell.badge.fill",
                            color: .orange
                        ) {
                            showingNotificationSettings = true
                        }
                    }

                    settingsSection(title: "Güvenlik") {
                        settingsButton(
                            title: "Uygulama Kilidi",
                            subtitle: appLock.isEnabled
                                ? appLocalized("%@ ile korunuyor.", appLock.protectionName)
                                : "Face ID, Touch ID veya cihaz parolasıyla koru.",
                            icon: appLock.isEnabled ? "lock.shield.fill" : "lock.open.fill",
                            color: appLock.isEnabled ? .green : settingsAccent
                        ) {
                            showingAppLockSettings = true
                        }
                    }

                    settingsSection(title: "Destek ve Yasal") {
                        settingsButton(
                            title: "Gizlilik Politikası",
                            subtitle: "Verilerinin nasıl korunduğunu incele.",
                            icon: "hand.raised.fill",
                            color: settingsAccent
                        ) {
                            showingPrivacyPolicy = true
                        }

                        settingsButton(
                            title: "Bize Ulaşın",
                            subtitle: "Görüş, öneri ve destek taleplerini ilet.",
                            icon: "envelope.fill",
                            color: .brandSecondary
                        ) {
                            showingContact = true
                        }
                    }

                    settingsSection(title: "Veri Yönetimi") {
                        settingsButton(title: "Yedek Oluştur", subtitle: "Tüm kayıtlarını tek dosyada güvenle sakla.", icon: "externaldrive.fill.badge.plus", color: .brandSecondary) {
                            prepareExport(.backup)
                        }
                        settingsButton(title: "Yedekten Geri Yükle", subtitle: "Daha önce oluşturduğun MyWallet yedeğini aç.", icon: "externaldrive.fill.badge.timemachine", color: settingsAccent) {
                            showingBackupImporter = true
                        }
                        settingsButton(title: "CSV Dışa Aktar", subtitle: accountMode == .business ? "Ticari kayıtlarını Excel uyumlu tablo olarak kaydet." : "Bireysel kayıtlarını Excel uyumlu tablo olarak kaydet.", icon: "tablecells.fill", color: .brandSecondary) {
                            prepareExport(.csv)
                        }
                        settingsButton(title: "PDF Raporu Oluştur", subtitle: accountMode == .business ? "Ticari hesaplarının paylaşılabilir raporunu hazırla." : "Bireysel kayıtlarının paylaşılabilir raporunu hazırla.", icon: "doc.richtext.fill", color: .orange) {
                            prepareExport(.pdf)
                        }
                    }

                    settingsSection(title: "Uygulama") {
                        resetSettingsButton
                    }

                    if let message {
                        Text(message)
                            .font(.footnote)
                            .foregroundColor(.brandText.opacity(0.65))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if let lockError = appLock.errorMessage {
                        Text(lockError)
                            .font(.footnote)
                            .foregroundColor(.red.opacity(0.85))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    settingsSection(title: "Tehlikeli Bölge") {
                        deleteAllDataButton
                    }

                    Text(appVersionText)
                        .font(.caption2)
                        .foregroundColor(.brandText.opacity(0.35))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 2)
                }
                .padding(20)
            }

            if isWorking {
                ProgressView()
                    .tint(.brandText)
                    .padding(24)
                    .background(Color.brandCard)
                    .cornerRadius(14)
            }
        }
        .confirmationDialog("Yedek mevcut kayıtların yerine yüklenecek. Devam edilsin mi?", isPresented: $showingRestoreConfirmation, titleVisibility: .visible) {
            Button("Yedeği Geri Yükle", role: .destructive) { restorePendingBackup() }
            Button("Vazgeç", role: .cancel) { pendingRestoreData = nil }
        }
        .sheet(isPresented: $showingPrivacyPolicy) {
            PrivacyPolicyView()
        }
        .sheet(isPresented: $showingContact) {
            ContactUsView()
        }
        .sheet(isPresented: $showingAppLockSettings) {
            AppLockSettingsView(manager: appLock)
        }
        .sheet(isPresented: $showingNotificationSettings) {
            WalletNotificationSettingsView(
                mode: AppAccountMode(rawValue: accountModeRaw) ?? .personal
            )
        }
        .fileExporter(isPresented: $showingFileExporter, document: exportDocument, contentType: exportContentType, defaultFilename: exportFilename) { result in
            switch result {
            case .success:
                message = appLocalized("Dosya başarıyla oluşturuldu.")
                AppFeedback.success(appLocalized("Dosya başarıyla oluşturuldu."))
            case .failure(let error):
                message = error.localizedDescription
                AppFeedback.error()
            }
            exportDocument = nil
        }
        .fileImporter(isPresented: $showingBackupImporter, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                pendingRestoreData = try Data(contentsOf: url)
                showingRestoreConfirmation = true
            } catch {
                message = error.localizedDescription
                AppFeedback.error()
            }
        }
        .onChange(of: appLanguage) { _, _ in
            Task {
                await WalletNotificationService.shared.syncAllAccounts()
                NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            }
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            Image(systemName: "gearshape.circle.fill")
                .font(.system(size: 72))
                .foregroundColor(settingsAccent)

            Text("Ayarlar")
                .font(.title2.bold())
                .foregroundColor(.brandText)

            Text("Uygulama verilerini ve tercihlerini yönet.")
                .font(.footnote)
                .foregroundColor(.brandText.opacity(0.5))
        }
        .padding(.top, 28)
    }

    private func settingsSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LocalizedStringKey(title))
                .font(.caption.bold())
                .foregroundColor(.brandText.opacity(0.5))
            content()
        }
    }

    private func settingsButton(
        title: String,
        subtitle: String,
        icon: String,
        color: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundColor(color)
                    .frame(width: 30)

                VStack(alignment: .leading, spacing: 3) {
                    Text(LocalizedStringKey(title))
                        .font(.subheadline.bold())
                        .foregroundColor(.brandText)
                    Text(LocalizedStringKey(subtitle))
                        .font(.caption)
                        .foregroundColor(.brandText.opacity(0.45))
                }

                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(.brandText.opacity(0.28))
            }
            .padding(16)
            .background(Color.brandCard)
            .cornerRadius(12)
        }
        .buttonStyle(.plain)
    }

    private var resetSettingsButton: some View {
        settingsButton(
            title: "Ayarları sıfırla",
            subtitle: "Yerel tercihleri temizler, verileri silmez.",
            icon: "arrow.counterclockwise.circle.fill",
            color: settingsAccent
        ) { showingResetConfirmation = true }
        .confirmationDialog("Yerel ayarları sıfırlamak istediğine emin misin?", isPresented: $showingResetConfirmation, titleVisibility: .visible) {
            Button("Ayarları sıfırla", role: .destructive) { resetLocalSettings() }
            Button("Vazgeç", role: .cancel) {}
        }
    }

    private var deleteAllDataButton: some View {
        settingsButton(
            title: "Tüm verileri sil",
            subtitle: "Gelir, gider, kredi, birikim ve ticari kayıtlarını temizler.",
            icon: "trash.fill",
            color: .red
        ) { showingDeleteConfirmation = true }
        .confirmationDialog("Tüm kayıtları silmek istediğine emin misin?", isPresented: $showingDeleteConfirmation, titleVisibility: .visible) {
            Button("Tüm verileri sil", role: .destructive) {
                Task { await deleteAllData() }
            }
            Button("Vazgeç", role: .cancel) {}
        }
    }

    private var accountModeSetting: some View {
        Menu {
            ForEach(AppAccountMode.allCases) { mode in
                Button {
                    accountModeRaw = mode.rawValue
                } label: {
                    if accountModeRaw == mode.rawValue {
                        Label(mode.title, systemImage: "checkmark")
                    } else {
                        Text(mode.title)
                    }
                }
            }
        } label: {
            settingsPickerRow(
                title: "Aktif Cüzdan",
                subtitle: AppAccountMode(rawValue: accountModeRaw)?.title ?? AppAccountMode.personal.title,
                icon: AppAccountMode(rawValue: accountModeRaw)?.icon ?? AppAccountMode.personal.icon,
                color: settingsAccent
            )
        }
        .buttonStyle(.plain)
    }

    private var languageSetting: some View {
        Menu {
            ForEach(AppLanguage.allCases) { language in
                Button {
                    appLanguage = language.rawValue
                } label: {
                    if appLanguage == language.rawValue {
                        Label(language.title, systemImage: "checkmark")
                    } else {
                        Text(language.title)
                    }
                }
            }
        } label: {
            settingsPickerRow(
                title: "Dil",
                subtitle: AppLanguage(rawValue: appLanguage)?.title ?? AppLanguage.tr.title,
                icon: "globe",
                color: settingsAccent
            )
        }
        .buttonStyle(.plain)
    }

    private var themeSetting: some View {
        Menu {
            ForEach(AppTheme.allCases) { theme in
                Button {
                    appTheme = theme.rawValue
                } label: {
                    if appTheme == theme.rawValue {
                        Label(theme.title, systemImage: "checkmark")
                    } else {
                        Text(theme.title)
                    }
                }
            }
        } label: {
            let selectedTheme = AppTheme(rawValue: appTheme) ?? .dark
            settingsPickerRow(
                title: "Tema",
                subtitle: selectedTheme.title,
                icon: selectedTheme.icon,
                color: selectedTheme == .dark ? settingsAccent : .orange
            )
        }
        .buttonStyle(.plain)
    }

    private func settingsPickerRow(title: String, subtitle: String, icon: String, color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(color)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 3) {
                Text(LocalizedStringKey(title))
                    .font(.subheadline.bold())
                    .foregroundColor(.brandText)
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.brandText.opacity(0.45))
            }

            Spacer()
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption)
                .foregroundColor(.brandText.opacity(0.28))
        }
        .padding(16)
        .background(Color.brandCard)
        .cornerRadius(12)
    }

    private var cycleStartSetting: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                Image(systemName: "calendar.badge.clock")
                    .font(.title3)
                    .foregroundColor(settingsAccent)
                        .frame(width: 30)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Ay döngüsü")
                            .font(.subheadline.bold())
                            .foregroundColor(.brandText)
                        Text(cycleStartDay == 1 ? appLocalized("Takvim ayına göre") : appLocalized("Her ayın %lld. gününden başlar", cycleStartDay))
                            .font(.caption)
                            .foregroundColor(.brandText.opacity(0.45))
                    }

                    Spacer()
                    Stepper("", value: $cycleStartDay, in: 1...28)
                        .labelsHidden()
                }

                HStack(spacing: 10) {
                    Text("Başlangıç günü")
                        .font(.caption.weight(.medium))
                        .foregroundColor(.brandText.opacity(0.5))

                    Spacer()

                    HStack(spacing: 0) {
                        ForEach([1, 5, 10, 15], id: \.self) { day in
                            Button {
                                cycleStartDay = day
                            } label: {
                                Text("\(day)")
                                    .font(.caption.bold())
                                    .foregroundColor(cycleStartDay == day ? Color.brandTextOnAccent : Color.brandText.opacity(0.72))
                                    .frame(width: 34, height: 28)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7)
                                            .fill(cycleStartDay == day ? settingsAccent : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(Color.brandText.opacity(0.07))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }
            }
            .padding(16)
            .background(Color.brandCard)
            .cornerRadius(12)
        }
    }

    private func deleteAllData() async {
        isWorking = true
        message = nil
        do {
            try WalletStore.shared.deleteAll()
            WalletNotificationStore.clearAll()
            WalletNotificationService.shared.clearAllNotifications()
            clearLocalRecordState()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            message = appLocalized("Tüm kayıtlar silindi.")
        } catch {
            message = error.localizedDescription
        }
        isWorking = false
    }

    private func clearLocalRecordState() {
        for key in UserDefaults.standard.dictionaryRepresentation().keys
            where key.hasPrefix("skippedSavingsGoal")
                || key.hasPrefix("paidExpenseIDs")
                || key.hasPrefix("walletNotificationItems")
                || key.hasPrefix("walletScheduledNotificationIDs") {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    private func resetLocalSettings() {
        for key in UserDefaults.standard.dictionaryRepresentation().keys
            where key.hasPrefix("skippedSavingsGoal")
                || key.hasPrefix("paidExpenseIDs")
                || key.hasPrefix("walletNotificationItems") {
            UserDefaults.standard.removeObject(forKey: key)
        }
        WalletNotificationStore.clearAll()
        WalletNotificationPreferencesStore.resetAll()
        WalletNotificationService.shared.clearAllNotifications()
        NotificationCenter.default.post(name: .walletDataChanged, object: nil)
        cycleStartDay = 1
        appLanguage = AppLanguage.tr.rawValue
        appTheme = AppTheme.dark.rawValue
        message = appLocalized("Yerel ayarlar sıfırlandı.")
    }

    private enum ExportKind {
        case backup, csv, pdf
    }

    private func prepareExport(_ kind: ExportKind) {
        do {
            switch kind {
            case .backup:
                exportDocument = try WalletDataTransfer.backupDocument()
                exportContentType = .json
                exportFilename = "MyWallet-Yedek"
            case .csv:
                exportDocument = try WalletDataTransfer.csvDocument(mode: accountMode)
                exportContentType = .commaSeparatedText
                exportFilename = accountMode == .business ? "MyWallet-Ticari-Kayitlar" : "MyWallet-Bireysel-Kayitlar"
            case .pdf:
                exportDocument = try WalletDataTransfer.pdfDocument(mode: accountMode)
                exportContentType = .pdf
                exportFilename = accountMode == .business ? "MyWallet-Ticari-Rapor" : "MyWallet-Bireysel-Rapor"
            }
            showingFileExporter = true
        } catch {
            message = error.localizedDescription
            AppFeedback.error()
        }
    }

    private func restorePendingBackup() {
        guard let data = pendingRestoreData else { return }
        isWorking = true
        defer {
            isWorking = false
            pendingRestoreData = nil
        }
        do {
            try WalletDataTransfer.restore(from: data)
            message = appLocalized("Yedek başarıyla geri yüklendi.")
            AppFeedback.success(appLocalized("Yedek başarıyla geri yüklendi."))
        } catch {
            message = error.localizedDescription
            AppFeedback.error()
        }
    }

}

private struct AppLockSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var manager: AppLockManager

    var body: some View {
        NavigationStack {
            ZStack {
                PremiumBackground()

                ScrollView {
                    VStack(spacing: 24) {
                        VStack(spacing: 12) {
                            Image(systemName: manager.isEnabled ? "lock.shield.fill" : "lock.open.fill")
                                .font(.system(size: 64))
                                .foregroundStyle(manager.isEnabled ? Color.brandSecondary : Color.brandText.opacity(0.55))

                            Text(LocalizedStringKey(manager.isEnabled ? "Uygulama kilidi açık" : "Uygulama kilidi kapalı"))
                                .font(.title3.bold())
                                .foregroundStyle(Color.brandText)

                            Text("MyWallet'ı Face ID, Touch ID veya cihaz parolasıyla koruyabilirsin.")
                                .font(.subheadline)
                                .foregroundStyle(Color.brandText.opacity(0.55))
                                .multilineTextAlignment(.center)
                        }
                        .padding(.top, 28)

                        HStack(spacing: 14) {
                            Image(systemName: "lock.shield.fill")
                                .font(.title3)
                                .foregroundStyle(Color.brandSecondary)
                                .frame(width: 30)

                            VStack(alignment: .leading, spacing: 3) {
                                Text("Uygulama Kilidi")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(Color.brandText)
                                Text(manager.isEnabled
                                     ? appLocalized("%@ ile korunuyor.", manager.protectionName)
                                     : appLocalized("Kilit korumasını etkinleştir."))
                                    .font(.caption)
                                    .foregroundStyle(Color.brandText.opacity(0.45))
                            }

                            Spacer()

                            Toggle("", isOn: Binding(
                                get: { manager.isEnabled },
                                set: { enabled in
                                    Task { _ = await manager.setEnabled(enabled) }
                                }
                            ))
                            .labelsHidden()
                            .tint(.brandSecondary)
                            .disabled(manager.isAuthenticating)
                        }
                        .padding(16)
                        .background(Color.brandCard)
                        .clipShape(RoundedRectangle(cornerRadius: 14))

                        if manager.isAuthenticating {
                            ProgressView("Kimlik doğrulanıyor…")
                                .tint(.brandSecondary)
                                .foregroundStyle(Color.brandText.opacity(0.7))
                        }

                        if let error = manager.errorMessage {
                            Text(error)
                                .font(.footnote)
                                .foregroundStyle(.red.opacity(0.9))
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Uygulama Kilidi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandBackground, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Label("Geri", systemImage: "chevron.left")
                    }
                }
            }
        }
    }
}

private struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                PremiumBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        policySection(
                            title: "Toplanan Veriler",
                            text: "Gelir, gider, kredi ve birikim bilgileriniz yalnızca cihazınızdaki yerel veritabanında saklanır. Hesap oluşturulmaz ve finansal kayıtlar bir sunucuya gönderilmez."
                        )
                        policySection(
                            title: "Verilerin Kullanımı",
                            text: "Finansal kayıtlar yalnızca cihazınızda hesaplama, aylık özet ve bildirim oluşturmak için kullanılır. Rehberden seçtiğiniz kişinin adı ve telefon numarası sadece ticari listenize kaydedilir; geliştiriciye gönderilmez."
                        )
                        policySection(
                            title: "Yedekleme ve Dışa Aktarma",
                            text: "Oluşturduğunuz yedek, PDF ve CSV dosyaları yalnızca seçtiğiniz konuma kaydedilir veya iOS paylaşım ekranındaki hedefle paylaşılır."
                        )
                        policySection(
                            title: "Kontrol Sende",
                            text: "Ayarlar bölümündeki Tüm verileri sil seçeneğiyle kayıtlarını istediğin zaman kaldırabilirsin."
                        )
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Gizlilik Politikası")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandBackground, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kapat") { dismiss() }
                }
            }
        }
    }

    private func policySection(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(LocalizedStringKey(title))
                .font(.headline)
                .foregroundColor(.brandText)
            Text(LocalizedStringKey(text))
                .font(.subheadline)
                .foregroundColor(.brandText.opacity(0.62))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.brandCard)
        .cornerRadius(14)
    }
}

private struct ContactUsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                PremiumBackground()
                VStack(spacing: 18) {
                    Image(systemName: "envelope.circle.fill")
                        .font(.system(size: 64))
                        .foregroundColor(.brandSecondary)
                    Text("Sorun, öneri veya görüşlerini bizimle paylaşabilirsin.")
                        .multilineTextAlignment(.center)
                        .foregroundColor(.brandText.opacity(0.65))

                    Link(destination: URL(string: "mailto:mywalletdestek@gmail.com?subject=MyWallet%20Destek")!) {
                        Label("E-posta Gönder", systemImage: "paperplane.fill")
                            .font(.headline)
                            .foregroundColor(.brandTextOnAccent)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.brandSecondary)
                            .cornerRadius(14)
                    }

                    Text("mywalletdestek@gmail.com")
                        .font(.footnote)
                        .foregroundColor(.brandText.opacity(0.4))
                    Spacer()
                }
                .padding(24)
                .padding(.top, 40)
            }
            .navigationTitle("Bize Ulaşın")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandBackground, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kapat") { dismiss() }
                }
            }
        }
    }
}
