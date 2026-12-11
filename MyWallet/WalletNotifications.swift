import SwiftUI
import Combine
import UIKit
import UserNotifications

extension Notification.Name {
    static let walletDataChanged = Notification.Name("walletDataChanged")
    static let walletNotificationPreferencesChanged = Notification.Name("walletNotificationPreferencesChanged")
}

struct WalletNotificationPreferences: Codable, Equatable {
    var isEnabled = true
    var dueRemindersEnabled = true
    var overdueRemindersEnabled = true
    var reminderDaysBefore = 3
    var reminderHour = 9
    var soundEnabled = true
    var incomeNotificationsEnabled = true
    var budgetNotificationsEnabled = true
    var savingsNotificationsEnabled = true
    var receivableNotificationsEnabled = true
    var payableNotificationsEnabled = true
}

enum WalletNotificationPreferencesStore {
    private static func key(for mode: AppAccountMode) -> String {
        "walletNotificationPreferences.\(mode.rawValue)"
    }

    static func load(for mode: AppAccountMode) -> WalletNotificationPreferences {
        guard let data = UserDefaults.standard.data(forKey: key(for: mode)),
              let preferences = try? JSONDecoder().decode(WalletNotificationPreferences.self, from: data)
        else { return WalletNotificationPreferences() }
        return preferences
    }

    static func save(_ preferences: WalletNotificationPreferences, for mode: AppAccountMode) {
        guard let data = try? JSONEncoder().encode(preferences) else { return }
        UserDefaults.standard.set(data, forKey: key(for: mode))
        NotificationCenter.default.post(name: .walletNotificationPreferencesChanged, object: mode)
    }

    static func resetAll() {
        for mode in AppAccountMode.allCases {
            UserDefaults.standard.removeObject(forKey: key(for: mode))
        }
    }
}

enum WalletNotificationKind: String, Codable {
    case income
    case payment
    case overdue
    case budget
    case savings
}

struct WalletNotificationItem: Codable, Identifiable {
    let id: String
    var kind: WalletNotificationKind
    var title: String
    var message: String
    var createdAt: Date
    var isRead: Bool
}

enum WalletNotificationStore {
    private static let legacyStorageKey = "walletNotificationItems"

    private static func storageKey(for mode: AppAccountMode) -> String {
        "walletNotificationItems.\(mode.rawValue)"
    }

    static func load(for mode: AppAccountMode) -> [WalletNotificationItem] {
        migrateLegacyItemsIfNeeded(for: mode)
        guard let data = UserDefaults.standard.data(forKey: storageKey(for: mode)),
              let items = try? JSONDecoder().decode([WalletNotificationItem].self, from: data)
        else {
            return []
        }
        return items.sorted { $0.createdAt > $1.createdAt }
    }

    @discardableResult
    static func upsert(
        id: String,
        kind: WalletNotificationKind,
        title: String,
        message: String,
        createdAt: Date = Date(),
        mode: AppAccountMode = .personal
    ) -> Bool {
        var items = load(for: mode)
        if let index = items.firstIndex(where: { $0.id == id }) {
            let wasRead = items[index].isRead
            items[index] = WalletNotificationItem(
                id: id,
                kind: kind,
                title: title,
                message: message,
                createdAt: items[index].createdAt,
                isRead: wasRead
            )
            save(items, for: mode)
            return false
        }

        items.insert(
            WalletNotificationItem(
                id: id,
                kind: kind,
                title: title,
                message: message,
                createdAt: createdAt,
                isRead: false
            ),
            at: 0
        )
        save(Array(items.prefix(150)), for: mode)
        return true
    }

    static func markAllRead(for mode: AppAccountMode) {
        var items = load(for: mode)
        for index in items.indices {
            items[index].isRead = true
        }
        save(items, for: mode)
    }

    static func clear(for mode: AppAccountMode) {
        UserDefaults.standard.removeObject(forKey: storageKey(for: mode))
    }

    static func clearAll() {
        for mode in AppAccountMode.allCases {
            clear(for: mode)
        }
        UserDefaults.standard.removeObject(forKey: legacyStorageKey)
    }

    private static func save(_ items: [WalletNotificationItem], for mode: AppAccountMode) {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: storageKey(for: mode))
    }

    private static func migrateLegacyItemsIfNeeded(for mode: AppAccountMode) {
        let destinationKey = storageKey(for: mode)
        guard UserDefaults.standard.data(forKey: destinationKey) == nil,
              let data = UserDefaults.standard.data(forKey: legacyStorageKey),
              let legacyItems = try? JSONDecoder().decode([WalletNotificationItem].self, from: data)
        else { return }
        let filtered = legacyItems.filter { item in
            let isBusiness = item.id.hasPrefix("cari.")
            return mode == .business ? isBusiness : !isBusiness
        }
        save(filtered, for: mode)
    }
}

