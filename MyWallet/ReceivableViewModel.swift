import Foundation
import Combine

@MainActor
class ReceivableViewModel: ObservableObject {
    @Published var receivables: [ReceivableResponse] = []
    @Published var collections: [CariSettlementResponse] = []
    @Published var customers: [CustomerRecord] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    func loadReceivables() async {
        isLoading = true
        errorMessage = nil
        do {
            let loaded = try WalletStore.shared.receivables()
            receivables = loaded.sorted { (($0.dueDate ?? $0.date)) < (($1.dueDate ?? $1.date)) }
            collections = try WalletStore.shared.receivableCollections()
            customers = try WalletStore.shared.customers()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    var groupedByCounterparty: [(name: String, items: [ReceivableResponse], total: Double)] {
        let groups = Dictionary(grouping: receivables, by: { $0.counterpartyName })
        return groups.map { key, items in
            (name: key, items: items, total: items.reduce(0) { $0 + $1.remainingAmount })
        }
        .sorted { $0.total != $1.total ? $0.total > $1.total : $0.name < $1.name }
    }

    @discardableResult
    func addReceivable(counterpartyName: String, amount: Double, date: Date, dueDate: Date?, note: String?, isSettled: Bool = false, paymentMethod: CariPaymentMethod = .cash) async -> Bool {
        do {
            _ = try WalletStore.shared.addCustomer(name: counterpartyName, phoneNumber: nil)
            _ = try WalletStore.shared.addReceivable(CreateReceivableRequest(counterpartyName: counterpartyName, amount: amount, date: date, dueDate: dueDate, note: note, isSettled: isSettled, paymentMethod: paymentMethod, remainingAmount: isSettled ? 0 : amount))
            await loadReceivables()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func updateReceivable(id: UUID, counterpartyName: String, amount: Double, date: Date, dueDate: Date?, note: String?, isSettled: Bool, paymentMethod: CariPaymentMethod? = nil, remainingAmount: Double? = nil) async -> Bool {
        do {
            _ = try WalletStore.shared.updateReceivable(id: id, value: CreateReceivableRequest(counterpartyName: counterpartyName, amount: amount, date: date, dueDate: dueDate, note: note, isSettled: isSettled, paymentMethod: paymentMethod, remainingAmount: isSettled ? 0 : (remainingAmount ?? amount)))
            await loadReceivables()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func toggleSettled(_ item: ReceivableResponse) async {
        await updateReceivable(id: item.id, counterpartyName: item.counterpartyName, amount: item.amount, date: item.date, dueDate: item.dueDate, note: item.note, isSettled: !item.isSettled, paymentMethod: item.paymentMethod, remainingAmount: item.isSettled ? item.amount : 0)
    }

    @discardableResult
    func addCollection(counterpartyName: String, amount: Double, date: Date, paymentMethod: CariPaymentMethod, note: String?) async -> Bool {
        do {
            _ = try WalletStore.shared.addReceivableCollection(CariSettlementRequest(counterpartyName: counterpartyName, amount: amount, date: date, paymentMethod: paymentMethod, note: note))
            await loadReceivables()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func updateCollection(id: UUID, counterpartyName: String, customerID: UUID?, amount: Double, date: Date, paymentMethod: CariPaymentMethod, note: String?) async -> Bool {
        do {
            _ = try WalletStore.shared.updateReceivableCollection(
                id: id,
                value: CariSettlementRequest(counterpartyName: counterpartyName, customerID: customerID, amount: amount, date: date, paymentMethod: paymentMethod, note: note)
            )
            await loadReceivables()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func deleteCollection(id: UUID) async -> Bool {
        do {
            try WalletStore.shared.deleteReceivableCollection(id: id)
            await loadReceivables()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func deleteReceivable(id: UUID) async {
        do {
            try WalletStore.shared.delete(.receivable, id: id)
            receivables.removeAll { $0.id == id }
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
