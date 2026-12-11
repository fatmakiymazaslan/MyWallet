import Foundation
import Combine

@MainActor
class ExpenseViewModel: ObservableObject {
    @Published var fixedPayments: [FixedPaymentResponse] = []
    @Published var installments: [InstallmentResponse] = []
    @Published var loanPayments: [LoanPaymentResponse] = []
    @Published var oneTimePayments: [OneTimePaymentResponse] = []
    @Published var exceptionPayments: [ExceptionPaymentResponse] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    func loadAll() async {
        isLoading = true
        errorMessage = nil
        do {
            fixedPayments = try WalletStore.shared.fixedPayments()
            installments = try WalletStore.shared.installments()
            loanPayments = try WalletStore.shared.loanPayments()
            oneTimePayments = try WalletStore.shared.oneTimePayments()
            exceptionPayments = try WalletStore.shared.exceptionPayments()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    func monthlyTotal(for category: ExpenseCategory) -> Double {
        switch category {
        case .fixed:
            return fixedPayments
                .filter { !ExpenseDisplayName.isBill($0.name) }
                .reduce(0) { $0 + $1.amount }
        case .bill:
            return currentBillPayments
                .reduce(0) { $0 + $1.amount }
        case .installment:
            return installments.reduce(0) { $0 + $1.monthlyAmount }
        case .loan:
            return loanPayments.reduce(0) { $0 + $1.monthlyAmount }
        case .oneTime:
            return oneTimePayments.reduce(0) { $0 + $1.amount }
        case .exception:
            return exceptionPayments.reduce(0) { $0 + $1.amount }
        }
    }

    var currentBillPayments: [FixedPaymentResponse] {
        let calendar = Calendar.current
        let now = Date()
        let components = calendar.dateComponents([.year, .month], from: now)
        guard let monthStart = calendar.date(from: components),
              let nextMonth = calendar.date(byAdding: .month, value: 1, to: monthStart)
        else {
            return []
        }

        return fixedPayments.filter {
            ExpenseDisplayName.isBill($0.name)
                && $0.startDate < nextMonth
                && ($0.endDate == nil || $0.endDate! >= monthStart)
        }
    }

    func addFixedPayment(name: String, amount: Double, startDate: Date, endDate: Date?, dueDate: Date?) async -> Bool {
        do {
            let item = try WalletStore.shared.addFixedPayment(CreateFixedPaymentRequest(name: name, amount: amount, startDate: startDate, endDate: endDate, dueDate: dueDate))
            fixedPayments.append(item)
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func addBillPayment(name: String, amount: Double, startDate: Date, endDate: Date?, dueDate: Date?) async -> Bool {
        await addFixedPayment(
            name: ExpenseDisplayName.storedBillName(name),
            amount: amount,
            startDate: startDate,
            endDate: endDate,
            dueDate: dueDate
        )
    }

    func addInstallment(name: String, totalAmount: Double, interestRate: Double?, installmentCount: Int, startMonth: Date, dueDate: Date?) async -> Bool {
        do {
            let item = try WalletStore.shared.addInstallment(CreateInstallmentRequest(name: name, totalAmount: totalAmount, interestRate: interestRate, installmentCount: installmentCount, startMonth: startMonth, dueDate: dueDate))
            installments.append(item)
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func addLoanPayment(name: String, totalDebt: Double, monthlyAmount: Double, interestRate: Double?, installmentCount: Int, startMonth: Date, dueDate: Date?) async -> Bool {
        do {
            let item = try WalletStore.shared.addLoanPayment(CreateLoanPaymentRequest(name: name, totalDebt: totalDebt, monthlyAmount: monthlyAmount, interestRate: interestRate, installmentCount: installmentCount, startMonth: startMonth, dueDate: dueDate))
            loanPayments.append(item)
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func addOneTimePayment(name: String, amount: Double, date: Date, dueDate: Date?) async -> Bool {
        do {
            let item = try WalletStore.shared.addOneTimePayment(CreateOneTimePaymentRequest(name: name, amount: amount, date: date, dueDate: dueDate))
            oneTimePayments.append(item)
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func addExceptionPayment(name: String, amount: Double, startDate: Date, endDate: Date, dueDate: Date?) async -> Bool {
        do {
            let item = try WalletStore.shared.addExceptionPayment(CreateExceptionPaymentRequest(name: name, amount: amount, startDate: startDate, endDate: endDate, dueDate: dueDate))
            exceptionPayments.append(item)
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func updateFixedPayment(id: UUID, name: String, amount: Double, startDate: Date, endDate: Date?, dueDate: Date?) async -> Bool {
        await update {
            _ = try WalletStore.shared.updateFixedPayment(id: id, value: CreateFixedPaymentRequest(name: name, amount: amount, startDate: startDate, endDate: endDate, dueDate: dueDate))
        }
    }

    func updateBillPayment(id: UUID, name: String, amount: Double, startDate: Date, endDate: Date?, dueDate: Date?) async -> Bool {
        await updateFixedPayment(id: id, name: ExpenseDisplayName.storedBillName(name), amount: amount, startDate: startDate, endDate: endDate, dueDate: dueDate)
    }

    func updateInstallment(id: UUID, name: String, totalAmount: Double, interestRate: Double?, installmentCount: Int, startMonth: Date, dueDate: Date?) async -> Bool {
        await update {
            _ = try WalletStore.shared.updateInstallment(id: id, value: CreateInstallmentRequest(name: name, totalAmount: totalAmount, interestRate: interestRate, installmentCount: installmentCount, startMonth: startMonth, dueDate: dueDate))
        }
    }

    func updateLoanPayment(id: UUID, name: String, totalDebt: Double, monthlyAmount: Double, interestRate: Double?, installmentCount: Int, startMonth: Date, dueDate: Date?) async -> Bool {
        await update {
            _ = try WalletStore.shared.updateLoanPayment(id: id, value: CreateLoanPaymentRequest(name: name, totalDebt: totalDebt, monthlyAmount: monthlyAmount, interestRate: interestRate, installmentCount: installmentCount, startMonth: startMonth, dueDate: dueDate))
        }
    }

    func updateOneTimePayment(id: UUID, name: String, amount: Double, date: Date, dueDate: Date?) async -> Bool {
        await update {
            _ = try WalletStore.shared.updateOneTimePayment(id: id, value: CreateOneTimePaymentRequest(name: name, amount: amount, date: date, dueDate: dueDate))
        }
    }

    func updateExceptionPayment(id: UUID, name: String, amount: Double, startDate: Date, endDate: Date, dueDate: Date?) async -> Bool {
        await update {
            _ = try WalletStore.shared.updateExceptionPayment(id: id, value: CreateExceptionPaymentRequest(name: name, amount: amount, startDate: startDate, endDate: endDate, dueDate: dueDate))
        }
    }

    private func update(_ operation: () throws -> Void) async -> Bool {
        do {
            try operation()
            await loadAll()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func deleteFixedPayment(id: UUID) async {
        await delete(kind: .fixedPayment, id: id) {
            fixedPayments.removeAll { $0.id == id }
        }
    }

    func deleteInstallment(id: UUID) async {
        await delete(kind: .installment, id: id) {
            installments.removeAll { $0.id == id }
        }
    }

    func deleteLoanPayment(id: UUID) async {
        await delete(kind: .loanPayment, id: id) {
            loanPayments.removeAll { $0.id == id }
        }
    }

    func deleteOneTimePayment(id: UUID) async {
        await delete(kind: .oneTimePayment, id: id) {
            oneTimePayments.removeAll { $0.id == id }
        }
    }

    func deleteExceptionPayment(id: UUID) async {
        await delete(kind: .exceptionPayment, id: id) {
            exceptionPayments.removeAll { $0.id == id }
        }
    }

    private func delete(kind: WalletRecordKind, id: UUID, onSuccess: () -> Void) async {
        do {
            try WalletStore.shared.delete(kind, id: id)
            onSuccess()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
