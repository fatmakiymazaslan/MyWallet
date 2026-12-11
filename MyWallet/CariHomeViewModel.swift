import Foundation
import Combine

struct CariUpcomingItem: Identifiable {
    let id: UUID
    let name: String
    let amount: Double
    let dueDate: Date
    let isReceivable: Bool
}

struct CounterpartyBalance: Identifiable {
    var name: String
    var totalReceivable: Double = 0
    var totalPayable: Double = 0
    var id: String { name }
    var netBalance: Double { totalReceivable - totalPayable }

}

@MainActor
class CariHomeViewModel: ObservableObject {
    @Published var receivables: [ReceivableResponse] = []
    @Published var payables: [PayableResponse] = []
    @Published var collections: [CariSettlementResponse] = []
    @Published var payments: [CariSettlementResponse] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    func loadAll() async {
        isLoading = true
        errorMessage = nil
        do {
            receivables = try WalletStore.shared.receivables()
            payables = try WalletStore.shared.payables()
            collections = try WalletStore.shared.receivableCollections()
            payments = try WalletStore.shared.payablePayments()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    var totalReceivable: Double {
        receivables.reduce(0) { $0 + $1.remainingAmount }
    }

    var totalPayable: Double {
        payables.reduce(0) { $0 + $1.remainingAmount }
    }

    var netBalance: Double { totalReceivable - totalPayable }

    var hasAnyData: Bool {
        !receivables.isEmpty || !payables.isEmpty || !collections.isEmpty || !payments.isEmpty
    }

    var earliestRecordDate: Date? {
        let dates = receivables.map(\.date)
            + payables.map(\.date)
            + collections.map(\.date)
            + payments.map(\.date)
        return dates.min()
    }

    var upcomingItems: [CariUpcomingItem] {
        let receivableItems = receivables.filter { !$0.isSettled }.compactMap { item -> CariUpcomingItem? in
            guard let due = item.dueDate else { return nil }
            return CariUpcomingItem(id: item.id, name: item.counterpartyName, amount: item.remainingAmount, dueDate: due, isReceivable: true)
        }
        let payableItems = payables.filter { !$0.isSettled }.compactMap { item -> CariUpcomingItem? in
            guard let due = item.dueDate else { return nil }
            return CariUpcomingItem(id: item.id, name: item.counterpartyName, amount: item.remainingAmount, dueDate: due, isReceivable: false)
        }
        return (receivableItems + payableItems).sorted { $0.dueDate < $1.dueDate }
    }

    var overdueItems: [CariUpcomingItem] {
        let today = Calendar.current.startOfDay(for: Date())
        return upcomingItems.filter {
            Calendar.current.startOfDay(for: $0.dueDate) < today
        }
    }

    func upcomingItems(for month: Date) -> [CariUpcomingItem] {
        guard let interval = Calendar.current.dateInterval(of: .month, for: month) else { return [] }
        let today = Calendar.current.startOfDay(for: Date())
        return upcomingItems.filter {
            let dueDay = Calendar.current.startOfDay(for: $0.dueDate)
            return dueDay >= today && dueDay < interval.end
        }
    }

    func monthlyNewReceivable(for month: Date) -> Double {
        sum(receivables, date: \.date, amount: \.amount, in: month)
    }

    func monthlyNewPayable(for month: Date) -> Double {
        sum(payables, date: \.date, amount: \.amount, in: month)
    }

    func monthlyCollections(for month: Date) -> Double {
        sum(collections, date: \.date, amount: \.amount, in: month)
    }

    func monthlyPayments(for month: Date) -> Double {
        sum(payments, date: \.date, amount: \.amount, in: month)
    }

    func monthHasActivity(_ month: Date) -> Bool {
        guard let interval = Calendar.current.dateInterval(of: .month, for: month) else { return false }
        return receivables.contains { interval.contains($0.date) }
            || payables.contains { interval.contains($0.date) }
            || collections.contains { interval.contains($0.date) }
            || payments.contains { interval.contains($0.date) }
    }

    private func sum<Item>(
        _ items: [Item],
        date: KeyPath<Item, Date>,
        amount: KeyPath<Item, Double>,
        in month: Date
    ) -> Double {
        guard let interval = Calendar.current.dateInterval(of: .month, for: month) else { return 0 }
        return items.filter { interval.contains($0[keyPath: date]) }
            .reduce(0) { $0 + $1[keyPath: amount] }
    }

    var dueWithinSevenDaysCount: Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard let end = calendar.date(byAdding: .day, value: 7, to: today) else { return 0 }
        return upcomingItems.filter {
            let day = calendar.startOfDay(for: $0.dueDate)
            return day >= today && day <= end
        }.count
    }

    var counterpartyBalances: [CounterpartyBalance] {
        var map: [String: CounterpartyBalance] = [:]
        for item in receivables where !item.isSettled {
            map[item.counterpartyName, default: CounterpartyBalance(name: item.counterpartyName)].totalReceivable += item.remainingAmount
        }
        for item in payables where !item.isSettled {
            map[item.counterpartyName, default: CounterpartyBalance(name: item.counterpartyName)].totalPayable += item.remainingAmount
        }
        return map.values.sorted { abs($0.netBalance) > abs($1.netBalance) }
    }
}