@MainActor
final class WalletNotificationViewModel: ObservableObject {
    @Published private(set) var items: [WalletNotificationItem]
    @Published private(set) var isSyncing = false
    @Published private(set) var mode: AppAccountMode
    private var shouldSyncAgain = false

    init(mode: AppAccountMode = .personal) {
        self.mode = mode
        items = WalletNotificationStore.load(for: mode)
    }

    var unreadCount: Int {
        items.filter { !$0.isRead }.count
    }

    func sync() async {
        guard !isSyncing else {
            shouldSyncAgain = true
            return
        }

        isSyncing = true
        repeat {
            shouldSyncAgain = false
            await WalletNotificationService.shared.sync(for: mode)
            reload()
        } while shouldSyncAgain
        isSyncing = false
    }

    func reload() {
        items = WalletNotificationStore.load(for: mode)
    }

    func markAllRead() {
        WalletNotificationStore.markAllRead(for: mode)
        reload()
    }

    func clear() {
        WalletNotificationStore.clear(for: mode)
        reload()
    }

    func setMode(_ newMode: AppAccountMode) {
        guard mode != newMode else { return }
        mode = newMode
        reload()
        if isSyncing { shouldSyncAgain = true }
    }
}

private struct DueExpense {
    let id: UUID
    let name: String
    let amount: Double
    let dueDate: Date
}

private struct CariDueItem {
    let id: UUID
    let name: String
    let amount: Double
    let dueDate: Date
    let isReceivable: Bool
}

private struct LocalNotificationPlan {
    let id: String
    let title: String
    let body: String
    let fireDate: Date
    var repeatsDaily = false
    var soundEnabled = true
}

@MainActor
final class WalletNotificationService {
    static let shared = WalletNotificationService()

    private let center = UNUserNotificationCenter.current()
    private let calendar = Calendar.current
    private init() {}

    private func scheduledIDsKey(for mode: AppAccountMode) -> String {
        "walletScheduledNotificationIDs.\(mode.rawValue)"
    }

    func clearAllNotifications() {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        for mode in AppAccountMode.allCases {
            UserDefaults.standard.removeObject(forKey: scheduledIDsKey(for: mode))
        }
        UserDefaults.standard.removeObject(forKey: "walletScheduledNotificationIDs")
    }

    /// Keeps personal and business reminders alive independently. Calling only
    /// `sync(for:)` after launch would leave the account that has not been opened
    /// without any scheduled notifications.
    func syncAllAccounts() async {
        for mode in AppAccountMode.allCases {
            await sync(for: mode)
        }
    }

