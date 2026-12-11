import Foundation
import Combine

@MainActor
class PayableViewModel: ObservableObject {
    @Published var payables: [PayableResponse] = []
    @Published var payments: [CariSettlementResponse] = []
    @Published var customers: [CustomerRecord] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    func loadPayables() async {
        isLoading = true
        errorMessage = nil
        do {
            let loaded = try WalletStore.shared.payables()
            payables = loaded.sorted { (($0.dueDate ?? $0.date)) < (($1.dueDate ?? $1.date)) }
            payments = try WalletStore.shared.payablePayments()
            customers = try WalletStore.shared.customers()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    var groupedByCounterparty: [(name: String, items: [PayableResponse], total: Double)] {
        let groups = Dictionary(grouping: payables, by: { $0.counterpartyName })
        return groups.map { key, items in
            (name: key, items: items, total: items.reduce(0) { $0 + $1.remainingAmount })
        }
        .sorted { $0.total != $1.total ? $0.total > $1.total : $0.name < $1.name }
    }

    @discardableResult
    func addPayable(counterpartyName: String, amount: Double, date: Date, dueDate: Date?, note: String?, isSettled: Bool = false, paymentMethod: CariPaymentMethod = .cash) async -> Bool {
        do {
            _ = try WalletStore.shared.addCustomer(name: counterpartyName, phoneNumber: nil)
            _ = try WalletStore.shared.addPayable(CreatePayableRequest(counterpartyName: counterpartyName, amount: amount, date: date, dueDate: dueDate, note: note, isSettled: isSettled, paymentMethod: paymentMethod, remainingAmount: isSettled ? 0 : amount))
            await loadPayables()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func updatePayable(id: UUID, counterpartyName: String, amount: Double, date: Date, dueDate: Date?, note: String?, isSettled: Bool, paymentMethod: CariPaymentMethod? = nil, remainingAmount: Double? = nil) async -> Bool {
        do {
            _ = try WalletStore.shared.updatePayable(id: id, value: CreatePayableRequest(counterpartyName: counterpartyName, amount: amount, date: date, dueDate: dueDate, note: note, isSettled: isSettled, paymentMethod: paymentMethod, remainingAmount: isSettled ? 0 : (remainingAmount ?? amount)))
            await loadPayables()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func toggleSettled(_ item: PayableResponse) async {
        await updatePayable(id: item.id, counterpartyName: item.counterpartyName, amount: item.amount, date: item.date, dueDate: item.dueDate, note: item.note, isSettled: !item.isSettled, paymentMethod: item.paymentMethod, remainingAmount: item.isSettled ? item.amount : 0)
    }

    @discardableResult
    func addPayment(counterpartyName: String, amount: Double, date: Date, paymentMethod: CariPaymentMethod, note: String?) async -> Bool {
        do {
            _ = try WalletStore.shared.addPayablePayment(CariSettlementRequest(counterpartyName: counterpartyName, amount: amount, date: date, paymentMethod: paymentMethod, note: note))
            await loadPayables()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func updatePayment(id: UUID, counterpartyName: String, customerID: UUID?, amount: Double, date: Date, paymentMethod: CariPaymentMethod, note: String?) async -> Bool {
        do {
            _ = try WalletStore.shared.updatePayablePayment(
                id: id,
                value: CariSettlementRequest(counterpartyName: counterpartyName, customerID: customerID, amount: amount, date: date, paymentMethod: paymentMethod, note: note)
            )
            await loadPayables()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func deletePayment(id: UUID) async -> Bool {
        do {
            try WalletStore.shared.deletePayablePayment(id: id)
            await loadPayables()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func deletePayable(id: UUID) async {
        do {
            try WalletStore.shared.delete(.payable, id: id)
            payables.removeAll { $0.id == id }
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