    func sync(for mode: AppAccountMode) async {
        let preferences = WalletNotificationPreferencesStore.load(for: mode)
        guard preferences.isEnabled else {
            await replaceScheduledNotifications(with: [], for: mode)
            return
        }
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])

        let now = Date()
        do {
            var scheduledPlans: [LocalNotificationPlan] = []
            var immediatePlans: [LocalNotificationPlan] = []

            if mode == .personal {
                let year = calendar.component(.year, from: now)
                let month = calendar.component(.month, from: now)
                let cycleStartDay = max(1, UserDefaults.standard.integer(forKey: "cycleStartDay"))
                let incomes = try WalletStore.shared.incomes()
                let fixed = try WalletStore.shared.fixedPayments()
                let installments = try WalletStore.shared.installments()
                let loans = try WalletStore.shared.loanPayments()
                let oneTime = try WalletStore.shared.oneTimePayments()
                let exceptions = try WalletStore.shared.exceptionPayments()
                let savings = try WalletStore.shared.savingsGoals()
                let summary = try LocalSummaryBuilder.build(year: year, month: month, cycleStartDay: cycleStartDay)

                if preferences.incomeNotificationsEnabled {
                    processIncomeNotifications(incomes, now: now, preferences: preferences, scheduledPlans: &scheduledPlans, immediatePlans: &immediatePlans)
                }
                let dueExpenses = currentDueExpenses(fixed: fixed, installments: installments, loans: loans, oneTime: oneTime, exceptions: exceptions, now: now)
                processPaymentNotifications(dueExpenses, now: now, preferences: preferences, scheduledPlans: &scheduledPlans, immediatePlans: &immediatePlans)
                if preferences.budgetNotificationsEnabled {
                    processBudgetNotifications(summary, now: now, immediatePlans: &immediatePlans)
                }
                if preferences.savingsNotificationsEnabled {
                    processSavingsNotifications(savings, now: now, immediatePlans: &immediatePlans)
                }
            } else {
                processCariNotifications(
                    receivables: try WalletStore.shared.receivables(),
                    payables: try WalletStore.shared.payables(),
                    now: now,
                    preferences: preferences,
                    scheduledPlans: &scheduledPlans,
                    immediatePlans: &immediatePlans
                )
            }

            await replaceScheduledNotifications(with: scheduledPlans, for: mode)
            await deliverImmediateNotifications(immediatePlans, soundEnabled: preferences.soundEnabled)
        } catch {
            // Bildirim senkronizasyonu ana uygulama akışını engellememeli.
        }
    }

    private func processIncomeNotifications(
        _ incomes: [IncomeResponse],
        now: Date,
        preferences: WalletNotificationPreferences,
        scheduledPlans: inout [LocalNotificationPlan],
        immediatePlans: inout [LocalNotificationPlan]
    ) {
        let today = calendar.startOfDay(for: now)

        for income in incomes where income.category == "receivable" || income.category == "other" || income.category == "extra_irregular" {
            guard let expectedDate = income.expectedDate else { continue }
            let eventDate = calendar.startOfDay(for: expectedDate)
            let id = "income.\(income.id.uuidString).\(dayKey(eventDate))"
            let title = appLocalized("Para geldi")
            let message = appLocalized("%@ için %@ hesabına geldi.", income.name, money(income.amount))

            if eventDate > today {
                scheduledPlans.append(LocalNotificationPlan(
                    id: "wallet.scheduled.\(id)",
                    title: title,
                    body: message,
                    fireDate: notificationTime(on: eventDate, hour: preferences.reminderHour),
                    soundEnabled: preferences.soundEnabled
                ))
            } else if eventDate == today {
                let inserted = WalletNotificationStore.upsert(
                    id: id,
                    kind: .income,
                    title: title,
                    message: message,
                    createdAt: now
                )
                if inserted {
                    immediatePlans.append(immediatePlan(id: id, title: title, body: message, soundEnabled: preferences.soundEnabled))
                }
            }
        }
    }

    private func processPaymentNotifications(
        _ expenses: [DueExpense],
        now: Date,
        preferences: WalletNotificationPreferences,
        scheduledPlans: inout [LocalNotificationPlan],
        immediatePlans: inout [LocalNotificationPlan]
    ) {
        let today = calendar.startOfDay(for: now)
        let paidIDs = ExpensePaymentStore.paidIDs()

        for expense in expenses where !paidIDs.contains(expense.id) {
            let dueDay = calendar.startOfDay(for: expense.dueDate)
            let daysRemaining = calendar.dateComponents([.day], from: today, to: dueDay).day ?? 0

            if daysRemaining >= 0 {
                guard preferences.dueRemindersEnabled else { continue }
                for remaining in Set([preferences.reminderDaysBefore, 0]).sorted(by: >) {
                    guard let alertDay = calendar.date(byAdding: .day, value: -remaining, to: dueDay) else { continue }
                    let alertStart = calendar.startOfDay(for: alertDay)
                    guard alertStart >= today else { continue }

                    let label: String
                    switch remaining {
                    case 3: label = appLocalized("Son 3 gün")
                    case 2: label = appLocalized("Son 2 gün")
                    case 1: label = appLocalized("Son 1 gün")
                    case 0: label = appLocalized("Bugün son gün")
                    default: label = appLocalized("Son %lld gün", remaining)
                    }

                    let eventID = "payment.\(expense.id.uuidString).\(dayKey(dueDay)).\(remaining)"
                    let title = "\(label): \(ExpenseDisplayName.displayName(expense.name))"
                    let message = appLocalized("%@ tutarındaki ödemenin son tarihi %@.", money(expense.amount), shortDate(dueDay))

                    if alertStart == today {
                        let inserted = WalletNotificationStore.upsert(
                            id: eventID,
                            kind: .payment,
                            title: title,
                            message: message,
                            createdAt: now
                        )
                        if inserted {
                            immediatePlans.append(immediatePlan(id: eventID, title: title, body: message, soundEnabled: preferences.soundEnabled))
                        }
                    } else {
                        scheduledPlans.append(LocalNotificationPlan(
                            id: "wallet.scheduled.\(eventID)",
                            title: title,
                            body: message,
                            fireDate: notificationTime(on: alertStart, hour: preferences.reminderHour),
                            soundEnabled: preferences.soundEnabled
                        ))
                    }
                }
            } else {
                guard preferences.overdueRemindersEnabled else { continue }
                let overdueDays = abs(daysRemaining)
                let eventID = "overdue.\(expense.id.uuidString).\(dayKey(today))"
                let title = appLocalized("Ödenmemiş gider")
                let message = appLocalized(
                    "%@ ödemesi %lld gün gecikti. %@ henüz ödendi olarak işaretlenmedi.",
                    ExpenseDisplayName.displayName(expense.name),
                    overdueDays,
                    money(expense.amount)
                )
                let inserted = WalletNotificationStore.upsert(
                    id: eventID,
                    kind: .overdue,
                    title: title,
                    message: message,
                    createdAt: now
                )
                if inserted {
                    immediatePlans.append(immediatePlan(id: eventID, title: title, body: message, soundEnabled: preferences.soundEnabled))
                }
                scheduledPlans.append(dailyOverduePlan(
                    id: "wallet.daily.overdue.\(expense.id.uuidString)",
                    title: title,
                    body: message,
                    now: now,
                    preferences: preferences
                ))
            }
        }
    }

    private func processCariNotifications(
        receivables: [ReceivableResponse],
        payables: [PayableResponse],
        now: Date,
        preferences: WalletNotificationPreferences,
        scheduledPlans: inout [LocalNotificationPlan],
        immediatePlans: inout [LocalNotificationPlan]
    ) {
        let items = receivables.filter { !$0.isSettled && preferences.receivableNotificationsEnabled }.compactMap { item in
            item.dueDate.map { CariDueItem(id: item.id, name: item.counterpartyName, amount: item.remainingAmount, dueDate: $0, isReceivable: true) }
        } + payables.filter { !$0.isSettled && preferences.payableNotificationsEnabled }.compactMap { item in
            item.dueDate.map { CariDueItem(id: item.id, name: item.counterpartyName, amount: item.remainingAmount, dueDate: $0, isReceivable: false) }
        }
        let today = calendar.startOfDay(for: now)

        for item in items {
            let dueDay = calendar.startOfDay(for: item.dueDate)
            let daysRemaining = calendar.dateComponents([.day], from: today, to: dueDay).day ?? 0
            let type = item.isReceivable ? "Alacak" : "Borç"

            if daysRemaining >= 0 {
                guard preferences.dueRemindersEnabled else { continue }
                for remaining in Set([preferences.reminderDaysBefore, 0]).sorted(by: >) {
                    guard let alertDay = calendar.date(byAdding: .day, value: -remaining, to: dueDay) else { continue }
                    let alertStart = calendar.startOfDay(for: alertDay)
                    guard alertStart >= today else { continue }

                    let label: String
                    switch remaining {
                    case 3: label = appLocalized("Son 3 gün")
                    case 2: label = appLocalized("Son 2 gün")
                    case 1: label = appLocalized("Son 1 gün")
                    case 0: label = appLocalized("Bugün son gün")
                    default: label = appLocalized("Son %lld gün", remaining)
                    }
                    let eventID = "cari.\(item.isReceivable ? "receivable" : "payable").\(item.id.uuidString).\(dayKey(dueDay)).\(remaining)"
                    let title = appLocalized("%@: %@ vadesi", label, appLocalized(type))
                    let message = appLocalized("%@ için %@ tutarındaki %@ kaydının vadesi %@.", item.name, money(item.amount), appLocalized(type.lowercased()), shortDate(dueDay))

                    if alertStart == today {
                        let inserted = WalletNotificationStore.upsert(id: eventID, kind: .payment, title: title, message: message, createdAt: now, mode: .business)
                        if inserted { immediatePlans.append(immediatePlan(id: eventID, title: title, body: message, soundEnabled: preferences.soundEnabled)) }
                    } else {
                        scheduledPlans.append(LocalNotificationPlan(
                            id: "wallet.scheduled.\(eventID)",
                            title: title,
                            body: message,
                            fireDate: notificationTime(on: alertStart, hour: preferences.reminderHour),
                            soundEnabled: preferences.soundEnabled
                        ))
                    }
                }
            } else {
                guard preferences.overdueRemindersEnabled else { continue }
                let eventID = "cari.overdue.\(item.isReceivable ? "receivable" : "payable").\(item.id.uuidString).\(dayKey(today))"
                let title = appLocalized(item.isReceivable ? "Geciken alacak" : "Geciken borç")
                let message = appLocalized("%@ için %@ tutarındaki kayıt %lld gün gecikti.", item.name, money(item.amount), abs(daysRemaining))
                let inserted = WalletNotificationStore.upsert(id: eventID, kind: .overdue, title: title, message: message, createdAt: now, mode: .business)
                if inserted { immediatePlans.append(immediatePlan(id: eventID, title: title, body: message, soundEnabled: preferences.soundEnabled)) }
                scheduledPlans.append(dailyOverduePlan(
                    id: "wallet.daily.cari.overdue.\(item.isReceivable ? "receivable" : "payable").\(item.id.uuidString)",
                    title: title,
                    body: message,
                    now: now,
                    preferences: preferences
                ))
            }
        }
    }

    private func processBudgetNotifications(
        _ summary: MonthSummaryResponse,
        now: Date,
        immediatePlans: inout [LocalNotificationPlan]
    ) {
        guard summary.totalIncome > 0 else { return }

        let monthKey = String(format: "%04d-%02d", summary.year, summary.month)
        let skippedNames = SavingsSkipStore.skippedNames(for: monthKey)
        let skippedSavings = summary.expenseBreakdown
            .filter { $0.category == "savings_goal" && skippedNames.contains($0.name) }
            .reduce(0) { $0 + $1.amount }
        let expenses = max(0, summary.totalExpenses - skippedSavings)
        let ratio = expenses / summary.totalIncome

        if ratio >= 0.8 {
            addImmediateEvent(
                id: "budget.\(monthKey).80",
                kind: .budget,
                title: appLocalized("Bütçenin %80'i kullanıldı"),
                message: appLocalized("Bu ayki giderlerin %@ oldu. Aylık gelirinin %80'ini giderlerde kullandın.", money(expenses)),
                now: now,
                plans: &immediatePlans
            )
        }

        if ratio >= 1.0 {
            addImmediateEvent(
                id: "budget.\(monthKey).100",
                kind: .budget,
                title: appLocalized("Gelir bütçesi tükendi"),
                message: appLocalized("Bu ayki giderlerin toplam gelirinin %100'üne ulaştı."),
                now: now,
                plans: &immediatePlans
            )
        }

        if expenses > summary.totalIncome {
            addImmediateEvent(
                id: "budget.\(monthKey).negative",
                kind: .budget,
                title: appLocalized("Bakiye eksiye düştü"),
                message: appLocalized("Giderlerin gelirini %@ aştı.", money(expenses - summary.totalIncome)),
                now: now,
                plans: &immediatePlans
            )
        }
    }

    private func processSavingsNotifications(
        _ goals: [SavingsGoalResponse],
        now: Date,
        immediatePlans: inout [LocalNotificationPlan]
    ) {
        for goal in goals {
            guard let totalTarget = goal.totalTarget,
                  totalTarget > 0,
                  goal.progress >= 1
            else {
                continue
            }

            addImmediateEvent(
                id: "savings.\(goal.id.uuidString).completed",
                kind: .savings,
                title: appLocalized("Birikim hedefine ulaşıldı"),
                message: appLocalized("%@ için belirlediğin %@ hedefi tamamlandı.", goal.name, money(totalTarget)),
                now: now,
                plans: &immediatePlans
            )
        }
    }

    private func addImmediateEvent(
        id: String,
        kind: WalletNotificationKind,
        title: String,
        message: String,
        now: Date,
        plans: inout [LocalNotificationPlan]
    ) {
        let inserted = WalletNotificationStore.upsert(
            id: id,
            kind: kind,
            title: title,
            message: message,
            createdAt: now
        )
        if inserted {
            plans.append(immediatePlan(id: id, title: title, body: message))
        }
    }

    private func currentDueExpenses(
        fixed: [FixedPaymentResponse],
        installments: [InstallmentResponse],
        loans: [LoanPaymentResponse],
        oneTime: [OneTimePaymentResponse],
        exceptions: [ExceptionPaymentResponse],
        now: Date
    ) -> [DueExpense] {
        var result: [DueExpense] = []
        let monthStart = startOfMonth(now)
        let monthEnd = calendar.date(byAdding: .month, value: 1, to: monthStart) ?? now

        for item in fixed {
            guard let configuredDueDate = item.dueDate,
                  let dueDate = monthlyDate(day: calendar.component(.day, from: configuredDueDate), inMonthOf: now),
                  dueDate >= calendar.startOfDay(for: configuredDueDate),
                  item.startDate < monthEnd,
                  item.endDate == nil || item.endDate! >= monthStart
            else {
                continue
            }
            result.append(DueExpense(id: item.id, name: item.name, amount: item.amount, dueDate: dueDate))
        }

        for item in installments {
            guard let configuredDueDate = item.dueDate,
                  let dueDate = monthlyDate(day: calendar.component(.day, from: configuredDueDate), inMonthOf: now),
                  dueDate >= calendar.startOfDay(for: configuredDueDate),
                  isActive(startMonth: item.startMonth, installmentCount: item.installmentCount, on: dueDate)
            else {
                continue
            }
            result.append(DueExpense(id: item.id, name: item.name, amount: item.monthlyAmount, dueDate: dueDate))
        }

        for item in loans {
            guard let configuredDueDate = item.dueDate,
                  let dueDate = monthlyDate(day: calendar.component(.day, from: configuredDueDate), inMonthOf: now),
                  dueDate >= calendar.startOfDay(for: configuredDueDate),
                  isActive(startMonth: item.startMonth, installmentCount: item.installmentCount, on: dueDate)
            else {
                continue
            }
            result.append(DueExpense(id: item.id, name: item.name, amount: item.monthlyAmount, dueDate: dueDate))
        }

        for item in oneTime {
            guard let dueDate = item.dueDate, dueDate < monthEnd else { continue }
            result.append(DueExpense(id: item.id, name: item.name, amount: item.amount, dueDate: dueDate))
        }

        for item in exceptions {
            guard let dueDate = item.dueDate, dueDate < monthEnd else { continue }
            result.append(DueExpense(id: item.id, name: item.name, amount: item.amount, dueDate: dueDate))
        }

        return result
    }

    private func isActive(startMonth: Date, installmentCount: Int, on date: Date) -> Bool {
        let start = startOfMonth(startMonth)
        guard let end = calendar.date(byAdding: .month, value: installmentCount, to: start) else { return false }
        return date >= start && date < end
    }

    private func replaceScheduledNotifications(with plans: [LocalNotificationPlan], for mode: AppAccountMode) async {
        let legacyKey = "walletScheduledNotificationIDs"
        if let legacyIDs = UserDefaults.standard.stringArray(forKey: legacyKey) {
            center.removePendingNotificationRequests(withIdentifiers: legacyIDs)
            UserDefaults.standard.removeObject(forKey: legacyKey)
        }
        let key = scheduledIDsKey(for: mode)
        let previousIDs = UserDefaults.standard.stringArray(forKey: key) ?? []
        center.removePendingNotificationRequests(withIdentifiers: previousIDs)

        let futurePlans = plans
            .filter { $0.fireDate > Date() }
            .sorted { $0.fireDate < $1.fireDate }
            .prefix(60)
        var identifiers: [String] = []

        for plan in futurePlans {
            let content = UNMutableNotificationContent()
            content.title = plan.title
            content.body = plan.body
            content.sound = plan.soundEnabled ? .default : nil

            let components = calendar.dateComponents(
                plan.repeatsDaily ? [.hour, .minute] : [.year, .month, .day, .hour, .minute],
                from: plan.fireDate
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: plan.repeatsDaily)
            let request = UNNotificationRequest(identifier: plan.id, content: content, trigger: trigger)
            if (try? await center.add(request)) != nil {
                identifiers.append(plan.id)
            }
        }

        UserDefaults.standard.set(identifiers, forKey: key)
    }

    private func deliverImmediateNotifications(_ plans: [LocalNotificationPlan], soundEnabled: Bool) async {
        for plan in plans {
            let content = UNMutableNotificationContent()
            content.title = plan.title
            content.body = plan.body
            content.sound = soundEnabled ? .default : nil
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
            let request = UNNotificationRequest(identifier: plan.id, content: content, trigger: trigger)
            try? await center.add(request)
        }
    }

    private func immediatePlan(id: String, title: String, body: String, soundEnabled: Bool = true) -> LocalNotificationPlan {
        LocalNotificationPlan(
            id: "wallet.immediate.\(id)",
            title: title,
            body: body,
            fireDate: Date().addingTimeInterval(1),
            soundEnabled: soundEnabled
        )
    }

    private func dailyOverduePlan(
        id: String,
        title: String,
        body: String,
        now: Date,
        preferences: WalletNotificationPreferences
    ) -> LocalNotificationPlan {
        var firstFire = notificationTime(on: now, hour: preferences.reminderHour)
        if firstFire <= now {
            firstFire = calendar.date(byAdding: .day, value: 1, to: firstFire) ?? now.addingTimeInterval(86_400)
        }
        return LocalNotificationPlan(
            id: id,
            title: title,
            body: body,
            fireDate: firstFire,
            repeatsDaily: true,
            soundEnabled: preferences.soundEnabled
        )
    }

    private func startOfMonth(_ date: Date) -> Date {
        let components = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: components) ?? date
    }

    private func monthlyDate(day: Int, inMonthOf date: Date) -> Date? {
        let components = calendar.dateComponents([.year, .month], from: date)
        guard let year = components.year,
              let month = components.month,
              let firstDay = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let range = calendar.range(of: .day, in: .month, for: firstDay)
        else {
            return nil
        }
        return calendar.date(from: DateComponents(year: year, month: month, day: min(day, range.count)))
    }

    private func notificationTime(on date: Date, hour: Int) -> Date {
        calendar.date(bySettingHour: hour, minute: 0, second: 0, of: date) ?? date
    }

    private func dayKey(_ date: Date) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }

    private func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year().locale(currentAppLocale))
    }

    private func money(_ amount: Double) -> String {
        appMoneyFormatted(amount)
    }
}

final class WalletNotificationAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .badge])
    }
}

struct WalletNotificationSettingsView: View {
    let mode: AppAccountMode
    @Environment(\.dismiss) private var dismiss
    @State private var preferences: WalletNotificationPreferences
    @State private var authorizationStatus: UNAuthorizationStatus = .notDetermined

    init(mode: AppAccountMode) {
        self.mode = mode
        _preferences = State(initialValue: WalletNotificationPreferencesStore.load(for: mode))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PremiumBackground()

                ScrollView {
                    VStack(spacing: 18) {
                        settingsSection(title: mode == .personal ? "BİREYSEL BİLDİRİMLER" : "CARİ BİLDİRİMLER") {
                            preferenceToggle(
                                "Bildirimlere İzin Ver",
                                subtitle: "Bu hesap türüne ait tüm hatırlatmaları açar veya kapatır.",
                                isOn: $preferences.isEnabled,
                                icon: "bell.fill",
                                color: .brandSecondary
                            )
                        }

                        if preferences.isEnabled {
                            settingsSection(title: "HATIRLATMA PLANI") {
                                preferenceToggle(
                                    "Yaklaşan Vade Hatırlatmaları",
                                    subtitle: "Vade yaklaşırken ve vade gününde haber verir.",
                                    isOn: $preferences.dueRemindersEnabled,
                                    icon: "calendar.badge.clock",
                                    color: .orange
                                )

                                if preferences.dueRemindersEnabled {
                                    preferencePicker(
                                        title: "İlk Hatırlatma",
                                        icon: "clock.arrow.circlepath",
                                        selection: $preferences.reminderDaysBefore,
                                        values: [0, 1, 3, 7],
                                        label: { $0 == 0 ? appLocalized("Vade günü") : appLocalized("%lld gün önce", $0) }
                                    )
                                }

                                preferencePicker(
                                    title: "Bildirim Saati",
                                    icon: "clock.fill",
                                    selection: $preferences.reminderHour,
                                    values: [8, 9, 12, 18, 20],
                                    label: { String(format: "%02d:00", $0) }
                                )

                                preferenceToggle(
                                    "Geciken Kayıtları Her Gün Hatırlat",
                                    subtitle: "Kayıt kapatılana kadar seçtiğin saatte tekrarlar.",
                                    isOn: $preferences.overdueRemindersEnabled,
                                    icon: "exclamationmark.triangle.fill",
                                    color: .red
                                )

                                preferenceToggle(
                                    "Bildirim Sesi",
                                    subtitle: "Uyarılar geldiğinde ses çalar.",
                                    isOn: $preferences.soundEnabled,
                                    icon: preferences.soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill",
                                    color: .purple
                                )
                            }

                            if mode == .business {
                                settingsSection(title: "CARİ KAYIT TÜRLERİ") {
                                    preferenceToggle(
                                        "Alacak Bildirimleri",
                                        subtitle: "Yaklaşan ve geciken alacakları bildirir.",
                                        isOn: $preferences.receivableNotificationsEnabled,
                                        icon: "arrow.down.circle.fill",
                                        color: .brandSecondary
                                    )
                                    preferenceToggle(
                                        "Borç Bildirimleri",
                                        subtitle: "Yaklaşan ve geciken borçları bildirir.",
                                        isOn: $preferences.payableNotificationsEnabled,
                                        icon: "arrow.up.circle.fill",
                                        color: .red
                                    )
                                }
                            } else {
                                settingsSection(title: "BİREYSEL UYARI TÜRLERİ") {
                                    preferenceToggle("Gelir Bildirimleri", subtitle: "Beklenen gelir tarihlerini bildirir.", isOn: $preferences.incomeNotificationsEnabled, icon: "arrow.down.circle.fill", color: .brandSecondary)
                                    preferenceToggle("Bütçe Uyarıları", subtitle: "Bütçe kullanım eşiklerini bildirir.", isOn: $preferences.budgetNotificationsEnabled, icon: "chart.pie.fill", color: .yellow)
                                    preferenceToggle("Birikim Hedefleri", subtitle: "Tamamlanan hedefleri bildirir.", isOn: $preferences.savingsNotificationsEnabled, icon: "target", color: .purple)
                                }
                            }
                        }

                        settingsSection(title: "SİSTEM İZNİ") {
                            HStack(spacing: 12) {
                                Image(systemName: authorizationIcon)
                                    .foregroundStyle(authorizationColor)
                                    .frame(width: 30)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("iPhone Bildirim İzni")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(Color.brandText)
                                    Text(appLocalized(authorizationText))
                                        .font(.caption)
                                        .foregroundStyle(Color.brandText.opacity(0.5))
                                }
                                Spacer()
                                Button {
                                    handleAuthorizationButton()
                                } label: {
                                    Text(appLocalized(authorizationStatus == .notDetermined ? "İzin Ver" : "Ayarları Aç"))
                                }
                                .font(.caption.bold())
                                .foregroundStyle(Color.brandSecondary)
                            }
                            .padding(16)
                            .background(Color.brandCard)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Bildirim Tercihleri")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bitti") { dismiss() }
                }
            }
        }
        .task { await loadAuthorizationStatus() }
        .onChange(of: preferences) { _, newValue in
            WalletNotificationPreferencesStore.save(newValue, for: mode)
        }
    }

    private func settingsSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LocalizedStringKey(title))
                .font(.caption.bold())
                .foregroundStyle(Color.brandText.opacity(0.5))
            content()
        }
    }

    private func preferenceToggle(
        _ title: String,
        subtitle: String,
        isOn: Binding<Bool>,
        icon: String,
        color: Color
    ) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundStyle(color)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 3) {
                    Text(LocalizedStringKey(title))
                        .font(.subheadline.bold())
                        .foregroundStyle(Color.brandText)
                    Text(LocalizedStringKey(subtitle))
                        .font(.caption)
                        .foregroundStyle(Color.brandText.opacity(0.45))
                }
            }
        }
        .tint(Color.brandSecondary)
        .padding(16)
        .background(Color.brandCard)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func preferencePicker(
        title: String,
        icon: String,
        selection: Binding<Int>,
        values: [Int],
        label: @escaping (Int) -> String
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(Color.orange)
                .frame(width: 30)
            Text(LocalizedStringKey(title))
                .font(.subheadline.bold())
                .foregroundStyle(Color.brandText)
            Spacer()
            Picker(title, selection: selection) {
                ForEach(values, id: \.self) { value in
                    Text(label(value)).tag(value)
                }
            }
            .labelsHidden()
            .tint(Color.brandSecondary)
            .accessibilityLabel(Text(LocalizedStringKey(title)))
        }
        .padding(16)
        .background(Color.brandCard)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var authorizationText: String {
        switch authorizationStatus {
        case .authorized, .provisional, .ephemeral: return "Bildirimler sistem tarafından açık."
        case .denied: return "Kapalı. iPhone Ayarları'ndan izin vermelisin."
        case .notDetermined: return "Henüz bildirim izni seçilmedi."
        @unknown default: return "Bildirim izni durumu bilinmiyor."
        }
    }

    private var authorizationIcon: String {
        authorizationStatus == .denied ? "bell.slash.fill" : "bell.badge.fill"
    }

    private var authorizationColor: Color {
        authorizationStatus == .denied ? .red : .brandSecondary
    }

    private func loadAuthorizationStatus() async {
        authorizationStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private func handleAuthorizationButton() {
        if authorizationStatus == .notDetermined {
            Task {
                _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
                await loadAuthorizationStatus()
            }
        } else if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

struct WalletNotificationsView: View {
    @ObservedObject var viewModel: WalletNotificationViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                PremiumBackground()

                if viewModel.items.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "bell.slash.fill")
                            .font(.largeTitle)
                            .foregroundColor(.brandText.opacity(0.3))
                        Text(appLocalized(viewModel.mode == .personal ? "Yeni bireysel bildirimin yok" : "Yeni ticari bildirimin yok"))
                            .foregroundColor(.brandText.opacity(0.6))
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(viewModel.items) { item in
                                notificationRow(item)
                            }
                        }
                        .padding(20)
                    }
                }
            }
            .navigationTitle(appLocalized(viewModel.mode == .personal ? "Bireysel Bildirimler" : "Ticari Bildirimler"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandBackground, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { dismiss() }
                }
                if !viewModel.items.isEmpty {
                    ToolbarItem(placement: .confirmationAction) {
                        Menu {
                            Button("Tümünü okundu say") { viewModel.markAllRead() }
                            Button("Tümünü temizle", role: .destructive) { viewModel.clear() }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                }
            }
        }
        .onAppear {
            viewModel.markAllRead()
        }
        .onDisappear {
            viewModel.markAllRead()
        }
    }

    private func notificationRow(_ item: WalletNotificationItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon(for: item.kind))
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(color(for: item.kind))
                .frame(width: 34, height: 34)
                .background(color(for: item.kind).opacity(0.14))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(item.title)
                        .font(.subheadline.bold())
                        .foregroundColor(.brandText)
                    Spacer()
                    if !item.isRead {
                        Circle()
                            .fill(Color.brandSecondary)
                            .frame(width: 7, height: 7)
                    }
                }

                Text(item.message)
                    .font(.caption)
                    .foregroundColor(.brandText.opacity(0.58))

                Text(item.createdAt.appFormatted(dateStyle: .medium, timeStyle: .short))
                    .font(.caption2)
                    .foregroundColor(.brandText.opacity(0.3))
            }
        }
        .padding(12)
        .background(item.isRead ? Color.brandCard.opacity(0.72) : Color.brandCard)
        .cornerRadius(14)
    }

    private func icon(for kind: WalletNotificationKind) -> String {
        switch kind {
        case .income: return "arrow.down.circle.fill"
        case .payment: return "clock.badge.exclamationmark.fill"
        case .overdue: return "exclamationmark.triangle.fill"
        case .budget: return "chart.pie.fill"
        case .savings: return "target"
        }
    }

    private func color(for kind: WalletNotificationKind) -> Color {
        switch kind {
        case .income, .savings: return .brandSecondary
        case .payment: return .orange
        case .overdue: return .red
        case .budget: return .yellow
        }
    }
}
